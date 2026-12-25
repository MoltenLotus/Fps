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
	lan.run(60)
	for c in lan.clients:
		# Il client è avanti di mezza latenza: si confronta l'effetto dello stesso comando.
		var p := lan.player(c)
		var mine := c.predicted_at(p.last_seq)
		check(mine.pos.distance_to(p.state.pos) <= 0.01, "dopo 1 s posizioni uguali (%.4f)" % mine.pos.distance_to(p.state.pos))
		check(absf(mine.fuel - p.state.fuel) <= 0.01, "dopo 1 s carburante uguale")
	lan.run(210)
	for c in lan.clients:
		var st := lan.player(c).state
		check(c.state.pos.distance_to(st.pos) <= 0.01 and absf(c.state.fuel - st.fuel) <= 0.01, "a riposo coincidono nello stesso istante")
	var secs := (18000 + 330) / 60.0
	for e: MemoryLink.ClientEnd in lan.ends:
		# 40 byte per pacchetto di intestazioni IP/UDP/ENet.
		var up := (e.bytes_up / secs + 60 * 40) * 8 / 1000
		var down := (e.bytes_down / secs + 30 * 40) * 8 / 1000
		check(up < 256 and down < 256, "traffico %.0f/%.0f kbit/s" % [up, down])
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
	var fwd := func(_k: int, _c: GameClient) -> PlayerCmd: return PlayerCmd.make(F, 0, 0, S)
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
	check(cheat.steps_done <= 61 + GameConfig.CMD_CREDIT_MAX, "passi simulati %d in 60" % cheat.steps_done)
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
	check(p.steps_done - n0 <= lan.server.tick_count - t0 + GameConfig.CMD_CREDIT_MAX, "passi: %d su %d" % [p.steps_done - n0, lan.server.tick_count - t0])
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
