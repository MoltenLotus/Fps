class_name MixedDriver
extends RefCounted
## Produce comandi di movimento misto ripetibili (seme fisso): corsa, sprint, salti,
## jetpack, scivolate, corse sui muri e cambi di direzione.

const ROUTES := [
	[Vector3(-13, 0, -8.45), Vector3(13, 0, -8.45)], [Vector3(13, 0, -5.55), Vector3(-13, 0, -5.55)],
	[Vector3(-22, 0, 13.5), Vector3(-6, 0, 13.5)], [Vector3(-4, 0, 9.5), Vector3(7, 0, 9.5)],
	[Vector3(-14, 0, 0), Vector3(16, 0, 0)], [Vector3(-21, 0, 1), Vector3(-10, 0, 7)],
	[Vector3(19, 0, 5), Vector3(24, 0, -1)], [Vector3(28.5, 0, 12), Vector3(28.5, 0, -12)],
	[Vector3(10, 0, 12), Vector3(18, 0, 12)], [Vector3(-10, 0, -11), Vector3(20, 0, -11)],
]

var rng := RandomNumberGenerator.new()
var yaw := 0.0
var modes := {} ## Passi trascorsi in ogni stato, per verificare la varietà.
var _route: Array = []
var _leg := 0
var _leg_ticks := 0
var _action := 0
var _action_left := 0
var _strafe := 0.0
var _mark := Vector3.INF


func _init(seed_: int) -> void:
	rng.seed = seed_


func next(s: PlayerState) -> PlayerCmd:
	var key := "jet" if s.jet_on else str(PlayerState.Mode.keys()[s.mode])
	modes[key] = modes.get(key, 0) + 1
	_leg_ticks += 1
	if _leg_ticks % 60 == 0:
		if s.pos.distance_to(_mark) < 0.8:
			_route = [] # Contro un ostacolo: cambia percorso.
		_mark = s.pos
	if _route.is_empty() or _leg >= _route.size() or _leg_ticks > 480:
		_route = ROUTES[rng.randi() % ROUTES.size()]
		_leg = 0
		_leg_ticks = 0
	var to: Vector3 = _route[_leg] - s.pos
	to.y = 0
	if to.length() < 1.5:
		_leg += 1
		_leg_ticks = 0
	var want := atan2(-to.x, -to.z)
	if s.mode != PlayerState.Mode.WALL:
		yaw += clampf(angle_difference(yaw, want), -0.12, 0.12) + rng.randf_range(-0.01, 0.01)
	if _action_left <= 0:
		_action = rng.randi() % 8
		_action_left = rng.randi_range(20, 70)
		_strafe = rng.randf_range(-0.4, 0.4) if rng.randf() < 0.3 else 0.0
	_action_left -= 1
	var move := Vector2(_strafe, 1.0)
	var b := PlayerCmd.SPRINT
	match _action:
		0: b = 0
		1: b |= PlayerCmd.JUMP if _action_left % 25 == 10 else 0
		2, 3: b |= PlayerCmd.JUMP if _action_left % 40 in [39, 38] or _action_left % 40 < 24 and _action_left % 40 > 4 else 0
		4: b |= PlayerCmd.CROUCH if _action_left < 45 else 0
		5: # Salto e, in volo, tocco di "abbassati": scivolata all'atterraggio.
			b |= PlayerCmd.JUMP if _action_left % 30 == 15 else 0
			b |= PlayerCmd.CROUCH if _action_left % 30 in [3, 4] else 0
		6: move = Vector2(rng.randf_range(-1, 1), -0.5) if _action_left < 10 else move
	if s.mode == PlayerState.Mode.WALL:
		b = PlayerCmd.SPRINT | (PlayerCmd.JUMP if s.wall_ticks > 30 + (_leg_ticks % 40) else 0)
	return PlayerCmd.make(move, yaw, sin(_leg_ticks * 0.02) * 0.4, b)
