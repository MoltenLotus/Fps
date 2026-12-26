class_name GameServer
extends RefCounted
## Server autorevole: riceve comandi, decide lo stato, manda aggiornamenti.
## Il tempo avanza solo con tick(), così le prove possono accelerarlo.
## Partecipanti = umani collegati + bot, che vivono solo qui.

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
	# Vita.
	var hp := 0
	var hurt_ago := 0 ## Passi dall'ultimo danno.
	var regen := 0.0 ## Frazione di punto non ancora restituita.
	var protection := 0
	var respawn_in := 0
	# Colpi.
	var last_shown := 0.0 ## Ultimo istante mostrato dichiarato, già nei limiti.
	var track: Array[Combat.Pose] = []
	# Partita.
	var score := Protocol.Score.new()
	var outbox := PackedByteArray() ## Eventi da spedire con il prossimo aggiornamento.
	var outbox_count := 0
	# Solo bot.
	var brain: BotBrain
	var view: BotView

	func is_bot() -> bool:
		return brain != null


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

var bot_count := 0 ## Bot richiesti; quelli presenti lasciano il posto agli umani.
var bot_difficulty := BotBrain.Difficulty.NORMAL
var bot_seed := 1
## Callable(difficoltà, seme) -> BotBrain. Le prove possono sostituirla.
var brain_factory := BotBrain.create

var phase := Protocol.Phase.TRAINING
var time_left := 0 ## Passi alla fine della partita o della classifica finale.
var combat: Combat

var _routes: ArenaRoutes
var _shots: Array = [] ## Colpi del passo in corso: [Shot, istante mostrato].
var _teleports := {} ## id -> ultimo contatore: chi riusa un identificativo non si confonde.
var _bots_made := 0
var _transports: Array[Transport] = []
var _conns := {} ## [transport, conn] -> Conn


func _init(transports: Array[Transport], bots := 0, difficulty := BotBrain.Difficulty.NORMAL, seed_ := 1) -> void:
	_transports = transports
	bot_count = clampi(bots, 0, GameConfig.MAX_PLAYERS - 1)
	bot_difficulty = difficulty
	bot_seed = seed_
	world = SimWorld.new(ArenaData.pieces(), cfg)
	sim = PlayerSim.new(world, cfg)
	combat = Combat.new(world, cfg)


func tick() -> void:
	tick_count += 1
	_update_lives()
	for t in _transports:
		for ev: Array in t.poll():
			_on_event(t, ev)
	_check_connections()
	_fit_bots(_humans())
	_think()
	for id: int in players:
		if not players[id].is_bot():
			_advance(players[id])
	_resolve_shots()
	_update_match()
	if tick_count % GameConfig.SNAPSHOT_EVERY == 0:
		_send_snapshots()


## Percorsi dei bot nel mondo in uso: si calcolano una volta sola, e solo se qualcuno li chiede.
func routes() -> ArenaRoutes:
	if _routes == null:
		_routes = ArenaRoutes.new(world)
	return _routes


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
		_remove(c.player)
	_conns.erase(key)


func _on_data(c: Conn, data: PackedByteArray) -> void:
	c.packets += 1
	if c.player == null:
		var version := Protocol.read_hello(data)
		if version < 0:
			c.invalid += 1
		elif version != Protocol.VERSION:
			_refuse(c, Protocol.Reject.VERSION)
		elif _humans() >= GameConfig.MAX_PLAYERS:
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
	_fit_bots(_humans() + 1) # A partita piena un bot cede subito il posto.
	var p := Player.new()
	p.transport = c.transport
	p.conn = c.conn
	c.player = p
	_add(p)
	c.transport.send(c.conn, Protocol.welcome(p.id, cfg), true)


# --- Partecipanti ---

## Gli umani prendono gli identificativi più bassi liberi, i bot i più alti.
func _add(p: Player) -> void:
	var ids := range(1, GameConfig.MAX_PLAYERS + 1)
	if p.is_bot():
		ids.reverse()
	p.id = ids.filter(func(id: int) -> bool: return not players.has(id))[0]
	p.state.id = p.id
	p.state.teleports = _teleports.get(p.id, 0)
	p.score.id = p.id
	p.score.bot = p.is_bot()
	p.score.number = 1
	while players.values().any(func(o: Player) -> bool: return o.is_bot() == p.is_bot() and o.score.number == p.score.number):
		p.score.number += 1
	players[p.id] = p
	_respawn(p)
	p.state.frozen = phase == Protocol.Phase.OVER


func _remove(p: Player) -> void:
	_teleports[p.id] = p.state.teleports
	players.erase(p.id)


func _humans() -> int:
	var n := 0
	for id: int in players:
		n += int(not players[id].is_bot())
	return n


## Adegua i bot ai posti lasciati da `humans` umani.
func _fit_bots(humans: int) -> void:
	var want := mini(bot_count, GameConfig.MAX_PLAYERS - humans)
	var bots: Array = players.values().filter(func(p: Player) -> bool: return p.is_bot())
	# In fondo chi esce per primo: meno uccisioni, poi identificativo più alto.
	bots.sort_custom(func(a: Player, b: Player) -> bool:
		return a.score.kills > b.score.kills or (a.score.kills == b.score.kills and a.id < b.id))
	while bots.size() > maxi(want, 0):
		_remove(bots.pop_back())
	for i in want - bots.size():
		var p := Player.new()
		p.brain = brain_factory.call(bot_difficulty, Shot.mix(bot_seed + _bots_made))
		_bots_made += 1
		p.started = true
		_add(p)
		p.view = BotView.new(self, p.id)


## Tra i punti senza nemici vivi entro la distanza minima preferisce quelli non visti, poi il più
## lontano dal nemico più vicino. Se nessuno è libero, il più lontano.
func _pick_spawn(who: Player) -> Vector3:
	var enemies: Array = players.values().filter(func(p: Player) -> bool: return p != who and not p.state.dead)
	var best := ArenaData.SPAWNS[0]
	var best_rank := -1.0
	for at in ArenaData.SPAWNS:
		var d := 1000.0
		for p: Player in enemies:
			d = minf(d, at.distance_to(p.state.pos))
		var rank := d
		if d >= cfg.spawn_enemy_distance:
			rank += 1000.0 if enemies.any(_sees.bind(at)) else 3000.0
		if rank > best_rank:
			best_rank = rank
			best = at
	return best


## Linea libera dagli occhi di `p` alla testa o al busto di chi stesse in piedi in `at`.
func _sees(p: Player, at: Vector3) -> bool:
	var eyes := p.state.eyes(cfg)
	return world.ray(eyes, at + HitZones.head(false, cfg), SimWorld.LAYER_SOLID).is_empty() \
			or world.ray(eyes, at + HitZones.chest(false, cfg), SimWorld.LAYER_SOLID).is_empty()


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
	var locked := p.state.fire_lock
	_simulate(p, p.last_cmd.released())
	p.state.prev_buttons = held
	p.state.fire_lock = locked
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
	var shown := _shown_at(p, cmd)
	sim.step(p.state, cmd)
	if sim.shot != null:
		p.protection = 0
		sim.shot.tick = tick_count
		_shots.append([sim.shot, shown])
	if p.state.pos.y < cfg.kill_height:
		_die(p, null)
		_respawn(p)


## Istante mostrato dichiarato dal comando, riportato nei limiti: mai futuro, mai più vecchio di
## REWIND_MAX, mai prima di uno già dichiarato. I bot vedono il presente.
func _shown_at(p: Player, cmd: PlayerCmd) -> float:
	if p.is_bot():
		return tick_count
	var age := tick_count * PlayerCmd.SHOWN_SCALE - cmd.shown & 0xFFFF
	if age >= 0x8000:
		age = 0
	var at := tick_count - minf(age / float(PlayerCmd.SHOWN_SCALE), GameConfig.REWIND_MAX * GameConfig.TICK_RATE)
	p.last_shown = maxf(p.last_shown, at)
	return p.last_shown


## Tutti i bot decidono sulla stessa situazione, poi si muovono.
func _think() -> void:
	var cmds := {}
	for id: int in players:
		var p: Player = players[id]
		if p.is_bot():
			p.view.refresh(tick_count, p.state, p.hp)
			cmds[p] = p.brain.think(p.view)
	for p: Player in cmds:
		p.last_seq += 1
		p.last_cmd = cmds[p]
		p.last_cmd.seq = p.last_seq
		p.lag += 1
		_simulate(p, p.last_cmd)


# --- Colpi, vita e morte ---

## Colpi e danni del passo valgono tutti insieme: due giocatori possono uccidersi a vicenda.
func _resolve_shots() -> void:
	if _shots.is_empty():
		return
	var harm := {} ## vittima -> Array di [Shot, Protocol.Hit]
	for entry: Array in _shots:
		var shot: Shot = entry[0]
		for hit in combat.resolve(shot, entry[1], players, tick_count):
			harm.get_or_add(hit.victim, []).append([shot, hit])
		_tell_all(Protocol.shot_event(shot), shot.player)
		for id: int in players:
			if players[id].is_bot() and id != shot.player:
				players[id].view._on_shot(shot)
	_shots.clear()
	for id: int in harm:
		_hurt(players[id], harm[id])


func _hurt(p: Player, hits: Array) -> void:
	var by := {} ## attaccante -> danno del passo
	for h: Array in hits:
		by[h[0].player] = by.get(h[0].player, 0) + h[1].damage
		p.hp -= h[1].damage
	p.hp = maxi(p.hp, 0)
	p.hurt_ago = 0
	p.regen = 0.0
	var killer := 0
	if p.hp == 0:
		for id: int in by:
			if killer == 0 or by[id] > by[killer] or (by[id] == by[killer] and id < killer):
				killer = id
	var last: Protocol.Hit = null
	for h: Array in hits:
		if h[0].player == killer:
			last = h[1]
	for h: Array in hits:
		var shot: Shot = h[0]
		var hit: Protocol.Hit = h[1]
		hit.kill = hit == last
		_tell(players[shot.player], Protocol.hit_event(hit))
		var d := Protocol.Damage.new()
		d.tick = tick_count
		d.attacker = shot.player
		d.weapon = shot.weapon
		d.amount = hit.damage
		d.head = hit.head
		d.from = shot.origin
		_tell(p, Protocol.damage_event(d))
		if p.is_bot():
			p.view._on_damage(shot.origin, hit.damage)
	if last != null:
		_die(p, players[killer], last)


## `by` null: caduto fuori dal mondo.
func _die(p: Player, by: Player, hit: Protocol.Hit = null) -> void:
	p.score.deaths += 1
	p.hp = 0
	p.respawn_in = GameConfig.ticks(cfg.respawn_time)
	p.state.dead = true
	p.state.vel = Vector3.ZERO
	p.state.jet_on = false
	p.state.reload = 0
	var k := Protocol.Kill.new()
	k.tick = tick_count
	k.victim = p.id
	if by != null:
		by.score.kills += 1
		k.killer = by.id
		k.weapon = hit.weapon
		k.head = hit.head
	_tell_all(Protocol.kill_event(k))


func _respawn(p: Player) -> void:
	p.state.respawn(_pick_spawn(p))
	p.hp = cfg.max_hp
	p.regen = 0.0
	p.respawn_in = 0
	p.protection = GameConfig.ticks(cfg.spawn_protection)
	if p.view != null:
		p.view._on_respawn()


func _update_lives() -> void:
	if phase == Protocol.Phase.OVER:
		return
	for id: int in players:
		var p: Player = players[id]
		if p.state.dead:
			p.respawn_in -= 1
			if p.respawn_in <= 0:
				_respawn(p)
			continue
		p.protection = maxi(p.protection - 1, 0)
		p.hurt_ago += 1
		if p.hp < cfg.max_hp and p.hurt_ago > GameConfig.ticks(cfg.regen_delay):
			p.regen += cfg.regen_rate * GameConfig.DT + 1e-9
			p.hp = mini(p.hp + int(p.regen), cfg.max_hp)
			p.regen -= int(p.regen)


# --- Partita ---

func _update_match() -> void:
	if players.size() < 2:
		if phase != Protocol.Phase.TRAINING:
			_set_phase(Protocol.Phase.TRAINING, 0)
			for id: int in players:
				players[id].state.frozen = false
		return
	if phase == Protocol.Phase.TRAINING:
		_start_match()
		return
	time_left -= 1
	if phase == Protocol.Phase.OVER:
		if time_left <= 0:
			_start_match()
	elif time_left <= 0 or players.values().any(func(p: Player) -> bool: return p.score.kills >= cfg.kills_to_win):
		_end_match()


## Punteggi a zero e tutti ricompaiono.
func _start_match() -> void:
	for id: int in players:
		var p: Player = players[id]
		p.score.kills = 0
		p.score.deaths = 0
		p.state.dead = true # Non conta ancora nella scelta dei punti altrui.
	for id: int in players:
		_respawn(players[id])
	_set_phase(Protocol.Phase.PLAYING, GameConfig.ticks(cfg.match_time))


func _end_match() -> void:
	var table: Array = players.values().map(func(p: Player) -> Protocol.Score: return p.score)
	table.sort_custom(func(a: Protocol.Score, b: Protocol.Score) -> bool: return a.before(b))
	var winners: Array[int] = []
	for v: Protocol.Score in table:
		if v.ties(table[0]):
			winners.append(v.id)
	for id: int in players:
		players[id].state.frozen = true
		players[id].state.vel = Vector3.ZERO
		players[id].state.jet_on = false
	_set_phase(Protocol.Phase.OVER, GameConfig.ticks(cfg.over_time), winners)


func _set_phase(phase_: Protocol.Phase, ticks: int, winners: Array[int] = []) -> void:
	phase = phase_
	time_left = ticks
	var m := Protocol.MatchChange.new()
	m.tick = tick_count
	m.phase = phase
	m.winners = winners
	_tell_all(Protocol.match_event(m))


# --- Invio ---

func _tell(p: Player, event: PackedByteArray) -> void:
	if p.is_bot() or p.outbox_count >= 255:
		return
	p.outbox.append_array(event)
	p.outbox_count += 1


func _tell_all(event: PackedByteArray, except := 0) -> void:
	for id: int in players:
		if id != except:
			_tell(players[id], event)


func _send_snapshots() -> void:
	var views := {}
	var scores := PackedByteArray()
	for id: int in players:
		var p: Player = players[id]
		combat.record(p, tick_count)
		views[id] = Protocol.remote(id, p.state, p.last_cmd, p.protection > 0)
		scores.append_array(Protocol.score(p.score))
	for id: int in players:
		var p: Player = players[id]
		if p.is_bot():
			continue
		if p.outbox_count > 0:
			p.transport.send(p.conn, Protocol.events(tick_count, p.outbox_count, p.outbox), true)
			p.outbox = PackedByteArray()
			p.outbox_count = 0
		var vitals := Protocol.Vitals.new()
		vitals.hp = p.hp
		vitals.protection = p.protection
		vitals.respawn_in = p.respawn_in if p.state.dead else 0
		var b := Protocol.snapshot_head(tick_count, p.last_seq if p.started else 0, p.state, players.size() - 1,
				p.lag, vitals, phase, time_left, players.size())
		for other: int in views:
			if other != id:
				b.append_array(views[other])
		b.append_array(scores)
		p.transport.send(p.conn, b, false)
