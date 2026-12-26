class_name Protocol
extends RefCounted
## Messaggi binari a lunghezza verificata. Nessuna deserializzazione di oggetti.

const MAGIC := 0x50465053
const VERSION := 7 ## Da aumentare a ogni modifica incompatibile.

enum C2S { HELLO = 1, COMMANDS = 2 }
enum S2C { WELCOME = 1, REJECT = 2, SNAPSHOT = 3, EVENTS = 4 }
enum Reject { FULL = 1, VERSION = 2, ABUSE = 3 }

enum Phase { TRAINING, PLAYING, OVER }
enum Event { SHOT = 1, HIT = 2, DAMAGE = 3, KILL = 4, MATCH = 5 }

const REMOTE_BYTES := 19
const SCORE_BYTES := 4
const SNAPSHOT_HEAD := 18 + PlayerState.BYTES
const EVENTS_HEAD := 6


## Vista di un giocatore remoto, quantizzata.
class RemoteView:
	var id := 0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var mode := 0
	var climb := PlayerState.Climb.NONE ## Con `mode` in volo.
	var crouched := false
	var jet_on := false
	var wall_side := 0 ## -1 muro a sinistra, 1 a destra
	var teleports := 0
	var weapon := 0
	var dead := false
	var protected := false ## Appena ricomparso: non subisce danni.
	var aiming := false
	var reloading := false
	var switching := false

	func low() -> bool:
		return crouched or mode == PlayerState.Mode.SLIDE


## Parte dello stato proprio che il client non predice.
class Vitals:
	var hp := 0
	var protection := 0 ## Passi di protezione rimasti.
	var respawn_in := 0 ## Passi alla ricomparsa, da morti.


## Riga di classifica.
class Score:
	var id := 0
	var bot := false
	var number := 0 ## "Giocatore N" o "Bot N".
	var kills := 0
	var deaths := 0

	func display_name() -> String:
		return ("Bot %d" if bot else "Giocatore %d") % number

	## Vero se viene prima di `o`; a pari merito solo per avere un ordine stabile.
	func before(o: Score) -> bool:
		return id < o.id if ties(o) else kills > o.kills or (kills == o.kills and deaths < o.deaths)

	func ties(o: Score) -> bool:
		return kills == o.kills and deaths == o.deaths


## Conferma di un proprio colpo a segno (una per vittima).
class Hit:
	var tick := 0
	var victim := 0
	var weapon := 0
	var number := 0 ## Shot.number del colpo.
	var damage := 0
	var head := false
	var kill := false


## Danno subito.
class Damage:
	var tick := 0
	var attacker := 0
	var weapon := 0
	var amount := 0
	var head := false
	var from := Vector3.ZERO ## Occhi di chi ha sparato.


class Kill:
	var tick := 0
	var killer := 0 ## 0 = caduto fuori dal mondo.
	var victim := 0
	var weapon := 0
	var head := false


## Cambio di fase della partita.
class MatchChange:
	var tick := 0
	var phase := Phase.TRAINING
	var winners: Array[int] = [] ## Solo a fine partita; più d'uno a pari merito.


class Snapshot:
	var tick := 0
	var ack := 0
	var lag := 0 ## Passi di cui il giocatore è indietro rispetto al server.
	var own: PlayerState
	var vitals := Vitals.new()
	var phase := Phase.TRAINING
	var time_left := 0 ## Passi.
	var scores: Array[Score] = []
	var remotes: Array[RemoteView] = []


static func hello(version := VERSION) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(7)
	b.encode_u8(0, C2S.HELLO)
	b.encode_u32(1, MAGIC)
	b.encode_u16(5, version)
	return b


## Versione dichiarata, oppure -1 se il messaggio non è valido.
static func read_hello(b: PackedByteArray) -> int:
	if b.size() != 7 or b.decode_u8(0) != C2S.HELLO or b.decode_u32(1) != MAGIC:
		return -1
	return b.decode_u16(5)


## `cmds` in ordine di sequenza e consecutivi; il primo porta il numero di base.
static func commands(cmds: Array[PlayerCmd]) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(6 + cmds.size() * PlayerCmd.BYTES)
	b.encode_u8(0, C2S.COMMANDS)
	b.encode_u32(1, cmds[0].seq)
	b.encode_u8(5, cmds.size())
	for i in cmds.size():
		cmds[i].write(b, 6 + i * PlayerCmd.BYTES)
	return b


## Null se il messaggio non è valido, altrimenti i comandi con sequenza oltre `newer_than`.
static func read_commands(b: PackedByteArray, newer_than := 0) -> Variant:
	if b.size() < 6 or b.decode_u8(0) != C2S.COMMANDS:
		return null
	var count := b.decode_u8(5)
	if count < 1 or count > GameConfig.CMD_REDUNDANCY or b.size() != 6 + count * PlayerCmd.BYTES:
		return null
	var base := b.decode_u32(1)
	if base < 1 or base > 0x7FFFFFFF:
		return null
	var out: Array[PlayerCmd] = []
	for i in count:
		if base + i > newer_than:
			var c := PlayerCmd.read(b, 6 + i * PlayerCmd.BYTES)
			c.seq = base + i
			out.append(c)
	return out


static func welcome(id: int, config: GameConfig) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(2)
	b.encode_u8(0, S2C.WELCOME)
	b.encode_u8(1, id)
	b.append_array(config.to_floats().to_byte_array())
	b.append_array(WeaponDef.write_all(config.weapons))
	return b


## Identificativo assegnato, oppure -1; applica valori di gioco e armi del server a `config`.
static func read_welcome(b: PackedByteArray, config: GameConfig) -> int:
	var end := 2 + GameConfig.SYNCED.size() * 4
	if b.size() <= end or b.decode_u8(0) != S2C.WELCOME:
		return -1
	var weapons := WeaponDef.read_all(b.slice(end))
	if weapons.is_empty() or not config.apply_floats(b.slice(2, end).to_float32_array()):
		return -1
	config.weapons = weapons
	return b.decode_u8(1)


static func reject(reason: Reject) -> PackedByteArray:
	return PackedByteArray([S2C.REJECT, reason])


## Seguono `remote_count` viste e `score_count` righe di classifica.
static func snapshot_head(tick: int, ack: int, own: PlayerState, remote_count: int, lag := 0,
		vitals := Vitals.new(), phase := Phase.TRAINING, time_left := 0, score_count := 0) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(SNAPSHOT_HEAD)
	b.encode_u8(0, S2C.SNAPSHOT)
	b.encode_u32(1, tick)
	b.encode_u32(5, ack)
	b.encode_u8(9, remote_count)
	own.write(b, 10)
	var at := 10 + PlayerState.BYTES
	b.encode_u8(at, clampi(lag, 0, 255))
	b.encode_u8(at + 1, clampi(vitals.hp, 0, 255))
	b.encode_u8(at + 2, clampi(vitals.protection, 0, 255))
	b.encode_u8(at + 3, clampi(vitals.respawn_in, 0, 255))
	b.encode_u8(at + 4, phase)
	b.encode_u16(at + 5, clampi(time_left, 0, 65535))
	b.encode_u8(at + 7, score_count)
	return b


static func score(v: Score) -> PackedByteArray:
	return PackedByteArray([v.id, int(v.bot) << 7 | v.number & 127, mini(v.kills, 255), mini(v.deaths, 255)])


static func remote(id: int, s: PlayerState, cmd: PlayerCmd, protected := false) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(REMOTE_BYTES)
	b.encode_u8(0, id)
	var side := 0
	if s.mode == PlayerState.Mode.WALL:
		# Muro a destra se la sua normale punta a sinistra rispetto alla direzione di corsa.
		side = 1 if s.vel.cross(Vector3.UP).dot(s.wall_n) < 0.0 else 2
	var mode: int = s.mode
	if s.climb != PlayerState.Climb.NONE: # Quarto valore del lato: al posto dello stato c'è la manovra.
		side = 3
		mode = s.climb - 1
	b.encode_u8(1, mode | int(s.crouched) << 2 | int(s.jet_on) << 3 | side << 4 | (s.teleports & 3) << 6)
	for i in 3:
		b.encode_s16(2 + i * 2, clampi(roundi(s.pos[i] * 500.0), -32767, 32767))
		b.encode_s16(8 + i * 2, clampi(roundi(s.vel[i] * 500.0), -32767, 32767))
	b.encode_u16(14, cmd.yaw)
	b.encode_s16(16, cmd.pitch)
	b.encode_u8(18, s.weapon | int(s.dead) << 3 | int(protected) << 4 | int(s.aim > 0) << 5
			| int(s.reload > 0) << 6 | int(s.draw > 0) << 7)
	return b


static func read_snapshot(b: PackedByteArray) -> Snapshot:
	var head := SNAPSHOT_HEAD
	if b.size() < head or b.decode_u8(0) != S2C.SNAPSHOT:
		return null
	var count := b.decode_u8(9)
	var extra := 10 + PlayerState.BYTES
	var scores := b.decode_u8(extra + 7)
	if b.size() != head + count * REMOTE_BYTES + scores * SCORE_BYTES or b.decode_u8(extra + 4) > Phase.OVER:
		return null
	var snap := Snapshot.new()
	snap.tick = b.decode_u32(1)
	snap.ack = b.decode_u32(5)
	snap.lag = b.decode_u8(extra)
	snap.vitals.hp = b.decode_u8(extra + 1)
	snap.vitals.protection = b.decode_u8(extra + 2)
	snap.vitals.respawn_in = b.decode_u8(extra + 3)
	snap.phase = b.decode_u8(extra + 4) as Phase
	snap.time_left = b.decode_u16(extra + 5)
	snap.own = PlayerState.read(b, 10)
	if snap.own == null:
		return null
	for k in count:
		var at := head + k * REMOTE_BYTES
		var r := RemoteView.new()
		r.id = b.decode_u8(at)
		var flags := b.decode_u8(at + 1)
		r.mode = flags & 3
		r.crouched = flags & 4 != 0
		if flags >> 4 & 3 == 3:
			if r.mode > 1:
				return null
			r.climb = (r.mode + 1) as PlayerState.Climb
			r.mode = PlayerState.Mode.AIR
		r.jet_on = flags & 8 != 0
		r.wall_side = [0, 1, -1, 0][flags >> 4 & 3]
		r.teleports = flags >> 6
		for i in 3:
			r.pos[i] = b.decode_s16(at + 2 + i * 2) / 500.0
			r.vel[i] = b.decode_s16(at + 8 + i * 2) / 500.0
		r.yaw = b.decode_u16(at + 14) / 65536.0 * TAU
		r.pitch = b.decode_s16(at + 16) / 32767.0 * PI * 0.5
		var gear := b.decode_u8(at + 18)
		r.weapon = gear & 7
		r.dead = gear & 8 != 0
		r.protected = gear & 16 != 0
		r.aiming = gear & 32 != 0
		r.reloading = gear & 64 != 0
		r.switching = gear & 128 != 0
		snap.remotes.append(r)
	for k in scores:
		var at := head + count * REMOTE_BYTES + k * SCORE_BYTES
		var v := Score.new()
		v.id = b.decode_u8(at)
		v.bot = b.decode_u8(at + 1) & 128 != 0
		v.number = b.decode_u8(at + 1) & 127
		v.kills = b.decode_u8(at + 2)
		v.deaths = b.decode_u8(at + 3)
		snap.scores.append(v)
	return snap


# --- Eventi: un messaggio affidabile ne raccoglie più d'uno, al massimo 32 byte ciascuno ---

static func events(tick: int, count: int, body: PackedByteArray) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(EVENTS_HEAD)
	b.encode_u8(0, S2C.EVENTS)
	b.encode_u32(1, tick)
	b.encode_u8(5, count)
	b.append_array(body)
	return b


## Ogni evento comincia con tipo e byte basso del passo in cui è avvenuto.
static func _event(type: Event, tick: int, size: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(size)
	b.encode_u8(0, type)
	b.encode_u8(1, tick & 0xFF)
	return b


static func shot_event(s: Shot) -> PackedByteArray:
	var b := _event(Event.SHOT, s.tick, 20)
	b.encode_u8(2, s.player)
	b.encode_u8(3, s.weapon)
	b.encode_u16(4, s.number)
	_write_pos(b, 6, s.origin)
	b.encode_u16(12, roundi(fposmod(s.yaw, TAU) / TAU * 65536.0) & 0xFFFF)
	b.encode_s16(14, roundi(s.pitch / (PI * 0.5) * 32767.0))
	b.encode_u16(16, roundi(s.spread * 1000.0))
	b.encode_u16(18, s.hits)
	return b


static func hit_event(h: Hit) -> PackedByteArray:
	var b := _event(Event.HIT, h.tick, 9)
	b.encode_u8(2, h.victim)
	b.encode_u8(3, h.weapon)
	b.encode_u16(4, h.number)
	b.encode_u16(6, mini(h.damage, 65535))
	b.encode_u8(8, int(h.head) | int(h.kill) << 1)
	return b


static func damage_event(d: Damage) -> PackedByteArray:
	var b := _event(Event.DAMAGE, d.tick, 13)
	b.encode_u8(2, d.attacker)
	b.encode_u8(3, d.weapon)
	b.encode_u16(4, mini(d.amount, 65535))
	b.encode_u8(6, int(d.head))
	_write_pos(b, 7, d.from)
	return b


static func kill_event(k: Kill) -> PackedByteArray:
	var b := _event(Event.KILL, k.tick, 6)
	b.encode_u8(2, k.killer)
	b.encode_u8(3, k.victim)
	b.encode_u8(4, k.weapon)
	b.encode_u8(5, int(k.head))
	return b


static func match_event(m: MatchChange) -> PackedByteArray:
	var b := _event(Event.MATCH, m.tick, 4)
	b.encode_u8(2, m.phase)
	var mask := 0
	for id in m.winners:
		mask |= 1 << id - 1
	b.encode_u8(3, mask)
	return b


static func _write_pos(b: PackedByteArray, at: int, pos: Vector3) -> void:
	for i in 3:
		b.encode_s16(at + i * 2, clampi(roundi(pos[i] * 500.0), -32767, 32767))


static func _read_pos(b: PackedByteArray, at: int) -> Vector3:
	return Vector3(b.decode_s16(at), b.decode_s16(at + 2), b.decode_s16(at + 4)) / 500.0


## Null se il messaggio non è valido; altrimenti Shot, Hit, Damage, Kill e MatchChange in ordine.
static func read_events(b: PackedByteArray) -> Variant:
	if b.size() < EVENTS_HEAD or b.decode_u8(0) != S2C.EVENTS:
		return null
	var now := b.decode_u32(1)
	var out: Array = []
	var at := EVENTS_HEAD
	for i in b.decode_u8(5):
		var size: int = {Event.SHOT: 20, Event.HIT: 9, Event.DAMAGE: 13, Event.KILL: 6, Event.MATCH: 4}.get(b[at] if at < b.size() else 0, 0)
		if size == 0 or at + size > b.size():
			return null
		var tick := now - (now - b.decode_u8(at + 1) & 0xFF)
		match b[at]:
			Event.SHOT:
				var s := Shot.new()
				s.tick = tick
				s.player = b.decode_u8(at + 2)
				s.weapon = b.decode_u8(at + 3)
				s.number = b.decode_u16(at + 4)
				s.origin = _read_pos(b, at + 6)
				s.yaw = b.decode_u16(at + 12) / 65536.0 * TAU
				s.pitch = b.decode_s16(at + 14) / 32767.0 * PI * 0.5
				s.spread = b.decode_u16(at + 16) / 1000.0
				s.hits = b.decode_u16(at + 18)
				out.append(s)
			Event.HIT:
				var h := Hit.new()
				h.tick = tick
				h.victim = b.decode_u8(at + 2)
				h.weapon = b.decode_u8(at + 3)
				h.number = b.decode_u16(at + 4)
				h.damage = b.decode_u16(at + 6)
				h.head = b.decode_u8(at + 8) & 1 != 0
				h.kill = b.decode_u8(at + 8) & 2 != 0
				out.append(h)
			Event.DAMAGE:
				var d := Damage.new()
				d.tick = tick
				d.attacker = b.decode_u8(at + 2)
				d.weapon = b.decode_u8(at + 3)
				d.amount = b.decode_u16(at + 4)
				d.head = b.decode_u8(at + 6) != 0
				d.from = _read_pos(b, at + 7)
				out.append(d)
			Event.KILL:
				var k := Kill.new()
				k.tick = tick
				k.killer = b.decode_u8(at + 2)
				k.victim = b.decode_u8(at + 3)
				k.weapon = b.decode_u8(at + 4)
				k.head = b.decode_u8(at + 5) != 0
				out.append(k)
			Event.MATCH:
				if b.decode_u8(at + 2) > Phase.OVER:
					return null
				var m := MatchChange.new()
				m.tick = tick
				m.phase = b.decode_u8(at + 2) as Phase
				for id in range(1, 9):
					if b.decode_u8(at + 3) & 1 << id - 1:
						m.winners.append(id)
				out.append(m)
		at += size
	return out if at == b.size() else null
