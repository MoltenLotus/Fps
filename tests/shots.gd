extends SceneTree
## Schermate per il controllo visivo:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 -s tests/shots.gd -- /tmp/shots
## Dopo la cartella, "hud" fa solo l'HUD e "menu" solo menu e schermata Controller.

var app: App
var dir := "/tmp/shots"
var extra: Array[GameClient] = []


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String, frames := 12) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	print("schermata ", name)


func _put(id: int, at: Vector3, vel := Vector3.ZERO, mode := PlayerState.Mode.GROUND) -> PlayerState:
	var s: PlayerState = app.session.server.players[id].state
	s.pos = at
	s.vel = vel
	s.mode = mode
	return s


func _look(from: Vector3, to: Vector3) -> void:
	_put(1, from)
	var d := to - (from + Vector3(0, 1.65, 0))
	app.player_input.yaw = atan2(-d.x, -d.z)
	app.player_input.pitch = atan2(d.y, Vector2(d.x, d.z).length())


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dir = args[0]
	DirAccess.make_dir_recursive_absolute(dir)
	app = load("res://client/main.tscn").instantiate()
	app.settings.path = "user://impostazioni_schermate.json"
	root.add_child(app)
	if args.size() > 1 and args[1] == "hud":
		await _huds()
		quit()
		return
	await _shot("menu")
	app.menu.show_solo()
	await _shot("solo")
	app.menu.show_host()
	await _shot("ospita")
	app.menu.show_join()
	app.menu._ip.text = "300.1.2"
	app.menu._try_join()
	await _shot("entra_errore")
	app.menu.show_settings(app.menu.show_main)
	await _shot("impostazioni")
	await _controller("")
	if args.size() > 1 and args[1] == "menu":
		root.size = Vector2i(1920, 1080)
		app.menu.show_main()
		await _shot("menu_1080p")
		await _controller("_1080p")
		app.play_solo()
		while app.view == null:
			await physics_frame
		root.size = Vector2i(1280, 720)
		app.pause()
		await _controller("_pausa")
		app.stop_game()
		quit()
		return
	app.play_solo()
	while app.view == null:
		await physics_frame
	await _shot("gioco_partenza", 20)
	_look(Vector3(-14, 0.01, -7), Vector3(0, 2.5, -7))
	await _shot("gioco_corridoio", 20)
	_look(Vector3(-28, 4.01, -17), Vector3(0, 4.5, -17))
	await _shot("gioco_vuoto", 20)
	_look(Vector3(14, 0.01, 17), Vector3(20, 2.5, 0))
	await _shot("gioco_piattaforme", 20)
	_look(Vector3(-20, 0.01, 17), Vector3(-2, 1.0, 11))
	await _shot("gioco_rampe", 20)
	_look(Vector3(24, 8.01, 5), Vector3(-10, 0, -2))
	await _shot("gioco_panoramica", 20)
	root.size = Vector2i(1920, 1080)
	await _shot("gioco_1080p", 60)
	app.pause()
	app.menu.show_settings(app.menu.show_pause)
	await _shot("impostazioni_1080p")
	app.resume()
	root.size = Vector2i(1280, 720)
	app.pause()
	await _shot("pausa")
	app.menu.show_settings(app.menu.show_pause)
	await _shot("impostazioni_pausa")
	app.resume()
	await _avatars()
	app.stop_game()
	await _huds()
	quit()


## Schermata "Controller": senza pad, poi con le levette dentro e fuori dalla zona morta.
func _controller(suffix: String) -> void:
	Input.joy_connection_changed.emit(0, false)
	app.menu.show_controller(app.menu.show_main)
	await _shot("controller_senza_pad" + suffix)
	for pair: Array in [[JOY_AXIS_LEFT_X, 0.06], [JOY_AXIS_LEFT_Y, -0.07], [JOY_AXIS_RIGHT_X, 0.62], [JOY_AXIS_RIGHT_Y, -0.4]]:
		var e := InputEventJoypadMotion.new()
		e.axis = pair[0]
		e.axis_value = pair[1]
		Input.parse_input_event(e)
	await _shot("controller" + suffix)


func _huds() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = window
		await _hud("_%dp" % window.y)


## Otto sagome affiancate, una per stato, tenute in posa.
func _avatars() -> void:
	var stage := Node3D.new()
	app.view.add_child(stage)
	_look(Vector3(0, 0.01, 6.2), Vector3(0, 1.0, 2))
	app.view.set_process(true)
	var M := PlayerState.Mode
	var poses := [[M.GROUND, 0.0, {}], [M.GROUND, 5.0, {}], [M.GROUND, 7.5, {}], [M.GROUND, 2.0, {"crouched": true}],
			[M.SLIDE, 9.0, {"crouched": true}], [M.AIR, 6.0, {}], [M.AIR, 6.0, {"jet_on": true}], [M.WALL, 8.0, {"wall_side": 1}]]
	for facing: Array in [["davanti", PI], ["fianco", -PI * 0.5], ["dietro", 0.35]]:
		var list := []
		for i in 8:
			var a := RemoteAvatar.new(i + 1)
			stage.add_child(a)
			var v := Protocol.RemoteView.new()
			v.pos = Vector3(-4.2 + i * 1.2, 0.5 if poses[i][0] in [M.AIR, M.WALL] else 0.0, 2.6)
			v.yaw = facing[1]
			v.mode = poses[i][0]
			v.vel = Vector3(0, 0, -poses[i][1]).rotated(Vector3.UP, v.yaw)
			for key: String in poses[i][2]:
				v.set(key, poses[i][2][key])
			list.append([a, v])
		for f in 25:
			for p: Array in list:
				p[0].apply(p[1], 0.03)
			await process_frame
		await _shot("sagome_" + facing[0], 1)
		for p: Array in list:
			p[0].queue_free()


## HUD con tutti gli elementi, in una partita con 7 bot fermi messi in posa.
func _hud(suffix: String) -> void:
	app.play_solo(7)
	app.session.server.brain_factory = func(_d: int, _s: int) -> BotBrain: return StillBot.new()
	while app.view == null:
		await physics_frame
	var server := app.session.server
	var c := app.session.client
	var hud := app.hud
	hud.online = true
	hud.settings.show_fps = true
	_look(Vector3(-20, 0.01, 17), Vector3(-2, 1.2, 14))
	for id: int in server.players:
		var p: GameServer.Player = server.players[id]
		p.score.kills = id * 2 % 17
		p.score.deaths = id * 3 % 11
		if p.is_bot():
			p.state.pos = Vector3(-14 + id, 0.01, 11 + id)
	await _steps(10)
	await _shot("hud_partenza" + suffix)
	server.players[1].protection = 0
	server.players[1].hp = 22
	server.players[1].state.used = 25
	for k: Array in [[8, 7, 0, false], [1, 6, 2, true], [0, 5, 0, false], [4, 1, 1, false]]:
		var kill := Protocol.Kill.new()
		kill.killer = k[0]
		kill.victim = k[1]
		kill.weapon = k[2]
		kill.head = k[3]
		c.killed.emit(kill)
	await _steps(6)
	var here := c.state.pos
	for i in 3:
		var d := Protocol.Damage.new()
		d.attacker = i + 2
		d.from = here + Vector3([10, -10, 3][i], 1, [0, 0, 12][i])
		c.damaged.emit(d)
	for kind: Array in [["corpo", false, false], ["testa", true, false], ["uccisione", true, true]]:
		var h := Protocol.Hit.new()
		h.head = kind[1]
		h.kill = kind[2]
		c.hit_confirmed.emit(h)
		hud.aim.mark_left = 5.0
		await _shot("hud_colpo_%s%s" % [kind[0], suffix], 3)
	hud.aim.clear()
	app.player_input._set_action("scores", true)
	await _shot("hud_classifica" + suffix, 3)
	app.player_input._set_action("scores", false)
	server.players[1].hp = 100
	app.player_input._want_weapon(1)
	await _steps(40)
	await _shot("hud_pompa" + suffix, 3)
	server.players[1].state.used = 3 << 8
	c.state.used = 3 << 8
	app.player_input._set_action("reload", true)
	await _steps(80)
	await _shot("hud_ricarica" + suffix, 1)
	app.player_input._set_action("reload", false)
	app.player_input._want_weapon(2)
	await _steps(60)
	await _shot("hud_precisione" + suffix, 3)
	app.player_input._set_action("aim", true)
	await _steps(60)
	await _shot("hud_reticolo" + suffix, 3)
	app.player_input._set_action("aim", false)
	var hit := Protocol.Hit.new()
	hit.weapon = 2
	server._die(server.players[1], server.players[6], hit)
	await _steps(20)
	await _shot("hud_morte" + suffix, 3)
	server.players[8].score.kills = server.cfg.kills_to_win
	await _steps(6)
	await _shot("hud_fine" + suffix)
	hud.online = false
	app.stop_game()


func _steps(n: int) -> void:
	for i in n:
		await physics_frame
