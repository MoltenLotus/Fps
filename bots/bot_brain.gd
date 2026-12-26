class_name BotBrain
extends RefCounted
## Cervello di un bot. Il server gli chiede un comando a ogni passo e lo esegue con la stessa
## simulazione dei giocatori. Conosce il mondo SOLO attraverso la BotView che riceve.
## Qui si decide che cosa fare; come farlo sta in BotNav, BotFight e BotAim.

enum Difficulty { EASY, NORMAL, HARD }

const HURT_LOOK := 50 ## Passi per cui ci si gira verso chi ha colpito.
const NOISE_FRESH := 60
const RELOAD_CALM := 45 ## Passi senza nemici in vista prima di ricaricare un caricatore non vuoto.

var difficulty := Difficulty.NORMAL
var rng := RandomNumberGenerator.new() ## Unica fonte di caso ammessa: rende la partita ripetibile.

var _skill: BotSkill
var _aim: BotAim
var _nav: BotNav
var _fight: BotFight
var _life := -1
var _target := 0
var _last_fight := -100000
var _heard := 0 ## Ultimo sparo a cui si è già pensato.
var _hunting := false
var _hiding_until := 0
var _habit := 14.0 ## Distanza a cui si aspetta il prossimo scontro: decide l'arma in viaggio.
var _errand: ArenaRoutes.Link ## Passaggio scelto nel giro: dopo uno scontro si riprende.
var _done := {} ## Link.id -> volte che lo si è già percorso nel giro.
var _detour := false ## Manovra intrapresa durante uno scontro.
var _detour_at := 0
var _wander := 0.0 ## Occhiate di lato, in radianti.
var _wander_to := 0.0


## Punto unico in cui il server crea i cervelli.
static func create(difficulty_: Difficulty, seed_: int) -> BotBrain:
	var b := BotBrain.new()
	b.difficulty = difficulty_
	b.rng.seed = seed_
	b._skill = BotSkill.new(difficulty_, b.rng)
	b._aim = BotAim.new(b._skill, b.rng)
	b._nav = BotNav.new(b.rng)
	b._fight = BotFight.new(b._skill, b.rng)
	return b


## Chiamato una volta per passo, anche da morti o a partita finita (il comando allora non conta).
## `seq` e `shown` del comando li riempie il server.
func think(view: BotView) -> PlayerCmd:
	var s := view.state
	if s.dead or s.frozen or view.lives != _life:
		_life = view.lives
		_target = 0
		_hiding_until = 0
		_hunting = false
		_detour = false
		_habit = [7.0, 14.0, 14.0, 14.0, 30.0][rng.randi() % 5]
		_nav.reset()
		if s.dead or s.frozen:
			return PlayerCmd.make(Vector2.ZERO, _aim.yaw, _aim.pitch, 0)
	var c := _choose_target(view)
	if c != null:
		_last_fight = view.tick
	var m := _decide_move(view, c)
	var buttons := _look_and_shoot(view, c, m)
	var weapon := 0
	if not m.locked:
		weapon = _fight.pick_weapon(view, c.pos.distance_to(s.pos) if c != null else _habit, c != null)
		if _wants_reload(view, c):
			buttons |= PlayerCmd.RELOAD
	return _command(view, m, buttons, weapon)


# --- Bersaglio ---

## Nemico in vista da abbastanza tempo per averlo notato. Si cambia solo per uno ben più vicino.
func _choose_target(view: BotView) -> BotView.Contact:
	var best: BotView.Contact = null
	var best_d := INF
	for c: BotView.Contact in view.visible_contacts():
		if view.tick - c.since < _skill.reaction:
			continue
		var d := c.pos.distance_to(view.state.pos) * (0.65 if c.id == _target else 1.0) * (1.5 if c.shielded else 1.0)
		if d < best_d:
			best_d = d
			best = c
	if best != null:
		_target = best.id
	return best


## Il nemico più recente tra quelli ricordati ma non in vista.
func _remembered(view: BotView) -> BotView.Contact:
	var best: BotView.Contact = null
	for c: BotView.Contact in view.contacts.values():
		if not c.visible and c.seen - c.since >= _skill.reaction and (best == null or c.seen > best.seen):
			best = c
	return best


# --- Dove andare ---

func _decide_move(view: BotView, c: BotView.Contact) -> BotMove:
	if _nav.stuck(view, c != null):
		return _nav.break_free(view)
	if _nav.busy(view.state):
		return _nav.step(view)
	if c != null:
		_hunting = false
		if view.tick < _hiding_until and _nav.active:
			return _nav.step(view)
		if _needs_cover(view) and _nav.hide_from(view, c.pos + Vector3(0, 1.6, 0)):
			_hiding_until = view.tick + 150
			return _nav.step(view)
		# Ogni tanto si sfrutta l'arena anche sotto tiro: una piattaforma, un muro, il cunicolo.
		if view.tick >= _detour_at:
			_detour_at = view.tick + rng.randi_range(90, 240)
			_detour = rng.randf() < _skill.agility * 0.5 and _take_detour(view)
		if _detour and _nav.active:
			_mark_errand()
			return _nav.step(view)
		_detour = false
		_nav.stop()
		return _fight.move(view, c)
	_detour = false
	_react(view)
	if not _nav.active:
		_hunting = false
		_patrol(view)
	_mark_errand()
	return _nav.step(view)


## Passaggio imboccato: riuscito o no, poi se ne sceglie un altro.
func _mark_errand() -> void:
	if _errand != null and _nav.link == _errand:
		_done[_errand.id] = _done.get(_errand.id, 0) + 1
		_errand = null


## Il passaggio che si voleva già raggiungere, se è vicino; altrimenti uno a portata di mano.
func _take_detour(view: BotView) -> bool:
	if _errand == null:
		_pick_errand(view)
	if _errand != null and _errand.a.distance_to(view.state.pos) < 16.0:
		return _nav.go_through(view, _errand)
	return _nav.go_through_near(view, 7.0)


## A caricatore vuoto o con poca vita chi è prudente cerca riparo.
func _needs_cover(view: BotView) -> bool:
	if view.tick < _hiding_until + 300:
		return false
	return view.state.reload > 30 or (view.hp < 40 and rng.randf() > _skill.courage and view.tick - view.hurt_at < 3)


## Nemico perso di vista o sparo sentito: si va a vedere.
func _react(view: BotView) -> void:
	var seen := _remembered(view)
	if seen != null and not _hunting and view.tick - seen.seen < 12 and view.tick >= _hiding_until:
		_hunting = view.hp > 60 * (1.0 - _skill.courage) and _nav.go_to(view, seen.pos + seen.vel * 0.4)
	elif seen == null and view.noise_at > _heard and view.tick - view.noise_at < NOISE_FRESH and not _hunting:
		_heard = view.noise_at + 240
		if rng.randf() < _skill.courage:
			_hunting = _nav.go_to(view, view.noise)


## Senza notizie di nemici si gira l'arena, passando spesso per muri, piattaforme e cunicoli.
## Un giro interrotto da uno scontro, o dalla morte, si riprende da dove si è.
func _patrol(view: BotView) -> void:
	if _errand == null and rng.randf() < 0.75:
		_pick_errand(view)
	if _errand != null and _nav.go_through(view, _errand):
		return
	_errand = null
	_nav.go_to_point(view, rng.randi() % view.routes.points.size())


## Prima il tipo di passaggio, così nessuno resta raro, poi quale: meglio vicino, e meglio dove non
## si è ancora stati. Chi ha scelto un'arma da lontano va in alto.
func _pick_errand(view: BotView) -> void:
	var kind := ArenaRoutes.Kind.JET if _habit > 20.0 else rng.randi_range(ArenaRoutes.Kind.JET, ArenaRoutes.Kind.CLIMB)
	var best := INF
	for l in view.routes.passages:
		var cost: float = l.a.distance_to(view.state.pos) + _done.get(l.id, 0) * 40.0 + rng.randf() * 25.0
		if l.kind == ArenaRoutes.Kind.CLIMB and l.b.y > l.a.y:
			cost -= 60.0 # I muretti si scavalcano già per strada, sulle casse si sale solo apposta.
		if l.kind == kind and cost < best:
			best = cost
			_errand = l


# --- Sguardo, armi, comando ---

func _look_and_shoot(view: BotView, c: BotView.Contact, m: BotMove) -> int:
	if m.locked:
		_aim.gaze(view, m.look, 1.0)
		return 0
	if c != null:
		_aim.track(view, c)
		return _fight.trigger(view, c, _aim.off)
	if view.tick - view.hurt_at < HURT_LOOK and view.tick - view.hurt_at >= _skill.reaction / 2:
		_aim.gaze(view, view.hurt_from, 1.0)
		return 0
	var seen := _remembered(view)
	if seen != null and view.tick - seen.seen < 60:
		_aim.gaze(view, seen.pos + Vector3(0, 1.2, 0) - view.state.eyes(view.cfg), 0.9)
		return 0
	# In viaggio si guarda avanti, con qualche occhiata di lato.
	if view.tick % 40 == view.id * 5:
		_wander_to = rng.randf_range(-0.5, 0.5) if rng.randf() < 0.5 else 0.0
	_wander = lerpf(_wander, _wander_to, 0.06)
	_aim.gaze(view, m.look.rotated(Vector3.UP, _wander))
	return 0


## A metà caricatore o meno si ricarica, ma solo quando non c'è nessuno in vista.
func _wants_reload(view: BotView, c: BotView.Contact) -> bool:
	var s := view.state
	return c == null and view.tick - _last_fight > RELOAD_CALM and s.reload == 0 and s.draw == 0 \
			and s.prev_buttons & PlayerCmd.RELOAD == 0 \
			and s.ammo(view.cfg) < view.cfg.weapons[s.weapon].magazine * 0.7


func _command(view: BotView, m: BotMove, buttons: int, weapon: int) -> PlayerCmd:
	var local := _aim.local(m.dir)
	if m.sprint and local.y > 0.0 and absf(local.x) <= local.y:
		buttons |= PlayerCmd.SPRINT
	if m.jump:
		buttons |= PlayerCmd.JUMP
	if m.crouch:
		buttons |= PlayerCmd.CROUCH
	return PlayerCmd.make(local, _aim.yaw, _aim.pitch, buttons, weapon)
