extends TestSuite
## R12-R15 e casi limite di rete con tempo simulato: rapida e ripetibile.

const J := PlayerCmd.JUMP
const S := PlayerCmd.SPRINT
const F := Vector2(0, 1)
const P := GameClient.Status.PLAYING


func test_r12_giocatore_singolo() -> void:
	var s := Session.solo()
	var d := MixedDriver.new(5)
	var ref_rig: SimRig = null
	for i in 1800:
		if not s.client.ready:
			s.tick(PlayerCmd.new())
			continue
		if ref_rig == null:
			ref_rig = SimRig.arena(Vector3.ZERO)
			ref_rig.s = s.client.state.copy()
		var cmd := d.next(s.client.state)
		ref_rig.sim.step(ref_rig.s, cmd.copy())
		s.tick(cmd)
		if not check(s.client.last_correction == 0.0, "in locale nessuna correzione"):
			break
	check(s.client.state.pos.distance_to(ref_rig.s.pos) < 0.001, "stesse regole della simulazione pura")
	check(not s.online and s.server._transports.size() == 1 and s.server._transports[0] is MemoryLink, "nessuna porta aperta")
	s.close()


func test_r14_risposta_immediata() -> void:
	var lan := Lan.new()
	var c := lan.join(200.0)
	lan.run(60)
	var p := c.state.pos
	lan.run(1, func(_k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(F, 0, 0, 0))
	check(c.state.pos != p, "si muove nello stesso passo del comando, con 200 ms di latenza")
	lan.close()


func test_r14_ritmo_aggiornamenti() -> void:
	var lan := Lan.new()
	var c := lan.join()
	lan.run(10)
	var n := [0]
	c.snapshot_applied.connect(func(_s: Protocol.Snapshot) -> void: n[0] += 1)
	lan.run(60)
	near(n[0], 30, 0, "aggiornamenti al secondo")
	near(lan.player(c).steps_done, 66, 6, "passi al secondo")
	lan.close()


func test_valori_imposti_dal_server() -> void:
	var link := MemoryLink.new()
	var server := GameServer.new([link] as Array[Transport])
	server.cfg.run_speed = 3.25
	var c := GameClient.new(link.connect_client())
	for i in 10:
		c.tick(PlayerCmd.new())
		server.tick()
	near(c.cfg.run_speed, 3.25, 0.0001, "valore ricevuto dal server")
	c.leave()
	server.close()


## R15 a tempo accelerato: 5 minuti, 4 giocatori.
func test_r15_qualita_simulata() -> void:
	var lan := Lan.new()
	var drivers: Array[MixedDriver] = []
	var corr := Stats.new()
	for i in 4:
		drivers.append(MixedDriver.new(100 + i))
		lan.join(100.0, 10.0, 0.02).corrected.connect(corr.add)
	lan.run(60)
	corr.values.clear()
	var history := {} ## [id, passo] -> posizione sul server
	var remote := Stats.new()
	var record := func() -> void:
		var t := lan.server.tick_count
		for id: int in lan.server.players:
			history[Vector2i(id, t)] = lan.server.players[id].state.pos
			history.erase(Vector2i(id, t - 120))
		for c in lan.clients:
			var at := c.render_tick()
			for id: int in c.remote_ids():
				var a: Variant = history.get(Vector2i(id, floori(at)))
				var b: Variant = history.get(Vector2i(id, floori(at) + 1))
				if a != null and b != null:
					remote.add(c.remote_view(id, at).pos.distance_to(a.lerp(b, at - floorf(at))))
	lan.run(18000, func(k: int, c: GameClient) -> PlayerCmd: return drivers[k].next(c.state), record)
	for c in lan.clients:
		check(c.status == P, "nessuna disconnessione")
	check(corr.percentile(0.95) <= 0.10, "correzione al 95%%: %.3f m" % corr.percentile(0.95))
	check(corr.top() <= 0.50, "correzione massima: %.3f m" % corr.top())
	check(remote.percentile(0.95) <= 0.15, "scarto dei remoti al 95%%: %.3f m" % remote.percentile(0.95))
	note("correzione 95%% %.4f m, max %.3f m (%d campioni); remoti 95%% %.3f m, max %.3f m (%d campioni)" % [
			corr.percentile(0.95), corr.top(), corr.values.size(), remote.percentile(0.95), remote.top(), remote.values.size()])
	note("stati del primo giocatore: %s" % drivers[0].modes)
	for want: String in ["AIR", "SLIDE", "WALL", "jet", "GROUND"]:
		check(drivers.any(func(d: MixedDriver) -> bool: return d.modes.get(want, 0) > 60), "movimento misto: %s" % want)
	_check_rest(lan, corr)
	var secs := (18000 + REST_TICKS) / 60.0
	for e: MemoryLink.ClientEnd in lan.ends:
		# 40 byte per pacchetto di intestazioni IP/UDP/ENet.
		var up := (e.bytes_up / secs + 60 * 40) * 8 / 1000
		var down := (e.bytes_down / secs + 30 * 40) * 8 / 1000
		check(up < 256 and down < 256, "traffico %.0f/%.0f kbit/s" % [up, down])
	lan.close()


const REST_TICKS := 420


## Comandi rilasciati: (a) da 1 s in poi stesso stato a parità di comando elaborato;
## (b) entro 5 s entrambi fermi e pieni, e da lì coincidenti nello stesso istante.
func _check_rest(lan: Lan, corr: Stats) -> void:
	corr.values.clear()
	var since := {} ## client -> passo in cui entrambi sono a riposo
	for i in range(1, REST_TICKS + 1):
		lan.run(1)
		for c in lan.clients:
			var p := lan.player(c)
			if i >= 60:
				var mine := c.predicted_at(p.last_seq)
				if not check(mine != null and mine.pos.distance_to(p.state.pos) <= 0.01 and absf(mine.fuel - p.state.fuel) <= 0.01,
						"(a) passo %d dal rilascio: stesso comando, stato diverso" % i):
					return
			if p.state.at_rest() and c.state.at_rest():
				since.get_or_add(c, i)
			if since.has(c) and not check(p.state.at_rest() and c.state.at_rest() and c.state.pos.distance_to(p.state.pos) <= 0.01
					and absf(c.state.fuel - p.state.fuel) <= 0.01, "(b) passo %d: a riposo non coincidono" % i):
				return
	for c in lan.clients:
		check(since.get(c, 9999) <= 300, "(b) riposo raggiunto entro 5 s (passo %s)" % since.get(c))
	note("riposo raggiunto dopo %s passi" % [since.values()])
	check(corr.top() <= 0.50 and corr.percentile(0.95) <= 0.10, "correzioni dopo il rilascio: massima %.3f m" % corr.top())


## R15(b) sulla rampa da 50°: rilascio a varie quote, 100 ms ± 10 e perdita 2%.
func test_r15_rilascio_su_rampa() -> void:
	var lan := Lan.new()
	var c := lan.join(100.0, 10.0, 0.02)
	lan.run(60)
	var p := lan.player(c)
	var slowest := 0
	for x: float in [2.8, 2.5, 2.0, 1.75, 1.5, 1.0]:
		p.state.respawn(Vector3(x, 3.6, 13.0))
		p.state.fuel = 0.0
		lan.run(20) # Il client riceve la nuova posizione.
		var corr := Stats.new()
		c.corrected.connect(corr.add)
		var rest := 0
		var up := 0.0
		for i in range(21, 361):
			var ys := p.state.pos.y
			var yc := c.state.pos.y
			lan.run(1)
			up = maxf(up, maxf(p.state.pos.y - ys, c.state.pos.y - yc))
			var still := p.state.at_rest() and c.state.at_rest()
			if still and rest == 0:
				rest = i
			if rest > 0 and not check(still and c.state.pos.distance_to(p.state.pos) <= 0.01, "x=%.2f: a riposo e coincidenti (passo %d)" % [x, i]):
				break
		c.corrected.disconnect(corr.add)
		slowest = maxi(slowest, rest if rest > 0 else 9999)
		check(rest > 0 and rest <= 300, "x=%.2f: fermo e pieno entro 5 s (passo %d)" % [x, rest])
		check(up < 0.005, "x=%.2f: discesa monotona (risalita %.4f)" % [x, up])
		check(corr.top() <= 0.50 and corr.percentile(0.95) <= 0.10, "x=%.2f: correzione massima %.3f m" % [x, corr.top()])
	note("caso peggiore %.2f s" % (slowest / 60.0))
	lan.close()


func test_r15_resistenza_simulata() -> void:
	var lan := Lan.new()
	var drivers: Array[MixedDriver] = []
	for i in 4:
		drivers.append(MixedDriver.new(200 + i))
		lan.join(200.0, 20.0, 0.05)
	lan.run(3600, func(k: int, c: GameClient) -> PlayerCmd: return drivers[k].next(c.state))
	for c in lan.clients:
		check(c.status == P, "200 ms e 5%: ancora collegato")
	lan.close()


## Perdita enorme: qui le correzioni devono avvenire davvero e restare governabili.
func test_riconciliazione_sotto_stress() -> void:
	var lan := Lan.new()
	var c := lan.join(100.0, 30.0, 0.7)
	var d := MixedDriver.new(31)
	var corr := Stats.new()
	for i in 200:
		lan.run(1)
		if c.ready:
			break
	c.corrected.connect(corr.add)
	lan.run(3600, func(_k: int, cl: GameClient) -> PlayerCmd: return d.next(cl.state))
	check(c.status == P, "con il 70%% di perdita resta collegato")
	check(corr.top() > 0.0, "la misura vede le correzioni")
	note("perdita 70%%: correzione 95%% %.3f m, max %.3f m" % [corr.percentile(0.95), corr.top()])
	lan.run(120)
	for e: MemoryLink.ClientEnd in lan.ends:
		e.up.loss = 0.0
		e.down.loss = 0.0
	lan.run(240)
	check(c.state.pos.distance_to(lan.player(c).state.pos) < 0.01, "tornata la rete, le posizioni coincidono")
	lan.close()


func test_comandi_assenti() -> void:
	var lan := Lan.new()
	var c := lan.join()
	lan.run(30)
	# Verso +X: 18 m liberi.
	var fwd := func(_k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(F, -PI * 0.5, 0, S)
	lan.run(30, fwd)
	var p := lan.player(c)
	check(p.state.horizontal_speed() > 7.0, "in sprint")
	lan.run(14, func(_k: int, _c: GameClient) -> PlayerCmd: return null)
	check(p.state.horizontal_speed() > 7.0, "prima di 250 ms conserva i comandi")
	lan.run(20, func(_k: int, _c: GameClient) -> PlayerCmd: return null)
	near(p.state.horizontal_speed(), 0.0, 0.01, "dopo 250 ms sono rilasciati")
	lan.run(30, fwd)
	check(p.state.horizontal_speed() > 7.0, "al ritorno riprende")
	near(c.state.pos.distance_to(p.state.pos), 0.0, 0.3, "client e server di nuovo vicini")
	lan.close()


## Collegamento grezzo che decide da sé quando inviare: imita un client truccato.
class RawClient:
	var lan: Lan
	var end: MemoryLink.ClientEnd
	var player: GameServer.Player
	var seq := 0
	var first_tick := -1
	var worst_lag := 0

	func _init(lan_: Lan) -> void:
		lan = lan_
		end = lan.link.connect_client()
		end.send(0, Protocol.hello(), true)
		lan.run(3)
		player = lan.server.players.values()[-1]

	func send(buttons: int, move := Vector2.ZERO) -> void:
		seq += 1
		var c := PlayerCmd.make(move, 0, 0, buttons)
		c.seq = seq
		end.send(0, Protocol.commands([c] as Array[PlayerCmd]), false)

	## Un passo del server; misura di quanto il tempo del giocatore resta indietro.
	func tick() -> void:
		lan.run(1)
		if first_tick < 0 and player.steps_done > 0:
			first_tick = lan.server.tick_count - player.steps_done
		if first_tick >= 0:
			worst_lag = maxi(worst_lag, lan.server.tick_count - first_tick - player.steps_done)


## Durata in passi di un salto con un comando ogni `every` passi, e ritardo peggiore.
func _slow_jump(every: int) -> Array:
	var lan := Lan.new()
	var r := RawClient.new(lan)
	for i in 60:
		r.send(0)
		r.tick()
	r.send(J)
	r.tick()
	while r.player.state.mode != PlayerState.Mode.AIR:
		r.send(J)
		r.tick()
	var t := 0
	while r.player.state.mode == PlayerState.Mode.AIR and t < 600:
		if t % every == 0:
			r.send(J)
		r.tick()
		t += 1
	var fuel := r.player.state.fuel
	lan.close()
	return [t, r.worst_lag, fuel]


func test_tempo_rallentato() -> void:
	var normal: int = _slow_jump(1)[0]
	near(normal, 41, 2, "salto normale in passi")
	for every: int in [2, 5, 6, 14, 15, 40]:
		var slow := _slow_jump(every)
		check(slow[0] <= normal + 15, "un comando ogni %d passi: salto di %d passi invece di %d" % [every, slow[0], normal])
		check(slow[1] <= 15, "un comando ogni %d passi: ritardo massimo %d passi" % [every, slow[1]])
		near(slow[2], 1.0, 0.0, "salto tenuto: i passi imposti non valgono come ripressione")


## Un tratto di silenzio dopo l'altro: il ritardo si conta in totale, non per tratto.
func test_ritardo_totale_a_tratti() -> void:
	var lan := Lan.new()
	var r := RawClient.new(lan)
	for i in 1200:
		if i % 20 < 8:
			r.send(0, F)
		r.tick()
	check(r.worst_lag <= 15, "ritardo massimo %d passi" % r.worst_lag)
	check(r.player.steps_done >= 1200 - 15 - 3, "tempo quasi intero: %d passi su 1200" % r.player.steps_done)
	lan.close()


func test_client_regolare_mai_forzato() -> void:
	var lan := Lan.new()
	var drivers: Array[MixedDriver] = []
	for i in 4:
		drivers.append(MixedDriver.new(400 + i))
		lan.join(200.0, 20.0, 0.05)
	lan.run(18000, func(k: int, c: GameClient) -> PlayerCmd: return drivers[k].next(c.state))
	for c in lan.clients:
		check(c.status == P and lan.player(c).imposed_total == 0, "200 ms ± 20, 5%%: %d passi imposti" % lan.player(c).imposed_total)
	lan.close()


## Giocatore onesto che a ogni scatto perde `lost` passi per sempre, circa ogni 5 s per 5 minuti.
func test_scatti_ripetuti_recuperati() -> void:
	for lost: int in [4, 10]:
		for k in 4:
			var lan := Lan.new()
			var c := lan.join(100.0, 10.0, 0.02)
			lan.ends[0].up.rng.seed = k + 5
			lan.ends[0].down.rng.seed = k + 50
			lan.run(60)
			var corr := Stats.new()
			c.corrected.connect(corr.add)
			var d := MixedDriver.new(500 + k)
			var rng := RandomNumberGenerator.new()
			rng.seed = k
			var hit := 200
			var skip_ := 0
			var t := 0
			var worst := 0
			for i in 18000:
				if i == hit:
					# Recupero concluso: prima dello scatto dopo non resta ritardo accumulato.
					worst = maxi(worst, lan.player(c).lag)
					skip_ = lost
					hit += rng.randi_range(200, 400)
				var idle := skip_ > 0
				skip_ -= int(idle)
				lan.run(1, func(_k: int, cl: GameClient) -> PlayerCmd:
					if idle:
						return null
					# Metà dei giri: salto e jetpack tenuto, il caso che soffre di più i passi imposti.
					return d.next(cl.state) if k % 2 else PlayerCmd.make(Vector2.ZERO, 0, 0, J if t % 300 < 10 or t % 300 >= 14 and t % 300 < 85 else 0))
				t += int(not idle)
			var what := "scatti da %d passi, giro %d" % [lost, k]
			check(lan.player(c).imposed_total == 0, "%s: %d passi imposti" % [what, lan.player(c).imposed_total])
			check(worst <= 2, "%s: ritardo residuo %d passi" % [what, worst])
			check(corr.percentile(0.95) <= 0.10 and corr.top() <= 0.50, "%s: correzioni 95%% %.3f, max %.3f m" % [what, corr.percentile(0.95), corr.top()])
			lan.close()


## Il recupero è graduale, non supera il credito del server e non si vede: la telecamera
## non accelera di colpo.
func test_recupero_graduale() -> void:
	var lan := Lan.new()
	var c := lan.join(100.0, 0.0, 0.0)
	var fwd := func(_k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(F, -PI / 2, 0, S)
	lan.run(60)
	lan.run(8, func(_k: int, _c: GameClient) -> PlayerCmd: return null)
	var from := c._seq
	var seqs := []
	var drawn := []
	for i in 150:
		var s0 := c._seq
		lan.run(1, fwd)
		seqs.append(c._seq - s0)
		drawn.append(c.state.pos + c.visual_offset)
	check(seqs.max() == 2, "mai più di un passo in più per volta (%d)" % seqs.max())
	var last := -100
	for i in seqs.size():
		if seqs[i] == 2:
			check(i - last >= 10, "almeno 10 passi tra un recupero e l'altro (%d)" % (i - last))
			last = i
	between(c._seq - from - 150, 6, 9, "passi recuperati degli 8 persi")
	check(lan.player(c).lag == 0, "ritardo azzerato (%d)" % lan.player(c).lag)
	for i in range(20, 140):
		var step: float = drawn[i].distance_to(drawn[i - 1]) * 60.0
		between(step, 7.4, 7.5 * 1.25, "velocità mostrata al passo %d" % i)
	lan.close()


## Client fermo per un secondo in piena corsa: i passi imposti arrivano anche a lui e,
## ripreso il ritmo, la previsione torna esatta.
func test_riconciliazione_dopo_passi_imposti() -> void:
	var lan := Lan.new()
	var c := lan.join(100.0, 10.0, 0.0)
	var fwd := func(_k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(F, 0, 0, S)
	lan.run(60)
	lan.run(20, fwd)
	lan.run(60, func(_k: int, _c: GameClient) -> PlayerCmd: return null)
	var p := lan.player(c)
	check(p.imposed_total > 30, "passi imposti %d" % p.imposed_total)
	near(p.state.horizontal_speed(), 0.0, 0.01, "sul server i comandi sono rilasciati")
	lan.run(30)
	near(c.state.pos.distance_to(p.state.pos), 0.0, 0.01, "client riportato alla posizione del server")
	var d := MixedDriver.new(12)
	lan.run(60, func(_k: int, cl: GameClient) -> PlayerCmd: return d.next(cl.state))
	var before := p.imposed_total
	var corr := Stats.new()
	c.corrected.connect(corr.add)
	lan.run(600, func(_k: int, cl: GameClient) -> PlayerCmd: return d.next(cl.state))
	check(p.imposed_total == before, "ripreso il ritmo nessun altro passo imposto (%d)" % (p.imposed_total - before))
	near(corr.top(), 0.0, 0.001, "nessuna correzione residua")
	lan.close()


## Comandi trattenuti dalla rete e consegnati tutti insieme: quelli dei passi già imposti
## si scartano, gli altri recuperano il ritardo.
func test_comandi_tardivi_scartati() -> void:
	for blocked: int in [22, 28, 40]:
		_late_commands(blocked)


func _late_commands(blocked: int) -> void:
	var lan := Lan.new()
	var c := lan.join(60.0)
	var fwd := func(_k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(F, 0, 0, S)
	lan.run(60)
	var p := lan.player(c)
	var up: NetSim = lan.ends[0].up
	var steps := p.steps_done
	var seq := p.last_seq
	for i in blocked:
		up._queue.map(func(q: Array) -> void: q[0] = maxf(q[0], lan.link.now_ms + 20.0))
		lan.run(1)
	var imposed := p.imposed_total
	check(imposed >= blocked - 20, "passi imposti durante il blocco: %d" % imposed)
	lan.run(30, fwd)
	check(p.imposed_total == imposed, "nessun altro passo imposto dopo la consegna")
	near(p.steps_done - steps, blocked + 30, 2, "il tempo perso è recuperato")
	near((p.last_seq - seq) - (p.steps_done - steps - imposed), imposed, 1, "comandi scartati quanti i passi imposti")
	check(p.queue.size() <= 3, "nessun ritardo residuo in coda (%d)" % p.queue.size())
	lan.run(60)
	near(c.state.pos.distance_to(p.state.pos), 0.0, 0.01, "client e server coincidono")
	lan.close()


## Dopo 15 passi dall'ultimo imposto lo scarto scade: i comandi che arrivano da lì in poi
## sono buoni anche se in gruppo.
func test_scadenza_scarto_tardivi() -> void:
	for wait: int in [5, 14, 16, 40]:
		var lan := Lan.new()
		var r := RawClient.new(lan)
		for i in 30:
			r.send(0)
			r.tick()
		while r.player.imposed_total < 10:
			r.tick()
		# `wait` passi regolari dopo l'ultimo imposto, poi 20 comandi insieme: 4 oltre il ritardo.
		for i in wait - 1:
			r.send(0)
			r.tick()
		check(r.player.imposed_total == 10, "nessun altro passo imposto")
		var seq := r.player.last_seq
		var steps := r.player.steps_done
		for i in 20:
			r.send(0)
		for i in 10:
			r.tick()
		var dropped := (r.player.last_seq - seq) - (r.player.steps_done - steps)
		near(dropped, 4 if wait <= 15 else 0, 0, "comandi scartati %d passi dopo l'ultimo imposto" % wait)
		lan.close()


## Nei messaggi non esiste un destinatario: aggiungerlo rende il messaggio non valido.
func test_comando_per_un_altro_giocatore() -> void:
	var lan := Lan.new()
	var a := lan.join()
	var b := lan.join()
	lan.run(30)
	var victim := lan.player(a)
	var from := victim.state.pos
	var seq := victim.last_seq
	var mine := lan.player(b).state.pos
	var end: MemoryLink.ClientEnd = lan.ends[1]
	for i in 8:
		var cmd := PlayerCmd.make(F, 0, 0, J | S)
		cmd.seq = victim.last_seq + 2
		var valid := Protocol.commands([cmd] as Array[PlayerCmd])
		for forged: PackedByteArray in [PackedByteArray([a.id]) + valid, valid + PackedByteArray([a.id]),
				PackedByteArray([Protocol.C2S.COMMANDS, a.id]) + valid.slice(1)]:
			check(Protocol.read_commands(forged) == null, "messaggio con destinatario rifiutato")
			if i == 0:
				end.send(0, forged, true)
		lan.run(1, func(k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.new() if k == 0 else PlayerCmd.make(F, 0, 0, S))
	lan.run(20, func(k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.new() if k == 0 else PlayerCmd.make(F, 0, 0, S))
	check(victim.state.pos == from and victim.state.fuel == 1.0, "il giocatore preso di mira non si muove")
	near(victim.last_seq - seq, 28, 1, "e continua a ricevere solo i propri comandi")
	check(lan.player(b).state.pos.distance_to(mine) > 1.0, "chi invia muove solo sé stesso")
	lan.close()


func test_silenzio_e_uscita() -> void:
	var lan := Lan.new()
	var a := lan.join()
	var b := lan.join()
	var c := lan.join()
	lan.run(30)
	check(lan.server.players.size() == 3 and a.remote_ids().size() == 2, "tre in partita")
	b.leave()
	lan.run(10, func(k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.new() if k != 1 else null)
	check(a.remote_ids().size() == 1, "uscita volontaria: sparisce subito")
	lan.run(299, func(k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.new() if k == 0 else null)
	check(lan.server.players.size() == 1 and a.remote_ids().is_empty(), "caduta: sparisce entro 5 s")
	check(a.status == P, "gli altri continuano")
	var d := lan.join()
	lan.run(30, func(k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.new() if k in [0, 3] else null)
	check(d.status == P, "rientro possibile")
	check(c != null, "")
	lan.close()


func test_host_sparito() -> void:
	var lan := Lan.new()
	var c := lan.join()
	lan.run(30)
	for i in 300:
		lan.link.now_ms += 16.67
		c.tick(PlayerCmd.new())
	check(c.end_reason == GameClient.End.LOST, "host muto: torna al menu entro 5 s")
	var c2 := lan.join()
	lan.run(30)
	lan.server.close()
	c2.tick(PlayerCmd.new())
	c2.tick(PlayerCmd.new())
	check(c2.end_reason == GameClient.End.HOST_CLOSED, "host uscito: avviso immediato")


## Host bloccato per poco più di 4 s (per esempio mentre se ne trascina la finestra): si riprende.
func test_host_bloccato_e_ripreso() -> void:
	var lan := Lan.new()
	var c := lan.join(60.0)
	lan.run(60)
	for i in 255:
		lan.link.now_ms += 1000.0 / 60.0
		c.tick(PlayerCmd.make(F, 0, 0, 0))
	check(c.status == P, "4,25 s di silenzio non chiudono la partita")
	lan.run(120)
	check(c.status == P and lan.server.players.size() == 1, "alla ripresa si continua")
	near(c.state.pos.distance_to(lan.player(c).state.pos), 0.0, 0.01, "client e server coincidono")
	check(lan.player(c).queue.size() <= 3, "nessun ritardo residuo (%d in coda)" % lan.player(c).queue.size())
	lan.close()


func test_partita_piena_e_versione() -> void:
	var lan := Lan.new()
	for i in 8:
		lan.join()
	lan.run(20)
	check(lan.server.players.size() == 8, "otto giocatori")
	var ninth := lan.join()
	var old := lan.join(0, 0, 0, Protocol.VERSION + 1)
	lan.run(20)
	check(ninth.end_reason == GameClient.End.FULL, "il nono: Partita piena")
	check(old.end_reason == GameClient.End.VERSION, "versione diversa rifiutata")
	# Le versioni già consegnate hanno regole o messaggi diversi.
	check(Protocol.VERSION == 7, "versione di rete 7")
	for v: int in [2, 3, 4, 5, 6]:
		var delivered := lan.join(0, 0, 0, v)
		lan.run(20)
		check(delivered.end_reason == GameClient.End.VERSION, "versione %d rifiutata con il suo motivo" % v)
	for i in 8:
		check(lan.clients[i].status == P and lan.clients[i].remote_ids().size() == 7, "gli altri non ne risentono")
	var spots := {}
	for id: int in lan.server.players:
		spots[lan.server.players[id].state.pos.snapped(Vector3.ONE)] = true
	check(spots.size() == 8, "punti di partenza tutti diversi")
	lan.close()


func test_messaggi_falsi() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var lan := Lan.new()
	var c := lan.join()
	lan.run(20)
	var p := lan.player(c)
	var end: MemoryLink.ClientEnd = lan.ends[0]
	var valid := Protocol.commands([PlayerCmd.make(F, 0, 0, 0)] as Array[PlayerCmd])
	for i in 3000:
		var b := PackedByteArray()
		match i % 4:
			0:
				for k in rng.randi_range(0, 80):
					b.append(rng.randi() & 255)
			1:
				b = valid.slice(0, rng.randi_range(0, valid.size() - 1))
			2:
				b = valid.duplicate()
				b[rng.randi() % b.size()] = rng.randi() & 255
			3:
				b = var_to_bytes({"pos": Vector3(1, 2, 3), "fuel": 1.0, "id": 1})
		var out: Variant = Protocol.read_commands(b)
		if out != null:
			for cmd: PlayerCmd in out:
				check(cmd.move().length() <= 1.0001 and absf(cmd.pitch_rad()) < 1.56, "comando nei limiti")
		check(Protocol.read_hello(b) == -1, "saluto falso rifiutato")
		if b.size() > 0 and i < 40:
			end.send(0, b, true)
			lan.run(1)
			check(p.state.horizontal_speed() <= 12.0 and p.state.pos.is_finite(), "il server resta valido")
	# Valori non numerici nei messaggi verso il client.
	var snap := Protocol.snapshot_head(1, 1, PlayerState.new(), 0)
	snap.encode_float(10, NAN)
	check(Protocol.read_snapshot(snap) == null, "NaN rifiutato")
	snap = Protocol.snapshot_head(1, 1, PlayerState.new(), 200)
	check(Protocol.read_snapshot(snap) == null, "conteggio falso rifiutato")
	var w := Protocol.welcome(1, GameConfig.new())
	w.encode_float(2 + 4 * 14, INF)
	check(Protocol.read_welcome(w, GameConfig.new()) == -1, "configurazione non finita rifiutata")
	lan.close()


## Client truccato: manda il triplo dei comandi per un secondo e ripete quelli vecchi.
func test_troppi_comandi() -> void:
	var lan := Lan.new()
	var honest := lan.join()
	lan.run(30)
	var end := lan.link.connect_client()
	end.send(0, Protocol.hello(), true)
	lan.run(5)
	var cheat: GameServer.Player = lan.server.players[2]
	var from := cheat.state.pos
	var seq := 0
	var old: PackedByteArray
	for i in 60:
		for k in 3:
			seq += 1
			var c := PlayerCmd.make(F, PI, 0, S)
			c.seq = seq
			var data := Protocol.commands([c] as Array[PlayerCmd])
			end.send(0, data, false)
			if seq == 5:
				old = data
		if old:
			end.send(0, old, false)
		lan.run(1)
	check(cheat.steps_done <= 61 + GameConfig.CMD_LAG_MAX, "passi simulati %d in 60" % cheat.steps_done)
	check(from.distance_to(cheat.state.pos) <= 7.5 * 1.3, "nessun vantaggio di velocità")
	var c2: GameServer.Player = cheat
	for i in 90:
		for k in 4:
			seq += 1
			var c := PlayerCmd.make(F, PI, 0, S)
			c.seq = seq
			end.send(0, Protocol.commands([c] as Array[PlayerCmd]), false)
		lan.run(1)
	check(not lan.server.players.has(c2.id), "abuso continuo: espulso")
	check(lan.server.kicked == 1 and honest.status == P, "l'altro giocatore resta")
	lan.close()


## A lungo termine un client che accelera l'orologio non guadagna passi né carburante.
func test_nessun_vantaggio_prolungato() -> void:
	var lan := Lan.new()
	var c := lan.join()
	lan.run(30)
	var p := lan.player(c)
	var t0 := lan.server.tick_count
	var n0 := p.steps_done
	for i in 1200:
		lan.link.now_ms += 16.67
		c.tick(PlayerCmd.make(F, 0, 0, J))
		if i % 5 == 0:
			c.tick(PlayerCmd.make(F, 0, 0, J))
		lan.server.tick()
	check(p.steps_done - n0 <= lan.server.tick_count - t0 + GameConfig.CMD_LAG_MAX, "passi: %d su %d" % [p.steps_done - n0, lan.server.tick_count - t0])
	check(c.status == P, "20%% in più non basta per l'espulsione")
	lan.close()


func test_posizione_falsa_ignorata() -> void:
	var lan := Lan.new()
	var c := lan.join()
	lan.join()
	lan.run(30)
	var before := lan.player(c).state.pos
	c.state.pos += Vector3(5, 3, 0)
	c.state.fuel = 1.0
	lan.run(10)
	check(lan.player(c).state.pos.distance_to(before) < 0.01, "la posizione del client non conta")
	check(c.state.pos.distance_to(before) < 0.01, "il client viene riportato a posto")
	lan.close()


func test_caduta_fuori_dal_mondo() -> void:
	var lan := Lan.new()
	var c := lan.join(100.0, 10.0, 0.02)
	lan.run(60)
	var p := lan.player(c)
	p.state.pos = Vector3(0, -9.5, 0)
	p.state.mode = PlayerState.Mode.AIR
	p.state.fuel = 0.2
	lan.run(60)
	check(p.state.pos.y > -0.1 and p.state.vel.length() < 0.01 and p.state.fuel == 1.0, "ricompare fermo e pieno entro 1 s")
	check(c.state.pos.distance_to(p.state.pos) < 0.01, "anche sul client")
	lan.close()


## 20 fotogrammi al secondo: tre passi a raffica ogni 50 ms.
func test_pc_lento() -> void:
	var lan := Lan.new()
	var c := lan.join(100.0, 10.0, 0.02)
	lan.run(60)
	var d := MixedDriver.new(9)
	var corr := Stats.new()
	c.corrected.connect(corr.add)
	for i in 1200:
		lan.link.now_ms += 1000.0 / 60.0
		if i % 3 == 0:
			for k in 3:
				c.tick(d.next(c.state))
		lan.server.tick()
	check(c.status == P, "resta collegato")
	check(corr.percentile(0.95) <= 0.1 and corr.top() <= 0.5, "correzioni a 20 fps: 95%% %.3f, max %.3f" % [corr.percentile(0.95), corr.top()])
	lan.close()


# --- Parte 2: colpi con rete disturbata (R24, R25, R34 e casi limite) ---

const FIRE := PlayerCmd.FIRE
const AIM := PlayerCmd.AIM


## Bersaglio che corre a 7,5 m/s lungo X, avanti e indietro, nella corsia libera dietro la zona coperta.
class Runner:
	var side := 1.0

	func next(s: PlayerState) -> PlayerCmd:
		if absf(s.pos.x) > 11.0:
			side = -signf(s.pos.x)
		return PlayerCmd.make(Vector2(0, 1), -PI * 0.5 * side, 0, PlayerCmd.SPRINT)


## Chi spara mira al centro del busto mostrato; si confronta il giudizio del suo schermo con le
## conferme del server. Restituisce [a segno sul client, confermati, danni non previsti].
func _confirmed(rtt: float, jitter: float, loss: float, weapon: int, ticks: int, seed_: int) -> Array:
	var lan := Lan.new()
	for i in 2:
		lan.join(rtt, jitter, loss)
		lan.ends[i].up.rng.seed = seed_ + i
		lan.ends[i].down.rng.seed = seed_ + i + 50
	lan.server.cfg.kills_to_win = 1000
	lan.server.cfg.max_hp = 250
	lan.run(60)
	var a := lan.clients[0]
	var b := lan.clients[1]
	var runner := Runner.new()
	var fast := [0]
	var predicted := {}
	var confirmed := {}
	a.fired.connect(func(shot: Shot) -> void:
		for o in a.trace(shot, roundf(a.render_tick() * 8.0) / 8.0):
			if o.kind == GameClient.Impact.PLAYER:
				predicted[shot.number] = lan.server.tick_count)
	a.hit_confirmed.connect(func(h: Protocol.Hit) -> void: confirmed[h.number] = true)
	lan.player(a).state.pos = Vector3(0, 0.01, 6)
	lan.player(b).state.pos = Vector3(0, 0.01, -2)
	lan.run(ticks, func(k: int, c: GameClient) -> PlayerCmd:
		if k == 1:
			return runner.next(c.state)
		var v := a.remote_view(b.id, a.render_tick() + 1.0)
		var fire := FIRE if c.state.prev_buttons & FIRE == 0 or c.cfg.weapons[weapon].automatic else 0
		return Duel.look(c.state, c.cfg, v.pos + HitZones.chest(v.low(), c.cfg), fire | AIM, Vector2.ZERO, weapon + 1),
		func() -> void:
			# Bersaglio sempre vivo e colpibile: qui si misura solo la compensazione.
			lan.player(b).hp = 250
			fast[0] += int(lan.player(b).state.horizontal_speed() > 7.4))
	check(fast[0] > ticks * 0.8, "bersaglio in corsa a 7,5 m/s per %d passi su %d" % [fast[0], ticks])
	lan.run(60)
	var good := 0
	for n: int in predicted:
		good += int(confirmed.has(n))
	var extra := 0
	for n: int in confirmed:
		extra += int(not predicted.has(n))
	lan.close()
	return [predicted.size(), good, extra]


func test_r24_colpi_confermati() -> void:
	var total := [0, 0, 0]
	for weapon: int in [0, 1, 2]:
		for seed_: int in [1, 2]:
			var r := _confirmed(100.0, 10.0, 0.02, weapon, 1800, seed_ * 100)
			for i in 3:
				total[i] += r[i]
			check(r[0] >= 15 and r[1] >= r[0] * 0.95, "arma %d: confermati %d su %d" % [weapon, r[1], r[0]])
	note("100 ms ± 10, 2%%: confermati %d colpi su %d (%.1f%%), %d non previsti" % [total[1], total[0], 100.0 * total[1] / total[0], total[2]])
	var local := _confirmed(0.0, 0.0, 0.0, 0, 1200, 7)
	check(local[0] > 100 and local[1] == local[0], "chi ospita o gioca da solo: confermati %d su %d" % [local[1], local[0]])
	var limit := _confirmed(130.0, 0.0, 0.0, 0, 1200, 7)
	check(limit[1] >= limit[0] * 0.95, "130 ms: ancora dritto sul bersaglio (%d su %d)" % [limit[1], limit[0]])


## Istanti dichiarati falsi: mai nel futuro, mai oltre 300 ms, mai all'indietro.
func test_r24_istante_falso() -> void:
	var lan := Lan.new()
	var c := lan.join()
	lan.join()
	lan.run(100)
	var p := lan.player(c)
	var now := lan.server.tick_count
	for d: Array in [[-5.0, now], [-4000.0, now], [3.0, now - 3.0], [17.5, now - 17.5], [18.5, now - 18.0], [3000.0, now - 18.0]]:
		p.last_shown = 0.0
		var cmd := PlayerCmd.new()
		cmd.shown = roundi((now - d[0]) * 8) & 0xFFFF
		near(lan.server._shown_at(p, cmd), d[1], 0.0, "dichiarati %s passi fa" % d[0])
	p.last_shown = now - 4.0
	var back := PlayerCmd.new()
	back.shown = (now - 10) * 8 & 0xFFFF
	near(lan.server._shown_at(p, back), now - 4.0, 0.0, "mai prima di uno già dichiarato")
	lan.close()


## Lo storico riporta le pose di allora, ma mai chi è ricomparso nel frattempo.
func test_r24_storico() -> void:
	var lan := Lan.new()
	lan.join()
	var b := lan.join()
	lan.run(60)
	var p := lan.player(b)
	var seen := {}
	lan.run(40, func(k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(F, PI if lan.server.tick_count % 40 < 20 else 0.0, 0, S) if k == 1 else PlayerCmd.new(),
		func() -> void: seen[lan.server.tick_count] = p.state.pos)
	var now := lan.server.tick_count
	for ago in range(0, 19):
		check(lan.server.combat.pose_at(p, now - ago, now).pos.distance_to(seen[now - ago]) < 0.03, "%d passi fa" % ago)
	var shot := Shot.new()
	shot.player = 1
	shot.weapon = 2
	shot.origin = seen[now - 12] + Vector3(0, 1, 5)
	p.protection = 0
	check(lan.server.combat.resolve(shot, now - 12, lan.server.players, now).size() == 1, "colpito dov'era")
	p.protection = 5
	check(lan.server.combat.resolve(shot, now - 12, lan.server.players, now).is_empty(), "protetto adesso")
	p.protection = 0
	p.state.dead = true
	check(lan.server.combat.resolve(shot, now - 12, lan.server.players, now).is_empty(), "morto adesso")
	p.state.dead = false
	p.state.teleports += 1
	check(lan.server.combat.resolve(shot, now - 12, lan.server.players, now).is_empty(), "dov'era prima di ricomparire")
	lan.close()


## A parità di comando elaborato lo stato dell'arma coincide in tutti i passi, e ogni colpo
## predetto si mostra una volta sola.
func test_r25_munizioni_coincidenti() -> void:
	var lan := Lan.new()
	var drivers: Array[MixedDriver] = []
	var shown := []
	for i in 3:
		lan.join(100.0, 10.0, 0.02)
		drivers.append(MixedDriver.new(60 + i))
		shown.append([])
		lan.clients[i].fired.connect(func(s: Shot) -> void: shown[i].append(s.number))
	lan.server.cfg.max_hp = 250
	lan.run(60)
	var compared := [0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	lan.run(3600, func(k: int, c: GameClient) -> PlayerCmd:
		var cmd := drivers[k].next(c.state)
		cmd.buttons |= rng.randi() & (FIRE | AIM) | (PlayerCmd.RELOAD if rng.randi() % 150 == 0 else 0) if c._seq % 9 < 4 else FIRE
		cmd.weapon = rng.randi_range(1, 3) if rng.randi() % 400 == 0 else 0
		return cmd,
		func() -> void:
			for c in lan.clients:
				var p := lan.player(c)
				p.hp = 250 # Nessuna morte nel mezzo.
				var mine := c.predicted_at(p.last_seq)
				if mine != null and mine.teleports == p.state.teleports:
					compared[0] += 1
					if not mine.nearly_equals(p.state):
						check(false, "passo %d: arma %d/%d, usati %x/%x, colpo %d/%d, ricarica %d/%d" % [lan.server.tick_count, mine.weapon, p.state.weapon,
								mine.used, p.state.used, mine.shots, p.state.shots, mine.reload, p.state.reload]))
	check(compared[0] > 9000, "confronti %d" % compared[0])
	for k in 3:
		check(shown[k].size() > 100 and shown[k] == range(shown[k][0], shown[k][0] + shown[k].size()), "client %d: %d colpi, tutti una volta" % [k, shown[k].size()])
	lan.close()


## Con correzioni vere (perdita del 70%) nessun colpo si rivede.
func test_r25_colpi_mai_ripetuti() -> void:
	var lan := Lan.new()
	var c := lan.join(100.0, 30.0, 0.7)
	lan.join()
	lan.run(200)
	var numbers := []
	c.fired.connect(func(s: Shot) -> void: numbers.append(s.number))
	var d := MixedDriver.new(8)
	lan.run(2400, func(k: int, cl: GameClient) -> PlayerCmd:
		if k == 1:
			return PlayerCmd.new()
		var cmd := d.next(cl.state)
		cmd.buttons |= FIRE if cl._seq % 50 < 30 else 0
		return cmd)
	check(c.replayed > 0, "correzioni avvenute")
	var unique := {}
	for n: int in numbers:
		unique[n] = true
	check(numbers.size() > 100 and unique.size() == numbers.size(), "%d colpi mostrati, %d diversi" % [numbers.size(), unique.size()])
	lan.close()


## Ogni colpo partito sul server dopo la ricomparsa si vede sul client una volta sola, anche se è
## partito prima che il client sapesse di essere vivo. Pressioni a ogni sfasamento possibile.
func test_r25_colpi_dopo_la_ricomparsa() -> void:
	for rtt: float in [0.0, 100.0]:
		var early := [0]
		var total := 0
		for phase in 16:
			var lan := Lan.new()
			var c := lan.join(rtt)
			var o := lan.join(rtt)
			lan.run(90)
			var p := lan.player(c)
			lan.server._die(p, lan.player(o), Protocol.Hit.new())
			lan.run(140)
			check(c.state.dead, "ancora morto")
			var numbers := []
			var alive := [0]
			c.respawned.connect(func() -> void: alive[0] = lan.server.tick_count)
			c.fired.connect(func(s: Shot) -> void:
				numbers.append(s.number)
				early[0] += int(lan.server.tick_count == alive[0])
				check(not c.state.dead and s.weapon == 0 and s.origin.distance_to(c.state.eyes(c.cfg)) < 1.0, "colpo %d dal posto nuovo" % s.number)
				near(s.yaw, 0.5, 0.2, "nella direzione inviata"))
			var first := p.state.shots
			lan.run(80, func(k: int, _c: GameClient) -> PlayerCmd:
				return PlayerCmd.make(Vector2.ZERO, 0.5, 0.0, FIRE if k == 0 and (lan.server.tick_count + phase) % 16 < 3 else 0))
			lan.run(30)
			total += numbers.size()
			check(p.state.teleports == c.state.teleports and p.state.shots > first, "ricomparso, ha sparato")
			check(numbers == range(first + 1, p.state.shots + 1), "%d ms, sfasamento %d: mostrati %s, sul server da %d a %d" % [rtt, phase, numbers, first + 1, p.state.shots])
			lan.close()
		if rtt > 0.0:
			check(early[0] > 0, "la prova comprende colpi partiti prima che il client lo sapesse")
		note("%d ms: %d colpi, %d mostrati insieme alla ricomparsa" % [rtt, total, early[0]])


## I comandi di sparo inviati prima di sapere di essere morti arrivano al server dopo: non parte nulla.
func test_colpo_arrivato_dopo_la_morte() -> void:
	for weapon in 3:
		var lan := Lan.new()
		var c := lan.join(100.0)
		var o := lan.join(100.0)
		lan.run(90)
		lan.run(60, func(k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(Vector2.ZERO, 0.0, 0.0, 0, weapon + 1 if k == 0 else 0))
		var p := lan.player(c)
		var mine := []
		var seen := []
		c.fired.connect(func(s: Shot) -> void: mine.append(s.number))
		o.remote_fired.connect(func(s: Shot) -> void: seen.append(s.number))
		# Il client preme adesso; il server lo dichiara morto prima che il comando arrivi.
		var fire := func(k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(Vector2.ZERO, 0.0, 0.0, FIRE if k == 0 else 0)
		lan.run(2, fire)
		check(mine.size() == 1 and p.state.shots == 0, "arma %d: partito sul client, non ancora sul server" % weapon)
		lan.server._die(p, lan.player(o), Protocol.Hit.new())
		lan.run(60, fire)
		check(c.state.dead and p.state.shots == 0 and p.state.ammo(c.cfg) == c.cfg.weapons[weapon].magazine, "arma %d: nessun colpo dopo la morte" % weapon)
		check(seen.is_empty(), "arma %d: nessuno lo vede" % weapon)
		check(c.state.shots == 0, "arma %d: il client si corregge" % weapon)
		# Tasto mai lasciato: nemmeno la ricomparsa lo fa partire.
		lan.run(160, fire)
		check(not c.state.dead and p.state.shots == 0, "arma %d: dopo la ricomparsa bisogna ripremere" % weapon)
		lan.close()


## Client truccato che manda comandi di sparo a raffica, a tratti o in ritardo.
func test_cadenza_non_aggirabile() -> void:
	for w: int in [0, 1, 2]:
		for pattern in 3:
			var lan := Lan.new()
			var r := RawClient.new(lan)
			r.player.state.weapon = w
			var def := lan.server.cfg.weapons[w]
			var times := []
			var last := r.player.state.shots
			for i in 900:
				var count: int = [3 if i % 3 == 0 else 0, 2 if i % 3 == 0 else 1, 12 if i % 40 == 39 else 0][pattern]
				for k in count:
					r.send(FIRE if def.automatic or r.seq % 2 else 0)
				r.tick()
				for n in r.player.state.shots - last:
					times.append(i)
				last = r.player.state.shots
			check(times.size() > 4, "arma %d, schema %d: ha sparato" % [w, pattern])
			for i in times.size():
				for j in range(i, times.size()):
					var possible: int = (times[j] - times[i] + 15) / def.interval_ticks + 1
					if j - i + 1 > possible:
						check(false, "arma %d, schema %d: %d colpi in %d passi" % [w, pattern, j - i + 1, times[j] - times[i]])
						break
			# Caricatore: mai più colpi di fila di quanti ne contiene senza il tempo di ricarica.
			for i in range(def.magazine, times.size()):
				check(times[i] - times[i - def.magazine] >= def.reload_ticks - 15, "arma %d: ricarica rispettata" % w)
			lan.close()


func test_comandi_assenti_sparando() -> void:
	var lan := Lan.new()
	var c := lan.join()
	lan.run(30)
	var p := lan.player(c)
	var hold := func(_k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(Vector2.ZERO, 0, 0, FIRE)
	lan.run(20, hold)
	lan.run(18, func(_k: int, _c: GameClient) -> PlayerCmd: return null)
	var n := p.state.shots
	lan.run(40, func(_k: int, _c: GameClient) -> PlayerCmd: return null)
	check(p.state.shots == n, "oltre 250 ms l'arma tace")
	lan.run(20, hold)
	check(p.state.shots > n, "al ritorno l'automatica riprende")
	# Con un'arma a colpo singolo il tasto ancora tenuto non vale.
	p.state.weapon = 1
	p.state.used = 0
	lan.run(20)
	lan.run(10, hold)
	n = p.state.shots
	lan.run(80, func(_k: int, _c: GameClient) -> PlayerCmd: return null)
	lan.run(30, hold)
	check(p.state.shots == n, "nessuna nuova pressione")
	lan.close()


## Otto umani che sparano sempre: traffico e un solo pacchetto per aggiornamento.
func test_r34_traffico() -> void:
	for w: int in [0, 1]:
		var lan := Lan.new()
		var drivers: Array[MixedDriver] = []
		for i in 8:
			lan.join(100.0, 10.0, 0.02)
			drivers.append(MixedDriver.new(800 + i))
		lan.run(60)
		for e: MemoryLink.ClientEnd in lan.ends:
			e.bytes_up = 0
			e.bytes_down = 0
			e.packets_down = 0
		lan.run(1200, func(k: int, c: GameClient) -> PlayerCmd:
			var cmd := drivers[k].next(c.state)
			cmd.weapon = w + 1
			cmd.buttons |= FIRE if w == 0 or c._seq % 2 else 0
			return cmd)
		var up := 0.0
		var down := 0.0
		for e: MemoryLink.ClientEnd in lan.ends:
			up = maxf(up, (e.bytes_up + 1200 * 44) * 8 / 20000.0)
			down = maxf(down, (e.bytes_down + e.packets_down * 44) * 8 / 20000.0)
		check(up < 256 and down < 256, "traffico %.0f/%.0f kbit/s" % [up, down])
		note("8 giocatori che sparano sempre, arma %d: %.0f kbit/s in uscita, %.0f in entrata" % [w, up, down])
		lan.close()
	var size := Protocol.SNAPSHOT_HEAD + 7 * Protocol.REMOTE_BYTES + 8 * Protocol.SCORE_BYTES
	check(size <= 400, "aggiornamento di %d byte" % size)
	check(6 + 8 * PlayerCmd.BYTES == 86, "comandi di 86 byte")


## Gli stessi eventi attraverso ENet vero, con un intermediario UDP che perde il 20% dei pacchetti.
func test_eventi_con_enet() -> void:
	var port := Procs.free_port()
	var via := Procs.free_port()
	var net := ENetServer.new()
	check(net.listen(port, "127.0.0.1") == OK, "in ascolto")
	var server := GameServer.new([net] as Array[Transport])
	var relay := UdpRelay.new(via, port, 40.0, 10.0, 0.0) # La perdita comincia dopo l'ingresso: qui si provano gli eventi.
	var clients: Array[GameClient] = []
	for i in 2:
		var e := ENetClient.new()
		e.open("127.0.0.1", via)
		clients.append(GameClient.new(e))
	var numbers := []
	clients[1].remote_fired.connect(func(s: Shot) -> void: numbers.append(s.number))
	var start := -1
	# Con il 20% di perdita ENet può rispedire anche dopo secondi: si aspetta fino a 900 passi, poi è perso.
	for i in 900:
		if i >= 420 and start >= 0 and numbers.size() >= server.players[clients[0].id].state.shots:
			break
		relay.pump()
		if start < 0 and clients.all(func(c: GameClient) -> bool: return c.ready):
			start = i
			relay.set_loss(0.2)
		for k in 2:
			clients[k].tick(PlayerCmd.make(Vector2.ZERO, 0, 0, FIRE if k == 0 and start >= 0 and i > start + 30 and i < 300 else 0))
		server.tick()
		await tree.create_timer(0.008).timeout
	check(start >= 0, "entrati")
	check(relay.report().legs.all(func(l: Dictionary) -> bool: return l.lost > 0), "pacchetti persi davvero")
	if start >= 0:
		var shots: int = server.players[clients[0].id].state.shots
		check(shots > 10 and numbers == range(1, shots + 1), "%d colpi, arrivati una volta e in ordine: %s" % [shots, numbers])
	for c in clients:
		c.leave()
	server.close()


## A 20 fotogrammi al secondo stessa cadenza, nessun colpo perso o doppio.
func test_pc_lento_sparando() -> void:
	var lan := Lan.new()
	var c := lan.join(100.0, 10.0, 0.02)
	lan.run(60)
	var numbers := []
	c.fired.connect(func(s: Shot) -> void: numbers.append(s.number))
	for i in 210:
		lan.link.now_ms += 1000.0 / 60.0
		if i % 3 == 0:
			for k in 3:
				c.tick(PlayerCmd.make(Vector2.ZERO, 0, 0, FIRE if i < 150 else 0))
		lan.server.tick()
	check(numbers == range(1, 26), "25 colpi in 2,5 s, ognuno una volta: %s" % [numbers])
	check(lan.player(c).state.shots == 25, "gli stessi sul server (%d)" % lan.player(c).state.shots)
	lan.close()
