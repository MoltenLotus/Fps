extends SceneTree
## Schermate per il controllo visivo:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 -s tests/shots.gd -- /tmp/shots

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
	await _shot("menu")
	app.menu.show_host()
	await _shot("ospita")
	app.menu.show_join()
	app.menu._ip.text = "300.1.2"
	app.menu._try_join()
	await _shot("entra_errore")
	app.menu.show_settings(app.menu.show_main)
	await _shot("impostazioni")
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
	quit()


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
