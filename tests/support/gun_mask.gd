class_name GunMask
extends RefCounted
## Quali pixel di uno schermo 1280x720 copre l'arma in prima persona, calcolato dai triangoli: serve
## a misurare ingombro e linea di mira senza scheda grafica e senza finestra.

const W := 1280
const H := 720
const NEAR := 0.006 ## La profondità ridotta dell'arma avvicina il piano di taglio.

var pixels := PackedByteArray() ## 1 = coperto.


func _init() -> void:
	pixels.resize(W * H)


## Le tre parti dell'arma, senza il punto rosso della mira, nella posa di adesso.
static func of(w: ViewWeapon) -> GunMask:
	var out := GunMask.new()
	for mi: MeshInstance3D in [w._body, w._magazine, w._action]:
		for i in mi.mesh.get_surface_count():
			if not int(mi.mesh.surface_get_name(i)) in [WeaponModels.GLOW, WeaponModels.RIFLE_DOT]:
				out.add(mi.mesh.surface_get_arrays(i), w._gun.transform * mi.transform)
	return out


func add(arrays: Array, at: Transform3D) -> void:
	var points: PackedVector3Array = at * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var scale := H * 0.5 / tan(deg_to_rad(ViewWeapon.FOV * 0.5))
	for i in range(0, index.size(), 3):
		var poly := PackedVector2Array()
		for k in 3: # Taglio davanti all'occhio.
			var a := points[index[i + k]]
			var b := points[index[i + (k + 1) % 3]]
			if a.z < -NEAR:
				poly.append(Vector2(W * 0.5 + a.x / -a.z * scale, H * 0.5 - a.y / -a.z * scale))
			if (a.z < -NEAR) != (b.z < -NEAR):
				var c := a.lerp(b, (-NEAR - a.z) / (b.z - a.z))
				poly.append(Vector2(W * 0.5 + c.x / NEAR * scale, H * 0.5 - c.y / NEAR * scale))
		for k in range(2, poly.size()):
			_fill(poly[0], poly[k - 1], poly[k])


func _fill(a: Vector2, b: Vector2, c: Vector2) -> void:
	var from := maxi(ceili(minf(a.y, minf(b.y, c.y)) - 0.5), 0)
	var to := mini(floori(maxf(a.y, maxf(b.y, c.y)) - 0.5), H - 1)
	for y in range(from, to + 1):
		var low := INF
		var high := -INF
		for e: Array in [[a, b], [b, c], [c, a]]:
			var p: Vector2 = e[0]
			var q: Vector2 = e[1]
			if (p.y <= y + 0.5) != (q.y <= y + 0.5):
				var x := p.x + (q.x - p.x) * (y + 0.5 - p.y) / (q.y - p.y)
				low = minf(low, x)
				high = maxf(high, x)
		for x in range(maxi(ceili(low - 0.5), 0), mini(floori(high - 0.5), W - 1) + 1):
			pixels[y * W + x] = 1


func covered(x: int, y: int) -> bool:
	return pixels[y * W + x] == 1


func area() -> int:
	return pixels.count(1)


## Pixel coperti entro `radius` dal centro dello schermo.
func in_circle(radius: float) -> int:
	var n := 0
	for y in range(H / 2 - int(radius) - 1, H / 2 + int(radius) + 1):
		for x in range(W / 2 - int(radius) - 1, W / 2 + int(radius) + 1):
			if covered(x, y) and Vector2(x + 0.5 - W * 0.5, y + 0.5 - H * 0.5).length() < radius:
				n += 1
	return n


## Dal centro in una direzione: [pixel liberi, spessore della cornice che segue].
func frame(way: Vector2i) -> Vector2i:
	var at := Vector2i(W / 2, H / 2)
	var out := Vector2i.ZERO
	while _inside(at) and not covered(at.x, at.y):
		at += way
		out.x += 1
	while _inside(at) and covered(at.x, at.y):
		at += way
		out.y += 1
	return out


static func _inside(at: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < W and at.y < H
