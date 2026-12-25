class_name PlayerCmd
extends RefCounted
## Comando di un passo. Contiene solo interi: è già nella forma che viaggia in rete,
## così client e server simulano esattamente gli stessi valori.

const JUMP := 1
const CROUCH := 2
const SPRINT := 4
const BUTTON_MASK := 7
const BYTES := 7

var seq := 0
var buttons := 0
var move_x := 0 ## -127..127, positivo a destra
var move_y := 0 ## -127..127, positivo in avanti
var yaw := 0 ## 0..65535
var pitch := 0 ## -32767..32767 su ±90°


static func make(move: Vector2, yaw_rad: float, pitch_rad: float, buttons_: int) -> PlayerCmd:
	var c := PlayerCmd.new()
	var m := move.limit_length(1.0)
	c.move_x = roundi(m.x * 127.0)
	c.move_y = roundi(m.y * 127.0)
	c.yaw = roundi(fposmod(yaw_rad, TAU) / TAU * 65536.0) & 0xFFFF
	var lim := deg_to_rad(GameConfig.PITCH_LIMIT_DEG)
	c.pitch = roundi(clampf(pitch_rad, -lim, lim) / (PI * 0.5) * 32767.0)
	c.buttons = buttons_ & BUTTON_MASK
	return c


func copy() -> PlayerCmd:
	var c := PlayerCmd.new()
	c.seq = seq
	c.buttons = buttons
	c.move_x = move_x
	c.move_y = move_y
	c.yaw = yaw
	c.pitch = pitch
	return c


## Stesso sguardo, tutto il resto rilasciato.
func released() -> PlayerCmd:
	var c := copy()
	c.buttons = 0
	c.move_x = 0
	c.move_y = 0
	return c


func move() -> Vector2:
	return Vector2(move_x / 127.0, move_y / 127.0).limit_length(1.0)


func yaw_rad() -> float:
	return yaw / 65536.0 * TAU


func pitch_rad() -> float:
	return pitch / 32767.0 * PI * 0.5


func write(buf: PackedByteArray, at: int) -> void:
	buf.encode_u8(at, buttons)
	buf.encode_s8(at + 1, move_x)
	buf.encode_s8(at + 2, move_y)
	buf.encode_u16(at + 3, yaw)
	buf.encode_s16(at + 5, pitch)


## Qualunque sequenza di byte produce un comando nei limiti.
static func read(buf: PackedByteArray, at: int) -> PlayerCmd:
	var c := PlayerCmd.new()
	c.buttons = buf.decode_u8(at) & BUTTON_MASK
	c.move_x = maxi(buf.decode_s8(at + 1), -127)
	c.move_y = maxi(buf.decode_s8(at + 2), -127)
	c.yaw = buf.decode_u16(at + 3)
	var lim := int(GameConfig.PITCH_LIMIT_DEG / 90.0 * 32767.0)
	c.pitch = clampi(buf.decode_s16(at + 5), -lim, lim)
	return c
