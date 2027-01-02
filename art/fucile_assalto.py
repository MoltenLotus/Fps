"""Crea il fucile d'assalto: modello, cottura delle texture ed esportazione. Serve il modulo bpy
di Blender (5.x); per giocare, provare ed esportare il gioco non serve nulla di questo.

    python art/fucile_assalto.py LAVORO [--lato 2048] [--campioni 48] [--solo-colori] [--anteprima]

LAVORO è una cartella fuori dal progetto per i risultati intermedi. I file del gioco finiscono in
client/modelli/. Con --solo-colori si rifanno le texture dai dati già cotti; con --anteprima si
disegna soltanto la versione dettagliata, senza scrivere nel progetto.
"""
import argparse
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import forme  # noqa: E402  (porta con sé bpy)
import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import disegno_assalto  # noqa: E402
import tinte  # noqa: E402

USCITA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "client", "modelli")
ANGOLO = math.radians(50)  # Oltre questo angolo lo spigolo è netto e divide le isole.
SPORGE = 0.0016  # Da dove partono i raggi della cottura, fuori dalla superficie.


def scena():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.use_denoising = False
    s.unit_settings.system = "METRIC"
    w = bpy.data.worlds.new("mondo")
    s.world = w
    return s


# --- Materiali della versione dettagliata ---

def materiale(nome):
    """Un'unica uscita a emissione, che cambia a seconda di che cosa si cuoce (`uscita()`)."""
    t = tinte.MATERIALI[nome]
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N, L = nt.nodes.new, nt.links.new
    geo = N("ShaderNodeNewGeometry")
    # Spigoli arrotondati: bastano questi, il modello dettagliato li ha vivi.
    smusso = N("ShaderNodeBevel")
    smusso.samples = 8
    smusso.inputs["Radius"].default_value = t["raggio"] * 0.001
    largo = N("ShaderNodeBevel")
    largo.samples = 8
    largo.inputs["Radius"].default_value = 0.0011
    # Grana della superficie.
    pos = N("ShaderNodeTexCoord")
    gr = N("ShaderNodeTexNoise")
    gr.inputs["Scale"].default_value = 1000.0 / t["grana"]
    gr.inputs["Detail"].default_value = 1.5
    L(pos.outputs["Object"], gr.inputs["Vector"])
    bump = N("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 1.0
    bump.inputs["Distance"].default_value = t["rilievo"] * 0.001
    if t["trama"] == "punte":
        # Zigrinatura: piccole cupole fitte.
        vo = N("ShaderNodeTexVoronoi")
        vo.inputs["Scale"].default_value = 1000.0 / t["grana"]
        vo.inputs["Randomness"].default_value = 0.35
        L(pos.outputs["Object"], vo.inputs["Vector"])
        r = N("ShaderNodeMapRange")
        r.interpolation_type = "SMOOTHSTEP"
        for i, v in ((1, 0.18), (2, 0.55), (3, 1.0), (4, 0.0)):
            r.inputs[i].default_value = v
        L(vo.outputs["Distance"], r.inputs[0])
        L(r.outputs[0], bump.inputs["Height"])
    else:
        L(gr.outputs[0], bump.inputs["Height"])
    L(smusso.outputs[0], bump.inputs["Normal"])

    def punto(a, b):
        d = N("ShaderNodeVectorMath")
        d.operation = "DOT_PRODUCT"
        L(a, d.inputs[0])
        L(b, d.inputs[1])
        return d.outputs["Value"]

    def unisci(r, g, b):
        c = N("ShaderNodeCombineColor")
        for k, v in enumerate((r, g, b)):
            if isinstance(v, (int, float)):
                c.inputs[k].default_value = v
            else:
                L(v, c.inputs[k])
        return c.outputs[0]

    def occlusione(d):
        a = N("ShaderNodeAmbientOcclusion")
        a.samples = 8
        a.inputs["Distance"].default_value = d
        return a.outputs["AO"]

    def rumore(scala, dettaglio, stira=(1, 1, 1)):
        q = N("ShaderNodeMapping")
        q.inputs["Scale"].default_value = stira
        L(pos.outputs["Object"], q.inputs["Vector"])
        r = N("ShaderNodeTexNoise")
        r.inputs["Scale"].default_value = scala
        r.inputs["Detail"].default_value = dettaglio
        L(q.outputs[0], r.inputs["Vector"])
        return r.outputs[0]

    # Quanto la normale smussata si stacca dalla faccia; il segno lo dà la convessità.
    convesso = N("ShaderNodeAmbientOcclusion")
    convesso.samples = 8
    convesso.inside = True
    convesso.inputs["Distance"].default_value = 0.0016
    uscite = {
        "ombre": unisci(occlusione(0.045), occlusione(0.010), occlusione(0.0025)),
        "spigoli": unisci(punto(largo.outputs[0], geo.outputs["True Normal"]), convesso.outputs["AO"], 0.0),
        "numero": unisci(list(tinte.MATERIALI).index(nome) / 16.0, 0.0, 1.0),
        "rumori": unisci(rumore(28, 3), rumore(420, 2), rumore(60, 4, (1, 0.06, 1.6))),
    }
    em = N("ShaderNodeEmission")
    out = N("ShaderNodeOutputMaterial")
    bs = N("ShaderNodeBsdfPrincipled")
    bs.inputs["Base Color"].default_value = (*tinte.lineare(t["colore"]), 1)
    bs.inputs["Roughness"].default_value = t["ruvido"]
    bs.inputs["Metallic"].default_value = t["metallo"]
    L(bump.outputs[0], bs.inputs["Normal"])
    L(bs.outputs[0], out.inputs[0])
    return m, {k: (nt, em, out, v) for k, v in uscite.items()} | {"normali": (nt, bs, out, None)}


def uscita(tavola, quale):
    for prese in tavola.values():
        nt, nodo, out, v = prese[quale]
        if v is not None:
            nt.links.new(v, nodo.inputs["Color"])
        nt.links.new(nodo.outputs[0], out.inputs[0])


# --- Oggetti ---

def oggetto(nome, pezzi, materiali=None):
    """Unisce i pezzi in un oggetto, negli assi di Blender."""
    me = bpy.data.meshes.new(nome)
    tot = bmesh.new()
    for bm, mat in pezzi:
        t = bpy.data.meshes.new("t")
        bm.to_mesh(t)
        prima = len(tot.faces)
        tot.from_mesh(t)
        bpy.data.meshes.remove(t)
        if materiali is not None:
            if materiali[mat][0].name not in me.materials:
                me.materials.append(materiali[mat][0])
            i = me.materials.find(materiali[mat][0].name)
            tot.faces.ensure_lookup_table()
            for f in tot.faces[prima:]:
                f.material_index = i
    bmesh.ops.transform(tot, matrix=forme.ASSI, verts=tot.verts)
    tot.to_mesh(me)
    tot.free()
    o = bpy.data.objects.new(nome, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def dettagliato():
    """Un oggetto per gruppo di cottura. Restituisce {gruppo: oggetto} e i materiali."""
    tavola = {n: materiale(n) for n in tinte.MATERIALI}
    gruppi = {}
    parti = {}
    for bm, mat, g, parte, _, _ in disegno_assalto.costruisci("alto"):
        gruppi.setdefault(g, []).append((bm, mat))
        parti[g] = parte
    fatti = {}
    for g, pezzi in gruppi.items():
        pezzi = [(forme.triangola(bm), mat) for bm, mat in pezzi]
        o = oggetto("alto_" + g, pezzi, tavola)
        o.data.shade_smooth()
        o.data.set_sharp_from_angle(angle=math.radians(24))
        o["parte"] = parti[g]
        fatti[g] = o
    return fatti, {n: v[1] for n, v in tavola.items()}


def nascoste(ogg, chiusi, raggi=160):
    """Quanto si vede l'esterno da ogni faccia di `ogg`, da 0 a 1. A zero non servono né triangoli né texture."""
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new()
    for c in chiusi:
        bm.from_mesh(c.data)
    albero = BVHTree.FromBMesh(bm, epsilon=0.0)
    bm.free()
    dirs = []
    for i in range(raggi):
        y = 1 - 2 * (i + 0.5) / raggi
        a = i * 2.399963
        r = math.sqrt(1 - y * y)
        dirs.append(Vector((math.cos(a) * r, y, math.sin(a) * r)))
    aperte = []
    me = ogg.data
    for p in me.polygons:
        n = p.normal
        v = [me.vertices[i].co for i in p.vertices]
        c = p.center
        prove = [c] + [c.lerp(q, 0.9) for q in v] + [(v[i] + v[i - 1]) / 2 * 0.9 + c * 0.1 for i in range(len(v))] + [c.lerp(q, 0.5) for q in v]
        massimo = 0.0
        utili = [d for d in dirs if d.dot(n) > 0.05]
        for q in prove:
            da = q + n * 0.00012
            liberi = sum(1 for d in utili if albero.ray_cast(da, d, 2.0)[0] is None)
            massimo = max(massimo, liberi / len(utili))
        aperte.append(massimo)
    return aperte


def isole(bm, densita, zona, aperte):
    """UV per pezzo: i solidi di rivoluzione hanno già le loro, il resto si divide in isole quasi piane.
    Ciò che si vede poco (interni, lato destro, sotto) riceve meno pixel."""
    uv = bm.loops.layers.uv["uv"]
    pronte = bm.faces.layers.int["uv_pronte"]
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    for f in bm.faces:
        if f[pronte]:
            k = densita * (1.0 if max(aperte) > 0.3 else 0.5)
            for l in f.loops:
                l[uv].uv *= k
    liberi = sorted((f for f in bm.faces if not f[pronte]), key=lambda f: -f.calc_area())
    visti = set()
    n_isola = zona
    for seme in liberi:
        if seme in visti:
            continue
        n0 = seme.normal.copy()
        isola, coda = [], [seme]
        visti.add(seme)
        while coda:
            f = coda.pop()
            isola.append(f)
            for e in f.edges:
                if not e.smooth or len(e.link_faces) != 2:
                    continue
                for g in e.link_faces:
                    if g not in visti and not g[pronte] and g.normal.dot(n0) > 0.60:
                        visti.add(g)
                        coda.append(g)
        su = Vector((0, 1, 0)) if abs(n0.y) < 0.8 else Vector((0, 0, 1))
        u = su.cross(n0).normalized()
        v = n0.cross(u)
        k = densita
        k *= 0.35 if max(aperte[f.index] for f in isola) < 0.25 else 1.0
        k *= 0.72 if n0.x > 0.7 else 0.6 if n0.z < -0.7 else 1.0
        for f in isola:
            for l in f.loops:
                # Ogni isola parte lontana dalle altre: chi le impacchetta le riconosce dai bordi.
                l[uv].uv = (l.vert.co.dot(u) * 1000 * k, l.vert.co.dot(v) * 1000 * k + n_isola * 3000)
        n_isola += 1
    return n_isola


def leggeri(q):
    """La versione da gioco: un oggetto per pezzo, con UV non ancora impacchettate."""
    fuori = []
    primi = set()
    for bm, mat, g, parte, d, copia in disegno_assalto.costruisci(q):
        if not bm.loops.layers.uv.get("uv"):
            bm.loops.layers.uv.new("uv")
        if not bm.faces.layers.int.get("uv_pronte"):
            bm.faces.layers.int.new("uv_pronte")
        bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="FIXED", ngon_method="BEAUTY")
        bm.normal_update()
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < ANGOLO
        ripete = copia is not None and copia[0] in primi
        if copia is not None:
            primi.add(copia[0])
        fuori.append([bm, mat, g, parte, d * (0.36 if q == "leggero" else 1.0), copia, ripete])
    return fuori


def prepara(alti):
    """Oggetti da gioco pronti per la cottura: {(versione, parte): [oggetti]}."""
    tutti = []
    zona = 1
    for q in ("gioco", "leggero"):
        pezzi = leggeri(q)
        ogg = []
        for bm, mat, g, parte, d, copia, ripete in pezzi:
            o = oggetto("%s_%s" % (q, g), [(bm, mat)])
            o["gruppo"], o["parte"], o["versione"], o["punto"] = g, parte, q, mat == "punto"
            o["tipo"], o["z"], o["ripete"], o["densita"] = copia[0] if copia else "", copia[1] * 0.001 if copia else 0.0, ripete, d
            ogg.append(o)
        via = 0
        for o in ogg:
            if o["punto"]:
                continue
            # Il caricatore si stacca e l'otturatore scorre: contano solo le parti dello stesso gruppo.
            if o["parte"] == "corpo":
                chiusi = [x for x in ogg if x["parte"] == "corpo" and not x["punto"]]
            else:
                chiusi = [x for x in ogg if x["parte"] == o["parte"]]
            aperte = nascoste(o, chiusi)
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bm.faces.ensure_lookup_table()
            if not o["ripete"]:
                zona = isole(bm, o["densita"], zona, aperte)
            if o["ripete"] or not o["tipo"]:  # I modelli dei pezzi ripetuti restano interi.
                fuori = [bm.faces[i] for i, quanto in enumerate(aperte) if quanto == 0]
                via += len(fuori)
                bmesh.ops.delete(bm, geom=fuori, context="FACES")
            bm.to_mesh(o.data)
            bm.free()
        print("  %s: tolte %d facce mai visibili" % (q, via))
        tutti += [o for o in ogg if len(o.data.polygons)]
    for o in tutti:
        m = o.modifiers.new("normali", "WEIGHTED_NORMAL")
        m.mode = "FACE_AREA"
        m.weight = 60
        m.keep_sharp = True
        bpy.context.view_layer.objects.active = o
        with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
            bpy.ops.object.modifier_apply(modifier=m.name)
    return tutti


def impacchetta(ogg, margine):
    """Tutte le isole, di tutte le versioni, in un quadrato solo."""
    bpy.ops.object.select_all(action="DESELECT")
    scelti = [o for o in ogg if not o["punto"] and not o["ripete"]]
    for o in scelti:
        o.select_set(True)
        # UV da millimetri a una scala comoda, poi decide l'impacchettatore.
        d = o.data.uv_layers["uv"].uv
        a = np.empty(len(d) * 2, np.float32)
        d.foreach_get("vector", a)
        d.foreach_set("vector", a * 0.001)
    bpy.context.view_layer.objects.active = scelti[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, rotate_method="CARDINAL", scale=True, merge_overlap=False, margin_method="FRACTION", margin=margine, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    # I pezzi ripetuti prendono le coordinate del loro modello.
    primi = {o["tipo"]: o for o in scelti if o["tipo"]}
    for o in ogg:
        if o["ripete"]:
            m = primi[o["tipo"]]
            tavola = impronta(m)
            uv = o.data.uv_layers["uv"].uv
            for chiave, anello in impronta(o).items():
                uv[anello].vector = m.data.uv_layers["uv"].uv[tavola[chiave]].vector


def impronta(o):
    """{(faccia, vertice) rispetto al pezzo: indice nelle UV}."""
    me = o.data
    tondo = lambda p: (round(p.x * 2e4), round((p.y + o["z"]) * 2e4), round(p.z * 2e4))
    return {(tondo(p.center), tondo(me.vertices[me.loops[i].vertex_index].co)): i for p in me.polygons for i in p.loop_indices}


# --- Cottura ---

def cuoci(alti, prese, ogg, lavoro, lato, campioni):
    s = bpy.context.scene
    s.render.bake.use_selected_to_active = True
    s.render.bake.cage_extrusion = SPORGE
    s.render.bake.margin = 0
    s.render.bake.use_clear = False
    s.render.bake.normal_space = "TANGENT"
    s.render.bake.normal_g = "POS_Y"
    s.cycles.max_bounces = 0
    tela = bpy.data.materials.new("tela")
    tela.use_nodes = True
    nodo = tela.node_tree.nodes.new("ShaderNodeTexImage")
    tela.node_tree.nodes.active = nodo
    for o in ogg:
        o.hide_render = True
    ogg = [o for o in ogg if not o["punto"] and not o["ripete"]]
    for o in ogg:
        o.data.materials.clear()
        o.data.materials.append(tela)
    dati = {}
    parti = {"corpo": ("corpo",), "caricatore": ("caricatore",), "otturatore": ("corpo", "otturatore")}
    passate = [("numero", 1), ("spigoli", campioni), ("rumori", 4), ("ombre", campioni * 2), ("normali", campioni)]
    for nome, n in passate:
        t0 = time.time()
        im = bpy.data.images.new(nome, lato, lato, alpha=True, float_buffer=True, is_data=True)
        im.generated_color = (0, 0, 0, 0)
        nodo.image = im
        uscita(prese, nome)
        s.cycles.samples = n
        for o in ogg:
            g = o["gruppo"]
            leggero = o["versione"] == "leggero"
            visti = parti[o["parte"]]
            for h, a in alti.items():
                a.hide_render = a["parte"] not in visti
                # Da lontano le aperture sono solo disegnate: dietro serve ciò che si intravede.
                a.select_set(h == g or leggero and h in VICINI.get(g, ()))
                if a.select_get():
                    a.hide_render = False
            o.hide_render = False
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            s.render.bake.max_ray_distance = 0.0 if leggero else 0.005
            bpy.ops.object.bake(type="NORMAL" if nome == "normali" else "EMIT")
            o.select_set(False)
            o.hide_render = True
        a = np.empty(lato * lato * 4, np.float32)
        im.pixels.foreach_get(a)
        dati[nome] = a.reshape(lato, lato, 4)
        print("  cottura %s: %.0f s" % (nome, time.time() - t0), flush=True)
    np.savez(os.path.join(lavoro, "cottura.npz"), **{k: v[..., :3].astype(np.float16) for k, v in dati.items()}, copertura=dati["numero"][..., 2] > 0.5, maschera=maschera(ogg, lato))


VICINI = {"paramano": ("canna", "tubo_gas"), "castello": ("otturatore",), "telaio": (), "svasatura": ("telaio",)}


def maschera(ogg, lato):
    """Pixel coperti da almeno un triangolo; segnala quelli coperti due volte."""
    quante = np.zeros((lato, lato), np.uint8)
    for o in ogg:
        me = o.data
        uv = me.uv_layers["uv"].uv
        for p in me.polygons:
            t = np.array([uv[i].vector for i in p.loop_indices]) * lato
            x0, y0 = np.maximum(np.floor(t.min(0)).astype(int), 0)
            x1, y1 = np.minimum(np.ceil(t.max(0)).astype(int) + 1, lato)
            if x1 <= x0 or y1 <= y0:
                continue
            X, Y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
            a, b, c = t
            d = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
            if abs(d) < 1e-9:
                continue
            u = ((b[0] - X) * (c[1] - Y) - (b[1] - Y) * (c[0] - X)) / d
            v = ((c[0] - X) * (a[1] - Y) - (c[1] - Y) * (a[0] - X)) / d
            dentro = (u > 1e-4) & (v > 1e-4) & (1 - u - v > 1e-4)
            quante[y0:y1, x0:x1] += dentro.astype(np.uint8)
    print("  atlante coperto al %.0f%%, pixel sovrapposti %d" % (100 * (quante > 0).mean(), int((quante > 1).sum())))
    return quante > 0


# --- Esportazione ---

NOMI = {("gioco", "corpo"): "corpo", ("gioco", "caricatore"): "caricatore", ("gioco", "otturatore"): "otturatore"}


def esporta(ogg, percorso):
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    mat = {False: bpy.data.materials.new("fucile"), True: bpy.data.materials.new("punto")}
    finali = {}
    for o in ogg:
        o.data.materials.clear()
        o.data.materials.append(mat[bool(o["punto"])])
        finali.setdefault(NOMI.get((o["versione"], o["parte"]), "leggero"), []).append(o)
    radice = []
    for nome, lista in finali.items():
        bpy.ops.object.select_all(action="DESELECT")
        lista.sort(key=lambda o: bool(o["punto"]))
        for o in lista:
            o.select_set(True)
        bpy.context.view_layer.objects.active = lista[0]
        if len(lista) > 1:
            bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        o.name = o.data.name = nome
        for a in [a.name for a in o.data.attributes if a.name == "uv_pronte"]:
            o.data.attributes.remove(o.data.attributes[a])
        radice.append(o)
        print("  %s: %d triangoli, %d materiali" % (nome, sum(len(p.vertices) - 2 for p in o.data.polygons), len(o.data.materials)))
    for nome, p in disegno_assalto.PUNTI.items():
        v = bpy.data.objects.new("punto_" + nome, None)
        bpy.context.scene.collection.objects.link(v)
        v.location = forme.ASSI @ Vector(p)
        radice.append(v)
    bpy.ops.object.select_all(action="DESELECT")
    for o in radice:
        o.hide_render = False
        o.select_set(True)
        for chiave in list(o.keys()):
            del o[chiave]
    bpy.ops.export_scene.gltf(filepath=percorso, export_format="GLB", use_selection=True, export_apply=False, export_tangents=True, export_normals=True,
                              export_texcoords=True, export_materials="EXPORT", export_image_format="NONE", export_vertex_color="NONE", export_animations=False, export_yup=True, export_extras=False)


# --- Anteprima ---

def anteprima(lavoro):
    s = bpy.context.scene
    s.cycles.samples = 24
    s.cycles.max_bounces = 3
    s.cycles.use_denoising = True
    s.render.resolution_x, s.render.resolution_y = 1280, 720
    s.view_settings.view_transform = "Standard"
    s.world.use_nodes = True
    nt = s.world.node_tree
    nt.nodes.clear()
    cielo = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (0.12, 0.13, 0.14, 1)
    ramp.color_ramp.elements[1].color = (0.65, 0.72, 0.8, 1)
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[1].position = 0.75
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs[1].default_value = -1
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs[1].default_value = 0.9
    wo = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(cielo.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs[2], mr.inputs[0])
    nt.links.new(mr.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs[0])
    nt.links.new(bg.outputs[0], wo.inputs[0])
    sole = bpy.data.objects.new("sole", bpy.data.lights.new("sole", "SUN"))
    sole.data.energy = 3.0
    sole.data.angle = 0.05
    sole.rotation_euler = (math.radians(40), 0, math.radians(-35))
    s.collection.objects.link(sole)
    cam = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    cam.data.clip_start = 0.01
    s.collection.objects.link(cam)
    s.camera = cam
    G = lambda x, y, z: Vector((x, -z, y))  # Metri, assi del gioco.
    viste = {"sinistra": (G(-1.5, 0.06, -0.14), G(0, 0.02, -0.14), 30), "destra": (G(1.5, 0.06, -0.14), G(0, 0.02, -0.14), 30),
             "fianco": (G(-0.106, 0.166, 0.315), G(-0.106 + 0.03, 0.166 - 0.05, -1), 80), "mira": (G(0, 0.121, 0.115), G(0, 0.121, -1), 80),
             "tre_quarti": (G(-0.42, 0.35, 0.42), G(0, 0.02, -0.10), 45), "finestra": (G(0.25, 0.10, -0.02), G(0.0, 0.045, -0.085), 28), "fronte": (G(0.5, 0.2, -0.95), G(0, 0.02, -0.16), 38)}
    scelte = os.environ.get("VISTE", "").split()
    for nome, (da, a, fov) in viste.items():
        if scelte and nome not in scelte:
            continue
        cam.location = da
        cam.rotation_euler = (a - da).to_track_quat("-Z", "Y").to_euler()
        cam.data.angle = math.radians(fov)
        s.render.filepath = os.path.join(lavoro, "anteprima_%s.png" % nome)
        bpy.ops.render.render(write_still=True)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("lavoro")
    p.add_argument("--lato", type=int, default=2048)
    p.add_argument("--campioni", type=int, default=48)
    p.add_argument("--solo-colori", action="store_true")
    p.add_argument("--anteprima", action="store_true")
    a = p.parse_args()
    os.makedirs(a.lavoro, exist_ok=True)
    os.makedirs(USCITA, exist_ok=True)
    dati = os.path.join(a.lavoro, "cottura.npz")
    if not a.solo_colori:
        scena()
        alti, prese = dettagliato()
        if a.anteprima:
            anteprima(a.lavoro)
            return
        ogg = prepara(alti)
        impacchetta(ogg, 4.0 / 2048)
        cuoci(alti, prese, ogg, a.lavoro, a.lato, a.campioni)
        esporta(ogg, os.path.join(USCITA, "fucile_assalto.glb"))
    tinte.componi(dati, USCITA, "fucile_assalto")


if __name__ == "__main__":
    main()
