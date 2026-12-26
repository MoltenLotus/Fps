class_name PlayerSim
extends RefCounted
## Unica logica di movimento e di sparo: stato + comando + passo fisso -> stato.
## La usano server, predizione del client, giocatore singolo e test.

const DT := GameConfig.DT
const SKIN := 0.002 ## Distacco dal suolo, evita correzioni di contatto e derive sulle pendenze.
const AIR_GROUND_PROBE := 0.02

var world: SimWorld
var cfg: GameConfig

## Esito dell'ultimo step(): il colpo partito, o null, e lo scatto a vuoto.
var shot: Shot
var dry := false

var _walkable_y: float
var _wall_tilt_y: float
var _touched_steep := false
var _guns: WeaponSim
var _climbs: ClimbSim


func _init(world_: SimWorld, cfg_: GameConfig) -> void:
	world = world_
	cfg = cfg_
	_guns = WeaponSim.new(cfg)
	_walkable_y = cos(deg_to_rad(cfg.max_slope_deg + 0.5))
	_wall_tilt_y = sin(deg_to_rad(cfg.wall_max_tilt_deg + 0.5))
	_climbs = ClimbSim.new(world, cfg, _walkable_y, _wall_tilt_y)


## Prima ci si muove, poi si spara dal punto raggiunto.
func step(s: PlayerState, cmd: PlayerCmd) -> void:
	shot = null
	dry = false
	var pressed := cmd.buttons & ~s.prev_buttons
	s.prev_buttons = cmd.buttons
	if s.dead or s.frozen:
		return
	_guns.begin(s, cmd, pressed)
	_move_step(s, cmd, pressed)
	shot = _guns.finish(s, cmd, pressed)
	dry = _guns.dry


func _move_step(s: PlayerState, cmd: PlayerCmd, pressed: int) -> void:
	s.coyote = maxi(s.coyote - 1, 0)
	s.jump_buffer = maxi(s.jump_buffer - 1, 0)
	s.wall_coyote = maxi(s.wall_coyote - 1, 0)
	s.slide_cooldown = maxi(s.slide_cooldown - 1, 0)
	s.slide_buffer = maxi(s.slide_buffer - 1, 0)
	s.land_grace = maxi(s.land_grace - 1, 0)
	s.impact_ticks = maxi(s.impact_ticks - 1, 0)
	if cmd.buttons & PlayerCmd.CROUCH == 0:
		s.slide_held = false
	if cmd.buttons & PlayerCmd.JUMP == 0:
		s.climb_lock = false

	var move := cmd.move()
	var yaw := cmd.yaw_rad()
	var wish := Vector3(cos(yaw), 0, -sin(yaw)) * move.x + Vector3(-sin(yaw), 0, -cos(yaw)) * move.y
	var jump_pressed := pressed & PlayerCmd.JUMP != 0
	var just_jumped := false

	if s.mode == PlayerState.Mode.GROUND or s.mode == PlayerState.Mode.SLIDE:
		if not jump_pressed and s.jump_buffer == 0:
			_ground_step(s, cmd, pressed, move, wish)
			return
		var plan := _climbs.find(s, wish, true)
		if plan != null:
			_begin_climb(s, plan)
		else:
			_jump(s)
			just_jumped = true
		jump_pressed = false
	# Da qui si è in volo o sul muro: la pressione si prenota per l'atterraggio.
	if pressed & PlayerCmd.CROUCH:
		s.slide_held = true
		s.slide_buffer = GameConfig.ticks(cfg.slide_buffer_time) + 1
	if s.climb != PlayerState.Climb.NONE:
		_climb_step(s, cmd, jump_pressed, move, wish)
		return
	if s.mode == PlayerState.Mode.WALL:
		if jump_pressed:
			_wall_jump(s)
			just_jumped = true
			jump_pressed = false
		else:
			_wall_step(s, cmd, move, wish)
			return
	if not just_jumped and cmd.buttons & PlayerCmd.JUMP and _grab(s, cmd, jump_pressed, move, wish):
		return
	_air_step(s, cmd, jump_pressed, move, wish)


# --- A terra ---

func _ground_step(s: PlayerState, cmd: PlayerCmd, pressed: int, move: Vector2, wish: Vector3) -> void:
	var crouch_held := cmd.buttons & PlayerCmd.CROUCH != 0
	if s.recharge_wait > 0:
		s.recharge_wait -= 1
	else:
		s.fuel = minf(s.fuel + DT / cfg.jet_recharge_time, 1.0)

	if s.mode == PlayerState.Mode.GROUND and _wants_slide(s, pressed):
		s.mode = PlayerState.Mode.SLIDE
		s.slide_ticks = 0
		s.crouched = true
		s.sprinting = false
		s.land_grace = 0
	# Una prenotazione vale solo per il primo passo a terra: usata o no, finisce qui.
	s.slide_held = false
	s.slide_buffer = 0

	if s.mode == PlayerState.Mode.SLIDE:
		_slide_step(s, cmd, move)
		return

	_update_crouch(s, crouch_held)
	s.sprinting = _wants_sprint(s, cmd, move)
	var speed := cfg.run_speed
	if s.crouched:
		speed = cfg.crouch_speed
	elif s.sprinting:
		speed = cfg.sprint_speed
	if _guns.aiming:
		speed = minf(speed, cfg.aim_speed)
	var h := Vector3(s.vel.x, 0, s.vel.z)
	# Su geometria statica un giocatore fermo resta esattamente dov'è.
	if h == Vector3.ZERO and wish == Vector3.ZERO:
		return
	var h1 := h.move_toward(wish * speed, cfg.ground_accel * DT)
	s.vel = h1
	_move(s, (h + h1) * 0.5 * DT, true)
	_after_ground_move(s)


## Sprint richiesto e possibile: comando attivo, in avanti, in piedi, senza sparare né mirare.
func _wants_sprint(s: PlayerState, cmd: PlayerCmd, move: Vector2) -> bool:
	var angle_ok := move.y > 0.0 and absf(move.x) <= move.y * tan(deg_to_rad(cfg.sprint_angle_deg)) + 0.01
	return cmd.buttons & PlayerCmd.SPRINT != 0 and angle_ok and not s.crouched and not _guns.no_sprint


## A terra la scivolata parte per una pressione in sprint, oppure per una pressione in volo o
## subito dopo l'atterraggio, se si è atterrati abbastanza veloci da un volo partito in sprint.
func _wants_slide(s: PlayerState, pressed: int) -> bool:
	if s.slide_cooldown > 0:
		return false
	var now := pressed & PlayerCmd.CROUCH != 0
	if s.land_grace > 0 and (now or s.slide_held or s.slide_buffer > 0):
		return s.horizontal_speed() > 0.1 # Fermati da un ostacolo non c'è direzione in cui scivolare.
	return now and s.sprinting and not _guns.no_sprint and s.horizontal_speed() >= cfg.slide_min_speed


## Non dipende dal tasto: un tocco basta per la scivolata intera.
func _slide_step(s: PlayerState, cmd: PlayerCmd, move: Vector2) -> void:
	var total := GameConfig.ticks(cfg.slide_time)
	var drop := (cfg.slide_start_speed - cfg.slide_end_speed) / total
	var v0 := cfg.slide_start_speed - drop * s.slide_ticks
	var dir := Vector3(s.vel.x, 0, s.vel.z).normalized()
	s.slide_ticks += 1
	s.vel = dir * (v0 - drop)
	_move(s, dir * (v0 - drop * 0.5) * DT, true)
	var blocked := s.horizontal_speed() < (v0 - drop) * 0.6
	_after_ground_move(s)
	if s.mode == PlayerState.Mode.SLIDE and (blocked or s.slide_ticks >= total):
		_end_slide(s)
		_update_crouch(s, cmd.buttons & PlayerCmd.CROUCH != 0)
		s.sprinting = _wants_sprint(s, cmd, move)


func _end_slide(s: PlayerState) -> void:
	s.mode = PlayerState.Mode.GROUND
	s.slide_ticks = 0
	s.slide_cooldown = GameConfig.ticks(cfg.slide_cooldown)


func _after_ground_move(s: PlayerState) -> void:
	s.vel.y = 0.0
	if _snap_to_ground(s, cfg.step_height):
		return
	_leave_ground(s)
	s.coyote = GameConfig.ticks(cfg.coyote_time) + 1


func _leave_ground(s: PlayerState) -> void:
	if s.mode != PlayerState.Mode.AIR: # In aria ci si passa con il salto poco dopo un bordo.
		s.sprint_flight = s.sprinting or s.mode == PlayerState.Mode.SLIDE
	s.land_grace = 0
	if s.mode == PlayerState.Mode.SLIDE:
		_end_slide(s)
	s.mode = PlayerState.Mode.AIR
	s.sprinting = false
	s.takeoff_speed = s.horizontal_speed()


func _jump(s: PlayerState) -> void:
	_leave_ground(s)
	s.vel.y = cfg.jump_speed
	s.coyote = 0
	s.jump_buffer = 0


func _land(s: PlayerState, cmd: PlayerCmd, move: Vector2) -> void:
	s.mode = PlayerState.Mode.GROUND
	s.sprinting = _wants_sprint(s, cmd, move)
	if s.sprint_flight and s.horizontal_speed() >= cfg.slide_min_speed:
		s.land_grace = GameConfig.ticks(cfg.slide_land_time) + 1
	s.sprint_flight = false
	s.vel.y = 0.0
	s.jet_on = false
	s.wall_runs = 0
	s.last_wall_n = Vector3.ZERO
	s.wall_coyote = 0
	s.coyote = 0
	s.recharge_wait = GameConfig.ticks(cfg.jet_recharge_delay)


# --- In aria ---

func _air_step(s: PlayerState, cmd: PlayerCmd, jump_pressed: bool, move: Vector2, wish: Vector3) -> void:
	if jump_pressed:
		if s.coyote > 0:
			_jump(s)
		elif s.wall_coyote > 0:
			_wall_jump(s)
		elif s.fuel >= cfg.jet_ignition_cost - 1e-5:
			s.fuel = maxf(s.fuel - cfg.jet_ignition_cost, 0.0)
			s.jet_on = true
			s.jet_prepaid = GameConfig.ticks(cfg.jet_ignition_cost * cfg.jet_burn_time)
		else:
			s.jump_buffer = GameConfig.ticks(cfg.jump_buffer_time) + 1
	if s.jet_on and (cmd.buttons & PlayerCmd.JUMP == 0 or (s.fuel <= 0.0 and s.jet_prepaid == 0)):
		s.jet_on = false
		s.jet_prepaid = 0
	if s.crouched:
		# Una pressione in volo non cambia il corpo: vale solo il tasto tenuto dallo stacco.
		_update_crouch(s, cmd.buttons & PlayerCmd.CROUCH != 0 and not s.slide_held)

	var h := Vector3(s.vel.x, 0, s.vel.z)
	var h1 := _air_control(s, h, wish)
	var dy := _vertical(s)
	s.vel.x = h1.x
	s.vel.z = h1.z
	var start := s.pos
	var landed := _move(s, (h + h1) * 0.5 * DT + Vector3(0, dy, 0), false)
	if _touched_steep and s.vel.y < 0.0:
		_limit_fall(s, start)
		if s.pos.distance_squared_to(start) < 4e-6 and _is_wedged(s):
			s.vel = Vector3.ZERO
			_land(s, cmd, move) # Incastrato in una fessura: lo si considera appoggiato.
			return
	if (landed or s.vel.y <= 0.0) and _snap_to_ground(s, AIR_GROUND_PROBE):
		_land(s, cmd, move)
		return
	_try_attach_wall(s, move)


## Se qualcosa frena la discesa, la caduta non accumula velocità fittizia. Il margine di un passo
## di gravità lascia accelerare chi scivola: lo spostamento è una media del passo.
func _limit_fall(s: PlayerState, start: Vector3) -> void:
	s.vel.y = maxf(s.vel.y, minf((s.pos.y - start.y) / DT, 0.0) - cfg.gravity * DT)


## Vero se, lasciato fermo qui, in 10 passi non scivolerebbe via: su una pendenza libera
## percorrerebbe oltre 10 cm. Così il punto più alto di un salto non passa per un appoggio.
func _is_wedged(s: PlayerState) -> bool:
	var g := s.copy()
	g.vel = Vector3.ZERO
	for i in 10:
		var from := g.pos
		var v0 := g.vel
		g.vel.y -= cfg.gravity * DT
		if _move(g, (v0 + g.vel) * 0.5 * DT, false):
			return false
		_limit_fall(g, from)
	return g.pos.distance_squared_to(s.pos) < 1e-4


func _air_control(s: PlayerState, h: Vector3, wish: Vector3) -> Vector3:
	var amount := wish.length()
	if amount < 0.001:
		return h
	var dir := wish / amount
	var add := clampf(cfg.air_speed * amount - h.dot(dir), 0.0, cfg.air_accel * amount * DT)
	return (h + dir * add).limit_length(minf(maxf(cfg.air_speed, s.takeoff_speed), cfg.max_horizontal_speed))


## Integra velocità verticale e carburante per un passo. Restituisce lo spostamento.
func _vertical(s: PlayerState) -> float:
	var left := DT
	var dy := 0.0
	if s.jet_on:
		var burn := DT
		if s.jet_prepaid > 0:
			s.jet_prepaid -= 1
		else:
			burn = minf(DT, s.fuel * cfg.jet_burn_time)
			s.fuel -= burn / cfg.jet_burn_time
		left -= burn
		if s.fuel <= 1e-6 and s.jet_prepaid == 0:
			s.fuel = 0.0
			s.jet_on = false
		var target := cfg.jet_target_speed
		var acc := cfg.jet_accel if s.vel.y < target else -cfg.gravity
		var t := minf(burn, (target - s.vel.y) / acc)
		dy += s.vel.y * t + 0.5 * acc * t * t
		s.vel.y += acc * t
		dy += target * (burn - t)
	var v1 := maxf(s.vel.y - cfg.gravity * left, -cfg.max_fall_speed)
	dy += (s.vel.y + v1) * 0.5 * left
	s.vel.y = v1
	return dy


# --- Muri ---

func _fast_enough_for_wall(s: PlayerState, move: Vector2) -> bool:
	return s.wall_runs < cfg.wall_max_runs and move.y > 0.1 and s.horizontal_speed() >= cfg.wall_min_speed


func _try_attach_wall(s: PlayerState, move: Vector2) -> void:
	if not _fast_enough_for_wall(s, move):
		return
	var h := Vector3(s.vel.x, 0, s.vel.z)
	var side := h.normalized().cross(Vector3.UP)
	var best_n := Vector3.ZERO
	var best_travel := Vector3.ZERO
	var best_d := 0.0
	for sgn: float in [1.0, -1.0]:
		var dir := side * sgn
		var w := _wall_contact(s, dir)
		if w.is_empty():
			continue
		var n: Vector3 = w.n
		if h.dot(n) > 0.5 or (h - n * h.dot(n)).length() < cfg.wall_min_speed:
			continue
		if s.last_wall_n != Vector3.ZERO and n.dot(s.last_wall_n) > 0.99 and absf(w.d - s.last_wall_d) < 0.1:
			continue
		var travel: Vector3 = w.travel
		if best_n == Vector3.ZERO or travel.length_squared() < best_travel.length_squared():
			best_n = n
			best_travel = travel
			best_d = w.d
	if best_n == Vector3.ZERO:
		return
	if not world.ray(s.pos + Vector3(0, 0.05, 0), s.pos - Vector3(0, cfg.wall_min_height, 0)).is_empty():
		return
	s.pos += best_travel
	if s.crouched and not _has_headroom(s): # Lo spazio che conta è quello accanto al muro.
		s.pos -= best_travel
		return
	s.crouched = false
	s.mode = PlayerState.Mode.WALL
	s.vel = (h - best_n * h.dot(best_n)).normalized() * cfg.wall_speed
	s.wall_n = best_n
	s.last_wall_n = best_n
	s.last_wall_d = best_d
	s.wall_runs += 1
	s.sprint_flight = true
	s.wall_ticks = 0
	s.jet_on = false
	s.jump_buffer = 0
	s.coyote = 0


## Parete verticale raggiungibile verso `dir`: {n, d, travel} oppure vuoto.
func _wall_contact(s: PlayerState, dir: Vector3) -> Dictionary:
	if not world.sweep(s.pos, dir * cfg.wall_reach, s.crouched):
		return {}
	var n := world.result.get_collision_normal(world.blocking_index(dir))
	var travel := world.result.get_travel()
	if absf(n.y) > _wall_tilt_y:
		return {}
	var nh := Vector3(n.x, 0, n.z).normalized()
	# Il raggio esclude gli spigoli: a metà altezza deve esserci davvero la parete.
	var from := s.pos + travel + Vector3(0, cfg.stand_height * 0.5, 0)
	var hit := world.ray(from, from - nh * (cfg.radius + 0.3), SimWorld.LAYER_SOLID)
	if hit.is_empty() or hit.normal.dot(n) < 0.98:
		return {}
	return {"n": nh, "d": nh.dot(hit.position), "travel": travel}


func _wall_step(s: PlayerState, cmd: PlayerCmd, move: Vector2, wish: Vector3) -> void:
	if move.y <= 0.1:
		_leave_wall(s)
		_air_step(s, cmd, false, move, wish)
		return
	var h := Vector3(s.vel.x, 0, s.vel.z)
	var vy0 := s.vel.y
	s.wall_ticks += 1
	if s.wall_ticks > GameConfig.ticks(cfg.wall_level_time):
		s.vel.y -= cfg.wall_slip_accel * DT
	_move(s, h * DT + Vector3(0, (vy0 + s.vel.y) * 0.5 * DT, 0), false)
	if s.vel.y <= 0.0 and _snap_to_ground(s, AIR_GROUND_PROBE):
		_land(s, cmd, move)
		return
	var h1 := Vector3(s.vel.x, 0, s.vel.z)
	var deflected := h1.length() < cfg.wall_min_speed or h1.normalized().dot(h.normalized()) < 0.99
	var contact := {} if deflected else _wall_contact(s, -s.wall_n)
	if contact.is_empty() or contact.n.dot(s.wall_n) < 0.99:
		_leave_wall(s)
		_try_attach_wall(s, move)
		return
	s.pos += contact.travel
	if s.wall_ticks >= GameConfig.ticks(cfg.wall_time):
		_leave_wall(s)


func _leave_wall(s: PlayerState) -> void:
	s.mode = PlayerState.Mode.AIR
	s.wall_ticks = 0
	s.wall_coyote = GameConfig.ticks(cfg.wall_coyote_time) + 1
	s.takeoff_speed = s.horizontal_speed()


func _wall_jump(s: PlayerState) -> void:
	_leave_wall(s)
	s.wall_coyote = 0
	var h := Vector3(s.vel.x, 0, s.vel.z)
	h = (h - s.wall_n * h.dot(s.wall_n) + s.wall_n * cfg.wall_jump_out).limit_length(cfg.max_horizontal_speed)
	s.vel = Vector3(h.x, cfg.wall_jump_up, h.z)
	s.takeoff_speed = h.length()


# --- Scavalcare e arrampicarsi ---

## Presa in volo. Vero se il passo è già compiuto.
func _grab(s: PlayerState, cmd: PlayerCmd, jump_pressed: bool, move: Vector2, wish: Vector3) -> bool:
	if s.climb_lock or s.wall_coyote > 0:
		return false
	var plan := _climbs.find(s, wish, false)
	if plan == null:
		return false
	if _fast_enough_for_wall(s, move):
		# Se questo stesso passo porta su un muro, vince la corsa.
		var g := s.copy()
		_air_step(g, cmd, jump_pressed, move, wish)
		if g.mode == PlayerState.Mode.WALL:
			s.assign(g)
			return true
	_begin_climb(s, plan)
	_climb_step(s, cmd, false, move, wish)
	return true


func _begin_climb(s: PlayerState, plan: ClimbSim.Plan) -> void:
	_leave_ground(s)
	s.coyote = 0
	s.jump_buffer = 0
	s.jet_on = false
	s.jet_prepaid = 0
	s.impact_ticks = 0
	_climbs.begin(s, plan)


## Un passo lungo il percorso, con gli urti: se qualcosa lo blocca si prosegue in volo da lì.
func _climb_step(s: PlayerState, cmd: PlayerCmd, jump_pressed: bool, move: Vector2, wish: Vector3) -> void:
	_guns.hands_busy = true
	if jump_pressed:
		s.jump_buffer = GameConfig.ticks(cfg.jump_buffer_time) + 1
	var from := s.pos
	var to := _climbs.next(s)
	if world.sweep(from, to - from, s.crouched):
		s.pos += world.result.get_travel()
		# Rasente alla parete l'urto è solo apparente: si completa lo spostamento lungo di essa.
		var rem := _slide_along(to - s.pos, world.result.get_collision_normal(world.blocking_index(to - from)))
		world.sweep(s.pos, rem, s.crouched)
	s.pos += world.result.get_travel()
	s.climb_ticks -= 1
	var dir := Vector3(s.climb_dir.x, 0, s.climb_dir.y)
	var kind := s.climb
	if s.pos.distance_squared_to(to) > 0.03 * 0.03:
		s.climb = PlayerState.Climb.NONE
		s.climb_ticks = 0
		s.vel = Vector3.ZERO
		return
	s.vel = (s.pos - from) / DT
	if s.climb_ticks > 0:
		return
	s.climb = PlayerState.Climb.NONE
	s.vel = dir * s.takeoff_speed
	if kind == PlayerState.Climb.UP:
		if wish.dot(dir) <= 0.1:
			s.vel = Vector3.ZERO
		if _snap_to_ground(s, 0.1):
			_land(s, cmd, move)


# --- Collisioni ---

func _has_headroom(s: PlayerState) -> bool:
	return not world.sweep(s.pos + Vector3(0, SKIN, 0), Vector3(0, cfg.stand_height - cfg.crouch_height, 0), true)


func _update_crouch(s: PlayerState, wanted: bool) -> void:
	if wanted:
		s.crouched = true
	elif s.crouched and _has_headroom(s):
		s.crouched = false


## Sposta con scivolamento sulle superfici. Restituisce true se ha toccato un suolo calpestabile.
func _move(s: PlayerState, motion: Vector3, grounded: bool) -> bool:
	var landed := false
	var original := Vector3(motion.x, 0, motion.z)
	var before := Vector2(s.vel.x, s.vel.z)
	_touched_steep = false
	for i in 5:
		if motion.length_squared() < 1e-12:
			break
		if not world.sweep(s.pos, motion, s.crouched):
			s.pos += world.result.get_travel()
			break
		s.pos += world.result.get_travel()
		var idx := world.blocking_index(motion)
		var n := world.result.get_collision_normal(idx)
		var point := world.result.get_collision_point(idx)
		var rem := world.result.get_remainder()
		if n.y >= _walkable_y:
			if not grounded:
				landed = true
				s.vel.y = minf(s.vel.y, 0.0)
			# Mantiene la velocità orizzontale seguendo la pendenza.
			motion = Vector3(rem.x, -(n.x * rem.x + n.z * rem.z) / n.y + 0.0005, rem.z)
			continue
		var nh := Vector3(n.x, 0, n.z)
		nh = nh.normalized() if nh.length_squared() > 1e-6 else Vector3.ZERO
		if grounded:
			if _step_up(s, rem, nh):
				break
			motion = _slide_along(rem, nh)
			s.vel = _slide_along(s.vel, nh)
		elif n.y > 0.01:
			_touched_steep = true
			motion = _slide_along(rem, n)
			if motion.y > maxf(rem.y, 0.0):
				motion = _slide_along(rem, nh)
			s.vel = _slide_along(s.vel, nh)
			if s.vel.y < 0.0:
				s.vel = _slide_down(s, n)
		else:
			motion = _slide_along(rem, n)
			var vy := s.vel.y
			s.vel = _slide_along(s.vel, n)
			s.vel.y = minf(s.vel.y, vy)
		if (motion.x * original.x + motion.z * original.z) < 0.0:
			motion.x = 0.0
			motion.z = 0.0
	# Velocità persa contro un ostacolo: chi lo supera subito dopo riparte da quella.
	var lost := roundi(before.distance_to(Vector2(s.vel.x, s.vel.z)) * 1000.0)
	if lost > 1500 and (s.impact_ticks == 0 or lost >= s.impact):
		s.impact = lost
		s.impact_ticks = GameConfig.ticks(cfg.climb_impact_time) + 1
	return landed


func _slide_along(v: Vector3, n: Vector3) -> Vector3:
	var d := v.dot(n)
	return v - n * d if d < 0.0 else v


## Velocità di discesa lungo una pendenza troppo ripida: la parte che preme sul piano si perde,
## il resto segue il piano. La pendenza da sola non porta oltre la velocità ottenibile in aria.
func _slide_down(s: PlayerState, n: Vector3) -> Vector3:
	var before := s.horizontal_speed()
	var v := _slide_along(s.vel, n)
	var h := Vector2(v.x, v.z).length()
	var top := minf(maxf(maxf(cfg.air_speed, s.takeoff_speed), before), cfg.max_horizontal_speed)
	return v * (top / h) if h > top else v


func _step_up(s: PlayerState, rem: Vector3, nh: Vector3) -> bool:
	if nh == Vector3.ZERO or rem.dot(nh) >= 0.0:
		return false
	var idx := world.blocking_index(rem)
	var point := world.result.get_collision_point(idx)
	var top := _ledge_top(point, nh, s.pos.y)
	if is_nan(top) or top - s.pos.y > cfg.step_height + 0.01:
		return false
	# Il contatto deve stare sul gradino. Più in alto c'è una parete o un passaggio basso: il
	# piano trovato è solo il pavimento, e scambiarlo per un gradino terrebbe fermi contro il
	# muro con la velocità intatta.
	if point.y > top + 0.04:
		return false
	var lift := maxf(top - s.pos.y, 0.0) + 0.01
	if world.sweep(s.pos, Vector3(0, lift, 0), s.crouched):
		return false
	var up := s.pos + world.result.get_travel()
	world.sweep(up, Vector3(rem.x, 0, rem.z), s.crouched)
	var forward := up + world.result.get_travel()
	if Vector2(forward.x - up.x, forward.z - up.z).length_squared() < 1e-8:
		return false
	world.sweep(forward, Vector3(0, -lift, 0), s.crouched)
	s.pos = forward + world.result.get_travel() + Vector3(0, SKIN, 0)
	return true


## Quota del piano calpestabile appena oltre uno spigolo, o NAN.
func _ledge_top(point: Vector3, nh: Vector3, feet: float) -> float:
	var over := point - nh * 0.03
	var hit := world.ray(Vector3(over.x, feet + cfg.step_height + 0.05, over.z), Vector3(over.x, feet - 0.05, over.z))
	if hit.is_empty() or hit.normal.y < _walkable_y:
		return NAN
	return hit.position.y


## Cerca il suolo entro `dist` e vi appoggia i piedi.
func _snap_to_ground(s: PlayerState, dist: float) -> bool:
	if not world.sweep(s.pos, Vector3(0, -dist, 0), s.crouched):
		return false
	var idx := world.blocking_index(Vector3.DOWN)
	var n := world.result.get_collision_normal(idx)
	var target := s.pos + world.result.get_travel()
	if n.y < _walkable_y:
		# Contatto con uno spigolo: è un gradino solo se sotto i piedi c'è ancora suolo.
		var nh := Vector3(n.x, 0, n.z).normalized()
		var top := _ledge_top(world.result.get_collision_point(idx), nh, target.y)
		if n.y <= 0.01 or is_nan(top) or top - target.y > cfg.step_height + 0.01:
			return false
		var below := world.ray(target + Vector3(0, 0.05, 0), target - Vector3(0, cfg.step_height + 0.02, 0))
		if below.is_empty() or below.normal.y < _walkable_y:
			return false
	s.pos.y = target.y + SKIN
	return true
