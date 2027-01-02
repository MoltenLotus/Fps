extends TestSuite
## R16 (parte misurabile qui) e R17: tempi del server, memoria, pacchetto, ripetibilità.


func test_server_otto_giocatori() -> void:
	var lan := Lan.new()
	var drivers: Array[MixedDriver] = []
	for i in 8:
		lan.join(60.0, 5.0, 0.01)
		drivers.append(MixedDriver.new(300 + i))
	lan.run(30)
	var t := Stats.new()
	for i in 1800:
		lan.link.now_ms += 1000.0 / 60.0
		for k in 8:
			lan.clients[k].tick(drivers[k].next(lan.clients[k].state))
		var t0 := Time.get_ticks_usec()
		lan.server.tick()
		t.add((Time.get_ticks_usec() - t0) / 1000.0)
	check(lan.server.players.size() == 8, "otto giocatori")
	check(t.mean() < 4.0, "passo del server %.3f ms" % t.mean())
	note("passo del server con 8 giocatori: media %.3f ms, 99%% %.3f ms" % [t.mean(), t.percentile(0.99)])
	lan.close()


## R34: 8 umani che sparano sempre con il fucile a pompa, 5 minuti simulati. I comandi arrivano già
## pronti, così si misura solo il server.
func test_server_otto_fucili_a_pompa() -> void:
	var link := MemoryLink.new()
	var server := GameServer.new([link] as Array[Transport])
	server.cfg.kills_to_win = 1000
	var ends := []
	var drivers: Array[MixedDriver] = []
	for i in 8:
		ends.append(link.connect_client())
		ends[i].send(0, Protocol.hello(), true)
		drivers.append(MixedDriver.new(700 + i))
	server.tick()
	server.tick()
	var t := Stats.new()
	for i in range(1, 18001):
		link.now_ms += 1000.0 / 60.0
		for k in 8:
			var s: PlayerState = server.players[k + 1].state
			var cmd := drivers[k].next(s)
			# Mira al più vicino: i colpi devono andare a segno, non solo partire.
			var best := 1000.0
			for id: int in server.players:
				var o: PlayerState = server.players[id].state
				var d := s.pos.distance_to(o.pos)
				if id != k + 1 and not o.dead and d < best:
					best = d
					var look := Duel.look(s, server.cfg, o.pos + Vector3(0, 1, 0))
					cmd.pitch = look.pitch
					if best < 8.0:
						cmd.yaw = look.yaw
			cmd.weapon = 2
			cmd.buttons |= PlayerCmd.FIRE if i % 2 else 0
			cmd.seq = i
			cmd.shown = (server.tick_count - 12) * 8 & 0xFFFF
			ends[k].send(0, Protocol.commands([cmd] as Array[PlayerCmd]), false)
			ends[k].down._queue.clear()
		var t0 := Time.get_ticks_usec()
		server.tick()
		t.add((Time.get_ticks_usec() - t0) / 1000.0)
	var shots := 0
	var deaths := 0
	for id: int in server.players:
		shots += server.players[id].state.shots
		deaths += server.players[id].score.deaths
	check(shots > 1500 and deaths > 20, "colpi %d, morti %d" % [shots, deaths])
	check(t.mean() < 4.0 and t.percentile(0.99) < 8.0, "passo del server: media %.3f ms, 99%% %.3f ms" % [t.mean(), t.percentile(0.99)])
	note("8 fucili a pompa per 5 minuti: media %.3f ms, 99%% %.3f ms; %d colpi, %d morti" % [t.mean(), t.percentile(0.99), shots, deaths])
	server.close()


## R34: un umano in rete e 7 bot veri che combattono per 5 minuti simulati, ragionamento incluso.
func test_server_sette_bot() -> void:
	for difficulty: int in [BotBrain.Difficulty.NORMAL, BotBrain.Difficulty.HARD]:
		var link := MemoryLink.new()
		var server := GameServer.new([link] as Array[Transport], 7, difficulty, 50)
		server.cfg.kills_to_win = 1000
		var end := link.connect_client()
		end.send(0, Protocol.hello(), true)
		server.tick()
		server.tick()
		var driver := MixedDriver.new(900)
		var human: GameServer.Player = server.players[1]
		var t := Stats.new()
		for i in range(1, 18001):
			link.now_ms += 1000.0 / 60.0
			var cmd := driver.next(human.state)
			cmd.buttons |= PlayerCmd.FIRE if i % 60 < 20 else 0
			cmd.seq = i
			cmd.shown = (server.tick_count - 12) * 8 & 0xFFFF
			end.send(0, Protocol.commands([cmd] as Array[PlayerCmd]), false)
			end.down._queue.clear()
			var t0 := Time.get_ticks_usec()
			server.tick()
			t.add((Time.get_ticks_usec() - t0) / 1000.0)
		var shots := 0
		var deaths := 0
		for id: int in server.players:
			shots += server.players[id].state.shots
			deaths += server.players[id].score.deaths
		check(server.players.size() == 8 and shots > 1500 and deaths > 20, "%d partecipanti, colpi %d, morti %d" % [server.players.size(), shots, deaths])
		check(t.mean() < 4.0 and t.percentile(0.99) < 8.0, "passo del server: media %.3f ms, 99%% %.3f ms" % [t.mean(), t.percentile(0.99)])
		note("7 bot (difficoltà %d) e un umano per 5 minuti: media %.3f ms, 99%% %.3f ms, massimo %.1f ms; %d colpi, %d morti" % [
				difficulty, t.mean(), t.percentile(0.99), t.top(), shots, deaths])
		server.close()


## R44: in volo davanti a una parete alta con il salto tenuto, il passo costa al massimo il 25% in
## più che con le manovre spente. Le due misure si alternano, così il resto del PC pesa su entrambe.
func test_presa_in_volo_leggera() -> void:
	var rigs: Array[SimRig] = []
	for on: bool in [true, false]:
		var r := SimRig.new([ArenaData.box("wall", Vector3(-20, 0, -2), Vector3(20, 60, -0.45))])
		if not on:
			r.cfg.climb_fall_speed = -1000.0 # Nessuna velocità ammessa: non si cerca mai.
		rigs.append(r)
	var best := [INF, INF]
	var cmd := PlayerCmd.make(Vector2(0, 1), 0.0, 0.0, PlayerCmd.JUMP)
	for round_ in 300:
		for k in 2:
			var r := rigs[(k + round_) % 2]
			r.place(Vector3(0, 0.01, 0))
			r.s.pos.y = 20.0
			r.s.mode = PlayerState.Mode.AIR
			r.s.coyote = 0
			r.s.fuel = 0.0
			r.s.prev_buttons = PlayerCmd.JUMP
			var t0 := Time.get_ticks_usec()
			for i in 16: # Finché cade sotto i 6 m/s: oltre non si cerca nemmeno.
				r.sim.step(r.s, cmd)
			best[(k + round_) % 2] = minf(best[(k + round_) % 2], Time.get_ticks_usec() - t0)
	check(rigs[0].world.queries > rigs[1].world.queries + 300 * 16 / 2, "le manovre attive cercano davvero il bordo")
	var extra: float = best[0] / best[1] - 1.0
	check(extra <= 0.25, "costo in più: %.0f%% (%.1f contro %.1f µs per passo)" % [extra * 100, best[0] / 16.0, best[1] / 16.0])
	note("in volo davanti a una parete, salto tenuto: %.1f µs per passo, %.1f senza manovre (%+.0f%%)" % [best[0] / 16.0, best[1] / 16.0, extra * 100])


func test_memoria_statica() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	var mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	check(mb < 1024.0, "memoria %.0f MB" % mb)
	note("memoria del motore senza finestra: %.0f MB (la memoria video va misurata su un PC reale)" % mb)
	await r.close()


func test_pacchetto_windows() -> void:
	if not _package_available():
		return
	var mb := FileAccess.open(Package.EXE, FileAccess.READ).get_length() / 1048576.0
	check(mb < 200.0, "pacchetto %.0f MB" % mb)
	note("ProgettoFPS.exe: %.0f MB" % mb)
	var problem := Package.check_digest(Package.EXE)
	check(problem == "", "impronta: " + problem)
	problem = await Package.play(tree, Package.EXE)
	check(problem == "", "partita ospitata dai dati estratti dall'eseguibile: " + problem)


## La prova qui sopra deve accorgersi di un eseguibile rovinato o vecchio.
func test_pacchetto_rovinato_respinto() -> void:
	if not _package_available():
		return
	var whole := FileAccess.get_file_as_bytes(Package.EXE)
	var pck := whole.size() - 12 - whole.decode_u64(whole.size() - 12)
	var path := "/tmp/pacchetto_rovinato_%d.exe" % OS.get_process_id()
	for what: String in ["intatto", "troncato", "dati azzerati", "un byte del motore"]:
		var bad := whole.duplicate()
		match what:
			"troncato":
				bad.resize(whole.size() - 1000)
			"dati azzerati":
				# L'intestazione resta valida: solo eseguendo i dati si vede che non funzionano.
				for i in range(pck + 200, whole.size() - 12):
					bad[i] = 0
			"un byte del motore":
				bad[5000000] ^= 0xFF
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(bad)
		f.close()
		if what == "intatto":
			check(Package.check_digest(path) == "" and await Package.play(tree, path) == "", "la copia intatta passa")
			continue
		check(Package.check_digest(path) != "", "%s: impronta diversa" % what)
		if what != "un byte del motore":
			check(await Package.play(tree, path) != "", "%s: la partita non parte" % what)
	DirAccess.remove_absolute(path)
	# Una cartella con un sorgente scritto adesso: l'eseguibile risulta più vecchio.
	var dir := "/tmp/sorgenti_fps_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir + "/sim")
	FileAccess.open(dir + "/sim/nuovo.gd", FileAccess.WRITE).close()
	check(Package.newer_source(Package.EXE, dir) == dir + "/sim/nuovo.gd", "sorgente più recente riconosciuto")
	DirAccess.remove_absolute(dir + "/sim/nuovo.gd")
	FileAccess.open(dir + "/sim/nuovo.glb", FileAccess.WRITE).close()
	check(Package.newer_source(Package.EXE, dir) == dir + "/sim/nuovo.glb", "modello più recente riconosciuto")
	DirAccess.remove_absolute(dir + "/sim/nuovo.glb")


func _package_available() -> bool:
	if not FileAccess.file_exists(Package.EXE):
		skip("pacchetto Windows assente, eseguire prima ./build_windows.sh")
	elif not FileAccess.file_exists(Package.runtime()):
		skip("motore Linux di distribuzione assente: %s" % Package.runtime())
	else:
		var stale := Package.newer_source(Package.EXE)
		if stale != "":
			skip("pacchetto Windows NON AGGIORNATO: %s è più recente, eseguire ./build_windows.sh" % stale)
	return skipped == ""


func test_r17_ripetibile() -> void:
	var runs := []
	var log_ := CmdLog.new()
	var d := MixedDriver.new(1234)
	for k in 3:
		var r := SimRig.arena(ArenaData.SPAWNS[2])
		for i in 7200:
			if k == 0:
				var c := d.next(r.s)
				log_.add(c)
				r.sim.step(r.s, c)
			else:
				r.sim.step(r.s, log_.at(i))
		runs.append(r.s.copy())
	check(runs[0].pos.distance_to(runs[1].pos) < 0.001 and runs[0].pos.distance_to(runs[2].pos) < 0.001, "2 minuti ripetuti: stesso risultato")
	check(absf(runs[0].fuel - runs[1].fuel) < 0.001, "stesso carburante")
