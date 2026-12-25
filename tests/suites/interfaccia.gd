extends TestSuite
## R10, R11, R13 lato menu, R1 campo visivo e R6 inclinazione della visuale.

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
	await r.frames(5)
	check(r.app.view != null and r.app.menu.screen == "", "Gioca da solo parte con il pad")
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
	await _walk(r, "host", ["Avvia partita", "Indietro"])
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
	await _walk(r, "settings", ["HSlider", "HSlider", "Indietro"])
	for name: String in ["mouse_sens", "pad_sens"]:
		var before: float = r.app.settings.get(name)
		await r.tap_key(KEY_RIGHT)
		near(r.app.settings.get(name), before + 0.1, 0.001, "%s con la freccia destra" % name)
		await r.tap_key(KEY_LEFT)
		near(r.app.settings.get(name), before, 0.001, "%s con la freccia sinistra" % name)
		await r.tap_key(KEY_DOWN)
	await r.tap_key(KEY_ENTER)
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
	await r.frames(5)
	check(r.app.view != null, "in partita con Invio")
	await r.tap_key(KEY_ESCAPE)
	await _walk(r, "pause", ["Riprendi", "Impostazioni", "Torna al menu"])
	await _choose(r, "Impostazioni")
	await _walk(r, "settings", ["HSlider", "HSlider", "Indietro"])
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
	for i in 6:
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


func test_impostazioni_salvate() -> void:
	DirAccess.remove_absolute(PATH)
	var s := Settings.new()
	s.path = PATH
	s.load_file()
	check(s.mouse_sens == GameConfig.MOUSE_SENS_DEFAULT and s.pad_sens == GameConfig.PAD_SENS_DEFAULT, "file mancante: predefiniti")
	s.mouse_sens = 7.3
	s.pad_sens = 0.4
	s.save_file()
	var t := Settings.new()
	t.path = PATH
	t.load_file()
	near(t.mouse_sens, 7.3, 1e-6, "mouse salvata")
	near(t.pad_sens, 0.4, 1e-6, "pad salvata")
	for bad: String in ["", "{", "[1,2]", "null", "{\"sensibilita_mouse\": \"ciao\", \"sensibilita_pad\": null}", "\u0001\u0002{{"]:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		f.store_string(bad)
		f.close()
		var u := Settings.new()
		u.path = PATH
		u.load_file()
		check(u.mouse_sens == GameConfig.MOUSE_SENS_DEFAULT and u.pad_sens == GameConfig.PAD_SENS_DEFAULT, "file rovinato: predefiniti (%s)" % bad)
	var f2 := FileAccess.open(PATH, FileAccess.WRITE)
	f2.store_string("{\"sensibilita_mouse\": 1e300, \"sensibilita_pad\": -5}")
	f2.close()
	var v := Settings.new()
	v.path = PATH
	v.load_file()
	check(v.mouse_sens == 10.0 and v.pad_sens == 0.1, "valori riportati tra 0,1 e 10")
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
