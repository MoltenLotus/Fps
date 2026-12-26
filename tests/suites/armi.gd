extends TestSuite
## R18-R21: tabella delle armi, tempi per uccidere, sparo in ogni stato, dispersione, rinculo,
## ricarica, cambio, zone colpibili, quarta arma.

const J := PlayerCmd.JUMP
const C := PlayerCmd.CROUCH
const S := PlayerCmd.SPRINT
const FIRE := PlayerCmd.FIRE
const AIM := PlayerCmd.AIM
const R := PlayerCmd.RELOAD
const F := Vector2(0, 1)
const N := Vector2.ZERO
const MODE := PlayerState.Mode


## Un passo con arma richiesta; restituisce il colpo partito.
func _step(r: SimRig, buttons := 0, move := N, weapon := 0, pitch := 0.0) -> Shot:
	r.sim.step(r.s, PlayerCmd.make(move, r.yaw, pitch, buttons, weapon))
	return r.sim.shot


## Passi (dal primo compreso) in cui parte un colpo.
func _shots(r: SimRig, n: int, buttons := 0, move := N) -> Array:
	var out := []
	for i in n:
		if _step(r, buttons, move) != null:
			out.append(i)
	return out


func test_r18_tabella() -> void:
	var w := GameConfig.new().weapons
	check(w.size() == 3, "tre armi")
	check([w[0].magazine, w[1].magazine, w[2].magazine] == [30, 6, 5], "caricatori")
	check([w[0].interval_ticks, w[1].interval_ticks, w[2].interval_ticks] == [6, 48, 72], "cadenza in passi")
	check([w[0].reload_ticks, w[1].reload_ticks, w[2].reload_ticks] == [120, 144, 156], "ricarica in passi")
	check([w[0].aim_ticks, w[1].aim_ticks, w[2].aim_ticks] == [12, 12, 21], "mira in passi")
	check([w[0].raise_ticks, w[1].raise_ticks, w[2].raise_ticks] == [9, 9, 15], "alzata in passi")
	check([w[0].draw_ticks, w[1].draw_ticks, w[2].draw_ticks] == [24, 24, 30], "cambio in passi")
	var cases := [[0, 20, false, 20], [0, 32.5, false, 18], [0, 45, false, 15], [0, 90, false, 15], [0, 10, true, 30],
			[0, 45, true, 23], [1, 6, false, 15], [1, 11, true, 10], [1, 16, false, 5], [2, 99, false, 80], [2, 99, true, 160]]
	for c: Array in cases:
		near(w[c[0]].damage_at(c[1], c[2]), c[3], 0, "danno di %s a %s m, testa %s" % [w[c[0]].name, c[1], c[2]])
	near(GameConfig.new().weapons[2].zoom, 4.0, 0, "zoom")


## Colpi e passi per uccidere, sparando davvero sul server.
func _kill(weapon: int, distance: float, head: bool, buttons := FIRE) -> Array:
	var d := Duel.new()
	d.player(d.ids[0]).state.weapon = weapon
	d.place(d.ids[0], Vector3(0, 0.002, 0))
	d.place(d.ids[1], Vector3(0, 0.002, -distance))
	d.attack(d.ids[0], d.ids[1], head, buttons & ~FIRE)
	d.run(40)
	var first := d.player(d.ids[0]).state.shots
	d.attack(d.ids[0], d.ids[1], head, buttons, weapon != 0)
	var start := -1
	for i in 400:
		d.run(1)
		if start < 0 and d.player(d.ids[0]).state.shots != first:
			start = i
		if d.player(d.ids[1]).state.dead:
			return [d.player(d.ids[0]).state.shots - first, i - start]
	return [-1, -1]


func test_r19_tempi_per_uccidere() -> void:
	for c: Array in [[0, 5.0, false, 5, 24], [0, 19.5, false, 5, 24], [0, 19.5, true, 4, 18], [0, 46.0, false, 7, 36], [0, 46.0, true, 5, 24],
			[1, 6.0, false, 1, 0], [1, 6.0, true, 1, 0], [2, 5.0, false, 2, 72], [2, 95.0, false, 2, 72], [2, 95.0, true, 1, 0]]:
		var got := _kill(c[0], c[1], c[2], FIRE | AIM)
		check(got == [c[3], c[4]], "arma %d a %.0f m, testa %s: %s invece di %s" % [c[0], c[1], c[2], got, [c[3], c[4]]])
	var ten := _kill(1, 10.0, false, FIRE | AIM)
	check(ten[0] >= 2 and ten[1] >= 48, "pompa a 10 m: %s" % [ten])


## Il colpo unico della pompa non dipende dalla fortuna: 400 rosate diverse.
func test_r19_pompa_sempre_letale() -> void:
	for c: Array in [[6.0, MODE.GROUND, 0], [5.0, MODE.AIR, 0], [5.0, MODE.SLIDE, 0], [6.0, MODE.GROUND, 5]]:
		var d := Duel.new()
		var a := d.player(d.ids[0])
		a.state.weapon = 1
		d.place(d.ids[0], Vector3.ZERO)
		d.place(d.ids[1], Vector3(0, 0, -c[0]))
		a.state.mode = c[1]
		a.state.vel = Vector3(c[2], 0, 0)
		var worst := 999
		for n in 400:
			var shot := Shot.new()
			shot.player = a.id
			shot.weapon = 1
			shot.number = n
			shot.origin = a.state.eyes(d.server.cfg)
			var cmd := Duel.look(a.state, d.server.cfg, Vector3(0, 1, -c[0]))
			shot.yaw = cmd.yaw_rad()
			shot.pitch = cmd.pitch_rad()
			shot.spread = WeaponSim.spread(a.state, d.server.cfg)
			var hits := d.server.combat.resolve(shot, d.server.tick_count, d.server.players, d.server.tick_count)
			worst = mini(worst, hits[0].damage if hits.size() == 1 else 0)
		check(worst >= 100, "a %.0f m, stato %d: danno minimo %d" % [c[0], c[1], worst])


## In volo sparo e mira non cambiano nulla del movimento, e il colpo parte subito.
func test_r20_sparo_in_ogni_stato() -> void:
	var wall := [ArenaData.box("w", Vector3(0.6, 0, -60), Vector3(1.6, 8, 4))]
	var hold := {
		"in aria": func(i: int) -> Array: return [F, S | (J if i == 25 else 0)],
		"jetpack": func(i: int) -> Array: return [F, S | (J if i == 25 or i > 32 else 0)],
		"scivolata": func(i: int) -> Array: return [F, S | (C if i >= 30 else 0)],
		"muro": func(i: int) -> Array: return [Vector2(0.2, 1), S | (J if i == 25 else 0)],
	}
	for name: String in hold:
		var plain := SimRig.new(wall if name == "muro" else [])
		var armed := SimRig.new(wall if name == "muro" else [])
		var want: Callable = {
			"in aria": func(s: PlayerState) -> bool: return s.mode == MODE.AIR and not s.jet_on,
			"jetpack": func(s: PlayerState) -> bool: return s.jet_on,
			"scivolata": func(s: PlayerState) -> bool: return s.mode == MODE.SLIDE,
			"muro": func(s: PlayerState) -> bool: return s.mode == MODE.WALL,
		}[name]
		var tested := 0
		for i in 200:
			var c: Array = hold[name].call(i)
			var inside: bool = want.call(plain.s) # Già nello stato quando si preme.
			plain.step(c[0], c[1])
			if tested > 0 and not inside:
				break
			var shot := _step(armed, c[1] | (FIRE | AIM if inside else 0), c[0])
			if inside:
				if tested == 0:
					check(shot != null, "%s: il colpo parte subito" % name)
				tested += 1
			if not check(plain.s.pos == armed.s.pos and plain.s.vel == armed.s.vel and plain.s.mode == armed.s.mode
					and plain.s.fuel == armed.s.fuel, "%s: stesso movimento con e senza sparo (passo %d)" % [name, i]):
				break
		check(tested >= 20, "%s: stato provato per %d passi" % [name, tested])
	for b: int in [0, C]:
		var r := SimRig.new()
		r.run(20, N, b)
		check(_step(r, b | FIRE) != null, "a terra%s: colpo immediato" % (" abbassati" if b else ""))


func test_r20_sprint_sospeso() -> void:
	for w in 3:
		var ticks: int = GameConfig.new().weapons[w].raise_ticks
		var r := SimRig.new()
		r.s.weapon = w
		r.run(30, F, S)
		check(r.s.sprinting, "in sprint")
		# Tocco di un solo passo: il colpo parte comunque, ad arma alzata.
		var first := -1
		var resumed := -1
		for i in 60:
			if _step(r, S | (FIRE if i == 0 else 0), F) != null:
				first = i
			if i == 0:
				check(not r.s.sprinting, "lo sprint si ferma subito")
			elif resumed < 0 and r.s.sprinting:
				resumed = i
		check(first == ticks, "arma %d: colpo dopo %d passi invece di %d" % [w, first, ticks])
		check(resumed == maxi(13, ticks + 1) or resumed == ticks, "arma %d: sprint ripreso dopo %d passi" % [w, resumed])
	var r := SimRig.new()
	r.run(30, F, S)
	r.run(20, F, S | FIRE)
	spec(r.s.horizontal_speed(), 5.0, "sparando si corre normalmente")
	r.run(20, F, S | AIM)
	spec(r.s.horizontal_speed(), 3.5, "in mira 3,5 m/s")
	r.run(20, F, S | AIM | C)
	spec(r.s.horizontal_speed(), 2.5, "in mira abbassati 2,5 m/s")
	r.run(20, F, S | AIM)
	r.run(11, F, S)
	check(not r.s.sprinting, "prima di 0,2 s niente sprint")
	r.run(3, F, S)
	check(r.s.sprinting, "poi riprende da solo")
	r.step(F, S | R)
	check(r.s.reload > 0 and r.s.sprinting, "ricaricare non toglie lo sprint")
	# Atterrando con il tasto già tenuto l'alzata non riparte.
	r = SimRig.new()
	r.run(30, F, S)
	r.step(F, S | J)
	var before := r.s.shots
	var landed := false
	for i in 80:
		_step(r, S | FIRE, F)
		landed = landed or r.grounded()
		check(r.s.raise == 0, "mai arma da alzare")
	check(landed and r.s.shots - before >= 13, "fuoco continuo attraverso l'atterraggio (%d colpi)" % (r.s.shots - before))


func test_abbassati_sparando() -> void:
	var r := SimRig.new()
	r.run(30, F, S)
	r.run(5, F, S | FIRE)
	r.step(F, S | FIRE | C)
	check(r.s.mode == MODE.GROUND and r.s.crouched, "sparando in corsa ci si accovaccia")
	r = SimRig.new()
	r.run(30, F, S)
	r.step(F, S | FIRE | C)
	check(r.s.mode == MODE.GROUND, "anche premendo insieme")
	r = SimRig.new()
	r.run(30, F, S)
	r.run(3, F, S | C)
	check(r.s.mode == MODE.SLIDE and _step(r, S | C | FIRE, F) != null and r.s.mode == MODE.SLIDE, "scivolata già iniziata: continua e si spara")
	r = SimRig.new()
	r.run(30, F, S)
	r.step(F, S | J)
	r.run(10, F, S | FIRE)
	r.run(2, F, S | FIRE | C)
	check(r.until(func() -> bool: return r.s.mode == MODE.SLIDE, 60, F, S | FIRE), "salto in sprint, sparo e tocco: scivolata all'atterraggio")


func test_r21_pressione_anticipata_e_automatico() -> void:
	var r := SimRig.new()
	check(_shots(r, 60, FIRE) == range(0, 60, 6), "automatico: un colpo ogni 6 passi")
	for early: int in [6, 7]:
		r = SimRig.new()
		r.s.weapon = 1
		_step(r, FIRE)
		_shots(r, 47 - early)
		_step(r, FIRE) # 48 - early passi dopo il primo colpo.
		var out := _shots(r, 20)
		check(out == ([early - 1] if early <= 6 else []), "pressione %d passi prima: %s" % [early, out])
	for w: int in [1, 2]:
		r = SimRig.new()
		r.s.weapon = w
		check(_shots(r, 200, FIRE) == [0], "arma %d: tenere premuto non ripete" % w)


func test_r21_dispersione() -> void:
	var cfg := GameConfig.new()
	for w in 3:
		var shot := Shot.new()
		shot.player = 3
		shot.weapon = w
		shot.spread = 3.0
		shot.yaw = 1.0
		shot.pitch = 0.3
		var axis := Basis.from_euler(Vector3(0.3, 1.0, 0)) * Vector3.FORWARD
		var sum := Vector3.ZERO
		var worst := 0.0
		for i in 10000:
			shot.number = i / cfg.weapons[w].pellets
			var dir := shot.direction(i % cfg.weapons[w].pellets)
			worst = maxf(worst, rad_to_deg(axis.angle_to(dir)))
			sum += dir / dir.dot(axis)
		check(worst <= 3.001 and worst > 2.9, "cono di 3°: massimo %.4f°" % worst)
		var off := rad_to_deg(axis.angle_to(sum))
		check(off < 0.15, "media a %.4f° dal centro" % off)
	# Attraverso la rete la direzione resta la stessa entro 0,01°.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 500:
		var a := Shot.new()
		a.player = rng.randi_range(1, 8)
		a.weapon = rng.randi_range(0, 7)
		a.number = rng.randi() & 0xFFFF
		a.yaw = rng.randf_range(-PI, PI)
		a.pitch = rng.randf_range(-1.55, 1.55)
		a.spread = rng.randf_range(0, 5)
		a.tick = 70000 + i
		a.hits = rng.randi() & 0xFFFF
		var b: Shot = Protocol.read_events(Protocol.events(70100 + i, 1, Protocol.shot_event(a)))[0]
		check(b.tick == a.tick and b.hits == a.hits and b.number == a.number, "evento letto")
		if not check(rad_to_deg(a.direction(2).angle_to(b.direction(2))) < 0.01, "direzione uguale entro 0,01°"):
			break


func test_r18_dispersione_per_stato() -> void:
	var want := [[1.0, 1.6, 2.2, 0.2, 0.6], [3.0, 3.0, 3.5, 2.5, 3.0], [3.0, 4.0, 5.0, 0.0, 0.4]]
	for w in 3:
		var got := []
		for c: Array in [[N, 0, 0], [F, 0, 0], [N, 0, J], [F, AIM, 0], [N, AIM, J]]:
			var r := SimRig.new()
			r.s.weapon = w
			r.run(25, c[0], c[1])
			if c[2]:
				r.step(c[0], c[1] | J)
				r.run(5, c[0], c[1])
			got.append(snappedf(_step(r, c[1] | FIRE, c[0]).spread, 0.001))
		check(got == want[w], "arma %d: %s invece di %s" % [w, got, want[w]])
		# La mira vale solo a tempo trascorso per intero.
		var r := SimRig.new()
		r.s.weapon = w
		var ticks := r.cfg.weapons[w].aim_ticks
		r.run(ticks - 1, N, AIM)
		check(snappedf(_step(r, AIM | FIRE).spread, 0.001) == want[w][0], "arma %d: un passo prima vale ancora quella normale" % w)
		r = SimRig.new()
		r.s.weapon = w
		r.run(ticks, N, AIM)
		check(snappedf(_step(r, AIM | FIRE).spread, 0.001) == want[w][3], "arma %d: mira completata" % w)


func test_r21_rinculo() -> void:
	var r := SimRig.new()
	var pitches := []
	for i in 120:
		var shot := _step(r, FIRE)
		if shot != null:
			pitches.append(rad_to_deg(shot.pitch))
	near(pitches[0], 0.0, 0.001, "il primo colpo va dove si guarda")
	near(pitches[1], 0.35, 0.001, "il secondo è più in alto di 0,35°")
	near(pitches[-1], 3.5, 0.001, "massimo 3,5°")
	check(absf(r.s.recoil.x) <= 3.5, "scarto di lato limitato")
	var r2 := SimRig.new()
	r2.s.weapon = 2
	_step(r2, FIRE)
	near(r2.s.recoil.y, 4.0, 0.001, "precisione 4°")
	r2.run(6)
	near(r2.s.recoil.y, 4.0, 0.001, "fermo per 0,12 s")
	r2.run(15)
	near(r2.s.recoil.y, 2.0, 0.001, "poi torna a 8°/s")
	r2.run(30)
	check(r2.s.recoil == Vector2.ZERO, "fino a zero")
	r2 = SimRig.new()
	r2.s.recoil.y = 3.5
	r2.s.recoil_wait = 5
	near(rad_to_deg(_step(r2, FIRE, N, 0, 1.55).pitch), 89.0, 0.001, "sguardo entro 89°")


func test_r21_ricarica() -> void:
	var r := SimRig.new()
	_step(r, R)
	check(r.s.reload == 0, "caricatore pieno: niente ricarica")
	_shots(r, 13, FIRE)
	check(r.s.ammo(r.cfg) == 27, "tre colpi usati")
	_step(r, R)
	r.run(119)
	check(r.s.ammo(r.cfg) == 27 and r.s.reload == 1, "nessuna munizione prima della fine")
	r.step()
	check(r.s.ammo(r.cfg) == 30, "tutte insieme dopo 2,0 s")
	# Da sola, a caricatore vuoto.
	r = SimRig.new()
	var out := _shots(r, 174 + 120, FIRE)
	check(out.size() == 30 and r.s.reload == 1, "30 colpi, poi ricarica da sola (%d, %d)" % [out.size(), r.s.reload])
	_step(r, 0)
	check(_step(r, FIRE) != null, "di nuovo pronto")
	# Il cambio la annulla e conserva i caricatori.
	r = SimRig.new()
	_shots(r, 13, FIRE)
	_step(r, R)
	r.run(110)
	_step(r, 0, N, 2)
	check(r.s.weapon == 1 and r.s.reload == 0, "cambio: ricarica annullata")
	_step(r, 0, N, 1)
	r.run(60)
	check(r.s.weapon == 0 and r.s.ammo(r.cfg) == 27, "le munizioni sono quelle di prima")
	_step(r, FIRE)
	_step(r, R)
	_step(r, 0)
	_step(r, FIRE)
	check(r.sim.dry and r.sim.shot == null, "sparo in ricarica: scatto a vuoto")


## La ricarica toglie la mira un passo alla volta, come rilasciando il tasto; se resta tenuto si
## rientra a ricarica finita. Vale anche per la velocità a terra.
func test_r21_ricarica_toglie_la_mira() -> void:
	for weapon in 3:
		var r := SimRig.new()
		r.s.weapon = weapon
		var w := r.cfg.weapons[weapon]
		var full := w.aim_ticks
		check(_step(r, FIRE) != null, "%s: un colpo" % w.name)
		r.run(90, F, AIM)
		check(r.s.aim == full, "%s: in mira" % w.name)
		spec(r.s.horizontal_speed(), 3.5, "%s: velocità in mira" % w.name)
		_step(r, AIM | R, F)
		check(r.s.reload == w.reload_ticks, "%s: ricarica iniziata" % w.name)
		for i in range(1, w.reload_ticks):
			_step(r, AIM, F)
			if not check(r.s.aim == maxi(full - i, 0) and WeaponSim.spread(r.s, r.cfg) == w.spread_move, "%s: passo %d di ricarica, mira %d" % [w.name, i, r.s.aim]):
				break
		check(r.s.reload == 1, "%s: ricarica quasi finita" % w.name)
		spec(r.s.horizontal_speed(), 5.0, "%s: velocità in ricarica" % w.name)
		r.run(full, F, AIM)
		check(r.s.reload == 0 and r.s.aim == full, "%s: rientrati in mira dopo %d passi (%d)" % [w.name, full, r.s.aim])
		r.run(30, F, AIM)
		spec(r.s.horizontal_speed(), 3.5, "%s: di nuovo lenti" % w.name)
		# Tasto lasciato durante la ricarica: non si rientra.
		_step(r, FIRE)
		r.run(90)
		_step(r, AIM | R)
		r.run(10, N, AIM)
		r.run(w.reload_ticks + full)
		check(r.s.reload == 0 and r.s.aim == 0, "%s: tasto lasciato, niente mira" % w.name)
	# Anche quando parte da sola, a caricatore vuoto.
	var e := SimRig.new()
	_shots(e, 200, FIRE | AIM)
	check(e.s.reload > 0 and e.s.aim == 0, "ricarica da sola: fuori dalla mira")


func test_r21_cambio_arma() -> void:
	var r := SimRig.new()
	r.run(20, N, AIM)
	check(r.s.aim == 12, "in mira")
	_step(r, AIM | FIRE, N, 3)
	check(r.s.weapon == 2 and r.s.aim == 0, "il cambio esce dalla mira")
	for i in 29:
		check(_step(r, AIM | (FIRE if i % 2 else 0)) == null and r.s.aim == 0, "durante il cambio non si spara né si mira")
	r.run(21, N, AIM)
	check(r.s.aim == 21, "a cambio finito si rientra in mira")
	_step(r, 0, N, 1)
	_step(r, 0, N, 3)
	_step(r, 0, N, 2)
	check(r.s.weapon == 1 and r.s.draw == 24, "vale l'ultima richiesta")
	for bad: int in [4, 9, 15]:
		_step(r, 0, N, bad)
		check(r.s.weapon == 1, "arma inesistente %d ignorata" % bad)
	# Cambiare e tornare non salta la cadenza.
	r = SimRig.new()
	r.s.weapon = 2
	_step(r, FIRE)
	var i := 0
	var weapons := {1: 1, 26: 3}
	while i < 200:
		i += 1
		if _step(r, FIRE if i > 26 and i % 2 else 0, N, weapons.get(i, 0)) != null:
			break
	check(i >= 72, "precisione, cambio e ritorno: secondo colpo dopo %d passi" % i)


func test_r21_zone_colpibili() -> void:
	var cfg := GameConfig.new()
	var at := Vector3(0, 0, -10)
	var ray := func(y: float, x := 0.0, low := false) -> Vector2:
		return HitZones.hit(Vector3(x, y, 0), Vector3.FORWARD, at, low, cfg)
	near(ray.call(1.0).x, 10 - 0.32, 1e-4, "superficie del corpo")
	check(ray.call(1.0).y == 0.0 and ray.call(1.62).y == 1.0 and ray.call(1.78).y == 1.0, "corpo e testa")
	check(ray.call(1.80).x == INF and ray.call(1.0, 0.33).x == INF and ray.call(1.62, 0.18).x == INF, "fuori dalle zone")
	check(ray.call(0.02).x < INF and ray.call(-0.01).x == INF, "piedi")
	check(ray.call(0.83, 0, true).y == 1.0 and ray.call(0.4, 0, true).y == 0.0 and ray.call(1.02, 0, true).x == INF, "da abbassati")
	# Dall'alto attraversa testa e corpo: vale la testa.
	check(HitZones.hit(Vector3(0, 5, -10), Vector3.DOWN, at, false, cfg).y == 1.0, "entrambe: testa")
	check(HitZones.hit(Vector3(0, 0.5, -10), Vector3.DOWN, at, false, cfg) == Vector2(0, 0), "da dentro: distanza zero")
	check(HitZones.hit(Vector3(0, 1, 0), Vector3.BACK, at, false, cfg).x == INF, "dietro le spalle no")


func test_primo_giocatore_e_pareti() -> void:
	var d := Duel.new(3, [ArenaData.box("w", Vector3(-1, 0, -31), Vector3(1, 0.5, -30))])
	d.place(d.ids[0], Vector3(0, 0.002, 0))
	d.place(d.ids[1], Vector3(0, 0.002, -5))
	d.place(d.ids[2], Vector3(0, 0.002, -10))
	d.attack(d.ids[0], d.ids[2])
	d.run(1)
	check(d.player(d.ids[1]).hp == 80 and d.player(d.ids[2]).hp == 100, "un colpo ferisce solo il primo")
	d.place(d.ids[1], Vector3(0, 0.002, 0))
	d.run(6)
	check(d.player(d.ids[1]).hp == 70, "sovrapposti: colpito a distanza zero (gli occhi sono nella testa altrui)")
	d.place(d.ids[1], Vector3(50, 0.002, 0))
	d.place(d.ids[2], Vector3(0, 0.002, -33))
	for buttons: int in [AIM, AIM | FIRE]:
		d.orders[d.ids[0]] = func(p: GameServer.Player) -> PlayerCmd:
			return Duel.look(p.state, d.server.cfg, Vector3(0, 0.3, -33), buttons)
		d.run(40)
	check(d.player(d.ids[0]).state.ammo(d.server.cfg) < 25, "colpi sparati")
	check(d.player(d.ids[2]).hp == 100, "la parete ferma i colpi")
	d.attack(d.ids[0], d.ids[2], true, AIM | FIRE)
	d.run(40)
	check(d.player(d.ids[2]).hp < 100, "ciò che sporge si colpisce")


func test_formati() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	check(PlayerCmd.BYTES == 10, "comando di 10 byte")
	for i in 200:
		var c := PlayerCmd.make(Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)), rng.randf_range(-9, 9), rng.randf_range(-2, 2), rng.randi(), rng.randi())
		c.shown = rng.randi() & 0xFFFF
		var b := PackedByteArray()
		b.resize(20)
		c.write(b, 5)
		var o := PlayerCmd.read(b, 5)
		check([o.buttons, o.weapon, o.shown, o.move_x, o.move_y, o.yaw, o.pitch] == [c.buttons, c.weapon, c.shown, c.move_x, c.move_y, c.yaw, c.pitch], "comando invariato")
	# Stato reale a metà di una sparatoria, con tutte le armi usate.
	var r := SimRig.new()
	for i in 400:
		_step(r, S | (FIRE if i % 7 < 3 else 0) | (AIM if i % 50 > 30 else 0) | (J if i % 90 == 5 else 0), F, 1 + i / 60 % 3 if i % 60 == 0 else 0)
		r.s.id = 5
		r.s.used |= 0xC8 << 56
		var b := PackedByteArray()
		b.resize(PlayerState.BYTES)
		r.s.write(b, 0)
		var o := PlayerState.read(b, 0)
		if not check(o.nearly_equals(r.s) and o.copy().nearly_equals(r.s), "stato invariato al passo %d" % i):
			break
	var bad := PackedByteArray()
	bad.resize(PlayerState.BYTES)
	bad.encode_u8(84, 8)
	check(PlayerState.read(bad, 0) == null, "arma fuori formato rifiutata")


## Basta una riga: la quarta arma esiste sul server e arriva ai client da sola.
func test_r18_quarta_arma() -> void:
	var lan := Lan.new()
	var row := WeaponDef.ROWS[0].duplicate()
	row.merge({"name": "Prova", "model": "ignoto", "sound": "", "damage": 35, "damage_far": 35, "magazine": 3, "interval": 0.5, "reload": 1.0}, true)
	lan.server.cfg.weapons.append(WeaponDef.from_row(row))
	var a := lan.join(60.0)
	var b := lan.join(60.0)
	lan.run(120)
	check(a.cfg.weapons.size() == 4 and a.cfg.weapons[3].name == "Prova" and a.cfg.weapons[3].magazine == 3, "ricevuta dal client")
	lan.player(a).state.pos = Vector3(-14, 0.01, 0)
	lan.player(b).state.pos = Vector3(-10, 0.01, 0)
	lan.run(20)
	var fired: Array = []
	a.fired.connect(fired.append)
	lan.run(150, func(k: int, c: GameClient) -> PlayerCmd:
		return PlayerCmd.new() if k else Duel.look(c.state, c.cfg, Vector3(-10, 1, 0), AIM | (FIRE if c.state.draw == 0 else 0), N, 4))
	check(fired.size() >= 3 and fired[0].weapon == 3, "spara dal client (%d colpi)" % fired.size())
	check(lan.player(b).score.deaths == 1, "e uccide sul server")
	check(a.remote_view(b.id, a.render_tick()) != null and b.remote_view(a.id, b.render_tick()).weapon == 3, "gli altri vedono l'arma")
	lan.close()


func test_r18_valori_assurdi_rifiutati() -> void:
	var cfg := GameConfig.new()
	var good := Protocol.welcome(1, cfg)
	check(Protocol.read_welcome(good, GameConfig.new()) == 1, "valori buoni accettati")
	var first := 2 + GameConfig.SYNCED.size() * 4 + 1
	for bad: float in [NAN, INF, -1.0, 1e9]:
		for field in WeaponDef.FIELDS.size():
			var w := good.duplicate()
			w.encode_float(first + field * 4, bad)
			check(Protocol.read_welcome(w, GameConfig.new()) == -1, "campo %d = %s rifiutato" % [field, bad])
	for cut in range(1, 60):
		check(Protocol.read_welcome(good.slice(0, good.size() - cut), GameConfig.new()) == -1, "messaggio tronco rifiutato")
	var none := good.duplicate()
	none[first - 1] = 9
	check(Protocol.read_welcome(none, GameConfig.new()) == -1, "nove armi rifiutate")
	var lan := Lan.new()
	lan.server.cfg.weapons[0].damage = 5000.0
	var c := lan.join()
	lan.run(10)
	check(c.end_reason == GameClient.End.BAD_DATA, "il client esce con il suo motivo")
	lan.close()
