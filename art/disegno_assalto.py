"""Il fucile d'assalto, pezzo per pezzo, in tre versioni: "alto" si cuoce nelle texture, "gioco" è
quella in prima persona, "leggero" quella in mano agli altri. Millimetri, assi del gioco."""
import math

from forme import (antiorario, arro, asta, nastro, prisma_x, prisma_z, raccordo, scatola, specchio, sposta,
                   stringi, strati, superellisse, taglia, tornio)

CANNA = 46.0  # Quota dell'anima.

# Punti d'uso: gli stessi del vecchio modello, così mani e animazioni non cambiano.
PUNTI = {"volata": (0, 46, -545), "mira": (0, 121, -55), "appoggio": (0, 18, -285), "caricatore": (0, -90, -115), "calcio": (0, 10, 262)}


class Banco:
    def __init__(self, q):
        self.q = q
        self.pezzi = []  # (maglia, materiale, gruppo di cottura, parte, densità, copia)

    def n(self, alto, gioco, leggero):
        return {"alto": alto, "gioco": gioco, "leggero": leggero}[self.q]

    @property
    def alto(self):
        return self.q == "alto"

    @property
    def leggero(self):
        return self.q == "leggero"

    def metti(self, bm, materiale, gruppo, parte="corpo", densita=1.0, copia=None):
        """`copia` = (nome del tipo, z): i pezzi uguali dello stesso tipo usano la stessa zona di texture, quella del primo."""
        self.pezzi.append((bm, materiale, gruppo, parte, densita, copia))


def brugola(x, y, z, r, verso):
    testa = tornio([(x - verso * 2.5, 0), (x - verso * 2.5, r), (x + verso * 0.3, r), (x + verso * 0.8, r - 0.55), (x + verso * 0.8, 0)], 32, (0, y, z), "x")
    esagono = tornio([(x - verso * 0.9, 0), (x - verso * 0.9, r * 0.55), (x + verso * 3, r * 0.55), (x + verso * 3, 0)], 6, (0, y, z), "x")
    return taglia(testa, esagono)


def solco(punti, larghezza, x, verso, fondo=0.6):
    """Linea incisa sul fianco: spezzata (z, y)."""
    fuori = []
    for (z0, y0), (z1, y1) in zip(punti, punti[1:]):
        lungo = math.hypot(z1 - z0, y1 - y0) + larghezza
        b = scatola(-fondo, 3, -larghezza / 2, larghezza / 2, -lungo / 2, lungo / 2) if verso > 0 else scatola(-3, fondo, -larghezza / 2, larghezza / 2, -lungo / 2, lungo / 2)
        sposta(b, rx=-math.degrees(math.atan2(y1 - y0, z1 - z0)))
        fuori.append(sposta(b, x=x, y=(y0 + y1) / 2, z=(z0 + z1) / 2))
    return fuori


def castello(k):
    """Parte superiore in metallo."""
    n = k.n
    sez = specchio([(15.2, 22.6), (17.4, 25.5), (17.4, 55), (11.2, 71), (11.2, 76.2)])
    sez = arro(antiorario(sez), [0.3, 1.6, 2.6, 2.6, 0.4, 0.4, 2.6, 2.6, 1.6, 0.3], n(4, 2, 1))
    corpo = prisma_z(sez, -174, 72, 0.8)
    # Coda inclinata: la parte alta finisce prima.
    utensili = [prisma_x([(50, 82), (70.2, 20), (100, 20), (100, 82)], 60, 0)]
    # Finestra di espulsione a destra, fessura della manetta a sinistra.
    if not k.leggero:
        utensili.append(prisma_x(arro([(-121, 39.5), (-57, 39.5), (-57, 59), (-63, 62), (-121, 62)], 2.0, n(4, 2, 1)), 20, 0, 19.0))
        utensili.append(prisma_x(arro([(-168, 58.2), (-100, 58.2), (-100, 64.8), (-168, 64.8)], 3.2, n(5, 3, 1)), 12, 0, -18.0))
    if k.alto:
        # Ribasso nella coda inclinata, la faccia più vicina a chi spara.
        utensili.append(prisma_x([(54.0, 67), (57.4, 56.5), (80, 56.5), (80, 67)], 17, 0))
        # Fianco sinistro: pannello fresato, linea di giunzione, scanalature oblique.
        utensili.append(prisma_x(arro([(-152, 31), (-50, 31), (-38, 51), (-140, 51)], 2.5, 4), 2.6, 0, -17.4))
        utensili.append(prisma_x(arro([(-20, 31), (47, 31), (40, 51), (-8, 51)], 2.5, 4), 2.6, 0, -17.4))
        utensili.append(prisma_x(arro([(-46, 31), (47, 31), (40, 48), (-37, 48)], 2.5, 4), 2.6, 0, 17.4))
        for i in range(5):
            z = -2 + i * 9.5
            for v in (-1, 1):
                t = prisma_x(arro([(-2.4, 54), (2.4, 54), (6.4, 72), (1.6, 72)], 1.6, 3), 3, 0)
                sposta(t, rz=v * 21.2, perno=(0, 63, 0))
                utensili.append(sposta(t, x=v * 14.9, z=z))
        utensili += solco([(-174, 27.3), (72, 27.3)], 0.9, -17.4, -1, 0.5) + solco([(-174, 27.3), (72, 27.3)], 0.9, 17.4, 1, 0.5)
    k.metti(taglia(corpo, *utensili), "metallo", "castello", densita=1.25)
    if k.alto:
        # Nervature nel pannello.
        for i in range(4):
            z = -136 + i * 22
            k.metti(prisma_x(arro([(z, 32), (z + 7, 32), (z + 18, 50), (z + 11, 50)], 1.2, 3), 1.5, 0, -16.55), "metallo", "castello")
        for z, y in ((-45, 40.5), (-26, 40.5)):
            k.metti(brugola(-17.4, y, z, 3.1, -1), "acciaio", "castello")
        k.metti(brugola(17.4, 56.5, 20, 2.6, 1), "acciaio", "castello")
    # Deflettore dei bossoli, sportello aperto con il perno.
    k.metti(prisma_x(arro([(-55, 36), (-40, 40), (-40, 54), (-55, 60)], 1.5, n(3, 1, 0)), 6, 1.6, 17.4), "metallo", "deflettore")
    sport = prisma_x(arro([(-119, 25.4), (-60, 25.4), (-58, 27.4), (-58, 36.2), (-121, 36.2), (-121, 27.4)], 0.8, n(3, 1, 0)), 1.6, 0.4, 19.0)
    if k.alto:
        sport = taglia(sport, prisma_x(arro([(-115, 27.6), (-64, 27.6), (-64, 34), (-115, 34)], 1.5, 3), 1.2, 0, 20.0))
    k.metti(sport, "metallo", "sportello")
    if not k.leggero:
        k.metti(asta(-123, -56, 1.5, n(16, 7, 5), 18.4, 37.6, 0.4), "acciaio", "perno_sportello")
    # Collare verso il paramano, con due viti passanti.
    col = specchio([(12, 19.5), (20.6, 27), (20.6, 56.5), (13.2, 71.5), (11, 75.6)])
    col = arro(antiorario(col), 1.8, n(4, 1, 0))
    c = prisma_z(col, -190, -170, 1.2)
    if k.alto:
        c = taglia(c, *[t for v in (-1, 1) for t in solco([(-180.3, 21), (-180.3, 62)], 1.1, v * 20.6, v, 0.8)])
        for v in (-1, 1):
            for z in (-185.6, -174.9):
                k.metti(brugola(v * 20.6, 33, z, 2.5, v), "acciaio", "collare")
    k.metti(c, "metallo", "collare", densita=1.1)


def leva_armamento(k):
    """Manetta nella fessura di sinistra: si muove con l'otturatore."""
    n = k.n
    gambo = prisma_x(arro([(-164, 58.9), (-150, 58.9), (-150, 64.1), (-164, 64.1)], 2.4, n(4, 2, 1)), 15, 0.6, -19)
    pomo = raccordo([(z, [(x - 27.0, y + 61.5) for x, y in superellisse(rx, ry, n(24, 12, 8), 3.0)])
                     for z, rx, ry in ((-165.6, 5.2, 4.0), (-164.4, 6.6, 5.4), (-151.5, 7.2, 5.8), (-149.6, 6.0, 4.6))])
    if k.alto:
        pomo = taglia(pomo, *[scatola(-36, -18, 66.0, 70, z - 0.7, z + 0.7) for z in (-162, -159.4, -156.8, -154.2)],
                      *[scatola(-36, -33.0, 50, 70, z - 0.7, z + 0.7) for z in (-162, -159.4, -156.8, -154.2)])
    k.metti(gambo, "acciaio", "manetta", "otturatore")
    k.metti(pomo, "metallo", "manetta", "otturatore", 1.2)


def otturatore(k):
    n = k.n
    o = prisma_x(arro([(-123, 40.5), (-58, 40.5), (-58, 58), (-64, 61), (-123, 61)], 1.0, n(3, 1, 0)), 6.5, 0.8, 11.9)
    if k.alto:
        o = taglia(o, prisma_x(arro([(-104, 43), (-82, 43), (-82, 50.5), (-104, 50.5)], 1.5, 4), 3, 0, 15.2),
                   *[scatola(14.4, 20, 53, 70, z, z + 1.4) for z in (-77, -74, -71, -68)])
        k.metti(tornio([(14, 0), (14, 2.4), (15.5, 2.4), (15.9, 1.9), (15.9, 0)], 24, (0, 46.8, -112), "x"), "metallo", "otturatore", "otturatore")
    k.metti(o, "acciaio", "otturatore", "otturatore")


def telaio(k):
    """Parte inferiore in polimero: pozzetto, comandi, ponticello."""
    n = k.n
    p = [(-170, 23), (-171, 2), (-176, -34), (-171, -41), (-84, -41), (-79, -35), (-74.5, -4), (-70, 1.5), (20, 1.5), (34, 2), (48, 8), (70, 10), (70, 23)]
    r = [3.4, 6, 5, 2.5, 2.5, 4, 4, 5, 1, 8, 8, 3.4, 3.4]
    corpo = prisma_x(arro(p, r, n(5, 2, 1)), 32, 2.2)
    ut = [scatola(-12.9, 12.9, -60, 21, -153.2, -88.2)] if not k.leggero else []
    if k.alto:
        for v in (-1, 1):
            # Pannello del pozzetto con costole oblique lasciate in rilievo.
            ut.append(prisma_x(arro([(-164, -24), (-88, -24), (-82, 8), (-160, 8)], 3, 4), 2.0, 0, v * 16))
            ut.append(prisma_x(arro([(-58, 6), (-6, 6), (-6, 18), (-62, 18)], 2, 4), 1.4, 0, v * 16))
            ut += solco([(-176, -29.5), (-80, -29.5)], 1.0, v * 16, v, 0.5)
    k.metti(taglia(corpo, *ut), "plastica", "telaio", densita=1.1)
    if k.alto:
        for v in (-1, 1):
            for i in range(5):
                z = -156 + i * 14.5
                k.metti(prisma_x(arro([(z, -22.5), (z + 6.4, -22.5), (z + 11.4, 6.5), (z + 5, 6.5)], 1.0, 3), 1.5, 0, v * 15.4), "plastica", "telaio")
            k.metti(brugola(v * 16, 15.5, -152, 3.6, v), "acciaio", "telaio")
            k.metti(brugola(v * 16, 16.5, 58, 3.6, v), "acciaio", "telaio")
            k.metti(brugola(v * 16, 9.0, 36, 2.3, v), "acciaio", "telaio")
    # Bocca del pozzetto svasata.
    sv = arro([(-178, -37.5), (-175.5, -43.5), (-82, -43.5), (-78, -37.5), (-79, -33.5), (-176.5, -33.5)], 1.6, n(4, 1, 0))
    b = prisma_x(sv, 35.5, 1.6)
    k.metti(taglia(b, scatola(-12.9, 12.9, -60, 21, -153.2, -88.2)) if not k.leggero else b, "plastica", "svasatura")
    # Ponticello e grilletto.
    guida = [(-76, -3), (-71, -18), (-62, -27.5), (-46, -30), (-28, -29.5), (-15.5, -22), (-11, -12)]
    k.metti(nastro(guida, 12.5, 3.0, n(8, 3, 1), 0.9), "plastica", "ponticello")
    gr = nastro([(-31, 6), (-33, -4), (-38, -12), (-41, -20)], 7.0, lambda t: 5.5 - 2.6 * t, n(8, 3, 1), 1.0)
    k.metti(gr, "acciaio", "grilletto")
    # Selettore, fermo dell'otturatore, sgancio del caricatore: su entrambi i lati.
    for v in (-1, 1):
        g = "comandi_s" if v < 0 else "comandi_d"
        k.metti(tornio([(v * 14, 0), (v * 14, 6.2), (v * 17.6, 6.2), (v * 18.2, 5.6), (v * 18.2, 0)], n(32, 12, 6), (0, 9.5, 14), "x"), "acciaio", g)
        leva = prisma_x(arro([(10, 7), (29, 4.2), (32, 6.4), (31, 9.2), (14, 13.5), (10, 12)], 1.6, n(4, 1, 0)), 3.2, 0.7, v * 18.9)
        if k.alto:
            leva = taglia(leva, *[scatola(*sorted((v * 20.0, v * 22)), 0, 20, z, z + 1.1) for z in (21, 23.4, 25.8, 28.2)])
        k.metti(leva, "metallo", g)
        if k.leggero:
            continue
        sg = prisma_x(arro([(-71, 3.5), (-60, 5), (-60, 13.5), (-71, 13.5)], 2.2, n(4, 1, 0)), 4.4, 0.8, v * 16.6)
        if k.alto:
            sg = taglia(sg, *[scatola(*sorted((v * 18.1, v * 20)), y, y + 0.9, -80, -50) for y in (5.6, 7.6, 9.6, 11.6)])
        k.metti(sg, "acciaio", g)
        if v < 0:
            fe = prisma_x(arro([(-86, 15), (-81, 9), (-76, 10), (-74, 19), (-84, 21)], 1.6, n(4, 1, 0)), 3.6, 0.8, v * 17.0)
            if k.alto:
                fe = taglia(fe, *[sposta(scatola(-22, -18.3, -0.5, 0.5, -20, 20), y=y, z=-80) for y in (12.5, 14.7, 16.9)])
            k.metti(fe, "metallo", g)


def impugnatura(k):
    n = k.n
    sez = [(12, -18, 25, 14.3), (2, -16, 27, 14.3), (-10, -13.5, 30, 14.3), (-22, -11, 33, 14.9), (-38, -7.5, 38, 15.3), (-56, -2, 44, 14.9),
           (-76, 5, 50.5, 15.1), (-95, 11.5, 56.5, 15.6), (-106, 15, 59, 15.6), (-111, 17.5, 57.5, 14.2)]
    if k.leggero:
        sez = [sez[i] for i in (0, 3, 5, 8, 9)]
    lati = n(40, 16, 8)

    def solido(s, piu=0.0):
        anelli = []
        for y, z0, z1, rx in s:
            anelli.append([(x, y, z + (z0 + z1) / 2) for x, z in superellisse(rx + piu, (z1 - z0) / 2 + piu, lati, 2.7)])
        return strati(anelli)

    if k.alto:
        # Sezioni più fitte, per curve morbide.
        fitte = []
        for a, b in zip(sez, sez[1:]):
            fitte += [tuple(a[i] + (b[i] - a[i]) * t / 3 for i in range(4)) for t in range(3)]
        sez = fitte + [sez[-1]]
        # Guscio di gomma sul dorso e sui fianchi, con un solco tutto attorno.
        gomma = solido([s for s in sez if -101 < s[0] < -14], 0.55)
        k.metti(gomma, "gomma", "impugnatura")
        # Il fondello sporge meno di quanto parte la cottura, altrimenti i raggi lo scavalcano.
        k.metti(prisma_x(arro([(23, -109), (52, -109), (52, -112.2), (23, -112.2)], 1, 3), 22, 0.5), "plastica", "impugnatura")
    k.metti(solido(sez), "plastica" if k.alto else "gomma", "impugnatura", densita=0.8)


def paramano(k):
    n = k.n
    met = [(10.5, 17), (21, 29), (21, 55.5), (12.5, 71), (9, 75.8)]
    fuori = arro(antiorario(specchio(met)), [1.5, 2.6, 2.6, 1.6, 0.4, 0.4, 1.6, 2.6, 2.6, 1.5], n(4, 1, 0))
    dentro = antiorario(specchio([(8.5, 20.2), (17.8, 30.5), (17.8, 54), (10.5, 67.5)]))
    z0, z1 = -432, -188.5
    corpo = prisma_z(fuori, z0, z1, 1.0)
    ut = []
    if not k.leggero:
        ut.append(prisma_z(dentro, z0 - 10, z1 - 3, 0))
    # Punta inclinata: sotto arretra.
    ut.append(prisma_x([(-450, 40), (-431.5, 40), (-417, 10), (-450, 10)], 80, 0))
    passi = n(6, 2, 1)
    def asola(z, lungo, alto):
        return arro([(z - lungo / 2, -alto / 2), (z + lungo / 2, -alto / 2), (z + lungo / 2, alto / 2), (z - lungo / 2, alto / 2)], alto * 0.5, passi)
    if not k.leggero:
        for i in range(5):
            z = -405 + i * 46
            # Fianchi, diagonali alte, diagonali basse.
            ut.append(sposta(prisma_x(asola(z, 34, 8.5), 60, 0), y=42.3))
            for v in (-1, 1):
                t = prisma_x(arro([(z - 15, -3.2), (z + 11, -3.2), (z + 15, 3.2), (z - 11, 3.2)], 1.8, passi), 16, 0)
                ut.append(sposta(t, x=v * 16.75, y=63.25, rz=v * 28.7))
                ut.append(sposta(prisma_x(asola(z, 30, 6.4), 10, 0), x=v * 15.75, y=23, rz=-v * 41.2))
    c = taglia(corpo, *ut)
    if k.alto:
        # Ribasso attorno alle asole e linea lungo il fianco.
        rib = []
        for i in range(5):
            z = -405 + i * 46
            for v in (-1, 1):
                rib.append(sposta(prisma_x(arro([(z - 19.2, -6.2), (z + 19.2, -6.2), (z + 19.2, 6.2), (z - 19.2, 6.2)], 4.5, 5), 1.6, 0, v * 21), y=42.3))
        for v in (-1, 1):
            rib += solco([(-428, 53.4), (-186, 53.4)], 0.8, v * 21, v, 0.5) + solco([(-424, 31.2), (-186, 31.2)], 0.8, v * 21, v, 0.5)
        c = taglia(c, *rib)
        for v in (-1, 1):
            for i in range(4):
                k.metti(brugola(v * 21, 42.3, -382 + i * 46, 1.9, v), "acciaio", "paramano")
    k.metti(c, "plastica", "paramano", densita=1.1)


def guida(k):
    """Slitta con i denti, in due tratti: paramano e castello."""
    for nome, z0, z1, d in (("guida_davanti", -428, -191, 1.1), ("guida_dietro", -189, 43, 1.5)):
        base = prisma_z(antiorario(specchio([(7.6, 74.5), (7.6, 77.2)])), z0, z1, 0.4)
        k.metti(base, "metallo", nome, densita=d)
        passo = 10.0
        quanti = int((z1 - z0 - 1) / passo)
        sez = antiorario(specchio([(7.4, 75.6), (10.5, 77.9), (10.5, 78.9), (8.3, 81.0)]))
        if k.leggero:
            k.metti(prisma_z(antiorario(specchio([(7.4, 75.6), (10.5, 78.2), (8.3, 80.9)])), z0, z1, 0), "metallo", nome, densita=d)
            continue
        # Quattro denti diversi che si ripetono; si cuociono i più in vista, in fondo al tratto.
        for i in reversed(range(quanti)):
            z = z0 + 2 + i * passo
            k.metti(prisma_z(arro(sez, 0.35, 2) if k.alto else sez, z, z + 5.3, 0.5), "metallo", nome, densita=d, copia=("%s_%d" % (nome, i % 4), z))


def canna(k):
    n = k.n
    c = (0, CANNA, 0)
    lati = n(64, 20, 10)
    fus = [(-500, 0), (-500, 7.0), (-471, 7.0), (-469.5, 8.2), (-440, 8.2), (-438.5, 9.0), (-196, 9.0), (-196, 0)]
    if k.leggero:
        fus = [(-500, 0), (-500, 7.2), (-470, 7.2), (-470, 8.6), (-424, 8.6), (-424, 0)]
    k.metti(tornio(fus, lati, c), "canna", "canna")
    if not k.leggero:
        k.metti(asta(-436, -192, 3.2, n(20, 8, 5), 0, 61.5, 0.3), "acciaio", "tubo_gas")
    # Blocco della presa di gas.
    bl = arro(antiorario(specchio([(7.5, 33.5), (11.2, 38), (11.2, 54), (6.5, 66), (4, 67.5)])), 2, n(4, 1, 0))
    b = prisma_z(bl, -462, -440, 1.3)
    if k.alto:
        b = taglia(b, *solco([(-455, 35), (-455, 56)], 1.3, -11.2, -1, 0.7), *solco([(-455, 35), (-455, 56)], 1.3, 11.2, 1, 0.7))
        for v in (-1, 1):
            k.metti(brugola(v * 11.2, 40.5, -448, 2.0, v), "acciaio", "presa_gas")
    k.metti(b, "metallo", "presa_gas")
    # Freno di bocca: finestre oblique passanti e punta svasata.
    if k.leggero:
        f = [(-548, 0), (-548, 11), (-546, 11.8), (-506, 11.8), (-498, 9.2), (-495, 0)]
        k.metti(tornio(f, lati, c), "canna", "freno")
        return
    f = [(-548, 5.2), (-548, 9.8), (-546.2, 11.6), (-506, 11.6), (-504, 10.4), (-500.5, 10.4), (-499, 9.0), (-495, 9.0), (-495, 5.2)]
    corpo = tornio(f + [f[0]], lati, c)
    fin = []
    for i in range(3):
        z = -536.5 + i * 11.2
        fin.append(sposta(prisma_x(arro([(z - 2.6, -4.6), (z + 2.6, -4.6), (z + 6.0, 4.6), (z + 0.8, 4.6)], 1.2, n(4, 1, 1)), 60, 0), y=CANNA))
    corpo = taglia(corpo, *fin)
    if k.alto:
        corpo = taglia(corpo, *[scatola(-1.1, 1.1, CANNA + 10.6, CANNA + 14, z, z + 5.5) for z in (-541, -530, -519)])
    k.metti(corpo, "canna", "freno", densita=0.9)


def calcio(k):
    n = k.n
    # Ghiera e piastra dietro il castello, tubo.
    pia = arro(antiorario(specchio([(10, 8.5), (15.5, 14), (15.5, 50), (10.5, 62)])), 3, n(4, 2, 0))
    k.metti(prisma_z(pia, 66.5, 73, 1.0), "metallo", "piastra", densita=1.2)
    gh = [(72, 0), (72, 17.2), (73, 18.2), (81, 18.2), (82, 17.2), (82, 0)]
    g = tornio(gh, n(64, 18, 9), (0, 38, 0))
    if k.alto:
        g = taglia(g, *[sposta(scatola(-2.2, 2.2, 16.2, 22, 74.6, 90), y=38, rz=a) for a in range(0, 360, 45)])
    k.metti(g, "acciaio", "ghiera")
    tu = [(80, 0), (80, 14.6), (92, 14.6), (92.6, 13.9), (94.4, 13.9), (95, 14.6), (102, 14.6), (102.6, 13.9), (104.4, 13.9), (105, 14.6), (196, 14.6), (196, 0)]
    if not k.alto:
        tu = [(80, 0), (80, 14.6), (n(0, 165, 130), 14.6), (n(0, 165, 130), 0)]
    k.metti(tornio(tu, n(64, 18, 9), (0, 38, 0)), "metallo", "tubo")
    # Attacco per la cinghia a sinistra.
    if not k.leggero:
        k.metti(tornio([(-13, 0), (-13, 6.2), (-19.4, 6.2), (-20.2, 5.4), (-20.2, 3.6), (-16, 3.4), (-16, 0)], n(32, 12, 0), (0, 24, 69.8), "x"), "acciaio", "attacco")
    # Guscio: profilo scheletrato. In alto finisce dentro la guancia, che lo avvolge.
    p = arro([(128, 58), (126, 24), (150, 15), (204, -36), (219, -64), (226, -70), (249, -70), (251, 58)],
             [6, 6, 14, 10, 6, 6, 6, 6], n(6, 2, 1))
    corpo = prisma_x(p, 31, n(4.0, 4.0, 3.0))
    finestra = prisma_x(arro([(168, 16), (226, -40), (230, -38), (230, 14), (226, 18), (170, 20)], [5, 5, 3, 5, 5, 4], n(6, 2, 1)), 80, 0)
    ut = [finestra]
    if k.alto:
        for v in (-1, 1):
            ut.append(prisma_x(arro([(162, 11), (226, -52), (238, -52), (238, 18), (232, 25), (160, 25), (157, 18)], 5, 5), 1.8, 0, v * 15.5))
            ut += solco([(246.4, -70), (246.4, 70)], 1.1, v * 15.5, v, 0.9)
    k.metti(taglia(corpo, *ut), "plastica", "calcio", densita=0.65)
    # Davanti la guancia scende fino a chiudere il tubo, poi si alza sopra il guscio.
    def guancia(x, y0, y1):
        return arro(antiorario(specchio([(x, y0), (19.2, y1), (19.2, 56), (12, 69.5)])), [2, 4, 7, 4, 4, 7, 4, 2], n(5, 2, 1))
    collo, gu = guancia(12, 19, 28), guancia(14, 29, 35)
    g = raccordo([(112, stringi(collo, 3.0)), (117, collo), (160, gu), (246, gu), (250, stringi(gu, 3.0))])
    if k.alto:
        t = []
        for v in (-1, 1):
            for i in range(3):
                z = 134 + i * 12
                t.append(prisma_x(arro([(z, 40), (z + 5, 40), (z + 12, 54), (z + 7, 54)], 1.6, 4), 3.2, 0, v * 19.2))
            t += solco([(182, 37), (182, 41), (188, 47), (240, 47)], 1.0, v * 19.2, v, 0.7)
            k.metti(brugola(v * 19.2, 42, 212, 3.2, v), "acciaio", "guancia")
        g = taglia(g, *t)
    k.metti(g, "plastica", "guancia", densita=0.7)
    # Leva di regolazione e calciolo di gomma.
    k.metti(prisma_x(arro([(124, 22), (128, 9), (160, 4), (163, 8), (150, 18)], 2, n(4, 1, 0)), 13, 0.9), "metallo", "leva_calcio")
    ca = arro([(248.5, -72), (262, -69), (265.5, -30), (264, 10), (265.5, 45), (261, 67), (248.5, 70.5)], [5, 5, 30, 40, 30, 5, 5], n(6, 2, 1))
    c = prisma_x(ca, 36, n(2.6, 2.6, 2.4))
    if k.alto:
        c = taglia(c, *[scatola(-12.5, 12.5, y, y + 2.2, 262.2, 275) for y in range(-60, 62, 6)])
    k.metti(c, "gomma", "calciolo", densita=0.55)


def ottica(k):
    """Punto rosso a finestra: base bassa, cappa sottile, comandi a sinistra, batteria a destra."""
    n = k.n
    d = 1.5
    # Morsetto sulla slitta.
    mor = antiorario(specchio([(9.5, 75.2), (13.2, 77.2), (13.2, 82.5), (11, 85.5)]))
    k.metti(prisma_z(arro(mor, 0.9, n(3, 1, 0)), -91, -47, 1.0), "metallo", "morsetto", densita=d)
    # Corpo basso: in alto si stringe, dietro scende.
    p = arro([(-95, 84), (-93, 94.5), (-54, 94.5), (-46, 91.5), (-43, 87), (-44, 84)], [1, 3, 2, 3, 2, 1], n(5, 2, 1))
    b = prisma_x(p, 29, 2.4)
    if k.alto:
        b = taglia(b, *solco([(-95, 87.2), (-43, 87.2)], 0.8, -14.5, -1, 0.6), *solco([(-95, 87.2), (-43, 87.2)], 0.8, 14.5, 1, 0.6),
                   *[scatola(-8, 8, 92.8 - i * 1.55, 93.4 - i * 1.55, -52, -30) for i in range(3)])
    k.metti(b, "metallo", "ottica", densita=d)
    k.metti(prisma_x(arro([(-88, 85.5), (-88, 94), (-55, 94), (-55, 85.5)], 1.2, n(3, 1, 0)), 38, 0.8), "metallo", "zoccolo", densita=d)
    # Cappa: cornice sottile con la fronte inclinata.
    fuori = arro([(-20.2, 92.0), (20.2, 92.0), (20.2, 143.0), (-20.2, 143.0)], [4, 4, 12, 12], n(10, 5, 2))
    dentro = arro([(-17.6, 97.2), (17.6, 97.2), (17.6, 140.6), (-17.6, 140.6)], [3, 3, 9, 9], n(10, 5, 2))
    a = prisma_z(fuori, -88, -54.5, 0.7)
    ut = [prisma_z(dentro, -120, 0, 0), prisma_x([(-100, 90), (-87.5, 90), (-77, 150), (-100, 150)], 80, 0), prisma_x([(-58.5, 150), (-54, 98), (-30, 98), (-30, 150)], 80, 0)]
    if k.alto:
        for v in (-1, 1):
            ut.append(prisma_x(arro([(-80, 104), (-62, 104), (-65, 131), (-76, 131)], 2, 4), 1.4, 0, v * 20.2))
    k.metti(taglia(a, *ut), "metallo", "cappa", densita=d)
    if not k.leggero:
        for v in (-1, 1):
            # Fianchi di rinforzo ai piedi della cappa.
            k.metti(prisma_x(arro([(-90, 86), (-50, 86), (-55, 98), (-60, 104), (-79, 104), (-86, 97)], 2, n(4, 1, 0)), 3.0, 0.8, v * 20.0), "metallo", "rinforzi", densita=d)
    if k.alto:
        for v in (-1, 1):
            for z in (-83, -57):
                k.metti(brugola(v * 21.5, 90.2, z, 1.9, v), "acciaio", "rinforzi")
    # Due tasti di gomma a sinistra, tappo della batteria e pomello del morsetto a destra.
    if not k.leggero:
        for z in (-76, -64.5):
            k.metti(prisma_x(arro([(z - 4, 92.5), (z + 4, 92.5), (z + 4, 99), (z - 4, 99)], 1.8, n(4, 1, 0)), 3, 0.8, -21.4), "gomma", "tasti", densita=d)
        k.metti(tornio([(20, 0), (20, 6), (24.6, 6), (25.4, 5.2), (25.4, 0)] if not k.alto else
                       [(20, 0), (20, 6), (24.6, 6), (25.4, 5.2), (25.4, 4.2), (24.9, 4.2), (24.9, 0)], n(40, 14, 0), (0, 95.5, -70), "x"), "metallo", "batteria", densita=d)
        k.metti(tornio([(12, 0), (12, 4.6), (17.6, 4.6), (18.4, 3.8), (18.4, 0)], n(40, 12, 0), (0, 80, -69), "x"), "acciaio", "pomello", densita=d)
        if k.alto:
            k.metti(sposta(scatola(25.3, 25.9, -4, 4, -0.8, 0.8, 0), y=95.5, z=-70, rx=0), "interno", "batteria")


def punto_rosso(k):
    """Punto e cerchio sottile, come quelli di prima."""
    lati = k.n(32, 24, 12)
    z = -63
    disco = tornio([(z - 0.2, 0), (z, 0.5), (z + 0.05, 0)], k.n(16, 8, 6), (0, 121, 0))
    k.metti(disco, "punto", "punto")
    if not k.leggero:
        k.metti(tornio([(z - 0.1, 4.62), (z + 0.1, 4.62), (z + 0.1, 5.0), (z - 0.1, 5.0), (z - 0.1, 4.62)], lati, (0, 121, 0)), "punto", "punto")


def caricatore(k):
    n = k.n
    def centro(t):
        return -120.7 - 36 * t * t, -12 - 163 * t
    passi = n(40, 14, 5)
    lati_r = n(4, 1, 1)
    def sezione(t, piu=0.0, mezza=29.5):
        z, y = centro(t)
        largo = 12.0 if t < 0.17 else 12.6
        q = arro([(-largo - piu, -mezza - piu), (largo + piu, -mezza - piu), (largo + piu, mezza + piu), (-largo - piu, mezza + piu)], [3.2, 3.2, 2.0, 2.0], lati_r)
        inc = math.atan2(72 * t, 163)
        return [(x, y - v * math.sin(inc), z + v * math.cos(inc)) for x, v in q]
    ts = [-0.06 + 1.06 * i / passi for i in range(passi + 1)]
    corpo = strati([sezione(t) for t in ts])
    if k.alto:
        # Costole orizzontali e canale verticale sui fianchi.
        ut = []
        for v in (-1, 1):
            for i in range(6):
                t = 0.34 + i * 0.095
                z, y = centro(t)
                inc = math.degrees(math.atan2(72 * t, 163))
                b = prisma_x(arro([(-22, -5.2), (22, -5.2), (22, 5.2), (-22, 5.2)], 2.6, 4), 1.9, 0, v * 12.6)
                ut.append(sposta(sposta(b, rx=inc), y=y, z=z))
            z, y = centro(0.235)
            ut.append(sposta(sposta(prisma_x(arro([(-24, -1), (24, -1), (24, 1), (-24, 1)], 0.5, 2), 1.4, 0, v * 12.6), rx=5), y=y, z=z))
        corpo = taglia(corpo, *ut)
    k.metti(corpo, "plastica_scura", "caricatore", "caricatore", 0.9)
    # Fondello.
    f = prisma_x(arro([(-37, -7), (35, -7), (36.5, -3), (35, 6.5), (-35.5, 6.5), (-38, -2)], 2.2, n(4, 2, 0)), 30, 2.4)
    if k.alto:
        f = taglia(f, *[scatola(*sorted((v * 14.2, v * 20)), -4, 3.5, z, z + 1.6) for v in (-1, 1) for z in range(-26, 27, 5)])
    k.metti(sposta(sposta(f, rx=22), y=-178.5, z=-158.5), "plastica_scura", "fondello", "caricatore", 0.9)
    # Prima cartuccia fra le labbra: si vede quando il caricatore è fuori.
    if not k.leggero:
        k.metti(tornio([(-146, 0), (-141, 1.6), (-133, 2.9), (-131, 3.0), (-128, 4.7), (-98, 4.7), (-98, 0)], n(24, 10, 0), (0, -2, 0)), "ottone", "cartuccia", "caricatore", 0.6)


def costruisci(q):
    k = Banco(q)
    for f in (castello, leva_armamento, otturatore, telaio, impugnatura, paramano, guida, canna, calcio, ottica, punto_rosso, caricatore):
        f(k)
    return k.pezzi
