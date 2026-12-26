class_name AimAssist
extends RefCounted
## Mira assistita per il pad. Vicino a un nemico visibile rallenta la levetta destra, segue in
## parte lo spostamento del bersaglio e, premendo L2, avvicina la visuale al busto. Guarda le
## posizioni mostrate, le stesse a cui il server riporta i bersagli. Non conosce i comandi: dà a
## PlayerInput un fattore e una rotazione da sommare allo sguardo.

enum Level { OFF, LIGHT, NORMAL }

const STEP := 1.0 / 240.0 ## Il fotogramma si divide in parti: a 30 al secondo la zona si attraversa in uno solo.
const BODY_REACH := 1.2 ## Metri dal busto al punto più lontano del corpo, con margine.


## Ciò che fa la mano in questo fotogramma.
class Hand:
	var turn := Vector2.ZERO ## Rotazione chiesta dalla levetta destra: imbardata, beccheggio.
	var push := 0.0 ## Corsa della levetta destra, da 0 a 1, prima della curva.
	var moving := false ## Una levetta è oltre la propria zona morta.
	var pulled := false ## L2 appena premuto, con la mira che può iniziare.
	var aiming := false ## L2 tenuto.


## Un nemico in questo fotogramma.
class Body:
	var id := 0
	var feet := Vector3.ZERO ## Estremi dell'asse del corpo.
	var head := Vector3.ZERO
	var chest := Vector3.ZERO
	var dir := Vector2.ZERO ## Direzione del busto: imbardata, beccheggio.
	var moved := Vector2.ZERO ## Suo spostamento angolare dal fotogramma prima.
	var half := 0.0 ## Semilarghezza apparente.
	var edge_hip := 0.0 ## Bordo della zona senza mira.
	var edge := 0.0 ## Bordo adesso.
	var angle := INF ## Dal mirino al punto più vicino dell'asse.
	var seen := -1 ## In vista: 1 sì, 0 no, -1 ancora da controllare.


var slow := 1.0 ## Fattore per la rotazione della levetta destra: 1 = nessun effetto.
var extra := Vector2.ZERO ## Rotazione da aggiungere: inseguimento e richiamo.
var target := 0 ## Nemico agganciato, 0 = nessuno.

var _client: GameClient
var _eye := Vector3.ZERO
var _tracks := {} ## id -> [ricomparse e pose, direzione] al fotogramma prima.
var _grip := 0.0 ## Da quanto una levetta è in uso, da 0 a 1: ai margini della zona morta l'inseguimento non va a scatti.
var _known := 0 ## Ultimo nemico agganciato, anche se ora non lo è.
var _held := 0.0 ## Da quanto è lui.
var _rival := 0 ## Chi potrebbe prenderne il posto, e da quanto.
var _rival_time := 0.0
var _pull_id := 0 ## Richiamo in corso verso questo nemico.
var _pull_left := 0.0
var _pull_room := 0.0 ## Quanto può ancora girare.
var _pull_wait := 0.0 ## Attesa prima di un altro richiamo.


func reset() -> void:
	slow = 1.0
	extra = Vector2.ZERO
	target = 0
	_known = 0
	_grip = 0.0
	_rival = 0
	_pull_id = 0
	_tracks = {}


func update(client: GameClient, look: Vector2, hand: Hand, level: Level, fraction: float, delta: float) -> void:
	slow = 1.0
	extra = Vector2.ZERO
	_pull_wait -= delta
	var s := client.state
	if not client.ready or client.sim == null or s.dead or s.frozen or s.weapon >= client.cfg.weapons.size():
		reset()
		return
	_client = client
	_eye = client.previous_pos.lerp(s.pos, fraction) + client.visual_offset + s.eyes(client.cfg) - s.pos
	var amount := WeaponSim.aim_amount(s, client.cfg)
	var recoil := Vector2(deg_to_rad(s.recoil.x), deg_to_rad(s.recoil.y))
	var bodies := _gather(look + recoil, hand.turn.length(), amount, fraction)
	var busy := s.reload > 0 or s.draw > 0 or s.climb != PlayerState.Climb.NONE # La mira non può iniziare.
	if hand.pulled or not hand.aiming or busy:
		_pull_id = 0
	if hand.pulled and level == Level.NORMAL and _pull_wait <= 0.0 and not busy:
		_start_pull(bodies, look + recoil)
	if bodies.is_empty():
		target = 0
		_rival = 0
		_pull_id = 0
		return
	var steps := maxi(ceili(delta / STEP - 0.001), 1)
	var dt := delta / steps
	var limit := deg_to_rad(GameConfig.PITCH_LIMIT_DEG)
	var total := 0.0
	for i in steps:
		_grip = minf(_grip + dt / GameConfig.ASSIST_SWITCH_TIME, 1.0) if hand.moving else 0.0
		var aim := look + recoil
		var b := _choose(bodies, aim, dt)
		var part := 1.0
		var add := Vector2.ZERO
		if b != null:
			var weight := _weight(b)
			part = _slowdown(level, amount, weight, hand.push)
			if hand.moving:
				add = _follow(b, level, amount, weight * _grip * _level_part(b, aim), hand, 1.0 / steps, dt)
			_held += dt
		if _pull_id != 0:
			add += _pull(bodies, aim, hand, dt)
		look += hand.turn * (part / steps) + add
		look.y = clampf(look.y, -limit, limit)
		total += part
		extra += add
	slow = total / steps


## Nemici vivi, non protetti ed entro la distanza che il mirino può raggiungere adesso.
func _gather(aim: Vector2, reach: float, amount: float, fraction: float) -> Array[Body]:
	var out: Array[Body] = []
	var s := _client.state
	var cfg := _client.cfg
	var zoom := lerpf(1.0, cfg.weapons[s.weapon].zoom, amount)
	var far := minf(GameConfig.ASSIST_RANGE * zoom, GameConfig.ASSIST_RANGE_MAX)
	var ahead := _direction(aim)
	var at := _client.render_tick(fraction)
	var tracks := {}
	for id: int in _client.remote_ids():
		var v := _client.remote_view(id, at)
		if v == null or v.dead or v.protected:
			continue
		var b := Body.new()
		b.id = id
		b.chest = v.pos + HitZones.chest(v.low(), cfg)
		var d := b.chest - _eye
		var distance := d.length()
		if distance > far or distance < 0.01:
			continue
		b.dir = Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
		# Ricomparse e cambi di posa, suoi o propri, spostano il bersaglio ma non sono movimento.
		var key := [v.teleports, v.low(), s.teleports, s.low()]
		if _tracks.has(id) and _tracks[id][0] == key:
			b.moved = _between(_tracks[id][1], b.dir)
		tracks[id] = [key, b.dir]
		b.half = atan(GameConfig.ASSIST_HALF_WIDTH / distance)
		b.edge_hip = maxf(clampf(b.half * GameConfig.ASSIST_EDGE_HIP,
				deg_to_rad(GameConfig.ASSIST_EDGE_HIP_MIN), deg_to_rad(GameConfig.ASSIST_EDGE_HIP_MAX)), b.half)
		if ahead.angle_to(d) > b.edge_hip + atan(BODY_REACH / distance) + reach:
			continue
		b.edge = maxf(lerpf(b.edge_hip, clampf(b.half * GameConfig.ASSIST_EDGE_AIM,
				deg_to_rad(GameConfig.ASSIST_EDGE_AIM_MIN) / zoom, deg_to_rad(GameConfig.ASSIST_EDGE_AIM_MAX)), amount), b.half)
		b.feet = v.pos + Vector3(0, cfg.body_radius, 0)
		b.head = v.pos + HitZones.head(v.low(), cfg)
		out.append(b)
	_tracks = tracks
	return out


## Il bersaglio è quello più vicino al mirino in rapporto alla propria zona. Resta lui finché è
## valido, a meno che un altro sia nettamente più vicino per un po': tra due nemici non si alterna.
func _choose(bodies: Array[Body], aim: Vector2, dt: float) -> Body:
	var best: Body = null
	var current: Body = null
	for b in bodies:
		b.angle = _angle(b, aim)
		if b.angle >= b.edge or not _visible(b):
			continue
		if b.id == target:
			current = b
		if best == null or b.angle / b.edge < best.angle / best.edge:
			best = b
	if current == null or best == current:
		_rival = 0
	elif best.angle / best.edge >= current.angle / current.edge * GameConfig.ASSIST_SWITCH_RATIO:
		_rival = 0
		best = current
	else:
		_rival_time = _rival_time + dt if _rival == best.id else dt
		_rival = best.id
		if _rival_time < GameConfig.ASSIST_SWITCH_TIME:
			best = current
	target = best.id if best != null else 0
	if target != 0 and target != _known:
		_known = target
		_held = 0.0
	return best


## Effetto pieno sul corpo, poi cala fino a zero al bordo della zona. Da vicinissimo il corpo
## riempie la zona: il calo si prende l'ultima parte, così non c'è un gradino.
static func _weight(b: Body) -> float:
	return 1.0 - smoothstep(minf(b.half, b.edge * 0.85), b.edge, b.angle)


## Quanto l'aiuto cede alla levetta destra spinta a fondo.
static func _yield(push: float) -> float:
	return clampf(inverse_lerp(GameConfig.ASSIST_YIELD_FROM, GameConfig.ASSIST_YIELD_FULL, push), 0.0, 1.0)


static func _slowdown(level: Level, amount: float, weight: float, push: float) -> float:
	var full := lerpf(GameConfig.ASSIST_SLOW_HIP[level], GameConfig.ASSIST_SLOW_AIM[level], amount)
	var out := lerpf(1.0, full, weight)
	return lerpf(out, maxf(out, GameConfig.ASSIST_YIELD_SLOW), _yield(push))


## `part`: frazione del fotogramma, lunga `dt`.
func _follow(b: Body, level: Level, amount: float, weight: float, hand: Hand, part: float, dt: float) -> Vector2:
	var out := b.moved * part * lerpf(GameConfig.ASSIST_FOLLOW_HIP[level], GameConfig.ASSIST_FOLLOW_AIM[level], amount)
	var length := _span(out, b.dir.y)
	var most := deg_to_rad(GameConfig.ASSIST_FOLLOW_MAX[level]) * dt
	if length > most:
		out *= most / length
	var turn_most := most * GameConfig.ASSIST_TURN_MAX
	out.x = clampf(out.x, -turn_most, turn_most)
	out *= weight * minf(_held / GameConfig.ASSIST_SWITCH_TIME, 1.0)
	var wanted := hand.turn.normalized()
	return out - wanted * minf(out.dot(wanted), 0.0) * _yield(hand.push)


## Con il nemico quasi in verticale un piccolo spostamento chiede mezzo giro della visuale:
## lì inseguimento e richiamo svaniscono.
static func _level_part(b: Body, aim: Vector2) -> float:
	return 1.0 - smoothstep(deg_to_rad(GameConfig.ASSIST_STEEP_FROM), deg_to_rad(GameConfig.ASSIST_STEEP_FULL), maxf(absf(b.dir.y), absf(aim.y)))


func _start_pull(bodies: Array[Body], aim: Vector2) -> void:
	var best: Body = null
	var ratio := 1.0
	for b in bodies:
		var r := _angle(b, aim) / b.edge_hip
		if r < ratio and _visible(b):
			ratio = r
			best = b
	if best == null:
		return
	_pull_id = best.id
	_pull_left = GameConfig.ASSIST_PULL_TIME
	_pull_wait = GameConfig.ASSIST_PULL_EVERY
	_pull_room = _span(_between(aim, best.dir), best.dir.y) * GameConfig.ASSIST_PULL_PART


## Un tratto del richiamo. Finisce per tempo, per spazio, se il bersaglio non è più valido o se
## la levetta destra va dall'altra parte.
func _pull(bodies: Array[Body], aim: Vector2, hand: Hand, dt: float) -> Vector2:
	for b in bodies:
		if b.id != _pull_id or not _visible(b):
			continue
		var d := _between(aim, b.dir)
		var length := _span(d, b.dir.y)
		if hand.turn.dot(d) < 0.0 or length < 1e-6:
			break
		var step := minf(minf(deg_to_rad(GameConfig.ASSIST_PULL_SPEED) * _level_part(b, aim) * minf(dt, _pull_left), _pull_room), length)
		_pull_left -= dt
		_pull_room -= step
		if _pull_left <= 1e-6 or _pull_room <= 1e-6:
			_pull_id = 0
		return d * (step / length)
	_pull_id = 0
	return Vector2.ZERO


## Busto o testa in linea libera dagli occhi: un controllo per fotogramma.
func _visible(b: Body) -> bool:
	if b.seen < 0:
		var world := _client.sim.world
		b.seen = int(world.ray(_eye, b.chest, SimWorld.LAYER_SOLID).is_empty() or world.ray(_eye, b.head, SimWorld.LAYER_SOLID).is_empty())
	return b.seen == 1


## Angolo tra il mirino e il punto più vicino dell'asse del corpo.
func _angle(b: Body, aim: Vector2) -> float:
	var dir := _direction(aim)
	var p := Geometry3D.get_closest_points_between_segments(_eye, _eye + dir * GameConfig.ASSIST_RANGE_MAX * 1.5, b.feet, b.head)[1]
	return dir.angle_to(p - _eye)


static func _direction(look: Vector2) -> Vector3:
	return -Basis.from_euler(Vector3(look.y, look.x, 0)).z


static func _between(from: Vector2, to: Vector2) -> Vector2:
	return Vector2(angle_difference(from.x, to.x), to.y - from.y)


## Angolo reale di una piccola rotazione: guardando in alto o in basso l'imbardata conta meno.
static func _span(turn: Vector2, pitch: float) -> float:
	return Vector2(turn.x * cos(pitch), turn.y).length()
