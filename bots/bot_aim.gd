class_name BotAim
extends RefCounted
## Sguardo di un bot: ruota con velocità e accelerazione limitate, segue il bersaglio con un po'
## di ritardo e con un errore che vaga lentamente, come una mano.

const GAIN := 13.0 ## Prontezza: velocità di rotazione per grado di scarto.
const ACCEL_TIME := 0.07 ## Per passare da fermo alla rotazione massima.
const ERROR_TIME := 0.35 ## Quanto dura in media lo stesso errore.
const SMOOTH_TIME := 0.12 ## L'errore scorre, non trema.
const FLICK := 1.6 ## Un bersaglio appena preso moltiplica l'errore; svanisce in circa mezzo secondo.
const DEG := PI / 180.0

var yaw := 0.0 ## Radianti, come PlayerCmd.
var pitch := 0.0
var off := 0.0 ## Scarto attuale tra lo sguardo e il punto voluto, in gradi.

var _skill: BotSkill
var _rng: RandomNumberGenerator
var _vel := Vector2.ZERO ## Gradi al secondo.
var _drift := Vector2.ZERO ## Rumore vagante, scarto tipico 1.
var _wrong := Vector2.ZERO ## Lo stesso, ammorbidito.
var _flick := 0.0
var _target := 0
var _pace := Vector3.ZERO ## Velocità del bersaglio come la si percepisce.
var _trail: Array = [] ## Posizione e velocità del bersaglio nei passi recenti.


func _init(skill: BotSkill, rng: RandomNumberGenerator) -> void:
	_skill = skill
	_rng = rng
	yaw = rng.randf() * TAU


## Segue un nemico in vista, con errore e ritardo.
func track(view: BotView, c: BotView.Contact) -> void:
	if c.id != _target:
		_target = c.id
		_trail.clear()
		_flick = FLICK
		_pace = c.vel
	_pace += (c.vel - _pace) * 0.2 # Un'inversione si nota poco alla volta.
	var now := c.pos + _pace * (view.tick - c.seen) * GameConfig.DT
	_trail.append([now, _pace])
	if _trail.size() > _skill.lag + 1:
		_trail.pop_front()
	# Si reagisce alla posizione di poco fa, supponendo che il moto sia continuato uguale.
	var old: Array = _trail[0]
	var at: Vector3 = old[0] + old[1] * (_trail.size() - 1) * GameConfig.DT
	var zone := HitZones.chest(c.low, view.cfg) if c.chest else HitZones.head(c.low, view.cfg)
	var to := at + zone - view.state.eyes(view.cfg)
	var flat := maxf(Vector2(to.x, to.z).length(), 0.5)
	var k := GameConfig.DT / ERROR_TIME
	_drift += Vector2(_rng.randfn(), _rng.randfn()) * sqrt(2.0 * k) - _drift * k
	_wrong += (_drift - _wrong) * GameConfig.DT / SMOOTH_TIME
	_flick = move_toward(_flick, 0.0, FLICK * GameConfig.DT * 2.0)
	var steady := lerpf(1.0, 1.0 / sqrt(view.cfg.weapons[view.state.weapon].zoom), WeaponSim.aim_amount(view.state, view.cfg))
	var wrong := _wrong * _skill.error * (1.0 + _flick) * steady
	var side := Vector3(to.z, 0, -to.x) / flat # Verso cui cresce lo yaw.
	var lead: Vector3 = old[1] - Vector3(view.state.vel.x, 0, view.state.vel.z)
	_turn(atan2(-to.x, -to.z) + wrong.x * DEG, atan2(to.y, flat) + wrong.y * 0.7 * DEG,
			Vector2(lead.dot(side) / flat / DEG, 0.0), view.state.recoil * _skill.recoil, 1.0)


## Guarda verso una direzione senza un bersaglio: più calmo.
func gaze(view: BotView, dir: Vector3, ease := 0.6) -> void:
	_target = 0
	if dir.length_squared() < 1e-6:
		dir = forward()
	_turn(atan2(-dir.x, -dir.z), atan2(dir.y, Vector2(dir.x, dir.z).length()), Vector2.ZERO, view.state.recoil * _skill.recoil, ease)


func _turn(to_yaw: float, to_pitch: float, lead: Vector2, recoil: Vector2, ease: float) -> void:
	var diff := Vector2(angle_difference(yaw, to_yaw), to_pitch - pitch) / DEG - recoil
	off = diff.length()
	var top := _skill.turn * ease
	_vel = _vel.move_toward((lead + diff * GAIN * ease).limit_length(top), top * GameConfig.DT / ACCEL_TIME)
	_vel = _vel.limit_length(_skill.turn * 0.995) # Il margine copre l'arrotondamento dei comandi.
	yaw = fposmod(yaw + _vel.x * DEG * GameConfig.DT, TAU)
	pitch = clampf(pitch + _vel.y * DEG * GameConfig.DT, -1.5, 1.5)


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


## Direzione del mondo nelle coordinate del comando.
func local(dir: Vector3) -> Vector2:
	var f := forward()
	return Vector2(dir.dot(Vector3(-f.z, 0, f.x)), dir.dot(f))
