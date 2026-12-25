extends TestSuite
## R9: tastiera, mouse e pad con eventi simulati nell'applicazione vera.

const M := PlayerState.Mode


func test_tastiera() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	r.app.player_input.yaw = 0.0
	for case: Array in [[KEY_W, Vector2i(0, 127)], [KEY_S, Vector2i(0, -127)], [KEY_A, Vector2i(-127, 0)], [KEY_D, Vector2i(127, 0)]]:
		r.key(case[0], true)
		var c := r.app.player_input.sample()
		check(Vector2i(c.move_x, c.move_y) == case[1], "direzione %s" % OS.get_keycode_string(case[0]))
		r.key(case[0], false)
	for case: Array in [[KEY_SPACE, PlayerCmd.JUMP], [KEY_CTRL, PlayerCmd.CROUCH], [KEY_SHIFT, PlayerCmd.SPRINT]]:
		r.key(case[0], true)
		check(r.app.player_input.sample().buttons == case[1], "azione %s" % OS.get_keycode_string(case[0]))
		check(r.app.player_input.sample().buttons == case[1], "azione tenuta %s" % OS.get_keycode_string(case[0]))
		r.key(case[0], false)
		check(r.app.player_input.sample().buttons == 0, "rilascio %s" % OS.get_keycode_string(case[0]))
	r.key(KEY_SPACE, true)
	r.key(KEY_SPACE, false)
	check(r.app.player_input.sample().buttons == PlayerCmd.JUMP, "un tocco più breve di un passo non si perde")
	r.key(KEY_W, true)
	r.key(KEY_SHIFT, true)
	await r.frames(20)
	check(r.state().horizontal_speed() > 7.0, "sprint nel gioco")
	r.key(KEY_CTRL, true)
	await r.frames(3)
	check(r.state().mode == M.SLIDE, "scivolata nel gioco")
	for k: Key in [KEY_W, KEY_SHIFT, KEY_CTRL]:
		r.key(k, false)
	await r.close()


func test_pad() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	r.axis(JOY_AXIS_LEFT_Y, -1.0)
	await r.frames(20)
	near(r.state().horizontal_speed(), 5.0, 0.1, "levetta sinistra")
	await r.tap(JOY_BUTTON_LEFT_STICK)
	await r.frames(20)
	check(r.state().horizontal_speed() > 7.0, "L3 attiva lo sprint senza tenerlo")
	r.button(JOY_BUTTON_B, true)
	await r.frames(3)
	check(r.state().mode == M.SLIDE, "B/Cerchio scivola")
	r.button(JOY_BUTTON_B, false)
	await r.frames(60)
	check(not r.state().sprinting, "abbassandosi lo sprint si spegne")
	r.button(JOY_BUTTON_A, true)
	await r.frames(3)
	check(r.state().vel.y > 4.0, "A/Croce salta")
	r.button(JOY_BUTTON_A, false)
	r.axis(JOY_AXIS_LEFT_Y, 0.0)
	await r.close()


func test_levette() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	var pi := r.app.player_input
	await r.frames(20)
	var p := r.state().pos
	r.axis(JOY_AXIS_LEFT_X, 0.10)
	r.axis(JOY_AXIS_LEFT_Y, 0.10)
	r.axis(JOY_AXIS_RIGHT_X, 0.14)
	var yaw := pi.yaw
	await r.frames(30)
	check(r.state().pos == p and pi.yaw == yaw, "dentro la zona morta nessuna deriva")
	r.axis(JOY_AXIS_LEFT_X, 0.0)
	r.axis(JOY_AXIS_LEFT_Y, -(0.15 + 0.85 * 0.5))
	await r.frames(20)
	near(r.state().horizontal_speed(), 2.5, 0.1, "mezza inclinazione, mezza velocità")
	r.axis(JOY_AXIS_LEFT_Y, 0.0)
	r.axis(JOY_AXIS_RIGHT_X, 1.0)
	yaw = pi.yaw
	pi._process(0.1)
	near(rad_to_deg(angle_difference(pi.yaw, yaw)), 90.0 * 0.1 * r.app.settings.pad_sens, 0.1, "levetta destra: a destra")
	r.axis(JOY_AXIS_RIGHT_X, 0.0)
	r.axis(JOY_AXIS_RIGHT_Y, -1.0)
	for i in 200:
		pi._process(0.05)
	near(rad_to_deg(pi.pitch), 89.0, 0.01, "limite verticale")
	r.axis(JOY_AXIS_RIGHT_Y, 0.0)
	await r.close()


func test_mouse_e_sensibilita() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	var pi := r.app.player_input
	pi.pitch = 0.0
	var turned := []
	for sens: float in [1.0, 2.0]:
		r.app.settings.mouse_sens = sens
		pi.yaw = 0.0
		r.mouse(Vector2(100, 0))
		turned.append(-rad_to_deg(pi.yaw))
	near(turned[0], 2.2, 0.01, "gradi per 100 punti di mouse")
	near(turned[1], turned[0] * 2.0, 0.01, "la sensibilità raddoppia la rotazione")
	r.mouse(Vector2(0, -100000))
	near(rad_to_deg(pi.pitch), 89.0, 0.01, "limite verticale con il mouse")
	await r.close()


func test_passaggio_e_scollegamento() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	r.axis(JOY_AXIS_LEFT_Y, -1.0, 3)
	r.button(JOY_BUTTON_A, true, 3)
	await r.frames(3)
	check(r.app.player_input.sample().move_y == 127, "pad attivo")
	Input.joy_connection_changed.emit(3, false)
	var c := r.app.player_input.sample()
	check(c.move_y == 0 and c.buttons == 0, "pad scollegato: comandi azzerati subito")
	r.key(KEY_W, true)
	check(r.app.player_input.sample().move_y == 127, "la tastiera continua a funzionare")
	r.key(KEY_W, false)
	r.axis(JOY_AXIS_LEFT_Y, -1.0, 3)
	check(r.app.player_input.sample().move_y == 127, "di nuovo il pad, senza riavviare")
	r.axis(JOY_AXIS_LEFT_Y, 0.0, 3)
	await r.close()


func test_perdita_del_fuoco() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	for k: Key in [KEY_W, KEY_SHIFT, KEY_SPACE]:
		r.key(k, true)
	await r.frames(3)
	tree.root.focus_exited.emit()
	var c := r.app.player_input.sample()
	check(c.move_y == 0 and c.buttons == 0, "comandi azzerati")
	r.key(KEY_W, true, true)
	check(r.app.player_input.sample().move_y == 0, "la ripetizione automatica non li riattiva")
	await r.close()


func test_menu_blocca_i_comandi() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	r.key(KEY_W, true)
	await r.frames(15)
	await r.tap_key(KEY_ESCAPE)
	check(r.app.paused and r.app.menu.screen == "pause", "Esc apre la pausa")
	await r.frames(15)
	near(r.state().horizontal_speed(), 0.0, 0.01, "in pausa il giocatore non riceve comandi")
	var t := r.app.session.server.tick_count
	await r.frames(10)
	check(r.app.session.server.tick_count > t, "la simulazione continua")
	r.button(JOY_BUTTON_START, true)
	r.button(JOY_BUTTON_START, false)
	await r.frames(2)
	check(not r.app.paused, "Menu/Options riprende")
	r.key(KEY_W, false)
	r.button(JOY_BUTTON_START, true)
	r.button(JOY_BUTTON_START, false)
	await r.frames(2)
	check(r.app.paused, "Menu/Options apre la pausa")
	r.button(JOY_BUTTON_A, true)
	await r.frames(4)
	r.button(JOY_BUTTON_A, false)
	var top := r.state().pos.y
	for i in 10:
		await r.frames(1)
		top = maxf(top, r.state().pos.y)
	check(not r.app.paused, "A su Riprendi riprende")
	check(top < 0.05, "e non fa saltare")
	await r.close()
