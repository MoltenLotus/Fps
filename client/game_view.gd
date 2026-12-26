class_name GameView
extends Node3D
## Telecamera in prima persona, arena e giocatori remoti. Solo disegno: non cambia lo stato.

var client: GameClient
var player_input: PlayerInput
var camera := Camera3D.new()

var _avatars := {} ## id -> RemoteAvatar
var _eye := GameConfig.new().stand_eye
var _roll := 0.0
var _last_y := NAN
var _step_offset := 0.0
var _bob_weight := 0.0 ## 0 = nessuna oscillazione, 1 = piena.
var _bob_time := 0.0


func _ready() -> void:
	add_child(ArenaView.new())
	add_child(camera)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.fov = vertical_fov()
	camera.near = 0.05
	camera.far = 200.0
	camera.make_current()


## Campo visivo verticale che in 16:9 dà quello orizzontale richiesto.
static func vertical_fov() -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(GameConfig.FOV_HORIZONTAL_16_9 * 0.5)) * 9.0 / 16.0))


func _process(delta: float) -> void:
	if client == null or client.status != GameClient.Status.PLAYING:
		return
	var fraction := Engine.get_physics_interpolation_fraction()
	_update_camera(delta, fraction)
	_update_avatars(delta, fraction)


func _update_camera(delta: float, fraction: float) -> void:
	var s := client.state
	var pos := client.previous_pos.lerp(s.pos, fraction) + client.visual_offset
	# I gradini si salgono di colpo nella simulazione; qui si ammorbidiscono.
	if not is_nan(_last_y) and s.mode == PlayerState.Mode.GROUND and absf(pos.y - _last_y) > 6.0 * delta:
		_step_offset = clampf(_step_offset - (pos.y - _last_y), -0.4, 0.4)
	_last_y = pos.y
	_step_offset *= exp(-14.0 * delta)
	var eye := client.cfg.crouch_eye if s.crouched else client.cfg.stand_eye
	_eye = lerpf(_eye, eye, 1.0 - exp(-16.0 * delta))
	_roll = move_toward(_roll, target_roll(s), deg_to_rad(GameConfig.WALL_TILT_DEG) / GameConfig.WALL_TILT_TIME * delta)
	var bob := _update_bob(delta, s)
	var right := Vector3(cos(player_input.yaw), 0, -sin(player_input.yaw))
	camera.position = pos + Vector3(0, _eye + _step_offset + bob.y, 0) + right * bob.x
	camera.rotation = Vector3(player_input.pitch, player_input.yaw, _roll + bob.z)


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
	for id: int in ids:
		if not _avatars.has(id):
			_avatars[id] = RemoteAvatar.new(id)
			add_child(_avatars[id])
		_avatars[id].apply(client.remote_view(id, at), delta)
