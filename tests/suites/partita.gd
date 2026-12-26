extends TestSuite
## R22, R23, R25, R26 (parte del server) e casi limite: vita, morte, ricomparsa, punteggio,
## partecipanti, eventi.

const FIRE := PlayerCmd.FIRE
const AIM := PlayerCmd.AIM
const F := Vector2(0, 1)
const Phase := Protocol.Phase


func test_r22_rigenerazione() -> void:
	var d := Duel.new()
	var p := d.player(d.ids[0])
	var hit := Protocol.Hit.new()
	hit.damage = 99
	var shot := Shot.new()
	shot.player = d.ids[1]
	d.server._hurt(p, [[shot, hit]])
	check(p.hp == 1, "vita 1")
	d.run(240)
	check(p.hp == 1, "ferma per 4,0 s")
	d.run(98)
	check(p.hp == 99, "un punto per passo (%d)" % p.hp)
	d.run(1)
	check(p.hp == 100, "da 1 a 100 in 1,65 s")
	d.run(50)
	check(p.hp == 100, "mai oltre 100")
	hit.damage = 50
	d.server._hurt(p, [[shot, hit]])
	d.run(250)
	check(p.hp == 60, "10 punti dopo 10 passi (%d)" % p.hp)
	hit.damage = 1
	d.server._hurt(p, [[shot, hit]])
	d.run(240)
	check(p.hp == 59, "un nuovo danno ferma la rigenerazione")


func test_r22_uccisione_reciproca_e_attribuzione() -> void:
	var d := Duel.new()
	for id in d.ids:
		d.player(id).state.weapon = 2
	d.place(d.ids[0], Vector3(0, 0.002, 0))
	d.place(d.ids[1], Vector3(0, 0.002, -5))
	d.attack(d.ids[0], d.ids[1], true, AIM)
	d.attack(d.ids[1], d.ids[0], true, AIM)
	d.run(25)
	d.attack(d.ids[0], d.ids[1], true, AIM | FIRE)
	d.attack(d.ids[1], d.ids[0], true, AIM | FIRE)
	d.run(1)
	for id in d.ids:
		var p := d.player(id)
		check(p.state.dead and p.hp == 0 and p.score.kills == 1 and p.score.deaths == 1, "uccisione a testa")
	# Più danno nel passo; a parità l'identificativo più basso.
	d = Duel.new(4)
	for c: Array in [[40, 70, 1], [70, 40, 0], [60, 60, 0]]:
		var victim := d.player(d.ids[3])
		d.place(victim.id, Vector3(60, 0.002, 100))
		var list := []
		for k in 2:
			var hit := Protocol.Hit.new()
			hit.damage = c[k]
			hit.victim = victim.id
			var shot := Shot.new()
			shot.player = d.ids[k]
			list.append([shot, hit])
		list.reverse()
		var before := d.player(d.ids[c[2]]).score.kills
		d.server._hurt(victim, list)
		check(d.player(d.ids[c[2]]).score.kills == before + 1, "danni %d e %d: uccisione al giocatore %d" % c)


func test_r23_morte_e_ricomparsa() -> void:
	var d := Duel.new()
	var a := d.player(d.ids[0])
	var v := d.player(d.ids[1])
	d.place(v.id, Vector3(0, 0.002, -5))
	d.place(a.id, Vector3(0, 0.002, 0))
	v.state.weapon = 1
	# La vittima spara di continuo e lo tiene premuto anche da morta.
	d.orders[v.id] = func(_p: GameServer.Player) -> PlayerCmd: return PlayerCmd.make(F, PI, 0.5, FIRE | PlayerCmd.JUMP)
	d.attack(a.id, v.id, true)
	for i in 60:
		d.run(1)
		if v.state.dead:
			break
	check(v.state.dead, "ucciso")
	d.orders.erase(a.id)
	var at := v.state.pos
	var shots := v.state.shots
	d.run(179)
	check(v.state.dead and v.state.pos == at and v.state.shots == shots, "da morto: fermo e senza spari per 3 s")
	d.run(1)
	check(not v.state.dead and v.hp == 100 and v.state.fuel == 1.0 and v.state.used == 0, "ricompare pieno")
	check(v.state.weapon == 1, "con l'ultima arma usata")
	check(v.state.pos in ArenaData.SPAWNS or v.state.teleports > 0, "in un punto di partenza")
	d.run(30)
	check(v.state.shots == shots, "lo sparo tenuto non vale")
	d.orders.erase(v.id)
	d.run(2)
	d.orders[v.id] = func(_p: GameServer.Player) -> PlayerCmd: return PlayerCmd.make(Vector2.ZERO, 0, 0, FIRE)
	d.run(1)
	check(v.state.shots == shots + 1, "ripremendo si spara")


func test_r23_protezione() -> void:
	var d := Duel.new()
	var a := d.player(d.ids[0])
	var v := d.player(d.ids[1])
	d.place(a.id, Vector3(0, 0.002, 0))
	d.place(v.id, Vector3(0, 0.002, -5))
	d.server._respawn(v)
	v.state.pos = Vector3(0, 0.002, -5)
	check(v.protection == 90, "1,5 s")
	d.attack(a.id, v.id)
	d.run(89)
	check(v.hp == 100 and a.state.shots > 10, "nessun danno durante la protezione")
	d.run(7)
	check(v.hp < 100, "poi sì")
	d.place(v.id, Vector3(0, 0.002, -5))
	v.protection = 90
	d.attack(v.id, a.id)
	d.run(7)
	check(v.protection == 0 and v.hp < 100, "finisce al primo colpo sparato")


func test_r23_scelta_del_punto() -> void:
	var s := GameServer.new([] as Array[Transport], 3)
	s.tick()
	var ids := s.players.keys()
	var who: GameServer.Player = s.players[ids[0]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var unseen := 0
	for i in 300:
		var foes: Array[Vector3] = []
		for k in [1, 2]:
			var p: GameServer.Player = s.players[ids[k]]
			p.state.pos = Vector3(rng.randf_range(-28, 28), 0.01, rng.randf_range(-13, 18))
			p.state.dead = k == 2 and i % 3 == 0
			if not p.state.dead:
				foes.append(p.state.pos)
		var nearest := func(at: Vector3) -> float: return foes.map(func(f: Vector3) -> float: return f.distance_to(at)).min()
		var seen := func(at: Vector3) -> bool:
			return foes.any(func(f: Vector3) -> bool:
				return s.world.ray(f + Vector3(0, 1.65, 0), at + Vector3(0, 1.62, 0), 1).is_empty() \
						or s.world.ray(f + Vector3(0, 1.65, 0), at + Vector3(0, 1.0, 0), 1).is_empty())
		var got := s._pick_spawn(who)
		var far: Array = ArenaData.SPAWNS.filter(func(at: Vector3) -> bool: return nearest.call(at) >= 10.0)
		var hidden: Array = far.filter(func(at: Vector3) -> bool: return not seen.call(at))
		var pool: Array = hidden if hidden.size() else far
		unseen += int(hidden.size() > 0)
		check(got in pool, "caso %d: lontano almeno 10 m e, se possibile, non visto" % i)
		if not check(pool.all(func(at: Vector3) -> bool: return nearest.call(at) <= nearest.call(got) + 1e-4), "caso %d: il più lontano" % i):
			break
	check(unseen > 30, "punti nascosti provati (%d)" % unseen)
	s.cfg.spawn_enemy_distance = 500.0
	s.players[ids[2]].state.dead = true
	s.players[ids[1]].state.pos = ArenaData.SPAWNS[0]
	var got := s._pick_spawn(who)
	check(ArenaData.SPAWNS.all(func(at: Vector3) -> bool: return at.distance_to(ArenaData.SPAWNS[0]) <= got.distance_to(ArenaData.SPAWNS[0])), "tutti vicini: il più lontano")
	s.close()


func test_caduta_conta_una_morte() -> void:
	var lan := Lan.new()
	var a := lan.join()
	var b := lan.join()
	lan.run(20)
	var kills: Array = []
	b.killed.connect(kills.append)
	lan.player(a).state.pos.y = -9.9
	lan.player(a).state.mode = PlayerState.Mode.AIR
	lan.run(30)
	check(lan.player(a).score.deaths == 1 and not lan.player(a).state.dead and lan.player(a).hp == 100, "una morte, ricomparso subito")
	check(kills.size() == 1 and kills[0].killer == 0 and kills[0].victim == a.id, "avviso senza uccisore")
	lan.close()


func test_r25_fine_a_venti_uccisioni() -> void:
	var d := Duel.new(3)
	check(d.server.phase == Phase.PLAYING, "partita iniziata")
	d.place(d.ids[0], Vector3(0, 0.002, 0))
	d.place(d.ids[1], Vector3(0, 0.002, -5))
	d.player(d.ids[0]).score.kills = 19
	d.player(d.ids[1]).score.kills = 7
	d.player(d.ids[1]).hp = 20
	d.attack(d.ids[0], d.ids[1])
	d.run(1)
	check(d.server.phase == Phase.OVER and d.player(d.ids[0]).score.kills == 20, "finita alla ventesima")
	d.orders[d.ids[2]] = func(_p: GameServer.Player) -> PlayerCmd: return PlayerCmd.make(F, 0, 0, FIRE)
	d.attack(d.ids[0], d.ids[2])
	var at := d.player(d.ids[2]).state.pos
	d.run(599)
	check(d.server.phase == Phase.OVER and d.player(d.ids[2]).state.pos == at and d.player(d.ids[2]).state.shots == 0
			and d.player(d.ids[0]).score.kills == 20, "10 s senza movimento, spari o uccisioni")
	check(d.player(d.ids[1]).state.dead, "chi è morto resta morto")
	d.run(1)
	check(d.server.phase == Phase.PLAYING, "nuova partita da sola")
	for id in d.ids:
		var p := d.player(id)
		check(p.score.kills == 0 and p.score.deaths == 0 and p.hp == 100 and not p.state.dead and not p.state.frozen
				and p.state.pos in ArenaData.SPAWNS, "punteggi a zero e tutti ricomparsi")


func test_r25_fine_a_tempo_e_pari_merito() -> void:
	var lan := Lan.new()
	for i in 4:
		lan.join()
	lan.run(20)
	near(lan.server.time_left, 36000, 20, "10 minuti")
	var change: Array = []
	lan.clients[0].match_changed.connect(change.append)
	for v: Array in [[1, 5, 3], [2, 7, 4], [3, 7, 2], [4, 7, 2]]:
		lan.server.players[v[0]].score.kills = v[1]
		lan.server.players[v[0]].score.deaths = v[2]
	lan.server.time_left = 2
	lan.run(6)
	check(lan.server.phase == Phase.OVER, "tempo scaduto")
	check(change.size() == 1 and change[0].phase == Phase.OVER and change[0].winners == ([3, 4] as Array[int]), "pari merito tra chi ha meno morti")
	var c := lan.clients[0]
	check(c.phase == Phase.OVER and c.scores.map(func(s: Protocol.Score) -> int: return s.id) == [3, 4, 2, 1], "classifica sul client")
	between(c.time_left, 590, 600, "conto alla rovescia")
	var e := lan.join()
	lan.run(20)
	check(lan.player(e).state.frozen, "chi entra durante la classifica aspetta")
	lan.run(600)
	check(c.phase == Phase.PLAYING and change.size() == 2 and not lan.player(e).state.frozen, "si ricomincia")
	lan.close()


func test_r25_allenamento() -> void:
	var lan := Lan.new()
	var a := lan.join()
	lan.run(700)
	check(a.phase == Phase.TRAINING and a.scores.size() == 1, "da soli: allenamento, senza tempo")
	lan.player(a).score.deaths = 3
	var b := lan.join()
	lan.run(20)
	check(a.phase == Phase.PLAYING and lan.player(a).score.deaths == 0 and b.scores.size() == 2, "arriva il secondo: partita nuova")
	lan.run(300)
	lan.player(a).score.kills = 4
	var c := lan.join()
	lan.run(20)
	check(lan.player(a).score.kills == 4 and lan.player(c).score.kills == 0, "chi entra dopo parte da zero, gli altri continuano")
	c.leave()
	b.leave()
	lan.run(20)
	check(a.phase == Phase.TRAINING and a.scores.size() == 1, "rimasto solo: di nuovo allenamento")
	lan.close()


func _bots(s: GameServer) -> Array:
	return s.players.values().filter(func(p: GameServer.Player) -> bool: return p.is_bot())


func test_r26_posti_e_sostituzione() -> void:
	var lan := Lan.new()
	lan.server.bot_count = 7
	var a := lan.join()
	lan.run(20)
	check(lan.server.players.size() == 8 and _bots(lan.server).size() == 7 and a.remote_ids().size() == 7, "un umano e sette bot")
	check(a.id == 1 and a.display_name(a.id) == "Tu", "l'umano ha il primo posto")
	var names := a.scores.map(func(s: Protocol.Score) -> String: return s.display_name())
	names.sort()
	check(names == ["Bot 1", "Bot 2", "Bot 3", "Bot 4", "Bot 5", "Bot 6", "Bot 7", "Giocatore 1"], "nomi: %s" % [names])
	# Esce il bot con meno uccisioni, a parità quello con l'identificativo più alto; anche da morto.
	for p: GameServer.Player in _bots(lan.server):
		p.score.kills = 3
	lan.server.players[4].score.kills = 1
	lan.server.players[6].score.kills = 1
	lan.server.players[6].state.dead = true
	lan.server.players[6].respawn_in = 100
	var gone: GameServer.Player = lan.server.players[6]
	var kills: Array = []
	a.killed.connect(kills.append)
	var b := lan.join()
	lan.run(20)
	check(lan.server.players.size() == 8 and not gone in lan.server.players.values() and lan.server.players[4].is_bot(), "il bot giusto lascia il posto")
	check(b.status == GameClient.Status.PLAYING and b.id == 6 and lan.player(b).score.kills == 0 and kills.is_empty(), "l'umano entra da zero, nessuna uccisione assegnata")
	check(a.display_name(b.id) == "Giocatore 2", "nome del nuovo")
	# Il posto riusato non fa scivolare la sagoma dal bot all'umano.
	check(a.remote_view(b.id, a.render_tick()).pos.distance_to(lan.player(b).state.pos) < 0.1, "sagoma subito al posto giusto")
	for i in 6:
		lan.join()
	lan.run(20)
	check(_bots(lan.server).is_empty() and lan.server.players.size() == 8, "otto umani, nessun bot")
	var ninth := lan.join()
	lan.run(20)
	check(ninth.end_reason == GameClient.End.FULL, "solo ora la partita è piena")
	b.leave()
	lan.run(20)
	check(_bots(lan.server).size() == 1, "uscito un umano, torna un bot")
	lan.close()
	lan = Lan.new()
	lan.server.bot_count = 3
	for i in 5:
		lan.join()
	lan.run(20)
	check(_bots(lan.server).size() == 3, "3 bot con 5 umani")
	lan.join()
	lan.run(20)
	check(_bots(lan.server).size() == 2, "2 bot con 6 umani")
	lan.close()


func test_r26_solo_con_bot() -> void:
	var s := Session.solo(3, BotBrain.Difficulty.HARD, 9)
	for i in 120:
		s.tick(PlayerCmd.new())
	check(s.client.phase == Phase.PLAYING and s.client.remote_ids().size() == 3, "partita con tre bot")
	check(_bots(s.server).all(func(p: GameServer.Player) -> bool: return p.brain.difficulty == BotBrain.Difficulty.HARD), "difficoltà passata ai cervelli")
	check(s.client.last_correction == 0.0, "nessuna correzione in locale")
	s.close()


## Stesso seme e stesse decisioni: stessa partita, passo per passo.
func test_r17_partita_ripetibile() -> void:
	var ends := []
	for k in 2:
		var s := GameServer.new([] as Array[Transport], 7, BotBrain.Difficulty.NORMAL, 77)
		s.brain_factory = func(_d: int, seed_: int) -> BotBrain: return RandomShooter.new(seed_)
		for i in 3600:
			s.tick()
		ends.append(s.players.values().map(func(p: GameServer.Player) -> Array: return [p.state.pos, p.state.shots, p.hp, p.score.kills, p.score.deaths]))
		if k == 0:
			note("dopo un minuto: %s" % [ends[0].map(func(e: Array) -> Array: return e.slice(1))])
		s.close()
	check(ends[0] == ends[1], "stato finale identico")


## Movimento misto e fuoco verso il centro: solo per riempire l'arena di colpi.
class RandomShooter:
	extends BotBrain
	var driver: MixedDriver

	func _init(seed_: int) -> void:
		driver = MixedDriver.new(seed_)
		rng.seed = seed_

	func think(view: BotView) -> PlayerCmd:
		var c := driver.next(view.state)
		c.buttons |= FIRE if view.tick / 40 % 2 else 0
		c.weapon = rng.randi_range(1, 3) if view.tick % 120 == 0 else 0
		return c


## Eventi: ciascuno una volta, ai destinatari giusti, anche con metà dei pacchetti persi.
func test_eventi_una_volta_sola() -> void:
	var lan := Lan.new()
	for i in 3:
		lan.join(100.0, 10.0, 0.5)
	lan.run(200)
	var log_ := [{}, {}, {}]
	for k in 3:
		var c := lan.clients[k]
		for sig: Signal in [c.fired, c.remote_fired, c.hit_confirmed, c.damaged, c.killed]:
			log_[k][sig.get_name()] = []
			sig.connect(log_[k][sig.get_name()].append)
	var a := lan.player(lan.clients[0])
	var v := lan.player(lan.clients[1])
	a.state.pos = Vector3(-14, 0.01, 0)
	v.state.pos = Vector3(-10, 0.01, 0)
	lan.run(40)
	var hp := v.hp
	var n0 := a.state.shots
	lan.run(60, func(k: int, c: GameClient) -> PlayerCmd:
		return Duel.look(c.state, c.cfg, Vector3(-10, 1, 0), AIM | (FIRE if c.state.aim == 12 and v.score.deaths == 0 else 0)) if k == 0 else PlayerCmd.new())
	lan.run(40)
	var shots := a.state.shots - n0
	check(v.score.deaths == 1 and hp == 100, "ucciso")
	var shown: Array = log_[0].fired
	check(shown.size() >= shots and shown.size() <= shots + 12, "colpi propri mostrati %d, sul server %d" % [shown.size(), shots])
	for k in [1, 2]:
		var numbers: Array = log_[k].remote_fired.map(func(s: Shot) -> int: return s.number)
		var sorted := numbers.duplicate()
		sorted.sort()
		check(sorted == range(n0 + 1, n0 + 1 + shots), "client %d: colpi altrui una volta sola: %s" % [k, numbers])
	check(log_[0].hit_confirmed.size() == 5 and log_[0].damaged.is_empty(), "cinque conferme a chi spara")
	check(log_[1].damaged.size() == 5 and log_[1].damaged.all(func(d: Protocol.Damage) -> bool:
		return d.attacker == a.id and d.amount == 20 and d.from.distance_to(Vector3(-14, 1.65, 0)) < 0.05), "cinque danni alla vittima, con la posizione")
	check(log_[2].damaged.is_empty() and log_[2].hit_confirmed.is_empty(), "niente al terzo")
	check(log_[0].hit_confirmed.filter(func(h: Protocol.Hit) -> bool: return h.kill).size() == 1, "un solo colpo mortale")
	for k in 3:
		check(log_[k].killed.size() == 1 and log_[k].killed[0].killer == a.id and log_[k].killed[0].victim == v.id and log_[k].killed[0].weapon == 0, "uccisione annunciata una volta a tutti")
	var hits: Array = log_[2].remote_fired.filter(func(s: Shot) -> bool: return s.hits != 0)
	check(hits.size() == 5, "il terzo sa quali colpi sono andati a segno (%d)" % hits.size())
	lan.close()


func test_eventi_malformati() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var kill := Protocol.Kill.new()
	kill.tick = 300
	var valid := Protocol.events(301, 2, Protocol.kill_event(kill) + Protocol.shot_event(Shot.new()))
	check(Protocol.read_events(valid).size() == 2, "messaggio buono")
	for i in 2000:
		var b := valid.duplicate()
		match i % 3:
			0: b = b.slice(0, rng.randi_range(0, b.size() - 1))
			1: b[rng.randi_range(5, 6)] = rng.randi_range(6, 255)
			2: b.append(rng.randi() & 255)
		if not check(Protocol.read_events(b) == null, "messaggio falso rifiutato"):
			break
	check(Protocol.shot_event(Shot.new()).size() <= 32, "eventi entro 32 byte")


## Un danno non fa rieseguire i comandi in sospeso.
func test_r34_danno_senza_riesecuzione() -> void:
	var lan := Lan.new()
	var a := lan.join(150.0)
	lan.join(150.0)
	lan.run(120)
	var before := a.replayed
	var hp := [a.vitals.hp]
	lan.run(120, func(k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(F, 0, 0, 0) if k == 0 else PlayerCmd.new(), func() -> void:
		if lan.server.tick_count % 10 == 0:
			var hit := Protocol.Hit.new()
			hit.damage = 3
			var shot := Shot.new()
			shot.player = 2
			lan.server._hurt(lan.player(a), [[shot, hit]])
		if a.vitals.hp != hp[-1]:
			hp.append(a.vitals.hp))
	check(hp.size() >= 9 and hp[-1] < 75, "danni arrivati al client: %s" % [hp])
	check(a.replayed == before, "nessun comando rieseguito (%d)" % (a.replayed - before))
	lan.close()


## Dall'applicazione, come giocando: 7 bot veri, fino alla classifica e alla partita seguente.
func test_r25_partita_completa_dall_app() -> void:
	var r := AppRig.new(tree)
	r.app._begin(Session.solo(7, BotBrain.Difficulty.HARD, 11))
	while r.app.view == null:
		await tree.physics_frame
	r.app.set_physics_process(false) # I passi li dà la prova, più in fretta del tempo reale.
	var c := r.app.session.client
	var server := r.app.session.server
	var hud := r.app.hud
	var changes := []
	var count := [0, 0]
	c.match_changed.connect(func(m: Protocol.MatchChange) -> void: changes.append([m.phase, m.winners]))
	c.respawned.connect(func() -> void: count[0] += 1)
	c.killed.connect(func(_k: Protocol.Kill) -> void: count[1] += 1)
	r.key(KEY_W, true)
	var steps := 0
	while c.phase == Phase.PLAYING and steps < 36100:
		if steps % 30 == 0:
			r.click(MOUSE_BUTTON_LEFT, steps % 60 == 0)
		r.app._physics_process(1.0 / 60.0)
		steps += 1
		if steps % 60 == 0:
			await tree.process_frame
	hud.refresh()
	check(c.phase == Phase.OVER and changes.size() == 1 and changes[0][0] == Phase.OVER, "fine partita dopo %d passi: %s" % [steps, changes])
	var top := c.scores[0]
	check(top.kills >= 20 or steps >= 35990, "vince chi arriva a 20 (%d) o il tempo" % top.kills)
	check(changes.size() == 1 and top.id in changes[0][1], "il primo in classifica è tra i vincitori")
	check(c.scores.size() == 8 and count[1] >= top.kills and count[0] > 0, "8 in classifica, %d uccisioni annunciate, ricomparsi %d volte" % [count[1], count[0]])
	check(hud.board.visible and hud.time_text.begins_with("Nuova partita tra "), "classifica finale: '%s'" % hud.time_text)
	note("partita di %d s: %d uccisioni, il primo ne ha %d" % [steps / 60, count[1], top.kills])
	# Durante la classifica nessuno si muove, spara o muore.
	var before := [count[1], c.state.pos, server.players.values().map(func(p: GameServer.Player) -> int: return p.state.shots)]
	var over := 0
	while c.phase == Phase.OVER and over < 700:
		if c.time_left > 2:
			check(before == [count[1], c.state.pos, server.players.values().map(func(p: GameServer.Player) -> int: return p.state.shots)], "fermi durante la classifica")
		r.app._physics_process(1.0 / 60.0)
		over += 1
	near(over, 600, 5, "durata della classifica")
	hud.refresh()
	check(c.phase == Phase.PLAYING and changes.size() == 2, "nuova partita da sola")
	check(c.scores.size() == 8 and c.scores.all(func(v: Protocol.Score) -> bool: return v.kills == 0 and v.deaths == 0), "punteggi a zero")
	check(not c.state.dead and c.vitals.hp == 100 and c.vitals.protection > 0 and not hud.board.visible, "vivi, protetti, classifica chiusa")
	check(hud.time_text in ["10:00", "9:59"], "tempo da capo: '%s'" % hud.time_text)
	var from := c.state.pos
	for i in 60:
		r.app._physics_process(1.0 / 60.0)
	check(c.state.pos.distance_to(from) > 2.0, "e si gioca di nuovo")
	r.click(MOUSE_BUTTON_LEFT, false)
	r.key(KEY_W, false)
	await r.close()
