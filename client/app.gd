class_name App
extends Node
## Applicazione: menu, partita in corso, pausa.

var settings := Settings.new()
var player_input := PlayerInput.new()
var menu := Menu.new()
var hud := Hud.new()
var view: GameView
var session: Session
var paused := false


func _ready() -> void:
	_bind_pad_to_menu()
	settings.load_file()
	settings.apply_volume()
	settings.apply_rifle()
	settings.apply_fps_limit()
	player_input.settings = settings
	hud.settings = settings
	hud.player_input = player_input
	add_child(player_input)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	layer.add_child(menu)
	hud.hide()
	menu.app = self
	menu.show_main()
	for arg in OS.get_cmdline_user_args():
		if arg == "--solo":
			play_solo.call_deferred(settings.bots, settings.bot_difficulty)
		elif arg == "--ospita":
			host_game.call_deferred(GameConfig.PORT, settings.bots, settings.bot_difficulty)
		elif arg.begins_with("--entra="):
			join_game.call_deferred(arg.trim_prefix("--entra="))


## Le azioni predefinite di Godot non assegnano conferma e indietro al pad.
func _bind_pad_to_menu() -> void:
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var e := InputEventJoypadButton.new()
		e.device = -1
		e.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], e):
			InputMap.action_add_event(pair[0], e)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		settings.save_file()
		if session != null:
			session.close()


func play_solo(bots := 0, difficulty := BotBrain.Difficulty.NORMAL) -> void:
	settings.save_file()
	_begin(Session.solo(bots, difficulty))


func host_game(port := GameConfig.PORT, bots := 0, difficulty := BotBrain.Difficulty.NORMAL) -> void:
	settings.save_file()
	var s := Session.hosting(port, bots, difficulty)
	if s == null:
		menu.show_message("Porta occupata", "La porta UDP %d è già in uso su questo PC. Chiudi l'altra partita ospitata e riprova." % port)
		return
	_begin(s)


## Perché un indirizzo non si può usare; vuoto se va bene. Il gioco usa solo IPv4.
static func address_error(address: String) -> String:
	address = address.strip_edges()
	if address.contains(":") and address.is_valid_ip_address():
		return "Gli indirizzi IPv6 non sono supportati. Chiedi a chi ospita l'indirizzo IPv4, per esempio 192.168.1.20"
	if not address.is_valid_ip_address() or address == "0.0.0.0":
		return "Indirizzo IP non valido. Esempio: 192.168.1.20"
	return ""


## Restituisce false se l'indirizzo non è utilizzabile (vedi address_error).
func join_game(address: String, port := GameConfig.PORT) -> bool:
	address = address.strip_edges()
	if address_error(address) != "":
		return false
	var s := Session.joining(address, port)
	if s == null:
		menu.show_message("Collegamento non riuscito", "Impossibile raggiungere %s." % address)
		return true
	settings.last_ip = address
	settings.save_file()
	menu.show_connecting(address)
	session = s
	return true


func _begin(s: Session) -> void:
	session = s
	menu.show_connecting("")


func _physics_process(_delta: float) -> void:
	if session == null or solo_paused():
		return
	session.tick(player_input.sample())
	if session.client.status == GameClient.Status.ENDED:
		var reason := session.client.end_reason
		stop_game()
		_explain(reason)
	elif view == null and session.client.ready:
		_enter_arena()


func _enter_arena() -> void:
	var c := session.client
	_face_center()
	c.respawned.connect(_face_center) # Prima di GameView, che poi sposta la telecamera.
	player_input.client = c
	view = GameView.new()
	view.client = c
	view.player_input = player_input
	add_child(view)
	hud.online = session.online
	hud.client = c
	hud.show()
	resume()


## All'ingresso e a ogni ricomparsa si guarda verso il centro dell'arena. Cambia solo lo sguardo
## dei prossimi comandi: quelli già inviati restano com'erano.
func _face_center() -> void:
	var at := session.client.state.pos
	player_input.yaw = atan2(at.x, at.z)
	player_input.pitch = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if view == null:
		return
	var start: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed
	var esc: bool = event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo
	if not paused and (start or esc):
		pause()
		get_viewport().set_input_as_handled()
	elif paused and start:
		resume()
		get_viewport().set_input_as_handled()


## Da soli la pausa ferma tutto: simulazione, bot, tempo, effetti e suoni sotto GameView.
func solo_paused() -> bool:
	return paused and session != null and not session.online


## Cambia subito l'arma propria e quella degli altri, anche a partita ferma.
func choose_rifle(new: bool) -> void:
	settings.new_rifle = new
	settings.apply_rifle()
	if view != null:
		view.refresh_models()


func pause() -> void:
	paused = true
	player_input.enabled = false
	hud.menu_open = true
	if solo_paused():
		hud.frozen = true
		view.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.show_pause()


func resume() -> void:
	paused = false
	hud.menu_open = false
	hud.frozen = false
	if view != null:
		view.process_mode = Node.PROCESS_MODE_INHERIT
	settings.save_file()
	menu.close()
	player_input.resume()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func stop_game() -> void:
	if session != null:
		session.close()
		session = null
	if view != null:
		view.queue_free()
		view = null
	paused = false
	hud.client = null
	hud.hide()
	player_input.enabled = false
	player_input.client = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.show_main()


func quit_game() -> void:
	stop_game()
	get_tree().quit()


func _explain(reason: GameClient.End) -> void:
	match reason:
		GameClient.End.UNREACHABLE:
			menu.show_message("Host irraggiungibile", "Nessuna risposta. Controlla l'indirizzo, che l'altro PC stia ospitando e che il firewall o il router lascino passare la porta UDP %d." % GameConfig.PORT)
		GameClient.End.FULL:
			menu.show_message("Partita piena", "Ci sono già %d giocatori. Riprova quando si libera un posto." % GameConfig.MAX_PLAYERS)
		GameClient.End.VERSION:
			menu.show_message("Versione diversa", "Tu e l'host avete versioni diverse del gioco. Installate la stessa versione e riprovate.")
		GameClient.End.BAD_DATA:
			menu.show_message("Dati non validi", "L'host ha inviato valori di gioco non validi. Non è possibile entrare in questa partita.")
		GameClient.End.ABUSE:
			menu.show_message("Espulso dalla partita", "L'host ha ricevuto dati non validi o troppo frequenti da questo PC.")
		GameClient.End.HOST_CLOSED:
			menu.show_message("Partita terminata", "L'host ha chiuso la partita.")
		GameClient.End.LOST:
			menu.show_message("Connessione persa", "L'host non risponde più.")
