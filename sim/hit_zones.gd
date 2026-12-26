class_name HitZones
extends RefCounted
## Zone colpibili di un giocatore: capsula del corpo e sfera della testa, dai piedi in su.
## Le usano il server per i colpi e il client per effetti e pose.


## Centro della testa rispetto ai piedi.
static func head(low: bool, cfg: GameConfig) -> Vector3:
	return Vector3(0, cfg.head_center_low if low else cfg.head_center, 0)


## Centro del busto rispetto ai piedi: 1 m in piedi.
static func chest(low: bool, cfg: GameConfig) -> Vector3:
	return Vector3(0, cfg.body_top_low * 0.5 if low else 1.0, 0)


## Primo contatto di una semiretta (`dir` unitario): x distanza, INF se manca; y 1 se testa.
## Attraversate entrambe le zone vale la testa. Da dentro la distanza è zero.
static func hit(from: Vector3, dir: Vector3, feet: Vector3, low: bool, cfg: GameConfig) -> Vector2:
	var on_head := _sphere(from - feet - head(low, cfg), dir, cfg.head_radius)
	var on_body := _capsule(from - feet, dir, cfg.body_radius, cfg.body_top_low if low else cfg.body_top)
	return Vector2(minf(on_head, on_body), float(on_head < INF))


static func _sphere(m: Vector3, dir: Vector3, r: float) -> float:
	var c := m.length_squared() - r * r
	if c <= 0.0:
		return 0.0
	var b := m.dot(dir)
	var disc := b * b - c
	return INF if b > 0.0 or disc < 0.0 else -b - sqrt(disc)


## Capsula verticale da quota 0 a `top`.
static func _capsule(m: Vector3, dir: Vector3, r: float, top: float) -> float:
	var y0 := r
	var y1 := maxf(top - r, r)
	if m.distance_squared_to(Vector3(0, clampf(m.y, y0, y1), 0)) <= r * r:
		return 0.0
	var a := dir.x * dir.x + dir.z * dir.z
	if a > 1e-9:
		var b := m.x * dir.x + m.z * dir.z
		var disc := b * b - a * (m.x * m.x + m.z * m.z - r * r)
		if disc < 0.0:
			return INF
		var t := (-b - sqrt(disc)) / a
		var y := m.y + dir.y * t
		if t >= 0.0 and y >= y0 and y <= y1:
			return t
	return minf(_sphere(m - Vector3(0, y0, 0), dir, r), _sphere(m - Vector3(0, y1, 0), dir, r))
