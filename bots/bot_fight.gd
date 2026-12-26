class_name BotFight
extends RefCounted
## Combattimento: scelta dell'arma, movimento attorno al bersaglio, quando premere il grilletto.
## Delle armi legge solo i dati di WeaponDef: una quarta arma non richiede modifiche.

const MODE := PlayerState.Mode
const EASY_RANGE := 10.0 ## Metri a cui si mira comodi senza zoom.
const BODY := 0.32
const SWITCH_GAIN := 1.35 ## Un'altra arma deve convenire di almeno tanto.
const SWITCH_REST := 90
const PROBE_EVERY := 5
enum Stunt { NONE, JUMP, JET, SLIDE }

var _skill: BotSkill
var _rng: RandomNumberGenerator
var _side := 1.0
var _side_until := 0
var _wall := Vector3.ZERO ## Normale dell'ostacolo appena incontrato.
var _stunt := Stunt.NONE
var _stunt_until := 0
var _next_stunt := 0
var _burst := 0 ## Colpi rimasti nella raffica.
var _rest_until := 0
var _shots := 0
var _calm_since := 0 ## Da quando il mirino è sul bersaglio.
var _on_target := false
var _switched_at := -100000


func _init(skill: BotSkill, rng: RandomNumberGenerator) -> void:
	_skill = skill
	_rng = rng


# --- Arma ---

## Distanza a cui un'arma rende meglio.
static func comfort(w: WeaponDef) -> float:
	return minf(EASY_RANGE * w.zoom, w.near if w.damage_far < w.damage else WeaponDef.RANGE)


## Quanto conviene un'arma a una distanza: danni al secondo, cono sul bersaglio e distanza comoda.
static func worth(w: WeaponDef, d: float) -> float:
	d = maxf(d, 1.0)
	var on_body := minf(1.0, rad_to_deg(atan(BODY / d)) / maxf(w.spread_aim, 0.2))
	var fit := 1.0 / (1.0 + absf(log(d / maxf(comfort(w), 1.0))))
	return w.damage_at(d, false) * w.pellets * on_body * fit / maxf(w.interval, 0.25)


## Arma da impugnare ora (indice + 1), 0 per tenere quella in mano.
func pick_weapon(view: BotView, d: float, fighting: bool) -> int:
	var s := view.state
	if s.draw > 0 or view.tick - _switched_at < SWITCH_REST and s.ammo(view.cfg) > 0:
		return 0
	var best := s.weapon
	var best_worth := 0.0
	for i in view.cfg.weapons.size():
		var v := worth(view.cfg.weapons[i], d) * _skill.tastes[i]
		if fighting and s.ammo(view.cfg, i) == 0:
			v *= 0.15 # Meglio un'altra arma che ricaricare in faccia al nemico.
		if i == s.weapon:
			v *= SWITCH_GAIN
		if v > best_worth:
			best_worth = v
			best = i
	if best == s.weapon:
		return 0
	_switched_at = view.tick
	return best + 1


# --- Movimento ---

func move(view: BotView, c: BotView.Contact) -> BotMove:
	var s := view.state
	var to := c.pos - s.pos
	to.y = 0
	var d := to.length()
	var ahead := to / d if d > 0.1 else Vector3.FORWARD
	var want := comfort(view.cfg.weapons[s.weapon])
	if view.tick >= _side_until:
		_side_until = view.tick + _rng.randi_range(22, 70)
		_side = -_side if _rng.randf() < 0.75 else _side
	var radial := clampf((d - want) / want * 1.6, -1.0, 1.0)
	if absf(radial) < 0.3:
		radial = 0.0
	var dir := (ahead.cross(Vector3.UP) * _side + ahead * radial).normalized()
	if (view.tick + view.id) % PROBE_EVERY == 0:
		_probe(view, dir)
	if _wall != Vector3.ZERO and dir.dot(_wall) < 0.0:
		dir = (dir - _wall * dir.dot(_wall) + _wall * 0.3).normalized()
	var m := BotMove.new(dir)
	m.look = Vector3.ZERO
	_do_stunt(view, m, ahead, d)
	return m


## Ostacolo vicino, o bordo di una posizione alta: si inverte il lato e ci si stacca.
func _probe(view: BotView, dir: Vector3) -> void:
	_wall = Vector3.ZERO
	var s := view.state
	if s.mode == MODE.GROUND and s.pos.y > 1.5:
		var at := s.pos + dir * 1.2
		if view.world.ray(at + Vector3(0, 0.3, 0), at - Vector3(0, 1.0, 0)).is_empty():
			_wall = -dir
	elif view.world.sweep(view.state.pos + Vector3(0, view.cfg.step_height + 0.02, 0), dir * 1.3, view.state.low()):
		var n := view.world.result.get_collision_normal(view.world.blocking_index(dir))
		_wall = Vector3(n.x, 0, n.z).normalized()
	if _wall != Vector3.ZERO and _side_until - view.tick < 60:
		_side = -_side
		_side_until = view.tick + 60


## Salti, spinte e scivolate a intervalli irregolari, più fitti per i bot più abili.
func _do_stunt(view: BotView, m: BotMove, ahead: Vector3, d: float) -> void:
	var s := view.state
	if _next_stunt == 0:
		_next_stunt = view.tick + _pause()
	if view.tick >= _next_stunt and _stunt == Stunt.NONE and s.mode == MODE.GROUND:
		var roll := _rng.randf()
		_stunt = Stunt.JUMP
		if roll < 0.35 and s.fuel > 0.5:
			_stunt = Stunt.JET
		elif roll < 0.7 and d > 5.0 and s.slide_cooldown == 0:
			_stunt = Stunt.SLIDE
		_stunt_until = view.tick + (40 if _stunt == Stunt.SLIDE else _rng.randi_range(35, 62))
		m.jump = _stunt != Stunt.SLIDE
	elif _stunt != Stunt.NONE and view.tick >= _stunt_until:
		_stunt = Stunt.NONE
		_next_stunt = view.tick + _pause()
	if _stunt == Stunt.JET:
		m.jump = m.jump or s.jet_on or s.mode == MODE.AIR and s.vel.y < 2.5 and s.vel.y > 0.0
	elif _stunt == Stunt.SLIDE and s.mode != MODE.SLIDE:
		# In diagonale, così si resta in sprint senza perdere di vista il bersaglio.
		m.dir = (ahead * 1.5 + ahead.cross(Vector3.UP) * _side).normalized()
		m.sprint = true
		m.crouch = s.sprinting and s.horizontal_speed() > view.cfg.slide_min_speed + 0.1
		if s.slide_cooldown > 0: # Già fatta.
			_stunt_until = view.tick


func _pause() -> int:
	return int(_rng.randf_range(60, 200) / _skill.agility)


## Lo sprint verso la scivolata chiede le mani libere.
func holds_fire() -> bool:
	return _stunt == Stunt.SLIDE


# --- Grilletto ---

## Pulsanti di mira e sparo per un nemico in vista. `off`: gradi tra sguardo e punto voluto.
func trigger(view: BotView, c: BotView.Contact, off: float) -> int:
	var s := view.state
	var w := view.cfg.weapons[s.weapon]
	var d := c.pos.distance_to(s.pos)
	if s.shots != _shots:
		_burst -= 1
		_shots = s.shots
		if _burst <= 0:
			_burst = int(_rng.randf_range(_skill.burst.x, _skill.burst.y))
			_rest_until = view.tick + int(_skill.rest * _rng.randf_range(0.6, 1.5) * 60.0) if w.automatic else 0
	if holds_fire() and s.mode != MODE.SLIDE or s.draw > 0 or s.reload > 0:
		_on_target = false
		return 0
	var aims := w.zoom >= 2.0 or d > comfort(w) * 0.9
	var b := PlayerCmd.AIM if aims else 0
	var size := rad_to_deg(atan(BODY / maxf(d, 0.5)))
	var ok := off < (size if w.zoom >= 2.0 else size + 1.2) and not c.shielded
	if ok and not _on_target:
		_calm_since = view.tick + (int(_rng.randf_range(4, 18)) if w.zoom >= 2.0 else 0)
	_on_target = ok
	if not ok or view.tick < _calm_since or view.tick < _rest_until or worth(w, d) < 4.0:
		return b
	if w.zoom >= 2.0 and s.aim < w.aim_ticks:
		return b
	if s.sprinting and s.mode == MODE.GROUND:
		return PlayerCmd.AIM # Prima si alza l'arma.
	if _ready(s) and (w.automatic or s.prev_buttons & PlayerCmd.FIRE == 0):
		b |= PlayerCmd.FIRE
	return b


## Il colpo partirebbe nel prossimo passo: una pressione prenotata potrebbe partire quando il nemico
## non c'è più. Una raffica già iniziata invece si tiene.
func _ready(s: PlayerState) -> bool:
	return s.raise <= 1 and s.climb == PlayerState.Climb.NONE \
			and (s.prev_buttons & PlayerCmd.FIRE != 0 or s.cool >> s.weapon * 8 & 0xFF <= 1)
