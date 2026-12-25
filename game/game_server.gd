class_name GameServer
extends RefCounted
## Server autorevole: riceve comandi, decide lo stato, manda aggiornamenti.
## Il tempo avanza solo con tick(), così le prove possono accelerarlo.

const MAX_SEQ_JUMP := 1200
const MAX_STEPS_PER_TICK := 4


class Player:
	var id := 0
	var transport: Transport
	var conn := 0
	var state := PlayerState.new()
	var queue := {} ## seq -> PlayerCmd
	var last_seq := 0
	var last_cmd := PlayerCmd.new()
	var started := false
	var lag := 0 ## Passi del server non ancora vissuti dal giocatore, dal primo comando.
	var stale := 0 ## Passi imposti i cui comandi, se arrivano in ritardo, vanno scartati.
	var last_imposed := 0
	var steps_done := 0
	var imposed_total := 0 ## Passi eseguiti dal server senza un comando.


class Conn:
	var transport: Transport
	var conn := 0
	var player: Player
	var opened := 0
	var last_packet := 0
	var packets := 0
	var invalid := 0
	var bad_windows := 0
	var closing := false


var cfg := GameConfig.new()
var world: SimWorld
var sim: PlayerSim
var tick_count := 0
var players := {} ## id -> Player
var kicked := 0

var _transports: Array[Transport] = []
var _conns := {} ## [transport, conn] -> Conn


func _init(transports: Array[Transport]) -> void:
	_transports = transports
	world = SimWorld.new(ArenaData.pieces(), cfg)
	sim = PlayerSim.new(world, cfg)


func tick() -> void:
	tick_count += 1
	for t in _transports:
		for ev: Array in t.poll():
			_on_event(t, ev)
	_check_connections()
	for id: int in players:
		_advance(players[id])
	if tick_count % GameConfig.SNAPSHOT_EVERY == 0:
		_send_snapshots()


func close() -> void:
	for t in _transports:
		t.close()
	_conns.clear()
	players.clear()


# --- Connessioni ---

func _on_event(t: Transport, ev: Array) -> void:
	var key := [t, ev[1]]
	match ev[0]:
		Transport.Ev.CONNECTED:
			var c := Conn.new()
			c.transport = t
			c.conn = ev[1]
			c.opened = tick_count
			c.last_packet = tick_count
			_conns[key] = c
		Transport.Ev.DATA:
			if _conns.has(key) and not _conns[key].closing:
				_on_data(_conns[key], ev[2])
		Transport.Ev.CLOSED:
			if _conns.has(key):
				_forget(key)


func _forget(key: Array) -> void:
	var c: Conn = _conns[key]
	if c.player != null:
		players.erase(c.player.id)
	_conns.erase(key)


func _on_data(c: Conn, data: PackedByteArray) -> void:
	c.packets += 1
	if c.player == null:
		var version := Protocol.read_hello(data)
		if version < 0:
			c.invalid += 1
		elif version != Protocol.VERSION:
			_refuse(c, Protocol.Reject.VERSION)
		elif players.size() >= GameConfig.MAX_PLAYERS:
			_refuse(c, Protocol.Reject.FULL)
		else:
			c.last_packet = tick_count
			_join(c)
		return
	var p := c.player
	var cmds: Variant = Protocol.read_commands(data, p.last_seq)
	if cmds == null:
		c.invalid += 1
		return
	c.last_packet = tick_count
	for cmd: PlayerCmd in cmds:
		if p.started and cmd.seq > p.last_seq + MAX_SEQ_JUMP:
			c.invalid += 1
			return
		if not p.queue.has(cmd.seq):
			p.queue[cmd.seq] = cmd


func _refuse(c: Conn, reason: Protocol.Reject) -> void:
	c.transport.send(c.conn, Protocol.reject(reason), true)
	c.closing = true
	c.transport.drop(c.conn)


func _join(c: Conn) -> void:
	var p := Player.new()
	p.id = 1
	while players.has(p.id):
		p.id += 1
	p.transport = c.transport
	p.conn = c.conn
	p.state.respawn(_pick_spawn())
	players[p.id] = p
	c.player = p
	c.transport.send(c.conn, Protocol.welcome(p.id, cfg), true)


func _pick_spawn() -> Vector3:
	var best := ArenaData.SPAWNS[0]
	var best_d := -1.0
	for at in ArenaData.SPAWNS:
		var d := 1000.0
		for id: int in players:
			d = minf(d, at.distance_to(players[id].state.pos))
		if d > best_d:
			best_d = d
			best = at
	return best


func _check_connections() -> void:
	var window_end := tick_count % GameConfig.ticks(GameConfig.FLOOD_WINDOW) == 0
	for key: Array in _conns.keys():
		var c: Conn = _conns[key]
		var limit := GameConfig.LOST_TIMEOUT if c.player != null else GameConfig.HANDSHAKE_TIMEOUT
		if c.closing or tick_count - c.last_packet > GameConfig.ticks(limit):
			c.transport.drop(c.conn)
			_forget(key)
			continue
		if window_end:
			var bad := c.packets > GameConfig.FLOOD_PACKETS_PER_WINDOW or c.invalid > GameConfig.FLOOD_INVALID_PER_WINDOW
			c.bad_windows = c.bad_windows + 1 if bad else 0
			c.packets = 0
			c.invalid = 0
			if c.bad_windows >= GameConfig.FLOOD_WINDOWS_TO_KICK:
				kicked += 1
				_refuse(c, Protocol.Reject.ABUSE)
				_forget(key)


# --- Simulazione ---

## Un comando = un passo. `lag` cresce di uno a ogni passo del server e cala a ogni passo
## eseguito: chi invia di più non va più veloce, chi invia di meno non rallenta il proprio
## tempo, perché oltre CMD_LAG_MAX i passi mancanti li esegue il server.
func _advance(p: Player) -> void:
	if not p.started:
		if p.queue.size() < GameConfig.CMD_BUFFER:
			return
		p.started = true
		p.last_seq = p.queue.keys().min() - 1
	p.lag += 1
	_discard_late(p)
	var steps := 0
	while p.lag > 0 and steps < MAX_STEPS_PER_TICK and not p.queue.is_empty() \
			and (steps == 0 or p.queue.size() > GameConfig.CMD_BUFFER):
		_simulate(p, _take_command(p))
		steps += 1
	while p.lag > GameConfig.CMD_LAG_MAX:
		_impose(p)


## Dopo i passi imposti, i comandi in più rispetto al ritardo ancora recuperabile sono
## quelli di quei passi. Senza passi imposti si taglia solo una coda fuori misura.
func _discard_late(p: Player) -> void:
	if tick_count - p.last_imposed > GameConfig.CMD_LAG_MAX:
		p.stale = 0
	var excess := mini(p.stale, p.queue.size() - p.lag)
	if excess > 0:
		p.stale -= excess
	elif p.queue.size() > GameConfig.CMD_BUFFER_MAX + p.lag:
		excess = p.queue.size() - p.lag - GameConfig.CMD_BUFFER
	else:
		return
	var keys := p.queue.keys()
	keys.sort()
	for k: int in keys.slice(0, excess):
		p.queue.erase(k)
		p.last_seq = k


## Un passo con comandi rilasciati. I tasti già premuti restano tali: al ritorno del
## giocatore un tasto tenuto non deve valere come nuova pressione.
func _impose(p: Player) -> void:
	var held := p.state.prev_buttons
	_simulate(p, p.last_cmd.released())
	p.state.prev_buttons = held
	p.imposed_total += 1
	p.stale += 1
	p.last_imposed = tick_count


func _take_command(p: Player) -> PlayerCmd:
	var next := p.last_seq + 1
	if not p.queue.has(next):
		var first: int = p.queue.keys().min()
		if first - next < GameConfig.CMD_REDUNDANCY and p.last_cmd.seq > 0:
			# Buco breve oltre la ridondanza: si ripete l'ultimo comando.
			var filler := p.last_cmd.copy()
			filler.seq = next
			p.last_seq = next
			return filler
		next = first
	var cmd: PlayerCmd = p.queue[next]
	p.queue.erase(next)
	p.last_seq = next
	p.last_cmd = cmd
	return cmd


func _simulate(p: Player, cmd: PlayerCmd) -> void:
	p.lag -= 1
	p.steps_done += 1
	sim.step(p.state, cmd)
	if p.state.pos.y < cfg.kill_height:
		p.state.respawn(_pick_spawn())


func _send_snapshots() -> void:
	var views := {}
	for id: int in players:
		views[id] = Protocol.remote(id, players[id].state, players[id].last_cmd)
	for id: int in players:
		var p: Player = players[id]
		var b := Protocol.snapshot_head(tick_count, p.last_seq if p.started else 0, p.state, players.size() - 1, p.lag)
		for other: int in views:
			if other != id:
				b.append_array(views[other])
		p.transport.send(p.conn, b, false)
