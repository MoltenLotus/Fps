class_name BotNav
extends RefCounted
## Spostamenti di un bot: sceglie una strada sulla rete di ArenaRoutes e la percorre, manovre
## speciali comprese. Un passaggio che non riesce si evita per un po'; se il corpo non avanza
## più ci si libera con una mossa a caso.

const Kind := ArenaRoutes.Kind
const MODE := PlayerState.Mode
const SPEED := 7.0
const AVOID := 1800 ## Passi per cui un passaggio fallito pesa di più.
const STILL_EVERY := 20 ## Ogni quanto si controlla di essersi mossi.
const STILL_ALONE := 4 ## Controlli di fila prima di liberarsi; in combattimento si gira più stretto.
const STILL_FIGHTING := 6
const STILL_RADIUS := 1.3
enum Trick { NONE, SLIDE, HOP_SLIDE, JET }

var active := false
var link: ArenaRoutes.Link ## Tratto in corso.

var _rng: RandomNumberGenerator
var _path: Array[ArenaRoutes.Link] = []
var _goal := Vector3.ZERO
var _last_mile := false ## Finita la rete, si va dritti alla meta.
var _ticks := 0 ## Dall'inizio del tratto.
var _hold := 0
var _left_wall := false
var _airborne := false
var _trick := Trick.NONE
var _trick_ticks := 0
var _avoid := {} ## Link.id -> passo in cui torna normale.
var _marks: Array[Vector3] = [] ## Posizioni recenti.
var _free := 0 ## Passi rimasti della mossa per liberarsi.
var _free_dir := Vector3.ZERO


func _init(rng: RandomNumberGenerator) -> void:
	_rng = rng


func stop() -> void:
	active = false
	link = null
	_path.clear()


func reset() -> void:
	stop()
	_marks.clear()
	_free = 0


## In piena manovra: conviene finirla prima di cambiare idea.
func busy(s: PlayerState) -> bool:
	return active and link != null and link.kind >= Kind.JET and (_airborne or s.mode == MODE.SLIDE or _along(s) > 1.0)


# --- Scelta della strada ---

## Verso una posizione qualunque. Falso se non si sa come arrivarci.
func go_to(view: BotView, at: Vector3) -> bool:
	var r := view.routes
	var best := 0
	var best_d := INF
	for i in r.points.size():
		var d := r.points[i] - at
		var cost := d.length_squared() + absf(d.y) * 20.0
		if cost < best_d:
			best_d = cost
			best = i
	return _plan(view, best, at)


## Verso un passaggio speciale, per attraversarlo.
func go_through(view: BotView, passage: ArenaRoutes.Link) -> bool:
	if not _plan(view, passage.from, passage.b):
		return false
	_path.append(passage)
	_last_mile = false
	if link == null:
		_next(view)
	return true


## Attraversa un passaggio che parte entro `reach` metri e alla stessa quota, se c'è.
func go_through_near(view: BotView, reach: float) -> bool:
	var near := view.routes.passages.filter(func(l: ArenaRoutes.Link) -> bool:
		return l.a.distance_to(view.state.pos) < reach and _avoid.get(l.id, 0) <= view.tick)
	return not near.is_empty() and go_through(view, near[_rng.randi() % near.size()])


func go_to_point(view: BotView, index: int) -> bool:
	return _plan(view, index, view.routes.points[index])


## Punto vicino da cui `eyes` non si vede. Falso se non ce n'è.
func hide_from(view: BotView, eyes: Vector3) -> bool:
	var near: Array = []
	for i in view.routes.points.size():
		var p := view.routes.points[i]
		var d := p.distance_to(view.state.pos)
		if d > 2.0 and d < 16.0 and absf(p.y - view.state.pos.y) < 1.0:
			near.append([d + p.distance_to(eyes) * -0.3, i])
	near.sort()
	for e: Array in near.slice(0, 8):
		var p := view.routes.points[e[1]]
		if not view.world.ray(eyes, p + Vector3(0, 1.4, 0), SimWorld.LAYER_SOLID).is_empty():
			return go_to_point(view, e[1])
	return false


func _plan(view: BotView, goal: int, at: Vector3) -> bool:
	stop()
	var r := view.routes
	var start := _entry(view)
	if start < 0:
		return false
	# Dijkstra con costi un po' casuali: la stessa meta non porta sempre per la stessa strada.
	var cost := PackedFloat32Array()
	cost.resize(r.points.size())
	cost.fill(INF)
	var via: Array[ArenaRoutes.Link] = []
	via.resize(r.points.size())
	var open := {start: true}
	cost[start] = 0.0
	while not open.is_empty():
		var i := -1
		for k: int in open:
			if i < 0 or cost[k] < cost[i]:
				i = k
		open.erase(i)
		if i == goal:
			break
		for l: ArenaRoutes.Link in r.exits[i]:
			var c := cost[i] + _cost(view, l)
			if c < cost[l.to]:
				cost[l.to] = c
				via[l.to] = l
				open[l.to] = true
	if cost[goal] == INF:
		return false
	var i := goal
	while i != start:
		_path.push_front(via[i])
		i = via[i].from
	# Primo tratto: dal corpo al punto d'ingresso.
	var first := ArenaRoutes.Link.new()
	first.id = -1
	first.to = start
	first.a = view.state.pos
	first.b = r.points[start]
	first.length = Vector2(first.b.x - first.a.x, first.b.z - first.a.z).length()
	first.dir = _flat(first.b - first.a).normalized()
	_path.push_front(first)
	_goal = at
	_last_mile = true
	active = true
	_next(view)
	return true


func _cost(view: BotView, l: ArenaRoutes.Link) -> float:
	var c := l.length / SPEED * _rng.randf_range(1.0, 1.7) + 0.15
	if l.kind == Kind.JET:
		c += 0.8 if view.state.fuel > 0.6 else 2.5
	if _avoid.get(l.id, 0) > view.tick:
		c += 15.0
	return c


## Punto della rete più vicino raggiungibile in linea retta, cadendo se serve; -1 se nessuno.
func _entry(view: BotView) -> int:
	var pos := view.state.pos
	var points := view.routes.points
	var order: Array = []
	for i in points.size():
		if points[i].y < pos.y + 0.6:
			var d := points[i] - pos
			order.append([Vector2(d.x, d.z).length() + absf(d.y) * 1.5, i])
	order.sort()
	for e: Array in order.slice(0, 7):
		var to := points[e[1]]
		if not view.world.sweep(pos + Vector3(0, 0.1, 0), Vector3(to.x - pos.x, 0, to.z - pos.z), view.state.low()):
			return e[1]
	return order[0][1] if not order.is_empty() else -1


# --- Percorrere la strada ---

func _next(view: BotView) -> void:
	_ticks = 0
	_left_wall = false
	_airborne = false
	if _path.is_empty():
		link = null
		if not _last_mile or view.state.pos.distance_to(_goal) < 1.5:
			stop()
		return
	link = _path.pop_front()
	_hold = link.hold if link.hold > 0 else _rng.randi_range(18, 85)
	_trick = Trick.NONE
	_trick_ticks = 0
	if link.kind == Kind.WALK and link.length > 7.0 and _rng.randf() < 0.55:
		_trick = _rng.randi_range(Trick.SLIDE, Trick.JET) as Trick


func step(view: BotView) -> BotMove:
	var s := view.state
	if not active:
		return BotMove.new()
	_ticks += 1
	if link == null:
		return _final(view)
	if s.mode == MODE.GROUND and _reached(s):
		_next(view)
		if link == null:
			return _final(view) if active else BotMove.new()
	elif _ticks > int(link.length / 3.5 * 60.0) + 240:
		_give_up(view)
		return BotMove.new()
	match link.kind:
		Kind.JUMP:
			return _jump(s)
		Kind.JET:
			return _jet(view)
		Kind.SLIDE:
			return _slide(s)
		Kind.WALL:
			return _wall(view)
		Kind.CLIMB:
			return _climb(view)
	_shortcut(view)
	return _walk(s)


func _give_up(view: BotView) -> void:
	if link != null and link.id >= 0:
		_avoid[link.id] = view.tick + AVOID
	stop()


func _reached(s: PlayerState) -> bool:
	var d := link.b - s.pos
	var close := 0.5 if not _path.is_empty() and _path[0].kind != Kind.WALK else 1.1
	return absf(d.y) < 0.6 and d.x * d.x + d.z * d.z < close * close


func _final(view: BotView) -> BotMove:
	var to := _flat(_goal - view.state.pos)
	if to.length() < 1.2 or _ticks > 150:
		stop()
		return BotMove.new()
	return BotMove.new(to.normalized(), true)


## Se il punto dopo è già libero in linea retta, si taglia l'angolo.
func _shortcut(view: BotView) -> void:
	if _ticks % 12 != 6 or _path.is_empty() or _path[0].kind != Kind.WALK or view.state.mode != MODE.GROUND:
		return
	var next := _path[0]
	if absf(next.b.y - view.state.pos.y) > 0.1 or absf(link.b.y - view.state.pos.y) > 0.1 or next.length > ArenaRoutes.MAX_WALK:
		return
	if ArenaRoutes.walkable(view.world, view.state.pos, next.b):
		var trick := _trick
		_next(view)
		_trick = trick if trick != Trick.NONE else _trick


func _walk(s: PlayerState) -> BotMove:
	var m := BotMove.new(_flat(link.b - s.pos).normalized(), true)
	var left := _flat(link.b - s.pos).length()
	if _trick == Trick.NONE:
		return m
	# Un tocco di stile sui tratti lunghi: scivolata, salto con scivolata o spinta.
	var fast := s.horizontal_speed() > 7.0 and left > 5.0
	if _trick_ticks == 0:
		if fast and s.mode == MODE.GROUND and s.sprinting and s.slide_cooldown == 0 and s.vel.normalized().dot(m.dir) > 0.95:
			_trick_ticks = 1
			m.crouch = _trick == Trick.SLIDE
			m.jump = not m.crouch
		return m
	_trick_ticks += 1
	match _trick:
		Trick.HOP_SLIDE:
			m.crouch = s.mode == MODE.AIR and s.vel.y < -1.0
		Trick.JET:
			m.jump = s.mode == MODE.AIR and s.vel.y < 2.5 and _trick_ticks < 60 and (s.jet_on or s.fuel > 0.3)
	if _trick_ticks > 5 and s.mode == MODE.GROUND:
		_trick = Trick.NONE
	return m


func _jump(s: PlayerState) -> BotMove:
	var m := BotMove.new(_flat(link.b - s.pos).normalized(), true)
	m.jump = s.mode == MODE.GROUND and _along(s) > 0.6 and s.prev_buttons & PlayerCmd.JUMP == 0
	return m


## Salto, spinta appena prima del punto più alto, tenuta finché i piedi superano il bordo.
func _jet(view: BotView) -> BotMove:
	var s := view.state
	var m := BotMove.new(_flat(link.b - s.pos).normalized(), true)
	if s.mode == MODE.GROUND:
		if _airborne and s.pos.y > link.b.y - 0.5:
			return m # Aggrappati e saliti appena oltre il bordo: il resto è a piedi.
		if _airborne: # Ricaduti senza arrivare.
			_give_up(view)
		elif s.fuel < minf((link.b.y - link.a.y) * 0.22, 0.95):
			_give_up(view) # Carburante insufficiente: si va altrove, non si aspetta fermi.
		else:
			m.jump = s.prev_buttons & PlayerCmd.JUMP == 0
		return m
	_airborne = true
	var over := s.pos.y - link.b.y
	m.jump = over < 0.25 and (s.jet_on or s.vel.y < 2.8 and s.prev_buttons & PlayerCmd.JUMP == 0)
	return m


## Di corsa sulla linea del tratto, con un salto appena l'ostacolo è alla portata.
func _climb(view: BotView) -> BotMove:
	var s := view.state
	var c := view.cfg
	var m := BotMove.new(_line(s), true)
	var gap := link.at - _along(s) - c.radius
	m.locked = gap < 2.0 and gap > -1.0
	m.jump = s.mode == MODE.GROUND and s.prev_buttons & PlayerCmd.JUMP == 0 and gap > -c.radius \
			and gap < lerpf(c.climb_reach, c.climb_reach_fast, minf(s.horizontal_speed() / c.sprint_speed, 1.0)) - 0.1
	return m


func _slide(s: PlayerState) -> BotMove:
	var m := BotMove.new(_line(s), true)
	var x := _along(s)
	var out := link.length - link.at
	m.locked = x > link.at - 5.0 and x < out + 0.5
	if s.mode == MODE.SLIDE or x > out + 0.6:
		return m
	# Se la scivolata non parte, si passa comunque camminando abbassati.
	m.crouch = x > link.at - 1.3
	return m


func _wall(view: BotView) -> BotMove:
	var s := view.state
	var x := _along(s)
	var m := BotMove.new(_line(s), true)
	m.locked = x < link.at + 2.0 or s.mode != MODE.GROUND
	if s.mode == MODE.WALL:
		_airborne = true
		m.dir = link.dir
		m.look = link.dir
		if s.wall_ticks >= _hold and not (_left_wall and link.jet):
			m.jump = s.prev_buttons & PlayerCmd.JUMP == 0
			_left_wall = _left_wall or m.jump
	elif s.mode == MODE.GROUND or s.mode == MODE.SLIDE:
		if _airborne and s.pos.y < link.b.y - 1.0:
			_give_up(view) # Caduti nel vuoto.
		elif _airborne: # Fine della corsa: il resto è un tratto a piedi.
			m.dir = _flat(link.b - s.pos).normalized()
			m.look = m.dir
		elif x >= link.at:
			m.jump = s.prev_buttons & PlayerCmd.JUMP == 0
	else:
		_airborne = true
		var to_wall := link.side if not _left_wall else s.wall_n # Poi la parete di fronte.
		m.dir = (link.dir + to_wall * 0.25).normalized()
		if _left_wall and link.jet:
			# Si torna verso la parete per non allontanarsi, poi si brucia tutto il carburante.
			m.dir = (link.dir + (link.side if s.vel.dot(link.side) < 0.0 else Vector3.ZERO)).normalized()
			m.jump = s.vel.y <= 0.0 or s.jet_on
		m.look = link.dir
	return m


## Metri percorsi lungo il tratto.
func _along(s: PlayerState) -> float:
	return (s.pos - link.a).dot(link.dir)


## Direzione per restare sulla linea del tratto, non solo per arrivare in fondo.
func _line(s: PlayerState) -> Vector3:
	var ahead := link.a + link.dir * minf(_along(s) + 2.5, link.length + 1.0)
	return _flat(ahead - s.pos).normalized()


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


# --- Blocchi ---

## Vero se da oltre un secondo (due in combattimento) il corpo resta nello stesso posto, qualunque
## sia il motivo. Va chiamata a ogni passo: finché è vera si segue break_free().
func stuck(view: BotView, fighting: bool) -> bool:
	if _free > 0:
		return true
	if view.tick % STILL_EVERY != 0:
		return false
	_marks.append(view.state.pos)
	if _marks.size() > STILL_FIGHTING:
		_marks.pop_front()
	var n := STILL_FIGHTING if fighting else STILL_ALONE
	if _marks.size() < n:
		return false
	for p: Vector3 in _marks.slice(-n):
		if _flat(p - view.state.pos).length() > STILL_RADIUS:
			return false
	_start_free(view)
	return true


## Direzione libera più lunga tra alcune a caso.
func _start_free(view: BotView) -> void:
	_give_up(view)
	_marks.clear()
	_free = 40
	var best := -1.0
	for i in 6:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)
		view.world.sweep(view.state.pos + Vector3(0, 0.4, 0), dir * 5.0, view.state.low())
		var room := view.world.result.get_travel().length()
		if room > best:
			best = room
			_free_dir = dir


func break_free(view: BotView) -> BotMove:
	_free -= 1
	var m := BotMove.new(_free_dir, true)
	m.jump = _free == 25 and view.state.mode == MODE.GROUND
	return m
