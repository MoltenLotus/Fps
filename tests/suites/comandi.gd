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
	await r.frames(12)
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
	near(rad_to_deg(angle_difference(pi.yaw, yaw)), 90.0 * 0.1 * r.app.settings.pad_sens_x, 0.1, "levetta destra: a destra")
	r.axis(JOY_AXIS_RIGHT_X, 0.0)
	r.axis(JOY_AXIS_RIGHT_Y, -1.0)
	for i in 200:
		pi._process(0.05)
	near(rad_to_deg(pi.pitch), 89.0, 0.01, "limite verticale")
	r.axis(JOY_AXIS_RIGHT_Y, 0.0)
	await r.close()


## R29: la zona morta di ciascuna levetta, circolare e in ogni uso.
func test_zone_morte() -> void:
	var r := AppRig.new(tree)
	r.app.settings.reset_controller()
	await r.solo()
	r.app.set_physics_process(false)
	var pi := r.app.player_input
	pi.set_process(false)
	for z: float in [0.02, 0.15, 0.37, 0.5]:
		for side: Array in [["deadzone_left", JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y], ["deadzone_right", JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]]:
			r.app.settings.reset_controller()
			r.app.settings.set(side[0], z)
			for angle: float in [0.0, 0.7, 2.5, -1.9]:
				for tilt: float in [z - 0.005, z + 0.005, 0.7, 1.0]:
					var raw := Vector2.from_angle(angle) * tilt
					r.axis(side[1], raw.x)
					r.axis(side[2], raw.y)
					var want := Vector2.from_angle(angle) * clampf((tilt - z) / (1.0 - z), 0.0, 1.0)
					check(pi.stick(side[1], side[2]).distance_to(want) < 1e-5, "%s %.2f, inclinazione %.3f" % [side[0], z, tilt])
			check(pi.stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y) == Vector2.ZERO or side[1] == JOY_AXIS_RIGHT_X, "l'altra levetta non cambia")
			r.axis(side[1], 0.0)
			r.axis(side[2], 0.0)
	# Nel gioco: movimento, sguardo e sprint usano la propria.
	r.app.settings.deadzone_left = 0.4
	r.app.settings.deadzone_right = 0.05
	r.axis(JOY_AXIS_LEFT_Y, -0.38)
	r.axis(JOY_AXIS_RIGHT_X, 0.1)
	var yaw := pi.yaw
	pi._process(0.1)
	check(pi.sample().move_y == 0 and pi.yaw != yaw, "sinistra dentro, destra fuori")
	r.button(JOY_BUTTON_LEFT_STICK, true)
	check(pi.sample().buttons & PlayerCmd.SPRINT == 0, "dentro la zona morta niente sprint")
	r.axis(JOY_AXIS_LEFT_Y, -0.7)
	near(pi.sample().move_y, 0.5 * 127.0, 1.0, "movimento lineare oltre la zona morta")
	r.app.settings.reset_controller()
	r.axis(JOY_AXIS_LEFT_Y, 0.0)
	r.axis(JOY_AXIS_RIGHT_X, 0.0)
	await r.close()


## R29: tabella delle curve; valgono 0 e 1 agli estremi e non calano mai.
func test_curve() -> void:
	var table := {Settings.Response.STANDARD: [0.063, 0.250, 0.563], Settings.Response.LINEAR: [0.250, 0.500, 0.750], Settings.Response.DYNAMIC: [0.325, 0.500, 0.675]}
	for curve: Settings.Response in table:
		for i in 3:
			near(Settings.response(curve, 0.25 * (i + 1)), table[curve][i], 0.001, "curva %d" % curve)
		near(Settings.response(curve, 0.0), 0.0, 1e-9, "curva %d in 0" % curve)
		near(Settings.response(curve, 1.0), 1.0, 1e-9, "curva %d in 1" % curve)
		var was := 0.0
		for i in 1001:
			var now := Settings.response(curve, i / 1000.0)
			if not check(now >= was, "curva %d: cala a %.3f" % [curve, i / 1000.0]):
				break
			was = now
	# Nel gioco: velocità di rotazione per curva, sensibilità, mira e fotogrammi al secondo.
	var r := AppRig.new(tree)
	r.app.settings.reset_controller()
	await r.solo()
	r.app.set_physics_process(false)
	var pi := r.app.player_input
	pi.set_process(false)
	var s := r.app.settings
	var turned := func(raw: Vector2, fps: int) -> Vector2:
		pi.yaw = 0.0
		pi.pitch = 0.0
		r.axis(JOY_AXIS_RIGHT_X, raw.x)
		r.axis(JOY_AXIS_RIGHT_Y, raw.y)
		for i in fps / 6:
			pi._process(1.0 / fps)
		r.axis(JOY_AXIS_RIGHT_X, 0.0)
		r.axis(JOY_AXIS_RIGHT_Y, 0.0)
		return Vector2(-rad_to_deg(pi.yaw), -rad_to_deg(pi.pitch)) * 6.0
	near(turned.call(Vector2(1, 0), 60).x, 180.0, 0.1, "predefiniti: 180° al secondo di lato")
	near(turned.call(Vector2(0, 1), 60).y, 126.0, 0.1, "e 126° in verticale")
	for curve: Settings.Response in table:
		s.pad_curve = curve
		s.pad_sens_x = 1.3
		s.pad_sens_y = 0.6
		for fps: int in [30, 60, 144]:
			for x: float in [0.25, 0.75, 1.0]:
				var raw := Vector2.from_angle(0.6) * (0.15 + 0.85 * x)
				var want := Vector2.from_angle(0.6) * Settings.response(curve, x) * 90.0 * Vector2(1.3, 0.6 * 0.7)
				var got: Vector2 = turned.call(raw, fps)
				check(got.distance_to(want) < want.length() * 0.01, "curva %d, %d fps, corsa %.2f: %s invece di %s" % [curve, fps, x, got, want])
	s.reset_controller()
	var w := r.app.session.client.cfg.weapons[2]
	r.state().weapon = 2
	r.state().aim = w.aim_ticks
	s.pad_sens_aim = 0.5
	near(turned.call(Vector2(1, 0), 60).x, 180.0 / w.zoom * 0.5, 0.05, "sensibilità in mira, oltre allo zoom")
	r.state().aim = 0
	near(turned.call(Vector2(1, 0), 60).x, 180.0, 0.1, "senza mira non conta")
	s.reset_controller()
	await r.close()


## Con i valori predefiniti e la mira assistita spenta i comandi sono quelli di sempre: la
## formula della versione precedente, bit per bit.
func test_predefiniti_come_prima() -> void:
	var r := AppRig.new(tree)
	r.app.settings.reset_controller()
	r.app.settings.aim_assist = AimAssist.Level.OFF
	await r.solo()
	r.app.set_physics_process(false)
	var pi := r.app.player_input
	pi.set_process(false)
	pi.yaw = 0.3
	pi.pitch = -0.1
	var yaw := pi.yaw
	var pitch := pi.pitch
	var old_stick := func(x: float, y: float) -> Vector2:
		var v := Vector2(x, y)
		var n := v.length()
		return Vector2.ZERO if n <= 0.15 else v / n * minf((n - 0.15) / (1.0 - 0.15), 1.0)
	for sens: float in [2.0, 0.4, 7.7]:
		r.app.settings.pad_sens_x = sens
		r.app.settings.pad_sens_y = sens
		for i in 400:
			var axes := [0.9 * sin(i * 0.11), 0.8 * cos(i * 0.07), 1.0 * sin(i * 0.05), 0.7 * cos(i * 0.13)]
			for k in 4:
				r.axis([JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y][k], axes[k])
			r.state().weapon = i / 50 % 3
			r.state().aim = i % 12
			var delta: float = [1.0 / 60.0, 1.0 / 144.0, 1.0 / 30.0][i % 3]
			pi._process(delta)
			var v: Vector2 = old_stick.call(axes[2], axes[3])
			var turn := deg_to_rad(90.0 * sens) * delta * v.length() / pi.zoom()
			yaw = wrapf(yaw - v.x * turn, -PI, PI)
			pitch = clampf(pitch - v.y * turn * 0.7, -deg_to_rad(89.0), deg_to_rad(89.0))
			var move: Vector2 = old_stick.call(axes[0], axes[1])
			var old := PlayerCmd.make(Vector2(move.x, -move.y), yaw, pitch, 0)
			var now := pi.sample()
			if not check([now.yaw, now.pitch, now.move_x, now.move_y, now.buttons] == [old.yaw, old.pitch, old.move_x, old.move_y, 0], "sensibilità %.1f, fotogramma %d: comandi diversi" % [sens, i]):
				break
	for a: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		r.axis(a, 0.0)
	r.app.settings.reset_controller()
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
	check(r.app.player_input.sample().move_y == 0, "in pausa i comandi sono neutri")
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


## R29: ogni azione di tiro, tenuta e a tocco breve, con mouse, tastiera e pad.
func test_tiro() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	r.app.set_physics_process(false)
	var pi := r.app.player_input
	for case: Array in [
			["sparo, mouse", PlayerCmd.FIRE, func(on: bool) -> void: r.click(MOUSE_BUTTON_LEFT, on)],
			["mira, mouse", PlayerCmd.AIM, func(on: bool) -> void: r.click(MOUSE_BUTTON_RIGHT, on)],
			["ricarica, tastiera", PlayerCmd.RELOAD, func(on: bool) -> void: r.key(KEY_R, on)],
			["sparo, pad", PlayerCmd.FIRE, func(on: bool) -> void: r.axis(JOY_AXIS_TRIGGER_RIGHT, float(on))],
			["mira, pad", PlayerCmd.AIM, func(on: bool) -> void: r.axis(JOY_AXIS_TRIGGER_LEFT, float(on))],
			["ricarica, pad", PlayerCmd.RELOAD, func(on: bool) -> void: r.button(JOY_BUTTON_X, on)]]:
		var press: Callable = case[2]
		press.call(true)
		check(pi.sample().buttons == case[1] and pi.sample().buttons == case[1], "%s: tenuto" % case[0])
		press.call(false)
		check(pi.sample().buttons == 0, "%s: rilasciato" % case[0])
		press.call(true)
		press.call(false)
		check(pi.sample().buttons == case[1] and pi.sample().buttons == 0, "%s: un tocco più breve di un passo non si perde" % case[0])
		press.call(true)
		pi.sample()
		press.call(false)
		press.call(true)
		check(pi.sample().buttons == 0 and pi.sample().buttons == case[1], "%s: rilascio e nuova pressione" % case[0])
		press.call(false)
		pi.sample()
	for code: Array in [["Tab", func(on: bool) -> void: r.key(KEY_TAB, on)], ["View/Create", func(on: bool) -> void: r.button(JOY_BUTTON_BACK, on)],
			["touchpad", func(on: bool) -> void: r.button(JOY_BUTTON_TOUCHPAD, on)]]:
		code[1].call(true)
		check(pi.wants_scores() and pi.sample().buttons == 0, "%s: classifica" % code[0])
		code[1].call(false)
		check(not pi.wants_scores(), "%s: rilasciata" % code[0])
	await r.close()


func test_grilletti() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	r.app.set_physics_process(false)
	var pi := r.app.player_input
	for case: Array in [[JOY_AXIS_TRIGGER_RIGHT, PlayerCmd.FIRE], [JOY_AXIS_TRIGGER_LEFT, PlayerCmd.AIM]]:
		var seen := []
		for v: float in [0.2, 0.34, 0.36, 0.3, 0.26, 0.36, 0.24, 0.3, 0.36, 0.0]:
			r.axis(case[0], v)
			seen.append(int(pi.sample().buttons == case[1]))
		check(seen == [0, 0, 1, 1, 1, 1, 0, 0, 1, 0], "soglie 0,35 e 0,25: %s" % [seen])
	# Nel gioco: una tirata tremolante con il fucile a pompa vale un colpo solo.
	r.app.set_physics_process(true)
	r.key(KEY_2, true)
	r.key(KEY_2, false)
	await r.frames(40)
	var shots := r.state().shots
	for v: float in [0.4, 0.3, 0.4, 0.28, 0.5, 0.3, 0.9]:
		r.axis(JOY_AXIS_TRIGGER_RIGHT, v)
		await r.frames(12)
	check(r.state().shots == shots + 1, "un colpo per tirata (%d)" % (r.state().shots - shots))
	r.axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await r.close()


func test_cambio_arma() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	var tap := func(k: Key) -> void:
		r.key(k, true)
		r.key(k, false)
	for case: Array in [["3", tap.bind(KEY_3), 2], ["1", tap.bind(KEY_1), 0], ["2", tap.bind(KEY_2), 1], ["4 senza quarta arma", tap.bind(KEY_4), 1],
			["rotella giù", r.wheel.bind(MOUSE_BUTTON_WHEEL_DOWN), 2], ["rotella giù, dall'ultima", r.wheel.bind(MOUSE_BUTTON_WHEEL_DOWN), 0],
			["rotella su, dalla prima", r.wheel.bind(MOUSE_BUTTON_WHEEL_UP), 2], ["rotella su", r.wheel.bind(MOUSE_BUTTON_WHEEL_UP), 1],
			["due scatti di rotella", func() -> void:
				r.wheel(MOUSE_BUTTON_WHEEL_DOWN)
				r.wheel(MOUSE_BUTTON_WHEEL_DOWN), 0],
			["3 poi 2: vale l'ultima", func() -> void:
				tap.call(KEY_3)
				tap.call(KEY_2), 1]]:
		case[1].call()
		await r.frames(2)
		check(r.state().weapon == case[2], "%s: arma %d" % [case[0], r.state().weapon])
	for want: int in [2, 0, 1]:
		await r.tap(JOY_BUTTON_Y)
		await r.frames(2)
		check(r.state().weapon == want, "Y/Triangolo: arma %d" % r.state().weapon)
	check(r.app.player_input.sample().weapon == 0, "la richiesta dura un passo")
	await r.close()


## In mira mouse e levetta girano di meno, quanto lo zoom.
func test_sensibilita_in_mira() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	r.app.set_physics_process(false)
	var pi := r.app.player_input
	pi.set_process(false)
	var turn := func(pad: bool) -> float:
		pi.yaw = 0.0
		if pad:
			r.axis(JOY_AXIS_RIGHT_X, 1.0)
			pi._process(0.1)
			r.axis(JOY_AXIS_RIGHT_X, 0.0)
		else:
			r.mouse(Vector2(100, 0))
		return pi.yaw
	for weapon in 3:
		var w := r.app.session.client.cfg.weapons[weapon]
		r.state().weapon = weapon
		for pad: bool in [false, true]:
			r.state().aim = 0
			var free: float = turn.call(pad)
			r.state().aim = w.aim_ticks
			near(free / turn.call(pad), w.zoom, 0.01, "%s, %s" % [w.name, "pad" if pad else "mouse"])
	await r.close()


## Pausa, perdita del fuoco e scollegamento rilasciano sparo e mira; un tasto rimasto giù non riparte da solo.
func test_rilascio_del_tiro() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	r.app.set_physics_process(false)
	var pi := r.app.player_input
	for pad: bool in [false, true]:
		var hold := func(on: bool) -> void:
			if pad:
				r.axis(JOY_AXIS_TRIGGER_RIGHT, float(on), 2)
				r.axis(JOY_AXIS_TRIGGER_LEFT, float(on), 2)
				r.button(JOY_BUTTON_BACK, on, 2)
			else:
				r.click(MOUSE_BUTTON_LEFT, on)
				r.click(MOUSE_BUTTON_RIGHT, on)
				r.key(KEY_TAB, on)
		var both := PlayerCmd.FIRE | PlayerCmd.AIM
		for case: Array in [["pausa", func() -> void:
					r.app.pause()
					check(pi.sample().buttons == 0 and not pi.wants_scores(), "in pausa rilasciati")
					r.app.resume()],
				["fuoco perso", func() -> void: tree.root.focus_exited.emit()]]:
			hold.call(true)
			check(pi.sample().buttons == both and pi.wants_scores(), "tenuti")
			case[1].call()
			check(pi.sample().buttons == 0 and not pi.wants_scores(), "%s: rilasciati" % case[0])
			if pad:
				r.axis(JOY_AXIS_TRIGGER_RIGHT, 0.95, 2)
				check(pi.sample().buttons == 0, "%s: il grilletto mai rilasciato non spara" % case[0])
			hold.call(false)
			hold.call(true)
			pi.sample()
			check(pi.sample().buttons == both, "%s: ripremuti valgono" % case[0])
			hold.call(false)
			pi.sample()
	r.axis(JOY_AXIS_TRIGGER_RIGHT, 1.0, 2)
	check(pi.sample().buttons == PlayerCmd.FIRE, "grilletto tenuto")
	Input.joy_connection_changed.emit(2, false)
	check(pi.sample().buttons == 0, "scollegamento: rilasciato")
	await r.close()


## Il clic, il tasto o il pulsante che chiude un menu non spara, nemmeno se resta premuto.
func test_chiudere_il_menu_non_spara() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	await r.frames(30)
	var fired := [0]
	r.app.session.client.fired.connect(func(_s: Shot) -> void: fired[0] += 1)
	r.app.pause()
	await r.frames(3)
	var at: Vector2 = tree.root.get_final_transform() * (r.app.menu.find_children("*", "Button", true, false)[0] as Button).get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = pressed
		r.send(e)
	check(not r.app.paused, "il clic su Riprendi chiude il menu")
	await r.frames(20)
	check(fired[0] == 0, "clic su Riprendi")
	r.app.pause()
	r.click(MOUSE_BUTTON_LEFT, true)
	r.axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await r.tap(JOY_BUTTON_START)
	await r.frames(20)
	check(not r.app.paused and fired[0] == 0, "pulsanti premuti nel menu e ancora tenuti")
	r.click(MOUSE_BUTTON_LEFT, false)
	r.axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	r.click(MOUSE_BUTTON_LEFT, true)
	await r.frames(3)
	check(fired[0] > 0, "ripremuto spara")
	r.click(MOUSE_BUTTON_LEFT, false)
	await r.close()


## Da soli la pausa ferma tutto; in rete la partita continua e i comandi sono neutri.
func test_pausa_solo_e_in_rete() -> void:
	var r := AppRig.new(tree)
	await r.solo(2)
	r.key(KEY_W, true)
	r.key(KEY_SPACE, true)
	await r.frames(8)
	r.app.pause()
	var server := r.app.session.server
	var before := [server.tick_count, server.time_left, r.state().pos, r.state().vel, r.app.session.client.time_left]
	check(r.state().mode == M.AIR, "pausa durante un salto")
	await r.frames(40)
	check(before == [server.tick_count, server.time_left, r.state().pos, r.state().vel, r.app.session.client.time_left], "da soli è tutto fermo")
	check(not r.app.view.can_process(), "anche visuale, effetti e suoni")
	r.app.resume()
	await r.frames(10)
	check(server.tick_count > before[0] and r.app.view.can_process(), "si riparte")
	r.key(KEY_SPACE, false)
	r.app.stop_game()
	r.app.host_game(Procs.free_port())
	while r.app.view == null:
		await tree.physics_frame
	await r.frames(20)
	check(r.state().horizontal_speed() > 4.0, "in corsa")
	r.app.pause()
	server = r.app.session.server
	var t := server.tick_count
	await r.frames(20)
	check(server.tick_count > t, "in rete la simulazione continua")
	near(r.state().horizontal_speed(), 0.0, 0.01, "in rete il giocatore in pausa non riceve comandi")
	check(r.app.view.can_process(), "e si continua a vedere")
	r.key(KEY_W, false)
	await r.close()
