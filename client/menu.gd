class_name Menu
extends Control
## Menu costruiti da codice. Ogni schermata mette il fuoco sul primo elemento, così
## frecce e croce direzionale bastano per arrivare ovunque.

const ACCENT := Color("35d0c0")
const PANEL := Color(0.055, 0.08, 0.12, 0.94)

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
	var box := _open("main", "PROGETTO FPS", "Arena di prova: movimento e rete")
	_button(box, "Gioca da solo", func() -> void: app.play_solo())
	_button(box, "Ospita", show_host)
	_button(box, "Entra", show_join)
	_button(box, "Impostazioni", show_settings.bind(show_main))
	_button(box, "Esci", func() -> void: app.quit_game())
	_focus_first(box)


func show_host() -> void:
	var box := _open("host", "OSPITA", "Fino a %d giocatori, te compreso" % GameConfig.MAX_PLAYERS)
	_back = show_main
	var info := local_addresses()
	_text(box, "Indirizzi di questo PC da dare agli amici:")
	var list := _text(box, "\n".join(info) if info.size() else "Nessuna rete trovata", ACCENT, 26)
	list.name = "Addresses"
	_text(box, "Porta UDP: %d" % GameConfig.PORT)
	_text(box, "Nella stessa casa basta l'indirizzo qui sopra. Da case diverse può servire aprire la porta sul router, e con alcuni operatori non basta. Se Windows chiede il permesso per la rete, accetta.", Color(1, 1, 1, 0.65), 16)
	_button(box, "Avvia partita", func() -> void: app.host_game())
	_button(box, "Indietro", show_main)
	_focus_first(box)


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


func show_settings(back: Callable) -> void:
	var box := _open("settings", "IMPOSTAZIONI", "")
	_back = func() -> void:
		app.settings.save_file()
		back.call()
	_slider(box, "Sensibilità mouse", app.settings.mouse_sens, func(v: float) -> void: app.settings.mouse_sens = v)
	_slider(box, "Sensibilità pad", app.settings.pad_sens, func(v: float) -> void: app.settings.pad_sens = v)
	var fps := _button(box, _fps_label(), func() -> void: app.settings.show_fps = not app.settings.show_fps)
	fps.pressed.connect(func() -> void: fps.text = _fps_label())
	var bob := _button(box, _bob_label(), func() -> void: app.settings.sprint_bob = not app.settings.sprint_bob)
	bob.pressed.connect(func() -> void: bob.text = _bob_label())
	_button(box, "Indietro", _back)
	_focus_first(box)


func _fps_label() -> String:
	return "Mostra FPS: %s" % ("acceso" if app.settings.show_fps else "spento")


func _bob_label() -> String:
	return "Oscillazione in corsa: %s" % ("accesa" if app.settings.sprint_bob else "spenta")


func show_pause() -> void:
	var subtitle := "La partita in rete continua" if app.session.online else "Allenamento da solo"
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


func _open(name_: String, title: String, subtitle: String) -> VBoxContainer:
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
	panel.custom_minimum_size.x = 480
	side.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	_text(box, title, Color.WHITE, 44)
	if subtitle != "":
		_text(box, subtitle, Color(1, 1, 1, 0.65), 18)
	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(72, 4)
	bar.size_flags_horizontal = SIZE_SHRINK_BEGIN
	box.add_child(bar)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	return box


func _backdrop(over_game: bool) -> GradientTexture2D:
	var g := Gradient.new()
	if over_game:
		g.colors = PackedColorArray([Color(0.02, 0.04, 0.07, 0.85), Color(0.02, 0.04, 0.07, 0.25)])
	else:
		g.colors = PackedColorArray([Color("0e1623"), Color("1d3a4e")])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_to = Vector2(1, 0 if over_game else 1)
	return t


func _text(box: Container, text: String, color := Color(1, 1, 1, 0.9), size_ := 20) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 424
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", color)
	box.add_child(l)
	return l


func _button(box: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 50
	b.pressed.connect(action)
	b.gui_input.connect(_on_button_input.bind(b))
	box.add_child(b)
	return b


## Il mouse sceglie una voce solo muovendosi: fermo sotto un menu appena aperto non conta,
## e nemmeno prima che le voci siano al loro posto.
func _on_button_input(event: InputEvent, b: Button) -> void:
	if event is InputEventMouseMotion and event.relative != Vector2.ZERO \
			and Engine.get_process_frames() - _opened_at > 1 and not b.has_focus():
		b.grab_focus()


func _slider(box: Container, text: String, value: float, changed: Callable) -> void:
	var label := _text(box, "%s: %.1f" % [text, value])
	var s := HSlider.new()
	s.min_value = GameConfig.SENS_MIN
	s.max_value = GameConfig.SENS_MAX
	s.step = 0.1
	s.value = value
	s.custom_minimum_size.y = 34
	s.value_changed.connect(func(v: float) -> void:
		label.text = "%s: %.1f" % [text, v]
		changed.call(v))
	s.focus_entered.connect(func() -> void: label.add_theme_color_override("font_color", ACCENT))
	s.focus_exited.connect(func() -> void: label.add_theme_color_override("font_color", Color(1, 1, 1, 0.9)))
	box.add_child(s)


func _focus_first(box: Container) -> void:
	for c in box.get_children():
		if c is Button or c is Slider:
			c.grab_focus()
			return


static func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 22
	var panel := _style(PANEL, 28, 10)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("normal", "Button", _style(Color(1, 1, 1, 0.06), 16, 6))
	t.set_stylebox("hover", "Button", _style(Color(1, 1, 1, 0.12), 16, 6))
	t.set_stylebox("pressed", "Button", _style(ACCENT.darkened(0.3), 16, 6))
	var focus := _style(Color(ACCENT, 0.22), 16, 6)
	focus.border_width_left = 5
	focus.border_color = ACCENT
	t.set_stylebox("focus", "Button", focus)
	var edit := _style(Color(0, 0, 0, 0.45), 14, 6)
	edit.set_border_width_all(1)
	edit.border_color = Color(1, 1, 1, 0.25)
	t.set_stylebox("normal", "LineEdit", edit)
	var edit_focus := edit.duplicate()
	edit_focus.set_border_width_all(2)
	edit_focus.border_color = ACCENT
	t.set_stylebox("focus", "LineEdit", edit_focus)
	var track := _style(Color(1, 1, 1, 0.18), 0, 4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	var fill := _style(ACCENT, 0, 4)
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
