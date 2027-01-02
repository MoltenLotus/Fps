extends TestSuite
## R7b, R10, R11, R11b, R13 lato menu, R1 campo visivo e R6 inclinazione della visuale.

const PATH := "user://prova_impostazioni.json"


func test_menu_solo_pad() -> void:
	var r := AppRig.new(tree)
	await tree.process_frame
	var seen := []
	for i in 5:
		seen.append(r.focused())
		await r.tap(JOY_BUTTON_DPAD_DOWN)
	check(seen == ["Gioca da solo", "Ospita", "Entra", "Impostazioni", "Esci"], "voci raggiunte con la croce: %s" % [seen])
	r.app.menu.show_main()
	await r.frames(2)
	await r.tap(JOY_BUTTON_DPAD_DOWN)
	await r.tap(JOY_BUTTON_A)
	check(r.app.menu.screen == "host", "A conferma: Ospita")
	check(r.focused() == "Avvia partita", "fuoco sul pulsante")
	await r.tap(JOY_BUTTON_B)
	check(r.app.menu.screen == "main", "B torna indietro")
	for i in 2:
		await r.tap(JOY_BUTTON_DPAD_DOWN)
	await r.tap(JOY_BUTTON_A)
	check(r.app.menu.screen == "join", "Entra")
	await r.tap(JOY_BUTTON_DPAD_DOWN)
	check(r.focused() == "Entra", "dal campo IP al pulsante con la croce (%s)" % r.focused())
	await r.tap(JOY_BUTTON_DPAD_DOWN)
	await r.tap(JOY_BUTTON_A)
	check(r.app.menu.screen == "main", "Indietro")
	for i in 3:
		await r.tap(JOY_BUTTON_DPAD_DOWN)
	await r.tap(JOY_BUTTON_A)
	check(r.app.menu.screen == "settings", "Impostazioni")
	var before := r.app.settings.mouse_sens
	await r.tap(JOY_BUTTON_DPAD_RIGHT)
	near(r.app.settings.mouse_sens, before + 0.1, 0.001, "cursore con la croce")
	await r.tap(JOY_BUTTON_B)
	await r.tap(JOY_BUTTON_A)
	check(r.app.menu.screen == "solo" and r.focused() == "Avvia partita", "Gioca da solo chiede i bot, con il fuoco su Avvia")
	await r.tap(JOY_BUTTON_A)
	await r.frames(5)
	check(r.app.view != null and r.app.menu.screen == "", "la partita parte con il pad")
	await r.tap(JOY_BUTTON_START)
	check(r.focused() == "Riprendi", "pausa: fuoco su Riprendi")
	for i in 2:
		await r.tap(JOY_BUTTON_DPAD_DOWN)
	await r.tap(JOY_BUTTON_A)
	check(r.app.session == null and r.app.menu.screen == "main", "Torna al menu")
	await r.close()


## La sola tastiera arriva a ogni voce di ogni schermata, in avanti e all'indietro.
func test_menu_tastiera() -> void:
	var r := AppRig.new(tree)
	r.app.settings.last_ip = ""
	await tree.process_frame
	var m := r.app.menu
	await _walk(r, "main", ["Gioca da solo", "Ospita", "Entra", "Impostazioni", "Esci"])
	await _choose(r, "Ospita")
	for i in 2:
		await r.tap_key(KEY_UP)
	await _walk(r, "host", ["Bot: 3", "Difficoltà: normale", "Avvia partita", "Indietro"])
	await _choose(r, "Indietro")
	await _choose(r, "Entra")
	await _walk(r, "join", ["LineEdit", "Entra", "Indietro"])
	r.type("1.2.3")
	check(m._ip.text == "1.2.3", "tornati sul campo con le frecce si scrive ('%s')" % m._ip.text)
	await r.tap_key(KEY_UP)
	check(r.focused() == "Indietro", "Su dal campo IP porta all'ultimo pulsante ('%s')" % r.focused())
	await r.tap_key(KEY_UP)
	await r.tap_key(KEY_ENTER)
	check(m.screen == "join" and m._error.text.contains("non valido"), "Invio sul pulsante Entra")
	for i in 2:
		await r.tap_key(KEY_DOWN)
	await r.tap_key(KEY_ENTER)
	check(m.screen == "main", "dal campo IP a Indietro")
	await _choose(r, "Impostazioni")
	await _walk(r, "settings", ["HSlider", "HSlider", "Controller", "Mostra FPS: acceso", "Limite FPS: schermo", "Fucile d'assalto: nuovo", "Oscillazione in corsa: accesa", "Indietro"])
	var before := r.app.settings.mouse_sens
	await r.tap_key(KEY_RIGHT)
	near(r.app.settings.mouse_sens, before + 0.1, 0.001, "sensibilità del mouse con la freccia destra")
	await r.tap_key(KEY_LEFT)
	near(r.app.settings.mouse_sens, before, 0.001, "e con la freccia sinistra")
	await r.tap_key(KEY_DOWN)
	await r.tap_key(KEY_RIGHT)
	near(r.app.settings.volume, 0.85, 0.001, "volume con la freccia destra")
	await r.tap_key(KEY_LEFT)
	near(r.app.settings.volume, 0.8, 0.001, "volume con la freccia sinistra")
	await _choose(r, "Indietro")
	check(m.screen == "main", "Indietro dalle impostazioni")
	await _choose(r, "Impostazioni")
	await r.tap_key(KEY_ESCAPE)
	check(m.screen == "main", "Esc torna indietro")
	m.show_connecting("192.0.2.1")
	await _walk(r, "connecting", ["Annulla"])
	await _choose(r, "Annulla")
	m.show_message("Prova", "Testo")
	await _walk(r, "message", ["Torna al menu"])
	await _choose(r, "Torna al menu")
	check(m.screen == "main", "dal messaggio al menu")
	await _choose(r, "Gioca da solo")
	for i in 2:
		await r.tap_key(KEY_UP)
	await _walk(r, "solo", ["Bot: 3", "Difficoltà: normale", "Avvia partita", "Indietro"])
	await _choose(r, "Avvia partita")
	await r.frames(5)
	check(r.app.view != null, "in partita con Invio")
	await r.tap_key(KEY_ESCAPE)
	await _walk(r, "pause", ["Riprendi", "Impostazioni", "Torna al menu"])
	await _choose(r, "Impostazioni")
	await _walk(r, "settings", ["HSlider", "HSlider", "Controller", "Mostra FPS: acceso", "Limite FPS: schermo", "Fucile d'assalto: nuovo", "Oscillazione in corsa: accesa", "Indietro"])
	await _choose(r, "Indietro")
	await _choose(r, "Riprendi")
	check(not r.app.paused and m.screen == "", "Riprendi")
	await r.tap_key(KEY_ESCAPE)
	await _choose(r, "Torna al menu")
	check(r.app.session == null and m.screen == "main", "Torna al menu")
	await r.close()


## Percorre le voci con Giù e le ripercorre con Su; alla fine il fuoco è sulla prima.
func _walk(r: AppRig, screen: String, items: Array) -> void:
	check(r.app.menu.screen == screen, "schermata %s (%s)" % [screen, r.app.menu.screen])
	var down := [r.focused()]
	for i in items.size() - 1:
		await r.tap_key(KEY_DOWN)
		down.append(r.focused())
	check(down == items, "%s, Giù: %s" % [screen, down])
	var up := [r.focused()]
	for i in items.size() - 1:
		await r.tap_key(KEY_UP)
		up.push_front(r.focused())
	check(up == items, "%s, Su: %s" % [screen, up])


## Scende fino alla voce e preme Invio.
func _choose(r: AppRig, text: String) -> void:
	for i in 8:
		if r.focused() == text:
			break
		await r.tap_key(KEY_DOWN)
	check(r.focused() == text, "voce '%s' raggiunta" % text)
	await r.tap_key(KEY_ENTER)
	await tree.process_frame


## Il mouse fermo non deve scegliere una voce: conta solo quando si muove.
func test_mouse_fermo_non_sceglie() -> void:
	var size := tree.root.size
	tree.root.size = Vector2i(1280, 720)
	for at: Vector2 in [Vector2(2, 2), Vector2(330, 560), Vector2(330, 432)]:
		mouse_at(at, Vector2.ZERO)
		var r := AppRig.new(tree)
		# Il primo evento arriva prima che le voci siano disposte, come all'apertura della finestra.
		mouse_at(at, Vector2(1, 1))
		await idle(8)
		check(r.focused() == "Gioca da solo", "mouse fermo in %s: attiva '%s'" % [at, r.focused()])
		r.app.menu.show_host()
		await idle(4)
		check(r.focused() == "Avvia partita", "mouse fermo in %s, Ospita: attiva '%s'" % [at, r.focused()])
		r.app.menu.show_main()
		await idle(4)
		var last: Button = r.app.menu.find_children("*", "Button", true, false)[-1]
		mouse_at(last.get_global_rect().get_center(), Vector2(3, 0))
		await idle(2)
		check(r.focused() == "Esci", "mosso sopra una voce la sceglie ('%s')" % r.focused())
		await r.close()
	mouse_at(Vector2(1200, 10), Vector2.ZERO)
	tree.root.size = size


func mouse_at(at: Vector2, rel: Vector2) -> void:
	# Senza finestra vera il puntatore va dichiarato dentro la finestra.
	tree.root.propagate_notification(Node.NOTIFICATION_WM_MOUSE_ENTER)
	var e := InputEventMouseMotion.new()
	e.position = tree.root.get_final_transform() * at
	e.global_position = e.position
	e.relative = rel
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func idle(n: int) -> void:
	for i in n:
		await tree.process_frame


func test_campo_ip() -> void:
	var r := AppRig.new(tree)
	r.app.settings.last_ip = "192.168.1.20"
	r.app.menu.show_join()
	await idle(2)
	r.type("10.0.0.7")
	check(r.app.menu._ip.text == "10.0.0.7", "digitando si sostituisce l'indirizzo precompilato: '%s'" % r.app.menu._ip.text)
	await r.tap_key(KEY_ESCAPE)
	check(r.app.menu.screen == "main", "Esc nel campo IP torna indietro alla prima pressione")
	r.app.menu.show_join()
	await idle(2)
	await r.tap(JOY_BUTTON_B)
	check(r.app.menu.screen == "main", "anche B")
	r.app.menu.show_join()
	await idle(2)
	r.type("300.1.1.1")
	await r.tap_key(KEY_ENTER)
	check(r.app.menu.screen == "join" and r.app.menu._error.text.contains("non valido"), "Invio conferma")
	r.type("1.2.3")
	check(r.app.menu._ip.text == "1.2.3", "dopo l'errore si riscrive da capo: '%s'" % r.app.menu._ip.text)
	await r.tap_key(KEY_ESCAPE)
	check(r.app.menu.screen == "main", "Esc anche dopo un errore")
	await r.close()


func test_ipv6_non_supportato() -> void:
	var r := AppRig.new(tree)
	r.app.menu.show_join()
	for ip: String in ["::1", "fe80::1", "2001:db8::7", " ::1 "]:
		r.app.menu._ip.text = ip
		r.app.menu._try_join()
		check(r.app.session == null and r.app.menu.screen == "join" and r.app.menu._error.text.contains("IPv6"), "messaggio immediato per '%s'" % ip)
	await r.close()


func _pad_sens(s: Settings, value: float) -> bool:
	return s.pad_sens_x == value and s.pad_sens_y == value


func test_impostazioni_salvate() -> void:
	DirAccess.remove_absolute(PATH)
	var s := Settings.new()
	s.path = PATH
	s.load_file()
	check(s.mouse_sens == GameConfig.MOUSE_SENS_DEFAULT and _pad_sens(s, GameConfig.PAD_SENS_DEFAULT), "file mancante: predefiniti")
	s.mouse_sens = 7.3
	s.pad_sens_x = 0.4
	s.pad_sens_y = 1.7
	s.save_file()
	var t := Settings.new()
	t.path = PATH
	t.load_file()
	near(t.mouse_sens, 7.3, 1e-6, "mouse salvata")
	near(t.pad_sens_x, 0.4, 1e-6, "pad orizzontale salvata")
	near(t.pad_sens_y, 1.7, 1e-6, "pad verticale salvata")
	for bad: String in ["", "{", "[1,2]", "null", "{\"sensibilita_mouse\": \"ciao\", \"sensibilita_pad\": null}", "\u0001\u0002{{"]:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		f.store_string(bad)
		f.close()
		var u := Settings.new()
		u.path = PATH
		u.load_file()
		check(u.mouse_sens == GameConfig.MOUSE_SENS_DEFAULT and _pad_sens(u, GameConfig.PAD_SENS_DEFAULT), "file rovinato: predefiniti (%s)" % bad)
	var f2 := FileAccess.open(PATH, FileAccess.WRITE)
	f2.store_string("{\"sensibilita_mouse\": 1e300, \"sensibilita_pad\": -5}")
	f2.close()
	var v := Settings.new()
	v.path = PATH
	v.load_file()
	check(v.mouse_sens == 10.0 and _pad_sens(v, 0.1), "valori riportati tra 0,1 e 10")
	DirAccess.remove_absolute(PATH)


func test_ip_non_valido() -> void:
	var r := AppRig.new(tree)
	r.app.menu.show_join()
	for ip: String in ["", "ciao", "300.1.1.1", "1.2.3", "0.0.0.0", "192.168.1.1:80"]:
		r.app.menu._ip.text = ip
		r.app.menu._try_join()
		check(r.app.session == null and r.app.menu._error.text.contains("non valido"), "messaggio immediato per '%s'" % ip)
	await r.close()


func test_host_irraggiungibile() -> void:
	var r := AppRig.new(tree)
	var t0 := Time.get_ticks_msec()
	r.app.join_game("127.0.0.1", Procs.free_port())
	check(r.app.menu.screen == "connecting", "schermata di attesa")
	while r.app.session != null and Time.get_ticks_msec() - t0 < 8000:
		await tree.physics_frame
	check(Time.get_ticks_msec() - t0 < 5000, "messaggio entro 5 s (%d ms)" % (Time.get_ticks_msec() - t0))
	check(r.app.menu.screen == "message", "messaggio mostrato")
	await r.tap(JOY_BUTTON_A)
	check(r.app.menu.screen == "main", "ritorno al menu")
	await r.close()


func test_ospita_ed_entra() -> void:
	var port := Procs.free_port()
	var host := AppRig.new(tree)
	host.app.menu.show_host()
	var shown := ""
	for l in host.app.menu.find_children("*", "Label", true, false):
		shown += l.text + "\n"
	check(GameConfig.PORT == 24567, "porta dei requisiti: %d" % GameConfig.PORT)
	check(shown.contains("24567") and shown.contains("router"), "porta e limite del router nel menu")
	for a in Menu.local_addresses():
		check(shown.contains(a), "indirizzo %s mostrato" % a)
	host.app.host_game(port)
	while host.app.view == null:
		await tree.physics_frame
	var busy := AppRig.new(tree)
	busy.app.host_game(port)
	check(busy.app.menu.screen == "message" and busy.app.session == null, "porta occupata: messaggio")
	busy.app.join_game("127.0.0.1", port)
	var t0 := Time.get_ticks_msec()
	while busy.app.view == null and Time.get_ticks_msec() - t0 < 5000:
		await tree.physics_frame
	check(Time.get_ticks_msec() - t0 < 3000, "in partita entro 3 s")
	await host.frames(30)
	check(host.app.view._avatars.size() == 1 and busy.app.view._avatars.size() == 1, "ognuno vede l'altro")
	host.app.stop_game()
	await host.frames(10)
	check(busy.app.session == null and busy.app.menu.screen == "message", "host uscito: l'altro torna al menu con un messaggio")
	await host.close()
	await busy.close()


## R23: a ogni ricomparsa si guarda verso il centro, come entrando. Cambia solo lo sguardo dei
## comandi seguenti: nessuna correzione, e il primo colpo si disegna dal posto nuovo.
func test_r23_sguardo_alla_ricomparsa() -> void:
	var r := AppRig.new(tree)
	for rtt: float in [0.0, 100.0]:
		r.app.set_physics_process(false)
		r.app.stop_game()
		var link := MemoryLink.new()
		var s := Session.new()
		s.server = GameServer.new([link] as Array[Transport])
		s.client = GameClient.new(link.connect_client(NetSim.new(rtt * 0.5, 0.0, 0.0, 1), NetSim.new(rtt * 0.5, 0.0, 0.0, 2)))
		r.app.session = s
		var run := func(n: int) -> void:
			for i in n:
				link.now_ms += 1000.0 / 60.0
				r.app._physics_process(1.0 / 60.0)
		while r.app.view == null:
			run.call(1)
		r.app.view.set_process(false)
		run.call(30)
		var input := r.app.player_input
		var c := s.client
		var p: GameServer.Player = s.server.players[c.id]
		var worst := [0.0, 0]
		c.corrected.connect(func(d: float) -> void: worst[0] = maxf(worst[0], d))
		c.respawned.connect(func() -> void: worst[1] += 1)
		r.key(KEY_W, true)
		for k in ArenaData.SPAWNS.size():
			var spawn := ArenaData.SPAWNS[k]
			var what := "%d ms, punto %d" % [rtt, k]
			s.server._die(p, null)
			run.call(20)
			input.yaw = 2.0 + k
			input.pitch = -1.0
			run.call(20)
			near(input.pitch, -1.0, 1e-6, what + ": da morti lo sguardo resta libero")
			s.server._respawn(p)
			p.state.pos = spawn
			var was: int = worst[1]
			while worst[1] == was:
				run.call(1)
			var to_center := Vector2(-c.state.pos.x, -c.state.pos.z).normalized()
			check(Vector2(-sin(input.yaw), -cos(input.yaw)).dot(to_center) > 0.9999 and input.pitch == 0.0, what + ": verso il centro")
			check(Vector2(r.app.view.camera.position.x, r.app.view.camera.position.z).distance_to(Vector2(c.state.pos.x, c.state.pos.z)) < 0.2, what + ": telecamera già sul posto") # Un passo di corsa è già avvenuto.
			near(angle_difference(r.app.view.camera.rotation.y, input.yaw), 0.0, 1e-4, what + ": telecamera girata")
			run.call(30)
		check(worst[1] == ArenaData.SPAWNS.size() and worst[0] < 0.001, "%d ms: nessuna correzione (%.4f m)" % [rtt, worst[0]])
		r.key(KEY_W, false)
	await r.close()


## L'HUD si aggiorna da solo: a ogni fotogramma mostra lo stato del fotogramma prima o di adesso.
func test_hud() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	r.key(KEY_W, true)
	r.key(KEY_SHIFT, true)
	var was := []
	var fuels := {}
	var speeds := {}
	var draws := [0]
	r.app.hud.draw.connect(func() -> void: draws[0] += 1)
	for i in 90:
		if i in [20, 26]:
			r.key(KEY_SPACE, true)
		if i in [22]:
			r.key(KEY_SPACE, false)
		await tree.process_frame
		# Qui la simulazione è già avanzata, l'HUD no: deve valere quanto letto un fotogramma fa.
		var shown := [r.app.hud.fuel_shown, r.app.hud.speed_text]
		var now := [r.state().fuel, "%.1f" % r.state().horizontal_speed()]
		if i > 0 and not check(shown[0] in [was[0], now[0]] and shown[1] in [was[1], now[1]], "fotogramma %d: mostra %s, simulazione %s poi %s" % [i, shown, was, now]):
			break
		was = now
		fuels[shown[0]] = true
		speeds[shown[1]] = true
	check(fuels.size() > 10 and speeds.size() > 5, "valori cambiati durante la prova (%d, %d)" % [fuels.size(), speeds.size()])
	check(draws[0] >= 85, "ridisegnato a ogni fotogramma (%d su 90)" % draws[0])
	for k: Key in [KEY_W, KEY_SHIFT, KEY_SPACE]:
		r.key(k, false)
	await r.close()


func test_fps_impostazione() -> void:
	DirAccess.remove_absolute(PATH)
	var s := _load_settings()
	check(s.show_fps, "file mancante: acceso")
	s.show_fps = false
	s.save_file()
	check(not _load_settings().show_fps, "spento e ricaricato")
	s.show_fps = true
	s.save_file()
	check(_load_settings().show_fps, "riacceso e ricaricato")
	for extra: String in ["", ", \"mostra_fps\": null", ", \"mostra_fps\": \"false\"", ", \"mostra_fps\": 0", ", \"mostra_fps\": []"]:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		f.store_string("{\"sensibilita_mouse\": 7.3, \"sensibilita_pad\": 0.4, \"ultimo_ip\": \"10.0.0.7\"%s}" % extra)
		f.close()
		var u := _load_settings()
		check(u.show_fps, "voce assente o di tipo sbagliato: acceso (%s)" % extra)
		check(u.mouse_sens == 7.3 and _pad_sens(u, 0.4) and u.last_ip == "10.0.0.7", "altri valori conservati (%s)" % extra)
	DirAccess.remove_absolute(PATH)


func _load_settings() -> Settings:
	var s := Settings.new()
	s.path = PATH
	s.load_file()
	return s


## Dal menu e dalla pausa, con ciascun dispositivo; poi la scelta si ritrova nel file.
func test_fps_interruttore() -> void:
	await _check_switch("Mostra FPS: ", "acceso", "spento", "show_fps")


func test_oscillazione_interruttore() -> void:
	await _check_switch("Oscillazione in corsa: ", "accesa", "spenta", "sprint_bob")


## Con "nuovo" e "vecchio" al posto di acceso e spento.
func test_fucile_interruttore() -> void:
	await _check_switch("Fucile d'assalto: ", "nuovo", "vecchio", "new_rifle")


func test_limite_fps_interruttore() -> void:
	await _check_switch("Limite FPS: ", "schermo", "nessuno", "fps_limited")


## R51: file della versione 0.7, voci rovinate, valori salvati; gli altri valori restano.
func test_fucile_e_limite_salvati() -> void:
	DirAccess.remove_absolute(PATH)
	check(_load_settings().new_rifle and _load_settings().fps_limited, "file mancante: fucile nuovo, limite dello schermo")
	for extra: String in ["", ", \"fucile_nuovo\": null, \"limite_fps\": null", ", \"fucile_nuovo\": \"no\", \"limite_fps\": 0", ", \"fucile_nuovo\": [], \"limite_fps\": {}"]:
		_write_settings("{\"sensibilita_mouse\": 7.3, \"volume\": 0.35, \"bot\": 6, \"mostra_fps\": false, \"oscillazione_corsa\": false%s}" % extra)
		var u := _load_settings()
		check(u.new_rifle and u.fps_limited, "voce assente o rovinata: predefiniti (%s)" % extra)
		check(u.mouse_sens == 7.3 and u.volume == 0.35 and u.bots == 6 and not u.show_fps and not u.sprint_bob, "altri valori conservati (%s)" % extra)
	for pair: Array in [[false, true], [true, false], [false, false]]:
		var s := _load_settings()
		s.new_rifle = pair[0]
		s.fps_limited = pair[1]
		s.save_file()
		check(_load_settings().new_rifle == pair[0] and _load_settings().fps_limited == pair[1] and _load_settings().bots == 6, "salvati e riletti %s" % [pair])
	DirAccess.remove_absolute(PATH)


## La scelta salvata vale già all'avvio; il pannello resta nella finestra.
func test_fucile_all_avvio() -> void:
	for new_rifle: bool in [false, true]:
		_write_settings("{\"fucile_nuovo\": %s}" % new_rifle)
		var r := AppRig.new(tree)
		await r.solo()
		check(r.app.view.weapon.model.textured == new_rifle, "fucile %s dall'inizio" % ("nuovo" if new_rifle else "vecchio"))
		r.app.pause()
		r.app.menu.show_settings(r.app.menu.show_pause)
		await idle(3)
		var panel: Control = r.app.menu.find_children("*", "PanelContainer", true, false)[0]
		check(Rect2(Vector2.ZERO, r.app.menu.size).encloses(panel.get_global_rect()) and panel.size.y <= 700, "impostazioni nella finestra: %s" % panel.get_global_rect())
		await r.close()
	DirAccess.remove_absolute(PATH)


func _write_settings(text: String) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


const PAD_KEYS: Array[String] = ["aim_assist", "pad_sens_x", "pad_sens_y", "pad_sens_aim", "pad_curve", "deadzone_left", "deadzone_right"]
const PAD_DEFAULTS := [2, 2.0, 2.0, 1.0, 0, 0.15, 0.15]


func _pad_values(s: Settings) -> Array:
	return PAD_KEYS.map(func(k: String) -> Variant: return s.get(k))


## R33: file della versione precedente, voci miste, valori assurdi.
func test_controller_file_vecchi() -> void:
	for case: Array in [["{}", PAD_DEFAULTS],
			["{\"aiuto_mira\": true, \"sensibilita_pad\": 3.4}", [2, 3.4, 3.4, 1.0, 0, 0.15, 0.15]],
			["{\"aiuto_mira\": false, \"sensibilita_pad\": 0.7}", [0, 0.7, 0.7, 1.0, 0, 0.15, 0.15]],
			["{\"aiuto_mira\": \"no\"}", PAD_DEFAULTS],
			["{\"aiuto_mira\": false, \"mira_assistita\": 1, \"sensibilita_pad\": 5, \"sensibilita_pad_verticale\": 1.5}", [1, 5.0, 1.5, 1.0, 0, 0.15, 0.15]],
			["{\"mira_assistita\": 9, \"sensibilita_pad_orizzontale\": 99, \"sensibilita_pad_verticale\": 0, \"sensibilita_pad_in_mira\": 7, \"curva_pad\": -3, \"zona_morta_sinistra\": 0, \"zona_morta_destra\": 1}",
				[2, 10.0, 0.1, 2.0, 0, 0.02, 0.5]],
			["{\"mira_assistita\": \"x\", \"sensibilita_pad_orizzontale\": null, \"sensibilita_pad_verticale\": [], \"sensibilita_pad_in_mira\": {}, \"curva_pad\": true, \"zona_morta_sinistra\": \"0.3\", \"zona_morta_destra\": null}", PAD_DEFAULTS]]:
		_write_settings(case[0])
		check(_pad_values(_load_settings()) == case[1], "%s: %s" % [case[0], _pad_values(_load_settings())])
	_write_settings("{\"sensibilita_mouse\": 7.3, \"aiuto_mira\": false, \"volume\": 0.35, \"bot\": 6, \"mostra_fps\": false}")
	var s := _load_settings()
	check(s.mouse_sens == 7.3 and s.volume == 0.35 and s.bots == 6 and not s.show_fps, "altri valori conservati")
	s.save_file()
	check(_pad_values(_load_settings()) == [0, 2.0, 2.0, 1.0, 0, 0.15, 0.15], "riscritto e riletto")
	DirAccess.remove_absolute(PATH)


## R33: schermata "Controller" dal menu e dalla pausa, con un dispositivo alla volta.
func test_controller_schermata() -> void:
	const ITEMS := ["Mira assistita: Normale", "HSlider", "HSlider", "HSlider", "Curva di risposta: Standard", "HSlider", "HSlider", "Ripristina predefiniti", "Indietro"]
	const STEPS := [-1, 0.1, 0.1, 0.05, 1, 0.01, 0.01]
	DirAccess.remove_absolute(PATH)
	for device: String in ["tastiera", "pad"]:
		for in_game: bool in [false, true]:
			var r := AppRig.new(tree)
			r.app.settings.reset_controller()
			r.app.settings.volume = 0.3
			if in_game:
				await r.solo()
				r.app.pause()
			await idle(3)
			var where := "%s, %s" % [device, "pausa" if in_game else "menu"]
			var press := func(key: Key, pad: JoyButton) -> void:
				if device == "pad":
					await r.tap(pad)
				else:
					await r.tap_key(key)
			await _use(r, device, "Impostazioni")
			await _use(r, device, "Controller")
			check(r.app.menu.screen == "controller", "%s: aperta" % where)
			var seen := []
			var want := []
			for i in ITEMS.size():
				seen.append(r.focused())
				if i < STEPS.size():
					var before: float = r.app.settings.get(PAD_KEYS[i])
					if STEPS[i] > 0:
						await press.call(KEY_RIGHT, JOY_BUTTON_DPAD_RIGHT)
					else:
						await press.call(KEY_LEFT, JOY_BUTTON_DPAD_LEFT)
					near(r.app.settings.get(PAD_KEYS[i]), before + STEPS[i], 1e-6, "%s: %s cambia subito" % [where, PAD_KEYS[i]])
					want.append(r.app.settings.get(PAD_KEYS[i]))
				await press.call(KEY_DOWN, JOY_BUTTON_DPAD_DOWN)
			check(seen == ITEMS, "%s: voci %s" % [where, seen])
			await press.call(KEY_ESCAPE, JOY_BUTTON_B)
			check(r.app.menu.screen == "settings" and r.focused() == "Controller", "%s: indietro a Impostazioni, sulla voce di partenza" % where)
			var saved := _pad_values(_load_settings())
			for i in want.size():
				near(saved[i], want[i], 1e-6, "%s: %s salvata" % [where, PAD_KEYS[i]])
			await press.call(KEY_ENTER, JOY_BUTTON_A)
			for i in 2:
				await press.call(KEY_UP, JOY_BUTTON_DPAD_UP)
			await _use(r, device, "Ripristina predefiniti")
			check(_pad_values(r.app.settings) == PAD_DEFAULTS and r.app.settings.volume == 0.3, "%s: predefiniti, il resto non cambia" % where)
			check(r.focused() == "Ripristina predefiniti", "%s: il fuoco resta lì" % where)
			await _use(r, device, "Indietro")
			check(_pad_values(_load_settings()) == PAD_DEFAULTS, "%s: predefiniti salvati" % where)
			await press.call(KEY_ESCAPE, JOY_BUTTON_B)
			check(r.app.menu.screen == ("pause" if in_game else "main"), "%s: e da lì al punto di partenza" % where)
			await r.close()
	DirAccess.remove_absolute(PATH)


## Tutta la corsa di una zona morta tenendo premuta la croce, senza toccare le altre voci.
func test_controller_croce_tenuta() -> void:
	var r := AppRig.new(tree)
	r.app.settings.reset_controller()
	r.app.menu.show_controller(r.app.menu.show_main)
	await idle(3)
	for i in 5:
		await r.tap(JOY_BUTTON_DPAD_DOWN)
	r.button(JOY_BUTTON_DPAD_RIGHT, true)
	var t0 := Time.get_ticks_msec()
	while r.app.settings.deadzone_left < 0.499 and Time.get_ticks_msec() - t0 < 6000:
		await tree.process_frame
	r.button(JOY_BUTTON_DPAD_RIGHT, false)
	near(r.app.settings.deadzone_left, 0.5, 1e-6, "zona morta sinistra al massimo in %d ms" % (Time.get_ticks_msec() - t0))
	check(r.app.settings.deadzone_right == 0.15, "l'altra non cambia")
	r.app.settings.reset_controller()
	await r.close()


## Riquadro dal vivo: segue le levette anche in pausa, che qui non spostano né fuoco né valori.
func test_controller_levette() -> void:
	for in_game: bool in [false, true]:
		var r := AppRig.new(tree)
		r.app.settings.reset_controller()
		if in_game:
			await r.solo()
			r.app.pause()
		r.app.menu.show_controller(r.app.menu.show_main)
		await idle(3)
		var view: StickView = r.app.menu.find_children("*", "StickView", true, false)[0]
		check(not view.connected, "senza pad")
		var focus := r.focused()
		for v: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(0.7, 0.7)]:
			for stick: Array in [[JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y], [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]]:
				for down in 6:
					for k in 2:
						r.axis(stick[k], v[k])
					await idle(2)
					check(view.connected and view.shown[int(stick[0] == JOY_AXIS_RIGHT_X)].distance_to(v) < 1e-6, "mostra %s" % v)
					for k in 2:
						r.axis(stick[k], 0.0)
					await idle(1)
					if not check(r.focused() == focus and _pad_values(r.app.settings) == PAD_DEFAULTS, "levetta %s sulla voce %d: nulla cambia" % [v, down]):
						break
					await r.tap(JOY_BUTTON_DPAD_DOWN)
					focus = r.focused()
		r.axis(JOY_AXIS_LEFT_X, 0.12)
		await idle(2)
		check(view.value_text(0) == "0,12" and not view.outside[0], "deriva di 0,12: dentro la zona morta")
		r.app.settings.deadzone_left = 0.1
		await idle(2)
		check(view.outside[0] and view.zones[0] == 0.1, "zona morta abbassata: si vede subito fuori")
		Input.joy_connection_changed.emit(0, false)
		await idle(2)
		check(not view.connected and r.app.menu.screen == "controller", "pad scollegato")
		r.app.settings.reset_controller()
		await r.close()


## Voci, riquadro e versione dentro la finestra e senza sovrapposizioni.
func test_controller_e_versione_disposizione() -> void:
	var size := tree.root.size
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1024, 768)]:
		tree.root.size = window
		var r := AppRig.new(tree)
		await idle(3)
		var m := r.app.menu
		var all := Rect2(Vector2.ZERO, m.size)
		var version: Label = m.find_child("Version", true, false)
		check(version.text == "Versione %s (rete %d)" % [ProjectSettings.get_setting("application/config/version"), Protocol.VERSION], "versione: '%s'" % version.text)
		var panel: Control = m.find_children("*", "PanelContainer", true, false)[0]
		check(all.encloses(version.get_global_rect()) and not panel.get_global_rect().intersects(version.get_global_rect()), "%s: versione leggibile in basso" % window)
		check(version.get_global_rect().position.y > m.size.y * 0.85, "%s: in basso" % window)
		m.show_controller(m.show_main)
		await idle(3)
		var panels := m.find_children("*", "PanelContainer", true, false)
		check(panels.size() == 2 and not panels[0].get_global_rect().intersects(panels[1].get_global_rect()), "%s: due riquadri separati" % window)
		var fps := Rect2(m.size.x - 144, 20, 120, 34)
		for p: Control in panels:
			check(all.encloses(p.get_global_rect()) and not p.get_global_rect().intersects(fps), "%s: %s dentro la finestra e lontano dal contatore" % [window, p.get_global_rect()])
		var labels := m.find_children("*", "Label", true, false)
		for l: Label in labels:
			check(l.get_line_count() == 1, "%s: '%s' su una riga" % [window, l.text])
		await r.close()
	tree.root.size = size


func _check_switch(label: String, on: String, off: String, key: String) -> void:
	DirAccess.remove_absolute(PATH)
	for device: String in ["tastiera", "pad", "mouse"]:
		for in_game: bool in [false, true]:
			var r := AppRig.new(tree)
			if in_game:
				await r.solo()
				r.app.pause()
			await idle(3)
			var where := "%s, %s" % [device, "pausa" if in_game else "menu"]
			await _use(r, device, "Impostazioni")
			check(r.app.menu.screen == "settings", "%s: impostazioni aperte" % where)
			await _use(r, device, label + on)
			check(not r.app.settings.get(key) and r.focused() == label + off, "%s: spento ('%s')" % [where, r.focused()])
			await _use(r, device, "Indietro")
			check(not _load_settings().get(key), "%s: spento nel file" % where)
			await _use(r, device, "Impostazioni")
			await _use(r, device, label + off)
			check(r.app.settings.get(key) and r.focused() == label + on, "%s: riacceso ('%s')" % [where, r.focused()])
			await _use(r, device, "Indietro")
			check(_load_settings().get(key), "%s: acceso nel file" % where)
			await r.close()
	mouse_at(Vector2(1200, 10), Vector2.ZERO)
	DirAccess.remove_absolute(PATH)


## Voce assente o rovinata: accesa, con gli altri valori conservati.
func test_oscillazione_impostazione() -> void:
	DirAccess.remove_absolute(PATH)
	var s := _load_settings()
	check(s.sprint_bob, "file mancante: accesa")
	s.sprint_bob = false
	s.save_file()
	check(not _load_settings().sprint_bob and _load_settings().show_fps, "spenta e ricaricata")
	for extra: String in ["", ", \"oscillazione_corsa\": null", ", \"oscillazione_corsa\": \"false\"", ", \"oscillazione_corsa\": 0"]:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		f.store_string("{\"sensibilita_mouse\": 7.3, \"sensibilita_pad\": 0.4, \"ultimo_ip\": \"10.0.0.7\", \"mostra_fps\": false%s}" % extra)
		f.close()
		var u := _load_settings()
		check(u.sprint_bob, "file vecchio: accesa (%s)" % extra)
		check(u.mouse_sens == 7.3 and _pad_sens(u, 0.4) and u.last_ip == "10.0.0.7" and not u.show_fps, "altri valori conservati (%s)" % extra)
	DirAccess.remove_absolute(PATH)


## Partita ferma, telecamera avanzata a mano: stato imposto e tempo esatto.
func _still_view() -> AppRig:
	var r := AppRig.new(tree)
	await r.solo()
	r.app.set_physics_process(false)
	r.app.view.set_process(false)
	r.app.player_input.yaw = 0.7
	r.app.player_input.pitch = -0.4
	r.state().mode = PlayerState.Mode.GROUND
	_sprinting(r.state(), true)
	return r


func _sprinting(s: PlayerState, on: bool) -> void:
	s.sprinting = on
	s.vel = Vector3(0, 0, -7.5 if on else -5.0)


## Un fotogramma; restituisce lo scarto dalla posa di base: laterale, verticale, inclinazione in gradi.
func _bob(r: AppRig, delta: float) -> Vector3:
	var v := r.app.view
	v._update_camera(delta, 1.0)
	var c := r.app.session.client
	var d := v.camera.position - (c.previous_pos.lerp(c.state.pos, 1.0) + c.visual_offset + Vector3(0, v._eye + v._step_offset, 0))
	var right := Vector3(cos(0.7), 0, -sin(0.7))
	check((d - right * d.dot(right) - Vector3(0, d.y, 0)).length() < 1e-5, "nessuno spostamento avanti o indietro")
	return Vector3(d.dot(right), d.y, rad_to_deg(v.camera.rotation.z - v._roll))


func test_oscillazione_ampiezza_e_ritmo() -> void:
	var r := await _still_view()
	var fov := r.app.view.camera.fov
	for fps: int in [30, 60, 144]:
		_sprinting(r.state(), false)
		for i in fps:
			_bob(r, 1.0 / fps)
		_sprinting(r.state(), true)
		var top := Vector3.ZERO
		var low := Vector3.ZERO
		var rises := [0, 0]
		var was := Vector3.ZERO
		var jump := 0.0
		for i in fps * 8:
			var b := _bob(r, 1.0 / fps)
			var t := (i + 1.0) / fps
			if t < 0.24:
				check(absf(b.y) <= 0.012 * t / 0.25 + 1e-5, "%d fps: compare gradualmente" % fps)
			jump = maxf(jump, absf(b.y - was.y))
			rises[0] += int(was.y <= 0.0 and b.y > 0.0)
			rises[1] += int(was.x <= 0.0 and b.x > 0.0)
			top = top.max(b)
			low = low.min(b)
			was = b
		for k in 3:
			var want: float = [0.006, 0.012, 0.2][k]
			var tol: float = want * 0.05
			between(top[k], want - tol, want + 1e-5, "%d fps: massimo %d" % [fps, k])
			between(-low[k], want - tol, want + 1e-5, "%d fps: minimo %d" % [fps, k])
		near(rises[0] / 8.0, 2.5, 0.13, "%d fps: oscillazioni verticali al secondo" % fps)
		near(rises[1] / 8.0, 1.25, 0.13, "%d fps: oscillazioni laterali al secondo" % fps)
		check(jump <= 0.012 * TAU * 2.5 / fps * 1.3, "%d fps: nessun salto (%.4f m)" % [fps, jump])
		# Svanisce in 0,2 s, poi zero esatto.
		_sprinting(r.state(), false)
		for i in ceili(fps * 0.2) + 1:
			var b := _bob(r, 1.0 / fps)
			check(absf(b.y - was.y) <= 0.012 * (TAU * 2.5 + 5.0) / fps, "%d fps: svanisce senza salti" % fps)
			was = b
		check(r.app.view._update_bob(1.0 / fps, r.state()) == Vector3.ZERO, "%d fps: zero esatto dopo 0,2 s" % fps)
		note("%d fps: ±%.2f cm verticale, ±%.2f cm laterale, ±%.2f°" % [fps, top.y * 100, top.x * 100, top.z])
	check(r.app.view.camera.fov == fov, "campo visivo invariato")
	near(r.app.view.camera.rotation.x, -0.4, 1e-5, "mira verticale invariata")
	near(r.app.view.camera.rotation.y, 0.7, 1e-5, "mira orizzontale invariata")
	await r.close()


func test_oscillazione_solo_in_sprint() -> void:
	var r := await _still_view()
	var s := r.state()
	for case: Array in [["fermo", PlayerState.Mode.GROUND, false, 0.0], ["passo normale", PlayerState.Mode.GROUND, false, 5.0],
			["sprint lento", PlayerState.Mode.GROUND, true, 5.4], ["scivolata", PlayerState.Mode.SLIDE, false, 9.0],
			["in aria", PlayerState.Mode.AIR, false, 7.5], ["in aria, stato di sprint", PlayerState.Mode.AIR, true, 7.5], ["muro", PlayerState.Mode.WALL, false, 8.0]]:
		s.mode = PlayerState.Mode.GROUND
		_sprinting(s, true)
		var seen := 0.0
		for i in 60:
			seen = maxf(seen, absf(_bob(r, 1.0 / 60.0).y))
		check(seen > 0.011, "in sprint oscilla")
		s.mode = case[1]
		s.sprinting = case[2]
		s.vel = Vector3(0, 0, -case[3])
		for i in 13:
			_bob(r, 1.0 / 60.0)
		for i in 60:
			if not check(r.app.view._update_bob(1.0 / 60.0, s) == Vector3.ZERO, "%s: nessuna oscillazione" % case[0]):
				break
	# Pausa e interruttore.
	s.mode = PlayerState.Mode.GROUND
	_sprinting(s, true)
	for i in 20:
		_bob(r, 1.0 / 60.0)
	r.app.player_input.enabled = false
	for i in 13:
		_bob(r, 1.0 / 60.0)
	check(r.app.view._update_bob(1.0 / 60.0, s) == Vector3.ZERO, "in pausa niente")
	r.app.player_input.enabled = true
	for i in 20:
		_bob(r, 1.0 / 60.0)
	check(r.app.view._update_bob(1.0 / 60.0, s) != Vector3.ZERO, "di nuovo attiva")
	r.app.settings.sprint_bob = false
	check(r.app.view._update_bob(1.0 / 60.0, s) == Vector3.ZERO, "spenta: subito zero")
	await r.close()


## Stesso percorso, opzione accesa e spenta: gradini, muro, scivolata, salto e parete frontale.
## Comandi, simulazione e posizione inviata identici; la telecamera differisce solo dell'oscillazione.
func test_oscillazione_solo_visiva() -> void:
	var pieces := [ArenaData.box("a", Vector3(-3, 0, -12), Vector3(3, 0.3, -9)), ArenaData.box("b", Vector3(-1.1, 0, -60), Vector3(-0.6, 20, -14)),
			ArenaData.box("c", Vector3(-20, 0, -72), Vector3(20, 9, -71))]
	var r := SlideRig.new(tree)
	var runs := []
	var modes := {}
	for on: bool in [true, false]:
		r.app.settings.sprint_bob = on
		r.begin(true, pieces)
		var v := r.app.view
		v.set_process(false)
		var out := []
		r.forward(true)
		for i in 700:
			match i:
				10: r.button(JOY_BUTTON_LEFT_STICK, true)
				160, 330: r.jump(true)
				162, 332: r.jump(false)
				435, 640: r.crouch(true)
				437, 642: r.crouch(false)
			r.axis(JOY_AXIS_RIGHT_Y, 0.4 * sin(i * 0.05))
			r.run(1)
			r.app.player_input._process(1.0 / 60.0)
			v._update_camera(1.0 / 60.0, 1.0)
			var c: PlayerCmd = r.app.session.client._pending[-1]
			var s := r.state()
			modes[s.mode] = true
			var sent: PlayerState = r.app.session.server.players[r.app.session.client.id].state
			out.append([[s.pos, s.vel, s.mode, s.fuel, sent.pos, c.yaw, c.pitch, c.buttons, c.move_y, r.app.player_input.pitch,
					v.camera.rotation.x, v.camera.rotation.y, v._eye, v._step_offset, v._roll], v.camera.position, v.camera.rotation.z,
					s.mode == PlayerState.Mode.GROUND and s.sprinting and s.horizontal_speed() >= 5.5])
		runs.append(out)
		r.release()
		r.axis(JOY_AXIS_RIGHT_Y, 0.0)
	var idle_ticks := 0
	var moved := 0.0
	for i in 700:
		var a: Array = runs[0][i]
		var b: Array = runs[1][i]
		if not check(a[0] == b[0], "passo %d: comandi, simulazione o mira diversi" % i):
			break
		var d: Vector3 = a[1] - b[1]
		idle_ticks = 0 if a[3] else idle_ticks + 1
		moved = maxf(moved, absf(d.y))
		check(absf(d.y) <= 0.01201 and Vector2(d.x, d.z).length() <= 0.00601 and absf(rad_to_deg(a[2] - b[2])) <= 0.2001, "passo %d: oltre l'ampiezza" % i)
		if idle_ticks > 13 and not check(d == Vector3.ZERO and a[2] == b[2], "passo %d: fuori dallo sprint deve essere zero" % i):
			break
	check(moved > 0.011, "l'oscillazione c'è (%.4f m)" % moved)
	check(modes.size() == 4, "percorso con corsa, aria, scivolata e muro: %s" % [modes.keys()])
	check(idle_ticks > 60 and r.state().pos.z > -71.0, "alla fine preme contro la parete, senza oscillare")
	await r.close()


## Raggiunge una voce e la conferma usando un solo dispositivo.
func _use(r: AppRig, device: String, text: String) -> void:
	await idle(2)
	if device == "mouse":
		for b: Button in r.app.menu.find_children("*", "Button", true, false):
			if b.text == text:
				var at := b.get_global_rect().get_center()
				mouse_at(at, Vector2(3, 0))
				for pressed: bool in [true, false]:
					var e := InputEventMouseButton.new()
					e.button_index = MOUSE_BUTTON_LEFT
					e.pressed = pressed
					e.position = tree.root.get_final_transform() * at
					e.global_position = e.position
					r.send(e)
				await tree.process_frame
				return
		check(false, "voce '%s' non trovata" % text)
		return
	for i in 8:
		if r.focused() == text:
			break
		if device == "pad":
			await r.tap(JOY_BUTTON_DPAD_DOWN)
		else:
			await r.tap_key(KEY_DOWN)
	check(r.focused() == text, "%s: voce '%s' raggiunta" % [device, text])
	if device == "pad":
		await r.tap(JOY_BUTTON_A)
	else:
		await r.tap_key(KEY_ENTER)


func _in_window(filter: String) -> bool:
	return in_window("interfaccia", filter)


## Valore e cadenza contro i fotogrammi annunciati dal motore grafico, contati a parte.
func test_fps_finestra_valore() -> void:
	if not _in_window("fps_finestra_valore"):
		return
	tree.root.size = Vector2i(320, 180) # Piccola, per reggere i ritmi alti senza scheda grafica.
	var r := AppRig.new(tree)
	await r.solo()
	var hud := r.app.hud
	var drawn: Array[int] = []
	var on_draw := func() -> void: drawn.append(Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(on_draw)
	# I primi fotogrammi preparano modelli e materiali: uno solo può durare più di mezzo secondo senza
	# scheda grafica. R11b vale a ritmo stabile, quindi si misura dopo.
	while drawn.size() < 15:
		await tree.process_frame
	# 25 e 40 si distinguono dai 60 passi di simulazione. L'ultimo caso avanza senza disegnare.
	for fps: int in [25, 40, 60, 90, 0]:
		RenderingServer.render_loop_enabled = fps > 0
		Engine.max_fps = fps if fps > 0 else 60
		var from := hud._fps_since
		while hud._fps_since == from: # L'intervallo a cavallo del cambio non conta.
			await tree.process_frame
		var last := hud._fps_since
		var start := last
		var text := hud.fps_text
		var values := []
		while values.size() < 4:
			await tree.process_frame
			if hud._fps_since == last:
				check(hud.fps_text == text, "%d: cambiato fuori cadenza" % fps)
				continue
			var now := hud._fps_since
			var secs := (now - last) / 1e6
			near(secs, 0.5, 0.1, "%d: cadenza" % fps)
			_check_fps(hud.fps_text, _count(drawn, last, now) / secs, "%d" % fps)
			values.append(hud.fps_text.to_int())
			last = now
			text = hud.fps_text
		var mean := 0.0
		for v: int in values:
			mean += v / float(values.size())
		var real := _count(drawn, start, last) / ((last - start) / 1e6)
		near(mean, real, maxf(2.0, real * 0.05), "%d: media su 2 s" % fps)
		check(real > 0.0 if fps > 0 else real == 0.0, "%d: conteggio indipendente %.1f" % [fps, real])
		note("limite %d: mostrati %s, contati %.1f al secondo" % [fps, values, real])
	RenderingServer.render_loop_enabled = true
	RenderingServer.frame_post_draw.disconnect(on_draw)
	Engine.max_fps = 0
	await r.close()


func _count(times: Array[int], from: int, to: int) -> int:
	return times.filter(func(t: int) -> bool: return t > from and t <= to).size()


func _check_fps(text: String, real: float, what: String) -> void:
	check(text == "%d FPS" % text.to_int(), "%s: numero intero seguito da FPS ('%s')" % [what, text])
	near(text.to_int(), real, maxf(2.0, real * 0.05), "%s: valore mostrato" % what)


## Il limite agisce subito: lo stesso gioco, con e senza, chiede al sistema la sincronia giusta. Lo
## schermo virtuale può non averla; in quel caso si controlla solo che la partita continui.
func test_limite_fps_finestra() -> void:
	if not _in_window("limite_fps_finestra"):
		return
	DirAccess.remove_absolute(PATH)
	var r := AppRig.new(tree)
	await r.solo()
	r.app.pause()
	r.app.menu.show_settings(r.app.menu.show_pause)
	await idle(3)
	var supported := DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_ENABLED
	for state: String in ["schermo", "nessuno"]:
		await _use(r, "pad", "Limite FPS: " + state)
		var limited := state == "nessuno"
		check(r.app.settings.fps_limited == limited, "limite cambiato")
		if supported:
			check(DisplayServer.window_get_vsync_mode() == (DisplayServer.VSYNC_ENABLED if limited else DisplayServer.VSYNC_DISABLED), "sincronia con lo schermo: %s" % limited)
	check(Engine.max_fps == 0, "nessun altro limite")
	if not supported:
		note("questo schermo non ha la sincronia: effetto del limite non misurabile qui")
	await r.close()
	DirAccess.remove_absolute(PATH)


## Sui pixel: acceso e spento differiscono solo dentro il riquadro, subito, con ogni dispositivo.
func test_fps_finestra_disegno() -> void:
	if not _in_window("fps_finestra_disegno"):
		return
	DirAccess.remove_absolute(PATH)
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		tree.root.size = window
		var r := AppRig.new(tree)
		await r.solo()
		var hud := r.app.hud
		hud.online = true
		while hud.fps_text == "":
			await tree.process_frame
		var box := hud.fps_rect()
		check(Rect2(Vector2.ZERO, hud.size).encloses(box) and box.get_center().x > hud.size.x * 0.75 and box.end.y < hud.size.y * 0.25, "%s: in alto a destra %s" % [window, box])
		for other: Rect2 in [hud.fuel_rect(), hud.speed_rect(), hud.players_rect(), hud.match_rect(), hud.weapon_rect(), hud.hp_rect(), hud.feed_rect(0), hud.board.panel_rect(), Rect2(hud.size * 0.5 - Vector2(60, 60), Vector2(120, 120))]:
			check(not box.grow(8).intersects(other), "%s: lontano da %s" % [window, other])
		var wide := hud.get_theme_default_font().get_string_size("9999 FPS", HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		check(wide <= box.size.x - 20, "quattro cifre nel riquadro (%.0f)" % wide)
		hud.set_process(false) # Valore fermo: cambia solo l'interruttore.
		hud.fps_text = "8888 FPS"
		hud.queue_redraw()
		r.app.pause()
		await _check_menu_clear(r, box, "pausa")
		r.app.menu.show_settings(r.app.menu.show_pause)
		await _check_menu_clear(r, box, "impostazioni")
		hud.set_process(true)
		for device: String in ["tastiera", "pad", "mouse"]:
			for state: String in ["acceso", "spento"]:
				var before := await _grab()
				await _use(r, device, "Mostra FPS: " + state)
				var after := await _grab()
				var changed := _changed(before, after, Rect2i(window.x / 2, 0, window.x / 2, window.y / 2))
				var limit := Rect2i(tree.root.get_final_transform() * box).grow(1)
				check(changed.has_area() and limit.encloses(changed), "%s, %s da %s: pixel cambiati %s, riquadro %s" % [window, device, state, changed, limit])
				check(changed.size.x > limit.size.x * 0.9 and changed.size.y > limit.size.y * 0.8, "%s, %s: compare o sparisce tutto %s" % [window, device, changed])
		await r.close()
	DirAccess.remove_absolute(PATH)


func _check_menu_clear(r: AppRig, box: Rect2, name: String) -> void:
	await idle(3)
	for p: Control in r.app.menu.find_children("*", "PanelContainer", true, false):
		var rect := p.get_global_rect()
		check(not rect.intersects(box.grow(8)), "%s: pannello %s lontano dal contatore" % [name, rect])
		check(Rect2(Vector2.ZERO, r.app.hud.size).encloses(rect), "%s: pannello dentro la finestra" % name)


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return tree.root.get_texture().get_image()


func _changed(a: Image, b: Image, area: Rect2i) -> Rect2i:
	var out := Rect2i()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				var p := Rect2i(x, y, 1, 1)
				out = out.merge(p) if out.has_area() else p
	return out


func test_visuale() -> void:
	var vfov := deg_to_rad(GameView.vertical_fov())
	near(rad_to_deg(2.0 * atan(tan(vfov * 0.5) * 16.0 / 9.0)), 100.0, 0.01, "campo orizzontale in 16:9")
	var r := AppRig.new(tree)
	await r.solo()
	var s := PlayerState.new()
	s.mode = PlayerState.Mode.WALL
	r.app.player_input.yaw = 0.0
	s.wall_n = Vector3.RIGHT
	near(rad_to_deg(r.app.view.target_roll(s)), -10.0, 0.01, "muro a sinistra: inclina a destra")
	s.wall_n = Vector3.LEFT
	near(rad_to_deg(r.app.view.target_roll(s)), 10.0, 0.01, "muro a destra: inclina a sinistra")
	# Andata e ritorno in 0,2 s: a metà strada dopo 0,1 s, non prima e non dopo.
	var st := r.state()
	st.wall_n = Vector3.LEFT
	r.app.view._roll = 0.0
	for goal: float in [10.0, 0.0]:
		st.mode = PlayerState.Mode.WALL if goal > 0.0 else PlayerState.Mode.GROUND
		var rolls := []
		for i in 12:
			r.app.view._update_camera(1.0 / 60.0, 1.0)
			rolls.append(rad_to_deg(r.app.view._roll))
		near(rolls[5], 5.0, 0.5, "inclinazione dopo 0,1 s verso %.0f°" % goal)
		check(absf(rolls[9] - goal) > 1.0, "non ancora arrivata dopo 0,17 s (%.1f°)" % rolls[9])
		near(rolls[11], goal, 0.01, "inclinazione dopo 0,2 s")
		near(rad_to_deg(r.app.view.camera.rotation.z), goal, 0.01, "applicata alla telecamera")
	await r.close()


func test_sagoma_remota() -> void:
	var link := MemoryLink.new()
	var server := GameServer.new([link] as Array[Transport])
	var a := GameClient.new(link.connect_client())
	var b := GameClient.new(link.connect_client())
	var d := MixedDriver.new(8)
	var seen := {}
	var avatar := RemoteAvatar.new(2)
	tree.root.add_child(avatar)
	for i in 1500:
		a.tick(PlayerCmd.new())
		b.tick(d.next(b.state) if b.ready else PlayerCmd.new())
		server.tick()
		for id in a.remote_ids():
			var v := a.remote_view(id, a.render_tick())
			seen[v.mode] = true
			if v.jet_on:
				seen["jet"] = true
			if v.mode == PlayerState.Mode.WALL:
				check(v.wall_side != 0, "lato del muro noto")
			avatar.apply(v, 1.0 / 60.0)
			check(avatar._flames[0].visible == v.jet_on, "fiamma del jetpack")
	check(seen.size() == 5, "stati visibili: %s" % seen)
	avatar.queue_free()
	a.leave()
	b.leave()
	server.close()
