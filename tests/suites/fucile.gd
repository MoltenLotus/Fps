extends TestSuite
## R45-R52: il fucile d'assalto nuovo, confrontato con quello vecchio che resta nel codice. Le prove
## pretendono il modello del file: se manca falliscono, il ripiego non deve nasconderlo.

const M := PlayerState.Mode
const PATH := "user://prova_impostazioni.json"
const TEXTURES := ["colore", "normali", "orm"]


func _rifle() -> WeaponModels.Model:
	DirAccess.remove_absolute(PATH) # Nessuna scelta rimasta da una prova precedente.
	WeaponModels.old_rifle = false
	var m := WeaponModels.model("assalto")
	check(m.textured, "si usa il modello del file, non il ripiego")
	return m


func _old() -> WeaponModels.Model:
	WeaponModels.old_rifle = true
	var m := WeaponModels.model("assalto")
	WeaponModels.old_rifle = false
	check(not m.textured and m.key == "assalto", "il vecchio resta disponibile")
	return m


static func _triangles(mesh: Mesh) -> int:
	var n := 0
	for i in mesh.get_surface_count():
		n += (mesh as ArrayMesh).surface_get_array_index_len(i) / 3
	return n


## Partita ferma: stato imposto e fotogrammi avanzati a mano.
func _still(new_rifle := true, bots := 0) -> AppRig:
	var r := AppRig.new(tree)
	r.app.choose_rifle(new_rifle)
	await r.solo(bots)
	r.app.set_physics_process(false)
	r.app.view.set_process(false)
	r.state().mode = M.GROUND
	r.state().vel = Vector3.ZERO
	_frames(r, 1)
	check(r.app.view.weapon.model.textured == new_rifle, "fucile %s in mano" % ("nuovo" if new_rifle else "vecchio"))
	return r


func _frames(r: AppRig, n: int, delta := 1.0 / 60.0) -> void:
	var v := r.app.view
	var c := r.app.session.client
	for i in n:
		c._clock += 1
		v.weapon.advance_aim(c, 1.0)
		v._update_camera(delta, 1.0)
		v.weapon.update(delta, c, Vector2(r.app.player_input.yaw, r.app.player_input.pitch), v.camera, true)


# --- Criteri 1, 3 e 5: il modello ---

func test_modello_completo() -> void:
	var m := _rifle()
	var parts := [m.body, m.magazine, m.action]
	for i in 3:
		check(parts[i] != null and parts[i] != parts[(i + 1) % 3], "parte %d separata" % i)
	check(m.whole != null and m.whole != m.body, "versione leggera a parte")
	var o := _old()
	for p: Array in [["volata", m.muzzle, o.muzzle], ["mira", m.sight, o.sight], ["appoggio", m.support, o.support], ["caricatore", m.magazine_at, o.magazine_at], ["calcio", m.butt, o.butt]]:
		check(p[1].distance_to(p[2]) < 0.02, "%s a %.3f m dal vecchio" % [p[0], p[1].distance_to(p[2])])
	for whole: bool in [true, false]:
		var b := m.whole.get_aabb() if whole else m.body.get_aabb().merge(m.magazine.get_aabb()).merge(m.action.get_aabb())
		check(absf(m.muzzle.z - b.position.z) < 0.02, "volata in punta (%.3f m)" % absf(m.muzzle.z - b.position.z))
		between(b.size.z, 0.6, 1.3, "lunghezza")
		between(b.size.x, 0.03, 0.12, "larghezza")
	check((m.whole.get_aabb().size - o.whole.get_aabb().size).length() < 0.06, "misure del vecchio: %s e %s" % [m.whole.get_aabb().size, o.whole.get_aabb().size])
	check(m.magazine.get_aabb().grow(0.02).has_point(m.magazine_at), "la mano prende il caricatore")
	check(m.action_travel > 0.02, "corsa dell'otturatore")


func test_budget() -> void:
	var m := _rifle()
	var mine := _triangles(m.body) + _triangles(m.magazine) + _triangles(m.action)
	check(mine <= 12000, "prima persona: %d triangoli" % mine)
	check(_triangles(m.whole) <= 4000, "in mano agli altri: %d triangoli" % _triangles(m.whole))
	var surfaces := m.body.get_surface_count() + m.magazine.get_surface_count() + m.action.get_surface_count()
	check(surfaces <= 5 and m.whole.get_surface_count() <= 3, "superfici %d e %d" % [surfaces, m.whole.get_surface_count()])
	var bytes := 0
	for kind: String in TEXTURES:
		var t := load(WeaponModels.RIFLE_TEXTURES % kind) as CompressedTexture2D
		if not check(t != null, "texture %s" % kind):
			continue
		var image := t.get_image()
		check(t.get_width() <= 2048 and t.get_height() <= 2048 and t.get_width() == t.get_height(), "%s: %s" % [kind, t.get_size()])
		check(image.is_compressed(), "%s: compressa (formato %d)" % [kind, image.get_format()])
		check(image.has_mipmaps(), "%s: con mipmap" % kind)
		bytes += image.get_data_size()
		if kind == "normali":
			check(image.get_format() == Image.FORMAT_RGTC_RG, "normali in due canali (formato %d)" % image.get_format())
	check(bytes > 0 and bytes <= 16 * 1048576, "memoria video delle texture: %.1f MB" % (bytes / 1048576.0))
	note("prima persona %d triangoli e %d superfici, altrui %d e %d; texture %.1f MB" % [mine, surfaces, _triangles(m.whole), m.whole.get_surface_count(), bytes / 1048576.0])


## Le texture contano sul serio: colori diversi, metallo e non metallo, normali non piatte e diritte.
func test_texture_sensate() -> void:
	_rifle()
	var orm := (load(WeaponModels.RIFLE_TEXTURES % "orm") as Texture2D).get_image()
	var normal := (load(WeaponModels.RIFLE_TEXTURES % "normali") as Texture2D).get_image()
	orm.decompress()
	normal.decompress()
	var metal := 0
	var matte := 0
	var bent := 0
	var mean := Vector2.ZERO
	var n := 0
	for y in range(0, orm.get_height(), 8):
		for x in range(0, orm.get_width(), 8):
			var c := orm.get_pixel(x, y)
			metal += int(c.b > 0.6)
			matte += int(c.b < 0.1 and c.g > 0.5)
			var d := Vector2(normal.get_pixel(x, y).r, normal.get_pixel(x, y).g) * 2.0 - Vector2.ONE
			bent += int(d.length() > 0.15)
			mean += d
			n += 1
	check(metal > n / 20 and matte > n / 20, "metallo %d, opaco %d su %d" % [metal, matte, n])
	check(bent > n / 50, "rilievi nelle normali: %d su %d" % [bent, n])
	check((mean / n).length() < 0.08, "in media le normali sono diritte: %s" % (mean / n))


## Una sola copia delle texture con otto fucili in scena, e le regole della prima persona.
func test_materiali() -> void:
	_rifle()
	var w := ViewWeapon.new()
	tree.root.add_child(w)
	w.show_weapon(0, GameConfig.new())
	check(w.model.textured, "fucile nuovo in prima persona")
	var found := 0
	for mi: MeshInstance3D in [w._body, w._magazine, w._action]:
		check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "nessuna ombra in prima persona")
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as BaseMaterial3D
			check(m.use_z_clip_scale and m.z_clip_scale <= 0.15 and m.use_fov_override and m.fov_override == ViewWeapon.FOV, "regole della prima persona")
			found += int(m.albedo_texture != null and m.normal_texture != null and m.orm_texture != null)
	check(found == 3, "texture su tutte e tre le parti (%d)" % found)
	var mine := w._body.get_active_material(0) as BaseMaterial3D
	check(mine.ao_light_affect > 0.3, "ombre negli incastri anche al sole")
	var seen := {mine.albedo_texture.get_rid(): true}
	var v := Protocol.RemoteView.new()
	for i in 7:
		var a := RemoteAvatar.new(i + 1)
		tree.root.add_child(a)
		a.apply(v, 0.02)
		var m := a._weapon.get_active_material(0) as BaseMaterial3D
		check(a.model.textured and m != mine and not m.use_fov_override, "sagoma %d: materiale proprio, senza le regole della prima persona" % i)
		check(a._weapon.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "in mano agli altri fa ombra")
		seen[m.albedo_texture.get_rid()] = true
		v.protected = true
		a.apply(v, 0.02)
		check(a._weapon.material_overlay != null, "alone della protezione")
		v.protected = false
		v.dead = true
		for k in 50:
			a.apply(v, 1.0 / 60.0)
		check(m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and m.albedo_color.a < 0.9, "svanisce con chi muore")
		v.dead = false
		a.queue_free()
	check(seen.size() == 1, "una sola copia delle texture (%d)" % seen.size())
	w.queue_free()


# --- Criterio 2: la linea di mira ---

func test_linea_di_mira() -> void:
	_rifle()
	var masks := {}
	for new_rifle: bool in [false, true]:
		var r := await _still(new_rifle)
		var w := r.app.view.weapon
		_frames(r, 60)
		masks[[new_rifle, "riposo"]] = GunMask.of(w)
		r.state().aim = r.app.session.client.cfg.weapons[0].aim_ticks
		_frames(r, 60)
		var at: Vector3 = w._gun.transform * w.model.sight
		check(Vector2(at.x, at.y).length() < 0.0005, "linea di mira a %.5f m dal centro" % Vector2(at.x, at.y).length())
		check(rad_to_deg((-w._gun.transform.basis.z).angle_to(Vector3.FORWARD)) < 0.05, "canna parallela allo sguardo")
		masks[[new_rifle, "mira"]] = GunMask.of(w)
		if new_rifle:
			_check_dot(w)
		await r.close()
	var old: GunMask = masks[[false, "mira"]]
	var new: GunMask = masks[[true, "mira"]]
	check(old.area() > 20000 and new.area() > 20000, "le maschere contengono l'arma")
	check(new.in_circle(50.0) == 0, "%d pixel coperti entro 50 dal centro" % new.in_circle(50.0))
	for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		var a := old.frame(way)
		var b := new.frame(way)
		check(b.x >= a.x, "finestra verso %s: %d pixel, prima %d" % [way, b.x, a.x])
		check(b.y > 0 and b.y <= a.y, "cornice verso %s: %d pixel, prima %d" % [way, b.y, a.y])
	check(new.frame(Vector2i.DOWN).x >= 50, "sotto il centro: %d pixel liberi" % new.frame(Vector2i.DOWN).x)
	check(new.area() <= old.area(), "in mira copre %d pixel, prima %d" % [new.area(), old.area()])
	var rest_old: GunMask = masks[[false, "riposo"]]
	var rest_new: GunMask = masks[[true, "riposo"]]
	check(rest_new.area() <= rest_old.area() * 1.1, "a riposo copre %d pixel, prima %d" % [rest_new.area(), rest_old.area()])
	check(rest_new.in_circle(50.0) == 0, "a riposo il mirino è libero")
	note("pixel coperti in mira %d (prima %d), a riposo %d (prima %d); sotto il centro liberi %d (prima %d)" % [new.area(), old.area(), rest_new.area(), rest_old.area(),
			new.frame(Vector2i.DOWN).x, old.frame(Vector2i.DOWN).x])


## Il punto rosso sta al centro dello schermo.
func _check_dot(w: ViewWeapon) -> void:
	for i in w.model.body.get_surface_count():
		if int(w.model.body.surface_get_name(i)) == WeaponModels.RIFLE_DOT:
			var box := AABB()
			for p: Vector3 in w.model.body.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				p = w._gun.transform * p
				box = AABB(p, Vector3.ZERO) if box == AABB() else box.expand(p)
			check(Vector2(box.get_center().x, box.get_center().y).length() < 0.0005, "punto rosso a %s dal centro" % box.get_center())
			check(box.size.x < 0.02, "punto e cerchio sottile: %.3f m" % box.size.x)
			check((w._body.get_active_material(i) as BaseMaterial3D).albedo_color.r > 0.9, "rosso")
			return
	check(false, "manca il punto rosso")


# --- Criterio 4: le animazioni, con i due fucili ---

func test_animazioni() -> void:
	_rifle()
	for new_rifle: bool in [true, false]:
		var r := await _still(new_rifle)
		var c := r.app.session.client
		var w := r.app.view.weapon
		var def := c.cfg.weapons[0]
		_frames(r, 40)
		var far := 0.0
		var pulled := 0.0
		for t in range(def.reload_ticks, -1, -1):
			r.state().reload = t
			_frames(r, 1)
			far = maxf(far, w._magazine.position.length())
			pulled = maxf(pulled, w._action.position.z)
			check(w._body.transform == Transform3D.IDENTITY and w._magazine.visible, "il corpo non si stacca")
		check(far > 0.2 and w._magazine.position.length() < 1e-4, "il caricatore esce e rientra (%.2f m)" % far)
		near(pulled, w.model.action_travel, 0.002, "otturatore tirato a fondo")
		_frames(r, 40)
		w.fire(def)
		check(w._flash.position.is_equal_approx(w.model.muzzle), "lampo in punta alla canna")
		var back := 0.0
		for i in 4:
			_frames(r, 1)
			back = maxf(back, w._action.position.z)
		check(back > w.model.action_travel * 0.4, "l'otturatore si muove allo sparo")
		await r.close()


## Il pozzetto senza caricatore ha pareti e fondo: guardando da sotto si incontra sempre una faccia rivolta a chi guarda.
func test_pozzetto_senza_buchi() -> void:
	var m := _rifle()
	var arrays := m.body.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for x: float in [-0.010, 0.0, 0.010]:
		for z: float in [-0.148, -0.135, -0.120, -0.105, -0.093]:
			for tilt: Vector3 in [Vector3.ZERO, Vector3(0.25, 0, 0), Vector3(-0.25, 0, 0), Vector3(0, 0, 0.25), Vector3(0, 0, -0.25)]:
				var from := Vector3(x, -0.06, z)
				var dir := (Vector3.UP + tilt).normalized()
				var best := INF
				var facing := false
				for i in range(0, idx.size(), 3):
					var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, v[idx[i]], v[idx[i + 1]], v[idx[i + 2]])
					if hit != null and from.distance_to(hit) < best:
						best = from.distance_to(hit)
						# In Godot le facce sono in senso orario.
						facing = (v[idx[i + 2]] - v[idx[i]]).cross(v[idx[i + 1]] - v[idx[i]]).dot(dir) < 0.0
				if not check(best < 0.2 and facing, "buco da %s verso %s" % [from, dir]):
					return


# --- Criterio 7: cambio in partita ---

## Durante ricarica, mira, sparo e da morti: cambia tutto insieme, stato e tempi no.
func test_cambio_in_partita() -> void:
	_rifle()
	var r := await _still(true, 2)
	var c := r.app.session.client
	var view := r.app.view
	view._update_avatars(1.0 / 60.0, 1.0)
	check(view._avatars.size() == 2, "due avversari")
	var def := c.cfg.weapons[0]
	for what: String in ["riposo", "ricarica", "mira", "sparo", "cambio", "morto"]:
		var s := r.state()
		s.reload = def.reload_ticks / 2 if what == "ricarica" else 0
		s.aim = def.aim_ticks if what == "mira" else 0
		s.draw = def.draw_ticks / 3 if what == "cambio" else 0
		s.dead = what == "morto"
		_frames(r, 2)
		if what == "sparo":
			view.weapon.fire(def)
		for new_rifle: bool in [false, true]:
			var w := view.weapon
			var before := [s.reload, s.aim, s.draw, s.cool, s.used, w._gun.transform, w._magazine.transform, w._flash_left, w._kick_speed, w.aim]
			r.app.choose_rifle(new_rifle)
			check(before == [s.reload, s.aim, s.draw, s.cool, s.used, w._gun.transform, w._magazine.transform, w._flash_left, w._kick_speed, w.aim], "%s: stato, posa e tempi invariati" % what)
			if what != "morto": # Da morti l'arma non si vede: la si riprende alla ricomparsa.
				check(w.model.textured == new_rifle and w._body.mesh == w.model.body and w._magazine.mesh == w.model.magazine and w._action.mesh == w.model.action, "%s: le tre parti cambiano insieme" % what)
			for id: int in view._avatars:
				var a: RemoteAvatar = view._avatars[id]
				check(a.model.textured == new_rifle and a._weapon.mesh == a.model.whole, "%s: cambia anche in mano agli altri" % what)
			s.dead = false
			_frames(r, 1)
			check(w.model.textured == new_rifle, "%s: e resta" % what)
			s.dead = what == "morto"
			_frames(r, 1)
	await r.close()


## Dalla pausa in solitaria la partita è ferma, ma l'arma cambia lo stesso.
func test_cambio_in_pausa() -> void:
	_rifle()
	var r := AppRig.new(tree)
	r.app.choose_rifle(true)
	await r.solo()
	await r.frames(5)
	r.app.pause()
	var c := r.app.session.client._clock
	r.app.choose_rifle(false)
	check(not r.app.view.weapon.model.textured and r.app.session.client._clock == c, "subito, a partita ferma")
	r.app.choose_rifle(true)
	check(r.app.view.weapon.model.textured, "e ritorno")
	r.app.resume()
	await r.close()


# --- Criterio 8: niente altro cambia ---

## Stessi comandi con fucile nuovo, vecchio e senza disegno: partita identica passo per passo.
func test_partita_identica() -> void:
	_rifle()
	SoundSynth.start()
	SoundSynth.finish()
	check(Protocol.VERSION == 7, "versione di rete")
	var runs := []
	for how: String in ["nuovo", "vecchio", "nessuno"]:
		WeaponModels.old_rifle = how == "vecchio"
		var session := Session.solo(3, BotBrain.Difficulty.NORMAL, 91)
		var input := PlayerInput.new()
		input.settings = Settings.new()
		var me := MixedDriver.new(17)
		var view: GameView = null
		var log_ := []
		for i in 700:
			var cmd := me.next(session.client.state)
			cmd.buttons |= PlayerCmd.FIRE if i % 40 < 20 else 0
			input.yaw = cmd.yaw_rad()
			input.pitch = cmd.pitch_rad()
			session.tick(cmd)
			if how != "nessuno" and view == null and session.client.ready:
				view = GameView.new()
				view.client = session.client
				view.player_input = input
				tree.root.add_child(view)
				view.set_process(false)
				check(view.weapon != null, "disegno attivo")
			if view != null:
				view._process(1.0 / 60.0)
				session.client.shown = NAN # L'istante mostrato segue i fotogrammi veri.
			var row := [session.client.state.pos, session.client.state.shots, session.client.state.recoil, session.client.vitals.hp]
			for id: int in session.server.players:
				var p: GameServer.Player = session.server.players[id]
				row.append([p.state.pos, p.state.vel, p.state.used, p.hp, p.score.kills])
			log_.append(row)
		if view != null:
			check(view.weapon.model.textured == (how == "nuovo") or session.client.state.dead, "fucile %s disegnato" % how)
			view.queue_free()
		runs.append(log_)
		input.free()
		session.close()
	WeaponModels.old_rifle = false
	check(runs[2][-1][1] > 5, "si è sparato (%d colpi)" % runs[2][-1][1])
	for k in 2:
		for i in runs[2].size():
			if not check(runs[k][i] == runs[2][i], "%s, passo %d: il disegno ha cambiato la partita" % [["nuovo", "vecchio"][k], i]):
				break
	await tree.process_frame


## Le altre armi, le mani e i loro materiali non dipendono dal fucile scelto.
func test_altre_armi_invariate() -> void:
	_rifle()
	var seen := []
	for old: bool in [false, true]:
		WeaponModels.old_rifle = old
		var row := []
		for key: String in ["pompa", "precisione", WeaponModels.DEFAULT, "", "mai vista"]:
			var m := WeaponModels.model(key)
			check(not m.textured, "%s: costruita dal codice" % key)
			row.append([m.body, m.magazine, m.action, m.whole, m.muzzle])
		row.append([GloveModels.right(), GloveModels.left(), GloveModels.forearm()])
		seen.append(row)
	WeaponModels.old_rifle = false
	check(seen[0] == seen[1], "stessi modelli")
	for i in 4:
		var m := WeaponModels.materials()[i]
		check(m.albedo_texture == null and m.vertex_color_use_as_albedo, "materiale %d come prima" % i)


# --- Criterio 9: file mancanti o rovinati ---

func test_ripiego() -> void:
	_rifle()
	var broken := "user://fucile_rotto.scn"
	var f := FileAccess.open(broken, FileAccess.WRITE)
	f.store_string("questo non è un modello")
	f.close()
	var empty := "user://fucile_vuoto.scn"
	var scene := PackedScene.new()
	var root := Node3D.new()
	scene.pack(root)
	root.free()
	ResourceSaver.save(scene, empty)
	# Intestazioni buone; a una texture mancano gli ultimi byte.
	var cut := "user://fucile_tronco_%s.ctex"
	for kind: String in ["colore", "normali", "orm"]:
		var bytes := FileAccess.get_file_as_bytes((load(WeaponModels.RIFLE_TEXTURES % kind) as CompressedTexture2D).load_path)
		var out := FileAccess.open(cut % kind, FileAccess.WRITE)
		out.store_buffer(bytes.slice(0, bytes.size() - (4096 if kind == "orm" else 0)))
		out.close()
	for case: Array in [["texture tronca", WeaponModels.RIFLE_FILE, cut], ["modello mancante", "res://client/modelli/assente.glb", WeaponModels.RIFLE_TEXTURES], ["modello rovinato", broken, WeaponModels.RIFLE_TEXTURES],
			["parti mancanti", empty, WeaponModels.RIFLE_TEXTURES], ["texture mancanti", WeaponModels.RIFLE_FILE, "res://client/modelli/assente_%s.png"]]:
		WeaponModels.forget_rifle()
		WeaponModels.rifle_file = case[1]
		WeaponModels.rifle_textures = case[2]
		check(WeaponModels._read_rifle() != "", "%s: problema riconosciuto" % case[0])
		WeaponModels.forget_rifle()
		var r := AppRig.new(tree)
		await r.solo(1)
		await r.frames(20)
		var w := r.app.view.weapon
		check(not w.model.textured and w.model.key == "assalto" and w._body.mesh.get_surface_count() > 0, "%s: fucile vecchio in mano" % case[0])
		check(r.app.session.client.status == GameClient.Status.PLAYING, "%s: la partita continua" % case[0])
		await r.close()
	WeaponModels.rifle_file = WeaponModels.RIFLE_FILE
	WeaponModels.rifle_textures = WeaponModels.RIFLE_TEXTURES
	WeaponModels.forget_rifle()
	DirAccess.remove_absolute(broken)
	for kind: String in ["colore", "normali", "orm"]:
		DirAccess.remove_absolute(cut % kind)
	DirAccess.remove_absolute(empty)
	_rifle()


# --- Chiamate di disegno, in finestra ---

## Con otto fucili in scena il nuovo non chiede più chiamate del vecchio.
func test_finestra_chiamate() -> void:
	if not in_window("fucile", "finestra_chiamate"):
		return
	_rifle()
	tree.root.size = Vector2i(640, 360)
	var calls := {}
	for new_rifle: bool in [false, true]:
		var stage := Node3D.new()
		tree.root.add_child(stage)
		stage.add_child(ArenaView.new())
		var cam := Camera3D.new()
		stage.add_child(cam)
		cam.look_at_from_position(Vector3(11.6, 1.5, 9.6), Vector3(11.6, 0.95, 4))
		cam.make_current()
		WeaponModels.old_rifle = not new_rifle
		var w := ViewWeapon.new()
		cam.add_child(w)
		w.show_weapon(0, GameConfig.new())
		w._gun.position = Vector3(0.1, -0.16, -0.3)
		for i in 7:
			var a := RemoteAvatar.new(i + 1)
			stage.add_child(a)
			var v := Protocol.RemoteView.new()
			v.pos = Vector3(8.5 + i, 0, 4)
			a.apply(v, 0.02)
		for i in 4:
			await RenderingServer.frame_post_draw
		calls[new_rifle] = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		stage.queue_free()
		await tree.process_frame
	WeaponModels.old_rifle = false
	check(calls[true] > 20 and calls[true] <= calls[false], "chiamate di disegno %d, prima %d" % [calls[true], calls[false]])
	note("chiamate di disegno con otto fucili: %d, prima %d" % [calls[true], calls[false]])
