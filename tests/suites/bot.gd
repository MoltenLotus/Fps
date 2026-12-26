extends TestSuite
## R27-R28: percezione leale, reazione, precisione, scelta dell'arma, spostamenti, partita di
## dieci minuti, ripetibilità.

const D := BotBrain.Difficulty
const NAMES := ["facile", "normale", "difficile"]
const REACTION := [36, 21, 12]
const TURN := [180.0, 300.0, 450.0]

var _cfg := GameConfig.new()


## Vista che annota i colpi altrui, con i pallini andati a segno.
class Ear:
	extends BotView
	var heard: Array[Shot] = []

	func _on_shot(shot: Shot) -> void:
		heard.append(shot)


## Primo partecipante con un cervello vero, gli altri comandati dalla prova.
func _real(d: Duel, difficulty: int, seed_: int) -> GameServer.Player:
	var p := d.player(d.ids[0])
	p.brain = BotBrain.create(difficulty, Shot.mix(seed_))
	return p


## Vista di prova: occhi in `at` rivolti a -Z, nemico in `enemy`.
func _eye(pieces: Array) -> Duel:
	var d := Duel.new(2, pieces)
	d.place(d.ids[0], Vector3(0, 0.002, 0))
	return d


func _sees(d: Duel, at: Vector3) -> bool:
	d.place(d.ids[1], at)
	d.player(d.ids[0]).view.contacts.clear()
	d.run(4)
	return not d.player(d.ids[0]).view.visible_contacts().is_empty()


func test_r27_vista() -> void:
	var d := _eye([ArenaData.box("wall", Vector3(-3, 0, -6), Vector3(3, 3, -5)), ArenaData.box("low", Vector3(20, 0, -20), Vector3(26, 1.4, -19))])
	for side: float in [-1.0, 1.0]:
		for deg: float in [52.0, 58.0, 90.0, 180.0]:
			var at := Vector3(sin(deg_to_rad(deg)) * side, 0, -cos(deg_to_rad(deg))) * 12.0 + Vector3(0, 0.002, 0)
			check(_sees(d, at) == (deg < 55.0), "nemico a %.0f° (lato %+.0f)" % [deg, side])
	check(not _sees(d, Vector3(0, 0.002, -10)), "dietro una parete non si vede")
	d.place(d.ids[0], Vector3(23, 0.002, -10))
	check(_sees(d, Vector3(23, 0.002, -23)), "sporge la testa: si vede")
	check(not d.player(d.ids[0]).view.contacts.values()[0].chest, "e il busto risulta coperto")
	d.server.close()


func test_r27_memoria() -> void:
	var d := _eye([ArenaData.box("wall", Vector3(4, 0, -20), Vector3(5, 3, 0))])
	var view := d.player(d.ids[0]).view
	check(_sees(d, Vector3(2, 0.002, -10)), "in vista")
	d.orders[d.ids[1]] = func(_p: GameServer.Player) -> PlayerCmd: return PlayerCmd.make(Vector2(0, 1), 0.0, 0.0, 0)
	d.place(d.ids[1], Vector3(9, 0.002, -10))
	d.run(4)
	var c: BotView.Contact = view.contacts.values()[0]
	check(not c.visible and c.pos.distance_to(Vector3(2, 0.002, -10)) < 0.1, "nascosto: resta l'ultima posizione vista")
	d.run(170)
	check(view.contacts.size() == 1 and c.pos.distance_to(Vector3(2, 0.002, -10)) < 0.1, "la ricorda, senza seguirlo")
	d.run(15)
	check(view.contacts.is_empty(), "dopo 3 s la dimentica")
	d.server.close()


func test_r27_udito_e_danni() -> void:
	var d := _eye([])
	var view := d.player(d.ids[0]).view
	var enemy := d.player(d.ids[1])
	var least := INF
	var most := 0.0
	for k in 60:
		# Alle spalle, a distanze diverse, con lo sguardo altrove.
		var dist := 5.0 + k
		d.place(d.ids[1], Vector3(0, 0.002, dist))
		d.orders[d.ids[1]] = func(p: GameServer.Player) -> PlayerCmd: return Duel.look(p.state, d.server.cfg, Vector3(50, 1, 60), PlayerCmd.FIRE)
		view.noise_at = -1000
		d.run(1)
		check((view.noise_at > 0) == (dist <= 25.0), "sparo a %.0f m" % dist)
		check(view.contacts.is_empty(), "sentire non è vedere")
		if dist <= 25.0:
			var error := Vector2(view.noise.x, view.noise.z).distance_to(Vector2(enemy.state.pos.x, enemy.state.pos.z))
			least = minf(least, error)
			most = maxf(most, error)
		d.orders.erase(d.ids[1])
		d.run(90)
	check(least >= 3.0, "errore minimo %.2f m" % least)
	note("spari sentiti con un errore tra %.1f e %.1f m" % [least, most])
	d.place(d.ids[1], Vector3(8, 0.002, 8))
	d.attack(d.ids[1], d.ids[0])
	d.run(30)
	check(view.hurt_at > 0 and view.hurt_from.dot(Vector3(8, 0, 8).normalized()) > 0.98, "sa da che direzione è stato colpito")
	check(view.contacts.is_empty(), "ma non chi è né dov'è")
	d.server.close()


## Un nemico tenuto sempre nascosto e muto, in due posti diversi nelle due partite: i comandi del
## bot non cambiano mai. La visibilità si ricalcola qui, senza usare BotView.
func test_r27_lealta() -> void:
	var hideouts: Array[Vector3] = []
	hideouts.assign(ArenaRoutes.POINTS.values())
	for difficulty in 3:
		var logs := []
		var apart := 0
		for k in 2:
			var d := Duel.new(2)
			d.server.world = SimWorld.new(ArenaData.pieces(), d.server.cfg)
			d.server.sim = PlayerSim.new(d.server.world, d.server.cfg)
			var p := _real(d, difficulty, 40 + difficulty)
			p.view = BotView.new(d.server, p.id)
			d.place(p.id, ArenaData.SPAWNS[difficulty])
			p.last_cmd = PlayerCmd.new()
			var log_ := PackedByteArray()
			log_.resize(3600 * PlayerCmd.BYTES)
			var alone := 0
			for t in 3600:
				var spots := hideouts.filter(func(at: Vector3) -> bool: return not _truly_seen(d.server.world, p, at, 75.0))
				# La prima partita usa il nascondiglio più vicino al bot, la seconda il più lontano.
				spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(p.state.pos) < b.distance_squared_to(p.state.pos))
				if spots.is_empty():
					break
				d.player(d.ids[1]).state.pos = spots[-k]
				apart += int(k == 0 and spots[0].distance_to(p.state.pos) < 12.0)
				d.run(1)
				p.last_cmd.write(log_, t * PlayerCmd.BYTES)
				alone += 1
			check(alone == 3600 and p.view.contacts.is_empty(), "%s: nemico sempre nascosto (%d passi)" % [NAMES[difficulty], alone])
			logs.append(log_)
			d.server.close()
		check(logs[0] == logs[1], "%s: comandi identici in 60 s" % NAMES[difficulty])
		check(apart > 1000, "%s: spesso il nemico è nascosto a meno di 12 m (%d passi)" % [NAMES[difficulty], apart])


## Visibile entro `half` gradi dallo sguardo, con linea libera verso testa o busto.
func _truly_seen(world: SimWorld, p: GameServer.Player, feet: Vector3, half: float) -> bool:
	var eyes := p.state.eyes(_cfg)
	var look := Basis.from_euler(Vector3(p.last_cmd.pitch_rad(), p.last_cmd.yaw_rad(), 0)) * Vector3.FORWARD
	for zone: Vector3 in [HitZones.head(false, _cfg), HitZones.chest(false, _cfg)]:
		var to := feet + zone - eyes
		if rad_to_deg(look.angle_to(to)) <= half and world.ray(eyes, feet + zone, SimWorld.LAYER_SOLID).is_empty():
			return true
	return false


## Chi decide riceve solo la vista: nessun accesso ai membri riservati o al server.
func test_r27_confine() -> void:
	for file in DirAccess.get_files_at("res://bots"):
		if not file.ends_with(".gd") or file == "bot_view.gd":
			continue
		var text := FileAccess.get_file_as_string("res://bots/" + file)
		check(not text.contains("view._") and not text.contains("GameServer"), "%s usa solo ciò che la vista espone" % file)
		check(not text.contains("randf_range(") or text.contains("rng.randf_range("), "%s prende il caso solo dal proprio seme" % file)


## Bersaglio a 15 m che si sposta di lato a 5 m/s invertendo ogni secondo. Il bot si muove come vuole.
func _accuracy(difficulty: int, want: float) -> void:
	var shots := 0
	var hits := 0
	var first: Array[int] = []
	var turned := 0.0
	var seed_ := 0
	while shots < 2000:
		seed_ += 1
		var d := Duel.new(2)
		var p := _real(d, difficulty, 1000 * difficulty + seed_)
		var q := d.player(d.ids[1])
		var ear := Ear.new(d.server, q.id)
		q.view = ear
		d.orders[q.id] = func(_q: GameServer.Player) -> PlayerCmd:
			return Duel.look(q.state, d.server.cfg, p.state.pos + Vector3(0, 1, 0), 0, Vector2(1 if d.server.tick_count / 60 % 2 else -1, 0))
		for k in 5:
			d.place(p.id, Vector3(0, 0.002, 0))
			d.place(q.id, Vector3(0, 0.002, -15))
			p.view._on_respawn()
			p.brain._aim.yaw = deg_to_rad(k * 25.0 - 50.0) # Anche partendo con il nemico al margine della vista.
			p.brain._aim.pitch = 0.0
			p.last_cmd = PlayerCmd.make(Vector2.ZERO, p.brain._aim.yaw, 0.0, 0)
			ear.heard.clear()
			var since := -1
			for t in 300:
				q.hp = 100
				var before := p.last_cmd
				if since < 0 and _truly_seen(d.server.world, p, q.state.pos, 55.1):
					since = t
				d.run(1)
				turned = maxf(turned, _turn(before, p.last_cmd) * 60.0)
				if ear.heard.size() == 1 and ear.heard[0].tick == d.server.tick_count:
					first.append(t - since if since >= 0 else 0)
			for shot in ear.heard:
				if shot.weapon == 0:
					shots += 1
					hits += int(shot.hits != 0)
		d.server.close()
	first.sort()
	var rate := 100.0 * hits / shots
	between(rate, want - 5.0, want + 5.0, "%s: colpi a segno, %%" % NAMES[difficulty])
	check(first[0] >= REACTION[difficulty], "%s: primo colpo dopo %d passi di vista, minimo %d" % [NAMES[difficulty], first[0], REACTION[difficulty]])
	check(first[first.size() / 2] <= REACTION[difficulty] + 60, "%s: di solito spara entro un secondo dalla reazione (%d passi)" % [NAMES[difficulty], first[first.size() / 2]])
	check(turned <= TURN[difficulty] + 0.7, "%s: rotazione massima %.1f°/s" % [NAMES[difficulty], turned])
	note("%s: %.1f%% di %d colpi; primo colpo dopo %.2f s di vista al minimo, %.2f s di solito; rotazione massima %.0f°/s" % [
			NAMES[difficulty], rate, shots, first[0] / 60.0, first[first.size() / 2] / 60.0, turned])


## Gradi tra gli sguardi di due comandi.
static func _turn(a: PlayerCmd, b: PlayerCmd) -> float:
	return Vector2(rad_to_deg(angle_difference(a.yaw_rad(), b.yaw_rad())), rad_to_deg(b.pitch_rad() - a.pitch_rad())).length()


func test_r27_precisione_facile() -> void:
	_accuracy(D.EASY, 15.0)


func test_r27_precisione_normale() -> void:
	_accuracy(D.NORMAL, 30.0)


func test_r27_precisione_difficile() -> void:
	_accuracy(D.HARD, 45.0)


## In partita vera, contro sei avversari e con pareti: ogni colpo ha un nemico in vista da almeno il tempo di reazione.
func test_r27_reazione_in_partita() -> void:
	for difficulty in 3:
		var s := GameServer.new([] as Array[Transport], 7, difficulty, 5)
		var seen := {} ## [bot, nemico] -> passi consecutivi, tollerando vuoti brevi.
		var gap := {}
		var shots := 0
		var early := 0
		var fired := {}
		s.tick() # Entrano tutti.
		for t in 3600:
			for id: int in s.players:
				var p: GameServer.Player = s.players[id]
				fired[id] = p.state.shots
				for other: int in s.players:
					if other == id:
						continue
					var o: GameServer.Player = s.players[other]
					var key := id * 16 + other
					if not o.state.dead and not p.state.dead and _seen_zone(s, p, o):
						seen[key] = seen.get(key, 0) + 1 + gap.get(key, 0)
						gap[key] = 0
					else:
						gap[key] = gap.get(key, 0) + 1
						if gap[key] > BotView.LOST_AFTER + BotView.LOOK_EVERY or o.state.dead or p.state.dead:
							seen[key] = 0
							gap[key] = 0
			s.tick()
			for id: int in s.players:
				if s.players[id].state.shots == fired[id]:
					continue
				shots += 1
				var longest := 0
				for other: int in s.players:
					longest = maxi(longest, seen.get(id * 16 + other, 0))
				early += int(longest < REACTION[difficulty])
		check(early == 0 and shots > 200, "%s: %d colpi prima della reazione su %d" % [NAMES[difficulty], early, shots])
		s.close()


func _seen_zone(s: GameServer, p: GameServer.Player, o: GameServer.Player) -> bool:
	var eyes := p.state.eyes(s.cfg)
	var look := Basis.from_euler(Vector3(p.last_cmd.pitch_rad(), p.last_cmd.yaw_rad(), 0)) * Vector3.FORWARD
	for zone: Vector3 in [HitZones.head(o.state.low(), s.cfg), HitZones.chest(o.state.low(), s.cfg)]:
		if rad_to_deg(look.angle_to(o.state.pos + zone - eyes)) <= 55.1 and s.world.ray(eyes, o.state.pos + zone, SimWorld.LAYER_SOLID).is_empty():
			return true
	return false


# --- Armi ---

func test_r27_scelta_arma() -> void:
	var cfg := GameConfig.new()
	for e: Array in [[4.0, 1], [15.0, 0], [45.0, 2]]:
		var best := 0
		for i in 3:
			if BotFight.worth(cfg.weapons[i], e[0]) > BotFight.worth(cfg.weapons[best], e[0]):
				best = i
		check(best == e[1], "a %.0f m: %s" % [e[0], cfg.weapons[best].name])
	# Basta una riga di dati: il bot trova da sé una quarta arma migliore e la usa.
	var d := Duel.new(2)
	var row := WeaponDef.ROWS[0].duplicate()
	row.merge({"name": "Prova", "damage": 60, "damage_far": 60, "magazine": 40}, true)
	d.server.cfg.weapons.append(WeaponDef.from_row(row))
	var p := _real(d, D.HARD, 3)
	d.place(p.id, Vector3(0, 0.002, 0))
	d.place(d.ids[1], Vector3(0, 0.002, -15))
	d.run(400)
	check(p.state.weapon == 3 and p.score.kills > 0, "quarta arma impugnata (%d), uccisioni %d" % [p.state.weapon, p.score.kills])
	d.server.close()


# --- Spostamenti ---

func _alone(difficulty: int, seed_: int) -> GameServer:
	var s := GameServer.new([] as Array[Transport], 1, difficulty, seed_)
	s.tick()
	return s


## Ogni passaggio dell'arena riesce, partendo dal suo inizio, con semi diversi.
func test_r28_passaggi() -> void:
	var s := _alone(D.NORMAL, 3)
	var p: GameServer.Player = s.players.values()[0]
	var nav := p.brain._nav
	var kinds := {}
	for l in s.routes().links:
		if l.kind == ArenaRoutes.Kind.WALK and l.a.y == 0.0 and l.b.y == 0.0:
			continue
		var done := 0
		for k in 5:
			p.state.respawn(l.a + Vector3(0, 0.01, 0))
			nav.reset()
			nav._avoid.clear()
			p.brain.rng.seed = k * 77 + 1
			p.brain._aim.yaw = atan2(-l.dir.x, -l.dir.z)
			nav.go_through(p.view, l)
			var last := Vector3.INF
			var walls := 0
			for t in 700:
				s.tick()
				walls = maxi(walls, p.state.wall_runs)
				if not nav.active or nav.link != l and nav.link != null and nav.link.id >= 0:
					break
				last = p.state.pos
			done += int(last.distance_to(l.b) < 2.0 and (l.kind != ArenaRoutes.Kind.WALL or walls > 0))
		kinds[l.kind] = kinds.get(l.kind, 0) + 1
		check(done == 5, "%s -> %s: riuscito %d volte su 5" % [s.routes().names[l.from], s.routes().names[l.to], done])
	note("passaggi provati per tipo: %s" % kinds)
	s.close()


## Da posti scomodi (tetti, cima delle pareti, angoli, dietro le piattaforme) si riparte entro 3 s.
func test_r28_posti_scomodi() -> void:
	var inside := Vector3(-13.5, 0.01, 13.5) # Nel passaggio basso, abbassati.
	var places: Array[Vector3] = [
		Vector3(-21, 3.41, 1), Vector3(0, 6.01, -9.25), Vector3(0, 6.01, -4.75), Vector3(-13.5, 2.21, 13.5),
		Vector3(29.5, 0.01, 19.5), Vector3(-29.5, 0.01, -14), Vector3(-29.5, 0.01, 19.5), Vector3(24, 0.01, 8.5),
		Vector3(29.4, 0.01, -19.4), Vector3(-10, 0.01, -18), Vector3(2.7, 0.01, 14), Vector3(8.7, 0.01, 11),
		inside, Vector3(24, 8.01, 5), Vector3(-15, 10.01, -19.75), Vector3(19, 0.01, -19.4),
	]
	for at in places:
		var w := BotWatch.new(D.NORMAL, 1)
		w.server.bot_count = 1
		w.run(1)
		var state: PlayerState = w.server.players.values()[0].state
		state.respawn(at)
		state.crouched = at == inside
		w.run(900)
		check(w.still <= 3.0 and w.outside == 0, "da %s: fermo per %.1f s" % [at, w.still])
		w.server.close()


## R43: partendo a contatto con ogni lato di ogni ostacolo nuovo, rivolti verso di esso.
func test_r43_contatto_con_gli_ostacoli() -> void:
	var worst := 0.0
	for piece: Dictionary in ArenaData.pieces().filter(func(p: Dictionary) -> bool: return p.kind in ["low_wall", "crate"]):
		for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			for seed_ in 3:
				var w := BotWatch.new(D.NORMAL, seed_ + 1)
				w.server.bot_count = 1
				w.run(1)
				var p: GameServer.Player = w.server.players.values()[0]
				var at: Vector3 = piece.pos + side * (piece.size * 0.5 + Vector3.ONE * 0.41)
				p.state.respawn(Vector3(at.x, 0.01, at.z))
				p.brain._aim.yaw = atan2(side.x, side.z)
				w.run(600)
				worst = maxf(worst, w.still)
				check(w.still <= 3.0 and w.outside == 0, "%s, lato %s: fermo per %.1f s" % [piece.pos, side, w.still])
				w.server.close()
	note("a contatto con gli ostacoli: fermi al massimo %.1f s" % worst)


# --- Partita ---

func test_r28_dieci_minuti() -> void:
	var w := BotWatch.new(D.NORMAL, 21)
	w.run(36000)
	check(w.least(&"jets") >= 5, "jetpack: minimo %d a testa" % w.least(&"jets"))
	check(w.least(&"slides") >= 3, "scivolate: minimo %d a testa" % w.least(&"slides"))
	check(w.total(&"walls") >= 10, "corse sui muri: %d" % w.total(&"walls"))
	for zone: String in ["suolo", "piattaforma media", "corridoio", "passaggio basso"]:
		check(w.zones.get(zone, 1 << 30) <= 10800, "%s visitato entro 3 minuti (%s)" % [zone, w.zones.get(zone, "mai")])
	check(w.total(&"vaults") >= 10 and w.total(&"ups") >= 10, "scavalcamenti %d, arrampicate %d" % [w.total(&"vaults"), w.total(&"ups")])
	check(w.still <= 3.0, "senza nemici in vista: fermo per %.1f s" % w.still)
	check(w.still_any <= 6.0, "in ogni caso: fermo per %.1f s" % w.still_any)
	check(w.outside == 0, "%d passi fuori dall'arena" % w.outside)
	var killers := w.tallies.values().filter(func(t: BotWatch.Tally) -> bool: return t.kills > 0).size()
	check(w.total(&"kills") >= 20 and killers >= 2, "%d uccisioni, da %d bot" % [w.total(&"kills"), killers])
	check(w.bad_reloads == 0, "%d ricariche chieste con un nemico in vista" % w.bad_reloads)
	check(w.weapon_shots.size() == 3, "armi usate: %s" % w.weapon_shots)
	check(w.total(&"jets_fighting") > 20 and w.total(&"slides_fighting") > 20 and w.total(&"jumps_fighting") > 20, "in combattimento si salta, si vola e si scivola")
	note("a testa almeno %d accensioni e %d scivolate; %d corse sui muri; %d uccisioni; colpi per arma %s" % [
			w.least(&"jets"), w.least(&"slides"), w.total(&"walls"), w.total(&"kills"), w.weapon_shots])
	note("%d scavalcamenti, %d arrampicate" % [w.total(&"vaults"), w.total(&"ups")])
	note("con nemici in vista: %d salti, %d accensioni, %d scivolate" % [w.total(&"jumps_fighting"), w.total(&"jets_fighting"), w.total(&"slides_fighting")])
	note("fermi al massimo %.1f s senza nemici, %.1f s in tutto; prime visite, s: %s" % [w.still, w.still_any,
			w.zones.keys().map(func(z: String) -> String: return "%s %.0f" % [z, w.zones[z] / 60.0])])
	# Lo stesso seme ripete la partita passo per passo, un altro no.
	var again := BotWatch.new(D.NORMAL, 21)
	again.run(10800)
	check(again.trace == w.trace.slice(0, 10800), "stesso seme: tre minuti identici, passo per passo")
	var other := BotWatch.new(D.NORMAL, 22)
	other.run(600)
	check(other.trace != w.trace.slice(0, 600), "seme diverso: partita diversa")
	for x: BotWatch in [w, again, other]:
		x.server.close()


## Fuori dal caso normale: facile e difficile non si incastrano, non escono e si uccidono.
func test_r28_altre_difficolta() -> void:
	for difficulty: int in [D.EASY, D.HARD]:
		var w := BotWatch.new(difficulty, 31)
		w.run(7200)
		check(w.still <= 3.0 and w.still_any <= 6.0 and w.outside == 0, "%s: fermo %.1f s, %.1f s, fuori %d" % [NAMES[difficulty], w.still, w.still_any, w.outside])
		check(w.total(&"kills") >= 4, "%s: %d uccisioni in 2 minuti" % [NAMES[difficulty], w.total(&"kills")])
		note("%s: %d uccisioni in 2 minuti" % [NAMES[difficulty], w.total(&"kills")])
		w.server.close()
