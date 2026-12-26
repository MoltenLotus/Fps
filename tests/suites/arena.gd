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


## Misure prese sulla geometria fisica: vuoto di 28 m esatti e parete percorribile senza
## interruzioni da un bordo all'altro.
func test_vuoto_misure() -> void:
	var w := SimRig.arena(ArenaData.SPAWNS[0]).world
	for z: float in [-19.0, -17.0, -15.0]:
		var left := w.ray(Vector3(-6, 3.9, z), Vector3(-30, 3.9, z), SimWorld.LAYER_SOLID)
		var right := w.ray(Vector3(-6, 3.9, z), Vector3(30, 3.9, z), SimWorld.LAYER_SOLID)
		if not check(left.has("position") and right.has("position"), "due piattaforme ai lati (z=%.0f)" % z):
			continue
		near(right.position.x - left.position.x, 28.0, 0.01, "larghezza del vuoto (z=%.0f)" % z)
		for edge: float in [left.position.x - 0.1, right.position.x + 0.1]:
			var top := w.ray(Vector3(edge, 9, z), Vector3(edge, -1, z), SimWorld.LAYER_SOLID)
			near(top.get("position", Vector3.ZERO).y, 4.0, 0.01, "quota del bordo x=%.1f" % edge)
	for y: float in [4.1, 7.0, 9.9]:
		var holes := []
		var x := -20.0
		while x <= 8.0:
			var hit := w.ray(Vector3(x, y, -17), Vector3(x, y, -25), SimWorld.LAYER_SOLID)
			if hit.is_empty() or absf(hit.position.z + 19.5) > 0.01 or absf(hit.normal.y) > 0.01:
				holes.append(x)
			x += 0.1
		check(holes.is_empty(), "parete continua a quota %.1f: manca in %d punti, da x=%.1f" % [y, holes.size(), holes[0] if holes else 0.0])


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


## Senza muro il vuoto non si supera: ricerca casuale con raffinamento su stacco,
## scivolata, ritardo del salto e cadenza del jetpack. Limite dei requisiti: 27 m.
func test_vuoto_senza_muro() -> void:
	var rig := SimRig.arena(Vector3(-28, 4.01, -15.5))
	var rng := RandomNumberGenerator.new()
	var top := -INF
	var top_hop := -INF
	var tries := 0
	# Un giro parte dalla sequenza migliore trovata finora, gli altri da zero.
	# In metà dei giri la rincorsa comprende un salto con scivolata all'atterraggio.
	for start: Array in [[-19.6457, 4, 0.2842, 12, 10, 5], [], [], [-19.6457, 4, 0.0, 12, 10, 5, -25.5], [], []]:
		var hop := tries >= 4500
		rng.seed = tries + 3
		var best_p := start
		var best := _gap_reach(rig, start) if start else -INF
		for k in 1500:
			var p: Array
			if start.is_empty() and k < 600:
				p = [rng.randf_range(-22, -19.7), rng.randi_range(0, 6), rng.randf_range(0.0, 3.0), rng.randi_range(4, 60), rng.randi_range(1, 60), rng.randi_range(1, 25)]
				if hop:
					p.append(rng.randf_range(-28.5, -24.0))
			else:
				p = [clampf(best_p[0] + rng.randfn() * 0.1, -22, -19.6), clampi(best_p[1] + rng.randi_range(-1, 1), 0, 6),
						maxf(best_p[2] + rng.randfn() * 0.2, 0.0), clampi(best_p[3] + rng.randi_range(-3, 3), 3, 80),
						clampi(best_p[4] + rng.randi_range(-2, 2), 1, 60), clampi(best_p[5] + rng.randi_range(-2, 2), 1, 40)]
				if hop:
					p.append(clampf(best_p[6] + rng.randfn() * 0.1, -28.5, -24.0))
			var x := _gap_reach(rig, p)
			tries += 1
			if x > best:
				best = x
				best_p = p
		if hop:
			top_hop = maxf(top_hop, best)
		else:
			top = maxf(top, best)
	between(top + 20.0, 26.5, 27.0, "metri dal bordo senza muro")
	between(top_hop + 20.0, 26.0, 27.0, "metri dal bordo con scivolata all'atterraggio")
	note("senza muro: massimo %.2f m dei 28, %.2f m con scivolata all'atterraggio, in %d tentativi" % [top + 20.0, top_hop + 20.0, tries])


## Punto più lontano raggiunto a quota di piattaforma. `p`: stacco, ritardo del salto,
## lunghezza della scivolata (0 = nessuna), prima accensione, passi acceso, passi spento
## e, facoltativo, punto del salto di rincorsa che finisce in scivolata.
func _gap_reach(rig: SimRig, p: Array) -> float:
	rig.place(Vector3(-29.5, 4.01, -15.5))
	rig.face(Vector3.RIGHT)
	var b := S
	if p.size() > 6:
		rig.until(func() -> bool: return rig.s.pos.x > p[6], 200, F, S)
		rig.step(F, S | J)
		rig.run(5, F, S | C)
		rig.until(func() -> bool: return rig.s.mode == M.SLIDE, 60, F, S)
		if rig.s.mode != M.SLIDE:
			return -INF
	elif p[2] > 0.05:
		rig.until(func() -> bool: return rig.s.pos.x > p[0] - p[2], 200, F, S)
		b = S | C
	rig.until(func() -> bool: return rig.s.pos.x > p[0], 200, F, b)
	rig.run(p[1], F, b)
	rig.step(F, S | J)
	var best := -INF
	for i in 330:
		rig.step(F, S | (J if i >= p[3] and (i - p[3]) % (p[4] + p[5]) < p[4] else 0))
		if rig.s.wall_runs > 0:
			return -INF
		if rig.s.pos.y >= 3.9:
			best = maxf(best, rig.s.pos.x)
		if rig.grounded() or rig.s.pos.y < 3.9 and rig.s.vel.y < 0.0 and rig.s.fuel < 0.1 and not rig.s.jet_on:
			break
	return best


## Con un solo tocco, da 0,5 a 1,5 m dall'ingresso e nei due versi, si esce già in piedi.
func test_passaggio_basso() -> void:
	var roof: Dictionary = ArenaData.pieces().filter(func(p: Dictionary) -> bool: return p.kind == "tunnel")[0]
	near(roof.size.x, 1.0, 0.001, "lunghezza")
	near(roof.pos.y - roof.size.y * 0.5, 1.2, 0.001, "luce")
	for way: float in [1.0, -1.0]:
		var entry: float = roof.pos.x - way * roof.size.x * 0.5
		var out: float = way * entry + roof.size.x + 0.4
		for k in 21:
			var d := 0.5 + k * 0.05
			var what := "verso %+d, a %.2f m" % [way, d]
			var r := SimRig.arena(Vector3(entry - way * 7.0, 0.01, 13.5))
			r.face(Vector3(way, 0, 0))
			r.run(30, F, S)
			r.s.pos.x = entry - way * d
			r.step(F, S | C)
			check(r.s.mode == M.SLIDE, what + ": scivola")
			for i in 40:
				r.step(F, S)
				if not check(r.s.mode == M.SLIDE or not r.s.crouched, what + ": resta abbassato"):
					break
			check(way * r.s.pos.x > out and r.s.sprinting, "%s: uscito in sprint (x=%.2f)" % [what, r.s.pos.x])
		var r2 := SimRig.arena(Vector3(entry - way * 7.0, 0.01, 13.5))
		r2.face(Vector3(way, 0, 0))
		r2.run(200, F, S)
		check(way * r2.s.pos.x < way * entry + 0.1, "in piedi non si passa (x=%.2f)" % r2.s.pos.x)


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


## R15(b): da qualunque punto delle rampe, spigoli compresi, fermi e pieni entro 5 s.
func test_rampe_rilascio() -> void:
	var r := SimRig.arena(ArenaData.SPAWNS[0])
	var worst := 0
	var where := Vector3.ZERO
	for xi in range(-26, 40):
		for z: float in [7.7, 7.9, 9.5, 11.0, 11.2, 11.3, 11.5, 13.0, 14.3, 14.45, 14.6, 14.8]:
			for y: float in [3.05, 6.0]:
				var at := Vector3(xi * 0.1, y, z)
				r.place(at)
				r.s.fuel = 0.0
				var t := 0
				while t < 900 and not r.s.at_rest():
					r.step()
					t += 1
				if t > worst:
					worst = t
					where = at
	check(worst <= 300, "rilascio da %s: fermo e pieno dopo %.1f s" % [where, worst / 60.0])
	note("caso peggiore %.2f s, rilascio da %s" % [worst / 60.0, where])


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
