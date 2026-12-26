class_name SimWorld
extends RefCounted
## Geometria statica in uno spazio fisico proprio, interrogabile a piacere nello stesso passo.

const LAYER_SOLID := 1
const LAYER_BOUNDARY := 2 ## Confini invisibili: bloccano, ma non ci si corre sopra.

var _space: RID
var _rids: Array[RID] = []
var _bodies: Array[RID] = []
var _stand: RID
var _crouch: RID
var _state: PhysicsDirectSpaceState3D
var _params := PhysicsTestMotionParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()

## Risultato dell'ultimo sweep().
var result := PhysicsTestMotionResult3D.new()
var queries := 0 ## Interrogazioni fatte finora, per le misure.


func _init(pieces: Array, config: GameConfig) -> void:
	_space = PhysicsServer3D.space_create()
	PhysicsServer3D.space_set_active(_space, true)
	for p in pieces:
		_add_piece(p)
	_stand = _add_probe(config.radius, config.stand_height)
	_crouch = _add_probe(config.radius, config.crouch_height)
	_params.margin = 0.001
	_params.max_collisions = 4
	_state = PhysicsServer3D.space_get_direct_state(_space)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_state = null
		for b in _bodies:
			PhysicsServer3D.free_rid(b)
		for r in _rids:
			PhysicsServer3D.free_rid(r)
		PhysicsServer3D.free_rid(_space)


func _add_piece(p: Dictionary) -> void:
	var shape := PhysicsServer3D.convex_polygon_shape_create() if p.has("points") \
			else PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shape, p.points if p.has("points") else p.size * 0.5)
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_add_shape(body, shape)
	var basis := Basis.from_euler(p.get("rot", Vector3.ZERO))
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(basis, p.pos))
	PhysicsServer3D.body_set_collision_layer(body, LAYER_BOUNDARY if p.get("boundary", false) else LAYER_SOLID)
	PhysicsServer3D.body_set_space(body, _space)
	_rids.append(shape)
	_bodies.append(body)


func _add_probe(radius: float, height: float) -> RID:
	var shape := PhysicsServer3D.capsule_shape_create()
	PhysicsServer3D.shape_set_data(shape, {"radius": radius, "height": height})
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_KINEMATIC)
	PhysicsServer3D.body_add_shape(body, shape, Transform3D(Basis(), Vector3(0, height * 0.5, 0)))
	PhysicsServer3D.body_set_collision_layer(body, 0)
	PhysicsServer3D.body_set_collision_mask(body, LAYER_SOLID | LAYER_BOUNDARY)
	PhysicsServer3D.body_set_space(body, _space)
	_rids.append(shape)
	_bodies.append(body)
	return body


## Sposta la capsula da `from` lungo `motion`. True se urta; dettagli in `result`.
func sweep(from: Vector3, motion: Vector3, crouched: bool) -> bool:
	queries += 1
	_params.from = Transform3D(Basis(), from)
	_params.motion = motion
	return PhysicsServer3D.body_test_motion(_crouch if crouched else _stand, _params, result)


## Normale dell'ultimo urto più opposta alla direzione data; indice in `result`.
func blocking_index(dir: Vector3) -> int:
	var best := 0
	var best_dot := INF
	for i in result.get_collision_count():
		var d := result.get_collision_normal(i).dot(dir)
		if d < best_dot:
			best_dot = d
			best = i
	return best


## Con `inside`, chi parte dentro un solido lo colpisce subito, con normale zero.
func ray(from: Vector3, to: Vector3, mask := LAYER_SOLID | LAYER_BOUNDARY, inside := false) -> Dictionary:
	queries += 1
	_ray.hit_from_inside = inside
	_ray.from = from
	_ray.to = to
	_ray.collision_mask = mask
	return _state.intersect_ray(_ray)
