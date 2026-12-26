class_name PlayerState
extends RefCounted
## Stato completo di un giocatore: tutto ciò che serve a PlayerSim.step().

enum Mode { GROUND, AIR, SLIDE, WALL }
enum Climb { NONE, VAULT, UP } ## Manovra in corso: scavalcare o arrampicarsi. `mode` intanto è AIR.

const BYTES := 143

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

# Manovra in corso (vedi ClimbSim): percorso deciso alla partenza.
var climb := Climb.NONE
var climb_lock := false ## Salto tenuto dalla manovra precedente: va rilasciato.
var climb_to := Vector3.ZERO
var climb_dir := Vector2.ZERO ## Orizzontale: x, z.
var climb_arc := Vector2.ZERO
var climb_ticks := 0 ## Passi che mancano.
var impact := 0 ## Velocità persa nell'ultimo urto frontale, in mm/s.
var impact_ticks := 0 ## Per quanto vale ancora.

# Vita: la decide il server. Vita e protezione viaggiano a parte, così un danno non cambia lo stato.
var dead := false ## Morto: i comandi non hanno effetto.
var frozen := false ## Partita finita: idem.

# Arma. Ogni giocatore le ha tutte: colpi usati e attese sono un byte per arma dentro un intero.
var id := 0 ## Identificativo del giocatore: serve alla dispersione ripetibile.
var weapon := 0
var used := 0 ## Colpi già sparati dal caricatore di ogni arma: 0 = tutti pieni.
var cool := 0 ## Passi prima del prossimo colpo, per ogni arma.
var shots := 0 ## Numero progressivo del colpo, 0..65535.
var reload := 0 ## Passi alla fine della ricarica, 0 = nessuna.
var draw := 0 ## Passi alla fine del cambio arma.
var raise := 0 ## Passi per alzare l'arma uscendo dallo sprint a terra.
var aim := 0 ## Avanzamento della mira, fino a WeaponDef.aim_ticks.
var recoil := Vector2.ZERO ## Gradi: x di lato (positivo a sinistra, come yaw), y verso l'alto.
var recoil_wait := 0
var fire_buffer := 0 ## Per quanto vale ancora una pressione dello sparo.
var fire_lock := false ## Sparo tenuto da prima di ricomparire: va rilasciato.
var sprint_hold := 0 ## Passi prima che lo sprint riprenda dopo sparo e mira.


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
	climb = o.climb
	climb_lock = o.climb_lock
	climb_to = o.climb_to
	climb_dir = o.climb_dir
	climb_arc = o.climb_arc
	climb_ticks = o.climb_ticks
	impact = o.impact
	impact_ticks = o.impact_ticks
	dead = o.dead
	frozen = o.frozen
	id = o.id
	weapon = o.weapon
	used = o.used
	cool = o.cool
	shots = o.shots
	reload = o.reload
	draw = o.draw
	raise = o.raise
	aim = o.aim
	recoil = o.recoil
	recoil_wait = o.recoil_wait
	fire_buffer = o.fire_buffer
	fire_lock = o.fire_lock
	sprint_hold = o.sprint_hold


## Colpi rimasti nel caricatore di un'arma.
func ammo(cfg: GameConfig, w := weapon) -> int:
	return cfg.weapons[w].magazine - (used >> w * 8 & 0xFF)


## Corpo basso: abbassato o in scivolata.
func low() -> bool:
	return crouched or mode == Mode.SLIDE


func eyes(cfg: GameConfig) -> Vector3:
	return pos + Vector3(0, cfg.crouch_eye if crouched else cfg.stand_eye, 0)


func horizontal_speed() -> float:
	return Vector2(vel.x, vel.z).length()


## Fermo a terra con carburante pieno: senza comandi lo stato non cambia più.
func at_rest() -> bool:
	return mode == Mode.GROUND and vel == Vector3.ZERO and fuel == 1.0


## Ferma sul posto chi muore o chi finisce la partita: nessuna manovra resta a metà.
func halt() -> void:
	vel = Vector3.ZERO
	jet_on = false
	climb = Climb.NONE
	climb_ticks = 0


## Riporta il giocatore fermo in un punto di partenza, con carburante e caricatori pieni e
## l'ultima arma usata. I tasti ancora tenuti non valgono come nuove pressioni.
func respawn(at: Vector3) -> void:
	var s := PlayerState.new()
	s.pos = at
	s.teleports = (teleports + 1) & 0xFF
	s.id = id
	s.weapon = weapon
	s.shots = shots
	s.prev_buttons = prev_buttons
	s.fire_lock = prev_buttons & PlayerCmd.FIRE != 0
	s.climb_lock = prev_buttons & PlayerCmd.JUMP != 0
	assign(s)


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
			and climb == o.climb and climb_lock == o.climb_lock and climb_ticks == o.climb_ticks \
			and impact == o.impact and impact_ticks == o.impact_ticks \
			and climb_to.distance_squared_to(o.climb_to) < 1e-8 \
			and climb_dir.distance_squared_to(o.climb_dir) < 1e-8 and climb_arc.distance_squared_to(o.climb_arc) < 1e-8 \
			and dead == o.dead and frozen == o.frozen and id == o.id and weapon == o.weapon \
			and used == o.used and cool == o.cool and shots == o.shots and reload == o.reload \
			and draw == o.draw and raise == o.raise and aim == o.aim \
			and recoil_wait == o.recoil_wait and fire_buffer == o.fire_buffer \
			and fire_lock == o.fire_lock and sprint_hold == o.sprint_hold \
			and recoil.distance_squared_to(o.recoil) < 1e-6 \
			and pos.distance_squared_to(o.pos) < 1e-8 and vel.distance_squared_to(o.vel) < 1e-6 \
			and absf(fuel - o.fuel) < 1e-4 and absf(takeoff_speed - o.takeoff_speed) < 1e-3 \
			and last_wall_n.distance_squared_to(o.last_wall_n) < 1e-6 \
			and wall_n.distance_squared_to(o.wall_n) < 1e-6 and absf(last_wall_d - o.last_wall_d) < 1e-3


func write(buf: PackedByteArray, at: int) -> void:
	var f := [pos.x, pos.y, pos.z, vel.x, vel.y, vel.z, fuel, takeoff_speed,
			last_wall_n.x, last_wall_n.y, last_wall_n.z, last_wall_d, wall_n.x, wall_n.y, wall_n.z,
			recoil.x, recoil.y]
	for i in 17:
		buf.encode_float(at + i * 4, f[i])
	var b := [mode | climb << 2 | int(climb_lock) << 4, int(crouched) | int(jet_on) << 1 | int(sprinting) << 2 | int(slide_held) << 3 | int(sprint_flight) << 4
			| int(dead) << 5 | int(frozen) << 6 | int(fire_lock) << 7, prev_buttons, coyote,
			jump_buffer, recharge_wait, slide_ticks, slide_cooldown, wall_ticks, wall_coyote,
			wall_runs, teleports, jet_prepaid, slide_buffer, land_grace,
			id, weapon, draw, raise, aim, recoil_wait, fire_buffer, sprint_hold]
	for i in 23:
		buf.encode_u8(at + 68 + i, b[i])
	buf.encode_u16(at + 91, shots)
	buf.encode_u16(at + 93, reload)
	buf.encode_s64(at + 95, used)
	buf.encode_s64(at + 103, cool)
	var c := [climb_to.x, climb_to.y, climb_to.z, climb_dir.x, climb_dir.y, climb_arc.x, climb_arc.y]
	for i in 7:
		buf.encode_float(at + 111 + i * 4, c[i])
	buf.encode_u16(at + 139, impact)
	buf.encode_u8(at + 141, impact_ticks)
	buf.encode_u8(at + 142, climb_ticks)


## Restituisce null se i valori non sono validi.
static func read(buf: PackedByteArray, at: int) -> PlayerState:
	var f := PackedFloat32Array()
	for i in 24:
		var v := buf.decode_float(at + (i * 4 if i < 17 else 111 + (i - 17) * 4))
		if not is_finite(v) or absf(v) > 10000.0:
			return null
		f.append(v)
	var moving := buf.decode_u8(at + 68)
	if moving > 31 or not _valid_climb(moving, buf.decode_u8(at + 142), Vector2(f[20], f[21]), Vector2(f[22], f[23])) or buf.decode_u8(at + 84) >= WeaponDef.MAX:
		return null
	var s := PlayerState.new()
	s.pos = Vector3(f[0], f[1], f[2])
	s.vel = Vector3(f[3], f[4], f[5])
	s.fuel = clampf(f[6], 0.0, 1.0)
	s.takeoff_speed = f[7]
	s.last_wall_n = Vector3(f[8], f[9], f[10])
	s.last_wall_d = f[11]
	s.wall_n = Vector3(f[12], f[13], f[14])
	s.mode = (moving & 3) as Mode
	s.climb = (moving >> 2 & 3) as Climb
	s.climb_lock = moving & 16 != 0
	s.climb_to = Vector3(f[17], f[18], f[19])
	s.climb_dir = Vector2(f[20], f[21])
	s.climb_arc = Vector2(f[22], f[23])
	s.impact = buf.decode_u16(at + 139)
	s.impact_ticks = buf.decode_u8(at + 141)
	s.climb_ticks = buf.decode_u8(at + 142)
	var flags := buf.decode_u8(at + 69)
	s.crouched = flags & 1 != 0
	s.jet_on = flags & 2 != 0
	s.sprinting = flags & 4 != 0
	s.slide_held = flags & 8 != 0
	s.sprint_flight = flags & 16 != 0
	s.dead = flags & 32 != 0
	s.frozen = flags & 64 != 0
	s.fire_lock = flags & 128 != 0
	s.prev_buttons = buf.decode_u8(at + 70)
	s.coyote = buf.decode_u8(at + 71)
	s.jump_buffer = buf.decode_u8(at + 72)
	s.recharge_wait = buf.decode_u8(at + 73)
	s.slide_ticks = buf.decode_u8(at + 74)
	s.slide_cooldown = buf.decode_u8(at + 75)
	s.wall_ticks = buf.decode_u8(at + 76)
	s.wall_coyote = buf.decode_u8(at + 77)
	s.wall_runs = buf.decode_u8(at + 78)
	s.teleports = buf.decode_u8(at + 79)
	s.jet_prepaid = buf.decode_u8(at + 80)
	s.slide_buffer = buf.decode_u8(at + 81)
	s.land_grace = buf.decode_u8(at + 82)
	s.recoil = Vector2(f[15], f[16])
	s.id = buf.decode_u8(at + 83)
	s.weapon = buf.decode_u8(at + 84)
	s.draw = buf.decode_u8(at + 85)
	s.raise = buf.decode_u8(at + 86)
	s.aim = buf.decode_u8(at + 87)
	s.recoil_wait = buf.decode_u8(at + 88)
	s.fire_buffer = buf.decode_u8(at + 89)
	s.sprint_hold = buf.decode_u8(at + 90)
	s.shots = buf.decode_u16(at + 91)
	s.reload = buf.decode_u16(at + 93)
	s.used = buf.decode_s64(at + 95)
	s.cool = buf.decode_s64(at + 103)
	return s


## Una manovra in corso è sempre in volo, con passi da fare, una direzione e una curva vere.
static func _valid_climb(moving: int, ticks: int, dir: Vector2, arc: Vector2) -> bool:
	match moving >> 2 & 3:
		Climb.NONE:
			return true
		Climb.VAULT, Climb.UP:
			return moving & 3 == Mode.AIR and ticks > 0 and absf(dir.length() - 1.0) < 0.01 and arc.x >= 0.0 and arc.y > 0.0
	return false
