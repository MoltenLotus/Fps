class_name Menu
extends Control
## Menu costruiti da codice. Ogni schermata mette il fuoco sul primo elemento, così
## frecce e croce direzionale bastano per arrivare ovunque.

const ACCENT := Color("c9a35e")
const PANEL := Color(0.05, 0.055, 0.065, 0.95)
const DIFFICULTIES := ["facile", "normale", "difficile"]
const ASSIST_LEVELS := ["Spenta", "Leggera", "Normale"]
const CURVES := ["Standard", "Lineare", "Dinamica"]

var app: App
var screen := ""
var _root: MarginContainer
var _back := Callable()
var _error: Label
var _ip: LineEdit
var _opened_at := 0 ## Fotogramma di apertura della schermata.


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	theme = _make_theme()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel") and _back.is_valid():
		get_viewport().set_input_as_handled()
		_back.call()


func close() -> void:
	screen = ""
	_back = Callable()
	_clear()
	hide()


# --- Schermate ---

func show_main() -> void:
	var box := _open("main", "PROGETTO FPS", "Tutti contro tutti, da soli o in rete")
	_button(box, "Gioca da solo", show_solo)
	_button(box, "Ospita", show_host)
	_button(box, "Entra", show_join)
	_button(box, "Impostazioni", show_settings.bind(show_main))
	_button(box, "Esci", func() -> void: app.quit_game())
	_focus_first(box)
	var corner := MarginContainer.new()
	corner.size_flags_vertical = SIZE_SHRINK_END
	corner.add_theme_constant_override("margin_left", 96)
	corner.add_theme_constant_override("margin_bottom", 22)
	_root.add_child(corner)
	_text(corner, version_text(), Color(1, 1, 1, 0.75), 18).name = "Version"


## La versione del progetto sta solo in project.godot, quella di rete solo in Protocol.
static func version_text() -> String:
	return "Versione %s (rete %d)" % [ProjectSettings.get_setting("application/config/version"), Protocol.VERSION]


func show_solo() -> void:
	var box := _open("solo", "GIOCA DA SOLO", "Scegli gli avversari controllati dal computer")
	_back = _leave_bots
	_bot_choices(box)
	_button(box, "Avvia partita", func() -> void: app.play_solo(app.settings.bots, app.settings.bot_difficulty)).grab_focus()
	_button(box, "Indietro", _back)


## Numero e difficoltà dei bot. Senza bot la difficoltà resta scelta, ma non conta.
func _bot_choices(box: Container) -> void:
	_choice(box, "Bot", range(GameConfig.MAX_PLAYERS).map(func(n: int) -> String: return str(n) if n else "nessuno"),
			app.settings.bots, func(i: int) -> void: app.settings.bots = i)
	_choice(box, "Difficoltà", DIFFICULTIES, app.settings.bot_difficulty,
			func(i: int) -> void: app.settings.bot_difficulty = i as BotBrain.Difficulty)


func _leave_bots() -> void:
	app.settings.save_file()
	show_main()


func show_host() -> void:
	var box := _open("host", "OSPITA", "Fino a %d giocatori, te compreso. I bot lasciano il posto a chi entra." % GameConfig.MAX_PLAYERS)
	_back = _leave_bots
	var info := local_addresses()
	_text(box, "Indirizzi da dare agli amici (porta UDP %d):" % GameConfig.PORT, Color(1, 1, 1, 0.9), 18)
	var list := _text(box, "   ".join(info) if info.size() else "Nessuna rete trovata", ACCENT, 24)
	list.name = "Addresses"
	_text(box, "Nella stessa casa basta l'indirizzo qui sopra. Da case diverse può servire aprire la porta sul router, e con alcuni operatori non basta. Se Windows chiede il permesso di rete, accetta.", Color(1, 1, 1, 0.6), 15)
	_bot_choices(box)
	_button(box, "Avvia partita", func() -> void:
		app.host_game(GameConfig.PORT, app.settings.bots, app.settings.bot_difficulty)).grab_focus()
	_button(box, "Indietro", _back)


func show_join() -> void:
	var box := _open("join", "ENTRA", "Scrivi l'indirizzo IP di chi ospita")
	_back = show_main
	_ip = LineEdit.new()
	_ip.placeholder_text = "es. 192.168.1.20"
	_ip.text = app.settings.last_ip
	_ip.select_all_on_focus = true
	_ip.keep_editing_on_text_submit = true
	_ip.gui_input.connect(_on_ip_input)
	_ip.max_length = 45
	_ip.focus_entered.connect(_ip.edit)
	_ip.custom_minimum_size.y = 52
	_ip.text_submitted.connect(func(_t: String) -> void: _try_join())
	box.add_child(_ip)
	_error = _text(box, "", Color("ff8a7a"), 18)
	_button(box, "Entra", _try_join)
	_button(box, "Indietro", show_main)
	_ip.grab_focus()


func _try_join() -> void:
	if not app.join_game(_ip.text):
		_error.text = App.address_error(_ip.text)
		_ip.grab_focus()
		_ip.select_all()


## Senza questo, la prima pressione di Esc servirebbe solo a lasciare il campo, e le frecce
## non ne uscirebbero.
func _on_ip_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_ip.accept_event()
		show_main()
		return
	# In modifica il campo tratterrebbe le frecce Su e Giù. Su dal primo elemento va all'ultimo.
	var to: Control = null
	if event.is_action_pressed("ui_down", true):
		to = _ip.find_next_valid_focus()
	elif event.is_action_pressed("ui_up", true):
		to = _ip.find_prev_valid_focus()
	if to != null:
		_ip.accept_event()
		to.grab_focus()


func show_connecting(address: String) -> void:
	var box := _open("connecting", "UN ATTIMO", "Collegamento a %s…" % address if address != "" else "Preparo l'arena…")
	_back = func() -> void: app.stop_game()
	_button(box, "Annulla", _back)
	_focus_first(box)


func show_settings(back: Callable, from_controller := false) -> void:
	var box := _open("settings", "IMPOSTAZIONI", "")
	_back = func() -> void:
		app.settings.save_file()
		back.call()
	var sens := [GameConfig.SENS_MIN, GameConfig.SENS_MAX, 0.1]
	_slider(box, "Sensibilità mouse: %.1f", sens, app.settings.mouse_sens, func(v: float) -> void: app.settings.mouse_sens = v)
	_slider(box, "Volume: %.0f%%", [0, 100, 5], app.settings.volume * 100.0, func(v: float) -> void:
		app.settings.volume = v / 100.0
		app.settings.apply_volume())
	var pad := _button(box, "Controller", show_controller.bind(back))
	var fps := _button(box, _fps_label(), func() -> void: app.settings.show_fps = not app.settings.show_fps)
	fps.pressed.connect(func() -> void: fps.text = _fps_label())
	_choice(box, "Limite FPS", ["schermo", "nessuno"], int(not app.settings.fps_limited), func(i: int) -> void:
		app.settings.fps_limited = i == 0
		app.settings.apply_fps_limit())
	_choice(box, "Fucile d'assalto", ["nuovo", "vecchio"], int(not app.settings.new_rifle), func(i: int) -> void: app.choose_rifle(i == 0))
	var bob := _button(box, _bob_label(), func() -> void: app.settings.sprint_bob = not app.settings.sprint_bob)
	bob.pressed.connect(func() -> void: bob.text = _bob_label())
	_button(box, "Indietro", _back)
	if from_controller:
		pad.grab_focus()
	else:
		_focus_first(box)


## Voci del pad, con le levette dal vivo accanto. `back` è dove porta Indietro da Impostazioni.
func show_controller(back: Callable, reset := false) -> void:
	var s := app.settings
	var box := _open("controller", "CONTROLLER", "", 600)
	_back = func() -> void:
		s.save_file()
		show_settings(back, true)
	var sens := [GameConfig.SENS_MIN, GameConfig.SENS_MAX, 0.1]
	var zone := [GameConfig.STICK_DEADZONE_MIN, GameConfig.STICK_DEADZONE_MAX, 0.01]
	_choice(box, "Mira assistita", ASSIST_LEVELS, s.aim_assist, func(i: int) -> void: s.aim_assist = i as AimAssist.Level)
	_slider(box, "Sensibilità orizzontale: %.1f", sens, s.pad_sens_x, func(v: float) -> void: s.pad_sens_x = v, 290)
	_slider(box, "Sensibilità verticale: %.1f", sens, s.pad_sens_y, func(v: float) -> void: s.pad_sens_y = v, 290)
	_slider(box, "Sensibilità in mira: %.2f", [GameConfig.PAD_AIM_SENS_MIN, GameConfig.PAD_AIM_SENS_MAX, 0.05], s.pad_sens_aim,
			func(v: float) -> void: s.pad_sens_aim = v, 290)
	_choice(box, "Curva di risposta", CURVES, s.pad_curve, func(i: int) -> void: s.pad_curve = i as Settings.Response)
	_slider(box, "Zona morta sinistra: %.2f", zone, s.deadzone_left, func(v: float) -> void: s.deadzone_left = v, 290)
	_slider(box, "Zona morta destra: %.2f", zone, s.deadzone_right, func(v: float) -> void: s.deadzone_right = v, 290)
	var restore := _button(box, "Ripristina predefiniti", func() -> void:
		s.reset_controller()
		show_controller(back, true))
	_button(box, "Indietro", _back)
	var side := MarginContainer.new()
	side.size_flags_horizontal = SIZE_SHRINK_END
	side.size_flags_vertical = SIZE_SHRINK_CENTER
	side.add_theme_constant_override("margin_right", 48)
	_root.add_child(side)
	var panel := PanelContainer.new()
	side.add_child(panel)
	panel.add_child(StickView.new(app.player_input, s))
	for c: Control in box.find_children("*", "Control", true, false):
		if c.focus_mode != FOCUS_NONE:
			c.gui_input.connect(_ignore_sticks.bind(c))
	if reset:
		restore.grab_focus()
	else:
		_focus_first(box)


## Qui le levette si provano: non devono spostare il fuoco né cambiare i valori.
func _ignore_sticks(event: InputEvent, c: Control) -> void:
	if event is InputEventJoypadMotion:
		c.accept_event()


func _fps_label() -> String:
	return "Mostra FPS: %s" % ("acceso" if app.settings.show_fps else "spento")


func _bob_label() -> String:
	return "Oscillazione in corsa: %s" % ("accesa" if app.settings.sprint_bob else "spenta")


func show_pause() -> void:
	var subtitle := "La partita in rete continua: puoi essere colpito" if app.session.online else "La partita è ferma"
	var box := _open("pause", "PAUSA", subtitle)
	_back = func() -> void: app.resume()
	if app.session.online and app.session.server != null:
		_text(box, "Indirizzi: %s   Porta: %d" % ["  ".join(local_addresses()), app.session.port], ACCENT, 18)
	_button(box, "Riprendi", _back)
	_button(box, "Impostazioni", show_settings.bind(show_pause))
	_button(box, "Torna al menu", func() -> void: app.stop_game())
	_focus_first(box)


func show_message(title: String, body: String) -> void:
	var box := _open("message", title.to_upper(), "")
	_back = show_main
	_text(box, body)
	_button(box, "Torna al menu", show_main)
	_focus_first(box)


## Indirizzi IPv4 utili agli altri giocatori; prima quelli di rete domestica.
static func local_addresses() -> PackedStringArray:
	var home := PackedStringArray()
	var other := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.contains(":") or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("192.168.") or a.begins_with("10."):
			home.append(a)
		else:
			other.append(a)
	return home + other


# --- Costruzione ---

func _clear() -> void:
	if _root != null:
		remove_child(_root)
		_root.queue_free()
		_root = null


func _open(name_: String, title: String, subtitle: String, width := 500.0) -> VBoxContainer:
	_clear()
	show()
	screen = name_
	_opened_at = Engine.get_process_frames()
	_back = Callable()
	_root = MarginContainer.new()
	_root.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_root)
	var shade := TextureRect.new()
	shade.texture = _backdrop(name_ in ["pause"] or app.view != null)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_root.add_child(shade)
	var side := MarginContainer.new()
	side.size_flags_horizontal = SIZE_SHRINK_BEGIN
	side.add_theme_constant_override("margin_left", 96)
	_root.add_child(side)
	var panel := PanelContainer.new()
	panel.size_flags_vertical = SIZE_SHRINK_CENTER
	panel.custom_minimum_size.x = width
	side.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_text(box, title, Color(0.96, 0.96, 0.95), 38)
	if subtitle != "":
		_text(box, subtitle, Color(1, 1, 1, 0.65), 18)
	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(56, 3)
	bar.size_flags_horizontal = SIZE_SHRINK_BEGIN
	box.add_child(bar)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	return box


func _backdrop(over_game: bool) -> GradientTexture2D:
	var g := Gradient.new()
	if over_game:
		g.colors = PackedColorArray([Color(0.02, 0.025, 0.03, 0.88), Color(0.02, 0.025, 0.03, 0.3)])
	else:
		g.colors = PackedColorArray([Color("0f1114"), Color("2b3036")])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_to = Vector2(1, 0 if over_game else 1)
	return t


func _text(box: Container, text: String, color := Color(1, 1, 1, 0.9), size_ := 20) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 444
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", color)
	box.add_child(l)
	return l


func _button(box: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	return _add_button(box, b)


func _add_button(box: Container, b: Button) -> Button:
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 46
	b.gui_input.connect(_on_button_input.bind(b))
	box.add_child(b)
	return b


func _choice(box: Container, label: String, values: Array, index: int, changed: Callable) -> void:
	_add_button(box, Choice.new(label, values, index, changed))


## Voce con più valori: sinistra e destra la cambiano, conferma passa al successivo.
class Choice:
	extends Button
	const SIDE := 44.0 ## Larghezza delle due frecce, a destra.
	const VALUE := 124.0

	var label := ""
	var values := []
	var index := 0
	var _changed: Callable
	var _side := 0 ## Levetta spinta di lato: vale una volta per spinta.

	func _init(label_: String, values_: Array, index_: int, changed: Callable) -> void:
		label = label_
		values = values_
		index = index_
		_changed = changed
		text = "%s: %s" % [label, values[index]]
		for c: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(c, Color.TRANSPARENT) # Il testo si disegna sotto, su due colonne.
		pressed.connect(func() -> void: pick(posmod(index + 1, values.size())))

	func pick(to: int) -> void:
		to = clampi(to, 0, values.size() - 1)
		if to == index:
			return
		index = to
		text = "%s: %s" % [label, values[index]]
		_changed.call(index)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		var step := int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true))
		if event is InputEventJoypadMotion:
			if event.axis != JOY_AXIS_LEFT_X:
				return
			step = step if step != _side else 0
			if absf(event.axis_value) < 0.4:
				_side = 0
			elif step != 0:
				_side = step
		if step != 0:
			accept_event()
			pick(index + step)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.position.x > size.x - SIDE * 2 - VALUE:
			accept_event() # Sulle frecce il mouse sceglie il verso.
			grab_focus()
			if event.pressed:
				pick(index + (1 if event.position.x > size.x - SIDE - VALUE * 0.5 else -1))

	func _draw() -> void:
		var font := get_theme_default_font()
		var y := size.y * 0.5 + 8
		draw_string(font, Vector2(16, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.9))
		draw_string(font, Vector2(size.x - SIDE - VALUE, y), str(values[index]), HORIZONTAL_ALIGNMENT_CENTER, VALUE, 22, ACCENT)
		for side: int in [-1, 1]:
			var at := Vector2(size.x - SIDE * 0.5 - (SIDE + VALUE if side < 0 else 0.0), size.y * 0.5)
			var usable := index > 0 if side < 0 else index < values.size() - 1
			var tip := Vector2(5.0 * side, 0)
			draw_polyline([at + Vector2(-tip.x, -8), at + tip, at + Vector2(-tip.x, 8)], Color(1, 1, 1, 0.85 if usable else 0.2), 2.0, true)


## Il mouse sceglie una voce solo muovendosi: fermo sotto un menu appena aperto non conta,
## e nemmeno prima che le voci siano al loro posto.
func _on_button_input(event: InputEvent, b: Button) -> void:
	if event is InputEventMouseMotion and event.relative != Vector2.ZERO \
			and Engine.get_process_frames() - _opened_at > 1 and not b.has_focus():
		b.grab_focus()


## `limits`: minimo, massimo e passo. `wide`: spazio per la scritta.
func _slider(box: Container, text: String, limits: Array, value: float, changed: Callable, wide := 232.0) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var label := _text(row, (text % value).replace(".", ","))
	label.custom_minimum_size.x = wide
	var s := HSlider.new()
	s.min_value = limits[0]
	s.max_value = limits[1]
	s.step = limits[2]
	s.value = value
	s.custom_minimum_size.y = 40
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.value_changed.connect(func(v: float) -> void:
		label.text = (text % v).replace(".", ",")
		changed.call(v))
	s.focus_entered.connect(func() -> void: label.add_theme_color_override("font_color", ACCENT))
	s.focus_exited.connect(func() -> void: label.add_theme_color_override("font_color", Color(1, 1, 1, 0.9)))
	row.add_child(s)


func _focus_first(box: Container) -> void:
	for c: Control in box.find_children("*", "Control", true, false):
		if c is Button or c is Slider:
			c.grab_focus()
			return


static func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 22
	var panel := _style(PANEL, 28, 3)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("normal", "Button", _style(Color(1, 1, 1, 0.05), 16, 2))
	t.set_stylebox("hover", "Button", _style(Color(1, 1, 1, 0.1), 16, 2))
	t.set_stylebox("pressed", "Button", _style(ACCENT.darkened(0.45), 16, 2))
	var focus := _style(Color(ACCENT, 0.16), 16, 0)
	focus.border_width_left = 3
	focus.border_color = ACCENT
	t.set_stylebox("focus", "Button", focus)
	var edit := _style(Color(0, 0, 0, 0.45), 14, 2)
	edit.set_border_width_all(1)
	edit.border_color = Color(1, 1, 1, 0.25)
	t.set_stylebox("normal", "LineEdit", edit)
	var edit_focus := edit.duplicate()
	edit_focus.set_border_width_all(2)
	edit_focus.border_color = ACCENT
	t.set_stylebox("focus", "LineEdit", edit_focus)
	var track := _style(Color(1, 1, 1, 0.18), 0, 0)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", track)
	var fill := _style(ACCENT, 0, 0)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	return t


static func _style(color: Color, margin: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	if margin == 16:
		s.content_margin_top = 8
		s.content_margin_bottom = 8
	return s
