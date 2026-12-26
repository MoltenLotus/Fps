class_name ClimbSim
extends RefCounted
## Parte di PlayerSim che riguarda scavalcare e arrampicarsi: cerca il bordo e disegna il percorso.
## Tutto lo stato sta in PlayerState; qui non si sposta nessuno.

const CLEAR := 0.02 ## Distanza tra il corpo e lo spigolo mentre lo si aggira.
const LIFT := 0.01 ## Quota sopra il piano a cui si passa.
const ON_TOP := 0.2 ## Arrivo di chi sale: centro del corpo oltre il bordo.
const EPS := 0.005


## Una manovra possibile, tutta decisa alla partenza.
class Plan:
	var kind := PlayerState.Climb.NONE
	var to := Vector3.ZERO ## Piedi all'arrivo.
	var dir := Vector3.ZERO ## Orizzontale.
	var arc := Vector2.ZERO ## Lungo `dir`: dal bordo all'arrivo, e raggio della curva attorno al bordo.
	var ticks := 0
	var crouched := false
	var speed := 0.0 ## Velocità all'uscita.


var world: SimWorld
var cfg: GameConfig

var _walkable_y: float
var _wall_tilt_y: float


func _init(world_: SimWorld, cfg_: GameConfig, walkable_y: float, wall_tilt_y: float) -> void:
	world = world_
	cfg = cfg_
	_walkable_y = walkable_y
	_wall_tilt_y = wall_tilt_y


## La manovra che parte da qui spingendo verso `wish`, o null. Al massimo 12 interrogazioni, una
## o due se davanti non c'è nulla, una sola in volo davanti a una parete alta.
func find(s: PlayerState, wish: Vector3, grounded: bool) -> Plan:
	if wish.length() < cfg.climb_push - EPS:
		return null
	if not grounded and (s.vel.y < -cfg.climb_fall_speed or (s.jet_on and s.vel.y > cfg.climb_jet_speed)):
		return null
	var highest := cfg.climb_height if grounded else cfg.climb_air_height
	var lowest := cfg.step_height if grounded else cfg.climb_air_min - 2.0 * EPS
	var push := wish.normalized()
	if not grounded and s.vel.dot(push) < -1.0:
		return null # Si allontana, per esempio con un salto dal muro.
	var spare := 1 # Una sola interrogazione in più per i casi rari.

	# Davanti. In basso la capsula è più stretta del corpo: si cerca di un raggio più lontano.
	var from := s.pos
	var reach := (cfg.climb_reach_fast if grounded else cfg.climb_air_reach) + cfg.radius
	if not grounded:
		# In volo si cerca a ogni passo, quindi prima un raggio, molto più leggero: dove c'è una parete
		# più alta della portata non resta spazio per i piedi, nemmeno se davanti c'è un bordo.
		var high := from + Vector3(0, highest + 0.06, 0)
		if not world.ray(high, high + push * (cfg.radius * 2.0 + ON_TOP - CLEAR), SimWorld.LAYER_SOLID).is_empty():
			return null
	if not world.sweep(from, push * reach, s.crouched):
		return null
	var idx := world.blocking_index(push)
	if grounded and world.result.get_collision_normal(idx).y >= _walkable_y:
		# In salita: si segue il pavimento.
		var n := world.result.get_collision_normal(idx)
		spare = 0
		from += world.result.get_travel()
		if not world.sweep(from, push * reach + Vector3(0, -push.dot(n) / n.y * reach + EPS, 0), s.crouched):
			return null
		idx = world.blocking_index(push)
	var normal := world.result.get_collision_normal(idx)
	if normal.dot(push) > -0.1 or (grounded and normal.y >= _walkable_y) or Vector2(normal.x, normal.z).length_squared() < 1e-6:
		return null
	for i in world.result.get_collision_count():
		if world.result.get_collision_point(i).y - s.pos.y > highest + 0.05 and world.result.get_collision_normal(i).dot(push) < -0.5:
			return null # Parete più alta della portata.
	var touch := world.result.get_collision_point(idx)
	var body := from + world.result.get_travel()
	var nh := Vector3(normal.x, 0, normal.z).normalized()

	# Il piano sopra il bordo.
	var top := _down(touch - nh * 0.04, s.pos.y + highest + 0.06, s.pos.y)
	if spare > 0 and not top.is_empty() and top.normal.y > 0.0 and top.normal.y <= _wall_tilt_y:
		spare = 0 # Parete appena inclinata all'indietro: il bordo è più in là.
		top = _down(touch - nh * (0.04 + highest * _wall_tilt_y), s.pos.y + highest + 0.06, s.pos.y)
	if top.is_empty() or top.normal.y < _walkable_y:
		return null
	# La parete appena sotto il bordo.
	var level := minf(top.position.y, _plane_y(top, touch)) - 0.03
	var wall := world.ray(Vector3(body.x, level, body.z) + nh * 0.05, Vector3(top.position.x, level, top.position.z), SimWorld.LAYER_SOLID)
	if wall.is_empty() or absf(wall.normal.y) > _wall_tilt_y:
		return null
	var out := Vector3(wall.normal.x, 0, wall.normal.z).normalized()
	var facing := -push.dot(out)
	if facing < cos(deg_to_rad(cfg.climb_angle_deg + 0.5)):
		return null
	var edge := Vector3(wall.position.x, 0, wall.position.z)
	var top_y := _plane_y(top, edge)
	var height := top_y - s.pos.y
	if height <= lowest + EPS or height > highest + EPS:
		return null

	# Distanza dal corpo, non dalla parte stretta della capsula.
	var entry := maxf(s.vel.dot(push), 0.0)
	if s.impact_ticks > 0:
		entry = maxf(entry, s.vel.dot(push) + s.impact * 0.001 * facing)
	var pace := clampf(entry / cfg.sprint_speed, 0.0, 1.0)
	var width := Vector2(touch.x - body.x, touch.z - body.z).length()
	var gap := (body - s.pos).dot(push) - maxf(cfg.radius - width, 0.0) / facing
	if gap > (lerpf(cfg.climb_reach, cfg.climb_reach_fast, pace) if grounded else cfg.climb_air_reach) + EPS:
		return null
	var ahead := (s.pos - edge).dot(out) / facing # Dal centro del corpo al bordo.
	if not grounded and s.vel.y > 0.0 and not s.jet_on and _passes(ahead, facing, height, s.vel.dot(push), s.vel.y):
		return null

	# Oltre l'ostacolo e sopra: arrivi possibili.
	var arc := Vector2(0, (cfg.radius + CLEAR) / facing)
	var vault: Plan = null
	var depth := INF
	if height <= cfg.vault_height + EPS:
		var probe := Vector3(edge.x, level, edge.z)
		var back := world.ray(probe + push * (cfg.vault_depth + CLEAR), probe - out * EPS, SimWorld.LAYER_SOLID, true)
		if not back.is_empty() and back.normal != Vector3.ZERO:
			depth = (back.position - probe).dot(push)
			arc.x = depth + (cfg.radius + CLEAR) / facing
			var to := s.pos + push * (ahead + arc.x)
			var floor_ := _down(to, top_y + 0.05, top_y - cfg.vault_drop)
			if not floor_.is_empty() and floor_.normal.y >= _walkable_y and floor_.position.y < top_y - 0.04:
				vault = _plan(PlayerState.Climb.VAULT, Vector3(to.x, top_y + LIFT, to.z), push, arc,
						lerpf(cfg.vault_time, cfg.vault_time_fast, pace), clampf(entry * cfg.vault_keep, cfg.climb_out_speed, cfg.sprint_speed))
	var up: Plan = null
	if depth >= cfg.climb_depth - EPS:
		var t := clampf((height - cfg.climb_air_height) / (cfg.climb_height - cfg.climb_air_height), 0.0, 1.0)
		var to := s.pos + push * (ahead + ON_TOP / facing)
		var dir := push
		var stand := _down(to + push * (cfg.climb_depth - 0.01 - ON_TOP / facing), top_y + cfg.climb_depth + 0.05, top_y - cfg.climb_depth - 0.05)
		var side := Vector3(edge.x - body.x, 0, edge.z - body.z).slide(out)
		if stand.is_empty() and spare > 0 and side.length() > 0.05:
			# Spigolo preso di lato: il centro del corpo non è davanti all'ostacolo, ci si sposta verso di esso.
			to = edge - out * ON_TOP + side.normalized() * ON_TOP
			dir = Vector3(to.x - s.pos.x, 0, to.z - s.pos.z).normalized()
			stand = _down(to - out * (cfg.climb_depth - 0.01 - ON_TOP), top_y + cfg.climb_depth + 0.05, top_y - cfg.climb_depth - 0.05)
		if not stand.is_empty() and stand.normal.y >= _walkable_y and -dir.dot(out) > 0.3:
			to.y = maxf(top_y, _plane_y(stand, to) + cfg.radius * (1.0 / stand.normal.y - 1.0)) + LIFT
			up = _plan(PlayerState.Climb.UP, to, dir, Vector2(ON_TOP, cfg.radius + CLEAR) / -dir.dot(out),
					lerpf(cfg.climb_time, cfg.climb_time_high, t), cfg.climb_out_speed)
	if vault == null and up == null:
		return null

	# Spazio: in piedi se si può, altrimenti abbassati. Chi scavalca passa anche per l'arrivo di chi sale.
	var standing := not s.crouched or not world.sweep(s.pos + Vector3(0, PlayerSim.SKIN, 0), Vector3(0, cfg.stand_height - cfg.crouch_height, 0), true)
	var free := [_room(s, vault, up, false) if standing else 0, 0]
	if free[0] == 0 or (vault != null and free[0] < 2):
		free[1] = _room(s, vault, up, true)
	for want: int in [2, 1]:
		for low in 2:
			if free[low] == want:
				var plan := vault if want == 2 else up
				plan.crouched = low == 1
				return plan
	return null


func begin(s: PlayerState, plan: Plan) -> void:
	s.climb = plan.kind
	s.climb_lock = true
	s.climb_to = plan.to
	s.climb_dir = Vector2(plan.dir.x, plan.dir.z)
	s.climb_arc = plan.arc
	s.climb_ticks = plan.ticks
	s.crouched = plan.crouched
	s.takeoff_speed = plan.speed


## Dove devono stare i piedi alla fine di questo passo: su dritti fino allo spigolo, una curva che lo
## aggira, poi in piano. Si riparte sempre da dove si è, a velocità costante fino all'arrivo.
func next(s: PlayerState) -> Vector3:
	var dir := Vector3(s.climb_dir.x, 0, s.climb_dir.y)
	var beyond := s.climb_arc.x
	var at := Vector2((s.climb_to - s.pos).dot(dir) - beyond, s.climb_to.y - s.pos.y) # Prima del bordo, sotto l'arrivo.
	var path: Array[Vector2] = [at]
	if at.x > 0.0:
		var size := Vector2(s.climb_arc.y, cfg.radius + CLEAR)
		var angle := maxf(acos(minf(at.x / size.x, 1.0)), asin(1.0 - clampf(at.y / size.y, 0.0, 1.0)))
		var n := ceili((PI * 0.5 - angle) / 0.26)
		for i in n + 1:
			var a := lerpf(angle, PI * 0.5, i / float(maxi(n, 1)))
			path.append(Vector2(size.x * cos(a), size.y * (1.0 - sin(a))))
	path.append(Vector2(-beyond, 0))
	var left := 0.0
	for i in range(1, path.size()):
		left += path[i].distance_to(path[i - 1])
	left /= maxi(s.climb_ticks, 1)
	for i in range(1, path.size()):
		var step := path[i].distance_to(path[i - 1])
		if step >= left:
			at = path[i - 1].lerp(path[i], left / maxf(step, 1e-6))
			break
		left -= step
		at = path[i]
	var to := s.climb_to - dir * (at.x + beyond)
	to.y = s.climb_to.y - at.y
	return to


## Bordo a cui ci si appoggia, per il disegno.
static func ledge(s: PlayerState) -> Vector3:
	return s.climb_to - Vector3(s.climb_dir.x, 0, s.climb_dir.y) * s.climb_arc.x


func _plan(kind: PlayerState.Climb, to: Vector3, dir: Vector3, arc: Vector2, time: float, speed: float) -> Plan:
	var p := Plan.new()
	p.kind = kind
	p.to = to
	p.dir = dir
	p.arc = arc
	p.ticks = GameConfig.ticks(time)
	p.speed = speed
	return p


## Quale arrivo è libero per questo corpo: 2 = oltre l'ostacolo, 1 = sopra, 0 = nessuno.
func _room(s: PlayerState, vault: Plan, up: Plan, low: bool) -> int:
	var far := vault if vault != null else up
	var length := (far.to - s.pos).dot(far.dir)
	var before := maxf(length - far.arc.x - far.arc.y, 0.0) # Tratto libero prima dello spigolo.
	var rise := far.dir * before + Vector3(0, far.to.y - s.pos.y, 0)
	if _advance(s.pos, rise, low) < rise.length() - CLEAR:
		return 0
	var over := _advance(s.pos + rise, far.dir * (length - before), low)
	if vault != null and over >= length - before - CLEAR:
		return 2
	return int(up != null and over >= (up.to - s.pos).dot(up.dir) - before - CLEAR and absf(up.to.y - far.to.y) < 0.05)


func _advance(from: Vector3, motion: Vector3, low: bool) -> float:
	world.sweep(from, motion, low)
	return world.result.get_travel().dot(motion.normalized())


## Vero se un salto in salita supera il bordo da solo: la capsula non lo tocca mai.
func _passes(ahead: float, facing: float, height: float, speed: float, rise: float) -> bool:
	for k in 5:
		var x := minf(cfg.radius / facing * (1.0 - k / 4.0), ahead)
		var t := (ahead - x) / maxf(speed, 0.01)
		var across := x * facing
		if rise * t - 0.5 * cfg.gravity * t * t < height - cfg.radius + sqrt(maxf(cfg.radius * cfg.radius - across * across, 0.0)):
			return false
	return true


func _down(at: Vector3, from_y: float, to_y: float) -> Dictionary:
	return world.ray(Vector3(at.x, from_y, at.z), Vector3(at.x, to_y, at.z), SimWorld.LAYER_SOLID)


## Quota del piano colpito, prolungato fino alla verticale di `at`.
static func _plane_y(hit: Dictionary, at: Vector3) -> float:
	var n: Vector3 = hit.normal
	var p: Vector3 = hit.position
	return p.y - (n.x * (at.x - p.x) + n.z * (at.z - p.z)) / n.y
