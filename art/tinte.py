"""Materiali del fucile e composizione delle texture finali dai dati cotti."""
import os

import numpy as np

# Colore (sRGB), ruvidità, metallo; `raggio` smusso in mm, `grana` e `rilievo` della superficie in mm;
# `usura` quanto gli spigoli scoprono il materiale sotto.
MATERIALI = {
    "metallo": dict(colore="4a4947", ruvido=0.42, metallo=0.75, raggio=0.7, grana=0.9, rilievo=0.010, trama="", usura=0.38, sotto="8c8d8e"),
    "canna": dict(colore="393837", ruvido=0.33, metallo=0.85, raggio=0.6, grana=1.2, rilievo=0.004, trama="", usura=0.45, sotto="8a8c8f"),
    "acciaio": dict(colore="6e6a64", ruvido=0.40, metallo=0.7, raggio=0.5, grana=1.0, rilievo=0.004, trama="", usura=0.3, sotto="b0b2b4"),
    "plastica": dict(colore="4b4b49", ruvido=0.66, metallo=0.0, raggio=0.9, grana=0.95, rilievo=0.07, trama="", usura=0.16, sotto="6a6a68"),
    "plastica_scura": dict(colore="3c3c3b", ruvido=0.60, metallo=0.0, raggio=0.9, grana=0.95, rilievo=0.05, trama="", usura=0.16, sotto="626261"),
    "gomma": dict(colore="232323", ruvido=0.93, metallo=0.0, raggio=0.9, grana=1.9, rilievo=0.45, trama="punte", usura=0.06, sotto="3c3c3c"),
    "ottone": dict(colore="9a7a42", ruvido=0.32, metallo=1.0, raggio=0.4, grana=1.0, rilievo=0.003, trama="", usura=0.1, sotto="c0a468"),
    "interno": dict(colore="101113", ruvido=0.8, metallo=0.0, raggio=0.2, grana=1.0, rilievo=0.0, trama="", usura=0.0, sotto="101113"),
    "punto": dict(colore="ff3b30", ruvido=1.0, metallo=0.0, raggio=0.1, grana=1.0, rilievo=0.0, trama="", usura=0.0, sotto="ff3b30"),
}


def lineare(esa):
    c = np.array([int(esa[i:i + 2], 16) / 255 for i in (0, 2, 4)])
    return tuple(np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4))


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def gradino(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def allarga(im, pieni, passi):
    """Estende i colori oltre i bordi delle isole, perché le mipmap non peschino il vuoto."""
    im = im.copy()
    pieni = pieni.copy()
    for _ in range(passi):
        somma = np.zeros_like(im)
        peso = np.zeros(pieni.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            p = np.roll(pieni, (dy, dx), (0, 1)).astype(np.float32)
            somma += np.roll(im, (dy, dx), (0, 1)) * p[..., None]
            peso += p
        nuovi = ~pieni & (peso > 0)
        im[nuovi] = somma[nuovi] / peso[nuovi][:, None]
        pieni |= nuovi
    im[~pieni] = im[pieni].mean(0)
    return im


def componi(dati, uscita, nome):
    from PIL import Image
    d = np.load(dati)
    pieni = d["copertura"]
    num = np.rint(d["numero"][..., 0].astype(np.float32) * 16).astype(int)
    ombre = np.clip(d["ombre"].astype(np.float32), 0, 1)
    sp = d["spigoli"].astype(np.float32)
    rum = d["rumori"].astype(np.float32)
    nrm = d["normali"].astype(np.float32)
    M = list(MATERIALI.values())
    def tavola(k):
        return np.array([m[k] for m in M], np.float32)[num]
    base = np.array([lineare(m["colore"]) for m in M], np.float32)[num]
    sotto = np.array([lineare(m["sotto"]) for m in M], np.float32)[num]
    larga, media, stretta = ombre[..., 0], ombre[..., 1], ombre[..., 2]
    macchie = (rum[..., 0] - 0.5) * 2
    fine = (rum[..., 1] - 0.5) * 2
    graffi = gradino(0.60, 0.74, rum[..., 2])
    # Spigoli sporgenti: la normale smussata si piega e fuori non c'è nulla che faccia ombra.
    piega = gradino(0.03, 0.22, 1 - sp[..., 0])
    sporge = piega * gradino(0.72, 0.95, stretta)
    consumo = sporge * gradino(-0.25, 0.55, macchie + fine * 0.5 + 0.15) * tavola("usura")
    consumo = np.clip(consumo + sporge * 0.22 * (tavola("usura") > 0.05), 0, 1)
    metallo = tavola("metallo")
    colore = base * (1 + 0.16 * macchie + 0.05 * fine)[..., None]
    colore *= (1 + 0.14 * graffi * (metallo > 0.5))[..., None]
    colore = colore * (1 - consumo[..., None]) + sotto * consumo[..., None]
    # Un po' d'ombra resta nel colore: così gli incastri si leggono anche al sole.
    occ = np.clip(0.50 * larga + 0.32 * media + 0.18 * stretta, 0, 1)
    buio = 0.30 + 0.70 * np.clip(0.55 * media + 0.45 * stretta, 0, 1) ** 1.3
    colore *= buio[..., None]
    ruvido = tavola("ruvido") + 0.10 * macchie + 0.04 * fine - 0.10 * consumo * (metallo > 0.5) - 0.05 * graffi * (metallo > 0.5)
    ruvido += 0.15 * (1 - stretta)
    orm = np.stack([occ, np.clip(ruvido, 0.12, 1), metallo], -1)
    # Le normali si rinormalizzano dopo l'allargamento.
    v = nrm * 2 - 1
    v /= np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-4)
    passi = max(4, num.shape[0] // 128)
    def salva(im, suffisso):
        im = np.clip(allarga(im.astype(np.float32), pieni, passi), 0, 1)
        Image.fromarray((im[::-1] * 255 + 0.5).astype(np.uint8), "RGB").save(os.path.join(uscita, "%s_%s.png" % (nome, suffisso)), optimize=True)
    salva(srgb(colore), "colore")
    salva(orm, "orm")
    salva(v * 0.5 + 0.5, "normali")
