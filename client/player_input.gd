class_name PlayerInput
extends Node
## Traduce tastiera, mouse e pad in comandi. Tiene da sé lo stato dei tasti, così
## perdita del fuoco e scollegamento del pad azzerano tutto con certezza.

const KEYS := {KEY_W: "up", KEY_S: "down", KEY_A: "left", KEY_D: "right",
		KEY_SHIFT: "sprint", KEY_SPACE: "jump", KEY_CTRL: "crouch", KEY_R: "reload", KEY_TAB: "scores"}
const MOUSE_BUTTONS := {MOUSE_BUTTON_LEFT: "fire", MOUSE_BUTTON_RIGHT: "aim"}
const PAD_BUTTONS := {JOY_BUTTON_A: "jump", JOY_BUTTON_B: "crouch", JOY_BUTTON_X: "reload",
		JOY_BUTTON_BACK: "scores", JOY_BUTTON_TOUCHPAD: "scores"}
const TRIGGERS := {JOY_AXIS_TRIGGER_RIGHT: "fire", JOY_AXIS_TRIGGER_LEFT: "aim"}
const BITS := {"jump": PlayerCmd.JUMP, "crouch": PlayerCmd.CROUCH, "fire": PlayerCmd.FIRE,
		"aim": PlayerCmd.AIM, "reload": PlayerCmd.RELOAD}
## Una pressione fatta in un menu non vale in gioco, nemmeno se il tasto resta giù.
const GAME_ONLY := ["fire", "aim", "reload", "scores"]

var settings: Settings
var client: GameClient ## Partita in corso: serve per arma, zoom e mira assistita.
## Falso in menu e pausa: comandi neutri. Spegnendolo si rilasciano sparo, mira e simili.
var enabled := false:
	set(on):
		enabled = on
		if not on:
			_drop_game_only()
var yaw := 0.0
var pitch := 0.0

var _keys := {} ## azione -> true
var _tapped := 0 ## Pulsanti premuti e rilasciati tra due passi: non vanno persi.
var _last := 0 ## Pulsanti dell'ultimo comando.
var _repressed := 0 ## Pulsanti rilasciati e ripremuti tra due passi: prima il rilascio, poi la pressione.
var _pads := {} ## dispositivo -> {axes, buttons, triggers}
var _wanted := 0 ## Arma richiesta per il prossimo comando: indice + 1.
var _assist := AimAssist.new()
var _hand := AimAssist.Hand.new()
var _aim_pulled := false ## L2 premuto dopo l'ultimo fotogramma.
var _on_pad := false ## Il pad è l'ultimo dispositivo usato: solo allora c'è la mira assistita.
var _hands_off := INF ## Secondi dall'ultimo uso voluto di mouse o tastiera.
var _typing := {} ## Tasti della tastiera premuti, anche quelli senza azione.
var _mouse_trail: Array = [] ## Ultimi movimenti del mouse: [istante, spostamento].
var _time := 0.0
var _pad_sprint := false ## Acceso da L3, dura finché si avanza.
var _not_forward := 0 ## Passi consecutivi con la levetta non in avanti.
var _l3_left := 0 ## Passi in cui un L3 premuto senza avanzare vale ancora.
var _back_steps := 0 ## Passi consecutivi con la levetta indietro.


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection)
	get_window().focus_exited.connect(release_all)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_all()


func release_all() -> void:
	_keys.clear()
	_typing.clear()
	for device: int in _pads: # I grilletti restano noti: ancora tirati non valgono come nuova pressione.
		_pads[device].axes.clear()
		_pads[device].buttons.clear()
	_tapped = 0
	_repressed = 0
	_wanted = 0
	_stop_pad_sprint()


func _drop_game_only() -> void:
	_wanted = 0
	for held: Dictionary in _held_sets():
		for action: String in GAME_ONLY:
			held.erase(action)


## Classifica richiesta (si tiene premuto).
func wants_scores() -> bool:
	return enabled and _held_sets().any(func(h: Dictionary) -> bool: return h.has("scores"))


## Riattiva i comandi ignorando i tasti usati per confermare nel menu.
func resume() -> void:
	enabled = true
	_tapped = 0
	_repressed = 0
	_wanted = 0
	_stop_pad_sprint()
	_keys.erase("jump")
	for device: int in _pads:
		_pads[device].buttons.clear()


func _on_joy_connection(device: int, connected: bool) -> void:
	if not connected:
		_pads.erase(device)
		_stop_pad_sprint()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.echo:
			return
		_note_hands()
		var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
		if event.pressed:
			_typing[code] = true
		else:
			_typing.erase(code)
		if event.pressed and code >= KEY_1 and code < KEY_1 + weapon_count():
			_want_weapon(code - KEY_1)
		var action: String = KEYS.get(code, "")
		if action == "" or (action in ["sprint", "crouch"] and event.location == KEY_LOCATION_RIGHT):
			return
		_set_action(action, event.pressed)
	elif event is InputEventMouseButton:
		if MOUSE_BUTTONS.has(event.button_index):
			_set_action(MOUSE_BUTTONS[event.button_index], event.pressed)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
			_next_weapon(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
	elif event is InputEventJoypadButton:
		_note_pad()
		var pad := _pad(event.device)
		if event.button_index == JOY_BUTTON_LEFT_STICK:
			# L3 accende soltanto: ripremerlo, anche a raffica, non spegne mai lo sprint.
			# Se non si avanza ancora, vale per i passi seguenti: decide sample().
			if event.pressed and enabled:
				if _advancing(_direction()):
					_pad_sprint = true
					_not_forward = 0
				else:
					_l3_left = GameConfig.ticks(GameConfig.L3_BUFFER_TIME) + 1
		elif event.button_index == JOY_BUTTON_Y:
			if event.pressed:
				_next_weapon(1)
		elif PAD_BUTTONS.has(event.button_index):
			_set_action(PAD_BUTTONS[event.button_index], event.pressed, pad.buttons)
	elif event is InputEventJoypadMotion:
		var pad := _pad(event.device)
		if TRIGGERS.has(event.axis):
			_on_trigger(pad, event.axis, event.axis_value)
			return
		pad.axes[event.axis] = event.axis_value
	elif event is InputEventMouseMotion and enabled:
		_note_mouse(event.screen_relative)
		var k := deg_to_rad(GameConfig.MOUSE_DEG_PER_PIXEL * settings.mouse_sens) / zoom()
		_turn(-event.screen_relative.x * k, -event.screen_relative.y * k)


func _set_action(action: String, pressed: bool, held := _keys) -> void:
	if not pressed:
		held.erase(action)
	elif enabled or not action in GAME_ONLY:
		_note_press(_bit(action))
		held[action] = true


## Soglie diverse per premere e rilasciare. Un grilletto già tirato in un menu va prima rilasciato.
func _on_trigger(pad: Dictionary, axis: JoyAxis, value: float) -> void:
	var was: bool = pad.triggers.get(axis, false)
	var on := value >= GameConfig.TRIGGER_OFF if was else value > GameConfig.TRIGGER_ON
	pad.triggers[axis] = on
	if on != was:
		_set_action(TRIGGERS[axis], on, pad.buttons)
		_aim_pulled = _aim_pulled or (on and TRIGGERS[axis] == "aim" and enabled)


func weapon_count() -> int:
	return client.cfg.weapons.size() if client != null else 0


## Più richieste prima del prossimo comando: vale l'ultima.
func _want_weapon(index: int) -> void:
	if enabled:
		_wanted = index + 1


func _next_weapon(step: int) -> void:
	if weapon_count() > 0:
		var from := _wanted - 1 if _wanted > 0 else client.state.weapon
		_want_weapon(posmod(from + step, weapon_count()))


## Ingrandimento attuale: la sensibilità si divide per questo.
func zoom() -> float:
	if client == null or client.state.weapon >= weapon_count():
		return 1.0
	return lerpf(1.0, client.cfg.weapons[client.state.weapon].zoom, WeaponSim.aim_amount(client.state, client.cfg))


## Mouse e tastiera spengono subito la mira assistita.
func _note_hands() -> void:
	_on_pad = false
	_hands_off = 0.0


## Il mouse conta solo se si sposta davvero: il suo rumore e un touchpad sfiorato si annullano o
## restano piccoli. Vale lo spostamento netto da un punto qualunque degli ultimi istanti.
func _note_mouse(by: Vector2) -> void:
	if _mouse_trail.is_empty() or _mouse_trail[-1][0] != _time:
		_mouse_trail.append([_time, by])
	else:
		_mouse_trail[-1][1] += by
	while _time - _mouse_trail[0][0] > GameConfig.ASSIST_MOUSE_TIME:
		_mouse_trail.pop_front()
	var net := Vector2.ZERO
	for i in range(_mouse_trail.size() - 1, -1, -1):
		net += _mouse_trail[i][1]
		if net.length() >= GameConfig.ASSIST_MOUSE_PIXELS:
			_note_hands()
			return


func _note_pad() -> void:
	if _hands_off >= GameConfig.ASSIST_PAD_RETURN and _typing.is_empty():
		_on_pad = true


## Il pad è in uso adesso. Una levetta deve uscire dalla zona morta e da un minimo: se appena
## deriva, mentre si gioca col mouse, non conta.
func _pad_in_use() -> bool:
	for device: int in _pads:
		var pad: Dictionary = _pads[device]
		if not pad.buttons.is_empty() or pad.triggers.values().has(true) \
				or _tilt(pad, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y).length() > maxf(settings.deadzone_left, GameConfig.ASSIST_PAD_STICK) \
				or _tilt(pad, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y).length() > maxf(settings.deadzone_right, GameConfig.ASSIST_PAD_STICK):
			return true
	return false


func has_pad() -> bool:
	return not _pads.is_empty() or not Input.get_connected_joypads().is_empty()


## Da chiamare prima di registrare la nuova pressione.
func _note_press(bit: int) -> void:
	_repressed |= bit & _last & ~_held()
	_tapped |= bit


func _held_sets() -> Array:
	return [_keys] + _pads.values().map(func(p: Dictionary) -> Dictionary: return p.buttons)


## Pulsanti tenuti adesso su un qualunque dispositivo.
func _held() -> int:
	var out := 0
	for held: Dictionary in _held_sets():
		for action: String in held:
			out |= _bit(action)
	return out


func _bit(action: String) -> int:
	return BITS.get(action, 0)


func _pad(device: int) -> Dictionary:
	return _pads.get_or_add(device, {"axes": {}, "buttons": {}, "triggers": {}})


func _turn(dyaw: float, dpitch: float) -> void:
	yaw = wrapf(yaw + dyaw, -PI, PI)
	var lim := deg_to_rad(GameConfig.PITCH_LIMIT_DEG)
	pitch = clampf(pitch + dpitch, -lim, lim)


static func _tilt(pad: Dictionary, axis_x: JoyAxis, axis_y: JoyAxis) -> Vector2:
	return Vector2(pad.axes.get(axis_x, 0.0), pad.axes.get(axis_y, 0.0))


## Posizione letta, prima della zona morta: quella del pad più inclinato.
func raw_stick(axis_x: JoyAxis, axis_y: JoyAxis) -> Vector2:
	var best := Vector2.ZERO
	for device: int in _pads:
		var v := _tilt(_pads[device], axis_x, axis_y)
		if v.length() > best.length():
			best = v
	return best


## Levetta con la sua zona morta circolare, riscalata da 0 a 1.
func stick(axis_x: JoyAxis, axis_y: JoyAxis) -> Vector2:
	var raw := raw_stick(axis_x, axis_y)
	var zone := settings.deadzone_left if axis_x == JOY_AXIS_LEFT_X else settings.deadzone_right
	var n := raw.length()
	if n <= zone:
		return Vector2.ZERO
	return raw / n * minf((n - zone) / (1.0 - zone), 1.0)


## Rotazione con la levetta destra: una volta per fotogramma. La mira assistita cambia solo lo
## sguardo locale, prima che diventi un comando.
func _process(delta: float) -> void:
	_time += delta
	_hands_off += delta
	if not _on_pad and _pad_in_use():
		_note_pad()
	var pulled := _aim_pulled
	_aim_pulled = false
	if not enabled:
		_assist.reset()
		return
	var v := stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	var push := v.length()
	# La direzione è già in `v`: qui serve solo quanto la curva cambia la lunghezza.
	var gain := push if settings.pad_curve == Settings.Response.STANDARD or push == 0.0 else Settings.response(settings.pad_curve, push) / push
	var k := delta * gain / zoom() * _aim_sens()
	var turn_x := -v.x * (deg_to_rad(GameConfig.PAD_DEG_PER_SECOND * settings.pad_sens_x) * k)
	var turn_y := -v.y * (deg_to_rad(GameConfig.PAD_DEG_PER_SECOND * settings.pad_sens_y) * k) * GameConfig.PAD_VERTICAL
	if not _on_pad or settings.aim_assist == AimAssist.Level.OFF or client == null:
		_assist.reset()
		_turn(turn_x, turn_y)
		return
	_hand.turn = Vector2(turn_x, turn_y)
	_hand.push = push
	_hand.moving = push > 0.0 or stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) != Vector2.ZERO
	_hand.pulled = pulled and _wanted == 0
	_hand.aiming = _pads.values().any(func(p: Dictionary) -> bool: return p.buttons.has("aim"))
	_assist.update(client, Vector2(yaw, pitch), _hand, settings.aim_assist, Engine.get_physics_interpolation_fraction(), delta)
	_turn(turn_x * _assist.slow + _assist.extra.x, turn_y * _assist.slow + _assist.extra.y)


## Sensibilità in mira: entra insieme allo zoom.
func _aim_sens() -> float:
	if client == null or client.state.weapon >= weapon_count():
		return 1.0
	return lerpf(1.0, settings.pad_sens_aim, WeaponSim.aim_amount(client.state, client.cfg))


## Direzione richiesta: la tastiera, se usata, vale più della levetta.
func _direction() -> Vector2:
	var move := Vector2(int(_keys.has("right")) - int(_keys.has("left")), int(_keys.has("up")) - int(_keys.has("down")))
	if move == Vector2.ZERO:
		var ls := stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
		move = Vector2(ls.x, -ls.y)
	return move


## Vero se si va in avanti, anche in diagonale; quasi di lato non basta.
func _advancing(move: Vector2) -> bool:
	return move.y > cos(deg_to_rad(GameConfig.STICK_SIDE_DEG)) * move.length()


func _stop_pad_sprint() -> void:
	_pad_sprint = false
	_not_forward = 0
	_l3_left = 0
	_back_steps = 0


## Oltre STICK_BACK_DEG si va indietro. Di lato una levetta vera oscilla un po' anche
## all'indietro: conta ancora come laterale.
func _going_back(move: Vector2) -> bool:
	return move.y < cos(deg_to_rad(GameConfig.STICK_BACK_DEG)) * move.length()


## Un passo di simulazione: L3 premuto da poco vale appena si avanza; senza avanzare lo
## sprint resta acceso per un breve tempo, così una curva stretta non lo annulla.
## Abbassarsi lo sospende soltanto, e se ne occupa la simulazione.
func _step_pad_sprint(move: Vector2) -> void:
	# Il pad manda i due assi uno alla volta: tornando avanti da un lato la levetta può sembrare
	# indietro per un istante. Servono due passi di fila.
	_back_steps = _back_steps + 1 if _going_back(move) else 0
	if _back_steps == 2:
		_pad_sprint = false
		_l3_left = 0
	if _advancing(move):
		_pad_sprint = _pad_sprint or _l3_left > 0
		_l3_left = 0
		_not_forward = 0
	else:
		_l3_left = maxi(_l3_left - 1, 0)
		_not_forward += 1
		if _not_forward > GameConfig.ticks(GameConfig.PAD_SPRINT_GRACE):
			_pad_sprint = false


## Comando per il prossimo passo di simulazione.
func sample() -> PlayerCmd:
	if not enabled:
		_tapped = 0
		_repressed = 0
		_last = 0
		_wanted = 0
		_stop_pad_sprint()
		return PlayerCmd.make(Vector2.ZERO, yaw, pitch, 0)
	var move := _direction()
	_step_pad_sprint(move)
	var buttons := (_tapped | _held()) & ~_repressed
	_tapped = _repressed
	_repressed = 0
	_last = buttons
	if _keys.has("sprint") or _pad_sprint:
		buttons |= PlayerCmd.SPRINT
	var weapon := _wanted
	_wanted = 0
	return PlayerCmd.make(move, yaw, pitch, buttons, weapon)
