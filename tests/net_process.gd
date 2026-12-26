extends SceneTree
## Processo di prova senza finestra:
##   godot --headless -s tests/net_process.gd -- server|client|proxy chiave=valore ...
## Scrive un registro di eventi JSON (una riga ciascuno) e, a richiesta, le tracce binarie.

var role := ""
var opt := {}
var log_file: FileAccess
var trace: FileAccess
var server: GameServer
var client: GameClient
var driver: MixedDriver
var ticks := 0
var duration := 0
var stop_after := 0
var remotes := -1
var table := Vector2i(-1, -1) ## Bot e umani in partita.
var was_ready := false
var corr := Stats.new()
var step_us := Stats.new()
var relay: UdpRelay
var abuse := false
var abuse_seq := 0
var cmd_log: CmdLog
var imposed := {} ## id -> passi eseguiti dal server senza comando
var resting := {} ## id -> fermo a terra e pieno


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	for a in args.slice(1):
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	log_file = FileAccess.open(opt.log, FileAccess.WRITE)
	if opt.has("trace"):
		trace = FileAccess.open(opt.trace, FileAccess.WRITE)
	duration = roundi(float(opt.get("secs", "10")) * 60)
	stop_after = roundi(float(opt.get("move", "0")) * 60)
	Engine.max_fps = int(opt.get("fps", "60"))
	match role:
		"server":
			var net := ENetServer.new()
			var err := net.listen(int(opt.port), "127.0.0.1")
			if err != OK:
				emit("port_busy")
				quit(3)
				return
			server = GameServer.new([net] as Array[Transport], int(opt.get("bots", "0")))
			emit("listening")
		"client":
			var net := ENetClient.new()
			net.open("127.0.0.1", int(opt.port))
			client = GameClient.new(net)
			client.hello_version = int(opt.get("version", str(Protocol.VERSION)))
			client.corrected.connect(corr.add)
			abuse = opt.has("abuse")
			if opt.has("commands"):
				cmd_log = CmdLog.load_from(opt.commands)
			driver = MixedDriver.new(int(opt.get("seed", "1")))
			emit("start")
		"proxy":
			Engine.max_fps = 1000
			relay = UdpRelay.new(int(opt.port), int(opt.to), float(opt.rtt), float(opt.jitter), float(opt.loss))
			emit("listening")


func emit(ev: String, data := {}) -> void:
	data.ev = ev
	data.t = Time.get_unix_time_from_system()
	log_file.store_line(JSON.stringify(data))
	log_file.flush()


func _process(_delta: float) -> bool:
	if relay != null:
		relay.pump()
	return false


func _physics_process(_delta: float) -> bool:
	if server == null and client == null and relay == null:
		return false
	ticks += 1
	if server != null:
		_server_tick()
	elif client != null:
		_client_tick()
	if ticks >= duration:
		_finish()
	return false


func _server_tick() -> void:
	var t0 := Time.get_ticks_usec()
	server.tick()
	step_us.add(Time.get_ticks_usec() - t0)
	for id: int in server.players:
		imposed[id] = server.players[id].imposed_total
	if server.players.size() != remotes:
		remotes = server.players.size()
		emit("players", {"n": remotes})
	var bots := server.players.values().filter(func(p: GameServer.Player) -> bool: return p.is_bot()).size()
	_emit_table(bots, server.players.size() - bots)
	if trace != null:
		for id: int in server.players:
			_store(server.tick_count, id, server.players[id])
			_emit_rest(id, server.players[id].state)


## Chi c'è in partita, a ogni cambiamento: il totale da solo non dice se un umano ha preso il posto di un bot.
func _emit_table(bots: int, humans: int) -> void:
	if table != Vector2i(bots, humans):
		table = Vector2i(bots, humans)
		emit("table", {"bots": bots, "humans": humans})


func _client_tick() -> void:
	var moving := stop_after == 0 or ticks < stop_after
	var cmd := PlayerCmd.new()
	if client.ready and moving:
		cmd = cmd_log.at(client._seq) if cmd_log != null else driver.next(client.state)
	client.tick(cmd)
	if abuse and client.ready:
		for i in 5:
			client.transport.send(0, PackedByteArray([2, 255, 255, 255, 255, 255, 1, 2]), false)
	if client.ready and not was_ready:
		was_ready = true
		emit("joined", {"id": client.id})
	if client.status == GameClient.Status.ENDED:
		emit("ended", {"reason": GameClient.End.keys()[client.end_reason]})
		_finish()
		return
	if client.remote_ids().size() != remotes:
		remotes = client.remote_ids().size()
		emit("remotes", {"n": remotes})
	if client.ready:
		var bots := client.scores.filter(func(v: Protocol.Score) -> bool: return v.bot).size()
		_emit_table(bots, client.scores.size() - bots)
	if trace != null and client.ready:
		var at := client.render_tick()
		for id: int in client.remote_ids():
			var v := client.remote_view(id, at)
			trace.store_float(at)
			trace.store_float(id)
			trace.store_float(v.pos.x)
			trace.store_float(v.pos.y)
			trace.store_float(v.pos.z)
	if trace != null and client.ready and stop_after > 0 and ticks >= stop_after:
		_trace_rest()


## Dopo il rilascio: stato previsto per ogni comando (da 1 s in poi) e passaggi a riposo.
func _trace_rest() -> void:
	if ticks == stop_after:
		emit("released")
	_emit_rest(client.id, client.state)
	var seq := client._seq - 6 # Il server lo ha già elaborato o lo elaborerà subito.
	var s := client.predicted_at(seq)
	if ticks >= stop_after + 66 and s != null:
		emit("state", {"seq": seq, "id": client.id, "pos": [s.pos.x, s.pos.y, s.pos.z], "fuel": s.fuel})


## Segnala quando un giocatore si ferma a terra con carburante pieno, e quando riparte.
func _emit_rest(id: int, s: PlayerState) -> void:
	if s.at_rest() != resting.get(id, false):
		resting[id] = s.at_rest()
		emit("rest", {"id": id, "on": s.at_rest(), "pos": [s.pos.x, s.pos.y, s.pos.z]})


func _store(tick: int, id: int, p: GameServer.Player) -> void:
	var s := p.state
	trace.store_float(tick)
	trace.store_float(id)
	trace.store_float(s.pos.x)
	trace.store_float(s.pos.y)
	trace.store_float(s.pos.z)
	trace.store_float(p.last_seq)
	trace.store_float(s.fuel)


func _finish() -> void:
	var data := {"ticks": ticks, "memory_mb": OS.get_static_memory_usage() / 1048576.0}
	if client != null:
		data.merge({"corr95": corr.percentile(0.95) if corr.values.size() else 0.0, "corr_max": corr.top() if corr.values.size() else 0.0,
				"samples": corr.values.size(), "modes": driver.modes, "pos": var_to_str(client.state.pos)})
		if client.status != GameClient.Status.ENDED:
			client.leave()
	if server != null:
		data.merge({"tick_ms": step_us.mean() / 1000.0, "kicked": server.kicked, "imposed": imposed})
		server.close()
	if relay != null:
		data.merge(relay.report())
	emit("done", data)
	if trace != null:
		trace.close()
	quit(0)
