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


func test_memoria_statica() -> void:
	var r := AppRig.new(tree)
	await r.solo()
	var mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	check(mb < 1024.0, "memoria %.0f MB" % mb)
	note("memoria del motore senza finestra: %.0f MB (la memoria video va misurata su un PC reale)" % mb)
	await r.close()


func test_pacchetto_windows() -> void:
	var path := ProjectSettings.globalize_path("res://build/windows/ProgettoFPS.exe")
	if not FileAccess.file_exists(path):
		note("NON VERIFICATO: pacchetto assente, eseguire prima ./build_windows.sh")
		return
	var mb := FileAccess.open(path, FileAccess.READ).get_length() / 1048576.0
	check(mb < 200.0, "pacchetto %.0f MB" % mb)
	note("ProgettoFPS.exe: %.0f MB" % mb)
	# L'eseguibile non può girare su Linux, ma i dati che contiene sì: si ospita con quelli.
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--no-header", "--main-pck", path, "--", "--ospita"])
	var c: GameClient = null
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000 and (c == null or not c.ready):
		if c == null or c.status == GameClient.Status.ENDED:
			var net := ENetClient.new()
			net.open("127.0.0.1", GameConfig.PORT)
			c = GameClient.new(net)
		c.tick(PlayerCmd.new())
		await tree.physics_frame
	for i in 60:
		c.tick(PlayerCmd.make(Vector2(0, 1), 0.0, 0.0, 0))
		await tree.physics_frame
	check(c.ready and c.remote_ids().size() == 1 and c.state.horizontal_speed() > 4.0, "si entra in una partita ospitata dal pacchetto")
	c.leave()
	OS.kill(pid)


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
