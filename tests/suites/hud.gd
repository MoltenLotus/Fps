extends TestSuite
## R31 e R26 lato menu: valori e disposizione dell'HUD, scelta dei bot, impostazioni nuove.

const PATH := "user://prova_impostazioni.json"

var r: AppRig
var hud: Hud
var c: GameClient


## Partita con bot fermi, poi ferma: da lì lo stato lo impone la prova.
func _begin(bots := 1, still := true) -> void:
	r = AppRig.new(tree)
	await r.solo(bots)
	hud = r.app.hud
	c = r.app.session.client
	if still:
		r.app.set_physics_process(false)
		r.app.view.set_process(false)
		r.app.view.camera.rotation = Vector3.ZERO
		hud.set_process(false)


## Avanza di `n` passi e aggiorna l'HUD adesso. Il fotogramma non basta: sotto carico ne passa uno
## solo per molti passi, e `process_frame` arriva prima che i nodi si aggiornino.
func _settle(n: int) -> void:
	await r.frames(n)
	hud.refresh()


func _kill(killer: int, victim: int, weapon := 0, head := false) -> void:
	var k := Protocol.Kill.new()
	k.killer = killer
	k.victim = victim
	k.weapon = weapon
	k.head = head
	c.killed.emit(k)


## Apertura del mirino contro la proiezione della telecamera vera, per ogni arma e stato.
func test_mirino() -> void:
	await _begin()
	var s := r.state()
	var camera := r.app.view.camera
	for weapon in 3:
		s.weapon = weapon
		var w := c.cfg.weapons[weapon]
		for case: Array in [["fermo", PlayerState.Mode.GROUND, 0.0, 0, w.spread_still], ["in corsa", PlayerState.Mode.GROUND, 5.0, 0, w.spread_move],
				["in aria", PlayerState.Mode.AIR, 5.0, 0, w.spread_fly], ["in mira", PlayerState.Mode.GROUND, 0.0, 1, w.spread_aim],
				["in mira in aria", PlayerState.Mode.AIR, 0.0, 1, w.spread_aim_fly]]:
			s.mode = case[1]
			s.vel = Vector3(0, 0, -case[2])
			s.aim = w.aim_ticks * case[3]
			s.prev_buttons = PlayerCmd.AIM * case[3]
			for fov: float in [GameView.vertical_fov(), 30.0]:
				camera.fov = fov
				var edge := camera.position + Vector3(0, tan(deg_to_rad(case[4])), -1) * 10.0
				var want := camera.unproject_position(edge).distance_to(hud.size * 0.5)
				near(hud.aim.gap(), want, want * 0.1 + 0.01, "%s, %s" % [w.name, case[0]])
	s.weapon = 2
	s.aim = c.cfg.weapons[2].aim_ticks - 1
	check(not hud.aim.scoped(), "reticolo solo a mira completata")
	s.aim += 1
	check(hud.aim.scoped(), "fucile di precisione in mira: reticolo")
	s.weapon = 0
	s.aim = c.cfg.weapons[0].aim_ticks
	check(not hud.aim.scoped() and hud.aim.shows_crosshair(), "fucile d'assalto in mira: mirino")
	s.dead = true
	check(not hud.aim.shows_crosshair(), "da morti nessun mirino")
	await r.close()


func test_vita_e_protezione() -> void:
	await _begin()
	var server := r.app.session.server
	var me: GameServer.Player = server.players[c.id]
	r.app.set_physics_process(true)
	me.protection = 60
	await r.frames(4)
	hud.refresh()
	check(hud.hp_shown == 100 and hud.protection_text.begins_with("Protezione "), "vita piena e protezione: '%s'" % hud.protection_text)
	c.vitals.protection = 54
	hud.refresh()
	check(hud.protection_text == "Protezione 0,9 s", "'%s'" % hud.protection_text)
	me.protection = 0
	me.hp = 34
	me.hurt_ago = 0
	await r.frames(4)
	hud.refresh()
	check(hud.hp_shown == 34 and hud.protection_text == "", "vita 34, protezione finita")
	check(hud.aim.low_life() > 0.0, "sotto 35 bordi rossi")
	c.vitals.hp = 35
	hud.refresh()
	check(hud.aim.low_life() == 0.0, "a 35 niente")
	await r.close()


func test_arma_e_ricarica() -> void:
	await _begin(1, false)
	hud.refresh()
	check(hud.weapon_text == "Fucile d'assalto" and hud.ammo_text == "30 / 30", "all'inizio: %s, %s" % [hud.weapon_text, hud.ammo_text])
	r.click(MOUSE_BUTTON_LEFT, true)
	await r.frames(15)
	r.click(MOUSE_BUTTON_LEFT, false)
	await _settle(2)
	var left := r.state().ammo(c.cfg)
	check(left < 30 and hud.ammo_text == "%d / 30" % left, "dopo una raffica: %s" % hud.ammo_text)
	r.key(KEY_R, true)
	r.key(KEY_R, false)
	await _settle(4)
	between(hud.reload_shown, 0.0, 0.1, "ricarica iniziata")
	await _settle(56)
	between(hud.reload_shown, 0.4, 0.6, "a metà ricarica")
	await _settle(70)
	check(hud.reload_shown < 0.0 and hud.ammo_text == "30 / 30", "ricarica finita: %s" % hud.ammo_text)
	r.key(KEY_3, true)
	r.key(KEY_3, false)
	await _settle(3)
	check(hud.weapon_text == "Fucile di precisione" and hud.ammo_text == "5 / 5", "cambio arma: %s, %s" % [hud.weapon_text, hud.ammo_text])
	await r.close()


## R21: la ricarica toglie mirino ristretto, reticolo, zoom e sensibilità ridotta; tenendo il tasto si rientra.
func test_ricarica_in_mira() -> void:
	await _begin(1, false)
	r.key(KEY_3, true)
	r.key(KEY_3, false)
	r.click(MOUSE_BUTTON_RIGHT, true)
	await _settle(60)
	var input := r.app.player_input
	var w := c.cfg.weapons[2]
	check(hud.aim.scoped(), "in mira: reticolo")
	near(input.zoom(), w.zoom, 0.001, "in mira: sensibilità ridotta")
	r.click(MOUSE_BUTTON_LEFT, true)
	await _settle(2)
	r.click(MOUSE_BUTTON_LEFT, false)
	check(hud.aim.scoped(), "lo sparo non toglie la mira")
	await _settle(2)
	r.key(KEY_R, true)
	r.key(KEY_R, false)
	await _settle(4)
	check(r.state().reload > 0 and not hud.aim.scoped(), "ricarica: via il reticolo")
	await _settle(30)
	check(r.state().reload > 0 and r.state().aim == 0, "ricarica: fuori dalla mira")
	near(input.zoom(), 1.0, 0.001, "ricarica: sensibilità piena")
	near(WeaponSim.spread(r.state(), c.cfg), w.spread_still, 0.001, "ricarica: mirino largo")
	r.app.view.weapon.advance_aim(c, 1.0)
	r.app.view._update_camera(0.0, 1.0)
	near(r.app.view.zoom, 1.0, 0.001, "ricarica: nessuno zoom")
	await _settle(w.reload_ticks + w.aim_ticks)
	check(r.state().reload == 0 and hud.aim.scoped(), "ricarica finita, tasto tenuto: di nuovo in mira")
	r.click(MOUSE_BUTTON_RIGHT, false)
	await r.close()


## Una riga in più nella tabella del server: HUD, tasti, rotella e pad la usano senza altro codice.
func test_quarta_arma() -> void:
	r = AppRig.new(tree)
	r.app.play_solo()
	var row := WeaponDef.ROWS[2].duplicate()
	row.merge({"name": "Carabina di prova èàù", "magazine": 12, "zoom": 3.0, "model": "", "sound": ""}, true)
	r.app.session.server.cfg.weapons.append(WeaponDef.from_row(row))
	while r.app.view == null:
		await tree.physics_frame
	await r.frames(3)
	hud = r.app.hud
	c = r.app.session.client
	r.key(KEY_4, true)
	r.key(KEY_4, false)
	await _settle(3)
	check(r.state().weapon == 3 and hud.weapon_text == "Carabina di prova èàù" and hud.ammo_text == "12 / 12", "tasto 4: %s, %s" % [hud.weapon_text, hud.ammo_text])
	r.wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await r.frames(2)
	check(r.state().weapon == 0, "dalla quarta alla prima con la rotella")
	for i in 3:
		await r.tap(JOY_BUTTON_Y)
		await r.frames(2)
	check(r.state().weapon == 3, "Y/Triangolo la raggiunge")
	r.click(MOUSE_BUTTON_RIGHT, true)
	await r.frames(60)
	check(hud.aim.scoped(), "reticolo anche per lei, dallo zoom")
	near(r.app.player_input.zoom(), 3.0, 0.001, "sensibilità dal suo zoom")
	r.click(MOUSE_BUTTON_RIGHT, false)
	_kill(8, 7, 3)
	check(hud.feed[-1].weapon == "Carabina di prova èàù", "negli avvisi")
	await r.close()


func test_tempo_e_punteggio() -> void:
	await _begin(2)
	for v in c.scores:
		v.kills = 4 if v.id == c.id else 7 if v.id == 8 else 2
	c.scores.sort_custom(func(a: Protocol.Score, b: Protocol.Score) -> bool: return a.before(b))
	c.phase = Protocol.Phase.PLAYING
	for case: Array in [[36000, "10:00"], [35999, "10:00"], [35940, "9:59"], [3601, "1:01"], [60, "0:01"], [1, "0:01"], [0, "0:00"]]:
		c.time_left = case[0]
		hud.refresh()
		check(hud.time_text == case[1], "%d passi: %s" % [case[0], hud.time_text])
	check(hud.own_text == "Tu  4" and hud.rival_text == "Bot 1  7", "punteggi: '%s', '%s'" % [hud.own_text, hud.rival_text])
	for v in c.scores:
		v.kills = 9 if v.id == c.id else v.kills
	c.scores.sort_custom(func(a: Protocol.Score, b: Protocol.Score) -> bool: return a.before(b))
	hud.refresh()
	check(hud.rival_text == "Bot 1  7", "da primi si vede il primo tra gli altri")
	c.phase = Protocol.Phase.TRAINING
	hud.refresh()
	check(hud.time_text == "Allenamento", "da soli nessun tempo")
	await r.close()


func test_colpo_a_segno() -> void:
	await _begin()
	var hit := func(number: int, head: bool, kill: bool) -> void:
		var h := Protocol.Hit.new()
		h.number = number
		h.head = head
		h.kill = kill
		c.hit_confirmed.emit(h)
	for case: Array in [[1, false, false, HudAim.Mark.BODY], [2, true, false, HudAim.Mark.HEAD], [3, true, true, HudAim.Mark.KILL]]:
		hit.call(case[0], case[1], case[2])
		check(hud.aim.mark == case[3] and hud.aim.mark_left > 0.0, "forma %d" % case[3])
		hud.advance(0.14)
		check(hud.aim.mark_left > 0.0, "ancora visibile a 0,14 s")
		hud.advance(0.02)
		check(hud.aim.mark_left == 0.0, "sparito a 0,16 s")
	hit.call(4, false, true)
	hit.call(4, false, false)
	check(hud.aim.mark == HudAim.Mark.KILL, "due vittime dello stesso colpo: resta l'uccisione")
	hit.call(5, false, false)
	check(hud.aim.mark == HudAim.Mark.BODY, "un colpo nuovo sostituisce il segno")
	await r.close()


func test_direzione_del_danno() -> void:
	await _begin()
	var camera := r.app.view.camera
	var hurt := func(who: int, from: Vector3) -> void:
		var d := Protocol.Damage.new()
		d.attacker = who
		d.from = from
		c.damaged.emit(d)
	var me := r.state().pos
	for case: Array in [[Vector3(0, 0, -10), 0.0], [Vector3(10, 3, 0), 90.0], [Vector3(-10, 0, 0), -90.0], [Vector3(7, 0, -7), 45.0]]:
		for yaw: float in [0.0, 50.0, -120.0]:
			camera.rotation.y = deg_to_rad(yaw)
			hud.aim.hurts.clear()
			hurt.call(2, me + case[0])
			var want := deg_to_rad(case[1] + yaw)
			near(rad_to_deg(angle_difference(hud.aim.hurt_angle(hud.aim.hurts[0]), want)), 0.0, 1.0, "da %s guardando a %.0f°" % [case[0], yaw])
	hud.aim.hurts.clear()
	for who in range(2, 8):
		hurt.call(who, Vector3.ZERO)
		hud.advance(0.05)
	check(hud.aim.hurts.size() == 4 and hud.aim.hurts[-1].attacker == 7, "al massimo quattro, i più recenti")
	hurt.call(7, Vector3.ONE)
	check(hud.aim.hurts.size() == 4 and hud.aim.hurts[-1].from == Vector3.ONE, "lo stesso attaccante rinnova il suo arco")
	hud.advance(0.98)
	check(hud.aim.hurts.size() == 1, "gli altri spariti dopo 1 s")
	hud.advance(0.04)
	check(hud.aim.hurts.is_empty(), "sparito dopo 1 s")
	await r.close()


func test_avvisi() -> void:
	await _begin(3)
	_kill(c.id, 8, 2, true)
	check(hud.feed[0].names == ["Tu", "Bot 1"] and hud.feed[0].weapon == "Fucile di precisione" and hud.feed[0].head, "chi, arma, vittima, testa: %s" % [hud.feed[0]])
	for i in 5:
		hud.advance(0.1)
		_kill(8, 7, i % 3)
	check(hud.feed.size() == 4, "al massimo quattro righe")
	hud.advance(4.5)
	check(hud.feed.size() == 4, "ancora visibili prima di 5 s")
	hud.advance(0.55)
	check(hud.feed.is_empty(), "spariti dopo 5 s")
	_kill(0, 7)
	hud.refresh()
	check(hud.feed.size() == 1 and hud.death_text == "", "caduta altrui")
	hud.frozen = true
	hud._process(10.0)
	check(hud.feed.size() == 1, "in pausa da soli il tempo degli avvisi è fermo")
	await r.close()


## Morte vera sul server: testo, conto alla rovescia, poi ricomparsa.
func test_morte() -> void:
	await _begin(1, false)
	var server := r.app.session.server
	var me: GameServer.Player = server.players[c.id]
	var bot: GameServer.Player = server.players.values().filter(func(p: GameServer.Player) -> bool: return p.is_bot())[0]
	var h := Protocol.Hit.new()
	h.weapon = 1
	server._die(me, bot, h)
	await _settle(4)
	check(hud.death_text == "Ucciso da Bot 1 con Fucile a pompa", "'%s'" % hud.death_text)
	check(hud.respawn_text.begins_with("Ricompari tra 2,9") or hud.respawn_text.begins_with("Ricompari tra 3,0"), "'%s'" % hud.respawn_text)
	check(hud.hp_shown == 0 and hud.rival_text == "Bot 1  1", "vita e punteggio")
	await _settle(120)
	check(hud.respawn_text.begins_with("Ricompari tra 0,9") or hud.respawn_text.begins_with("Ricompari tra 1,0"), "conto alla rovescia: '%s'" % hud.respawn_text)
	await _settle(65)
	check(hud.death_text == "" and hud.hp_shown == 100 and hud.protection_text != "", "ricomparsi, protetti")
	await r.close()


## Colpo vero: il segno compare solo con la conferma del server.
func test_uccisione_vera() -> void:
	await _begin(1, false)
	var server := r.app.session.server
	var me: GameServer.Player = server.players[c.id]
	var bot: GameServer.Player = server.players.values().filter(func(p: GameServer.Player) -> bool: return p.is_bot())[0]
	me.state.respawn(Vector3(-20, 0.01, 17))
	bot.state.respawn(Vector3(-14, 0.01, 17))
	bot.protection = 0
	bot.hp = 1
	await r.frames(20)
	hud.set_process(false) # Un fotogramma lungo cancellerebbe il segno prima di leggerlo.
	bot.hp = 1
	var d := bot.state.pos + Vector3(0, 1, 0) - r.state().eyes(c.cfg)
	r.app.player_input.yaw = atan2(-d.x, -d.z)
	r.app.player_input.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	r.click(MOUSE_BUTTON_LEFT, true)
	r.click(MOUSE_BUTTON_LEFT, false)
	for i in 20:
		await tree.physics_frame
		if hud.aim.mark_left > 0.0:
			break
	check(hud.aim.mark_left > 0.0 and hud.aim.mark == HudAim.Mark.KILL, "segno di uccisione")
	check(hud.feed.size() == 1 and hud.feed[0].names == ["Tu", "Bot 1"], "avviso")
	await _settle(4)
	check(hud.own_text == "Tu  1", "punteggio: '%s'" % hud.own_text)
	await r.close()


func test_classifica() -> void:
	await _begin(3, false)
	r.key(KEY_W, true)
	r.key(KEY_TAB, true)
	await _settle(20)
	check(hud.board.visible, "tenendo Tab compare")
	check(r.state().horizontal_speed() > 4.0, "e si continua a correre")
	r.key(KEY_TAB, false)
	r.key(KEY_W, false)
	await _settle(2)
	check(not hud.board.visible, "rilasciato sparisce")
	r.app.set_physics_process(false)
	var points := {c.id: [5, 2], 8: [7, 4], 7: [5, 2], 6: [5, 1]}
	for v in c.scores:
		v.kills = points[v.id][0]
		v.deaths = points[v.id][1]
	c.scores.sort_custom(func(a: Protocol.Score, b: Protocol.Score) -> bool: return a.before(b))
	var rows := hud.board.rows().map(func(p: PackedStringArray) -> Array: return Array(p))
	check(rows == [["1", "Bot 1", "7", "4"], ["2", "Bot 3", "5", "1"], ["3", "Tu", "5", "2"], ["3", "Bot 2", "5", "2"]], "ordine e pari merito: %s" % [rows])
	await r.close()


func test_fine_partita() -> void:
	await _begin(1, false)
	r.app.session.server.players[c.id].score.kills = 20
	await _settle(6)
	check(c.phase == Protocol.Phase.OVER and hud.board.visible, "classifica finale da sola")
	check(hud.board.result_text() == "Hai vinto" and hud.time_text == "Nuova partita tra 10 s", "'%s', '%s'" % [hud.board.result_text(), hud.time_text])
	check(not hud.aim.shows_crosshair(), "nessun mirino")
	hud.board.winners = [8] as Array[int]
	check(hud.board.result_text() == "Vince Bot 1", hud.board.result_text())
	hud.board.winners = [c.id, 8] as Array[int]
	check(hud.board.result_text() == "Pari merito: Tu, Bot 1", hud.board.result_text())
	r.app.session.server.time_left = 1
	await _settle(6)
	check(c.phase == Protocol.Phase.PLAYING and not hud.board.visible and hud.own_text == "Tu  0", "poi una partita nuova")
	await r.close()


## Con tutto acceso e 8 partecipanti nessun riquadro tocca un altro, il mirino o gli FPS.
func test_disposizione() -> void:
	await _begin(7)
	var was := tree.root.size
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1280, 800), Vector2i(2560, 1080)]:
		tree.root.size = window
		await tree.process_frame
		await tree.process_frame
		var center := hud.size * 0.5
		# Il mirino più aperto è quello del fucile di precisione in aria; oltre, gli archi del danno.
		r.state().weapon = 2
		r.state().mode = PlayerState.Mode.AIR
		r.state().aim = 0
		var reach := maxf(hud.aim.gap() + 10.0, HudAim.HURT_RADIUS + 5.0)
		var boxes := {"mirino": Rect2(center, Vector2.ZERO).grow(reach), "fps": hud.fps_rect(), "carburante": hud.fuel_rect(),
				"velocità": hud.speed_rect(), "arma": hud.weapon_rect(), "vita": hud.hp_rect(), "protezione": hud.protection_rect(),
				"partita": hud.match_rect(), "giocatori": hud.players_rect(), "classifica": hud.board.panel_rect(), "morte": hud.death_rect()}
		for i in 4:
			boxes["avviso %d" % i] = hud.feed_rect(i)
		_apart(boxes, window)
		c.phase = Protocol.Phase.OVER
		boxes.erase("mirino")
		boxes.erase("morte")
		boxes["classifica"] = hud.board.panel_rect()
		_apart(boxes, window)
		c.phase = Protocol.Phase.PLAYING
	for case: Array in [["Ucciso da Giocatore 8 con Fucile di precisione", 22, hud.death_rect().size.x - 32], ["Fucile di precisione", 16, hud.weapon_rect().size.x - 28],
			["Giocatore 8  99", 17, 138.0], ["Nuova partita tra 10 s", 20, 380.0], ["100.0", 32, 86.0], ["100", 34, 66.0], ["Giocatori 8/8", 17, 136.0]]:
		check(Hud.text_width(case[0], case[1]) <= case[2], "'%s' entra nel riquadro" % case[0])
	tree.root.size = was
	await r.close()


func _apart(boxes: Dictionary, window: Vector2i) -> void:
	var names := boxes.keys()
	for i in names.size():
		check(Rect2(Vector2.ZERO, hud.size).encloses(boxes[names[i]]), "%s: %s dentro lo schermo" % [window, names[i]])
		for j in range(i + 1, names.size()):
			check(not boxes[names[i]].intersects(boxes[names[j]]), "%s: %s tocca %s" % [window, names[i], names[j]])


## R26: numero e difficoltà con il solo pad, salvati e passati alla partita.
func test_scelta_bot_con_il_pad() -> void:
	DirAccess.remove_absolute(PATH)
	r = AppRig.new(tree)
	await tree.process_frame
	check(r.app.settings.bots == 3 and r.app.settings.bot_difficulty == BotBrain.Difficulty.NORMAL, "predefiniti: 3, normale")
	await r.tap(JOY_BUTTON_A)
	check(r.app.menu.screen == "solo", "schermata dei bot")
	for i in 2:
		await r.tap(JOY_BUTTON_DPAD_UP)
	check(r.focused() == "Bot: 3", r.focused())
	for i in 9:
		await r.tap(JOY_BUTTON_DPAD_RIGHT)
	check(r.focused() == "Bot: 7" and r.app.settings.bots == 7, "al massimo 7")
	for i in 9:
		await r.tap(JOY_BUTTON_DPAD_LEFT)
	check(r.focused() == "Bot: nessuno" and r.app.settings.bots == 0, "al minimo 0")
	for v: float in [0.6, 0.8, 1.0, 0.9, 0.0, 0.7, 0.0]:
		r.axis(JOY_AXIS_LEFT_X, v)
		await tree.process_frame
	check(r.app.settings.bots == 2, "con la levetta uno per spinta (%d)" % r.app.settings.bots)
	await r.tap(JOY_BUTTON_DPAD_DOWN)
	await r.tap(JOY_BUTTON_A)
	check(r.focused() == "Difficoltà: difficile", r.focused())
	await r.tap(JOY_BUTTON_B)
	check(r.app.menu.screen == "main", "B torna indietro")
	var saved := Settings.new()
	saved.path = PATH
	saved.load_file()
	check(saved.bots == 2 and saved.bot_difficulty == BotBrain.Difficulty.HARD, "scelta salvata")
	await r.tap(JOY_BUTTON_A)
	await r.tap(JOY_BUTTON_A)
	await r.frames(5)
	var server := r.app.session.server
	check(server.bot_count == 2 and server.bot_difficulty == BotBrain.Difficulty.HARD and server.players.size() == 3, "la partita ha i bot scelti")
	await r.close()
	r = AppRig.new(tree)
	r.app.menu.show_host()
	var texts := r.app.menu.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)
	check(texts == ["Bot: 2", "Difficoltà: difficile", "Avvia partita", "Indietro"], "anche in Ospita, dopo il riavvio: %s" % [texts])
	r.app.host_game(Procs.free_port(), r.app.settings.bots, r.app.settings.bot_difficulty)
	check(r.app.session.server.bot_count == 2, "Ospita con i bot scelti")
	await r.close()
	DirAccess.remove_absolute(PATH)


## Con il mouse: la freccia sinistra diminuisce, la destra aumenta.
func test_scelta_bot_con_il_mouse() -> void:
	r = AppRig.new(tree)
	r.app.settings.bots = 3
	r.app.menu.show_solo()
	for i in 3:
		await tree.process_frame
	var b: Button = r.app.menu.find_children("*", "Button", true, false)[0]
	var box := b.get_global_rect()
	for case: Array in [[box.end.x - 20, 4], [box.end.x - 20, 5], [box.end.x - 190, 4], [box.position.x + 40, 5]]:
		for pressed: bool in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = pressed
			e.position = tree.root.get_final_transform() * Vector2(case[0], box.get_center().y)
			e.global_position = e.position
			r.send(e)
		await tree.process_frame
		check(r.app.settings.bots == case[1], "clic a %.0f: %d bot, attesi %d" % [case[0] - box.position.x, r.app.settings.bots, case[1]])
	await r.close()


func test_impostazioni_nuove() -> void:
	DirAccess.remove_absolute(PATH)
	var load_ := func() -> Settings:
		var s := Settings.new()
		s.path = PATH
		s.load_file()
		return s
	var write := func(text: String) -> void:
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	for bad: String in ["", "{", "{\"volume\": \"alto\", \"aiuto_mira\": 1, \"bot\": null, \"difficolta_bot\": []}",
			"{\"sensibilita_mouse\": 7.3, \"mostra_fps\": false, \"ultimo_ip\": \"10.0.0.7\"}"]:
		write.call(bad)
		var s: Settings = load_.call()
		check(s.volume == 0.8 and s.aim_assist == AimAssist.Level.NORMAL and s.bots == 3 and s.bot_difficulty == 1, "predefiniti con '%s'" % bad)
		if bad.contains("7.3"):
			check(s.mouse_sens == 7.3 and not s.show_fps and s.last_ip == "10.0.0.7", "file vecchio: altri valori conservati")
	write.call("{\"volume\": 9, \"bot\": 99, \"difficolta_bot\": -4}")
	var t: Settings = load_.call()
	check(t.volume == 1.0 and t.bots == 7 and t.bot_difficulty == 0, "valori riportati nei limiti")
	DirAccess.remove_absolute(PATH)
	r = AppRig.new(tree)
	near(AudioServer.get_bus_volume_db(0), linear_to_db(0.8), 0.01, "volume applicato all'avvio")
	r.app.menu.show_settings(r.app.menu.show_main)
	var slider: HSlider = r.app.menu.find_children("*", "HSlider", true, false)[1]
	slider.value = 50
	near(AudioServer.get_bus_volume_db(0), linear_to_db(0.5), 0.01, "effetto immediato")
	check(not AudioServer.is_bus_mute(0), "si sente")
	slider.value = 0
	check(AudioServer.is_bus_mute(0) and r.app.settings.volume == 0.0, "0 = muto")
	r.app.settings.aim_assist = AimAssist.Level.OFF
	r.app.menu._back.call()
	t = load_.call()
	check(t.volume == 0.0 and t.aim_assist == AimAssist.Level.OFF, "salvate")
	await r.close()
	DirAccess.remove_absolute(PATH)
	var fresh := Settings.new()
	fresh.apply_volume()
