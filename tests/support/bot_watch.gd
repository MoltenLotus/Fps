class_name BotWatch
extends RefCounted
## Osserva una partita di soli bot e raccoglie le misure di R28.

const EVERY := 6 ## Passi tra due campioni di posizione.
const WIDTH := 2.0 ## Un cerchio di raggio 1 m non è più largo di così in nessuna direzione.
const AXES: Array[Vector2] = [Vector2(1, 0), Vector2(0, 1), Vector2(0.70711, 0.70711), Vector2(0.70711, -0.70711)]


class Tally:
	var jets := 0
	var slides := 0
	var walls := 0
	var vaults := 0
	var ups := 0
	var jets_fighting := 0 ## Con un nemico in vista.
	var slides_fighting := 0
	var jumps_fighting := 0
	var kills := 0
	var was_jet := false
	var was_mode := 0
	var was_climb := 0
	var was_buttons := 0
	var was_shots := 0
	var trail: Array = [] ## [posizione, nemici in vista] dal più vecchio.


var server: GameServer
var tallies := {} ## id -> Tally
var zones := {} ## Zona -> primo passo in cui qualcuno la visita.
var still := 0.0 ## Permanenza più lunga in un cerchio di 1 m senza nemici in vista, secondi.
var still_any := 0.0 ## La stessa, in ogni caso.
var outside := 0
var bad_reloads := 0 ## Ricariche chieste con un nemico già notato in vista.
var weapon_shots := {}
var ticks := 0
var trace := PackedInt64Array() ## Impronta di ogni passo.


func _init(difficulty: BotBrain.Difficulty, seed_: int) -> void:
	server = GameServer.new([] as Array[Transport], 7, difficulty, seed_)
	server.cfg.kills_to_win = 10000 # Una sola partita lunga dieci minuti.


func run(n: int) -> void:
	for i in n:
		server.tick()
		ticks += 1
		var print_ := 0
		for id: int in server.players:
			var p: GameServer.Player = server.players[id]
			print_ = hash([print_, p.state.pos, p.state.vel, p.last_cmd.yaw, p.last_cmd.pitch, p.last_cmd.buttons, p.state.shots, p.hp, p.score.kills])
			_note(p, tallies.get_or_add(id, Tally.new()))
		trace.append(print_)


func _note(p: GameServer.Player, t: Tally) -> void:
	var s := p.state
	var fighting := not p.view.visible_contacts().is_empty()
	var pressed := p.last_cmd.buttons & ~t.was_buttons
	t.was_buttons = p.last_cmd.buttons
	t.kills = p.score.kills
	if s.jet_on and not t.was_jet:
		t.jets += 1
		t.jets_fighting += int(fighting)
	if s.mode != t.was_mode:
		t.slides += int(s.mode == PlayerState.Mode.SLIDE)
		t.slides_fighting += int(s.mode == PlayerState.Mode.SLIDE and fighting)
		t.walls += int(s.mode == PlayerState.Mode.WALL)
		t.jumps_fighting += int(fighting and s.mode == PlayerState.Mode.AIR and s.vel.y > 5.0)
	if s.climb != t.was_climb:
		t.vaults += int(s.climb == PlayerState.Climb.VAULT)
		t.ups += int(s.climb == PlayerState.Climb.UP)
	t.was_climb = s.climb
	t.was_jet = s.jet_on
	t.was_mode = s.mode
	if pressed & PlayerCmd.RELOAD:
		bad_reloads += int(p.view.visible_contacts().any(func(c: BotView.Contact) -> bool:
			return p.view.tick - c.since >= p.brain._skill.reaction))
	if s.shots != t.was_shots:
		t.was_shots = s.shots
		weapon_shots[s.weapon] = weapon_shots.get(s.weapon, 0) + 1
	if s.dead or s.frozen:
		t.trail.clear()
		return
	outside += int(absf(s.pos.x) > ArenaData.HALF_X or absf(s.pos.z) > ArenaData.HALF_Z or s.pos.y < -0.1 or s.pos.y > ArenaData.CEILING)
	var zone := _zone(s)
	if zone != "" and not zones.has(zone):
		zones[zone] = ticks
	if ticks % EVERY == 0:
		t.trail.append([Vector2(s.pos.x, s.pos.z), fighting])
		if t.trail.size() > 100:
			t.trail.pop_front()
		_measure(t)


## Ripercorre la traccia all'indietro finché sta in un cerchio di raggio 1 m.
func _measure(t: Tally) -> void:
	var lo := [INF, INF, INF, INF]
	var hi := [-INF, -INF, -INF, -INF]
	var alone := true
	var n := 0
	for i in range(t.trail.size() - 1, -1, -1):
		for k in 4:
			var v: float = t.trail[i][0].dot(AXES[k])
			lo[k] = minf(lo[k], v)
			hi[k] = maxf(hi[k], v)
			if hi[k] - lo[k] > WIDTH:
				return
		alone = alone and not t.trail[i][1]
		var secs := n * EVERY / 60.0
		still_any = maxf(still_any, secs)
		if alone:
			still = maxf(still, secs)
		n += 1


static func _zone(s: PlayerState) -> String:
	var p := s.pos
	if s.mode == PlayerState.Mode.GROUND and p.x > 21 and p.x < 27 and p.z > -4 and p.z < 2 and absf(p.y - 4.0) < 0.1:
		return "piattaforma media"
	if absf(p.x) < 8 and p.z > -9 and p.z < -5 and p.y < 6:
		return "corridoio"
	if p.x > -14 and p.x < -13 and p.z > 12.4 and p.z < 14.6 and p.y < 0.5:
		return "passaggio basso"
	return "suolo" if s.mode == PlayerState.Mode.GROUND and p.y < 0.1 else ""


func total(what: StringName) -> int:
	var n := 0
	for id: int in tallies:
		n += tallies[id].get(what)
	return n


func least(what: StringName) -> int:
	var n := 1 << 30
	for id: int in tallies:
		n = mini(n, tallies[id].get(what))
	return n
