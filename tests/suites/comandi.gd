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


## Rilascio e ripressione tra due passi: la simulazione deve vedere entrambi.
func test_ripressione_rapida() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	var pi := r.app.player_input
	var press := func(on: bool, pad: bool) -> void:
		if pad:
			r.button(JOY_BUTTON_A, on)
		else:
			r.key(KEY_SPACE, on)
	for pad: bool in [false, true]:
		press.call(true, pad)
		check(pi.sample().buttons == PlayerCmd.JUMP, "premuto")
		press.call(false, pad)
		press.call(true, pad)
		check(pi.sample().buttons == 0, "prima il rilascio")
		check(pi.sample().buttons == PlayerCmd.JUMP, "poi la nuova pressione")
		check(pi.sample().buttons == PlayerCmd.JUMP, "che resta tenuta")
		press.call(false, pad)
		press.call(true, pad)
		press.call(false, pad)
		check(pi.sample().buttons == 0 and pi.sample().buttons == PlayerCmd.JUMP and pi.sample().buttons == 0, "rilascio, tocco breve, rilascio")
	# Un secondo dispositivo che preme mentre il primo tiene non è una ripressione.
	press.call(true, false)
	pi.sample()
	press.call(true, true)
	check(pi.sample().buttons == PlayerCmd.JUMP, "tasto già tenuto dall'altro dispositivo")
	press.call(false, true)
	press.call(false, false)
	pi.sample()
	for fps: int in [60, 20]:
		Engine.max_fps = fps
		await r.frames(180)
		r.key(KEY_SPACE, true)
		await tree.create_timer(0.15).timeout
		check(r.state().mode == M.AIR and not r.state().jet_on, "in salto a %d fps" % fps)
		r.key(KEY_SPACE, false)
		r.key(KEY_SPACE, true)
		await r.frames(7)
		check(r.state().jet_on, "jetpack acceso a %d fps" % fps)
		r.key(KEY_SPACE, false)
	Engine.max_fps = 0
	await r.close()


## R3, R5 e R2 con l'applicazione a 20 fotogrammi al secondo: stesse altezze e distanze.
func test_pc_lento_altezze_e_distanze() -> void:
	var r := AppRig.new(tree)
	Engine.max_fps = 20
	await r.solo()
	var f0 := Engine.get_process_frames()
	var p0 := Engine.get_physics_frames()
	await r.frames(60)
	between(float(Engine.get_physics_frames() - p0) / (Engine.get_process_frames() - f0), 2.5, 3.5, "passi per fotogramma: davvero 20 fps")
	var y0 := r.state().pos.y
	r.key(KEY_SPACE, true)
	near(await _top(r, 60) - y0, 1.2, 0.1, "altezza del salto")
	r.key(KEY_SPACE, false)
	await r.frames(20)
	r.key(KEY_SPACE, true)
	await r.frames(20)
	r.key(KEY_SPACE, false)
	await r.frames(2)
	r.key(KEY_SPACE, true)
	between(await _top(r, 150) - y0, 4.6, 5.35, "altezza salto e jetpack")
	r.key(KEY_SPACE, false)
	await r.frames(20)
	r.app.player_input.yaw = -PI * 0.5 if r.state().pos.x < 0.0 else PI * 0.5
	for case: Array in [[[KEY_W], 5.0], [[KEY_W, KEY_SHIFT], 7.5]]:
		for k: Key in case[0]:
			r.key(k, true)
		await r.frames(30)
		var from := r.state().pos
		p0 = Engine.get_physics_frames()
		await r.frames(30)
		near(from.distance_to(r.state().pos) / (Engine.get_physics_frames() - p0) * 60.0, case[1], case[1] * 0.05, "metri al secondo")
		for k: Key in case[0]:
			r.key(k, false)
		await r.frames(20)
	Engine.max_fps = 0
	await r.close()


## Quota massima nei prossimi passi.
func _top(r: AppRig, n: int) -> float:
	var top := -INF
	for i in n:
		await tree.physics_frame
		top = maxf(top, r.state().pos.y)
	return top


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
	await r.frames(20)
	check(r.state().mode == M.SLIDE, "basta un tocco: la scivolata continua")
	await r.frames(45)
	check(r.state().sprinting, "finita la scivolata lo sprint riprende senza ripremere L3")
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
