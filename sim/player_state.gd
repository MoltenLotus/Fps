class_name PlayerState
extends RefCounted
## Stato completo di un giocatore: tutto ciò che serve a PlayerSim.step().

enum Mode { GROUND, AIR, SLIDE, WALL }

const BYTES := 75

var pos := Vector3.ZERO ## Piedi
var vel := Vector3.ZERO
var fuel := 1.0
var takeoff_speed := 0.0
var last_wall_n := Vector3.ZERO
var last_wall_d := 0.0
var wall_n := Vector3.ZERO

var mode := Mode.AIR
var crouched := false
var jet_on := false
var sprinting := false
var prev_buttons := 0
var slide_held := false ## "Abbassati" premuto in volo e mai rilasciato: scivolata prenotata.
var sprint_flight := false ## Volo partito in sprint o in scivolata, o passato per un muro.

# Contatori in passi di simulazione.
var coyote := 0
var jump_buffer := 0
var recharge_wait := 0
var slide_ticks := 0
var slide_cooldown := 0
var wall_ticks := 0
var wall_coyote := 0
var wall_runs := 0
var teleports := 0
var jet_prepaid := 0 ## Passi di spinta già pagati dal costo di accensione.
var slide_buffer := 0 ## Per quanto vale ancora un tocco di "abbassati" fatto in volo.
var land_grace := 0 ## Atterraggio adatto a scivolare: per quanto vale ancora una pressione.


func copy() -> PlayerState:
	var s := PlayerState.new()
	s.assign(self)
	return s


func assign(o: PlayerState) -> void:
	pos = o.pos
	vel = o.vel
	fuel = o.fuel
	takeoff_speed = o.takeoff_speed
	last_wall_n = o.last_wall_n
	last_wall_d = o.last_wall_d
	wall_n = o.wall_n
	mode = o.mode
	crouched = o.crouched
	jet_on = o.jet_on
	sprinting = o.sprinting
	prev_buttons = o.prev_buttons
	coyote = o.coyote
	jump_buffer = o.jump_buffer
	recharge_wait = o.recharge_wait
	slide_ticks = o.slide_ticks
	slide_cooldown = o.slide_cooldown
	wall_ticks = o.wall_ticks
	wall_coyote = o.wall_coyote
	wall_runs = o.wall_runs
	teleports = o.teleports
	jet_prepaid = o.jet_prepaid
	slide_held = o.slide_held
	sprint_flight = o.sprint_flight
	slide_buffer = o.slide_buffer
	land_grace = o.land_grace


func horizontal_speed() -> float:
	return Vector2(vel.x, vel.z).length()


## Fermo a terra con carburante pieno: senza comandi lo stato non cambia più.
func at_rest() -> bool:
	return mode == Mode.GROUND and vel == Vector3.ZERO and fuel == 1.0


## Riporta il giocatore fermo in un punto di partenza, con carburante pieno.
func respawn(at: Vector3) -> void:
	var t := (teleports + 1) & 0xFF
	assign(PlayerState.new())
	pos = at
	teleports = t


func nearly_equals(o: PlayerState) -> bool:
	return mode == o.mode and crouched == o.crouched and jet_on == o.jet_on \
			and sprinting == o.sprinting and prev_buttons == o.prev_buttons \
			and coyote == o.coyote and jump_buffer == o.jump_buffer \
			and recharge_wait == o.recharge_wait and slide_ticks == o.slide_ticks \
			and slide_cooldown == o.slide_cooldown and wall_ticks == o.wall_ticks \
			and wall_coyote == o.wall_coyote and wall_runs == o.wall_runs \
			and teleports == o.teleports and jet_prepaid == o.jet_prepaid \
			and slide_held == o.slide_held and sprint_flight == o.sprint_flight \
			and slide_buffer == o.slide_buffer and land_grace == o.land_grace \
			and pos.distance_squared_to(o.pos) < 1e-8 and vel.distance_squared_to(o.vel) < 1e-6 \
			and absf(fuel - o.fuel) < 1e-4 and absf(takeoff_speed - o.takeoff_speed) < 1e-3 \
			and last_wall_n.distance_squared_to(o.last_wall_n) < 1e-6 \
			and wall_n.distance_squared_to(o.wall_n) < 1e-6 and absf(last_wall_d - o.last_wall_d) < 1e-3


func write(buf: PackedByteArray, at: int) -> void:
	var f := [pos.x, pos.y, pos.z, vel.x, vel.y, vel.z, fuel, takeoff_speed,
			last_wall_n.x, last_wall_n.y, last_wall_n.z, last_wall_d, wall_n.x, wall_n.y, wall_n.z]
	for i in 15:
		buf.encode_float(at + i * 4, f[i])
	var b := [mode, int(crouched) | int(jet_on) << 1 | int(sprinting) << 2 | int(slide_held) << 3 | int(sprint_flight) << 4, prev_buttons, coyote,
			jump_buffer, recharge_wait, slide_ticks, slide_cooldown, wall_ticks, wall_coyote,
			wall_runs, teleports, jet_prepaid, slide_buffer, land_grace]
	for i in 15:
		buf.encode_u8(at + 60 + i, b[i])


## Restituisce null se i valori non sono validi.
static func read(buf: PackedByteArray, at: int) -> PlayerState:
	var f := PackedFloat32Array()
	for i in 15:
		var v := buf.decode_float(at + i * 4)
		if not is_finite(v) or absf(v) > 10000.0:
			return null
		f.append(v)
	if buf.decode_u8(at + 60) > Mode.WALL:
		return null
	var s := PlayerState.new()
	s.pos = Vector3(f[0], f[1], f[2])
	s.vel = Vector3(f[3], f[4], f[5])
	s.fuel = clampf(f[6], 0.0, 1.0)
	s.takeoff_speed = f[7]
	s.last_wall_n = Vector3(f[8], f[9], f[10])
	s.last_wall_d = f[11]
	s.wall_n = Vector3(f[12], f[13], f[14])
	s.mode = buf.decode_u8(at + 60) as Mode
	var flags := buf.decode_u8(at + 61)
	s.crouched = flags & 1 != 0
	s.jet_on = flags & 2 != 0
	s.sprinting = flags & 4 != 0
	s.slide_held = flags & 8 != 0
	s.sprint_flight = flags & 16 != 0
	s.prev_buttons = buf.decode_u8(at + 62)
	s.coyote = buf.decode_u8(at + 63)
	s.jump_buffer = buf.decode_u8(at + 64)
	s.recharge_wait = buf.decode_u8(at + 65)
	s.slide_ticks = buf.decode_u8(at + 66)
	s.slide_cooldown = buf.decode_u8(at + 67)
	s.wall_ticks = buf.decode_u8(at + 68)
	s.wall_coyote = buf.decode_u8(at + 69)
	s.wall_runs = buf.decode_u8(at + 70)
	s.teleports = buf.decode_u8(at + 71)
	s.jet_prepaid = buf.decode_u8(at + 72)
	s.slide_buffer = buf.decode_u8(at + 73)
	s.land_grace = buf.decode_u8(at + 74)
	return s
