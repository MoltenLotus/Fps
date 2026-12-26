extends TestSuite
## R1-R7 e casi limite del movimento, in mondi di prova minimi.

const J := PlayerCmd.JUMP
const C := PlayerCmd.CROUCH
const S := PlayerCmd.SPRINT
const F := Vector2(0, 1)
const M := PlayerState.Mode


static func wall_left(length := 60.0, height := 20.0, x := -0.6) -> Dictionary:
	return ArenaData.box("w", Vector3(x - 0.5, 0, -length), Vector3(x, height, 5))


## Rincorsa in sprint parallela alla parete, salto e aggancio.
static func attach(r: SimRig) -> bool:
	r.run(20, F, S)
	r.step(F, S | J)
	return r.until(func() -> bool: return r.s.mode == M.WALL, 40, F, S)


func test_r1_gradini() -> void:
	for h: float in [0.1, 0.2, 0.3, 0.35]:
		var r := SimRig.new([ArenaData.box("g", Vector3(-3, 0, -20), Vector3(3, h, -2))])
		r.run(60, F)
		near(r.s.pos.y, h, 0.02, "gradino %.2f salito" % h)
		check(r.s.pos.z < -4.5, "gradino %.2f: nessun rallentamento (z=%.2f)" % [h, r.s.pos.z])
	for h: float in [0.4, 0.5, 1.0]:
		var r := SimRig.new([ArenaData.box("g", Vector3(-3, 0, -20), Vector3(3, h, -2))])
		r.run(120, F, S)
		check(r.s.pos.y < 0.1 and r.s.pos.z > -2.0, "gradino %.2f non deve essere salito" % h)
	var r2 := SimRig.new([ArenaData.box("a", Vector3(-3, 0, -30), Vector3(3, 0.35, -2)),
			ArenaData.box("b", Vector3(-3, 0, -30), Vector3(3, 0.7, -2.5)),
			ArenaData.box("c", Vector3(-3, 0, -30), Vector3(3, 1.05, -3.0))])
	r2.run(90, F)
	near(r2.s.pos.y, 1.05, 0.02, "scala di tre gradini")


func test_r1_pendenze() -> void:
	for a: float in [15.0, 30.0, 44.0, 45.0]:
		var ramp := ArenaData.ramp("r", Vector3(1, 0, -3), 4.0, a, 6.0)
		var r := SimRig.new([ramp])
		r.face(Vector3.RIGHT)
		r.run(roundi(60 * (1.0 + 3.0 / tan(deg_to_rad(a))) / 5.0), F)
		check(r.s.pos.y > 2.0, "pendenza %.0f° salita (y=%.2f)" % [a, r.s.pos.y])
		check(r.grounded(), "a terra sulla pendenza %.0f°" % a)
		near(r.s.horizontal_speed(), 5.0, 0.05, "velocità in salita %.0f°" % a)
		r.run(30)
		var p := r.s.pos
		r.run(600)
		check(r.s.pos == p, "nessuna deriva da fermi su %.0f°" % a)
		r.face(Vector3.LEFT)
		for i in 30:
			r.step(F, S)
			if not check(r.grounded(), "resta a terra in discesa %.0f°" % a):
				break
	for a: float in [47.0, 50.0, 60.0, 75.0]:
		var ramp := ArenaData.ramp("r", Vector3(1, 0, -3), 4.0, a, 6.0)
		var r := SimRig.new([ramp])
		r.face(Vector3.RIGHT)
		r.run(120, F, S)
		check(r.s.pos.y < 0.4, "pendenza %.0f° non salita (y=%.2f)" % [a, r.s.pos.y])
		r.max_y = 0.0
		for i in 400:
			r.step(F, S | (J if i % 50 == 0 else 0))
		check(r.max_y < 1.35, "pendenza %.0f°: il salto non guadagna quota (%.2f)" % [a, r.max_y])


## Rilascio su pendenze oltre il limite: si scivola giù accelerando, senza risalire né rimbalzare.
func test_r1_discesa_ripida() -> void:
	for a: float in [47.0, 50.0, 60.0, 75.0]:
		for height: float in [4.0, 15.0]:
			var ramp := ArenaData.ramp("r", Vector3(0, 0, -3), height, a, 6.0)
			for k in range(1, 10):
				for held: Vector2 in [Vector2.ZERO, F, Vector2(1, 0)]:
					var y := height * k / 10.0
					var what := "%.0f° da %.1f m, comando %s" % [a, y, held]
					var r := SimRig.new([ramp], Vector3(y / tan(deg_to_rad(a)) - 0.4, y + 0.3, 0))
					r.face(Vector3.RIGHT)
					r.s.fuel = 0.0
					var up := 0.0
					var side := 0.0
					var slowed := 0.0
					var fast := 0.0
					var t := 0
					while t < 300 and not r.grounded():
						var p := r.s.pos
						var v := r.s.vel
						r.step(held)
						t += 1
						up = maxf(up, r.s.pos.y - p.y)
						fast = maxf(fast, r.s.horizontal_speed())
						if t > 20 and not r.grounded():
							side = maxf(side, r.s.pos.x - p.x)
							slowed = maxf(slowed, v.length() - r.s.vel.length())
					check(up < 0.0005 and side < 0.0005, "%s: sempre in discesa (su %.4f, contro %.4f)" % [what, up, side])
					check(slowed < 0.02, "%s: non rallenta (%.3f)" % [what, slowed])
					check(fast <= 12.0 and not r.inside_geometry(), "%s: velocità %.2f" % [what, fast])
					if held == Vector2.ZERO:
						# Tempo ideale lungo il piano, fino a 7,5 m/s orizzontali, più la breve caduta iniziale.
						var acc := 20.0 * sin(deg_to_rad(a))
						var top := 7.5 / cos(deg_to_rad(a))
						var way := y / sin(deg_to_rad(a))
						var ideal := sqrt(2.0 * way / acc) if way < top * top / (2.0 * acc) else way / top + top / (2.0 * acc)
						check(t / 60.0 < ideal * 1.25 + 0.25, "%s: giù in %.2f s, ideale %.2f" % [what, t / 60.0, ideal])
						check(r.until(r.s.at_rest, 300 - t), "%s: fermo e pieno entro 5 s" % what)


## Nell'angolo tra pendenza ripida e parete, con salti e jetpack a caso, non si trova mai appoggio:
## niente ricarica né nuovi salti in quota, quindi vale il limite di 7,2 m.
func test_r1_nessun_appoggio_sul_ripido() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for a: float in [47.0, 50.0, 60.0]:
		var r := SimRig.new([ArenaData.ramp("r", Vector3(0, 0, -3), 12.0, a, 6.0),
				ArenaData.box("w", Vector3(-3, 0, -4), Vector3(14, 14, -3))], Vector3(-1, 0.01, -2))
		r.face(Vector3.RIGHT)
		var bad := 0
		var fast := 0.0
		var b := 0
		var move := F
		for i in 20000:
			if i % 6 == 0:
				b = rng.randi() & 1
				move = Vector2(rng.randf_range(-1, 0.4), 1)
			r.step(move, b)
			fast = maxf(fast, r.s.horizontal_speed())
			if r.grounded() and r.s.pos.y > 0.4:
				bad += 1
		check(bad == 0, "%.0f°: %d passi appoggiato sul ripido" % [a, bad])
		check(r.max_y < 7.2 and fast <= 12.0, "%.0f°: quota %.2f, velocità %.2f" % [a, r.max_y, fast])


## In fondo a una gola tra due pendenze ripide non si resta a mezz'aria: si è appoggiati.
func test_r1_gola_tra_pendenze() -> void:
	var left := ArenaData.ramp("a", Vector3(0, 0, -3), 4.0, 50.0, 6.0)
	var right := ArenaData.ramp("b", Vector3(0.2, 0, 3), 4.0, 60.0, 6.0)
	right.rot = Vector3(0, PI, 0)
	for x: float in [-1.5, -0.7, 0.1, 0.9, 1.7]:
		var r := SimRig.new([left, right], Vector3(x, 4, 0))
		r.s.fuel = 0.0
		check(r.until(r.s.at_rest, 300), "da x=%.1f: fermo e pieno entro 5 s" % x)
		var p := r.s.pos
		r.run(300)
		check(r.s.at_rest() and r.s.pos == p, "da x=%.1f: nessun tremolio" % x)


func test_r1_visuale() -> void:
	var c := PlayerCmd.make(F, 1.0, 10.0, 0)
	near(rad_to_deg(c.pitch_rad()), 89.0, 0.01, "visuale verso l'alto")
	c = PlayerCmd.make(F, 1.0, -10.0, 0)
	near(rad_to_deg(c.pitch_rad()), -89.0, 0.01, "visuale verso il basso")
	var cfg := GameConfig.new()
	near(cfg.stand_height, 1.8, 1e-6, "altezza")
	near(cfg.stand_eye, 1.65, 1e-6, "occhi")


## Le misure del corpo valgono contro la geometria, non solo nella configurazione.
func test_r1_misure_del_corpo() -> void:
	var cfg := GameConfig.new()
	near(cfg.radius, 0.4, 1e-6, "raggio")
	near(cfg.crouch_height, 1.0, 1e-6, "altezza abbassato")
	for case: Array in [[1.03, C, true], [0.97, C, false], [1.83, 0, true], [1.77, 0, false]]:
		var r := SimRig.new([ArenaData.box("t", Vector3(-3, case[0], -8), Vector3(3, case[0] + 1.0, -3))])
		r.run(240, F, case[1])
		check((r.s.pos.z < -8.5) == case[2], "luce %.2f m, tasti %d: passa %s (z=%.2f)" % [case[0], case[1], not case[2], r.s.pos.z])
	for case: Array in [[0.83, true], [0.77, false]]:
		var half: float = case[0] * 0.5
		var r := SimRig.new([ArenaData.box("a", Vector3(-4, 0, -8), Vector3(-half, 4, -3)), ArenaData.box("b", Vector3(half, 0, -8), Vector3(4, 4, -3))])
		r.run(240, F)
		check((r.s.pos.z < -8.5) == case[1], "varco largo %.2f m (z=%.2f)" % [case[0], r.s.pos.z])


func test_r2_velocita() -> void:
	for case: Array in [[0, 5.0], [S, 7.5], [C, 2.5]]:
		for dir: Vector2 in [Vector2(0, 1), Vector2(1, 1), Vector2(-1, 1)]:
			var r := SimRig.new()
			r.run(60, dir, case[0])
			var p := r.s.pos
			r.run(60, dir, case[0])
			near(p.distance_to(r.s.pos), case[1], 0.02, "metri in 1 s, tasti %d, direzione %s" % [case[0], dir])
	var r2 := SimRig.new()
	r2.run(60, Vector2(0, 0.5))
	near(r2.s.horizontal_speed(), 2.5, 0.05, "mezza levetta")


func test_r2_accelerazione() -> void:
	var r := SimRig.new()
	r.run(9, F)
	near(r.s.horizontal_speed(), 5.0, 0.02, "da fermo a 5 m/s in 0,15 s")
	r.run(9)
	near(r.s.horizontal_speed(), 0.0, 0.001, "da 5 m/s a fermo in 0,15 s")


func test_r2_sprint_solo_avanti() -> void:
	for dir: Vector2 in [Vector2(1, 0), Vector2(0, -1), Vector2(1, 0.9), Vector2(-1, -1)]:
		var r := SimRig.new()
		r.run(60, dir, S)
		check(r.s.horizontal_speed() < 5.05, "niente sprint in direzione %s" % dir)
		check(not r.s.sprinting, "stato sprint spento %s" % dir)
	var r2 := SimRig.new()
	r2.run(30, F, S)
	check(r2.s.sprinting, "sprint attivo")
	r2.run(1, Vector2.ZERO, S)
	check(not r2.s.sprinting, "lo sprint finisce fermandosi")


func test_r2_limiti_assoluti() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r := SimRig.arena(ArenaData.SPAWNS[0])
	var top := 0.0
	var fall := 0.0
	for i in 20000:
		if i % 7 == 0:
			r.yaw += rng.randf_range(-1, 1)
		r.step(Vector2(rng.randf_range(-1, 1), 1), rng.randi() & 7)
		top = maxf(top, r.s.horizontal_speed())
		fall = minf(fall, r.s.vel.y)
	check(top <= 12.0001, "velocità orizzontale massima %.2f" % top)
	var r2 := SimRig.new([], Vector3(0, 150, 0))
	r2.run(200)
	near(r2.s.vel.y, -40.0, 0.001, "velocità di caduta massima")
	note("massima orizzontale osservata %.2f m/s" % top)


func test_r3_salto() -> void:
	var r := SimRig.new()
	var y0 := r.s.pos.y
	r.step(Vector2.ZERO, J)
	check(r.until(r.grounded, 100, Vector2.ZERO, J), "atterra")
	near(r.max_y - y0, 1.2, 0.03, "altezza del salto")
	near(r.ticks / 60.0, 0.693, 0.02, "tempo in aria")
	near(r.s.fuel, 1.0, 0.0, "il salto tenuto non accende il jetpack")


func test_r3_tolleranza_bordo() -> void:
	for case: Array in [[6, true], [7, false]]:
		var r := SimRig.new([ArenaData.box("p", Vector3(-2, 0, -2), Vector3(2, 5, 5))], Vector3(0, 5.01, 0))
		r.s.fuel = 0.0
		check(r.until(func() -> bool: return r.s.mode == M.AIR, 100, F), "esce dal bordo")
		r.run(case[0] - 1, F)
		r.step(F, J)
		check((r.s.vel.y > 6.0) == case[1], "salto %d passi dopo il bordo (vy %.2f)" % [case[0], r.s.vel.y])


func test_r3_salto_anticipato() -> void:
	# Passo di atterraggio di riferimento, senza carburante.
	var land := 0
	for early: int in [0, 1, 3, 6, 7, 10]:
		var r := SimRig.new([], Vector3(0, 3, 0))
		r.s.fuel = 0.0
		if early == 0:
			r.until(r.grounded, 200)
			land = r.ticks
			continue
		r.run(land - early)
		r.step(Vector2.ZERO, J)
		r.run(early - 1)
		check(r.grounded(), "atterrato (anticipo %d)" % early)
		r.step()
		check((r.s.vel.y > 6.0) == (early <= 6), "salto anticipato di %d passi (vy %.2f)" % [early, r.s.vel.y])
	var r2 := SimRig.new([], Vector3(0, 3, 0))
	r2.run(land - 4)
	r2.step(Vector2.ZERO, J)
	check(r2.s.jet_on, "con carburante si accende il jetpack")
	r2.run(20)
	check(r2.grounded(), "nessun salto se la pressione ha acceso il jetpack")


func test_r3_controllo_aria() -> void:
	var r := SimRig.new()
	r.run(30, F, S)
	r.step(F, S | J)
	var v0 := r.s.vel
	r.step(Vector2(1, 0))
	near(Vector3(r.s.vel.x - v0.x, 0, r.s.vel.z - v0.z).length(), 0.25, 0.01, "correzione in un passo (15 m/s²)")
	for i in 30:
		r.step(Vector2(1 if i % 2 else -1, 1), 0)
		if not check(r.s.horizontal_speed() <= 7.501, "in aria non oltre 7,5 (%.3f)" % r.s.horizontal_speed()):
			break
	var r2 := SimRig.new()
	r2.step(F, J)
	r2.until(r2.grounded, 100, F)
	check(r2.s.horizontal_speed() <= 7.501, "salto da fermo")


func test_r4_scivolata() -> void:
	var r := SimRig.new()
	r.run(60, F, S)
	var z := r.s.pos.z
	r.step(F, S | C)
	check(r.s.mode == M.SLIDE, "parte in sprint")
	near(r.s.horizontal_speed(), 10.0, 0.15, "velocità iniziale")
	var t := 1
	while r.s.mode == M.SLIDE and t < 200:
		r.step(F, S | C)
		t += 1
	near(t / 60.0, 0.8, 0.02, "durata")
	near(z - r.s.pos.z, 6.0, 0.3, "distanza")
	near(r.s.horizontal_speed(), 5.0, 0.15, "velocità finale")
	note("scivolata: %.2f m in %.2f s" % [z - r.s.pos.z, t / 60.0])
	# Nuova scivolata: 0,5 s di attesa dalla fine.
	r.run(27, F, S)
	check(r.s.sprinting and r.s.horizontal_speed() > 6.5, "di nuovo in sprint")
	r.step(F, S | C)
	check(r.s.mode != M.SLIDE, "prima di 0,5 s non riparte")
	r.run(10, F, S)
	r.step(F, S | C)
	check(r.s.mode == M.SLIDE, "dopo 0,5 s riparte")


func test_r4_condizioni() -> void:
	var r := SimRig.new()
	r.run(60, F)
	r.step(F, C)
	check(r.s.mode == M.GROUND and r.s.crouched, "in corsa normale ci si abbassa soltanto")
	var r2 := SimRig.new()
	r2.run(5, F, S)
	r2.step(F, S | C)
	check(r2.s.mode == M.GROUND, "sotto 6,5 m/s non parte")
	for case: Array in [[6.4, false], [6.6, true]]:
		var q := SimRig.new()
		q.run(60, F, S)
		q.s.vel = Vector3(0, 0, -case[0])
		q.step(F, S | C)
		check((q.s.mode == M.SLIDE) == case[1], "scivolata a %.1f m/s" % case[0])
	var r3 := SimRig.new()
	r3.run(60, F, S)
	r3.run(12, F, S | C)
	var v := r3.s.horizontal_speed()
	r3.step(F, S | J)
	near(r3.s.horizontal_speed(), v, 0.01, "il salto conserva la velocità")
	r3.run(20, F, S)
	near(r3.s.horizontal_speed(), v, 0.01, "velocità conservata in volo")


func test_r4_spazio_basso() -> void:
	var tunnel := ArenaData.box("t", Vector3(-3, 1.2, -15), Vector3(3, 2.2, -10))
	var r := SimRig.new([tunnel])
	r.until(func() -> bool: return r.s.pos.z < -8.9, 200, F, S)
	r.until(func() -> bool: return r.s.pos.z < -15.5, 80, F, S | C)
	check(r.s.pos.z < -15.4, "passa sotto 1,2 m in scivolata (z=%.2f)" % r.s.pos.z)
	var r2 := SimRig.new([ArenaData.box("t", Vector3(-3, 1.2, -24), Vector3(3, 2.2, -10))])
	r2.until(func() -> bool: return r2.s.pos.z < -9.0, 200, F, S)
	r2.until(func() -> bool: return r2.s.pos.z < -12.0, 80, F, S | C)
	for i in 60:
		r2.step()
		if not check(r2.s.crouched and not r2.inside_geometry(), "resta abbassato senza spazio"):
			break
	r2.run(20, Vector2.ZERO, J)
	check(r2.s.crouched and not r2.inside_geometry(), "salto sotto il soffitto basso: nessuna compenetrazione")
	r2.run(400, F)
	check(not r2.s.crouched and r2.s.pos.z < -24.4, "uscito, si rialza")
	var r3 := SimRig.new([tunnel])
	r3.run(300, F, S)
	check(r3.s.pos.z > -10.0, "in piedi non passa")


func _jet_height(ignite_at_vy: float) -> float:
	var r := SimRig.new()
	var y0 := r.s.pos.y
	r.step(Vector2.ZERO, J)
	r.step()
	r.until(func() -> bool: return r.s.vel.y <= ignite_at_vy + 0.17, 100)
	r.until(r.grounded, 400, Vector2.ZERO, J)
	return r.max_y - y0


func test_r5_altezze() -> void:
	var low := INF
	var high := 0.0
	for i in 21:
		var h := _jet_height(6.6 * i / 20.0)
		low = minf(low, h)
		high = maxf(high, h)
	spec(_jet_height(0.0), 4.8, "accensione nel punto più alto")
	between(low, 4.6, 5.35, "minimo salto + spinta")
	between(high, 4.6, 5.35, "massimo salto + spinta")
	note("salto + spinta: da %.2f a %.2f m; dal punto più alto %.2f m" % [low, high, _jet_height(0.0)])


func test_r5_accensione_e_consumo() -> void:
	var r := SimRig.new()
	r.step(Vector2.ZERO, J)
	r.run(10)
	r.step(Vector2.ZERO, J)
	check(r.s.jet_on, "acceso ripremendo in aria")
	r.step()
	check(not r.s.jet_on, "spento al rilascio")
	near(r.s.fuel, 0.9, 0.001, "un tocco consuma il 10%")
	var r2 := SimRig.new([], Vector3(0, 50, 0))
	r2.s.fuel = 0.09
	r2.step(Vector2.ZERO, J)
	check(not r2.s.jet_on and is_equal_approx(r2.s.fuel, 0.09), "sotto il 10% non si accende")
	var r3 := SimRig.new([], Vector3(0, 80, 0))
	r3.step(Vector2.ZERO, J)
	var n := 1
	while r3.s.jet_on and n < 200:
		r3.step(Vector2.ZERO, J)
		n += 1
	near(r3.s.fuel, 0.0, 0.0, "si svuota")
	near(n / 60.0, 1.0, 0.035, "secondi di spinta totale")
	var vy := r3.s.vel.y
	r3.step(Vector2.ZERO, J)
	check(r3.s.vel.y < vy, "a zero la spinta si ferma")


func test_r5_velocita_verticale() -> void:
	var r := SimRig.new()
	r.step(Vector2.ZERO, J)
	r.step()
	var vy := r.s.vel.y
	r.step(Vector2.ZERO, J)
	near(r.s.vel.y, vy - 20.0 / 60.0, 0.01, "salendo già veloci non aggiunge spinta")
	r.run(6, Vector2.ZERO, J)
	check(r.s.fuel < 0.9, "ma consuma")
	r.run(20, Vector2.ZERO, J)
	near(r.s.vel.y, 4.0, 0.01, "si assesta a +4 m/s")
	var r2 := SimRig.new([], Vector3(0, 80, 0))
	r2.run(30)
	vy = r2.s.vel.y
	r2.run(12, Vector2.ZERO, J)
	near(r2.s.vel.y - vy, 2.0, 0.02, "accelerazione netta 10 m/s²")


func test_r5_ricarica() -> void:
	var r := SimRig.new([], Vector3(0, 3, 0))
	r.s.fuel = 0.0
	r.until(r.grounded, 200)
	r.run(24)
	near(r.s.fuel, 0.0, 0.001, "attesa di 0,4 s")
	r.run(60)
	near(r.s.fuel, 0.5, 0.01, "metà dopo 1,4 s")
	r.run(60)
	near(r.s.fuel, 1.0, 0.01, "pieno dopo 2,4 s")
	var r2 := SimRig.new([], Vector3(0, 100, 0))
	r2.s.fuel = 0.3
	r2.run(120)
	near(r2.s.fuel, 0.3, 0.0, "in aria non si ricarica")


## Cerca la sequenza più alta possibile: impulsi regolari, casuali e raffinamento locale.
func test_r5_limite_teorico() -> void:
	var best := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var best_seq := PackedByteArray()
	var tries := 0
	for start in range(1, 24, 2):
		for on: int in [1, 2, 3, 5, 8, 12, 20, 60]:
			for off: int in [1, 2, 3, 4, 6, 9]:
				var q := PackedByteArray()
				q.resize(150)
				for i in 150:
					q[i] = 1 if i >= start and (i - start) % (on + off) < on else 0
				var h := _sequence_height(q)
				tries += 1
				if h > best:
					best = h
					best_seq = q
	for k in 2500:
		var q := best_seq.duplicate()
		for m in rng.randi_range(1, 4):
			var a := rng.randi_range(1, 149)
			var v := rng.randi() & 1
			for i in range(a, mini(a + rng.randi_range(1, 6), 150)):
				q[i] = v
		var h := _sequence_height(q)
		tries += 1
		if h >= best:
			best = h
			best_seq = q
	check(best <= 7.2, "altezza massima trovata %.3f m, limite 7,2" % best)
	note("massimo trovato in %d sequenze: %.2f m (limite 7,2)" % [tries, best])


func _sequence_height(q: PackedByteArray) -> float:
	if _seq_rig == null:
		_seq_rig = SimRig.new()
	var r := _seq_rig
	r.place(Vector3(0, 0.01, 0))
	var y0 := r.s.pos.y
	r.step(Vector2.ZERO, J)
	for i in range(1, q.size()):
		r.step(Vector2.ZERO, J if q[i] else 0)
		if r.grounded():
			break
	return r.max_y - y0

var _seq_rig: SimRig


func test_r5_carburante_nei_limiti() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var r := SimRig.new()
	for i in 20000:
		r.step(Vector2.ZERO, rng.randi() & 3)
		if not check(r.s.fuel >= 0.0 and r.s.fuel <= 1.0, "carburante fuori scala: %f" % r.s.fuel):
			break


func test_r6_corsa_sul_muro() -> void:
	var r := SimRig.new([wall_left()])
	if not check(attach(r), "aggancio automatico"):
		return
	near(r.s.horizontal_speed(), 8.0, 0.01, "velocità")
	near(r.s.vel.y, 0.0, 0.0, "velocità verticale azzerata")
	var p0 := r.s.pos
	var fuel := r.s.fuel
	r.run(60, F, S)
	near(r.s.pos.y, p0.y, 0.01, "quota costante per 1 s")
	var n := 60
	while r.s.mode == M.WALL and n < 200:
		r.step(F, S)
		n += 1
	near(n / 60.0, 1.5, 0.02, "durata")
	spec(p0.z - r.s.pos.z, 12.0, "distanza")
	near(p0.y - r.s.pos.y, 0.5, 0.1, "quota persa")
	near(r.s.fuel, fuel, 0.0, "il carburante non cambia sul muro")
	near(r.s.horizontal_speed(), 8.0, 0.01, "conserva la velocità al distacco")
	r.until(func() -> bool: return r.s.mode != M.AIR, 100, F, S)
	check(r.grounded(), "la stessa parete non si riaggancia prima di toccare terra")
	r.step(F, S | J)
	check(r.until(func() -> bool: return r.s.mode == M.WALL, 40, F, S), "dopo aver toccato terra sì")


func test_r6_condizioni() -> void:
	var r := SimRig.new([wall_left()])
	r.run(200, F, S)
	check(r.grounded(), "a terra nessun aggancio")
	var r2 := SimRig.new([wall_left()])
	r2.run(20, F, S)
	r2.step(F, S | J)
	while r2.s.mode == M.AIR:
		r2.step(F, S)
		if r2.s.mode == M.WALL:
			check(r2.s.pos.y >= 0.5, "aggancio ad almeno 0,5 m (%.2f)" % r2.s.pos.y)
	var r3 := SimRig.new([wall_left()])
	r3.run(20, F, S)
	r3.step(F, J)
	check(not r3.until(func() -> bool: return r3.s.mode == M.WALL, 38), "senza avanti nessun aggancio")
	# In aria, ben oltre 0,5 m da terra, accanto alla parete: decide solo la velocità.
	for case: Array in [[3.85, false], [4.15, true]]:
		var r4 := SimRig.new([wall_left()], Vector3(0, 6, 0))
		r4.s.mode = M.AIR
		r4.s.vel = Vector3(0, 0, -case[0])
		var hooked := r4.until(func() -> bool: return r4.s.mode == M.WALL, 5, Vector2(0, 0.2))
		check(r4.s.pos.y > 5.0, "lontano da terra")
		check(hooked == case[1], "aggancio a %.2f m/s lungo il muro: %s" % [case[0], hooked])
	# E la quota: stessa velocità, piedi sotto e sopra 0,5 m.
	for case: Array in [[0.42, false], [0.62, true]]:
		var r6 := SimRig.new([wall_left()])
		r6.s.pos.y = case[0]
		r6.s.mode = M.AIR
		r6.s.vel = Vector3(0, 0.5, -7)
		r6.step(F, S)
		check((r6.s.mode == M.WALL) == case[1], "aggancio con i piedi a %.2f m" % case[0])
	for tilt: float in [9.0, -9.0, 12.0, -12.0]:
		var w := {"kind": "w", "pos": Vector3(-1.6, 0, -25), "size": Vector3(1, 30, 60), "rot": Vector3(0, 0, deg_to_rad(tilt))}
		var r5 := SimRig.new([w], Vector3(0, 0.01, 0))
		r5.run(20, F, S)
		r5.yaw = deg_to_rad(25)
		r5.step(F, S | J)
		var ok := r5.until(func() -> bool: return r5.s.mode == M.WALL, 45, F, S)
		check(ok == (absf(tilt) <= 10.0), "parete inclinata di %.0f°: aggancio %s" % [tilt, ok])


func test_r6_muro_e_jetpack() -> void:
	var r := SimRig.new([wall_left()])
	r.run(20, F, S)
	r.step(F, S | J)
	r.run(3, F, S)
	r.step(F, S | J)
	check(r.until(func() -> bool: return r.s.mode == M.WALL, 40, F, S | J), "aggancio con jetpack acceso")
	check(not r.s.jet_on, "il jetpack si spegne")
	var fuel := r.s.fuel
	r.run(30, F, S | J)
	near(r.s.fuel, fuel, 0.0, "salto tenuto sul muro non consuma")
	check(r.s.mode == M.WALL, "e non fa saltare")


func _corridor() -> SimRig:
	return SimRig.new([ArenaData.box("a", Vector3(-2.5, 0, -200), Vector3(-2, 30, 5)),
			ArenaData.box("b", Vector3(2, 0, -200), Vector3(2.5, 30, 5))], Vector3(-1.5, 0.01, 0))


func test_r7_salto_dal_muro() -> void:
	var r := SimRig.new([wall_left()])
	attach(r)
	r.run(20, F, S)
	var y := r.s.pos.y
	r.step(F, S | J)
	near(r.s.vel.x, 5.0, 0.3, "spinta opposta al muro")
	near(-r.s.vel.z, 8.0, 0.1, "velocità lungo il muro conservata")
	r.run(20, F, S | J)
	check(not r.s.jet_on, "il jetpack richiede di rilasciare e ripremere")
	near(r.max_y - y, 0.9, 0.05, "altezza guadagnata")
	r.step(F, S)
	r.step(F, S | J)
	check(r.s.jet_on, "ripremendo si accende")


func test_r7_tra_due_pareti() -> void:
	var r := _corridor()
	r.run(20, F, S)
	r.step(F, S | J)
	if not check(r.until(func() -> bool: return r.s.mode == M.WALL, 40, F, S), "prima parete"):
		return
	for i in 2:
		r.run(10, F, S)
		var y := r.s.pos.y
		r.step(F, S | J)
		if not check(r.until(func() -> bool: return r.s.mode == M.WALL, 80, F, S), "passa all'altra parete"):
			return
		check(y - r.s.pos.y <= 0.4, "quota persa %.2f" % (y - r.s.pos.y))
		note("passaggio tra pareti a 4 m: quota %+.2f m" % (r.s.pos.y - y))
	check(r.s.wall_runs == 3, "terza corsa")
	r.run(5, F, S)
	r.step(F, S | J)
	check(not r.until(func() -> bool: return r.s.mode == M.WALL, 60, F, S), "la quarta corsa non parte")
	r.until(r.grounded, 300, F, S)
	check(r.s.wall_runs == 0, "il conteggio si azzera a terra")


func test_r7_dopo_la_fine_del_muro() -> void:
	for case: Array in [[6, true], [7, false]]:
		var r := SimRig.new([wall_left(12.0)])
		attach(r)
		check(r.until(func() -> bool: return r.s.mode == M.AIR, 120, F, S), "il muro finisce")
		near(r.s.horizontal_speed(), 8.0, 0.02, "velocità conservata all'angolo esterno")
		r.s.fuel = 0.0
		r.run(case[0] - 1, F, S)
		r.step(F, S | J)
		check((r.s.vel.y > 5.0) == case[1], "salto %d passi dopo la fine del muro" % case[0])


func test_limite_angolo_interno() -> void:
	for a: float in [90.0, 120.0, 150.0, 60.0]:
		var dir := Vector3(sin(deg_to_rad(180.0 - a)), 0, -cos(deg_to_rad(180.0 - a)))
		var corner := Vector3(-0.6, 0, -14)
		var w2 := {"kind": "w", "pos": corner + dir * 10.0 + dir.cross(Vector3.UP) * -0.5 + Vector3(0, 10, 0),
				"size": Vector3(1, 20, 24), "rot": Vector3(0, atan2(-dir.x, -dir.z), 0)}
		var r := SimRig.new([wall_left(), w2])
		if not check(attach(r), "aggancio prima dell'angolo"):
			continue
		var still := 0
		for i in 240:
			var p := r.s.pos
			r.step(F, S)
			if not check(not r.inside_geometry(), "angolo %.0f°: dentro il muro" % a):
				break
			still = still + 1 if r.s.mode == M.WALL and p.distance_to(r.s.pos) < 0.01 else 0
			if not check(still < 5, "angolo %.0f°: incastrato" % a):
				break
		check(r.s.mode != M.WALL, "angolo %.0f°: alla fine si stacca" % a)


func test_limite_soffitto() -> void:
	var roof := ArenaData.box("s", Vector3(-20, 3, -20), Vector3(20, 3.4, 20))
	var r := SimRig.new([roof])
	r.step(Vector2.ZERO, J)
	r.run(5)
	var before := r.s.fuel
	r.run(120, Vector2.ZERO, J)
	check(r.max_y + 1.8 <= 3.01, "nessun attraversamento (%.2f)" % (r.max_y + 1.8))
	near(r.s.fuel, 0.0, 0.3, "contro il soffitto consuma")
	check(before > r.s.fuel, "carburante calato")
	check(r.until(r.grounded, 120), "ricade")


func test_limite_urto_frontale() -> void:
	var w := ArenaData.box("w", Vector3(-10, 0, -12), Vector3(10, 10, -11))
	for deg: float in [0.0, 15.0, 25.0]:
		var r := SimRig.new([w])
		r.yaw = deg_to_rad(deg)
		r.run(70, F, S)
		r.step(F, S | J)
		var ok := r.until(func() -> bool: return r.s.mode == M.WALL, 35, F, S)
		check(not ok, "urto a %.0f° dalla perpendicolare: nessun aggancio" % deg)
		check(r.s.pos.z > -10.61, "non attraversa")


## A terra contro un ostacolo la velocità è quella vera: zero di fronte, lungo la parete di lato.
func test_limite_corsa_contro_ostacoli() -> void:
	for low: bool in [false, true]:
		var piece := ArenaData.box("w", Vector3(-80, 1.2 if low else 0.0, -5), Vector3(80, 4, -4))
		for case: Array in [[0, 5.0], [S, 7.5]]:
			for deg: float in [0.0, 20.0, 45.0, 70.0]:
				var r := SimRig.new([piece])
				r.yaw = deg_to_rad(deg)
				r.run(150, F, case[0])
				var from := r.s.pos
				r.run(30, F, case[0])
				var what := "%s, %.0f°, %.1f m/s" % ["passaggio basso" if low else "parete", deg, case[1]]
				near(from.distance_to(r.s.pos) * 2.0, case[1] * sin(deg_to_rad(deg)), 0.1, what + ": metri al secondo")
				near(r.s.horizontal_speed(), case[1] * sin(deg_to_rad(deg)), 0.1, what + ": velocità")
				check(r.s.pos.z > -3.61, what + ": non attraversa")


func test_limite_terra_e_muro() -> void:
	var r := SimRig.new([wall_left()], Vector3(0, 0.01, 0))
	attach(r)
	# Pedana che sale incontro ai piedi: vince la terra.
	var r2 := SimRig.new([wall_left(), ArenaData.box("p", Vector3(-0.6, 0, -60), Vector3(4, r.s.pos.y - 0.2, -14))])
	attach(r2)
	r2.until(func() -> bool: return r2.s.mode != M.WALL, 120, F, S)
	check(r2.until(r2.grounded, 60, F, S), "tocca terra e resta a terra")
	r2.run(20, F, S)
	check(r2.grounded(), "a terra accanto al muro non si aggancia")


func test_limite_pareti_sottili() -> void:
	var thin := ArenaData.box("w", Vector3(-20, 0, -5.2), Vector3(20, 30, -5))
	for i in 40:
		var r := SimRig.new([thin], Vector3(0, 5, -3.0 - i * 0.01))
		r.s.mode = M.AIR
		r.s.vel = Vector3(0, 0, -12)
		r.s.takeoff_speed = 12.0
		r.run(20)
		check(r.s.pos.z > -4.61, "12 m/s contro parete da 0,2 m (z=%.2f)" % r.s.pos.z)
	for i in 40:
		var r := SimRig.new([{"kind": "f", "no_floor": true, "pos": Vector3(0, -0.1, 0), "size": Vector3(20, 0.2, 20)}], Vector3(0, 20 + i * 0.03, 0))
		r.s.vel = Vector3(0, -40, 0)
		r.run(60)
		check(r.s.pos.y > -0.01, "40 m/s in caduta su lastra da 0,2 m (y=%.2f)" % r.s.pos.y)
	for i in 60:
		var r := SimRig.new([ArenaData.box("s", Vector3(-1, 0, -6), Vector3(1, 6, -5))], Vector3(-1.5 + i * 0.05, 4, -3))
		r.s.vel = Vector3(0, -20, -12)
		r.s.takeoff_speed = 12.0
		for k in 40:
			r.step(F)
			if not check(not r.inside_geometry(), "spigolo: compenetrazione con x=%.2f" % (-1.5 + i * 0.05)):
				break
