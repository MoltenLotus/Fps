class_name PlayerInput
extends Node
## Traduce tastiera, mouse e pad in comandi. Tiene da sé lo stato dei tasti, così
## perdita del fuoco e scollegamento del pad azzerano tutto con certezza.

const KEYS := {KEY_W: "up", KEY_S: "down", KEY_A: "left", KEY_D: "right",
		KEY_SHIFT: "sprint", KEY_SPACE: "jump", KEY_CTRL: "crouch"}
const PAD_BUTTONS := {JOY_BUTTON_A: "jump", JOY_BUTTON_B: "crouch"}
const PAD_SPRINT_GRACE := 0.25 ## Tempo massimo con la levetta non in avanti prima di perdere lo sprint.
const L3_BUFFER_TIME := 0.25 ## Validità di L3 premuto prima di spingere la levetta in avanti.
const STICK_SIDE_DEG := 70.0 ## Oltre questo angolo dall'avanti la levetta conta come tutta di lato.

var settings: Settings
var enabled := false ## Falso in menu e pausa: comandi neutri.
var yaw := 0.0
var pitch := 0.0

var _keys := {} ## azione -> true
var _tapped := 0 ## Pulsanti premuti e rilasciati tra due passi: non vanno persi.
var _last := 0 ## Pulsanti dell'ultimo comando.
var _repressed := 0 ## Pulsanti rilasciati e ripremuti tra due passi: prima il rilascio, poi la pressione.
var _pads := {} ## dispositivo -> {axes, buttons}
var _pad_sprint := false ## Acceso da L3, dura finché si avanza.
var _not_forward := 0 ## Passi consecutivi con la levetta non in avanti.
var _l3_left := 0 ## Passi in cui un L3 premuto senza avanzare vale ancora.
var _backward := false


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection)
	get_window().focus_exited.connect(release_all)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_all()


func release_all() -> void:
	_keys.clear()
	_pads.clear()
	_tapped = 0
	_repressed = 0
	_stop_pad_sprint()


## Riattiva i comandi ignorando i tasti usati per confermare nel menu.
func resume() -> void:
	enabled = true
	_tapped = 0
	_repressed = 0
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
		var action: String = KEYS.get(event.physical_keycode if event.physical_keycode else event.keycode, "")
		if action == "" or (action in ["sprint", "crouch"] and event.location == KEY_LOCATION_RIGHT):
			return
		_set_action(action, event.pressed)
		_check_backward()
	elif event is InputEventJoypadButton:
		var pad := _pad(event.device)
		if event.button_index == JOY_BUTTON_LEFT_STICK:
			# L3 accende soltanto: ripremerlo, anche a raffica, non spegne mai lo sprint.
			# Se non si avanza ancora, vale per i passi seguenti: decide sample().
			if event.pressed and enabled:
				if _advancing(_direction()):
					_pad_sprint = true
					_not_forward = 0
				else:
					_l3_left = GameConfig.ticks(L3_BUFFER_TIME) + 1
		elif PAD_BUTTONS.has(event.button_index):
			var action: String = PAD_BUTTONS[event.button_index]
			if event.pressed:
				_note_press(_bit(action))
				pad.buttons[action] = true
			else:
				pad.buttons.erase(action)
	elif event is InputEventJoypadMotion:
		_pad(event.device).axes[event.axis] = event.axis_value
		_check_backward()
	elif event is InputEventMouseMotion and enabled:
		var k := deg_to_rad(GameConfig.MOUSE_DEG_PER_PIXEL * settings.mouse_sens)
		_turn(-event.screen_relative.x * k, -event.screen_relative.y * k)


func _set_action(action: String, pressed: bool) -> void:
	if pressed:
		_note_press(_bit(action))
		_keys[action] = true
	else:
		_keys.erase(action)


## Da chiamare prima di registrare la nuova pressione.
func _note_press(bit: int) -> void:
	_repressed |= bit & _last & ~_held()
	_tapped |= bit


## Pulsanti tenuti adesso su un qualunque dispositivo.
func _held() -> int:
	var out := 0
	for held: Dictionary in [_keys] + _pads.values().map(func(p: Dictionary) -> Dictionary: return p.buttons):
		for action: String in held:
			out |= _bit(action)
	return out


func _bit(action: String) -> int:
	return {"jump": PlayerCmd.JUMP, "crouch": PlayerCmd.CROUCH}.get(action, 0)


func _pad(device: int) -> Dictionary:
	return _pads.get_or_add(device, {"axes": {}, "buttons": {}})


func _turn(dyaw: float, dpitch: float) -> void:
	yaw = wrapf(yaw + dyaw, -PI, PI)
	var lim := deg_to_rad(GameConfig.PITCH_LIMIT_DEG)
	pitch = clampf(pitch + dpitch, -lim, lim)


## Levetta con zona morta circolare, riscalata da 0 a 1.
func stick(axis_x: JoyAxis, axis_y: JoyAxis) -> Vector2:
	var best := Vector2.ZERO
	for device: int in _pads:
		var axes: Dictionary = _pads[device].axes
		var v := Vector2(axes.get(axis_x, 0.0), axes.get(axis_y, 0.0))
		if v.length() > best.length():
			best = v
	var n := best.length()
	if n <= GameConfig.STICK_DEADZONE:
		return Vector2.ZERO
	return best / n * minf((n - GameConfig.STICK_DEADZONE) / (1.0 - GameConfig.STICK_DEADZONE), 1.0)


## Rotazione con la levetta destra: una volta per fotogramma.
func _process(delta: float) -> void:
	if not enabled:
		return
	var v := stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	var k := deg_to_rad(GameConfig.PAD_DEG_PER_SECOND * settings.pad_sens) * delta * v.length()
	_turn(-v.x * k, -v.y * k * 0.7)


## Direzione richiesta: la tastiera, se usata, vale più della levetta.
func _direction() -> Vector2:
	var move := Vector2(int(_keys.has("right")) - int(_keys.has("left")), int(_keys.has("up")) - int(_keys.has("down")))
	if move == Vector2.ZERO:
		var ls := stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
		move = Vector2(ls.x, -ls.y)
	return move


## Vero se si va in avanti, anche in diagonale; quasi di lato non basta.
func _advancing(move: Vector2) -> bool:
	return move.y > cos(deg_to_rad(STICK_SIDE_DEG)) * move.length()


func _stop_pad_sprint() -> void:
	_pad_sprint = false
	_not_forward = 0
	_l3_left = 0
	_backward = false


## Andare indietro spegne subito lo sprint del pad, anche per meno di un passo. Una levetta
## vera spinta di lato non dà mai zero esatto in verticale: entro circa 9° conta come laterale.
func _check_backward() -> void:
	var move := _direction()
	var back := move.y < -GameConfig.STICK_DEADZONE * move.length()
	if back and not _backward:
		_stop_pad_sprint()
	_backward = back


## Un passo di simulazione: L3 premuto da poco vale appena si avanza; senza avanzare lo
## sprint resta acceso per un breve tempo, così una curva stretta non lo annulla.
## Abbassarsi lo sospende soltanto, e se ne occupa la simulazione.
func _step_pad_sprint(move: Vector2) -> void:
	if _advancing(move):
		_pad_sprint = _pad_sprint or _l3_left > 0
		_l3_left = 0
		_not_forward = 0
	else:
		_l3_left = maxi(_l3_left - 1, 0)
		_not_forward += 1
		if _not_forward > GameConfig.ticks(PAD_SPRINT_GRACE):
			_pad_sprint = false


## Comando per il prossimo passo di simulazione.
func sample() -> PlayerCmd:
	if not enabled:
		_tapped = 0
		_repressed = 0
		_last = 0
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
	return PlayerCmd.make(move, yaw, pitch, buttons)
