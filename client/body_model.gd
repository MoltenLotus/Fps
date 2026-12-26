class_name BodyModel
extends RefCounted
## Corpo degli altri giocatori: soldato adulto alto 1,79 m, costruito da codice come una sola
## mesh con scheletro. Ogni osso è indipendente: chi anima ne dà la posa rispetto ai piedi.

enum { PELVIS, CHEST, HEAD, ARM_L, FOREARM_L, HAND_L, ARM_R, FOREARM_R, HAND_R, THIGH_L, SHIN_L, FOOT_L, THIGH_R, SHIN_R, FOOT_R, COUNT }

const SUIT := 0
const ACCENT := 1
const VISOR := 2

## Giunti a riposo: in piedi, braccia lungo i fianchi, sguardo verso -Z.
const WAIST := 1.10
const NECK := 1.50
const HEAD_CENTER := 1.62
const SHOULDER := Vector3(0.185, 1.43, 0.0)
const HIP := Vector3(0.095, 0.93, 0.0)
const UPPER_ARM := 0.285
const FOREARM := 0.260
const THIGH := 0.425
const SHIN := 0.415

const CLOTH := Color("5a626c")
const CLOTH_DARK := Color("40464e")
const ARMOR := Color("363b42")
const STRAP := Color("4d4e46")
const RUBBER := Color("1b1d20")
const STEEL := Color("5d646c")

static var _mesh: ArrayMesh


static func rest(bone: int) -> Vector3:
	match bone:
		PELVIS: return Vector3(0, 0.96, 0)
		CHEST: return Vector3(0, WAIST, 0)
		HEAD: return Vector3(0, NECK, 0)
	var arm := bone < THIGH_L
	var s := -1.0 if bone in [ARM_L, FOREARM_L, HAND_L, THIGH_L, SHIN_L, FOOT_L] else 1.0
	var at := (SHOULDER if arm else HIP) * Vector3(s, 1, 1)
	match (bone - (ARM_L if arm else THIGH_L)) % 3:
		1: at.y -= UPPER_ARM if arm else THIGH
		2: at.y -= UPPER_ARM + FOREARM if arm else THIGH + SHIN
	return at


static func mesh() -> ArrayMesh:
	if _mesh == null:
		finish(shape())
	return _mesh


static func enlist(jobs: Array[Callable], ends: Array[Callable]) -> void:
	if _mesh == null:
		jobs.append(shape)
		ends.append(finish)


static func shape() -> Array:
	var k := MeshKit.new()
	k.light = true
	_torso(k)
	_head(k)
	for s: float in [-1.0, 1.0]:
		_arm(k, s)
		_leg(k, s)
	return k.bake(true)


static func finish(baked: Array) -> void:
	_mesh = MeshKit.build(baked)


## Anello orizzontale: quota, raggi, scostamento, peso del secondo osso.
static func _r(y: float, rx: float, rz: float, w := 0.0, x := 0.0, z := 0.0, c: Variant = null) -> Dictionary:
	var out := {"at": Vector3(x, y, z), "x": Vector3.RIGHT, "y": Vector3.BACK, "rx": rx, "ry": rz, "w": w}
	if c != null:
		out.c = c
	return out


static func _use(k: MeshKit, slot: int, color: Color, a: int, b := -1) -> void:
	k.slot = slot
	k.color = color
	k.bones = PackedInt32Array([a, b if b >= 0 else a])


static func _torso(k: MeshKit) -> void:
	_use(k, SUIT, CLOTH, PELVIS, CHEST)
	k.skin([_r(0.845, 0.070, 0.070, 0, 0, 0.005), _r(0.875, 0.125, 0.100), _r(0.925, 0.158, 0.116, 0, 0, 0.006), _r(0.975, 0.160, 0.112, 0.05), _r(1.03, 0.152, 0.110, 0.25),
			_r(1.085, 0.149, 0.111, 0.5), _r(1.14, 0.153, 0.112, 0.8), _r(1.21, 0.164, 0.114, 1), _r(1.29, 0.180, 0.119, 1), _r(1.36, 0.188, 0.118, 1),
			_r(1.415, 0.176, 0.104, 1), _r(1.455, 0.130, 0.086, 1, 0, 0.004), _r(1.485, 0.078, 0.070, 1), _r(1.51, 0.060, 0.062, 1)], 20, 2.4)
	# Cintura con tasche.
	_use(k, SUIT, RUBBER, PELVIS)
	k.skin([_r(0.978, 0.160, 0.113), _r(0.982, 0.168, 0.121), _r(1.018, 0.163, 0.117), _r(1.022, 0.154, 0.108)], 20, 2.4)
	_use(k, SUIT, STRAP, PELVIS)
	for p: Array in [[Vector3(-0.150, 0.985, 0.055), 0.05], [Vector3(0.150, 0.985, 0.055), 0.05], [Vector3(0.06, 0.985, 0.125), 0.07], [Vector3(-0.06, 0.985, 0.125), 0.07]]:
		k.block(p[0], Vector3(p[1], 0.075, 0.045), 0.010, 0.010)
	_use(k, SUIT, STEEL, PELVIS)
	k.block(Vector3(0, 1.0, -0.119), Vector3(0.045, 0.030, 0.010), 0.003, 0.004)
	# Corpetto: fascia, piastre, spallacci, tasche.
	_use(k, SUIT, ARMOR, CHEST)
	k.skin([_r(1.105, 0.150, 0.110), _r(1.110, 0.163, 0.122), _r(1.225, 0.177, 0.127), _r(1.230, 0.166, 0.114)], 20, 2.4)
	k.prism(MeshKit.rounded(PackedVector2Array([Vector2(-0.125, 1.145), Vector2(0.125, 1.145), Vector2(0.135, 1.30), Vector2(0.090, 1.415), Vector2(-0.090, 1.415), Vector2(-0.135, 1.30)]), 0.03), -0.146, -0.095, 0.014)
	k.prism(MeshKit.rounded(PackedVector2Array([Vector2(-0.130, 1.145), Vector2(0.130, 1.145), Vector2(0.140, 1.32), Vector2(0.095, 1.430), Vector2(-0.095, 1.430), Vector2(-0.140, 1.32)]), 0.03), 0.090, 0.138, 0.014)
	_use(k, SUIT, STRAP, CHEST)
	for s: float in [-1.0, 1.0]:
		k.tube([Vector3(s * 0.088, 1.385, -0.128), Vector3(s * 0.098, 1.452, -0.060), Vector3(s * 0.098, 1.468, 0.010), Vector3(s * 0.092, 1.420, 0.120)], [0.026, 0.028, 0.028, 0.026], 8, 0.42, 4)
	for i in 3:
		k.block(Vector3(-0.078 + i * 0.078, 1.195, -0.160), Vector3(0.066, 0.100, 0.036), 0.009, 0.010)
	_use(k, SUIT, ARMOR.darkened(0.2), CHEST)
	for i in 3:
		k.block(Vector3(-0.078 + i * 0.078, 1.234, -0.164), Vector3(0.068, 0.026, 0.036), 0.006, 0.006)
	_use(k, ACCENT, Color.WHITE, CHEST)
	k.prism(MeshKit.rounded(PackedVector2Array([Vector2(-0.082, 1.300), Vector2(0.082, 1.300), Vector2(0.066, 1.372), Vector2(-0.066, 1.372)]), 0.012), -0.153, -0.140, 0.004)
	# Zaino a getto: due serbatoi, telaio e ugelli.
	_use(k, SUIT, ARMOR, CHEST)
	k.block(Vector3(0, 1.275, 0.165), Vector3(0.10, 0.27, 0.075), 0.014, 0.02)
	for s: float in [-1.0, 1.0]:
		_use(k, SUIT, STEEL.darkened(0.25), CHEST)
		k.skin([_r(1.120, 0.030, 0.030, 0, s * 0.083, 0.186), _r(1.128, 0.044, 0.044, 0, s * 0.083, 0.186), _r(1.150, 0.049, 0.049, 0, s * 0.083, 0.186), _r(1.385, 0.049, 0.049, 0, s * 0.083, 0.186),
				_r(1.412, 0.040, 0.040, 0, s * 0.083, 0.186), _r(1.424, 0.018, 0.018, 0, s * 0.083, 0.186)], 14)
		_use(k, ACCENT, Color.WHITE, CHEST)
		k.skin([_r(1.330, 0.0495, 0.0495, 0, s * 0.083, 0.186), _r(1.332, 0.0515, 0.0515, 0, s * 0.083, 0.186), _r(1.364, 0.0515, 0.0515, 0, s * 0.083, 0.186), _r(1.366, 0.0495, 0.0495, 0, s * 0.083, 0.186)], 14)
		_use(k, SUIT, RUBBER, CHEST)
		k.skin([_r(1.130, 0.026, 0.026, 0, s * 0.083, 0.186), _r(1.108, 0.028, 0.028, 0, s * 0.083, 0.186), _r(1.075, 0.042, 0.042, 0, s * 0.083, 0.186), _r(1.077, 0.034, 0.034, 0, s * 0.083, 0.186), _r(1.100, 0.016, 0.016, 0, s * 0.083, 0.186)], 14)


static func _head(k: MeshKit) -> void:
	_use(k, SUIT, CLOTH_DARK, CHEST, HEAD)
	k.skin([_r(1.455, 0.062, 0.062, 0), _r(1.50, 0.056, 0.058, 0.4), _r(1.54, 0.053, 0.057, 1), _r(1.565, 0.055, 0.060, 1)], 14)
	# Volto coperto.
	_use(k, SUIT, CLOTH_DARK, HEAD)
	k.skin([_r(1.502, 0.030, 0.036, 0, 0, -0.030), _r(1.512, 0.050, 0.062, 0, 0, -0.022), _r(1.545, 0.066, 0.084, 0, 0, -0.008), _r(1.59, 0.074, 0.092), _r(1.65, 0.076, 0.094), _r(1.69, 0.066, 0.084)], 18, 2.2)
	# Elmetto con falda, bordo e cuffie.
	_use(k, SUIT, ARMOR.lightened(0.06), HEAD)
	k.skin([_r(1.612, 0.086, 0.098, 0, 0, 0.014), _r(1.614, 0.094, 0.110, 0, 0, 0.010), _r(1.655, 0.096, 0.115, 0, 0, 0.004), _r(1.700, 0.090, 0.109, 0, 0, 0.004), _r(1.738, 0.071, 0.088, 0, 0, 0.006),
			_r(1.762, 0.041, 0.054, 0, 0, 0.008), _r(1.769, 0.012, 0.016, 0, 0, 0.009)], 20, 2.2)
	k.skin([_r(1.540, 0.060, 0.030, 0, 0, 0.072), _r(1.545, 0.070, 0.040, 0, 0, 0.070), _r(1.620, 0.082, 0.052, 0, 0, 0.066)], 16, 2.4)
	_use(k, SUIT, RUBBER, HEAD)
	for s: float in [-1.0, 1.0]:
		var keep := k.xf
		k.xf = Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3(s * 0.078, 1.598, 0.012))
		k.lathe(PackedVector2Array([Vector2(-0.004, 0.034), Vector2(0.014, 0.034), Vector2(0.022, 0.026), Vector2(0.024, 0)]), 14, Vector3.ZERO, Vector2(0.85, 1.1))
		k.xf = keep
	k.tube([Vector3(-0.066, 1.575, -0.020), Vector3(-0.044, 1.514, -0.052), Vector3(0, 1.500, -0.066), Vector3(0.044, 1.514, -0.052), Vector3(0.066, 1.575, -0.020)], [0.007, 0.007, 0.009, 0.007, 0.007], 6, 1.0, 3)
	_use(k, ACCENT, Color.WHITE, HEAD)
	k.tube([Vector3(0, 1.690, -0.103), Vector3(0, 1.752, -0.050), Vector3(0, 1.768, 0.010), Vector3(0, 1.745, 0.076), Vector3(0, 1.690, 0.112)], [0.014, 0.016, 0.017, 0.016, 0.014], 8, 0.35, 4)
	# Maschera e visiera.
	_use(k, SUIT, RUBBER, HEAD)
	k.skin([_r(1.522, 0.028, 0.016, 0, 0, -0.082), _r(1.528, 0.038, 0.026, 0, 0, -0.082), _r(1.560, 0.040, 0.026, 0, 0, -0.084), _r(1.578, 0.030, 0.018, 0, 0, -0.084)], 12, 2.6)
	_use(k, VISOR, Color.WHITE, HEAD)
	k.skin([_r(1.584, 0.060, 0.060, 0, 0, -0.026), _r(1.590, 0.077, 0.080, 0, 0, -0.024), _r(1.618, 0.083, 0.087, 0, 0, -0.021), _r(1.648, 0.084, 0.090, 0, 0, -0.018), _r(1.656, 0.074, 0.078, 0, 0, -0.018)], 20, 2.5)


static func _arm(k: MeshKit, s: float) -> void:
	var x := s * SHOULDER.x
	var up := ARM_L if s < 0.0 else ARM_R
	_use(k, SUIT, CLOTH, up, up + 1)
	k.skin([_r(1.482, 0.022, 0.026, 0, x), _r(1.470, 0.044, 0.046, 0, x), _r(1.435, 0.058, 0.060, 0, x), _r(1.380, 0.060, 0.063, 0, x), _r(1.310, 0.053, 0.056, 0, x), _r(1.230, 0.047, 0.050, 0, x),
			_r(1.180, 0.045, 0.047, 0.15, x), _r(1.145, 0.044, 0.046, 0.5, x), _r(1.110, 0.046, 0.048, 0.85, x), _r(1.060, 0.048, 0.050, 1, x), _r(0.990, 0.042, 0.044, 1, x), _r(0.925, 0.034, 0.037, 1, x), _r(0.900, 0.031, 0.034, 1, x)], 14)
	# Spallaccio a piastra con una fascia colorata, gomitiera.
	_use(k, SUIT, ARMOR.lightened(0.04), up)
	k.skin([_r(1.494, 0.024, 0.030, 0, x + s * 0.006), _r(1.486, 0.044, 0.050, 0, x + s * 0.007), _r(1.455, 0.061, 0.066, 0, x + s * 0.007), _r(1.405, 0.065, 0.070, 0, x + s * 0.007), _r(1.340, 0.062, 0.067, 0, x + s * 0.006), _r(1.336, 0.054, 0.058, 0, x + s * 0.005)], 16, 2.9)
	_use(k, ACCENT, Color.WHITE, up)
	k.skin([_r(1.436, 0.062, 0.067, 0, x + s * 0.007), _r(1.432, 0.067, 0.072, 0, x + s * 0.007), _r(1.372, 0.067, 0.072, 0, x + s * 0.007), _r(1.368, 0.061, 0.066, 0, x + s * 0.007)], 16, 2.9)
	_use(k, SUIT, ARMOR, up + 1)
	k.skin([_r(1.172, 0.030, 0.026, 0, x, 0.026), _r(1.166, 0.040, 0.034, 0, x, 0.026), _r(1.120, 0.042, 0.036, 0, x, 0.026), _r(1.108, 0.032, 0.028, 0, x, 0.024)], 12, 2.6)
	k.skin([_r(1.040, 0.044, 0.048, 0, x), _r(1.036, 0.051, 0.054, 0, x), _r(0.950, 0.041, 0.045, 0, x), _r(0.946, 0.034, 0.038, 0, x)], 14, 2.5)
	# Guanto chiuso: palmo, quattro dita piegate, pollice.
	_use(k, SUIT, RUBBER.lightened(0.05), up + 2)
	k.skin([_r(0.915, 0.036, 0.039, 0, x), _r(0.890, 0.034, 0.037, 0, x), _r(0.868, 0.024, 0.038, 0, x), _r(0.830, 0.021, 0.044, 0, x), _r(0.798, 0.019, 0.044, 0, x), _r(0.786, 0.012, 0.036, 0, x)], 12, 2.6)
	for i in 4:
		var z := -0.030 + i * 0.020
		k.tube([Vector3(x + s * 0.004, 0.800, z), Vector3(x - s * 0.008, 0.772, z), Vector3(x - s * 0.036, 0.776, z), Vector3(x - s * 0.042, 0.804, z)], [0.0102, 0.0100, 0.0094, 0.0084], 7, 1.0, 2)
	k.tube([Vector3(x, 0.862, -0.032), Vector3(x - s * 0.014, 0.828, -0.052), Vector3(x - s * 0.036, 0.806, -0.044)], [0.0135, 0.0115, 0.0092], 7, 1.0, 2)


static func _leg(k: MeshKit, s: float) -> void:
	var x := s * HIP.x
	var up := THIGH_L if s < 0.0 else THIGH_R
	_use(k, SUIT, CLOTH, up, up + 1)
	k.skin([_r(0.975, 0.040, 0.050, 0, x), _r(0.955, 0.072, 0.086, 0, x, 0.004), _r(0.900, 0.084, 0.100, 0, x, 0.006), _r(0.810, 0.081, 0.093, 0, x, 0.002), _r(0.700, 0.070, 0.079, 0, x), _r(0.600, 0.060, 0.067, 0, x),
			_r(0.545, 0.057, 0.064, 0.15, x), _r(0.505, 0.056, 0.063, 0.5, x), _r(0.465, 0.055, 0.062, 0.85, x, 0.003), _r(0.400, 0.056, 0.064, 1, x, 0.010), _r(0.330, 0.054, 0.062, 1, x, 0.012), _r(0.250, 0.047, 0.052, 1, x, 0.006), _r(0.190, 0.045, 0.049, 1, x)], 16)
	_use(k, SUIT, ARMOR, up + 1)
	k.skin([_r(0.575, 0.034, 0.018, 0, x, -0.046), _r(0.565, 0.048, 0.030, 0, x, -0.046), _r(0.505, 0.052, 0.036, 0, x, -0.046), _r(0.455, 0.044, 0.030, 0, x, -0.044), _r(0.445, 0.030, 0.018, 0, x, -0.044)], 14, 2.6)
	_use(k, SUIT, STRAP, up)
	if s > 0.0: # Fondina sulla coscia destra.
		k.block(Vector3(x + 0.082, 0.770, -0.005), Vector3(0.034, 0.170, 0.085), 0.010, 0.016)
		_use(k, SUIT, RUBBER, up)
		k.block(Vector3(x + 0.082, 0.868, 0.016), Vector3(0.024, 0.070, 0.040), 0.008, 0.008)
	else:
		k.block(Vector3(x - 0.080, 0.780, 0.0), Vector3(0.036, 0.110, 0.095), 0.010, 0.012)
	_use(k, SUIT, RUBBER, up)
	k.skin([_r(0.742, 0.074, 0.084, 0, x), _r(0.738, 0.078, 0.088, 0, x), _r(0.714, 0.075, 0.085, 0, x), _r(0.710, 0.070, 0.079, 0, x)], 16)
	# Stivale: gambale, tomaia, suola.
	_use(k, SUIT, RUBBER.lightened(0.06), up + 1)
	k.skin([_r(0.262, 0.048, 0.054, 0, x, 0.004), _r(0.258, 0.054, 0.060, 0, x, 0.004), _r(0.180, 0.050, 0.056, 0, x), _r(0.110, 0.047, 0.055, 0, x)], 14)
	_use(k, SUIT, RUBBER.lightened(0.06), up + 2)
	var rings := []
	for v: Array in [[0.082, 0.030, 0.030, 0.055], [0.074, 0.040, 0.050, 0.068], [0.030, 0.046, 0.062, 0.076], [-0.020, 0.046, 0.054, 0.068], [-0.080, 0.050, 0.038, 0.052], [-0.130, 0.050, 0.030, 0.045], [-0.165, 0.040, 0.024, 0.040], [-0.180, 0.022, 0.014, 0.038]]:
		rings.append({"at": Vector3(x + s * maxf(-v[0], 0.0) * 0.06, v[3], v[0]), "x": Vector3.RIGHT, "y": Vector3.UP, "rx": v[1], "ry": v[2]})
	k.skin(rings, 14, 2.5)
	_use(k, SUIT, Color("101113"), up + 2)
	k.extrude(MeshKit.rounded(PackedVector2Array([Vector2(0.090, 0.0), Vector2(0.092, 0.030), Vector2(-0.184, 0.028), Vector2(-0.176, 0.008), Vector2(-0.150, 0.0)]), 0.006), 0.094, 0.010, x + s * 0.004)
