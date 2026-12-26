class_name GloveModels
extends RefCounted
## Mani guantate e avambracci per la prima persona, costruiti una volta sola.

const LEATHER := Color("2c2e31")
const PAD := Color("44484c")
const SLEEVE := Color("4b5148")

static var _cache := {}


## Mano destra attorno a un'impugnatura a pistola, nelle coordinate dell'arma.
static func _right(k: MeshKit) -> void:
	k.color = LEATHER
	for f: Array in [[-0.036, 0.0100], [-0.057, 0.0096], [-0.076, 0.0086]]:
		var y: float = f[0]
		var r: float = f[1]
		var shift := -y * 0.30
		k.tube([Vector3(0.024, y + 0.004, 0.046 + shift), Vector3(0.0285, y, 0.014 + shift), Vector3(0.021, y - 0.002, -0.016 + shift),
				Vector3(0.0, y - 0.002, -0.0275 + shift), Vector3(-0.019, y - 0.001, -0.017 + shift), Vector3(-0.0245, y, 0.004 + shift)],
				[r * 1.08, r * 1.06, r, r, r * 0.94, r * 0.82], 10, 1.0, 3)
	# Indice sul grilletto, pollice lungo il fianco.
	k.tube([Vector3(0.026, -0.016, 0.050), Vector3(0.0295, -0.012, 0.014), Vector3(0.0265, -0.011, -0.016), Vector3(0.011, -0.012, -0.040), Vector3(-0.004, -0.0125, -0.042)],
			[0.0112, 0.0106, 0.0098, 0.0088, 0.0078], 10, 1.0, 3)
	k.tube([Vector3(0.012, -0.020, 0.070), Vector3(-0.016, -0.008, 0.056), Vector3(-0.0275, -0.004, 0.026), Vector3(-0.0265, -0.005, -0.006)],
			[0.0150, 0.0130, 0.0112, 0.0090], 10, 1.0, 3)
	# Dorso e polso.
	k.skin([_ring(Vector3(0.024, -0.040, 0.026), 0.0125, 0.036), _ring(Vector3(0.023, -0.043, 0.046), 0.0185, 0.0415), _ring(Vector3(0.019, -0.046, 0.066), 0.0235, 0.0410),
			_ring(Vector3(0.016, -0.051, 0.088), 0.0250, 0.0350), _ring(Vector3(0.016, -0.057, 0.112), 0.0245, 0.0300)], 16, 2.4)
	k.color = PAD
	k.skin([_ring(Vector3(0.0345, -0.044, 0.030), 0.004, 0.028), _ring(Vector3(0.0390, -0.045, 0.040), 0.0055, 0.032), _ring(Vector3(0.0385, -0.047, 0.056), 0.0055, 0.031), _ring(Vector3(0.0345, -0.048, 0.066), 0.004, 0.026)], 12, 3.2)


## Mano sinistra che regge da sotto: l'origine sta sul palmo, contro il paramano.
static func _left(k: MeshKit) -> void:
	k.color = LEATHER
	for f: Array in [[-0.037, 0.0094, 0.030], [-0.0145, 0.0100, 0.035], [0.008, 0.0098, 0.034], [0.029, 0.0086, 0.027]]:
		var z: float = f[0]
		var r: float = f[1]
		var top: float = f[2]
		k.tube([Vector3(-0.008, -0.014, z + 0.004), Vector3(0.018, -0.0145, z), Vector3(0.0335, -0.002, z - 0.002), Vector3(0.0345, 0.017, z - 0.004), Vector3(0.0285, top, z - 0.005)],
				[r * 1.1, r * 1.08, r, r * 0.96, r * 0.8], 10, 1.0, 3)
	k.tube([Vector3(-0.012, -0.020, 0.044), Vector3(-0.031, -0.006, 0.026), Vector3(-0.0365, 0.012, 0.002), Vector3(-0.0340, 0.024, -0.020)], [0.0150, 0.0130, 0.0108, 0.0086], 10, 1.0, 3)
	k.skin([_ring(Vector3(-0.002, -0.0150, -0.046), 0.018, 0.0080), _ring(Vector3(-0.002, -0.0175, -0.030), 0.026, 0.0125), _ring(Vector3(-0.004, -0.0200, 0.004), 0.030, 0.0150),
			_ring(Vector3(-0.008, -0.0235, 0.036), 0.031, 0.0180), _ring(Vector3(-0.012, -0.0290, 0.062), 0.028, 0.0205), _ring(Vector3(-0.014, -0.0350, 0.088), 0.0265, 0.0220)], 16, 2.4)
	k.color = PAD
	k.skin([_ring(Vector3(-0.002, -0.0300, -0.034), 0.018, 0.003), _ring(Vector3(-0.002, -0.0335, -0.024), 0.023, 0.0045), _ring(Vector3(-0.004, -0.0360, -0.004), 0.023, 0.0045), _ring(Vector3(-0.005, -0.0370, 0.010), 0.018, 0.003)], 12, 3.2)


## Polsino e manica: dal polso (origine) lungo +Z.
static func _forearm(k: MeshKit) -> void:
	k.color = LEATHER.lightened(0.05)
	k.skin([_ring(Vector3(0, 0, -0.022), 0.0265, 0.0285), _ring(Vector3(0, 0, -0.012), 0.0310, 0.0325), _ring(Vector3(0, 0, 0.022), 0.0325, 0.0345), _ring(Vector3(0, 0, 0.030), 0.0300, 0.0320)], 18, 2.3)
	k.color = PAD
	k.skin([_ring(Vector3(0, 0, -0.004), 0.0330, 0.0345), _ring(Vector3(0, 0, -0.001), 0.0342, 0.0357), _ring(Vector3(0, 0, 0.011), 0.0345, 0.0360), _ring(Vector3(0, 0, 0.014), 0.0330, 0.0345)], 18, 2.3)
	k.color = SLEEVE
	var rings := []
	for i in 26:
		var t := i / 25.0
		# Pieghe del tessuto, più fitte verso il polso.
		var fold := sin(i * 2.1) * 0.0016 * (1.0 - t * 0.5) + sin(i * 0.9 + 1.0) * 0.0012
		var r := lerpf(0.0350, 0.0520, smoothstep(0.0, 0.7, t)) + fold
		rings.append({"at": Vector3(sin(i * 1.3) * 0.0012, 0, 0.020 + t * 0.36), "x": Vector3.RIGHT, "y": Vector3(0, 1, 0.12 * sin(i * 1.7)), "rx": r * 0.96, "ry": r * 1.04,
				"c": SLEEVE.lightened(0.05) if fold > 0.0 else SLEEVE.darkened(0.08)})
	k.skin(rings, 20)


static func _ring(at: Vector3, rx: float, ry: float) -> Dictionary:
	return {"at": at, "x": Vector3.RIGHT, "y": Vector3.UP, "rx": rx, "ry": ry}


static func right() -> ArrayMesh:
	return _part("right")


static func left() -> ArrayMesh:
	return _part("left")


static func forearm() -> ArrayMesh:
	return _part("forearm")


static func _part(key: String) -> ArrayMesh:
	if not _cache.has(key):
		_cache[key] = MeshKit.build(shape(key))
	return _cache[key]


static func enlist(jobs: Array[Callable], ends: Array[Callable]) -> void:
	for key: String in ["right", "left", "forearm"]:
		if not _cache.has(key):
			jobs.append(shape.bind(key))
			ends.append(func(baked: Array) -> void: _cache[key] = MeshKit.build(baked))


static func shape(key: String) -> Array:
	var k := MeshKit.new()
	k.slot = WeaponModels.POLY
	match key:
		"right": _right(k)
		"left": _left(k)
		_: _forearm(k)
	return k.bake()
