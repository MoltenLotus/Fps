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
