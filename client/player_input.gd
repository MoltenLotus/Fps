class_name PlayerInput
extends Node
## Traduce tastiera, mouse e pad in comandi. Tiene da sé lo stato dei tasti, così
## perdita del fuoco e scollegamento del pad azzerano tutto con certezza.

const KEYS := {KEY_W: "up", KEY_S: "down", KEY_A: "left", KEY_D: "right",
		KEY_SHIFT: "sprint", KEY_SPACE: "jump", KEY_CTRL: "crouch"}
const PAD_BUTTONS := {JOY_BUTTON_A: "jump", JOY_BUTTON_B: "crouch"}

var settings: Settings
var enabled := false ## Falso in menu e pausa: comandi neutri.
var yaw := 0.0
var pitch := 0.0

var _keys := {} ## azione -> true
var _tapped := 0 ## Pulsanti premuti e rilasciati tra due passi: non vanno persi.
var _pads := {} ## dispositivo -> {axes, buttons}
var _pad_sprint := false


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
	_pad_sprint = false


## Riattiva i comandi ignorando i tasti usati per confermare nel menu.
func resume() -> void:
	enabled = true
	_tapped = 0
	_keys.erase("jump")
	for device: int in _pads:
		_pads[device].buttons.clear()


func _on_joy_connection(device: int, connected: bool) -> void:
	if not connected:
		_pads.erase(device)
		_pad_sprint = false


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.echo:
			return
		var action: String = KEYS.get(event.physical_keycode if event.physical_keycode else event.keycode, "")
		if action == "" or (action in ["sprint", "crouch"] and event.location == KEY_LOCATION_RIGHT):
			return
		_set_action(action, event.pressed)
	elif event is InputEventJoypadButton:
		var pad := _pad(event.device)
		if event.button_index == JOY_BUTTON_LEFT_STICK:
			if event.pressed and enabled:
				_pad_sprint = not _pad_sprint
		elif PAD_BUTTONS.has(event.button_index):
			var action: String = PAD_BUTTONS[event.button_index]
			if event.pressed:
				pad.buttons[action] = true
				_tapped |= _bit(action)
			else:
				pad.buttons.erase(action)
	elif event is InputEventJoypadMotion:
		_pad(event.device).axes[event.axis] = event.axis_value
	elif event is InputEventMouseMotion and enabled:
		var k := deg_to_rad(GameConfig.MOUSE_DEG_PER_PIXEL * settings.mouse_sens)
		_turn(-event.screen_relative.x * k, -event.screen_relative.y * k)


func _set_action(action: String, pressed: bool) -> void:
	if pressed:
		_keys[action] = true
		_tapped |= _bit(action)
	else:
		_keys.erase(action)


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


## Comando per il prossimo passo di simulazione.
func sample() -> PlayerCmd:
	if not enabled:
		_tapped = 0
		_pad_sprint = false
		return PlayerCmd.make(Vector2.ZERO, yaw, pitch, 0)
	var move := Vector2(int(_keys.has("right")) - int(_keys.has("left")), int(_keys.has("up")) - int(_keys.has("down")))
	var ls := stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	if ls != Vector2.ZERO and move == Vector2.ZERO:
		move = Vector2(ls.x, -ls.y)
	var buttons := _tapped
	_tapped = 0
	for held: Dictionary in [_keys] + _pads.values().map(func(p: Dictionary) -> Dictionary: return p.buttons):
		for action: String in held:
			buttons |= _bit(action)
	# Lo sprint del pad è un interruttore: si spegne da fermi, indietreggiando o abbassandosi.
	if move.y <= 0.0 or buttons & PlayerCmd.CROUCH:
		_pad_sprint = false
	if _keys.has("sprint") or _pad_sprint:
		buttons |= PlayerCmd.SPRINT
	return PlayerCmd.make(move, yaw, pitch, buttons)
