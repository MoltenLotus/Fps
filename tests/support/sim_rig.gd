class_name SimRig
extends RefCounted
## Un giocatore in un mondo di prova, comandato passo per passo.

const J := PlayerCmd.JUMP
const C := PlayerCmd.CROUCH
const S := PlayerCmd.SPRINT
const FWD := Vector2(0, 1)
const MODE := PlayerState.Mode

var cfg := GameConfig.new()
var world: SimWorld
var sim: PlayerSim
var s := PlayerState.new()
var yaw := 0.0 ## 0 = verso -Z
var ticks := 0
var max_y := -INF
var path: Array[Vector3] = []


func _init(pieces: Array = [], at := Vector3(0, 0.01, 0)) -> void:
	var all := pieces.duplicate()
	if all.is_empty() or not all[0].get("no_floor", false):
		all.append(ArenaData.box("floor", Vector3(-200, -1, -200), Vector3(200, 0, 200)))
	world = SimWorld.new(all, cfg)
	sim = PlayerSim.new(world, cfg)
	place(at)


static func arena(at: Vector3) -> SimRig:
	var pieces := ArenaData.pieces()
	pieces[0].no_floor = true
	return SimRig.new(pieces, at)


func place(at: Vector3) -> void:
	s = PlayerState.new()
	s.pos = at
	step()
	step()
	max_y = s.pos.y
	ticks = 0


func step(move := Vector2.ZERO, buttons := 0) -> void:
	sim.step(s, PlayerCmd.make(move, yaw, 0.0, buttons))
	ticks += 1
	max_y = maxf(max_y, s.pos.y)


func run(n: int, move := Vector2.ZERO, buttons := 0) -> void:
	for i in n:
		step(move, buttons)


## Avanza finché la condizione è vera o scade il limite; true se si è avverata.
func until(cond: Callable, limit: int, move := Vector2.ZERO, buttons := 0) -> bool:
	for i in limit:
		if cond.call():
			return true
		step(move, buttons)
	return cond.call()


func face(dir: Vector3) -> void:
	yaw = atan2(-dir.x, -dir.z)


func grounded() -> bool:
	return s.mode == MODE.GROUND


## Vero se la capsula (accorciata di 1 cm) si sovrappone alla geometria.
func inside_geometry() -> bool:
	var p := PhysicsShapeQueryParameters3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = cfg.radius - 0.01
	shape.height = (cfg.crouch_height if s.crouched else cfg.stand_height) - 0.02
	p.shape = shape
	p.transform = Transform3D(Basis(), s.pos + Vector3(0, shape.height * 0.5 + 0.01, 0))
	return not world._state.intersect_shape(p, 1).is_empty()
