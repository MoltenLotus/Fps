class_name AimAssist
extends RefCounted
## Aiuto alla mira per il pad: rallenta la levetta vicino a un nemico visibile e segue in parte il
## suo spostamento. Guarda le posizioni mostrate, le stesse a cui il server riporta i bersagli, e
## non sposta mai la mira verso il nemico.

var slow := 1.0 ## Fattore per la rotazione della levetta destra.
var follow := Vector2.ZERO ## Rotazione da aggiungere (yaw, pitch), se una levetta è in uso.
var target := 0 ## Nemico agganciato, 0 = nessuno.

var _key := [] ## Bersaglio, posa e ricomparse: se cambiano, lo spostamento non è movimento.
var _last := Vector2.ZERO ## Direzione del bersaglio al fotogramma prima.


func reset() -> void:
	slow = 1.0
	follow = Vector2.ZERO
	target = 0
	_key = []


func update(client: GameClient, yaw: float, pitch: float, fraction: float, delta: float) -> void:
	slow = 1.0
	follow = Vector2.ZERO
	target = 0
	var s := client.state
	if not client.ready or client.sim == null or s.dead or s.frozen:
		_key = []
		return
	var cfg := client.cfg
	var eye := client.previous_pos.lerp(s.pos, fraction) + client.visual_offset + s.eyes(cfg) - s.pos
	var aim := -Basis.from_euler(Vector3(pitch + deg_to_rad(s.recoil.y), yaw + deg_to_rad(s.recoil.x), 0)).z
	var at := client.render_tick(fraction)
	var best := deg_to_rad(GameConfig.ASSIST_SLOW_DEG)
	var found: Protocol.RemoteView = null
	for id: int in client.remote_ids():
		var v := client.remote_view(id, at)
		if v == null or v.dead or v.protected:
			continue
		var chest := v.pos + HitZones.chest(v.low(), cfg)
		if eye.distance_to(chest) > GameConfig.ASSIST_RANGE:
			continue
		var angle := _angle(eye, aim, v, cfg)
		if angle <= best and _visible(client, eye, v):
			best = angle
			found = v
	if found == null:
		_key = []
		return
	target = found.id
	slow = GameConfig.ASSIST_SLOW
	var d := found.pos + HitZones.chest(found.low(), cfg) - eye
	var now := Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	var key := [found.id, found.teleports, found.low(), s.teleports, s.low()]
	if key == _key and best <= deg_to_rad(GameConfig.ASSIST_FOLLOW_DEG):
		var moved := Vector2(angle_difference(_last.x, now.x), now.y - _last.y)
		follow = (moved * GameConfig.ASSIST_FOLLOW).limit_length(deg_to_rad(GameConfig.ASSIST_FOLLOW_MAX) * delta)
	_key = key
	_last = now


## Angolo tra il mirino e il punto più vicino dell'asse del corpo, dai piedi alla testa.
static func _angle(eye: Vector3, aim: Vector3, v: Protocol.RemoteView, cfg: GameConfig) -> float:
	var feet := v.pos + Vector3(0, cfg.body_radius, 0)
	var head := v.pos + HitZones.head(v.low(), cfg)
	var p := Geometry3D.get_closest_points_between_segments(eye, eye + aim * GameConfig.ASSIST_RANGE * 1.5, feet, head)[1]
	return aim.angle_to(p - eye)


static func _visible(client: GameClient, eye: Vector3, v: Protocol.RemoteView) -> bool:
	for zone: Vector3 in [HitZones.chest(v.low(), client.cfg), HitZones.head(v.low(), client.cfg)]:
		if client.sim.world.ray(eye, v.pos + zone, SimWorld.LAYER_SOLID).is_empty():
			return true
	return false
