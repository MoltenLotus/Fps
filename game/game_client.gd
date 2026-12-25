class_name GameClient
extends RefCounted
## Predizione locale, riconciliazione con il server e interpolazione degli altri giocatori.

enum Status { CONNECTING, PLAYING, ENDED }
enum End { NONE, UNREACHABLE, FULL, VERSION, ABUSE, HOST_CLOSED, LOST }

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
	_step(cmd)
	if _lasting_lag() > _extra.size() and _clock - _last_extra >= GameConfig.CATCHUP_EVERY:
		_catch_up(cmd)
	transport.send(0, Protocol.commands(_pending.slice(-GameConfig.CMD_REDUNDANCY)), false)
	visual_offset *= 0.85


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
						if snap != null and snap.tick > _last_snapshot_tick:
							_on_snapshot(snap)


func _on_welcome(data: PackedByteArray) -> void:
	var assigned := Protocol.read_welcome(data, cfg)
	if assigned < 0:
		_end(End.VERSION)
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
	snapshot_applied.emit(snap)


func _reconcile(snap: Protocol.Snapshot) -> void:
	while not _pending.is_empty() and _pending[0].seq <= snap.ack:
		_history.erase(_pending.pop_front().seq - 1)
	last_correction = 0.0
	var predicted: PlayerState = _history.get(snap.ack)
	if predicted == null or not predicted.nearly_equals(snap.own):
		var before := state.pos
		var teleported := not ready or state.teleports != snap.own.teleports
		state.assign(snap.own)
		_history[snap.ack] = snap.own.copy()
		for cmd in _pending:
			_predict(cmd)
		if teleported:
			previous_pos = state.pos
			visual_offset = Vector3.ZERO
		else:
			last_correction = before.distance_to(state.pos)
			previous_pos += state.pos - before
			visual_offset = (visual_offset + before - state.pos).limit_length(1.0)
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
	v.crouched = near.crouched
	v.jet_on = near.jet_on
	v.wall_side = near.wall_side
	v.teleports = near.teleports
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
