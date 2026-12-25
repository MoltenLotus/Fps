class_name RemoteAvatar
extends Node3D
## Sagoma umana provvisoria, fatta di forme arrotondate e animata da codice.

const COLORS := [Color("e8604c"), Color("4c9be8"), Color("f0b83c"), Color("7bc862"),
		Color("b678e0"), Color("f08a3c"), Color("4cd0c4"), Color("e86ca8")]

var _hips := Node3D.new()
var _torso := Node3D.new()
var _head := Node3D.new()
var _legs: Array = [] ## [coscia, ginocchio]
var _arms: Array = [] ## [spalla, gomito]
var _flames: Array[MeshInstance3D] = []
var _phase := 0.0
var _pose := {} ## Valori correnti, avvicinati gradualmente a quelli voluti.
var _suit: StandardMaterial3D
var _accent: StandardMaterial3D
var _dark: StandardMaterial3D


func _init(id := 1) -> void:
	var color: Color = COLORS[(id - 1) % COLORS.size()]
	_accent = _material(color.lerp(Color("6a6a6a"), 0.2).darkened(0.18), 0.55)
	_suit = _material(Color("5d6672").lerp(color, 0.12), 0.75)
	_dark = _material(Color("262b33"), 0.8)
	var visor := _material(Color("9ff4ff"), 0.2)
	visor.emission_enabled = true
	visor.emission = Color("4fd8f0")
	add_child(_hips)
	_part(_hips, _dark, 0.145, 0.34, Vector3(0, 0.02, 0), Vector3(0, 0, 90))
	_hips.add_child(_torso)
	_part(_torso, _dark, 0.135, 0.42, Vector3(0, 0.17, 0))
	_part(_torso, _suit, 0.165, 0.46, Vector3(0, 0.34, -0.01)).scale = Vector3(1.12, 1, 0.92)
	_part(_torso, _accent, 0.105, 0.31, Vector3(0, 0.36, -0.09)).scale = Vector3(1.2, 1, 0.95)
	_part(_torso, _accent, 0.1, 0.46, Vector3(0, 0.46, 0), Vector3(0, 0, 90))
	_part(_torso, _dark, 0.055, 0.18, Vector3(0, 0.58, 0))
	_torso.add_child(_head)
	_head.position = Vector3(0, 0.69, 0)
	_ball(_head, _suit, 0.118, Vector3.ZERO).scale = Vector3(0.9, 1.1, 1.02)
	_ball(_head, visor, 0.095, Vector3(0, 0.005, -0.052)).scale = Vector3(0.92, 0.55, 0.85)
	for side: float in [-1.0, 1.0]:
		_part(_torso, _dark, 0.07, 0.36, Vector3(side * 0.09, 0.34, 0.2))
		var flame := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.055
		cone.bottom_radius = 0.0
		cone.height = 0.42
		flame.mesh = cone
		var fire := _material(Color("ffb14a"), 1.0)
		fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flame.material_override = fire
		flame.position = Vector3(side * 0.09, -0.05, 0.2)
		flame.visible = false
		_torso.add_child(flame)
		_flames.append(flame)
		_legs.append(_limb(_hips, Vector3(side * 0.1, -0.02, 0), 0.082, 0.06, 0.44, false))
		_arms.append(_limb(_torso, Vector3(side * 0.225, 0.46, 0), 0.056, 0.045, 0.29, true))


static func _material(color: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


func _part(parent: Node3D, m: Material, radius: float, height: float, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 4
	return _mesh(parent, mesh, m, at, rot)


func _ball(parent: Node3D, m: Material, radius: float, at: Vector3) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 18
	mesh.rings = 10
	return _mesh(parent, mesh, m, at, Vector3.ZERO)


func _mesh(parent: Node3D, mesh: Mesh, m: Material, at: Vector3, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


## Arto a due segmenti; restituisce i due giunti.
func _limb(parent: Node3D, at: Vector3, r1: float, r2: float, length: float, arm: bool) -> Array:
	var upper := Node3D.new()
	upper.position = at
	parent.add_child(upper)
	_part(upper, _suit if arm else _dark, r1, length + r1, Vector3(0, -length * 0.5, 0))
	var lower := Node3D.new()
	lower.position = Vector3(0, -length, 0)
	upper.add_child(lower)
	_ball(lower, _dark if arm else _accent, r1 * 0.98, Vector3.ZERO)
	_part(lower, _dark if arm else _suit, r2, length + r2, Vector3(0, -length * 0.5, 0))
	if arm:
		_ball(lower, _dark, 0.052, Vector3(0, -length - 0.02, 0))
	else:
		_part(lower, _dark, 0.055, 0.25, Vector3(0, -length - 0.005, -0.06), Vector3(90, 0, 0))
	return [upper, lower]


## Aggiorna posizione e posa a partire dalla vista interpolata.
func apply(v: Protocol.RemoteView, delta: float) -> void:
	position = v.pos
	rotation.y = v.yaw
	var local := v.vel.rotated(Vector3.UP, -v.yaw)
	var speed := Vector2(local.x, local.z).length()
	var on_wall := v.mode == PlayerState.Mode.WALL
	var sliding := v.mode == PlayerState.Mode.SLIDE
	var in_air := v.mode == PlayerState.Mode.AIR
	var running := clampf(speed / 7.5, 0.0, 1.1) if not in_air and not sliding else 0.0
	_phase += delta * (3.0 + speed * 1.35) * (1.0 if local.z <= 0.5 else -1.0)
	var want := {"hip": 0.93, "lean": -8.0 - 12.0 * running, "swing": 52.0 * running, "thigh": 0.0, "knee": 6.0,
			"split": 0.0, "arm": 8.0, "elbow": 35.0 + 45.0 * running, "out": 7.0, "roll": 0.0}
	if sliding:
		want.merge({"hip": 0.34, "lean": 32.0, "thigh": 78.0, "knee": 22.0, "split": 28.0, "arm": -25.0, "elbow": 40.0, "out": 30.0}, true)
	elif v.crouched:
		want.merge({"hip": 0.52, "lean": -30.0, "swing": 22.0 * running, "thigh": 72.0, "knee": 118.0, "arm": 30.0, "elbow": 70.0}, true)
	elif on_wall:
		want.merge({"roll": 18.0 * v.wall_side, "out": 28.0, "lean": -14.0}, true)
	elif v.jet_on:
		want.merge({"lean": -14.0, "thigh": -8.0, "knee": 38.0, "split": 10.0, "arm": -12.0, "elbow": 28.0, "out": 24.0}, true)
	elif in_air:
		want.merge({"lean": -12.0, "thigh": 32.0, "knee": 62.0, "split": 20.0, "arm": 20.0, "elbow": 50.0, "out": 26.0}, true)
	var k := 1.0 - exp(-14.0 * delta) if not _pose.is_empty() else 1.0
	for key: String in want:
		_pose[key] = lerpf(_pose.get(key, want[key]), want[key], k)
	_apply_pose(v.pitch)
	for f in _flames:
		f.visible = v.jet_on
		f.scale = Vector3(1, 0.8 + 0.35 * absf(sin(_phase * 7.0 + f.position.x * 20.0)), 1)


func _apply_pose(pitch: float) -> void:
	var p := _pose
	var bob: float = absf(sin(_phase)) * 0.035 * p.swing / 52.0
	_hips.position = Vector3(0, p.hip + bob, 0)
	_hips.rotation_degrees.z = p.roll
	_torso.rotation_degrees.x = p.lean
	_head.rotation.x = clampf(pitch, -1.0, 1.0) - deg_to_rad(p.lean)
	for i in 2:
		var sgn := -1.0 if i == 0 else 1.0
		var s := sin(_phase) * sgn
		var lift := maxf(cos(_phase) * sgn, 0.0)
		_legs[i][0].rotation_degrees = Vector3(p.thigh + s * p.swing + p.split * sgn, 0, sgn * 2.0)
		_legs[i][1].rotation_degrees.x = -(p.knee + lift * p.swing * 1.5 - p.split * sgn * 0.6)
		_arms[i][0].rotation_degrees = Vector3(p.arm - s * p.swing * 0.8 - p.lean * 0.5, 0, sgn * p.out)
		_arms[i][1].rotation_degrees.x = p.elbow
