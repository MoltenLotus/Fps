class_name GameClient
extends RefCounted
## Predizione locale, riconciliazione con il server e interpolazione degli altri giocatori.

enum Status { CONNECTING, PLAYING, ENDED }
enum End { NONE, UNREACHABLE, FULL, VERSION, ABUSE, HOST_CLOSED, LOST, BAD_DATA }

const MAX_PENDING := 180
const MAX_EXTRAPOLATION := 6.0 ## passi

var transport: Transport
var status := Status.CONNECTING
var end_reason := End.NONE
var id := 0
var cfg := GameConfig.new()
var sim: PlayerSim
var state := PlayerState.new()
var previous_pos := Vector3.ZERO ## Posizione al passo precedente, per il disegno.
var ready := false ## Ha ricevuto il primo stato.
var hello_version := Protocol.VERSION

# Correzioni: spostamento della posizione locale imposto dal server a ogni aggiornamento.
var last_correction := 0.0
var visual_offset := Vector3.ZERO
signal corrected(distance: float)
signal snapshot_applied(snap: Protocol.Snapshot)

# Stato della partita, dall'ultimo aggiornamento.
var vitals := Protocol.Vitals.new()
var phase := Protocol.Phase.TRAINING
var time_left := 0 ## Passi.
var scores: Array[Protocol.Score] = [] ## In ordine di classifica, compreso sé stessi.

# Eventi, ognuno una volta sola. I propri colpi escono nel passo stesso, predetti; quelli altrui
# quando la sagoma mostrata arriva all'istante dello sparo; gli altri appena arrivano.
signal fired(shot: Shot)
signal dry_fired
signal remote_fired(shot: Shot)
signal hit_confirmed(hit: Protocol.Hit)
signal damaged(damage: Protocol.Damage)
signal killed(kill: Protocol.Kill)
signal match_changed(change: Protocol.MatchChange)
signal respawned

## Istante del server disegnato nell'ultimo fotogramma: lo scrive chi disegna. NAN = usa render_tick().
var shown := NAN
var replayed := 0 ## Comandi rieseguiti dalle riconciliazioni, per le misure.

var _seq := 0
var _pending: Array[PlayerCmd] = []
var _history := {} ## seq -> PlayerState previsto
var _lags: Array[int] = [] ## Ritardi del proprio tempo comunicati dagli ultimi aggiornamenti.
var _extra: Array[int] = [] ## Sequenze dei passi di recupero non ancora elaborate dal server.
var _last_extra := 0
var _clock := 0
var _clock_offset := 0.0
var _last_snapshot_tick := -1
var _last_heard := 0
var _remotes := {} ## id -> Array di [tick, RemoteView]
var _last_shot := 0 ## Numero dell'ultimo proprio colpo già mostrato.
var _acked := PlayerCmd.new() ## Ultimo comando elaborato dal server.
var _shot_queue: Array[Shot] = [] ## Colpi altrui non ancora mostrati.
var _names := {} ## id -> nome, anche di chi è appena uscito.


func _init(transport_: Transport) -> void:
	transport = transport_


## Un passo: riceve, predice con `cmd` e lo invia.
func tick(cmd: PlayerCmd) -> void:
	if status == Status.ENDED:
		return
	_clock += 1
	for ev: Array in transport.poll():
		_on_event(ev)
		if status == Status.ENDED:
			return
	var silence := _clock - _last_heard
	if status == Status.CONNECTING and silence > GameConfig.ticks(GameConfig.CONNECT_TIMEOUT):
		_end(End.UNREACHABLE)
	elif status == Status.PLAYING and silence > GameConfig.ticks(GameConfig.LOST_TIMEOUT):
		_end(End.LOST)
	if status != Status.PLAYING or not ready:
		return
	cmd.shown = _declared_tick()
	_step(cmd)
	if _lasting_lag() > _extra.size() and _clock - _last_extra >= GameConfig.CATCHUP_EVERY:
		_catch_up(cmd)
	transport.send(0, Protocol.commands(_pending.slice(-GameConfig.CMD_REDUNDANCY)), false)
	visual_offset *= 0.85
	while not _shot_queue.is_empty() and _shot_queue[0].tick <= render_tick():
		remote_fired.emit(_shot_queue.pop_front())


## Istante mostrato, in ottavi di passo.
func _declared_tick() -> int:
	var at := render_tick()
	if absf(shown - at) < 10.0:
		at = shown
	return roundi(at * PlayerCmd.SHOWN_SCALE) & 0xFFFF


## Un passo in più con lo stesso comando, per recuperare il tempo perso in uno scatto. Non
## supera mai il ritardo dichiarato dal server, che comunque non ne eseguirebbe altri.
## Lo spostamento in più si distribuisce sui fotogrammi seguenti, così non si vede.
func _catch_up(cmd: PlayerCmd) -> void:
	var from := previous_pos
	_step(cmd.copy())
	_extra.append(_seq)
	_last_extra = _clock
	visual_offset = (visual_offset + from - previous_pos).limit_length(1.0)


## Ritardo rimasto per tutto l'ultimo mezzo secondo: quello dei comandi solo in viaggio
## sparisce quando arrivano, e recuperarlo allungherebbe la coda del server.
func _lasting_lag() -> int:
	return _lags.min() if _lags.size() == GameConfig.ticks(GameConfig.CATCHUP_AFTER) / GameConfig.SNAPSHOT_EVERY else 0


func _step(cmd: PlayerCmd) -> void:
	_seq += 1
	cmd.seq = _seq
	previous_pos = state.pos
	_pending.append(cmd)
	if _pending.size() > MAX_PENDING:
		_history.erase(_pending.pop_front().seq)
	_predict(cmd)
	# Rieseguendo i comandi non si mostra nulla, tranne dopo una ricomparsa: vedi _reconcile().
	if sim.shot != null and _unseen(sim.shot.number):
		_last_shot = sim.shot.number
		sim.shot.tick = cmd.seq
		fired.emit(sim.shot)
	if sim.dry:
		dry_fired.emit()


## Colpo proprio con un numero non ancora mostrato.
func _unseen(number: int) -> bool:
	return (number - _last_shot - 1 & 0xFFFF) < 0x7FFF


## Colpi fatti partire dal server subito dopo la ricomparsa, quando qui si era ancora morti: i
## comandi sono già elaborati e non si rieseguono, quindi si ricostruiscono dallo stato ricevuto.
func _missed_shots(own: PlayerState) -> Array[Shot]:
	var out: Array[Shot] = []
	var number := _last_shot + 1 & 0xFFFF
	while _unseen(own.shots) and (own.shots - number & 0xFFFF) < 0x7FFF:
		var shot := Shot.new()
		shot.player = id
		shot.weapon = own.weapon
		shot.number = number
		shot.origin = own.eyes(cfg)
		shot.yaw = _acked.yaw_rad()
		shot.pitch = _acked.pitch_rad()
		shot.spread = WeaponSim.spread(own, cfg)
		shot.tick = _acked.seq
		out.append(shot)
		number = number + 1 & 0xFFFF
	return out


func leave() -> void:
	transport.close()
	status = Status.ENDED


func _end(reason: End) -> void:
	end_reason = reason
	status = Status.ENDED
	transport.close()


func _predict(cmd: PlayerCmd) -> void:
	sim.step(state, cmd)
	_history[cmd.seq] = state.copy()


func _on_event(ev: Array) -> void:
	match ev[0]:
		Transport.Ev.CONNECTED:
			transport.send(0, Protocol.hello(hello_version), true)
		Transport.Ev.CLOSED:
			_end(End.HOST_CLOSED if status == Status.PLAYING else End.UNREACHABLE)
		Transport.Ev.DATA:
			var data: PackedByteArray = ev[2]
			if data.is_empty():
				return
			match data[0]:
				Protocol.S2C.WELCOME:
					if status == Status.CONNECTING:
						_on_welcome(data)
				Protocol.S2C.REJECT:
					if data.size() == 2:
						_end({Protocol.Reject.FULL: End.FULL, Protocol.Reject.VERSION: End.VERSION,
								Protocol.Reject.ABUSE: End.ABUSE}.get(data[1], End.HOST_CLOSED))
				Protocol.S2C.SNAPSHOT:
					if status == Status.PLAYING:
						var snap := Protocol.read_snapshot(data)
						if snap != null and snap.tick > _last_snapshot_tick and snap.own.weapon < cfg.weapons.size():
							_on_snapshot(snap)
				Protocol.S2C.EVENTS:
					if status == Status.PLAYING:
						_on_events(Protocol.read_events(data))


func _on_welcome(data: PackedByteArray) -> void:
	var assigned := Protocol.read_welcome(data, cfg)
	if assigned < 0:
		_end(End.BAD_DATA)
		return
	id = assigned
	sim = PlayerSim.new(SimWorld.new(ArenaData.pieces(), cfg), cfg)
	status = Status.PLAYING
	_last_heard = _clock


func _on_snapshot(snap: Protocol.Snapshot) -> void:
	_last_heard = _clock
	var sample := float(snap.tick - _clock)
	if _last_snapshot_tick < 0 or absf(sample - _clock_offset) > 15.0:
		_clock_offset = sample
	else:
		_clock_offset += (sample - _clock_offset) * 0.05
	_last_snapshot_tick = snap.tick
	_lags.append(mini(snap.lag, GameConfig.CMD_LAG_MAX))
	if _lags.size() > GameConfig.ticks(GameConfig.CATCHUP_AFTER) / GameConfig.SNAPSHOT_EVERY:
		_lags.pop_front()
	while not _extra.is_empty() and _extra[0] <= snap.ack:
		_extra.pop_front()
	_reconcile(snap)
	var seen := {}
	for r in snap.remotes:
		seen[r.id] = true
		var track: Array = _remotes.get_or_add(r.id, [])
		track.append([snap.tick, r])
		if track.size() > 30:
			track.pop_front()
	for other: int in _remotes.keys():
		if not seen.has(other):
			_remotes.erase(other)
	vitals = snap.vitals
	phase = snap.phase
	time_left = snap.time_left
	scores = snap.scores
	scores.sort_custom(func(a: Protocol.Score, b: Protocol.Score) -> bool: return a.before(b))
	for v in scores:
		_names[v.id] = v.display_name()
	snapshot_applied.emit(snap)


func _on_events(list: Variant) -> void:
	if list == null:
		return
	for e: Variant in list:
		if e is Shot:
			if e.weapon < cfg.weapons.size():
				_shot_queue.append(e)
		elif e is Protocol.Hit:
			hit_confirmed.emit(e)
		elif e is Protocol.Damage:
			damaged.emit(e)
		elif e is Protocol.Kill:
			killed.emit(e)
		elif e is Protocol.MatchChange:
			match_changed.emit(e)


## "Tu", "Giocatore N" o "Bot N".
func display_name(who: int) -> String:
	return "Tu" if who == id else _names.get(who, "Giocatore")


func _reconcile(snap: Protocol.Snapshot) -> void:
	while not _pending.is_empty() and _pending[0].seq <= snap.ack:
		_acked = _pending.pop_front()
		_history.erase(_acked.seq - 1)
	last_correction = 0.0
	var predicted: PlayerState = _history.get(snap.ack)
	if predicted == null or not predicted.nearly_equals(snap.own):
		var before := state.pos
		var teleported := not ready or state.teleports != snap.own.teleports
		# Morte, ricomparsa e fine partita non sono errori di previsione.
		var imposed := teleported or state.dead != snap.own.dead or state.frozen != snap.own.frozen
		state.assign(snap.own)
		_history[snap.ack] = snap.own.copy()
		# Dopo una ricomparsa i comandi in sospeso, previsti da morti, possono far partire colpi mai
		# mostrati: si mostrano adesso, una volta sola. Il numero dice quali si sono già visti.
		var unseen: Array[Shot] = []
		if teleported and ready:
			unseen = _missed_shots(snap.own)
		for cmd in _pending:
			_predict(cmd)
			if teleported and ready and sim.shot != null and _unseen(sim.shot.number):
				sim.shot.tick = cmd.seq
				unseen.append(sim.shot)
		replayed += _pending.size()
		if imposed:
			_last_shot = state.shots
		if teleported:
			previous_pos = state.pos
			visual_offset = Vector3.ZERO
		else:
			if not imposed:
				last_correction = before.distance_to(state.pos)
			previous_pos += state.pos - before
			visual_offset = (visual_offset + before - state.pos).limit_length(1.0)
		if teleported and ready:
			respawned.emit()
			for shot in unseen:
				fired.emit(shot)
	ready = true
	corrected.emit(last_correction)


## Stato previsto dopo il comando `seq`, se ancora in memoria.
func predicted_at(seq: int) -> PlayerState:
	return _history.get(seq)


# --- Giocatori remoti ---

func remote_ids() -> Array:
	return _remotes.keys()


## Istante del server (in passi) mostrato adesso, con il ritardo voluto.
func render_tick(fraction := 0.0) -> float:
	return _clock + fraction + _clock_offset - GameConfig.INTERP_DELAY * GameConfig.TICK_RATE


## Vista interpolata di un giocatore remoto all'istante del server `at`.
func remote_view(other: int, at: float) -> Protocol.RemoteView:
	var track: Array = _remotes.get(other, [])
	if track.is_empty():
		return null
	var a: Array = track[0]
	var b: Array = track[0]
	for t: Array in track:
		b = t
		if t[0] >= at:
			break
		a = t
	var ra: Protocol.RemoteView = a[1]
	var rb: Protocol.RemoteView = b[1]
	var v := Protocol.RemoteView.new()
	var near := rb if a[0] == b[0] or at >= (a[0] + b[0]) * 0.5 else ra
	v.id = other
	v.mode = near.mode
	v.climb = near.climb
	v.crouched = near.crouched
	v.jet_on = near.jet_on
	v.wall_side = near.wall_side
	v.teleports = near.teleports
	v.weapon = near.weapon
	v.dead = near.dead
	v.protected = near.protected
	v.aiming = near.aiming
	v.reloading = near.reloading
	v.switching = near.switching
	if a[0] == b[0] or ra.teleports != rb.teleports:
		# Oltre l'ultimo dato: breve estrapolazione, poi fermo.
		var over := clampf(at - b[0], 0.0, MAX_EXTRAPOLATION) if a[0] == b[0] else 0.0
		v.pos = near.pos + near.vel * over * GameConfig.DT
		v.vel = near.vel
		v.yaw = near.yaw
		v.pitch = near.pitch
		return v
	var w := clampf((at - a[0]) / float(b[0] - a[0]), 0.0, 1.0)
	v.pos = ra.pos.lerp(rb.pos, w)
	v.vel = ra.vel.lerp(rb.vel, w)
	v.yaw = lerp_angle(ra.yaw, rb.yaw, w)
	v.pitch = lerpf(ra.pitch, rb.pitch, w)
	return v


# --- Traiettorie, per gli effetti ---

enum Impact { NONE, WALL, PLAYER }


## Dove finisce ogni pallino di un colpo su ciò che si vede adesso: Array di {to, kind, normal, id}.
## Solo disegno: per i propri colpi è una previsione, i danni li decide il server.
func trace(shot: Shot, at := render_tick()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var bodies := [] ## [id, piedi, basso]
	for other: int in _remotes:
		var v := remote_view(other, at)
		if other != shot.player and not v.dead and not v.protected:
			bodies.append([other, v.pos, v.low()])
	if shot.player != id and not state.dead:
		bodies.append([id, state.pos, state.low()])
	for k in cfg.weapons[shot.weapon].pellets:
		var dir := shot.direction(k)
		var end := shot.origin + dir * WeaponDef.RANGE
		var o := {"to": end, "kind": Impact.NONE, "normal": -dir, "id": 0}
		var wall := sim.world.ray(shot.origin, end)
		if not wall.is_empty():
			o.to = wall.position
			o.normal = wall.normal
			# I confini sono invisibili: fermano il colpo senza lasciare segni.
			if PhysicsServer3D.body_get_collision_layer(wall.rid) == SimWorld.LAYER_SOLID:
				o.kind = Impact.WALL
		# Dei colpi altrui si sa già quali pallini hanno ferito qualcuno.
		if shot.player == id or shot.hits & 1 << k:
			var best := shot.origin.distance_to(o.to)
			for b: Array in bodies:
				var h := HitZones.hit(shot.origin, dir, b[1], b[2], cfg)
				if h.x < best:
					best = h.x
					o = {"to": shot.origin + dir * best, "kind": Impact.PLAYER, "normal": -dir, "id": b[0]}
		out.append(o)
	return out
