extends SceneTree
## R50: tempo per fotogramma con il fucile d'assalto vecchio e nuovo, a blocchi alternati. Senza scheda
## grafica vale solo il confronto tra i due, non i valori. A macchina scarica, circa un minuto e mezzo:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy -s tests/misura_fucile.gd
## Dopo "--" si possono dare i fotogrammi per fucile (200) e l'altezza della finestra (540).

const BLOCK := 10 ## Fotogrammi di fila con lo stesso fucile.
const WARM := 12

var _bad := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var frames := maxi(int(args[0]), BLOCK * 4) if args.size() > 0 else 200
	var height := int(args[1]) if args.size() > 1 else 540
	root.size = Vector2i(height * 16 / 9, height)
	RenderingServer.render_loop_enabled = false # Si disegna solo con force_draw(), e si misura quello.
	for scene: String in ["riposo", "mira", "sette avversari"]:
		await _measure(scene, frames)
	quit(1 if _bad else 0)


func _measure(scene: String, frames: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(ArenaView.new())
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.near = 0.05
	cam.far = 200.0
	cam.fov = GameView.vertical_fov()
	cam.look_at_from_position(Vector3(6, 1.66, 4), Vector3(-10, 1.2, 1))
	cam.make_current()
	var cfg := GameConfig.new()
	var gun := ViewWeapon.new()
	cam.add_child(gun)
	gun.show_weapon(0, cfg)
	var m := gun.model
	gun._gun.transform = Transform3D(Basis.IDENTITY, Vector3(-m.sight.x, -m.sight.y, -m.eye - m.sight.z)) if scene == "mira" \
			else Transform3D(Basis.from_euler(Vector3(0.012, 0.030, 0)), ViewWeapon.HIP.assalto)
	gun._place_arms([Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, m.support)])
	gun._left.position = m.support
	var others: Array[RemoteAvatar] = []
	if scene == "sette avversari":
		for i in 7:
			var a := RemoteAvatar.new(i + 1)
			stage.add_child(a)
			var v := Protocol.RemoteView.new()
			v.pos = Vector3(3.2 - (i / 4) * 2.0, 0, 1.6 + (i % 4) * 1.1)
			v.yaw = PI * 0.3 * i
			for k in 30:
				a.apply(v, 0.03)
			others.append(a)
	await process_frame
	var times := {true: [PackedFloat64Array(), PackedFloat64Array()], false: [PackedFloat64Array(), PackedFloat64Array()]}
	for i in frames / BLOCK * 2:
		var new_rifle := i % 2 == 1
		WeaponModels.old_rifle = not new_rifle
		gun.refresh_model(cfg)
		for a in others:
			a.refresh_model()
		for k in (WARM if i < 2 else 2) + BLOCK:
			var t := Time.get_ticks_usec()
			RenderingServer.force_draw()
			RenderingServer.force_sync()
			if k >= (WARM if i < 2 else 2): # I primi dopo ogni cambio non contano.
				times[new_rifle][i / 2 % 2].append((Time.get_ticks_usec() - t) / 1000.0)
	var old := _median(times[false][0] + times[false][1])
	var new := _median(times[true][0] + times[true][1])
	var itself := absf(_median(times[false][0]) / _median(times[false][1]) - 1.0) * 100.0
	print("%s: vecchio %.2f ms, nuovo %.2f ms (%+.1f%%); vecchio contro sé stesso %.1f%%%s" % [scene, old, new, (new / old - 1.0) * 100.0, itself,
			"" if itself <= 5.0 else "  MISURA NON VALIDA, ripetere"])
	_bad = _bad or itself > 5.0 or new > old * 1.15
	stage.queue_free()
	await process_frame


static func _median(values: PackedFloat64Array) -> float:
	values.sort()
	return values[values.size() / 2]
