class_name WeaponSim
extends RefCounted
## Parte di PlayerSim che riguarda l'arma: prima del movimento decide se lo sprint è sospeso,
## dopo il movimento fa partire il colpo. Tutto lo stato sta in PlayerState.

const FIRE := PlayerCmd.FIRE
const AIM := PlayerCmd.AIM

var cfg: GameConfig

# Validi solo durante il passo in corso.
var no_sprint := false
var aiming := false
var hands_busy := false ## Passo di una manovra: non si spara e non si mira (R39).
var dry := false ## Sparo premuto a caricatore vuoto o in ricarica.

var _firing := false


func _init(cfg_: GameConfig) -> void:
	cfg = cfg_


func begin(s: PlayerState, cmd: PlayerCmd, pressed: int) -> void:
	if s.cool != 0:
		for i in WeaponDef.MAX:
			if s.cool >> i * 8 & 0xFF:
				s.cool -= 1 << i * 8
	s.draw = maxi(s.draw - 1, 0)
	s.recoil_wait = maxi(s.recoil_wait - 1, 0)
	s.sprint_hold = maxi(s.sprint_hold - 1, 0)
	# Finché l'arma si alza, la pressione che l'ha richiesto non scade.
	if s.raise > 0:
		s.raise -= 1
	elif s.climb == PlayerState.Climb.NONE: # Nemmeno durante una manovra.
		s.fire_buffer = maxi(s.fire_buffer - 1, 0)
	if s.reload > 0:
		s.reload -= 1
		if s.reload == 0:
			s.used &= ~(0xFF << s.weapon * 8)

	var held := cmd.buttons & (FIRE | AIM)
	if held & FIRE == 0:
		s.fire_lock = false
	elif s.fire_lock:
		held &= ~FIRE
	if cmd.weapon > 0 and cmd.weapon <= cfg.weapons.size() and cmd.weapon - 1 != s.weapon:
		s.weapon = cmd.weapon - 1
		s.draw = cfg.weapons[s.weapon].draw_ticks
		s.reload = 0
		s.aim = 0
		s.fire_buffer = 0
	if pressed & FIRE and not s.fire_lock:
		s.fire_buffer = GameConfig.ticks(cfg.fire_buffer_time) + 1
	hands_busy = s.climb != PlayerState.Climb.NONE
	if held or (hands_busy and s.fire_buffer > 0): # Il colpo prenotato viene prima dello sprint.
		if s.sprinting and s.mode == PlayerState.Mode.GROUND:
			s.raise = cfg.weapons[s.weapon].raise_ticks
		s.sprint_hold = GameConfig.ticks(cfg.sprint_resume_time) + 1
	_firing = held & FIRE != 0
	aiming = held & AIM != 0 and s.draw == 0 and s.reload == 0 and not hands_busy
	no_sprint = s.sprint_hold > 0 or (s.raise > 0 and s.fire_buffer > 0)


func finish(s: PlayerState, cmd: PlayerCmd, pressed: int) -> Shot:
	var w := cfg.weapons[s.weapon]
	if s.mode != PlayerState.Mode.GROUND:
		s.raise = 0 # In volo si spara subito.
	if s.recoil_wait == 0 and s.recoil != Vector2.ZERO:
		s.recoil = s.recoil.move_toward(Vector2.ZERO, w.recoil_return * GameConfig.DT)
	var shift := s.weapon * 8
	var wants := s.fire_buffer > 0 or (_firing and w.automatic)
	dry = pressed & FIRE != 0 and s.reload > 0
	var shot: Shot = null
	if wants and not hands_busy and s.draw == 0 and s.reload == 0 and s.raise == 0 and s.cool >> shift & 0xFF == 0 \
			and s.used >> shift & 0xFF < w.magazine:
		shot = _fire(s, cmd, w)
	if s.reload == 0 and s.draw == 0:
		var spent := s.used >> shift & 0xFF
		if spent >= w.magazine or (spent > 0 and pressed & PlayerCmd.RELOAD):
			s.reload = w.reload_ticks
	# La mira avanza dopo il colpo: vale da quando il suo tempo è trascorso per intero.
	if aiming and not hands_busy and s.raise == 0:
		s.aim = mini(s.aim + 1, w.aim_ticks)
	else:
		s.aim = maxi(s.aim - 1, 0)
	return shot


func _fire(s: PlayerState, cmd: PlayerCmd, w: WeaponDef) -> Shot:
	s.shots = (s.shots + 1) & 0xFFFF
	s.used += 1 << s.weapon * 8
	s.cool += w.interval_ticks << s.weapon * 8
	s.fire_buffer = 0
	var shot := Shot.new()
	shot.player = s.id
	shot.weapon = s.weapon
	shot.number = s.shots
	shot.origin = s.eyes(cfg)
	shot.yaw = cmd.yaw_rad() + deg_to_rad(s.recoil.x)
	var lim := deg_to_rad(GameConfig.PITCH_LIMIT_DEG)
	shot.pitch = clampf(cmd.pitch_rad() + deg_to_rad(s.recoil.y), -lim, lim)
	shot.spread = spread(s, cfg)
	# Il rinculo vale dal colpo dopo; lo scarto di lato è ripetibile come la dispersione.
	var side := (Shot.mix(s.id | s.weapon << 8 | s.shots << 16 | 0xFF << 32) & 0xFFFF) / 32767.5 - 1.0
	s.recoil.x = clampf(s.recoil.x + side * w.recoil_side, -w.recoil_max, w.recoil_max)
	s.recoil.y = minf(s.recoil.y + w.recoil_up, w.recoil_max)
	s.recoil_wait = GameConfig.ticks(cfg.recoil_delay)
	return shot


## Semiangolo attuale della dispersione, in gradi: lo stesso che usa il prossimo colpo.
static func spread(s: PlayerState, config: GameConfig) -> float:
	var w := config.weapons[s.weapon]
	var flying := s.mode != PlayerState.Mode.GROUND
	if s.aim >= w.aim_ticks and s.prev_buttons & AIM:
		return w.spread_aim_fly if flying else w.spread_aim
	if flying:
		return w.spread_fly
	return w.spread_move if s.horizontal_speed() > 1.0 else w.spread_still


## Avanzamento della mira da 0 a 1, per zoom e modelli.
static func aim_amount(s: PlayerState, config: GameConfig) -> float:
	return minf(float(s.aim) / config.weapons[s.weapon].aim_ticks, 1.0)
