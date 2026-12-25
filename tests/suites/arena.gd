extends TestSuite
## R8: ogni elemento dell'arena, percorso con i soli comandi, casi che devono fallire compresi.

const J := PlayerCmd.JUMP
const C := PlayerCmd.CROUCH
const S := PlayerCmd.SPRINT
const F := Vector2(0, 1)
const M := PlayerState.Mode


## Salto da fermo e spinta accesa vicino al punto più alto, sempre in avanti.
func _jump_jet(r: SimRig, ignite_vy := 2.8, steps := 200) -> void:
	r.step(Vector2.ZERO, J)
	r.step()
	r.until(func() -> bool: return r.s.vel.y <= ignite_vy, 60)
	for i in steps:
		r.step(F, J)
		if r.grounded():
			return


func test_piattaforma_bassa() -> void:
	var r := SimRig.arena(Vector3(11, 0.01, 12))
	r.face(Vector3.RIGHT)
	r.run(40, F)
	check(r.s.pos.y < 0.05, "camminando non si sale")
	r.step(F, J)
	r.until(r.grounded, 60, F)
	near(r.s.pos.y, 1.0, 0.02, "con il solo salto si sale")
	near(r.s.fuel, 1.0, 0.0, "senza jetpack")


func test_piattaforma_media() -> void:
	var r := SimRig.arena(Vector3(20, 0.01, -1))
	r.face(Vector3.RIGHT)
	r.step(F, J)
	r.until(r.grounded, 60, F)
	check(r.s.pos.y < 0.1, "il solo salto non basta")
	r.run(160)
	_jump_jet(r)
	near(r.s.pos.y, 4.0, 0.02, "salto e jetpack")


func test_piattaforma_alta() -> void:
	var r := SimRig.arena(Vector3(24, 4.01, 0.8))
	r.run(160)
	r.face(Vector3.BACK)
	_jump_jet(r)
	near(r.s.pos.y, 8.0, 0.02, "dalla media con salto e jetpack")
	# Da terra, senza muri: nessuna cadenza di accensione arriva in cima.
	var best := 0.0
	for on in range(1, 61, 3):
		for off: int in [1, 2, 3, 5, 8]:
			var q := SimRig.arena(Vector3(24, 0.01, 8.6))
			q.face(Vector3.FORWARD)
			q.step(F, J)
			for i in 200:
				q.step(F, J if i > 6 and (i - 7) % (on + off) < on else 0)
				if q.grounded() or q.s.mode == M.WALL:
					break
			check(q.s.mode != M.WALL, "prova senza muri")
			best = maxf(best, q.max_y)
	check(best < 7.2, "da terra non si raggiunge (massimo %.2f m)" % best)
	note("da terra davanti alla piattaforma alta: massimo %.2f m su 8" % best)


func test_corridoio_muri() -> void:
	var r := SimRig.arena(Vector3(-13, 0.01, -8.45))
	r.face(Vector3.RIGHT)
	r.until(func() -> bool: return r.s.pos.x > -8.5, 100, F, S)
	r.step(F, S | J)
	check(r.until(func() -> bool: return r.s.mode == M.WALL, 60, F, S), "aggancio alla prima parete")
	var z := r.s.pos.z
	r.run(12, F, S)
	r.step(F, S | J)
	check(r.until(func() -> bool: return r.s.mode == M.WALL, 60, F, S), "passaggio alla parete opposta")
	check(absf(r.s.pos.z - z) > 2.9, "è davvero l'altra parete (%.2f m)" % absf(r.s.pos.z - z))
	check(r.until(func() -> bool: return r.s.pos.x > 8.0, 100, F, S), "percorre il corridoio")


## Il vuoto di 28 m: corsa sul muro, salto, rientro verso la parete e jetpack.
func test_vuoto_con_muro() -> void:
	var r := SimRig.arena(Vector3(-28, 4.01, -18.95))
	r.face(Vector3.RIGHT)
	r.until(func() -> bool: return r.s.pos.x > -20.5, 200, F, S)
	r.step(F, S | J)
	check(r.until(func() -> bool: return r.s.mode == M.WALL, 60, F, S), "aggancio")
	r.run(80, F, S)
	r.step(F, S | J)
	var steer := func() -> Vector2: return Vector2(-1, 1) if r.s.vel.z > 0.0 else F
	while r.s.vel.y > 0.0:
		r.step(steer.call(), S)
	for i in 200:
		r.step(steer.call(), S | J)
		if r.grounded() or r.s.pos.y < 2.0:
			break
	near(r.s.pos.y, 4.0, 0.02, "arriva sulla seconda piattaforma")
	check(r.s.pos.x > 7.5, "bordo a x=8, arrivo a %.2f" % r.s.pos.x)
	note("vuoto superato: %.1f m percorsi dal bordo" % (r.s.pos.x + 20.0))


## Senza muro il vuoto non si supera: si cerca la migliore combinazione possibile.
func test_vuoto_senza_muro() -> void:
	var best := -INF
	var rig := SimRig.arena(Vector3(-28, 4.01, -15.5))
	for edge: float in [-22.0, -21.0, -20.4, -20.1]:
		for slide: bool in [false, true]:
			for wait: int in [0, 3, 6]: # Salto ritardato dopo il bordo.
				for on: int in [2, 4, 7, 10, 20, 61]:
					for off: int in [2, 5, 9, 14, 20]:
						for first: int in [8, 24, 40, 55]:
							if on == 61 and off != 2:
								continue
							rig.place(Vector3(-28.9, 4.01, -15.5))
							rig.face(Vector3.RIGHT)
							rig.until(func() -> bool: return rig.s.pos.x > edge - (1.5 if slide else 0.0), 200, F, S)
							var b := S | (C if slide else 0)
							rig.step(F, b)
							rig.until(func() -> bool: return rig.s.pos.x > edge, 60, F, b)
							for k in wait:
								rig.step(F, b)
							rig.step(F, S | J)
							for i in 260:
								rig.step(F, S | (J if i >= first and (i - first) % (on + off) < on else 0))
								if rig.grounded() or rig.s.pos.y < 3.5:
									break
							if rig.s.pos.y >= 3.5 and rig.s.pos.x < 7.0:
								continue
							best = maxf(best, rig.s.pos.x)
	check(best < 7.6, "senza muro non si arriva (x massima %.2f, bordo a 8)" % best)
	note("senza muro: massimo %.2f m dei 28 (x=%.2f)" % [best + 20.0, best])


func test_passaggio_basso() -> void:
	var r := SimRig.arena(Vector3(-24, 0.01, 13.5))
	r.face(Vector3.RIGHT)
	r.until(func() -> bool: return r.s.pos.x > -15.0, 200, F, S)
	r.until(func() -> bool: return r.s.pos.x > -8.6, 70, F, S | C)
	check(r.s.pos.x > -8.7, "attraversato in scivolata (x=%.2f)" % r.s.pos.x)
	var r2 := SimRig.arena(Vector3(-24, 0.01, 13.5))
	r2.face(Vector3.RIGHT)
	r2.run(200, F, S)
	check(r2.s.pos.x < -13.9, "in piedi non si passa (x=%.2f)" % r2.s.pos.x)


func test_zona_coperta() -> void:
	var r := SimRig.arena(Vector3(-21, 0.01, 1))
	r.run(10)
	r.step(Vector2.ZERO, J)
	r.step()
	r.run(80, Vector2.ZERO, J)
	between(r.max_y + 1.8, 2.9, 3.01, "la testa si ferma al soffitto a 3 m")


func test_rampe() -> void:
	var r := SimRig.arena(Vector3(-4, 0.01, 9.5))
	r.face(Vector3.RIGHT)
	r.run(140, F)
	near(r.s.pos.y, 3.0, 0.02, "la rampa da 30° si sale")
	var r2 := SimRig.arena(Vector3(-2, 0.01, 13))
	r2.face(Vector3.RIGHT)
	r2.run(200, F, S)
	check(r2.s.pos.y < 0.4, "la rampa da 50° non si sale (y=%.2f)" % r2.s.pos.y)
	for i in 300:
		r2.step(F, S | (J if i % 45 == 0 else 0))
		if r2.s.jet_on:
			break
	check(r2.s.pos.y < 1.5, "nemmeno saltando (y=%.2f)" % r2.s.pos.y)


func test_confini() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var out := 0
	for k in 12:
		var r := SimRig.arena(ArenaData.SPAWNS[k % ArenaData.SPAWNS.size()])
		r.yaw = rng.randf() * TAU
		for i in 3000:
			if i % 90 == 0:
				r.yaw += rng.randf_range(-1.5, 1.5)
			r.step(F, rng.randi() & 7 if i % 3 == 0 else S | J)
			var p := r.s.pos
			if absf(p.x) > 29.61 or absf(p.z) > 19.61 or p.y < -0.05 or p.y > 18.21:
				out += 1
	check(out == 0, "%d passi fuori dai confini" % out)
	var r2 := SimRig.arena(Vector3(0, 17.9, 0))
	r2.s.vel = Vector3(0, 12, 0)
	r2.run(5)
	check(r2.max_y <= 18.21, "soffitto invisibile a 20 m")
	var r3 := SimRig.arena(Vector3(-20, 0.01, 19.4))
	r3.face(Vector3.RIGHT)
	r3.run(20, F, S)
	r3.step(F, S | J)
	check(not r3.until(func() -> bool: return r3.s.mode == M.WALL, 35, F, S), "sui confini invisibili non si corre")


func test_punti_di_partenza() -> void:
	check(ArenaData.SPAWNS.size() >= 8, "almeno 8")
	for i in ArenaData.SPAWNS.size():
		var r := SimRig.arena(ArenaData.SPAWNS[i])
		check(r.grounded() and not r.inside_geometry(), "punto %d libero e a terra" % i)
		for k in i:
			check(ArenaData.SPAWNS[i].distance_to(ArenaData.SPAWNS[k]) >= 2.0, "punti %d e %d distanti" % [i, k])
