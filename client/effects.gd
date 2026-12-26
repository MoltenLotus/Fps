class_name Effects
extends Node3D
## Traccianti, lampi, impatti e segni sulle pareti. Ogni tipo ha una riserva fissa di posti in
## una sola MultiMesh: niente nodi creati durante il gioco, una chiamata di disegno per tipo.
## Solo disegno: niente luci, niente effetti sulla simulazione.

const MARKS := 32 ## Segni sulle pareti [REG].
const MARK_TIME := 5.0
const TRACERS := 48
const TRACER_TIME := 0.1 ## Durata massima.
const FLASHES := 12
const FLASH_TIME := 0.05
const SPARKS := 96
const PUFFS := 40
const WARM_FRAMES := 3


class Item:
	var left := 0.0
	var life := 1.0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO ## Per i traccianti, il punto d'arrivo.
	var normal := Vector3.UP
	var size := 0.1
	var grow := 0.0
	var fall := 0.0
	var spin := 0.0
	var color := Color.WHITE


## Riserva di un tipo: finito il posto, il più vecchio lascia il suo.
class Pool:
	var items: Array[Item] = []
	var next := 0
	var mesh := MultiMesh.new()
	var node := MultiMeshInstance3D.new()

	func _init(count: int, quad: Vector2, material: Material) -> void:
		var q := QuadMesh.new()
		q.size = quad
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_colors = true
		mesh.mesh = q
		mesh.instance_count = count
		mesh.visible_instance_count = 0
		node.multimesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-200, -200, -200), Vector3(400, 400, 400))
		for i in count:
			items.append(Item.new())

	func take(life: float) -> Item:
		var it := items[next]
		next = (next + 1) % items.size()
		it.left = life
		it.life = life
		it.vel = Vector3.ZERO
		it.grow = 0.0
		it.fall = 0.0
		return it

	func alive() -> int:
		var n := 0
		for it in items:
			n += int(it.left > 0.0)
		return n


var tracers := Pool.new(TRACERS, Vector2.ONE, FxLook.glow(FxLook.texture("beam")))
var flashes := Pool.new(FLASHES, Vector2.ONE, FxLook.glow(FxLook.texture("flash")))
var sparks := Pool.new(SPARKS, Vector2.ONE, FxLook.glow(FxLook.texture("beam")))
var puffs := Pool.new(PUFFS, Vector2.ONE, FxLook.glow(FxLook.texture("soft"), false))
var marks := Pool.new(MARKS, Vector2.ONE, FxLook.glow(FxLook.texture("hole"), false))

var _rng := RandomNumberGenerator.new() ## Proprio: non tocca il caso della partita.
var _warm := WARM_FRAMES


func _init() -> void:
	marks.node.material_override.render_priority = -1
	for p in pools():
		add_child(p.node)


func pools() -> Array[Pool]:
	return [marks, puffs, sparks, tracers, flashes]


func clear() -> void:
	for p in pools():
		for it in p.items:
			it.left = 0.0


func tracer(from: Vector3, to: Vector3, strong := false) -> void:
	var d := from.distance_to(to)
	if d < 1.5:
		return
	var it := tracers.take(clampf(d / 600.0, 0.035, TRACER_TIME))
	it.pos = from
	it.vel = to
	it.size = 0.034 if strong else 0.020
	it.color = Color(1.0, 0.90, 0.68, 0.85) if strong else Color(1.0, 0.80, 0.48, 0.60)


## Lampo alla bocca di un'arma altrui: il proprio lo disegna ViewWeapon.
func flash(at: Vector3, size: float) -> void:
	var it := flashes.take(FLASH_TIME)
	it.pos = at
	it.size = size
	it.spin = _rng.randf() * TAU
	it.color = Color.WHITE
	var smoke := puffs.take(0.35)
	smoke.pos = at
	smoke.vel = Vector3(0, 0.5, 0)
	smoke.size = size * 0.4
	smoke.grow = 0.9
	smoke.color = Color(0.75, 0.76, 0.78, 0.16)


## Colpo su una parete: segno, polvere e poche scintille calde.
func wall(at: Vector3, normal: Vector3, small := false) -> void:
	var it := marks.take(MARK_TIME)
	it.pos = at + normal * (0.006 + 0.0004 * (marks.next % 8)) # Sovrapposti non sfarfallano.
	it.normal = normal
	it.size = (0.10 if small else 0.15) * _rng.randf_range(0.85, 1.15)
	it.spin = _rng.randf() * TAU
	it.color = Color.WHITE
	for i in 1 if small else 2:
		var puff := puffs.take(_rng.randf_range(0.30, 0.55))
		puff.pos = at + normal * 0.04
		puff.vel = normal * _rng.randf_range(0.5, 1.3) + _scatter(0.35)
		puff.size = 0.07
		puff.grow = 0.75
		puff.color = Color(0.66, 0.66, 0.64, 0.34)
	for i in 1 if small else 4:
		var s := sparks.take(_rng.randf_range(0.10, 0.24))
		s.pos = at + normal * 0.02
		s.vel = (normal + _scatter(0.9)).normalized() * _rng.randf_range(2.5, 7.0)
		s.fall = 12.0
		s.size = 0.011
		s.color = Color(1.0, 0.72, 0.36, 0.9)


## Colpo su un giocatore: scarica azzurra della tuta, ben diversa da quella sulle pareti. Niente sangue.
func player(at: Vector3, normal: Vector3) -> void:
	var it := flashes.take(FLASH_TIME)
	it.pos = at + normal * 0.06
	it.size = 0.16
	it.spin = _rng.randf() * TAU
	it.color = Color(0.45, 0.80, 1.0)
	for i in 6:
		var s := sparks.take(_rng.randf_range(0.12, 0.26))
		s.pos = at + normal * 0.05
		s.vel = (normal * 0.6 + _scatter(1.0)).normalized() * _rng.randf_range(1.5, 4.5)
		s.fall = 3.0
		s.size = 0.017
		s.color = Color(0.50, 0.85, 1.0, 0.95)
	var puff := puffs.take(0.30)
	puff.pos = at + normal * 0.05
	puff.vel = normal * 0.4
	puff.size = 0.09
	puff.grow = 0.9
	puff.color = Color(0.60, 0.85, 1.0, 0.30)


func _scatter(k: float) -> Vector3:
	return Vector3(_rng.randf_range(-k, k), _rng.randf_range(-k, k), _rng.randf_range(-k, k))


func update(delta: float, camera: Transform3D) -> void:
	for p in pools():
		var n := 0
		for it in p.items:
			if it.left <= 0.0:
				continue
			it.left -= delta
			if it.left <= 0.0:
				continue
			p.mesh.set_instance_transform(n, _place(p, it, camera, delta))
			var c := it.color
			c.a *= _alpha(p, it)
			p.mesh.set_instance_color(n, c)
			n += 1
		if n == 0 and _warm > 0:
			# Prepara i materiali prima del primo colpo, con un punto invisibile davanti agli occhi.
			p.mesh.set_instance_transform(0, Transform3D(camera.basis.scaled_local(Vector3.ONE * 0.0005), camera * Vector3(0, 0, -1)))
			p.mesh.set_instance_color(0, Color(1, 1, 1, 0.01))
			n = 1
		p.mesh.visible_instance_count = n
	_warm = maxi(_warm - 1, 0)


func _alpha(p: Pool, it: Item) -> float:
	var t := it.left / it.life
	if p == marks:
		return minf(it.left / 1.0, 1.0)
	if p == puffs:
		return t * t
	return minf(t * 2.0, 1.0) if p == sparks else 1.0


func _place(p: Pool, it: Item, camera: Transform3D, delta: float) -> Transform3D:
	if p == marks:
		var up := Vector3.UP if absf(it.normal.y) < 0.9 else Vector3.RIGHT
		return Transform3D(Basis.looking_at(-it.normal, up).rotated(it.normal, it.spin).scaled_local(Vector3(it.size, it.size, 1)), it.pos)
	if p == tracers:
		var length := it.pos.distance_to(it.vel)
		var along := (it.vel - it.pos) / length
		var piece := minf(length * 0.6, 12.0)
		var tail := lerpf(-piece * 0.5, length, 1.0 - it.left / it.life)
		var from := it.pos + along * maxf(tail, 0.0)
		var to := it.pos + along * minf(tail + piece, length)
		var near := (from + to) * 0.5
		# Lontano resta largo almeno un pixel.
		return _beam(from, to, it.size + near.distance_to(camera.origin) * 0.0009, camera.origin)
	if p == sparks:
		it.vel.y -= it.fall * delta
		it.pos += it.vel * delta
		return _beam(it.pos, it.pos + it.vel * 0.022, it.size, camera.origin)
	it.pos += it.vel * delta
	it.vel *= exp(-3.0 * delta)
	it.size += it.grow * delta
	return Transform3D(camera.basis.rotated(camera.basis.z, it.spin).scaled_local(Vector3(it.size, it.size, 1)), it.pos)


## Striscia da `a` a `b` rivolta verso l'occhio.
static func _beam(a: Vector3, b: Vector3, width: float, eye: Vector3) -> Transform3D:
	var x := b - a
	var mid := (a + b) * 0.5
	var y := (mid - eye).cross(x)
	y = y.normalized() * width if y.length_squared() > 1e-10 else Vector3.UP * width
	if x.length_squared() < 1e-10:
		x = Vector3.RIGHT * 0.001
	return Transform3D(Basis(x, y, x.cross(y).normalized()), mid)
