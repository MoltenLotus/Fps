class_name WeaponModels
extends RefCounted
## Modelli delle armi, costruiti da codice una volta sola. Misure in metri; la canna guarda
## verso -Z e l'origine è in cima all'impugnatura. La chiave è `WeaponDef.model`; una chiave
## vuota o sconosciuta dà il modello predefinito. Per una forma nuova: una funzione in BUILDERS.
## Il fucile d'assalto è invece un file del progetto, creato da art/fucile_assalto.py; se manca o è
## rovinato, o se il giocatore lo preferisce, si usa quello vecchio costruito qui.

const METAL := 0
const POLY := 1
const GLASS := 2
const GLOW := 3
const RIFLE := 4 ## Fucile d'assalto: colore, normali e materiali stanno nelle texture...
const RIFLE_DOT := 5 ## ...tranne il punto rosso della mira.
const DEFAULT := "predefinita"

const RIFLE_KEY := "assalto"
const RIFLE_FILE := "res://client/modelli/fucile_assalto.glb"
const RIFLE_TEXTURES := "res://client/modelli/fucile_assalto_%s.png" ## colore, normali, orm.

const STEEL := Color("35383d")
const BLACK := Color("1f2124")
const DARK := Color("0c0d0f")
const POLYMER := Color("2b2d30")
const GREY := Color("4a4e53")
const WALNUT := Color("46301f")
const OLIVE := Color("585a45")
const BRASS := Color("8c6f3a")
const SHELL := Color("5a2320")


## Un modello pronto: parti mobili separate e punti di riferimento.
class Model:
	var key := ""
	var body: ArrayMesh ## Tutto ciò che non si muove.
	var magazine: ArrayMesh ## Null se l'arma si carica un colpo alla volta.
	var action: ArrayMesh ## Otturatore o pompa.
	var whole: ArrayMesh ## Tutto insieme e con meno dettagli, per le sagome.
	var muzzle := Vector3.ZERO
	var sight := Vector3.ZERO ## Fondo della linea di mira: parallela alla canna.
	var support := Vector3.ZERO ## Dove si appoggia la mano sinistra.
	var support_moves := false ## La mano sinistra segue l'azione (pompa).
	var magazine_at := Vector3.ZERO ## Dove la mano sinistra prende il caricatore o infila le cartucce.
	var action_travel := 0.0 ## Corsa all'indietro di `action`.
	var action_grip := Vector3.ZERO ## Dove la mano destra prende l'otturatore manuale.
	var bolt := false ## Otturatore a ripetizione manuale, tirato dalla mano destra.
	var butt := Vector3.ZERO ## Calcio, contro la spalla.
	var scope := 0.0 ## Raggio dell'oculare; 0 = niente cannocchiale.
	var eye := 0.2 ## Distanza dell'occhio dalla mira.
	var textured := false ## Viene da un file, con le sue texture.


static var old_rifle := false ## Scelta del giocatore (Settings.apply_rifle).
static var rifle_file := RIFLE_FILE ## Le prove li cambiano per far mancare modello o texture.
static var rifle_textures := RIFLE_TEXTURES

static var _cache := {}
static var _materials: Array[BaseMaterial3D] = []
static var _rifle: Model
static var _rifle_read := false ## Il file si legge una volta sola, anche se non va bene.


static func model(key: String) -> Model:
	key = resolve(key)
	if key == RIFLE_KEY and not old_rifle and _new_rifle() != null:
		return _rifle
	if not _cache.has(key):
		finish(shape(key))
	return _cache[key]


static func resolve(key: String) -> String:
	return key if BUILDERS.has(key) else DEFAULT


## Calcola tutto ciò che serve a disegnare la partita, così nessun cambio d'arma e nessun arrivo
## la fa scattare. Un modello dopo l'altro: più thread sulle stesse funzioni possono far cadere il
## motore (vedi SoundSynth in docs/architettura.md).
static func prepare(cfg: GameConfig) -> void:
	var jobs: Array[Callable] = []
	var ends: Array[Callable] = []
	var seen := {}
	for w in cfg.weapons:
		var key := resolve(w.model)
		if key == RIFLE_KEY and not old_rifle and _new_rifle() != null:
			continue
		if not seen.has(key) and not _cache.has(key):
			seen[key] = true
			jobs.append(shape.bind(key))
			ends.append(finish)
	BodyModel.enlist(jobs, ends)
	GloveModels.enlist(jobs, ends)
	for i in jobs.size():
		ends[i].call(jobs[i].call())


## Metallo, polimero, vetro, punto luminoso; poi il fucile d'assalto e il suo punto rosso.
static func materials() -> Array[BaseMaterial3D]:
	if _materials.is_empty():
		for v: Array in [[0.55, 0.42, 0.5], [0.0, 0.72, 0.35], [0.7, 0.12, 0.6], [0.0, 1.0, 0.0]]:
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.metallic = v[0]
			m.roughness = v[1]
			m.metallic_specular = v[2]
			_materials.append(m)
		_materials[GLOW].shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials.append(_rifle_material())
		var dot := StandardMaterial3D.new()
		dot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dot.albedo_color = Color("ff3b30")
		_materials.append(dot)
	return _materials


## Dimentica modelli letti e materiali: serve alle prove che cambiano i file.
static func forget_rifle() -> void:
	_rifle = null
	_rifle_read = false
	_materials = []


static func _rifle_texture(kind: String) -> Texture2D:
	var path := rifle_textures % kind
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Un file troncato si carica lo stesso, con i pixel sbagliati: si confronta la sua lunghezza con
## quella dei pixel compressi, mipmap comprese (un terzo in più).
static func _whole_texture(t: Texture2D, bytes_per_pixel: float) -> bool:
	if t is not CompressedTexture2D:
		return false
	var f := FileAccess.open((t as CompressedTexture2D).load_path, FileAccess.READ)
	return f != null and f.get_length() >= t.get_width() * t.get_height() * bytes_per_pixel * 4.0 / 3.0


## Le tre texture si leggono una volta per pixel: occlusione, ruvidità e metallo stanno in
## un'immagine sola. Il filtro anisotropo costerebbe più di tutto il resto dell'arma.
static func _rifle_material() -> ORMMaterial3D:
	var m := ORMMaterial3D.new()
	m.albedo_texture = _rifle_texture("colore")
	m.normal_enabled = true
	m.normal_texture = _rifle_texture("normali")
	m.orm_texture = _rifle_texture("orm")
	m.ao_enabled = true
	m.ao_light_affect = 0.55 # Le ombre negli incastri si vedono anche al sole.
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


## Il fucile del file, o null se non è utilizzabile.
static func _new_rifle() -> Model:
	if not _rifle_read:
		_rifle_read = true
		var problem := _read_rifle()
		if problem != "":
			_rifle = null
			push_warning("Fucile d'assalto nuovo non utilizzabile (%s): si usa quello vecchio." % problem)
	return _rifle


## Legge parti e punti d'uso; restituisce il problema trovato, vuoto se va tutto bene.
static func _read_rifle() -> String:
	if not ResourceLoader.exists(rifle_file):
		return "manca %s" % rifle_file
	var scene := load(rifle_file) as PackedScene
	var root := scene.instantiate() if scene != null else null
	if root == null:
		return "modello rovinato"
	var m := Model.new()
	m.key = RIFLE_KEY
	m.textured = true
	m.action_travel = 0.035
	m.eye = 0.17
	m.body = _rifle_part(root, "corpo")
	m.magazine = _rifle_part(root, "caricatore")
	m.action = _rifle_part(root, "otturatore")
	m.whole = _rifle_part(root, "leggero")
	var points := {}
	for name: String in ["volata", "mira", "appoggio", "caricatore", "calcio"]:
		var at := root.get_node_or_null("punto_" + name) as Node3D
		if at != null:
			points[name] = at.position
	root.free()
	if m.body == null or m.magazine == null or m.action == null or m.whole == null:
		return "parti mancanti"
	if points.size() < 5:
		return "punti d'uso mancanti"
	m.muzzle = points.volata
	m.sight = points.mira
	m.support = points.appoggio
	m.magazine_at = points.caricatore
	m.butt = points.calcio
	for kind: String in ["colore", "normali", "orm"]:
		if not _whole_texture(_rifle_texture(kind), 1.0 if kind == "normali" else 0.5):
			return "texture \"%s\" mancante o rovinata" % kind
	_rifle = m
	return ""


## Le superfici prendono il numero del loro materiale, come nei modelli costruiti dal codice.
static func _rifle_part(root: Node, name: String) -> ArrayMesh:
	var mi := root.get_node_or_null(name) as MeshInstance3D
	var mesh := mi.mesh as ArrayMesh if mi != null else null
	if mesh == null:
		return null
	for i in mesh.get_surface_count():
		if mesh.surface_get_name(i) in ["fucile", "punto"]:
			mesh.surface_set_name(i, str(RIFLE if mesh.surface_get_name(i) == "fucile" else RIFLE_DOT))
	return mesh


## Applica i materiali dati a un'istanza, superficie per superficie.
static func dress(mi: MeshInstance3D, mats: Array[BaseMaterial3D]) -> void:
	if mi.mesh != null:
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, mats[int(mi.mesh.surface_get_name(i))])


const BUILDERS := {"assalto": "_assalto", "pompa": "_pompa", "precisione": "_precisione", DEFAULT: "_predefinita"}


## Geometria di un modello: [Model, corpo, caricatore, azione, tutto insieme].
static func shape(key: String) -> Array:
	var m := Model.new()
	m.key = key
	var parts := [MeshKit.new(), MeshKit.new(), MeshKit.new(), MeshKit.new()]
	_shape(key, m, parts[0], parts[1], parts[2], true)
	parts[3].light = true
	_shape(key, m, parts[3], parts[3], parts[3], false)
	return [m] + parts.map(func(k: MeshKit) -> Array: return k.bake())


static func finish(shaped: Array) -> void:
	var m: Model = shaped[0]
	m.body = MeshKit.build(shaped[1])
	m.magazine = MeshKit.build(shaped[2])
	m.action = MeshKit.build(shaped[3])
	m.whole = MeshKit.build(shaped[4])
	_cache[m.key] = m


static func _shape(key: String, m: Model, body: MeshKit, mag: MeshKit, action: MeshKit, fine: bool) -> void:
	match BUILDERS[key]:
		"_assalto": _assalto(m, body, mag, action, fine)
		"_pompa": _pompa(m, body, mag, action, fine)
		"_precisione": _precisione(m, body, mag, action, fine)
		_: _predefinita(m, body, mag, action, fine)


static func _use(k: MeshKit, slot: int, color: Color) -> void:
	k.slot = slot
	k.color = color


static func _poly(coords: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		out.append(Vector2(coords[i], coords[i + 1]))
	return out


## Impugnatura a pistola con dorso e scanalature.
static func _grip(k: MeshKit, color: Color, fine: bool) -> void:
	_use(k, POLY, color)
	k.extrude(MeshKit.rounded(_poly([-0.018, 0.012, 0.024, 0.012, 0.030, -0.010, 0.058, -0.100, 0.052, -0.110, 0.018, -0.108, 0.013, -0.100, -0.010, -0.030]), 0.008), 0.031, 0.008)
	if fine:
		_use(k, POLY, color.darkened(0.25))
		for i in 5:
			var y := -0.036 - i * 0.012
			k.block(Vector3(0, y, 0.021 + i * 0.0036), Vector3(0.0318, 0.004, 0.022), 0.0008)


static func _trigger(k: MeshKit, z := -0.03) -> void:
	_use(k, METAL, BLACK)
	k.tube([Vector3(0, 0.004, z - 0.034), Vector3(0, -0.020, z - 0.031), Vector3(0, -0.028, z - 0.016), Vector3(0, -0.027, z + 0.004), Vector3(0, -0.016, z + 0.014)], [0.0028, 0.0028, 0.0028, 0.0028, 0.0028], 6, 1.0, 3)
	_use(k, METAL, GREY)
	k.tube([Vector3(0, 0.004, z - 0.003), Vector3(0, -0.008, z - 0.004), Vector3(0, -0.018, z - 0.009)], [0.003, 0.0028, 0.0022], 6, 1.0, 3)


## Slitta con tacche, da z0 (davanti) a z1.
static func _rail(k: MeshKit, z0: float, z1: float, y: float, fine: bool, width := 0.021) -> void:
	_use(k, METAL, BLACK)
	k.prism(_poly([-width * 0.36, y - 0.004, width * 0.36, y - 0.004, width * 0.36, y + 0.001, -width * 0.36, y + 0.001]), z0, z1, 0.0008)
	if not fine:
		k.block(Vector3(0, y + 0.003, (z0 + z1) * 0.5), Vector3(width, 0.005, z1 - z0), 0.001)
		return
	var n := int((z1 - z0) / 0.0105)
	for i in n:
		k.prism(_poly([-width * 0.5, y + 0.0022, -width * 0.36, y, width * 0.36, y, width * 0.5, y + 0.0022, width * 0.38, y + 0.0055, -width * 0.38, y + 0.0055]),
				z0 + 0.002 + i * 0.0105, z0 + 0.0082 + i * 0.0105, 0.0007)


static func _screw(k: MeshKit, at: Vector3, r := 0.0032) -> void:
	_use(k, METAL, GREY)
	for s: float in [-1.0, 1.0]:
		var keep := k.xf
		k.xf = k.xf * Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3(at.x * s, at.y, at.z))
		k.lathe(PackedVector2Array([Vector2(-0.002, r), Vector2(0.0008, r), Vector2(0.0014, r * 0.75), Vector2(0.0008, r * 0.45), Vector2(0.0008, 0)]), 8)
		k.xf = keep


## Freno di bocca con feritoie.
static func _brake(k: MeshKit, y: float, z0: float, z1: float, r: float, ports: int) -> void:
	_use(k, METAL, BLACK)
	k.pipe(Vector3(0, y, (z0 + z1) * 0.5), r, r * 0.5, z1 - z0, 0.002)
	var step := (z1 - z0) * 0.72 / ports
	for i in ports:
		_use(k, METAL, DARK)
		k.wear = 0.0
		k.block(Vector3(0, y, z0 + (z1 - z0) * 0.12 + step * (i + 0.5)), Vector3(r * 2.02, r * 0.9, step * 0.5), 0.0005, 0.002)
		k.wear = 0.16


static func _assalto(m: Model, k: MeshKit, mag: MeshKit, action: MeshKit, fine: bool) -> void:
	var bore := 0.046
	m.muzzle = Vector3(0, bore, -0.545)
	m.sight = Vector3(0, 0.121, -0.055)
	m.support = Vector3(0, 0.018, -0.285)
	m.magazine_at = Vector3(0, -0.09, -0.115)
	m.action_travel = 0.035
	m.butt = Vector3(0, 0.01, 0.262)
	m.eye = 0.17
	# Castello superiore e inferiore.
	_use(k, METAL, STEEL)
	k.extrude(MeshKit.rounded(_poly([-0.178, 0.022, -0.178, 0.074, 0.052, 0.074, 0.066, 0.064, 0.070, 0.022]), 0.005), 0.036, 0.004)
	_use(k, METAL, BLACK)
	k.extrude(MeshKit.rounded(_poly([-0.164, 0.024, -0.160, -0.034, -0.152, -0.040, -0.082, -0.036, -0.078, 0.000, 0.034, 0.000, 0.052, 0.008, 0.070, 0.010, 0.070, 0.024]), 0.004), 0.032, 0.004)
	if fine:
		_use(k, METAL, STEEL)
		for i in 4:
			k.block(Vector3(0, -0.006 - i * 0.008, -0.12), Vector3(0.0335, 0.0022, 0.058), 0.0006)
	# Finestra di espulsione, sportello, leve.
	_use(k, METAL, DARK)
	k.block(Vector3(0.0172, 0.051, -0.085), Vector3(0.003, 0.018, 0.062), 0.0004, 0.004)
	_use(k, METAL, GREY)
	k.block(Vector3(0.0188, 0.037, -0.085), Vector3(0.003, 0.006, 0.066), 0.001, 0.002)
	k.block(Vector3(-0.0168, 0.004, 0.012), Vector3(0.006, 0.005, 0.022), 0.0015, 0.002)
	k.block(Vector3(0.0168, 0.004, -0.066), Vector3(0.005, 0.009, 0.011), 0.0015, 0.002)
	_screw(k, Vector3(0.0162, 0.013, -0.148))
	_screw(k, Vector3(0.0162, 0.014, 0.056))
	_trigger(k)
	_grip(k, POLYMER, fine)
	# Paramano ottagonale con feritoie.
	var r := 0.0235
	var oct := PackedVector2Array()
	for i in 8:
		oct.append(Vector2(cos(PI / 8 + i * PI / 4), sin(PI / 8 + i * PI / 4)) * r * Vector2(1.0, 1.12) + Vector2(0, bore - 0.003))
	_use(k, POLY, POLYMER.lightened(0.05))
	k.prism(oct, -0.432, -0.176, 0.004)
	_use(k, POLY, DARK)
	k.wear = 0.0
	for i in 5:
		var z := -0.405 + i * 0.049
		k.block(Vector3(0, bore - 0.003, z + 0.008), Vector3(r * 1.86, 0.0095, 0.033), 0.0006, 0.004)
		if fine:
			for s: float in [-1.0, 1.0]:
				var keep := k.xf
				k.xf = Transform3D(Basis(Vector3.BACK, s * PI * 0.25), Vector3(0, bore - 0.003, z + 0.008))
				k.block(Vector3(0, 0, 0), Vector3(r * 1.98, 0.0075, 0.033), 0.0006, 0.003)
				k.xf = keep
	k.wear = 0.16
	# Canna, presa gas, freno di bocca.
	_use(k, METAL, GREY.darkened(0.15))
	k.lathe(PackedVector2Array([Vector2(-0.51, 0.0072), Vector2(-0.462, 0.0072), Vector2(-0.46, 0.0092), Vector2(-0.42, 0.0092)]), 14, Vector3(0, bore, 0))
	_use(k, METAL, BLACK)
	k.block(Vector3(0, bore + 0.006, -0.446), Vector3(0.022, 0.032, 0.022), 0.003, 0.004)
	_brake(k, bore, -0.548, -0.498, 0.0118, 3)
	# Slitta superiore e ottica olografica.
	_rail(k, -0.428, 0.045, 0.0755, fine)
	_use(k, METAL, BLACK)
	k.extrude(MeshKit.rounded(_poly([-0.088, 0.080, -0.088, 0.096, -0.020, 0.096, -0.010, 0.090, -0.010, 0.080]), 0.003), 0.030, 0.003)
	_use(k, METAL, STEEL)
	var frame := MeshKit.rounded(_poly([-0.019, 0.093, 0.019, 0.093, 0.019, 0.142, -0.019, 0.142]), 0.007)
	var gap := MeshKit.rounded(_poly([-0.0162, 0.0985, 0.0162, 0.0985, 0.0162, 0.1392, -0.0162, 0.1392]), 0.005)
	k.ring(frame, gap, -0.080, -0.046)
	_screw(k, Vector3(0.0152, 0.088, -0.032), 0.004)
	_use(k, GLOW, Color("ff3b30"))
	k.lathe(PackedVector2Array([Vector2(-0.0002, 0), Vector2(0, 0.0005)]), 10, Vector3(0, 0.121, -0.063))
	k.pipe(Vector3(0, 0.121, -0.063), 0.0050, 0.0046, 0.0002, 0.0, 24)
	# Calcio regolabile.
	_use(k, METAL, BLACK)
	k.rod(Vector3(0, 0.040, 0.125), 0.0145, 0.13, 0.002)
	_use(k, POLY, POLYMER)
	k.extrude(MeshKit.rounded(_poly([0.118, 0.060, 0.120, 0.022, 0.150, 0.018, 0.215, -0.028, 0.232, -0.062, 0.250, -0.064, 0.250, 0.066, 0.140, 0.066]), 0.007), 0.034, 0.007)
	_use(k, POLY, DARK)
	k.extrude(MeshKit.rounded(_poly([0.160, 0.024, 0.226, -0.020, 0.226, 0.024]), 0.005), 0.0348, 0.0006)
	_use(k, POLY, BLACK)
	k.extrude(MeshKit.rounded(_poly([0.249, -0.068, 0.262, -0.064, 0.264, 0.064, 0.249, 0.068]), 0.004), 0.036, 0.004)
	# Caricatore curvo.
	_use(mag, POLY, POLYMER.lightened(0.04))
	var curve := PackedVector2Array()
	var back := PackedVector2Array()
	for i in 9:
		var t := i / 8.0
		var c := Vector2(-0.121 - 0.036 * t * t, -0.012 - 0.163 * t)
		curve.append(c + Vector2(-0.030, -0.004 * t))
		back.append(c + Vector2(0.030, 0.008 * t))
	back.reverse()
	curve.append_array(back)
	mag.extrude(curve, 0.0245, 0.004)
	if fine:
		_use(mag, POLY, BLACK)
		for i in 5:
			var t := 0.36 + i * 0.13
			mag.block(Vector3(0, -0.012 - 0.163 * t, -0.121 - 0.036 * t * t), Vector3(0.0252, 0.0035, 0.046), 0.0006)
	_use(mag, POLY, BLACK)
	mag.xf = Transform3D(Basis(Vector3.RIGHT, 0.16), Vector3(0, -0.176, -0.157))
	mag.block(Vector3.ZERO, Vector3(0.029, 0.012, 0.070), 0.003, 0.003)
	mag.xf = Transform3D.IDENTITY
	# Otturatore visibile dalla finestra e leva di armamento.
	_use(action, METAL, Color("8d9197"))
	action.block(Vector3(0.0162, 0.051, -0.090), Vector3(0.0062, 0.014, 0.046), 0.001, 0.003)
	_use(action, METAL, BLACK)
	action.block(Vector3(0, 0.066, 0.064), Vector3(0.030, 0.006, 0.010), 0.002, 0.002)


static func _pompa(m: Model, k: MeshKit, _mag: MeshKit, action: MeshKit, fine: bool) -> void:
	var bore := 0.058
	m.muzzle = Vector3(0, bore, -0.665)
	m.sight = Vector3(0, 0.0905, -0.02)
	m.support = Vector3(0, 0.020, -0.385)
	m.support_moves = true
	m.magazine_at = Vector3(0, -0.012, -0.135)
	m.action_travel = 0.085
	m.butt = Vector3(0, -0.012, 0.335)
	m.eye = 0.20
	# Castello con dorso arrotondato.
	_use(k, METAL, STEEL)
	k.extrude(MeshKit.rounded(_poly([-0.212, 0.002, -0.212, 0.074, -0.202, 0.082, -0.010, 0.082, 0.022, 0.070, 0.036, 0.046, 0.036, 0.004, 0.020, -0.004, -0.196, -0.004]), 0.008), 0.038, 0.007)
	_use(k, METAL, DARK)
	k.block(Vector3(0.018, 0.054, -0.125), Vector3(0.004, 0.020, 0.072), 0.0005, 0.006)
	k.block(Vector3(0, -0.0032, -0.135), Vector3(0.024, 0.004, 0.082), 0.0005, 0.006)
	_use(k, METAL, Color("8d9197"))
	k.block(Vector3(0.0186, 0.054, -0.136), Vector3(0.0036, 0.015, 0.045), 0.001, 0.004)
	_screw(k, Vector3(0.0192, 0.016, -0.030))
	_screw(k, Vector3(0.0192, 0.014, -0.078))
	_trigger(k, -0.026)
	# Canna con bindella e serbatoio.
	_use(k, METAL, BLACK)
	k.pipe(Vector3(0, bore, -0.4375), 0.0118, 0.0092, 0.455, 0.0012, 18)
	k.block(Vector3(0, bore + 0.0145, -0.425), Vector3(0.0062, 0.0035, 0.425), 0.0008)
	if fine:
		for i in 14:
			k.block(Vector3(0, bore + 0.0115, -0.225 - i * 0.0305), Vector3(0.0045, 0.006, 0.009), 0.0005)
	_use(k, METAL, STEEL)
	k.rod(Vector3(0, 0.026, -0.395), 0.0128, 0.37, 0.002, 18)
	_use(k, METAL, BLACK)
	k.lathe(PackedVector2Array([Vector2(-0.606, 0), Vector2(-0.606, 0.0105), Vector2(-0.602, 0.0145), Vector2(-0.576, 0.0145), Vector2(-0.574, 0.0125)]), 18, Vector3(0, 0.026, 0))
	k.extrude(MeshKit.rounded(_poly([-0.568, 0.012, -0.568, 0.074, -0.552, 0.074, -0.552, 0.012]), 0.004), 0.020, 0.004)
	# Mirino a palo e tacca ad anello.
	k.extrude(_poly([-0.648, bore + 0.010, -0.642, 0.0895, -0.636, 0.0895, -0.622, bore + 0.010]), 0.0036, 0.0006)
	_use(k, GLOW, Color("f2efe4"))
	k.lathe(PackedVector2Array([Vector2(-0.001, 0.0014), Vector2(0.0006, 0.0012), Vector2(0.001, 0)]), 8, Vector3(0, 0.0893, -0.6355))
	_use(k, METAL, BLACK)
	k.block(Vector3(0, 0.0825, -0.018), Vector3(0.020, 0.005, 0.030), 0.001, 0.002)
	k.pipe(Vector3(0, 0.0915, -0.016), 0.0088, 0.0064, 0.005, 0.0008, 20)
	# Calcio in noce, con impugnatura a mezza pistola.
	_use(k, POLY, WALNUT)
	k.extrude(MeshKit.rounded(_poly([0.016, 0.060, 0.016, -0.006, 0.006, -0.022, 0.026, -0.060, 0.052, -0.066, 0.076, -0.040, 0.110, -0.030, 0.318, -0.094, 0.324, 0.040, 0.300, 0.050, 0.120, 0.046, 0.060, 0.040, 0.034, 0.058]), 0.016, 4), 0.036, 0.013)
	if fine:
		_use(k, POLY, WALNUT.darkened(0.35))
		for i in 6:
			k.block(Vector3(0, -0.022 - i * 0.006, 0.040 - i * 0.0005), Vector3(0.0366, 0.0018, 0.026), 0.0004)
	_use(k, POLY, BLACK)
	k.extrude(MeshKit.rounded(_poly([0.318, -0.096, 0.336, -0.092, 0.340, 0.034, 0.324, 0.044]), 0.005), 0.037, 0.006)
	# Cartucce di scorta sul fianco sinistro.
	_use(k, POLY, BLACK)
	k.block(Vector3(-0.0205, 0.036, -0.120), Vector3(0.005, 0.026, 0.128), 0.001, 0.003)
	for i in 5:
		var keep := k.xf
		k.xf = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.0290, 0.034, -0.172 + i * 0.026))
		_use(k, POLY, SHELL)
		k.lathe(PackedVector2Array([Vector2(-0.028, 0), Vector2(-0.028, 0.0085), Vector2(-0.026, 0.0098), Vector2(0.016, 0.0098)]), 12)
		_use(k, METAL, BRASS)
		k.lathe(PackedVector2Array([Vector2(0.016, 0.0101), Vector2(0.028, 0.0101), Vector2(0.028, 0.0112), Vector2(0.030, 0.0112), Vector2(0.030, 0)]), 12)
		k.xf = keep
	# Pompa.
	var shape := MeshKit.rounded(_poly([-0.0225, 0.010, -0.014, -0.001, 0.014, -0.001, 0.0225, 0.010, 0.0225, 0.044, 0.016, 0.050, -0.016, 0.050, -0.0225, 0.044]), 0.006)
	_use(action, POLY, WALNUT)
	action.prism(shape, -0.478, -0.302, 0.007)
	_use(action, POLY, WALNUT.darkened(0.4))
	action.wear = 0.05
	for i in 9:
		action.block(Vector3(0, 0.024, -0.462 + i * 0.018), Vector3(0.0462, 0.024, 0.0055), 0.0008, 0.002)
	_use(action, METAL, STEEL)
	action.block(Vector3(0.0125, 0.034, -0.255), Vector3(0.0035, 0.008, 0.10), 0.0008)
	action.block(Vector3(-0.0125, 0.034, -0.255), Vector3(0.0035, 0.008, 0.10), 0.0008)


static func _precisione(m: Model, k: MeshKit, mag: MeshKit, action: MeshKit, fine: bool) -> void:
	var bore := 0.052
	var axis := 0.122
	m.muzzle = Vector3(0, bore, -0.845)
	m.sight = Vector3(0, axis, 0.045)
	m.support = Vector3(0, -0.002, -0.315)
	m.magazine_at = Vector3(0, -0.05, -0.125)
	m.action_travel = 0.075
	m.action_grip = Vector3(0.050, 0.030, 0.004)
	m.bolt = true
	m.butt = Vector3(0, -0.005, 0.330)
	m.scope = 0.0205
	m.eye = 0.085
	# Culla monolitica.
	_use(k, POLY, OLIVE)
	k.extrude(MeshKit.rounded(_poly([-0.520, 0.016, -0.505, 0.040, -0.172, 0.044, 0.050, 0.040, 0.062, 0.026, 0.060, 0.004, 0.030, -0.002, -0.080, -0.004, -0.084, -0.020, -0.168, -0.024, -0.176, -0.010, -0.500, 0.002]), 0.007), 0.044, 0.009)
	_use(k, POLY, DARK)
	k.wear = 0.0
	for i in 6:
		k.block(Vector3(0, 0.020, -0.470 + i * 0.047), Vector3(0.0446, 0.011, 0.032), 0.0006, 0.005)
	k.wear = 0.16
	_grip(k, OLIVE.darkened(0.45), fine)
	_trigger(k)
	# Calcio scheletrato, poggiaguancia regolabile, calciolo.
	_use(k, POLY, OLIVE)
	k.extrude(MeshKit.rounded(_poly([0.046, 0.038, 0.046, 0.006, 0.130, 0.004, 0.290, 0.004, 0.290, 0.036]), 0.007), 0.032, 0.007)
	k.extrude(MeshKit.rounded(_poly([0.150, 0.010, 0.255, -0.070, 0.292, -0.078, 0.292, -0.050, 0.262, -0.048, 0.190, 0.010]), 0.006), 0.028, 0.006)
	k.extrude(MeshKit.rounded(_poly([0.272, 0.036, 0.272, -0.078, 0.304, -0.082, 0.304, 0.040]), 0.005), 0.034, 0.006)
	_use(k, POLY, OLIVE.darkened(0.3))
	k.extrude(MeshKit.rounded(_poly([0.110, 0.052, 0.118, 0.070, 0.250, 0.070, 0.256, 0.050]), 0.008), 0.038, 0.010)
	_use(k, METAL, GREY)
	for z: float in [0.145, 0.222]:
		k.block(Vector3(0, 0.044, z), Vector3(0.008, 0.022, 0.008), 0.001)
	_use(k, POLY, BLACK)
	k.extrude(MeshKit.rounded(_poly([0.312, -0.088, 0.332, -0.084, 0.334, 0.040, 0.312, 0.046]), 0.006), 0.036, 0.006)
	_use(k, METAL, GREY)
	k.block(Vector3(0, -0.020, 0.308), Vector3(0.014, 0.050, 0.010), 0.001)
	# Azione cilindrica e canna pesante.
	_use(k, METAL, STEEL)
	k.rod(Vector3(0, bore, -0.065), 0.0175, 0.225, 0.003, 20)
	_use(k, METAL, DARK)
	k.block(Vector3(0.0135, bore + 0.006, -0.080), Vector3(0.010, 0.014, 0.075), 0.0006, 0.005)
	_use(k, METAL, BLACK.lightened(0.05))
	k.lathe(PackedVector2Array([Vector2(-0.78, 0.0098), Vector2(-0.35, 0.0112), Vector2(-0.22, 0.0155), Vector2(-0.17, 0.0165)]), 20, Vector3(0, bore, 0))
	_brake(k, bore, -0.848, -0.772, 0.0165, 4)
	# Bipiede ripiegato sotto la culla.
	_use(k, METAL, BLACK)
	k.block(Vector3(0, -0.006, -0.488), Vector3(0.036, 0.018, 0.030), 0.003, 0.004)
	for s: float in [-1.0, 1.0]:
		k.rod(Vector3(s * 0.0165, -0.015, -0.390), 0.0052, 0.20, 0.0015, 10)
		k.rod(Vector3(s * 0.0165, -0.015, -0.282), 0.0072, 0.018, 0.003, 10)
	# Cannocchiale: obiettivo largo, torrette, oculare.
	_rail(k, -0.160, 0.030, 0.0705, fine)
	_use(k, METAL, BLACK)
	k.lathe(PackedVector2Array([Vector2(-0.247, 0.0245), Vector2(-0.262, 0.0245), Vector2(-0.262, 0.0282), Vector2(-0.258, 0.0290), Vector2(-0.205, 0.0290), Vector2(-0.168, 0.0152),
			Vector2(-0.040, 0.0152), Vector2(-0.018, 0.0215), Vector2(0.036, 0.0222), Vector2(0.040, 0.0225), Vector2(0.045, 0.0215), Vector2(0.045, m.scope), Vector2(0.036, m.scope)]), 28, Vector3(0, axis, 0))
	_use(k, METAL, STEEL)
	for z: float in [-0.142, -0.060]:
		k.pipe(Vector3(0, axis, z), 0.0188, 0.0150, 0.020, 0.0015, 20)
		k.block(Vector3(0, 0.092, z), Vector3(0.024, 0.036, 0.020), 0.002, 0.002)
		_screw(k, Vector3(0.0185, axis, z), 0.0028)
		_use(k, METAL, STEEL)
	k.block(Vector3(0, axis, -0.100), Vector3(0.036, 0.034, 0.034), 0.005, 0.006)
	for turn: Vector3 in [Vector3(-PI * 0.5, 0, 0), Vector3(0, PI * 0.5, 0), Vector3(0, -PI * 0.5, 0)]:
		var keep := k.xf
		k.xf = Transform3D(Basis.from_euler(turn), Vector3(0, axis, -0.100))
		_use(k, METAL, BLACK)
		k.lathe(PackedVector2Array([Vector2(0.012, 0.0115), Vector2(0.024, 0.0115), Vector2(0.026, 0.0128), Vector2(0.038, 0.0128), Vector2(0.040, 0.0112), Vector2(0.040, 0)]), 16)
		k.xf = keep
	_use(k, GLASS, Color("3d2f52"))
	k.lathe(PackedVector2Array([Vector2(-0.2520, 0), Vector2(-0.2505, 0.0125), Vector2(-0.2470, 0.0246)]), 24, Vector3(0, axis, 0))
	_use(k, GLASS, Color("2a3742"))
	k.lathe(PackedVector2Array([Vector2(0.036, m.scope), Vector2(0.040, 0.010), Vector2(0.041, 0)]), 24, Vector3(0, axis, 0))
	# Caricatore corto.
	_use(mag, METAL, BLACK)
	mag.extrude(MeshKit.rounded(_poly([-0.160, -0.010, -0.156, -0.072, -0.092, -0.068, -0.090, -0.010]), 0.004), 0.026, 0.004)
	_use(mag, POLY, POLYMER)
	mag.block(Vector3(0, -0.073, -0.124), Vector3(0.030, 0.010, 0.074), 0.003, 0.003)
	# Otturatore con manubrio e pomello.
	_use(action, METAL, Color("90959c"))
	action.rod(Vector3(0, bore, 0.035), 0.0118, 0.16, 0.003, 16)
	_use(action, METAL, STEEL)
	action.lathe(PackedVector2Array([Vector2(0.060, 0.0165), Vector2(0.090, 0.0165), Vector2(0.098, 0.0115), Vector2(0.100, 0)]), 18, Vector3(0, bore, 0))
	action.tube([Vector3(0.012, bore, 0.010), Vector3(0.030, bore - 0.006, 0.008), Vector3(0.050, 0.030, 0.004)], [0.0058, 0.0050, 0.0046], 10)
	_use(action, POLY, BLACK)
	action.tube([Vector3(0.048, 0.032, 0.0045), Vector3(0.062, 0.018, 0.002)], [0.0085, 0.0098], 12)


## Modello di riserva: arma compatta e anonima, per le righe di dati senza una forma propria.
static func _predefinita(m: Model, k: MeshKit, mag: MeshKit, action: MeshKit, fine: bool) -> void:
	var bore := 0.040
	m.muzzle = Vector3(0, bore, -0.335)
	m.sight = Vector3(0, 0.0905, 0.02)
	m.support = Vector3(0, 0.006, -0.190)
	m.magazine_at = Vector3(0, -0.11, 0.035)
	m.action_travel = 0.03
	m.butt = Vector3(0, 0.01, 0.235)
	m.eye = 0.22
	_use(k, METAL, STEEL)
	k.extrude(MeshKit.rounded(_poly([-0.205, 0.016, -0.215, 0.030, -0.205, 0.068, 0.040, 0.068, 0.062, 0.050, 0.062, 0.012]), 0.008), 0.040, 0.007)
	_use(k, POLY, POLYMER)
	k.extrude(MeshKit.rounded(_poly([-0.200, 0.020, -0.196, -0.010, -0.090, -0.012, -0.070, 0.002, 0.050, 0.002, 0.060, 0.020]), 0.007), 0.037, 0.007)
	_use(k, METAL, DARK)
	k.block(Vector3(0.0195, 0.048, -0.075), Vector3(0.003, 0.014, 0.052), 0.0005, 0.004)
	k.wear = 0.0
	for i in 5:
		k.block(Vector3(0, 0.048, -0.190 + i * 0.016), Vector3(0.0405, 0.018, 0.006), 0.0005, 0.002)
	k.wear = 0.16
	_trigger(k)
	_grip(k, POLYMER, fine)
	_use(k, METAL, BLACK)
	k.pipe(Vector3(0, bore, -0.270), 0.0145, 0.0062, 0.130, 0.002, 18)
	_rail(k, -0.190, 0.035, 0.0695, fine)
	k.extrude(_poly([-0.184, 0.073, -0.180, 0.0895, -0.176, 0.0895, -0.168, 0.073]), 0.0034, 0.0005)
	for s: float in [-1.0, 1.0]:
		k.block(Vector3(s * 0.0075, 0.083, 0.022), Vector3(0.006, 0.017, 0.010), 0.001)
	k.block(Vector3(0, 0.077, 0.022), Vector3(0.020, 0.008, 0.012), 0.001)
	_use(k, GLOW, Color("f2efe4"))
	k.lathe(PackedVector2Array([Vector2(-0.001, 0.0012), Vector2(0.0008, 0)]), 8, Vector3(0, 0.0890, -0.1757))
	_use(k, METAL, GREY)
	for s: float in [-1.0, 1.0]:
		k.rod(Vector3(s * 0.014, 0.036, 0.135), 0.0042, 0.16, 0.001, 8)
	_use(k, POLY, BLACK)
	k.extrude(MeshKit.rounded(_poly([0.212, -0.046, 0.234, -0.042, 0.236, 0.050, 0.212, 0.054]), 0.006), 0.038, 0.006)
	_use(mag, METAL, BLACK)
	mag.extrude(MeshKit.rounded(_poly([0.018, -0.090, 0.056, -0.094, 0.086, -0.176, 0.050, -0.178]), 0.004), 0.022, 0.004)
	_use(action, METAL, GREY)
	action.block(Vector3(-0.021, 0.056, -0.120), Vector3(0.016, 0.009, 0.012), 0.002, 0.002)
