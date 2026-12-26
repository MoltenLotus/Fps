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
	# Le versioni 2 e 3, già consegnate, hanno regole di movimento diverse.
	check(Protocol.VERSION == 4, "versione di rete 4")
	for v: int in [2, 3]:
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
