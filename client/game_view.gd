class_name GameView
extends Node3D
## Telecamera in prima persona, arena, arma, giocatori remoti, effetti e suoni. Solo disegno:
## legge lo stato e gli eventi di GameClient, non cambia nulla (a parte `client.shown`).

const DEATH_TURN := 6.0 ## Rapidità con cui la visuale si gira verso chi ha ucciso.
const CLIMB_SOUND_GAP := 0.3 ## Ripresa prima di così verso lo stesso arrivo, è la stessa manovra dopo una correzione.
const PAUSE_AFTER := 0.25 ## Simulazione ferma da tanto: anche i suoni si fermano.

var client: GameClient
var player_input: PlayerInput
var camera := Camera3D.new()
var weapon: ViewWeapon
var effects := Effects.new()
var audio := GameAudio.new()
var zoom := 1.0 ## Ingrandimento mostrato adesso.

var _avatars := {} ## id -> RemoteAvatar
var _eye := GameConfig.new().stand_eye
var _roll := 0.0
var _last_y := NAN
var _step_offset := 0.0
var _bob_weight := 0.0 ## 0 = nessuna oscillazione, 1 = piena.
var _bob_time := 0.0
var _clock := -1 ## Ultimo passo visto, per interpolare il rinculo tra due passi.
var _recoil: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _still := 0.0 ## Da quanto la simulazione non avanza.
var _killer := 0
var _killer_at := Vector3.INF ## Ultimo posto noto di chi ha ucciso.
var _death_look := Vector2.INF ## Sguardo da morti: imbardata, beccheggio.
var _mode := PlayerState.Mode.GROUND
var _fall := 0.0
var _stride := 0.0
var _climb_to := Vector3.INF ## Arrivo dell'ultima manovra sentita.
var _since_climb := 0.0
var _was := {} ## id -> ultima vista di ogni remoto, per i suoni.
var _rng := RandomNumberGenerator.new()
var _warm: RemoteAvatar
var _frames := 0


func _ready() -> void:
	add_child(ArenaView.new())
	add_child(camera)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.fov = vertical_fov()
	camera.near = 0.05
	camera.far = 200.0
	camera.make_current()
	WeaponModels.prepare(client.cfg if client != null else GameConfig.new())
	weapon = ViewWeapon.new()
	camera.add_child(weapon)
	add_child(effects)
	add_child(audio)
	weapon.cue.connect(func(sound: String) -> void: audio.play(sound))
	_warm_up()
	if client != null:
		_listen()


## Una sagoma microscopica con tutti i materiali di morte e protezione, per tre fotogrammi: così
## la prima uccisione non fa scattare l'immagine.
func _warm_up() -> void:
	var a := RemoteAvatar.new()
	camera.add_child(a)
	a.apply(Protocol.RemoteView.new(), 0.0)
	a.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.0005), Vector3(0, 0, -1))
	a._set_fade(0.5)
	a._body.material_overlay = a._shield
	_warm = a


func _listen() -> void:
	client.fired.connect(_on_fired)
	client.dry_fired.connect(func() -> void: audio.play("vuoto"))
	client.remote_fired.connect(_on_remote_fired)
	client.hit_confirmed.connect(func(h: Protocol.Hit) -> void: audio.play("colpo_testa" if h.head else "colpo"))
	client.damaged.connect(func(d: Protocol.Damage) -> void:
		audio.play("danno")
		_killer_at = d.from)
	client.killed.connect(_on_killed)
	client.match_changed.connect(func(m: Protocol.MatchChange) -> void:
		if m.phase != Protocol.Phase.TRAINING:
			audio.play("fine" if m.phase == Protocol.Phase.OVER else "inizio"))
	client.respawned.connect(_on_respawned)


## Volume generale, da 0 a 1; 0 = muto.
func set_volume(amount: float) -> void:
	GameAudio.set_volume(amount)


## Campo visivo verticale che in 16:9 dà quello orizzontale richiesto.
static func vertical_fov() -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(GameConfig.FOV_HORIZONTAL_16_9 * 0.5)) * 9.0 / 16.0))


func _process(delta: float) -> void:
	if client == null or client.status != GameClient.Status.PLAYING:
		return
	_frames += 1
	if _frames == 4:
		_warm.queue_free()
	var fraction := Engine.get_physics_interpolation_fraction()
	_still = _still + delta if client._clock == _clock else 0.0
	audio.set_paused(_still > PAUSE_AFTER)
	weapon.advance_aim(client, fraction)
	_update_camera(delta, fraction)
	_update_avatars(delta, fraction)
	weapon.update(delta, client, Vector2(player_input.yaw, player_input.pitch), camera, player_input.settings.sprint_bob)
	effects.update(delta, camera.global_transform)
	_own_sounds(delta)


func _update_camera(delta: float, fraction: float) -> void:
	var s := client.state
	var pos := client.previous_pos.lerp(s.pos, fraction) + client.visual_offset
	# I gradini si salgono di colpo nella simulazione; qui si ammorbidiscono.
	if not is_nan(_last_y) and s.mode == PlayerState.Mode.GROUND and absf(pos.y - _last_y) > 6.0 * delta:
		_step_offset = clampf(_step_offset - (pos.y - _last_y), -0.4, 0.4)
	_last_y = pos.y
	_step_offset *= exp(-14.0 * delta)
	var eye := client.cfg.crouch_eye if s.crouched else client.cfg.stand_eye
	# Durante una manovra il corpo sale già: ci si rialza con più calma.
	_eye = lerpf(_eye, eye, 1.0 - exp(-(16.0 if s.climb == PlayerState.Climb.NONE else 5.0) * delta))
	_roll = move_toward(_roll, target_roll(s), deg_to_rad(GameConfig.WALL_TILT_DEG) / GameConfig.WALL_TILT_TIME * delta)
	var bob := _update_bob(delta, s)
	var right := Vector3(cos(player_input.yaw), 0, -sin(player_input.yaw))
	camera.position = pos + Vector3(0, _eye + _step_offset + bob.y, 0) + right * bob.x
	var look := _look(delta, s, fraction)
	camera.rotation = Vector3(look.y, look.x, _roll + bob.z)
	zoom = lerpf(1.0, client.cfg.weapons[s.weapon].zoom, smoothstep(0.0, 1.0, weapon.aim)) if not s.dead else 1.0
	camera.fov = zoomed_fov(zoom)


## Lo zoom divide la tangente di metà campo visivo.
static func zoomed_fov(amount: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(vertical_fov() * 0.5)) / amount)) if amount != 1.0 else vertical_fov()


## Sguardo con il rinculo della simulazione; da morti, verso chi ha ucciso.
func _look(delta: float, s: PlayerState, fraction: float) -> Vector2:
	if client._clock != _clock:
		_clock = client._clock
		_recoil = [_recoil[1], s.recoil]
	var recoil := _recoil[0].lerp(s.recoil, fraction)
	var limit := deg_to_rad(GameConfig.PITCH_LIMIT_DEG)
	var look := Vector2(player_input.yaw + deg_to_rad(recoil.x), clampf(player_input.pitch + deg_to_rad(recoil.y), -limit, limit))
	if not s.dead:
		_death_look = Vector2.INF
		return look
	if not _death_look.is_finite():
		_death_look = Vector2(camera.rotation.y, camera.rotation.x)
	if _killer != 0 and _was.has(_killer) and not _was[_killer].dead:
		_killer_at = _was[_killer].pos + Vector3(0, 1.3, 0)
	if _killer != 0 and _killer_at.is_finite():
		var d := _killer_at - camera.position
		if d.length() > 0.5:
			var k := 1.0 - exp(-DEATH_TURN * delta)
			_death_look.x = lerp_angle(_death_look.x, atan2(-d.x, -d.z), k)
			_death_look.y = lerpf(_death_look.y, clampf(atan2(d.y, Vector2(d.x, d.z).length()), -limit, limit), k)
	return _death_look


## Oscillazione leggerissima in sprint: x laterale, y verticale (metri), z inclinazione.
## Si somma alla telecamera a cose fatte: non entra in gradini, muri, occhi, mira o simulazione.
func _update_bob(delta: float, s: PlayerState) -> Vector3:
	if not player_input.settings.sprint_bob:
		_bob_weight = 0.0
	else:
		var on := player_input.enabled and s.mode == PlayerState.Mode.GROUND and s.sprinting \
				and s.horizontal_speed() >= GameConfig.BOB_MIN_SPEED
		_bob_weight = move_toward(_bob_weight, float(on), delta / (GameConfig.BOB_IN_TIME if on else GameConfig.BOB_OUT_TIME))
	if _bob_weight == 0.0:
		_bob_time = 0.0
		return Vector3.ZERO
	# Il giro completo dura due oscillazioni verticali.
	_bob_time = fmod(_bob_time + delta, 2.0 / GameConfig.BOB_RATE)
	var half := PI * GameConfig.BOB_RATE * _bob_time
	return Vector3(sin(half) * GameConfig.BOB_LATERAL, sin(half * 2.0) * GameConfig.BOB_VERTICAL,
			-sin(half) * deg_to_rad(GameConfig.BOB_ROLL_DEG)) * _bob_weight


## Inclinazione dal lato opposto al muro, relativa a dove si guarda.
func target_roll(s: PlayerState) -> float:
	if s.mode != PlayerState.Mode.WALL:
		return 0.0
	var right := Vector3(cos(player_input.yaw), 0, -sin(player_input.yaw))
	var side := s.wall_n.dot(right) # > 0: muro a sinistra
	return -signf(side) * deg_to_rad(GameConfig.WALL_TILT_DEG) if absf(side) > 0.1 else 0.0


func _update_avatars(delta: float, fraction: float) -> void:
	var at := client.render_tick(fraction)
	client.shown = at # Chi spara dichiara ciò che vede in questo fotogramma.
	var ids := client.remote_ids()
	for id: int in _avatars.keys():
		if not id in ids:
			_avatars[id].queue_free()
			_avatars.erase(id)
			_was.erase(id)
			audio.stop_loops(id)
	for id: int in ids:
		if not _avatars.has(id):
			var fresh := RemoteAvatar.new(id)
			fresh.cfg = client.cfg
			fresh.footstep.connect(func(where: Vector3, speed: float) -> void: _remote_step(id, where, speed))
			_avatars[id] = fresh
			add_child(fresh)
		var v := client.remote_view(id, at)
		var avatar: RemoteAvatar = _avatars[id]
		if v.dead and is_nan(avatar.floor_y):
			var ground := client.sim.world.ray(v.pos + Vector3(0, 0.1, 0), v.pos + Vector3(0, -30, 0), SimWorld.LAYER_SOLID)
			avatar.floor_y = ground.position.y if not ground.is_empty() else v.pos.y
		if v.climb == PlayerState.Climb.NONE:
			avatar.ledge = Vector3.INF
		elif not avatar.ledge.is_finite():
			avatar.ledge = _ledge_near(v)
		avatar.apply(v, delta)
		_remote_sounds(id, v)
		_was[id] = v


## Il bordo a cui si aggrappa un altro giocatore, per le mani della sagoma.
func _ledge_near(v: Protocol.RemoteView) -> Vector3:
	var world := client.sim.world
	var dir := Vector3(v.vel.x, 0, v.vel.z)
	dir = dir.normalized() if dir.length() > 0.5 else Vector3.FORWARD.rotated(Vector3.UP, v.yaw)
	for ahead: float in [0.5, 0.8, 1.1, 1.4]:
		var at := v.pos + dir * ahead
		var top := world.ray(at + Vector3(0, 2.0, 0), at + Vector3(0, 0.03, 0), SimWorld.LAYER_SOLID)
		if not top.is_empty():
			var level := Vector3(0, top.position.y - 0.03 - v.pos.y, 0)
			var wall := world.ray(v.pos + level, at + level, SimWorld.LAYER_SOLID)
			var edge: Vector3 = wall.position if not wall.is_empty() else at
			return Vector3(edge.x, top.position.y, edge.z) + dir * 0.06
	return v.pos + dir * 0.6 + Vector3(0, 1.2, 0)


## Dopo un cambio di modello nelle impostazioni: subito, anche in pausa.
func refresh_models() -> void:
	weapon.refresh_model(client.cfg)
	for id: int in _avatars:
		_avatars[id].refresh_model()


# --- Eventi ---

func _on_fired(shot: Shot) -> void:
	var w := client.cfg.weapons[shot.weapon]
	weapon.fire(w)
	audio.play(SoundSynth.shot_key(w.sound), 0.0, _rng.randf_range(0.97, 1.03))
	_draw_shot(shot, weapon.muzzle_world(camera), w)


## La telecamera va subito al nuovo posto: un colpo mostrato in questo stesso passo parte da lì.
func _on_respawned() -> void:
	_last_y = NAN
	_step_offset = 0.0
	_recoil = [Vector2.ZERO, Vector2.ZERO]
	_update_camera(0.0, 1.0)
	audio.play("ricomparsa")


func _on_remote_fired(shot: Shot) -> void:
	var w := client.cfg.weapons[shot.weapon]
	var from := shot.origin
	if _avatars.has(shot.player):
		var avatar: RemoteAvatar = _avatars[shot.player]
		avatar.fire()
		from = avatar.muzzle()
	effects.flash(from, 0.20 + 0.05 * minf(w.recoil_up, 4.0))
	audio.play_at(SoundSynth.shot_key(w.sound), from, shot.player, 4.0, _rng.randf_range(0.96, 1.04))
	_draw_shot(shot, from, w)


func _draw_shot(shot: Shot, from: Vector3, w: WeaponDef) -> void:
	var small := w.pellets > 1
	for hit in client.trace(shot, client.shown if not is_nan(client.shown) else client.render_tick()):
		effects.tracer(from, hit.to, w.damage >= 50.0)
		if hit.kind == GameClient.Impact.WALL:
			effects.wall(hit.to, hit.normal, small)
		elif hit.kind == GameClient.Impact.PLAYER and hit.id != client.id:
			effects.player(hit.to, hit.normal)


func _on_killed(k: Protocol.Kill) -> void:
	if k.victim == client.id:
		_killer = k.killer
		if k.killer == 0 or k.killer == client.id:
			_killer = 0
		audio.stop_loops(0)
		audio.play("morte")
	elif k.killer == client.id:
		audio.play("uccisione")
	if k.victim != client.id and _was.has(k.victim):
		audio.play_at("morte", _was[k.victim].pos + Vector3(0, 1, 0), k.victim)


# --- Suoni del movimento ---

func _own_sounds(delta: float) -> void:
	var s := client.state
	var alive := not s.dead and not s.frozen
	_since_climb += delta
	if s.climb != PlayerState.Climb.NONE:
		if _since_climb > CLIMB_SOUND_GAP or _climb_to.distance_to(s.climb_to) > 0.5:
			audio.play(_climb_key(s.climb), 0.0, _rng.randf_range(0.95, 1.05))
		_climb_to = s.climb_to
		_since_climb = 0.0
	audio.loop("jetpack~", alive and s.jet_on)
	audio.loop("scivolata~", alive and s.mode == PlayerState.Mode.SLIDE)
	audio.loop("muro~", alive and s.mode == PlayerState.Mode.WALL)
	if not alive:
		_mode = s.mode
		_fall = 0.0
		return
	if s.mode != _mode:
		if s.mode == PlayerState.Mode.AIR and s.vel.y > 3.0 and s.climb == PlayerState.Climb.NONE:
			audio.play("salto")
		elif s.mode != PlayerState.Mode.AIR and _mode == PlayerState.Mode.AIR and _fall < -3.0:
			audio.play("atterraggio", clampf(-_fall - 12.0, -6.0, 6.0))
			_stride = 0.0
		_mode = s.mode
	_fall = s.vel.y
	var speed := s.horizontal_speed()
	if s.mode == PlayerState.Mode.GROUND and speed > 1.0:
		_stride += speed * delta
		if _stride > (2.1 if s.sprinting else 1.75):
			_stride = 0.0
			audio.play("passo_%d" % _rng.randi_range(1, 4), -7.0 if s.crouched else (2.0 if s.sprinting else 0.0), _rng.randf_range(0.93, 1.07))


static func _climb_key(kind: PlayerState.Climb) -> String:
	return "scavalca" if kind == PlayerState.Climb.VAULT else "arrampica"


func _remote_step(id: int, at: Vector3, speed: float) -> void:
	if camera.global_position.distance_to(at) < 30.0:
		audio.play_at("passo_%d" % _rng.randi_range(1, 4), at, id, 12.0 if speed > 3.0 else 4.0, _rng.randf_range(0.9, 1.05))


func _remote_sounds(id: int, v: Protocol.RemoteView) -> void:
	var at := v.pos + Vector3(0, 1, 0)
	audio.loop("jetpack~", v.jet_on and not v.dead, id, at)
	audio.loop("scivolata~", v.mode == PlayerState.Mode.SLIDE and not v.dead, id, at)
	audio.loop("muro~", v.mode == PlayerState.Mode.WALL and not v.dead, id, at)
	var old: Protocol.RemoteView = _was.get(id)
	if old == null or v.dead:
		return
	if v.teleports != old.teleports:
		audio.play_at("ricomparsa", at, id, 3.0)
		return
	if v.climb != PlayerState.Climb.NONE:
		if v.climb != old.climb:
			audio.play_at(_climb_key(v.climb), at, id, 6.0)
	elif v.mode == PlayerState.Mode.AIR and old.mode != v.mode and v.vel.y > 3.0:
		audio.play_at("salto", at, id, 6.0)
	elif old.mode == PlayerState.Mode.AIR and v.mode != old.mode and old.vel.y < -3.0:
		audio.play_at("atterraggio", v.pos, id, 6.0)
	if v.reloading != old.reloading:
		audio.play_at("caricatore_via" if v.reloading else "otturatore", at, id, 6.0)
	if v.weapon != old.weapon:
		audio.play_at("cambio", at, id, 5.0)
