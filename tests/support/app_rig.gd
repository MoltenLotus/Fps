class_name AppRig
extends RefCounted
## L'applicazione vera, senza finestra, comandata con eventi di input simulati.

var tree: SceneTree
var app: App


func _init(tree_: SceneTree, settings_path := "user://prova_impostazioni.json") -> void:
	tree = tree_
	app = load("res://client/main.tscn").instantiate()
	app.settings.path = settings_path
	tree.root.add_child(app)


func close() -> void:
	app.stop_game()
	app.queue_free()
	await tree.process_frame


func frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func key(code: Key, pressed: bool, echo := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	e.echo = echo
	send(e)


func tap_key(code: Key) -> void:
	key(code, true)
	await tree.process_frame
	key(code, false)
	await tree.process_frame


## Scrive un testo come da tastiera.
func type(text: String) -> void:
	for ch in text:
		var e := InputEventKey.new()
		e.unicode = ch.unicode_at(0)
		e.keycode = KEY_PERIOD if ch == "." else (KEY_0 + int(ch)) as Key
		e.pressed = true
		send(e)


func button(index: JoyButton, pressed: bool, device := 0) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = index
	e.pressed = pressed
	e.pressure = float(pressed)
	send(e)


func tap(index: JoyButton) -> void:
	button(index, true)
	await tree.process_frame
	button(index, false)
	await tree.process_frame


func axis(index: JoyAxis, value: float, device := 0) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = index
	e.axis_value = value
	send(e)


func click(index: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = index
	e.pressed = pressed
	e.position = Vector2(1200, 600)
	e.global_position = e.position
	send(e)


func wheel(index: MouseButton) -> void:
	click(index, true)
	click(index, false)


func mouse(rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = rel
	e.screen_relative = rel
	send(e)


func focused() -> String:
	var c := tree.root.gui_get_focus_owner()
	return c.text if c is Button else ("" if c == null else c.get_class())


## Avvia una partita da solo e aspetta di essere nell'arena. I bot delle prove stanno fermi.
func solo(bots := 0) -> void:
	app.play_solo(bots)
	app.session.server.brain_factory = func(_d: int, _s: int) -> BotBrain: return StillBot.new()
	while app.view == null:
		await tree.physics_frame
	await frames(3)


func state() -> PlayerState:
	return app.session.client.state
