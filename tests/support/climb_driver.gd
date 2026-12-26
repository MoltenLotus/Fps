class_name ClimbDriver
extends RefCounted
## Va avanti e indietro sui quattro ostacoli dell'arena, scavalcando e arrampicandosi, con comandi
## ripetibili (seme fisso): andature, angoli e momenti della pressione diversi.

const LEGS := [
	[Vector3(-11.8, 0, 5), Vector3(-6.2, 0, 5)], [Vector3(-6.2, 0, 5), Vector3(-11.8, 0, 5)],
	[Vector3(12.4, 0, 17), Vector3(18, 0, 17)], [Vector3(18, 0, 17), Vector3(12.4, 0, 17)],
	[Vector3(4.4, 0, 4.5), Vector3(8, 1.5, 4.5)], [Vector3(-10.5, 0, 6.6), Vector3(-10.5, 1.8, 10)],
	[Vector3(8, 0, 1.4), Vector3(8, 1.5, 4.5)], [Vector3(-7.2, 0, 10), Vector3(-10.5, 1.8, 10)],
]

var rng := RandomNumberGenerator.new()
var leg := 0
var yaw := 0.0
var _ticks := 0
var _press_at := 0.0
var _buttons := 0
var _pressed := 0
var _sway := 0.0


func _init(seed_: int, leg_: int) -> void:
	rng.seed = seed_
	leg = leg_ % LEGS.size()
	start()


func start() -> Vector3:
	_ticks = 0
	_pressed = 0
	_press_at = rng.randf_range(0.05, 0.9)
	_buttons = PlayerCmd.SPRINT if rng.randf() < 0.6 else 0
	_sway = rng.randf_range(-0.25, 0.25)
	return LEGS[leg][0] + Vector3(0, 0.01, 0)


## Vero quando il tratto è finito: chi guida rimette il giocatore all'inizio del prossimo.
func done(s: PlayerState) -> bool:
	return _ticks > 130 or (_pressed > 0 and s.climb == PlayerState.Climb.NONE and _ticks > _pressed + 45)


func next(s: PlayerState) -> PlayerCmd:
	_ticks += 1
	var to: Vector3 = LEGS[leg][1] - s.pos
	yaw = atan2(-to.x, -to.z) + _sway
	if Vector2(to.x, to.z).length() < 0.5:
		return PlayerCmd.make(Vector2.ZERO, yaw, 0.0, 0)
	var box: Dictionary = ArenaData.pieces().filter(func(p: Dictionary) -> bool: return p.kind in ["low_wall", "crate"])[[0, 0, 1, 1, 2, 3, 2, 3][leg]] if _pressed == 0 else {}
	if _pressed == 0:
		var away: Vector3 = (s.pos - box.pos).abs() - box.size * 0.5
		if maxf(away.x, away.z) - 0.4 < _press_at:
			_pressed = _ticks
	return PlayerCmd.make(Vector2(0, 1), yaw, 0.0, _buttons | (PlayerCmd.JUMP if _pressed > 0 and _ticks < _pressed + 20 else 0))
