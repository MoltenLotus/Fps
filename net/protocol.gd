class_name Protocol
extends RefCounted
## Messaggi binari a lunghezza verificata. Nessuna deserializzazione di oggetti.

const MAGIC := 0x50465053
const VERSION := 2 ## Da aumentare a ogni modifica incompatibile.

enum C2S { HELLO = 1, COMMANDS = 2 }
enum S2C { WELCOME = 1, REJECT = 2, SNAPSHOT = 3 }
enum Reject { FULL = 1, VERSION = 2, ABUSE = 3 }

const REMOTE_BYTES := 18
const SNAPSHOT_HEAD := 11 + PlayerState.BYTES


## Vista di un giocatore remoto, quantizzata.
class RemoteView:
	var id := 0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var mode := 0
	var crouched := false
	var jet_on := false
	var wall_side := 0 ## -1 muro a sinistra, 1 a destra
	var teleports := 0


class Snapshot:
	var tick := 0
	var ack := 0
	var lag := 0 ## Passi di cui il giocatore è indietro rispetto al server.
	var own: PlayerState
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
	return b


## Identificativo assegnato, oppure -1; applica i valori di gioco del server a `config`.
static func read_welcome(b: PackedByteArray, config: GameConfig) -> int:
	if b.size() != 2 + GameConfig.SYNCED.size() * 4 or b.decode_u8(0) != S2C.WELCOME:
		return -1
	return b.decode_u8(1) if config.apply_floats(b.slice(2).to_float32_array()) else -1


static func reject(reason: Reject) -> PackedByteArray:
	return PackedByteArray([S2C.REJECT, reason])


static func snapshot_head(tick: int, ack: int, own: PlayerState, remote_count: int, lag := 0) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(SNAPSHOT_HEAD)
	b.encode_u8(0, S2C.SNAPSHOT)
	b.encode_u32(1, tick)
	b.encode_u32(5, ack)
	b.encode_u8(9, remote_count)
	own.write(b, 10)
	b.encode_u8(10 + PlayerState.BYTES, clampi(lag, 0, 255))
	return b


static func remote(id: int, s: PlayerState, cmd: PlayerCmd) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(REMOTE_BYTES)
	b.encode_u8(0, id)
	var side := 0
	if s.mode == PlayerState.Mode.WALL:
		# Muro a destra se la sua normale punta a sinistra rispetto alla direzione di corsa.
		side = 1 if s.vel.cross(Vector3.UP).dot(s.wall_n) < 0.0 else 2
	b.encode_u8(1, s.mode | int(s.crouched) << 2 | int(s.jet_on) << 3 | side << 4 | (s.teleports & 3) << 6)
	for i in 3:
		b.encode_s16(2 + i * 2, clampi(roundi(s.pos[i] * 500.0), -32767, 32767))
		b.encode_s16(8 + i * 2, clampi(roundi(s.vel[i] * 500.0), -32767, 32767))
	b.encode_u16(14, cmd.yaw)
	b.encode_s16(16, cmd.pitch)
	return b


static func read_snapshot(b: PackedByteArray) -> Snapshot:
	var head := SNAPSHOT_HEAD
	if b.size() < head or b.decode_u8(0) != S2C.SNAPSHOT:
		return null
	var count := b.decode_u8(9)
	if b.size() != head + count * REMOTE_BYTES:
		return null
	var snap := Snapshot.new()
	snap.tick = b.decode_u32(1)
	snap.ack = b.decode_u32(5)
	snap.lag = b.decode_u8(10 + PlayerState.BYTES)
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
		r.jet_on = flags & 8 != 0
		r.wall_side = [0, 1, -1, 0][flags >> 4 & 3]
		r.teleports = flags >> 6
		for i in 3:
			r.pos[i] = b.decode_s16(at + 2 + i * 2) / 500.0
			r.vel[i] = b.decode_s16(at + 8 + i * 2) / 500.0
		r.yaw = b.decode_u16(at + 14) / 65536.0 * TAU
		r.pitch = b.decode_s16(at + 16) / 32767.0 * PI * 0.5
		snap.remotes.append(r)
	return snap
