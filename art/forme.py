"""Forme di base per i modelli d'arma: profili estrusi, solidi di rivoluzione, nastri, sezioni
raccordate e tagli. Misure in millimetri negli assi del gioco: X a destra, Y in alto, canna verso -Z.
"""
import math

import bpy  # Prima degli altri: rende disponibili bmesh e mathutils.
import bmesh
from mathutils import Matrix, Vector

# Dal gioco a Blender, che ha Z in alto; l'esportazione glTF fa il percorso inverso.
ASSI = Matrix(((0.001, 0, 0, 0), (0, 0, -0.001, 0), (0, 0.001, 0, 0), (0, 0, 0, 1)))


def area(p):
    return sum(p[i][0] * p[(i + 1) % len(p)][1] - p[(i + 1) % len(p)][0] * p[i][1] for i in range(len(p))) / 2


def dritto(bm):
    """Facce verso l'esterno."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return bm


def antiorario(p):
    p = [tuple(map(float, v)) for v in p]
    return p if area(p) > 0 else p[::-1]


def arro(p, r, passi=3):
    """Arrotonda gli angoli di un profilo; `r` unico o uno per vertice. Con 1 passo è uno smusso."""
    if passi <= 0:
        return list(p)
    fuori = []
    n = len(p)
    for i in range(n):
        a, b, c = Vector(p[i - 1]), Vector(p[i]), Vector(p[(i + 1) % n])
        ri = r[i] if isinstance(r, (list, tuple)) else r
        k = min(ri, (a - b).length * 0.45, (c - b).length * 0.45)
        if k <= 0.01:
            fuori.append(tuple(b))
            continue
        u, v = b + (a - b).normalized() * k, b + (c - b).normalized() * k
        for s in range(passi + 1):
            t = s / passi
            fuori.append(tuple(u.lerp(b, t).lerp(b.lerp(v, t), t)))
    return fuori


def stringi(p, d):
    """Profilo antiorario rientrato di `d`. I lati più corti del rientro spariscono: i loro punti
    finiscono dove si incontrano i lati vicini, altrimenti il bordo si rivolterebbe."""
    n = len(p)
    p = [Vector(v) for v in p]
    lati = [(p[(i + 1) % n] - p[i]).normalized() for i in range(n)]
    vivi = list(range(n))
    while True:
        fuori = [None] * n
        for k, i in enumerate(vivi):
            # Incontro tra il lato `j`, che arriva, e il lato `i`, che parte; in mezzo quelli spariti.
            j = vivi[k - 1]
            e0, e1 = lati[j], lati[i]
            n0, n1 = Vector((-e0.y, e0.x)), Vector((-e1.y, e1.x))
            if (j + 1) % n == i:
                q = p[i] + (n0 + n1) / max(1 + n0.dot(n1), 0.35) * d
            else:
                a, b = p[(j + 1) % n] + n0 * d, p[i] + n1 * d
                croce = e0.cross(e1)
                q = a + e0 * ((b - a).cross(e1) / croce) if abs(croce) > 1e-3 else (a + b) / 2
            m = (j + 1) % n
            while True:
                fuori[m] = q
                if m == i:
                    break
                m = (m + 1) % n
        persi = [i for i in vivi if (fuori[(i + 1) % n] - fuori[i]).dot(lati[i]) < -1e-7]
        if not persi or len(vivi) - len(persi) < 3:
            return [tuple(v) for v in fuori]
        peggio = min(persi, key=lambda i: (fuori[(i + 1) % n] - fuori[i]).dot(lati[i]))
        vivi.remove(peggio)


def specchio(destra):
    """Profilo (x, y) simmetrico dalla sola metà destra, dal basso in alto."""
    return list(destra) + [(-x, y) for x, y in reversed(destra)]


def strati(anelli, chiudi=True):
    """Solido da anelli con lo stesso numero di punti."""
    bm = bmesh.new()
    righe = [[bm.verts.new(v) for v in s] for s in anelli]
    n = len(righe[0])
    for a, b in zip(righe, righe[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    if chiudi:
        bm.faces.new(righe[0][::-1])
        bm.faces.new(righe[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    return dritto(bm)


def prisma_x(profilo, larghezza, smusso=1.0, x=0.0):
    """Profilo (z, y) estruso lungo X."""
    p = antiorario(profilo)
    h = larghezza / 2
    piani = [(-h, smusso), (-h + smusso, 0), (h - smusso, 0), (h, smusso)] if smusso > 0 else [(-h, 0), (h, 0)]
    return strati([[(x + q, y, z) for z, y in (stringi(p, d) if d else p)] for q, d in piani])


def prisma_z(profilo, z0, z1, smusso=1.0):
    """Profilo (x, y) estruso lungo Z."""
    p = antiorario(profilo)
    piani = [(z0, smusso), (z0 + smusso, 0), (z1 - smusso, 0), (z1, smusso)] if smusso > 0 else [(z0, 0), (z1, 0)]
    return strati([[(x, y, q) for x, y in (stringi(p, d) if d else p)] for q, d in piani])


def scatola(x0, x1, y0, y1, z0, z1, smusso=0.0):
    return prisma_x([(z0, y0), (z1, y0), (z1, y1), (z0, y1)], x1 - x0, smusso, (x0 + x1) / 2)


def raccordo(sezioni):
    """Sezioni [(z, profilo xy)] con lo stesso numero di punti."""
    return strati([[(x, y, z) for x, y in p] for z, p in sezioni])


def superellisse(rx, ry, n, potenza=2.6):
    fuori = []
    for i in range(n):
        a = math.tau * (i + 0.5) / n
        c, s = math.cos(a), math.sin(a)
        fuori.append((math.copysign(abs(c) ** (2 / potenza), c) * rx, math.copysign(abs(s) ** (2 / potenza), s) * ry))
    return fuori


def tornio(punti, n, centro=(0, 0, 0), asse="z"):
    """Solido di rivoluzione da punti (posizione sull'asse, raggio). Porta già le sue UV, srotolate."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("uv")
    fatto = bm.faces.layers.int.new("uv_pronte")
    verso = {"z": lambda t, a, b: (a, b, t), "x": lambda t, a, b: (t, a, b), "y": lambda t, a, b: (b, t, a)}[asse]
    def posto(t, r, i):
        ang = math.tau * i / n
        v = verso(t, math.cos(ang) * r, math.sin(ang) * r)
        return (v[0] + centro[0], v[1] + centro[1], v[2] + centro[2])
    anelli = []
    for t, r in punti:
        anelli.append([bm.verts.new(posto(t, r, i)) for i in range(n)] if r > 0 else [bm.verts.new(posto(t, 0, 0))])
    lungo = 0.0
    for k in range(len(punti) - 1):
        (t0, r0), (t1, r1) = punti[k], punti[k + 1]
        passo = math.hypot(t1 - t0, r1 - r0)
        disco = abs(t1 - t0) < abs(r1 - r0) * 0.5
        rm = max(r0, r1)
        a, b = anelli[k], anelli[k + 1]
        for i in range(n):
            j = (i + 1) % n
            v = [a[i], a[j], b[j], b[i]] if r0 and r1 else ([a[i], a[j], b[0]] if r0 else [a[0], b[j], b[i]])
            f = bm.faces.new(v)
            f[fatto] = 1
            # I dischi restano piani, il resto si srotola.
            for l in f.loops:
                q = k if l.vert in a else k + 1
                rr = punti[q][1]
                idx = (i if l.vert in (a[i % len(a)], b[i % len(b)]) else j)
                if not rr:
                    idx = i + 0.5
                if disco:
                    ang = math.tau * idx / n
                    l[uv].uv = (math.cos(ang) * rr + 500 * (k + 1), math.sin(ang) * rr)
                else:
                    g = i + 1 if idx == j and j == 0 else idx
                    l[uv].uv = (math.tau * rm * g / n, lungo + (passo if q == k + 1 else 0) + 2000)
        lungo += passo + (0 if not disco else 50)
    if punti[0] == punti[-1]:
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    return dritto(bm)


def asta(z0, z1, r, n, x=0.0, y=0.0, smusso=0.8):
    return tornio([(z0, 0), (z0, r - smusso), (z0 + smusso, r), (z1 - smusso, r), (z1, r - smusso), (z1, 0)], n, (x, y, 0))


def nastro(punti, larghezza, spessore, passi=4, smusso=0.6):
    """Fascia a sezione rettangolare lungo una curva (z, y): ponticello, grilletto."""
    p = [Vector((z, y)) for z, y in punti]
    fine = []
    for i in range(len(p) - 1):
        a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, len(p) - 1)]
        for s in range(passi):
            t = s / passi
            fine.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    fine.append(p[-1])
    anelli = []
    m = len(fine)
    for i, c in enumerate(fine):
        d = (fine[min(i + 1, m - 1)] - fine[max(i - 1, 0)]).normalized()
        nn = Vector((-d.y, d.x))
        sp = spessore(i / (m - 1)) if callable(spessore) else spessore
        sez = arro([(-larghezza / 2, -sp / 2), (larghezza / 2, -sp / 2), (larghezza / 2, sp / 2), (-larghezza / 2, sp / 2)], smusso, 1)
        anelli.append([(u, (c + nn * v).y, (c + nn * v).x) for u, v in sez])
    return strati(anelli)


def sposta(bm, x=0.0, y=0.0, z=0.0, rx=0.0, ry=0.0, rz=0.0, perno=(0, 0, 0)):
    p = Matrix.Translation(Vector(perno))
    rot = Matrix.Rotation(math.radians(rx), 4, "X") @ Matrix.Rotation(math.radians(ry), 4, "Y") @ Matrix.Rotation(math.radians(rz), 4, "Z")
    bmesh.ops.transform(bm, matrix=Matrix.Translation((x, y, z)) @ p @ rot @ p.inverted(), verts=bm.verts)
    return bm


def _oggetto(bm, nome):
    m = bpy.data.meshes.new(nome)
    bm.to_mesh(m)
    o = bpy.data.objects.new(nome, m)
    bpy.context.scene.collection.objects.link(o)
    return o


def taglia(bm, *utensili, modo="DIFFERENCE"):
    """Toglie dal pezzo gli utensili, uno alla volta."""
    if not utensili:
        return bm
    o = _oggetto(bm, "pezzo")
    bm.free()
    altri = []
    for u in utensili:
        t = _oggetto(u, "utensile")
        u.free()
        altri.append(t)
        mod = o.modifiers.new("taglio", "BOOLEAN")
        mod.operation = modo
        mod.solver = "MANIFOLD"
        mod.object = t
    bpy.context.view_layer.update()
    val = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    m = bpy.data.meshes.new_from_object(val)
    fuori = bmesh.new()
    fuori.from_mesh(m)
    bpy.data.meshes.remove(m)
    for x in [o] + altri:
        d = x.data
        bpy.data.objects.remove(x)
        bpy.data.meshes.remove(d)
    if len(fuori.faces) == 0:
        raise RuntimeError("taglio non riuscito")
    bmesh.ops.dissolve_limit(fuori, angle_limit=math.radians(0.5), verts=fuori.verts, edges=fuori.edges, delimit={"UV"})
    bmesh.ops.remove_doubles(fuori, verts=fuori.verts, dist=0.01)
    return dritto(fuori)


def triangola(bm):
    """In triangoli, senza le schegge che i tagli lasciano nei poligoni: nella cottura sarebbero righe nere."""
    bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="BEAUTY")
    return bm
