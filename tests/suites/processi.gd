extends TestSuite
## R13, R14, R17 e casi limite con processi Godot separati che si parlano via UDP su localhost.


func _server(p: Procs, secs := 40, bots := 0) -> int:
	var port := Procs.free_port()
	p.start("server", "server", ["port=%d" % port, "secs=%d" % secs, "bots=%d" % bots])
	check(await p.wait("server", "listening", 10) != null, "server avviato senza finestra")
	return port


func _close(p: Procs) -> void:
	p.stop_all()
	var errs := p.script_errors()
	check(errs.is_empty(), "errori nei processi: %s" % "\n".join(errs))


func test_ingresso_uscita_crollo_rientro() -> void:
	var p := Procs.new(tree)
	var port := await _server(p)
	p.start("a", "client", ["port=%d" % port, "secs=60", "seed=1"])
	var joined: Variant = await p.wait("a", "joined", 8)
	if not check(joined != null, "primo client entrato"):
		_close(p)
		return
	var took: float = joined.t - p.events("a", "start")[0].t
	check(took < 3.0, "ingresso in %.2f s (massimo 3)" % took)
	note("ingresso in partita: %.2f s" % took)
	# Entra a partita iniziata, poi esce da solo.
	p.start("b", "client", ["port=%d" % port, "secs=3", "seed=2"])
	check(await p.wait("a", "remotes", 8, {"n": 1.0}) != null, "il secondo si vede")
	var bye: Variant = await p.wait("b", "done", 8)
	var gone: Variant = await p.wait("server", "players", 3, {"n": 1.0})
	await tree.create_timer(1.0).timeout
	var last: Dictionary = p.events("a", "remotes")[-1]
	check(bye != null and gone != null and last.n == 0 and last.t - bye.t < 1.0, "uscita volontaria: sparisce entro 1 s")
	# Crolla (SIGKILL).
	p.start("c", "client", ["port=%d" % port, "secs=60", "seed=3"])
	check(await p.wait("c", "joined", 8) != null, "terzo entrato")
	await tree.create_timer(0.5).timeout
	var t := Time.get_unix_time_from_system()
	p.kill("c")
	await tree.create_timer(5.2).timeout
	last = p.events("a", "remotes")[-1]
	check(last.n == 0 and last.t - t < 5.0 and last.t > t, "crollo: sparisce entro 5 s (%.1f)" % (last.t - t))
	p.start("d", "client", ["port=%d" % port, "secs=60", "seed=3"])
	check(await p.wait("d", "joined", 8) != null, "rientro subito dopo la caduta")
	check(p.events("a", "ended").is_empty(), "il primo ha continuato a giocare")
	# Crolla l'host.
	t = Time.get_unix_time_from_system()
	p.kill("server")
	var ended: Variant = await p.wait("a", "ended", 6)
	check(ended != null and ended.reason == "LOST" and ended.t - t < 5.0, "crollo dell'host: avviso entro 5 s")
	_close(p)


func test_host_esce() -> void:
	var p := Procs.new(tree)
	var port := await _server(p, 4)
	p.start("a", "client", ["port=%d" % port, "secs=60"])
	check(await p.wait("a", "joined", 8) != null, "entrato")
	var done: Variant = await p.wait("server", "done", 8)
	var ended: Variant = await p.wait("a", "ended", 5)
	check(done != null and ended != null and ended.reason == "HOST_CLOSED" and ended.t - done.t < 1.0, "uscita dell'host segnalata")
	_close(p)


func test_piena_versione_irraggiungibile() -> void:
	var p := Procs.new(tree)
	var port := await _server(p)
	for i in 8:
		p.start("c%d" % i, "client", ["port=%d" % port, "secs=60", "seed=%d" % i])
	check(await p.wait("server", "players", 15, {"n": 8.0}) != null, "otto giocatori collegati")
	p.start("nono", "client", ["port=%d" % port, "secs=20"])
	var full: Variant = await p.wait("nono", "ended", 8)
	check(full != null and full.reason == "FULL", "il nono riceve Partita piena")
	if full != null:
		check(full.t - p.events("nono", "start")[0].t < 3.0, "entro 3 s")
	p.start("vecchio", "client", ["port=%d" % port, "secs=20", "version=999"])
	var old: Variant = await p.wait("vecchio", "ended", 8)
	check(old != null and old.reason == "VERSION", "versione diversa rifiutata")
	p.start("perso", "client", ["port=%d" % Procs.free_port(), "secs=20"])
	var lost: Variant = await p.wait("perso", "ended", 8)
	check(lost != null and lost.reason == "UNREACHABLE", "host irraggiungibile")
	if lost != null:
		check(lost.t - p.events("perso", "start")[0].t < 5.0, "messaggio entro 5 s")
	for i in 8:
		check(p.events("c%d" % i, "ended").is_empty(), "il giocatore %d non ne risente" % i)
	_close(p)


## R26: a partita piena chi entra prende il posto di un bot, che torna quando un umano esce o cade.
func test_r26_posti_con_i_bot() -> void:
	var p := Procs.new(tree)
	var port := await _server(p, 60, 7)
	p.start("a", "client", ["port=%d" % port, "secs=60", "seed=1"])
	check(await p.wait("a", "table", 8, {"bots": 7, "humans": 1}) != null, "un umano e 7 bot: partita piena")
	p.start("b", "client", ["port=%d" % port, "secs=5", "seed=2"])
	var joined: Variant = await p.wait("b", "joined", 8)
	check(joined != null, "si entra lo stesso")
	if joined != null:
		check(joined.t - p.events("b", "start")[0].t < 3.0, "entro 3 s")
	for who: String in ["server", "a", "b"]:
		check(await p.wait(who, "table", 3, {"bots": 6, "humans": 2}) != null, "%s: un bot ha lasciato il posto" % who)
	var bye: Variant = await p.wait("b", "done", 10)
	check(bye != null and p.events("b", "ended").is_empty(), "il secondo esce da solo, mai espulso")
	await tree.create_timer(1.0).timeout
	var last: Dictionary = p.events("a", "table")[-1]
	check(bye != null and last.bots == 7 and last.humans == 1 and last.t - bye.t < 1.0, "alla sua uscita il bot torna entro 1 s: %s" % last)
	# Anche dopo un crollo.
	p.start("c", "client", ["port=%d" % port, "secs=60", "seed=3"])
	check(await p.wait("c", "table", 8, {"bots": 6, "humans": 2}) != null, "un altro umano entra")
	p.kill("c")
	await tree.create_timer(5.2).timeout
	last = p.events("a", "table")[-1]
	check(last.bots == 7 and last.humans == 1, "dopo il crollo il bot torna entro 5 s: %s" % last)
	check(p.events("server", "table").all(func(e: Dictionary) -> bool: return e.bots + e.humans <= 8), "mai più di 8")
	check(p.events("a", "table").all(func(e: Dictionary) -> bool: return e.bots + e.humans == 8), "mai un posto vuoto")
	check(p.events("a", "ended").is_empty(), "il primo ha continuato a giocare")
	_close(p)


func test_porta_occupata() -> void:
	var p := Procs.new(tree)
	var port := await _server(p, 10)
	p.start("secondo", "server", ["port=%d" % port])
	check(await p.wait("secondo", "port_busy", 8) != null, "porta occupata segnalata")
	p.stop_all()


func test_abuso_espulso() -> void:
	var p := Procs.new(tree)
	var port := await _server(p)
	p.start("onesto", "client", ["port=%d" % port, "secs=60"])
	p.start("abuso", "client", ["port=%d" % port, "secs=60", "abuse=1"])
	var ended: Variant = await p.wait("abuso", "ended", 12)
	check(ended != null and ended.reason == "ABUSE", "espulso")
	if ended != null:
		between(ended.t - p.events("abuso", "joined")[0].t, 1.0, 3.5, "dopo circa 2 s di abuso")
	check(p.events("onesto", "ended").is_empty(), "l'altro continua")
	_close(p)


## Stessi comandi registrati, due processi diversi e una simulazione qui: stesso risultato.
func test_r17_comandi_registrati() -> void:
	var p := Procs.new(tree)
	var log_ := CmdLog.new()
	var d := MixedDriver.new(77)
	var r := SimRig.arena(ArenaData.SPAWNS[0])
	r.s.respawn(ArenaData.SPAWNS[0])
	for i in 420:
		# Il primo passo del client coincide con l'arrivo del primo stato: comando neutro.
		var c := d.next(r.s) if i > 0 else PlayerCmd.new()
		log_.add(c)
		r.sim.step(r.s, c)
	log_.save_to(p.dir + "/comandi.bin")
	for i in 90:
		r.sim.step(r.s, PlayerCmd.new())
	var ends := []
	for k in 2:
		var port := Procs.free_port()
		p.start("s%d" % k, "server", ["port=%d" % port, "secs=14"])
		check(await p.wait("s%d" % k, "listening", 10) != null, "server")
		p.start("k%d" % k, "client", ["port=%d" % port, "secs=11", "commands=%s/comandi.bin" % p.dir])
	for k in 2:
		var done: Variant = await p.wait("k%d" % k, "done", 20)
		if check(done != null, "client concluso"):
			ends.append(str_to_var(done.pos))
	if ends.size() == 2:
		check(ends[0].distance_to(ends[1]) < 0.001, "stesso arrivo nei due processi")
		check(ends[0].distance_to(r.s.pos) < 0.001, "uguale alla simulazione pura (%s / %s)" % [ends[0], r.s.pos])
	_close(p)
