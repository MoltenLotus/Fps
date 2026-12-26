extends TestSuite
## R21 (pose e zone), R23 (morte e protezione visibili), R25 (risposta immediata), R32: armi,
## telecamera ed effetti, che non devono mai cambiare la simulazione.

const M := PlayerState.Mode
const POSES := {
	"fermo": [M.GROUND, 0.0, {}], "mira": [M.GROUND, 0.0, {"aiming": true}], "passo": [M.GROUND, 5.0, {}], "sprint": [M.GROUND, 7.5, {}],
	"abbassato": [M.GROUND, 0.0, {"crouched": true}], "abbassato in moto": [M.GROUND, 2.5, {"crouched": true}], "scivolata": [M.SLIDE, 9.0, {"crouched": true}],
	"scivolata in piedi": [M.SLIDE, 6.0, {}], "aria": [M.AIR, 7.0, {}], "aria abbassato": [M.AIR, 7.0, {"crouched": true}], "jetpack": [M.AIR, 6.0, {"jet_on": true}],
	"muro a destra": [M.WALL, 8.0, {"wall_side": 1}], "muro a sinistra": [M.WALL, 8.0, {"wall_side": -1}], "ricarica": [M.GROUND, 5.0, {"reloading": true}],
	"cambio": [M.GROUND, 5.0, {"switching": true}], "protetto": [M.GROUND, 0.0, {"protected": true}],
}


func _view(pose: Array, course := 0.0, yaw := 0.0, pitch := 0.0, weapon := 0) -> Protocol.RemoteView:
	var v := Protocol.RemoteView.new()
	v.mode = pose[0]
	v.vel = Vector3(0, 0, -pose[1]).rotated(Vector3.UP, yaw + course)
	v.yaw = yaw
	v.pitch = pitch
	v.weapon = weapon
	v.pos = Vector3(3, 1, -2)
	for key: String in pose[2]:
		v.set(key, pose[2][key])
	return v


func _avatar() -> RemoteAvatar:
	var a := RemoteAvatar.new(2)
	tree.root.add_child(a)
	return a


## In ogni posa, con ogni arma, in ogni direzione di marcia e di sguardo.
func test_r21_testa_nella_zona() -> void:
	var a := _avatar()
	var worst := 0.0
	for name: String in POSES:
		for course: float in [0.0, PI * 0.5, PI, -PI * 0.75]:
			for pitch: float in [-1.5, 0.0, 1.5]:
				var v := _view(POSES[name], course, 0.8, pitch, int(absf(course) + pitch + 2) % 3)
				a._pose.clear()
				for i in 70:
					a.apply(v, 1.0 / 60.0)
					var d := a.head_center().distance_to(v.pos + HitZones.head(v.low(), a.cfg))
					worst = maxf(worst, d)
					if not check(d <= 0.10, "%s, verso %.1f, sguardo %.1f: testa a %.3f m dalla zona" % [name, course, pitch, d]):
						break
	note("distanza massima tra testa disegnata e zona: %.3f m" % worst)
	a.queue_free()


## Partita vera: movimento misto visto da un altro client. Solo nei primi 0,1 s dopo essersi
## abbassati o rialzati la testa disegnata è ancora in viaggio.
func test_r21_testa_in_movimento() -> void:
	var lan := Lan.new()
	var a := lan.join(60.0, 5.0, 0.01)
	var b := lan.join(60.0, 5.0, 0.01)
	var d := MixedDriver.new(8)
	var avatar := _avatar()
	var was := false
	var since := 100
	var worst := 0.0
	var seen := {}
	lan.run(3000, func(k: int, c: GameClient) -> PlayerCmd: return d.next(c.state) if k == 1 and c.ready else PlayerCmd.new(), func() -> void:
		for id: int in a.remote_ids():
			var v := a.remote_view(id, a.render_tick())
			avatar.apply(v, 1.0 / 60.0)
			since = 0 if v.low() != was else since + 1
			was = v.low()
			seen[v.mode] = true
			if since > 6:
				worst = maxf(worst, avatar.head_center().distance_to(v.pos + HitZones.head(v.low(), a.cfg))))
	check(seen.size() == 4 and b.ready, "stati visti: %s" % [seen.keys()])
	check(worst <= 0.10, "testa a %.3f m dalla zona" % worst)
	avatar.queue_free()
	lan.close()


func test_r32_arma_verso_lo_sguardo() -> void:
	var a := _avatar()
	for name: String in POSES:
		if name in ["ricarica", "cambio"]:
			continue
		for w in 3:
			for pitch: float in [-1.2, 0.0, 0.9]:
				var v := _view(POSES[name], 0.4, -1.1, pitch, w)
				for i in 30:
					a.apply(v, 1.0 / 60.0)
				var look := Basis.from_euler(Vector3(pitch, v.yaw, 0)) * Vector3.FORWARD
				var dir := -a._weapon.global_basis.z.normalized()
				check(rad_to_deg(dir.angle_to(look)) < 2.0, "%s, arma %d: %.1f° dallo sguardo" % [name, w, rad_to_deg(dir.angle_to(look))])
				check(a.muzzle().distance_to(a.head_center()) > 0.35, "bocca davanti al viso")
				# La mano destra sta sull'impugnatura.
				var hand: Vector3 = a.global_transform * a._bones[BodyModel.HAND_R].origin
				check(hand.distance_to(a._weapon.global_position) < 0.16, "%s, arma %d: mano destra a %.2f m dall'impugnatura" % [name, w, hand.distance_to(a._weapon.global_position)])
	a.queue_free()


func test_corpo_adulto() -> void:
	var box := BodyModel.mesh().get_aabb()
	between(box.end.y, 1.70, 1.85, "altezza in piedi")
	between(box.position.y, -0.01, 0.01, "suole a terra")
	between(box.size.y / 0.27, 6.0, 8.0, "testa con elmetto contro altezza")
	var tris := 0
	for i in BodyModel.mesh().get_surface_count():
		tris += BodyModel.mesh().surface_get_array_index_len(i) / 3
	check(tris < 10000, "corpo leggero: %d triangoli" % tris)
	for key: String in WeaponModels.BUILDERS:
		var n := 0
		for i in WeaponModels.model(key).whole.get_surface_count():
			n += WeaponModels.model(key).whole.surface_get_array_index_len(i) / 3
		check(n < 5000, "%s nelle mani altrui: %d triangoli" % [key, n])


func test_r23_morte_e_protezione_visibili() -> void:
	var a := _avatar()
	var v := _view(POSES.passo)
	for i in 20:
		a.apply(v, 1.0 / 60.0)
	check(a._body.material_overlay == null, "senza protezione nessun alone")
	v.protected = true
	a.apply(v, 1.0 / 60.0)
	check(a._body.material_overlay != null and a._weapon.material_overlay != null, "protezione visibile su corpo e arma")
	v.protected = false
	v.dead = true
	a.floor_y = 0.0
	var alphas := []
	for i in 59:
		a.apply(v, 1.0 / 60.0)
		check(a.visible, "ancora visibile dopo %d passi" % (i + 1))
		alphas.append(a._materials[0].albedo_color.a)
	check(alphas[20] == 1.0 and alphas[58] < 0.05, "prima cade, poi svanisce (%.2f)" % alphas[58])
	check(a.position.y < 0.05, "chi muore in volo cade a terra")
	var head := a._skeleton.global_transform * a._skeleton.get_bone_pose(BodyModel.HEAD).origin
	check(head.y - a.position.y < 0.6, "a terra: testa a %.2f m" % (head.y - a.position.y))
	for i in 3:
		a.apply(v, 1.0 / 60.0)
	check(not a.visible, "scomparso dopo 1 s")
	v.dead = false
	v.teleports = 1
	a.apply(v, 1.0 / 60.0)
	check(a.visible and a._materials[0].albedo_color.a == 1.0 and a.head_center().distance_to(v.pos + Vector3(0, 1.62, 0)) < 0.1, "ricomparso intero e in piedi")
	a.queue_free()


# --- Prima persona ---

## Partita ferma: stato imposto e fotogrammi avanzati a mano.
func _still() -> AppRig:
	var r := AppRig.new(tree)
	await r.solo()
	r.app.set_physics_process(false)
	r.app.view.set_process(false)
	r.app.player_input.yaw = 0.7
	r.app.player_input.pitch = -0.3
	r.state().mode = M.GROUND
	r.state().vel = Vector3.ZERO
	return r


func _frames(r: AppRig, n: int, delta := 1.0 / 60.0) -> void:
	var v := r.app.view
	var c := r.app.session.client
	for i in n:
		c._clock += 1
		v.weapon.advance_aim(c, 1.0)
		v._update_camera(delta, 1.0)
		v.weapon.update(delta, c, Vector2(r.app.player_input.yaw, r.app.player_input.pitch), v.camera, true)


## Quarta arma senza modello né suoni: basta la riga di dati.
func _add_fourth(cfg: GameConfig) -> void:
	var row: Dictionary = WeaponDef.ROWS[0].duplicate()
	row.name = "Quarta"
	row.model = "mai vista"
	row.sound = ""
	cfg.weapons.append(WeaponDef.from_row(row))


func test_r32_mira_al_centro() -> void:
	var r := await _still()
	var c := r.app.session.client
	var s := c.state
	_add_fourth(c.cfg)
	for w in 4:
		s.weapon = w
		for case: Array in [[M.GROUND, 0.0, false, false], [M.GROUND, 7.5, true, false], [M.GROUND, 2.5, false, true], [M.SLIDE, 9.0, false, true], [M.AIR, 7.0, false, false], [M.WALL, 8.0, false, false]]:
			s.mode = case[0]
			s.vel = Vector3(0, -3.0 if case[0] == M.AIR else 0.0, -case[1])
			s.sprinting = case[2]
			s.crouched = case[3]
			s.wall_n = Vector3.RIGHT
			s.aim = 0
			_frames(r, 20)
			var gun: Node3D = r.app.view.weapon._gun
			check(gun.position.x > 0.05 and gun.position.y < -0.05, "a riposo l'arma sta in basso a destra")
			s.aim = c.cfg.weapons[w].aim_ticks
			for i in 40:
				r.app.player_input.yaw += 0.03
				r.app.player_input.pitch = 0.4 * sin(i * 0.3)
				_frames(r, 1)
			var at: Vector3 = gun.transform * r.app.view.weapon.model.sight
			check(Vector2(at.x, at.y).length() < 0.0005 and at.z < 0.0, "arma %d, caso %s: linea di mira a %s dal centro" % [w, case, at])
			check(rad_to_deg((-gun.transform.basis.z).angle_to(Vector3.FORWARD)) < 0.05, "arma %d: canna parallela allo sguardo" % w)
	await r.close()


## Il centro dello schermo è dove va il colpo, anche con rinculo, muro e oscillazione.
func test_r32_centro_dello_schermo_e_colpo() -> void:
	var r := await _still()
	var c := r.app.session.client
	var s := c.state
	for case: Array in [[M.GROUND, Vector2.ZERO], [M.GROUND, Vector2(0.4, 3.1)], [M.WALL, Vector2(-0.3, 2.0)], [M.GROUND, Vector2(0, 4.0)]]:
		s.mode = case[0]
		s.sprinting = case[0] == M.GROUND
		s.vel = Vector3(0, 0, -7.5)
		s.wall_n = Vector3.RIGHT
		for pitch: float in [-0.3, 1.52]:
			r.app.player_input.pitch = pitch
			for i in 30:
				s.recoil = case[1]
				_frames(r, 1)
			s.used = 0
			s.cool = 0
			var shot := WeaponSim.new(c.cfg)._fire(s, PlayerCmd.make(Vector2.ZERO, r.app.player_input.yaw, r.app.player_input.pitch, 0), c.cfg.weapons[0])
			shot.spread = 0.0
			var cam := r.app.view.camera
			var off := rad_to_deg((-cam.global_basis.z).angle_to(shot.direction(0)))
			check(off < 0.02, "rinculo %s: centro dello schermo a %.3f° dal colpo" % [case[1], off])
			check(cam.position.distance_to(shot.origin) < 0.015, "occhio a %.3f m dall'origine del colpo" % cam.position.distance_to(shot.origin))
	await r.close()


func test_r18_zoom() -> void:
	var r := await _still()
	var c := r.app.session.client
	var cam := r.app.view.camera
	for w in 3:
		c.state.weapon = w
		c.state.aim = 0
		_frames(r, 3)
		near(cam.fov, GameView.vertical_fov(), 1e-4, "campo normale")
		c.state.aim = c.cfg.weapons[w].aim_ticks
		_frames(r, 3)
		near(tan(deg_to_rad(GameView.vertical_fov() * 0.5)) / tan(deg_to_rad(cam.fov * 0.5)), c.cfg.weapons[w].zoom, 0.001, "zoom dell'arma %d" % w)
	near(rad_to_deg(2.0 * atan(tan(deg_to_rad(cam.fov * 0.5)) * 16.0 / 9.0)), 33.2, 0.3, "campo orizzontale del fucile di precisione")
	check(r.app.view.weapon.scoped and not r.app.view.weapon._gun.visible, "nel cannocchiale l'arma non copre la vista")
	await r.close()


## L'arma si disegna con profondità ridotta: nessuna parete può tagliarla.
func test_r32_non_attraversa_le_pareti() -> void:
	var w := ViewWeapon.new()
	tree.root.add_child(w)
	w.show_weapon(0, GameConfig.new())
	var parts := 0
	for mi: MeshInstance3D in w._gun.find_children("*", "MeshInstance3D", true, false) + [w._arm_l, w._arm_r]:
		for i in mi.mesh.get_surface_count():
			var m: BaseMaterial3D = mi.get_active_material(i)
			check(m.use_z_clip_scale and m.z_clip_scale <= 0.15 and m.use_fov_override, "%s: regole della prima persona" % mi)
			parts += 1
	check(parts > 10, "parti controllate: %d" % parts)
	w.queue_free()


## Ricarica, cambio, sparo e mira muovono davvero l'arma e le sue parti.
func test_r32_animazioni() -> void:
	var r := await _still()
	var c := r.app.session.client
	var s := c.state
	var view := r.app.view.weapon
	for w in 3:
		var def := c.cfg.weapons[w]
		s.weapon = w
		_frames(r, 40)
		var base: Transform3D = view._gun.transform
		var cues := []
		var note_cue := func(k: String) -> void: cues.append(k)
		view.cue.connect(note_cue)
		var mag := 0.0
		var hand := 0.0
		var home: Vector3 = view._left.position
		for t in range(def.reload_ticks, -1, -1):
			s.reload = t
			_frames(r, 1)
			mag = maxf(mag, view._magazine.position.length())
			hand = maxf(hand, view._left.position.distance_to(home))
		check(hand > 0.15, "arma %d: la mano sinistra lavora alla ricarica" % w)
		check(mag > 0.2 if view.model.magazine != null else cues.count("cartuccia") == def.magazine, "arma %d: caricatore o cartucce (%s)" % [w, cues])
		check(cues.size() >= 3, "arma %d: rumori della ricarica %s" % [w, cues])
		_frames(r, 60)
		view.fire(def)
		check(view._flash_left > 0.0 and view._flash_left <= 0.05, "lampo al massimo 0,05 s")
		var kick := 0.0
		var back := 0.0
		for t in range(def.interval_ticks, -1, -1):
			s.cool = t << w * 8
			_frames(r, 1)
			kick = maxf(kick, view._gun.position.z - base.origin.z)
			back = maxf(back, view._action.position.z)
			if t == def.interval_ticks - 3:
				check(not view._flash.visible, "lampo spento dopo 3 passi")
		check(kick > 0.004, "arma %d: rinculo visibile (%.3f m)" % [w, kick])
		check(back > view.model.action_travel * 0.4, "arma %d: otturatore o pompa si muovono" % w)
		s.weapon = (w + 1) % 3
		s.draw = c.cfg.weapons[s.weapon].draw_ticks
		_frames(r, 1)
		check(cues[-1] == "cambio", "rumore del cambio")
		s.draw = int(s.draw * 0.62)
		_frames(r, 1)
		check(view.model.key == c.cfg.weapons[s.weapon].model and view._gun.position.y < -0.3, "la nuova sale dal basso")
		s.draw = 0
		view.cue.disconnect(note_cue)
	await r.close()


func test_r31_visuale_da_morti() -> void:
	var r := AppRig.new(tree)
	r.app._begin(Session.solo(1, BotBrain.Difficulty.NORMAL, 3))
	while r.app.view == null or r.app.view._avatars.is_empty():
		await tree.physics_frame
	await r.frames(5)
	var view := r.app.view
	var c := r.app.session.client
	r.app.set_physics_process(false)
	view.set_process(false)
	var bot: int = c.remote_ids()[0]
	var from := view.camera.position
	var k := Protocol.Kill.new()
	k.victim = c.id
	k.killer = bot
	c.killed.emit(k)
	c.state.dead = true
	for i in 90:
		view._update_camera(1.0 / 60.0, 1.0)
		view._update_avatars(1.0 / 60.0, 1.0)
	var to: Vector3 = c.remote_view(bot, c.render_tick(1.0)).pos + Vector3(0, 1.3, 0) - view.camera.position
	check(rad_to_deg((-view.camera.global_basis.z).angle_to(to)) < 2.0, "rivolta verso chi ha ucciso")
	check(view.camera.position.distance_to(from) < 0.1, "la visuale resta sul posto")
	view.weapon.update(1.0 / 60.0, c, Vector2.ZERO, view.camera, true)
	check(not view.weapon.visible, "da morti niente arma")
	await r.close()


# --- Effetti ---

func test_r32_limiti_degli_effetti() -> void:
	var e := Effects.new()
	tree.root.add_child(e)
	var nodes := e.get_child_count()
	check(Effects.MARKS == 32 and Effects.MARK_TIME == 5.0, "32 segni per 5 s")
	check(Effects.TRACER_TIME <= 0.1 and Effects.FLASH_TIME <= 0.05, "durate massime")
	for i in 400:
		e.wall(Vector3(i * 0.01, 1, 0), Vector3.BACK, i % 2 == 0)
		e.player(Vector3(0, 1, i * 0.01), Vector3.UP)
		e.tracer(Vector3.ZERO, Vector3(0, 0, -100.0 + i * 0.1), true)
		e.flash(Vector3.ONE, 0.3)
		if i % 50 == 0:
			e.update(1.0 / 60.0, Transform3D.IDENTITY)
	e.update(0.001, Transform3D.IDENTITY)
	check(e.marks.alive() == 32 and e.marks.mesh.visible_instance_count == 32, "segni: %d" % e.marks.alive())
	check(e.get_child_count() == nodes and e.find_children("*", "Light3D", true, false).is_empty(), "nessun nodo e nessuna luce in più")
	e.update(0.05, Transform3D.IDENTITY)
	check(e.flashes.alive() == 0, "lampi finiti dopo 0,05 s")
	e.update(0.05, Transform3D.IDENTITY)
	check(e.tracers.alive() == 0, "traccianti finiti dopo 0,1 s")
	for i in 47:
		e.update(0.1, Transform3D.IDENTITY)
	check(e.marks.alive() == 32, "segni ancora lì dopo 4,8 s")
	e.update(0.25, Transform3D.IDENTITY)
	check(e.marks.alive() == 0 and e.sparks.alive() == 0 and e.puffs.alive() == 0, "tutto finito dopo 5 s")
	e.queue_free()


func test_r32_impatti_diversi() -> void:
	var e := Effects.new()
	tree.root.add_child(e)
	e.wall(Vector3.ZERO, Vector3.UP)
	var warm := e.sparks.items[0].color
	check(e.marks.alive() == 1, "parete: resta un segno")
	e.clear()
	e.sparks.next = 0
	e.player(Vector3.ZERO, Vector3.UP)
	check(e.marks.alive() == 0 and e.flashes.alive() == 1, "giocatore: nessun segno, una scarica")
	check(warm.r > warm.b and e.sparks.items[0].color.b > e.sparks.items[0].color.r, "scintille calde sulla parete, azzurre sul giocatore")
	e.queue_free()


## Nello stesso passo del colpo partono tracciante, lampo e suono; di luci resta solo il sole.
func test_r25_risposta_immediata() -> void:
	SoundSynth.start()
	SoundSynth.finish()
	var r := AppRig.new(tree)
	await r.solo()
	r.app.set_physics_process(false)
	var c := r.app.session.client
	var view := r.app.view
	var played: int = view.audio.played.get("sparo_assalto", 0)
	var fired := [0]
	c.fired.connect(func(_s: Shot) -> void: fired[0] += 1)
	r.app.session.tick(PlayerCmd.make(Vector2.ZERO, 0.3, 0.0, PlayerCmd.FIRE))
	check(fired[0] == 1, "colpo nel passo stesso")
	check(view.effects.tracers.alive() == 1 and view.weapon._flash_left > 0.0 and view.weapon._since_shot == 0.0, "tracciante, lampo e rinculo")
	check(view.audio.played.get("sparo_assalto", 0) == played + 1, "suono dello sparo")
	check(view.find_children("*", "Light3D", true, false).size() == 1, "nessuna luce dinamica in più")
	await r.close()


## Quarta arma con modello e suoni predefiniti, in mano a sé stessi e agli altri.
func test_r18_quarta_arma() -> void:
	SoundSynth.start()
	SoundSynth.finish()
	var r := AppRig.new(tree)
	var session := Session.solo(1, BotBrain.Difficulty.NORMAL, 3)
	_add_fourth(session.server.cfg)
	r.app._begin(session)
	while r.app.view == null or r.app.view._avatars.is_empty():
		await tree.physics_frame
	var c := r.app.session.client
	check(c.cfg.weapons.size() == 4 and c.cfg.weapons[3].model == "mai vista", "arrivata dal server")
	r.app.set_physics_process(false)
	var other: int = c.remote_ids()[0]
	session.server.players[other].state.weapon = 3
	var used := []
	c.fired.connect(func(s: Shot) -> void: used.append(s.weapon))
	for i in 60:
		r.app.session.tick(PlayerCmd.make(Vector2.ZERO, 0, 0, PlayerCmd.FIRE if i > 40 else 0, 4 if i == 5 else 0))
		r.app.view._process(1.0 / 60.0)
	check(r.app.view.weapon.model == WeaponModels.model(WeaponModels.DEFAULT), "modello predefinito in prima persona")
	check(r.app.view._avatars[other].model == WeaponModels.model(WeaponModels.DEFAULT), "e in mano agli altri")
	check(used.size() >= 2 and used[0] == 3 and r.app.view.audio.played.get(SoundSynth.DEFAULT, 0) >= 2, "spara con il suono predefinito (%s)" % [used])
	await r.close()


## Le tre armi hanno sagome diverse: ingombro, bocca e parti mobili.
func test_r32_armi_distinguibili() -> void:
	var boxes := []
	for row in WeaponDef.ROWS:
		var m := WeaponModels.model(row.model)
		check(m.key == row.model, "modello proprio per %s" % row.name)
		var b := m.whole.get_aabb()
		between(b.size.z, 0.6, 1.3, "%s: lunghezza credibile" % row.name)
		between(b.size.x, 0.03, 0.12, "%s: larghezza credibile" % row.name)
		check(absf(m.muzzle.z - b.position.z) < 0.02, "%s: la bocca è in punta" % row.name)
		boxes.append(b)
	for i in 3:
		for j in i:
			check((boxes[i].size - boxes[j].size).length() > 0.08, "ingombri diversi tra %d e %d" % [i, j])
	check(WeaponModels.model("").key == WeaponModels.DEFAULT and WeaponModels.model("boh").key == WeaponModels.DEFAULT, "chiave vuota o sconosciuta")


## Stessi comandi con e senza disegno: simulazione, server e danni identici.
func test_r32_solo_disegno() -> void:
	SoundSynth.start()
	SoundSynth.finish()
	var runs := []
	for drawn: bool in [true, false]:
		var session := Session.solo(3, BotBrain.Difficulty.NORMAL, 77)
		var brains: Array[MixedDriver] = []
		session.server.brain_factory = func(_d: int, s: int) -> BotBrain:
			var b := Mixed.new()
			b.driver = MixedDriver.new(s & 0xFFFF)
			brains.append(b.driver)
			return b
		var input := PlayerInput.new()
		input.settings = Settings.new()
		var me := MixedDriver.new(5)
		var view: GameView = null
		var log_ := []
		for i in 1500:
			var cmd := me.next(session.client.state)
			cmd.buttons |= PlayerCmd.FIRE if i % 40 < 20 else 0
			cmd.weapon = i / 300 % 3 + 1 if i % 300 == 0 else 0
			input.yaw = cmd.yaw_rad()
			input.pitch = cmd.pitch_rad()
			session.tick(cmd)
			if drawn and view == null and session.client.ready:
				view = GameView.new()
				view.client = session.client
				view.player_input = input
				tree.root.add_child(view)
				view.set_process(false)
			if view != null:
				view._process(1.0 / 60.0)
				# L'istante mostrato segue i fotogrammi veri: qui si annulla per confrontare il resto.
				session.client.shown = NAN
			var row := [session.client.state.pos, session.client.state.shots, session.client.state.recoil, session.client.vitals.hp]
			for id: int in session.server.players:
				var p: GameServer.Player = session.server.players[id]
				row.append([p.state.pos, p.state.vel, p.state.used, p.hp, p.score.kills, p.score.deaths])
			log_.append(row)
		runs.append(log_)
		if view != null:
			check(view._avatars.size() == 3, "tre sagome disegnate")
			view.queue_free()
		input.free()
		session.close()
	check(runs[0][-1][1] > 20, "si è sparato davvero (%d colpi)" % runs[0][-1][1])
	for i in runs[0].size():
		if not check(runs[0][i] == runs[1][i], "passo %d: il disegno ha cambiato la partita" % i):
			break
	await tree.process_frame


class Mixed:
	extends BotBrain
	var driver: MixedDriver
	var n := 0

	func think(view: BotView) -> PlayerCmd:
		n += 1
		var cmd := driver.next(view.state)
		cmd.buttons |= PlayerCmd.FIRE if n % 30 < 15 else 0
		return cmd
