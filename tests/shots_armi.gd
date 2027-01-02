extends SceneTree
## Schermate di armi, sagome ed effetti, per il controllo a occhio:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 -s tests/shots_armi.gd -- /tmp/shots_armi [gruppo...]
## Gruppi: modelli, fucile (d'assalto, da vicino e in mano agli altri), prima, sagome, manovre, morte,
## effetti, partita. Senza gruppi: tutti.
## Altre parole, in qualunque posto: `assalto` limita "prima" al fucile d'assalto, `vecchio` usa quello
## vecchio, `grande` disegna a 1920x1080, `ombra` mette chi guarda in ombra. Con --fixed-fps 60 prima
## di "--" si va più in fretta: si disegnano solo i fotogrammi salvati.

const OPTIONS := ["assalto", "vecchio", "grande", "ombra"]

var dir := "/tmp/shots_armi"
var options := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for word: String in OPTIONS:
		if word in args:
			options.append(word)
			args.remove_at(args.find(word))
	if "grande" in options:
		root.size = Vector2i(1920, 1080)
	WeaponModels.old_rifle = "vecchio" in options
	RenderingServer.render_loop_enabled = false
	if args.size() > 0:
		dir = args[0]
	DirAccess.make_dir_recursive_absolute(dir)
	for group: String in ["modelli", "fucile", "prima", "sagome", "manovre", "morte", "effetti", "partita"]:
		if (args.size() < 2 or group in args.slice(1)) and has_method("_" + group):
			await call("_" + group)
	quit()


func _shot(name: String, frames := 2) -> void:
	for i in frames:
		await process_frame
	for i in 2:
		RenderingServer.force_draw()
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	print("schermata ", name)


## Luce e fondo dell'arena, senza l'arena davanti.
func _studio() -> Node3D:
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(ArenaView.new())
	return stage


func _camera(stage: Node3D, from: Vector3, to: Vector3, fov := 30.0) -> void:
	var c := Camera3D.new()
	stage.add_child(c)
	c.near = 0.01
	c.fov = fov
	c.look_at_from_position(from, to)
	c.make_current()


func _modelli() -> void:
	var stage := _studio()
	var y := 1.95
	for key: String in WeaponModels.BUILDERS:
		var m := WeaponModels.model(key)
		for part: Mesh in [m.body, m.magazine, m.action]:
			if part != null:
				var mi := MeshInstance3D.new()
				mi.mesh = part
				WeaponModels.dress(mi, WeaponModels.materials())
				mi.position = Vector3(10, y, 6)
				mi.rotation.y = PI * 0.5
				stage.add_child(mi)
		var low := MeshInstance3D.new()
		low.mesh = m.whole
		WeaponModels.dress(low, WeaponModels.materials())
		low.position = Vector3(11.15, y, 6)
		low.rotation.y = PI * 0.5 + 0.6
		stage.add_child(low)
		y -= 0.27
	_camera(stage, Vector3(10.5, 1.55, 8.6), Vector3(10.5, 1.5, 6), 26)
	await _shot("modelli_destra")
	_camera(stage, Vector3(10.4, 2.2, 3.4), Vector3(10.4, 1.5, 6), 26)
	await _shot("modelli_sinistra")
	stage.queue_free()
	await process_frame


## Il fucile d'assalto tutto attorno, da fermo, poi in mano a un altro da vicino e a 10 metri.
func _fucile() -> void:
	var stage := _studio()
	var m := WeaponModels.model("assalto")
	var gun := Node3D.new()
	stage.add_child(gun)
	gun.position = Vector3(10.4, 1.5, 6)
	for part: Mesh in [m.body, m.magazine, m.action]:
		var mi := MeshInstance3D.new()
		mi.mesh = part
		WeaponModels.dress(mi, WeaponModels.materials())
		gun.add_child(mi)
	var mid := Vector3(0, 0.0, -0.14)
	for shot: Array in [["sinistra", Vector3(-1.5, 0.05, -0.14), mid, 32], ["destra", Vector3(1.5, 0.05, -0.14), mid, 32], ["tre_quarti", Vector3(-0.45, 0.35, 0.45), Vector3(0, 0.01, -0.10), 45],
			["fronte", Vector3(0.5, 0.2, -0.95), Vector3(0, 0.0, -0.16), 40], ["finestra", Vector3(0.28, 0.14, 0.05), Vector3(0, 0.04, -0.06), 40], ["retro", Vector3(-0.16, 0.20, 0.34), Vector3(0, 0.05, 0.0), 45],
			["sotto", Vector3(-0.35, -0.5, 0.25), Vector3(0, -0.02, -0.12), 42]]:
		_camera(stage, gun.position + shot[1], gun.position + shot[2], shot[3])
		await _shot("fucile_" + shot[0])
	gun.queue_free()
	var a := RemoteAvatar.new(2)
	stage.add_child(a)
	var v := _view(PlayerState.Mode.GROUND, 0.0, {"yaw": PI * 0.72, "pos": Vector3(11, 0, 4)})
	for i in 40:
		a.apply(v, 0.03)
	_camera(stage, Vector3(10.2, 1.6, 5.9), Vector3(11.1, 1.35, 4.1), 40)
	await _shot("fucile_altrui_vicino")
	_camera(stage, Vector3(7.5, 1.6, 13.4), Vector3(11, 1.1, 4), 58.7)
	await _shot("fucile_altrui_10m")
	stage.queue_free()
	await process_frame


func _view(mode: int, speed := 0.0, extra := {}) -> Protocol.RemoteView:
	var v := Protocol.RemoteView.new()
	v.mode = mode as PlayerState.Mode
	v.vel = Vector3(0, 0, -speed)
	for key: String in extra:
		v.set(key, extra[key])
	return v


func _poses() -> Array:
	var M := PlayerState.Mode
	return [_view(M.GROUND), _view(M.GROUND, 0.0, {"aiming": true}), _view(M.GROUND, 5.0), _view(M.GROUND, 7.5), _view(M.GROUND, 0.0, {"crouched": true}), _view(M.GROUND, 2.5, {"crouched": true}),
			_view(M.SLIDE, 9.0, {"crouched": true}), _view(M.AIR, 6.0), _view(M.AIR, 6.0, {"jet_on": true}), _view(M.WALL, 8.0, {"wall_side": 1}), _view(M.GROUND, 0.0, {"protected": true}), _view(M.GROUND, 0.0, {"reloading": true})]


## Ogni posa vista di fronte, di fianco e da dietro; un'arma diversa per colonna.
func _sagome() -> void:
	var stage := _studio()
	var poses := _poses()
	for facing: Array in [["fianco", PI * 0.5], ["davanti", PI - 0.5], ["dietro", 0.6]]:
		for half in 2:
			var list := []
			for i in 6:
				var a := RemoteAvatar.new(i + 1 + half * 2)
				stage.add_child(a)
				var v: Protocol.RemoteView = poses[i + half * 6]
				v.weapon = i % 3
				v.yaw = facing[1]
				var flat := v.vel.length()
				v.vel = Vector3(0, 0, -flat).rotated(Vector3.UP, v.yaw)
				v.pos = Vector3(8.5 + i * 1.25, 0.35 if v.mode in [PlayerState.Mode.AIR, PlayerState.Mode.WALL] else 0.0, 4)
				list.append([a, v])
			_camera(stage, Vector3(11.6, 1.5, 9.6), Vector3(11.6, 0.95, 4), 40)
			for f in 33:
				for p: Array in list:
					p[0].apply(p[1], 0.03)
				await process_frame
			await _shot("sagome_%s_%d" % [facing[0], half + 1], 1)
			for p: Array in list:
				p[0].queue_free()
	stage.queue_free()
	await process_frame


## Scavalcare e arrampicarsi: la sagoma a tre momenti della manovra, poi la vista di chi la fa.
func _manovre() -> void:
	var climbs := {"cassa": [Vector3(5.2, 0.01, 4.5), Vector3.RIGHT], "muretto": [Vector3(-10.2, 0.01, 5), Vector3.RIGHT]}
	for name: String in climbs:
		var stage := _studio()
		var rig := SimRig.arena(climbs[name][0])
		rig.face(climbs[name][1])
		rig.run(12, SimRig.FWD, SimRig.S)
		rig.until(func() -> bool: return rig.s.climb != PlayerState.Climb.NONE, 60, SimRig.FWD, SimRig.S | SimRig.J)
		var length := rig.s.climb_ticks
		var a := RemoteAvatar.new(2)
		stage.add_child(a)
		a.ledge = ClimbSim.ledge(rig.s)
		var from: Vector3 = rig.s.pos + Vector3(0.3, 1.1, 0)
		_camera(stage, from + Vector3(1.9, 0.7, -3.4 if name == "muretto" else 3.4), from + Vector3(0.3, 0.35, 0), 46)
		while rig.s.climb != PlayerState.Climb.NONE:
			a.apply(_of(rig.s), 1.0 / 60.0)
			if (length - rig.s.climb_ticks) % 6 == 5:
				await _shot("manovre_sagoma_%s_%02d" % [name, length - rig.s.climb_ticks], 1)
			rig.step(SimRig.FWD, SimRig.S)
		stage.queue_free()
		await process_frame
	var app := await _start_app()
	for name: String in climbs:
		await _place(app, climbs[name][0], climbs[name][0] + climbs[name][1] * 5.0 + Vector3(0, 1.3, 0))
		app.set_physics_process(false)
		app.view.set_process(false)
		var c := app.session.client
		c.state.respawn(climbs[name][0])
		app.player_input.yaw = -PI * 0.5
		app.player_input.pitch = -0.1
		var n := 0
		var i := 0
		while i < 70 and n < 45:
			i += 1
			var close := c.state.pos.distance_to(climbs[name][0]) > (0.9 if name == "cassa" else 0.6)
			c.sim.step(c.state, PlayerCmd.make(SimRig.FWD, app.player_input.yaw, app.player_input.pitch, SimRig.J if close else 0))
			c.previous_pos = c.state.pos
			await _hold(app, "", 1, 1.0 / 60.0)
			if c.state.climb != PlayerState.Climb.NONE or n > 0:
				if n % 5 == 1:
					await _shot("manovre_vista_%s_%02d" % [name, n], 1)
				n += 1
		app.view.set_process(true)
		app.set_physics_process(true)
	app.stop_game()
	app.queue_free()
	await process_frame


func _of(s: PlayerState) -> Protocol.RemoteView:
	return _view(s.mode, 0.0, {"climb": s.climb, "pos": s.pos, "vel": s.vel, "yaw": -PI * 0.5, "crouched": s.crouched})


## Caduta di uno stesso giocatore a istanti diversi.
func _morte() -> void:
	var stage := _studio()
	var list := []
	for i in 6:
		var a := RemoteAvatar.new(3)
		stage.add_child(a)
		var v := _view(PlayerState.Mode.GROUND, 4.0, {"weapon": i % 3, "yaw": PI * 0.5})
		v.vel = v.vel.rotated(Vector3.UP, v.yaw)
		v.pos = Vector3(8.0 + i * 1.4, 0, 4)
		for f in 20:
			a.apply(v, 0.03)
		v.dead = true
		for f in 1 + i * 9:
			a.apply(v, 1.0 / 60.0)
		list.append(a)
	_camera(stage, Vector3(11.6, 1.5, 9.6), Vector3(11.6, 0.8, 4), 42)
	await _shot("morte")
	stage.queue_free()
	await process_frame


## L'applicazione vera, ferma: ogni istante della simulazione si imposta a mano.
func _start_app(bots := 0) -> App:
	var app: App = load("res://client/main.tscn").instantiate()
	app.settings.path = "user://impostazioni_schermate.json"
	root.add_child(app)
	app.choose_rifle(not "vecchio" in options)
	app._begin(Session.solo(bots, BotBrain.Difficulty.NORMAL, 5))
	while app.view == null:
		await physics_frame
	for i in 5:
		await physics_frame
	return app


func _place(app: App, at: Vector3, to: Vector3) -> void:
	var s: PlayerState = app.session.server.players[app.session.client.id].state
	s.respawn(at)
	var d := to - (at + Vector3(0, 1.65, 0))
	app.player_input.yaw = atan2(-d.x, -d.z)
	app.player_input.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	for i in 30:
		await physics_frame


## Un posto a terra dove il sole non arriva né ai piedi né agli occhi.
func _shade(app: App) -> Vector3:
	var sun: Vector3 = app.view.find_children("*", "DirectionalLight3D", true, false)[0].global_basis.z
	for z in range(-14, 15):
		for x in range(-18, 19):
			var at := Vector3(x, 0.01, z)
			var hidden := func(h: float) -> bool: return not app.session.client.sim.world.ray(at + Vector3(0, h, 0), at + Vector3(0, h, 0) + sun * 40.0).is_empty()
			if hidden.call(0.3) and hidden.call(1.9) and app.session.client.sim.world.ray(at + Vector3(0, 1, 0), at + Vector3(-5, 1, 0)).is_empty():
				return at
	return Vector3(6, 0.01, 4)


func _prima() -> void:
	var app := await _start_app()
	if "ombra" in options:
		var at := _shade(app)
		await _place(app, at, at + Vector3(-10, 1.2, 1))
	else:
		await _place(app, Vector3(6, 0.01, 4), Vector3(-10, 1.2, 1))
	app.set_physics_process(false)
	app.view.set_process(false)
	var s := app.session.client.state
	app.session.client.vitals.protection = 0
	for i in 1 if "assalto" in options else 4:
		if i == 3:
			var row: Dictionary = WeaponDef.ROWS[0].duplicate()
			row.model = "sconosciuto"
			app.session.client.cfg.weapons.append(WeaponDef.from_row(row))
		var w := app.session.client.cfg.weapons[i]
		var name: String = ["assalto", "pompa", "precisione", "predefinita"][i]
		s.weapon = i
		s.draw = 0
		s.aim = 0
		s.reload = 0
		await _hold(app, "prima_%s_riposo" % name)
		s.aim = w.aim_ticks
		await _hold(app, "prima_%s_mira" % name)
		s.aim = 0
		for p: float in [0.10, 0.36, 0.60, 0.80]:
			s.reload = int(w.reload_ticks * (1.0 - p))
			await _hold(app, "prima_%s_ricarica_%d" % [name, int(p * 100)])
		s.reload = 0
		s.sprinting = true
		s.vel = Vector3(0, 0, -7.5)
		await _hold(app, "prima_%s_sprint" % name)
		s.sprinting = false
		s.vel = Vector3.ZERO
		s.cool = int(w.interval_ticks * 0.5) << i * 8
		await _hold(app, "prima_%s_azione" % name)
		s.cool = 0
		await _hold(app, "", 5)
		var shot := Shot.new()
		shot.player = s.id
		shot.weapon = i
		shot.origin = s.eyes(app.session.client.cfg)
		shot.yaw = app.player_input.yaw
		shot.pitch = app.player_input.pitch
		shot.spread = 1.0
		app.view._on_fired(shot)
		await _hold(app, "prima_%s_sparo" % name, 1, 0.012)
		await _hold(app, "", 30)
	# Contro una parete: l'arma non deve attraversarla.
	app.view.set_process(true)
	app.set_physics_process(true)
	s.weapon = 0
	await _place(app, Vector3(0, 0.01, -5.55 - 0.5 + 0.6), Vector3(0, 1.6, -4.0))
	await _shot("prima_contro_parete", 10)
	app.stop_game()
	app.queue_free()
	await process_frame


func _hold(app: App, name: String, frames := 40, delta := 0.02) -> void:
	for f in frames:
		app.session.client._clock += 1
		app.view.weapon.advance_aim(app.session.client, 1.0)
		app.view._update_camera(delta, 1.0)
		app.view.weapon.update(delta, app.session.client, Vector2(app.player_input.yaw, app.player_input.pitch), app.view.camera, true)
		app.view.effects.update(delta, app.view.camera.global_transform)
	if name != "":
		await _shot(name, 1)


## Bersagli comandati dalla prova: stanno in posa o sparano.
class Puppet:
	extends BotBrain
	var buttons := 0
	var move := Vector2.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var weapon := 0

	func think(_view: BotView) -> PlayerCmd:
		return PlayerCmd.make(move, yaw, pitch, buttons, weapon)


func _with_puppets(count: int, puppets: Array[Puppet]) -> App:
	var app: App = load("res://client/main.tscn").instantiate()
	app.settings.path = "user://impostazioni_schermate.json"
	root.add_child(app)
	app.choose_rifle(not "vecchio" in options)
	var session := Session.solo(count, BotBrain.Difficulty.NORMAL, 5)
	session.server.brain_factory = func(_d: int, _s: int) -> BotBrain:
		puppets.append(Puppet.new())
		return puppets[-1]
	app._begin(session)
	while app.view == null or not SoundSynth.ready():
		await physics_frame
	return app


## Raffica su una parete e su un giocatore, da vicino.
func _effetti() -> void:
	var puppets: Array[Puppet] = []
	var app := await _with_puppets(1, puppets)
	var server := app.session.server
	var other: PlayerState = server.players[server.players.keys().max()].state
	other.respawn(Vector3(-1.2, 0.01, -8.2))
	puppets[0].yaw = PI * 0.4
	await _place(app, Vector3(3.0, 0.01, -5.6), Vector3(-0.6, 1.7, -9.0))
	for i in 130:
		await physics_frame
	for w in 3:
		for i in 45:
			app.session.client.state.used = 0
			app.player_input.yaw += 0.004
			app.view._on_fired(_aimed(app, w)) if i % 9 == 0 or w == 0 and i % 5 == 0 else null
			await physics_frame
		await _shot("effetti_parete_%d" % w, 1)
	var d := other.pos + Vector3(0, 1.1, 0) - app.view.camera.position
	app.player_input.yaw = atan2(-d.x, -d.z)
	app.player_input.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await physics_frame
	await physics_frame
	app.view._on_fired(_aimed(app, 0))
	await _shot("effetti_giocatore", 1)
	app.stop_game()
	app.queue_free()
	await process_frame


## Tempo di un fotogramma di GameView, senza il disegno.
func _cost(view: GameView) -> float:
	var t := Time.get_ticks_usec()
	for i in 20:
		view._process(0.0001)
	return (Time.get_ticks_usec() - t) / 20000.0


func _aimed(app: App, w: int) -> Shot:
	var c := app.session.client
	var shot := Shot.new()
	shot.player = c.id
	shot.weapon = w
	shot.number = randi() & 0xFFFF
	shot.origin = c.state.eyes(c.cfg)
	shot.yaw = app.player_input.yaw
	shot.pitch = app.player_input.pitch
	shot.spread = 2.5
	return shot


## Scontro con sette avversari che sparano, si muovono, muoiono.
func _partita() -> void:
	var puppets: Array[Puppet] = []
	var app := await _with_puppets(7, puppets)
	var server := app.session.server
	for i in 60:
		await physics_frame
	var ids := server.players.keys()
	ids.sort()
	await _place(app, Vector3(17, 0.01, 7), Vector3(9, 1.2, 0))
	for i in 7:
		var s: PlayerState = server.players[ids[i + 1]].state
		s.respawn(Vector3(8.5 + (i % 4) * 1.9, 0.01, -3.0 + (i / 4) * 3.4 + (i % 2)))
		puppets[i].weapon = i % 3 + 1
		puppets[i].buttons = PlayerCmd.FIRE
		puppets[i].yaw = [-2.3, 1.2, 0.4, 2.0, -1.0, 2.8, 0.0][i]
		puppets[i].move = Vector2(0, [0, 1, 0, 0, 1, 0, 0][i])
	for i in 7:
		for f in 16:
			puppets[i % 7].buttons ^= PlayerCmd.FIRE
			await physics_frame
		await _shot("partita_%d" % i, 1)
		print("  chiamate di disegno %d, triangoli %d, oggetti %d; fotogramma del processore %.2f ms" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), _cost(app.view)])
	app.stop_game()
	app.queue_free()
	await process_frame
