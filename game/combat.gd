class_name Combat
extends RefCounted
## Colpi sul server: storico delle pose e ricerca di chi viene colpito.

## Aggiornamenti da conservare per tornare indietro di REWIND_MAX, più uno.
const TRACK := int(GameConfig.REWIND_MAX * GameConfig.TICK_RATE) / GameConfig.SNAPSHOT_EVERY + 2


## Posizione e corpo di un giocatore a un passo del server.
class Pose:
	var tick := 0
	var pos := Vector3.ZERO
	var low := false
	var teleports := 0

	static func of(p: GameServer.Player, at: int) -> Pose:
		var o := Pose.new()
		o.tick = at
		o.pos = p.state.pos
		o.low = p.state.low()
		o.teleports = p.state.teleports
		return o


var world: SimWorld
var cfg: GameConfig


func _init(world_: SimWorld, cfg_: GameConfig) -> void:
	world = world_
	cfg = cfg_


## Da chiamare quando si invia un aggiornamento: i client interpolano tra le stesse pose.
func record(p: GameServer.Player, tick: int) -> void:
	p.track.append(Pose.of(p, tick))
	if p.track.size() > TRACK:
		p.track.pop_front()


## Posa mostrata ai client all'istante `at`, calcolata come GameClient.remote_view().
func pose_at(p: GameServer.Player, at: float, now: int) -> Pose:
	var b := Pose.of(p, now)
	for i in range(p.track.size() - 1, -1, -1):
		var a: Pose = p.track[i]
		if at >= b.tick:
			return b
		if at >= a.tick:
			var near := b if at >= (a.tick + b.tick) * 0.5 else a
			var out := Pose.new()
			out.low = near.low
			out.teleports = near.teleports
			out.pos = near.pos if a.teleports != b.teleports else a.pos.lerp(b.pos, (at - a.tick) / float(b.tick - a.tick))
			return out
		b = a
	return b


## Vittime di un colpo sparato vedendo il mondo all'istante `at`: una Protocol.Hit ciascuna, con
## `victim`, `damage` e `head`. Segna in `shot.hits` i pallini andati a segno.
func resolve(shot: Shot, at: float, players: Dictionary, now: int) -> Array[Protocol.Hit]:
	var hits: Array[Protocol.Hit] = []
	var w := cfg.weapons[shot.weapon]
	var axis := Basis.from_euler(Vector3(shot.pitch, shot.yaw, 0)) * Vector3.FORWARD
	var widen := tan(deg_to_rad(shot.spread))
	var targets := [] ## [id, piedi, basso]: solo chi può trovarsi nel cono.
	for id: int in players:
		var p: GameServer.Player = players[id]
		if id == shot.player or p.state.dead or p.protection > 0:
			continue
		var pose := pose_at(p, at, now)
		if pose.teleports != p.state.teleports:
			continue # Dov'era prima di ricomparire.
		var to := pose.pos + Vector3(0, 0.9, 0) - shot.origin
		var along := to.dot(axis)
		if along < -1.0 or along > WeaponDef.RANGE + 1.0:
			continue
		if (to - axis * along).length() <= 1.0 + maxf(along, 0.0) * widen * 1.1:
			targets.append([id, pose.pos, pose.low])
	if targets.is_empty():
		return hits
	for k in w.pellets:
		var dir := shot.direction(k)
		var best := Vector2(WeaponDef.RANGE, 0)
		var victim := 0
		for t: Array in targets:
			var h := HitZones.hit(shot.origin, dir, t[1], t[2], cfg)
			if h.x < best.x:
				best = h
				victim = t[0]
		if victim == 0 or not world.ray(shot.origin, shot.origin + dir * best.x).is_empty():
			continue
		shot.hits |= 1 << k
		var hit: Protocol.Hit = null
		for other in hits:
			if other.victim == victim:
				hit = other
		if hit == null:
			hit = Protocol.Hit.new()
			hit.tick = shot.tick
			hit.victim = victim
			hit.weapon = shot.weapon
			hit.number = shot.number
			hits.append(hit)
		hit.damage += w.damage_at(best.x, best.y > 0.0)
		hit.head = hit.head or best.y > 0.0
	return hits
