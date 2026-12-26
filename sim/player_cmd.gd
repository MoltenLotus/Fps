class_name PlayerCmd
extends RefCounted
## Comando di un passo. Contiene solo interi: è già nella forma che viaggia in rete,
## così client e server simulano esattamente gli stessi valori.

const JUMP := 1
const CROUCH := 2
const SPRINT := 4
const FIRE := 8
const AIM := 16
const RELOAD := 32
const BUTTON_MASK := 63
const WEAPON_SHIFT := 6 ## Nel messaggio, dopo i pulsanti: 4 bit per l'arma richiesta.
const SHOWN_SCALE := 8 ## Parti di passo dell'istante mostrato.
const BYTES := 10
const PITCH_MAX := int(GameConfig.PITCH_LIMIT_DEG / 90.0 * 32767.0)

var seq := 0
var buttons := 0
var move_x := 0 ## -127..127, positivo a destra
var move_y := 0 ## -127..127, positivo in avanti
var yaw := 0 ## 0..65535
var pitch := 0 ## -32767..32767 su ±90°
var weapon := 0 ## Arma richiesta: 0 = nessuna, altrimenti indice + 1. Basta un passo.
var shown := 0 ## Istante del server mostrato, in ottavi di passo, 0..65535 (vedi GameClient).


static func make(move: Vector2, yaw_rad: float, pitch_rad: float, buttons_: int, weapon_ := 0) -> PlayerCmd:
	var c := PlayerCmd.new()
	var m := move.limit_length(1.0)
	c.move_x = roundi(m.x * 127.0)
	c.move_y = roundi(m.y * 127.0)
	c.yaw = roundi(fposmod(yaw_rad, TAU) / TAU * 65536.0) & 0xFFFF
	c.pitch = clampi(roundi(clampf(pitch_rad, -PI, PI) / (PI * 0.5) * 32767.0), -PITCH_MAX, PITCH_MAX)
	c.buttons = buttons_ & BUTTON_MASK
	c.weapon = weapon_ & 15
	return c


func copy() -> PlayerCmd:
	var c := PlayerCmd.new()
	c.seq = seq
	c.buttons = buttons
	c.move_x = move_x
	c.move_y = move_y
	c.yaw = yaw
	c.pitch = pitch
	c.weapon = weapon
	c.shown = shown
	return c


## Stesso sguardo, tutto il resto rilasciato.
func released() -> PlayerCmd:
	var c := copy()
	c.buttons = 0
	c.weapon = 0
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
	buf.encode_u16(at, buttons | weapon << WEAPON_SHIFT)
	buf.encode_s8(at + 2, move_x)
	buf.encode_s8(at + 3, move_y)
	buf.encode_u16(at + 4, yaw)
	buf.encode_s16(at + 6, pitch)
	buf.encode_u16(at + 8, shown)


## Qualunque sequenza di byte produce un comando nei limiti.
static func read(buf: PackedByteArray, at: int) -> PlayerCmd:
	var c := PlayerCmd.new()
	var bits := buf.decode_u16(at)
	c.buttons = bits & BUTTON_MASK
	c.weapon = bits >> WEAPON_SHIFT & 15
	c.move_x = maxi(buf.decode_s8(at + 2), -127)
	c.move_y = maxi(buf.decode_s8(at + 3), -127)
	c.yaw = buf.decode_u16(at + 4)
	c.pitch = clampi(buf.decode_s16(at + 6), -PITCH_MAX, PITCH_MAX)
	c.shown = buf.decode_u16(at + 8)
	return c
