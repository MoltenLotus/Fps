class_name ViewWeapon
extends Node3D
## Arma in prima persona, figlia della telecamera: posa, mira, rinculo, ricarica e cambio, tutti
## ricavati dallo stato predetto. Solo disegno. Il materiale ha un campo visivo proprio e
## profondità ridotta: l'arma non attraversa le pareti e non cambia misura con lo zoom.

const FOV := 54.0 ## Verticale, dell'arma soltanto.
const FLASH_TIME := 0.045
const SCOPE_FROM := 0.86 ## Da questa frazione di mira si guarda dentro il cannocchiale.
const HIP := {
	"assalto": Vector3(0.106, -0.166, -0.315), "pompa": Vector3(0.104, -0.156, -0.310),
	"precisione": Vector3(0.112, -0.172, -0.290), WeaponModels.DEFAULT: Vector3(0.104, -0.150, -0.340),
}
const ELBOW_R := Vector3(0.24, -0.46, 0.16)
const ELBOW_L := Vector3(-0.30, -0.44, 0.02)
const CLIMB_IN := 0.09 ## L'arma si abbassa e la mano sinistra va al bordo...
const CLIMB_OUT := 0.13 ## ...poi tutto torna in posizione.

signal cue(sound: String) ## Rumori dell'arma, a tempo con l'animazione.

var model: WeaponModels.Model
var aim := 0.0 ## Mira mostrata, da 0 a 1.
var scoped := false ## Si guarda dentro il cannocchiale: l'arma non si disegna.

var _gun := Node3D.new()
var _body := MeshInstance3D.new()
var _magazine := MeshInstance3D.new()
var _action := MeshInstance3D.new()
var _shell := MeshInstance3D.new()
var _right := MeshInstance3D.new()
var _left := MeshInstance3D.new()
var _arm_r := MeshInstance3D.new()
var _arm_l := MeshInstance3D.new()
var _flash := MeshInstance3D.new()
var _scope := MeshInstance3D.new()
var _mats: Array[BaseMaterial3D] = []
var _shield := FxLook.shield(FOV)
var _shown := -1 ## Indice dell'arma disegnata.
var _wanted := -1
var _kick := 0.0
var _kick_speed := 0.0
var _flash_left := 0.0
var _since_shot := 10.0
var _sway := Vector2.ZERO
var _look := Vector2.INF
var _sprint := 0.0
var _slide := 0.0
var _climb := 0.0 ## Mani occupate a scavalcare o arrampicarsi, da 0 a 1.
var _ledge := Vector3(-0.2, -0.3, -0.4) ## Mano sinistra sul bordo, rispetto alla telecamera.
var _walk := 0.0
var _phase := 0.0
var _drop := 0.0
var _was_progress := 0.0
var _was_cycle := 1.0
var _ticks := Vector2.ZERO ## Avanzamento della mira al passo precedente e all'ultimo.
var _last_tick := -1


func _init() -> void:
	for m in WeaponModels.materials():
		var own: BaseMaterial3D = m.duplicate()
		_view_rules(own)
		_mats.append(own)
	add_child(_gun)
	for part: MeshInstance3D in [_body, _magazine, _action, _shell, _right, _left]:
		_gun.add_child(part)
	add_child(_arm_r)
	add_child(_arm_l)
	_dress(_right, GloveModels.right())
	_dress(_left, GloveModels.left())
	_dress(_arm_r, GloveModels.forearm())
	_dress(_arm_l, GloveModels.forearm())
	_dress(_shell, _shell_mesh())
	_build_flash()
	_build_scope()
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _view_rules(m: BaseMaterial3D) -> void:
	m.use_z_clip_scale = true
	m.z_clip_scale = 0.1
	m.use_fov_override = true
	m.fov_override = FOV


func _dress(mi: MeshInstance3D, mesh: Mesh) -> void:
	mi.mesh = mesh
	WeaponModels.dress(mi, _mats)


static func _shell_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	k.slot = WeaponModels.POLY
	k.color = WeaponModels.SHELL
	k.lathe(PackedVector2Array([Vector2(-0.030, 0), Vector2(-0.030, 0.0085), Vector2(-0.028, 0.0098), Vector2(0.014, 0.0098)]), 12)
	k.slot = WeaponModels.METAL
	k.color = WeaponModels.BRASS
	k.lathe(PackedVector2Array([Vector2(0.014, 0.0101), Vector2(0.028, 0.0101), Vector2(0.028, 0.0112), Vector2(0.030, 0.0112), Vector2(0.030, 0)]), 12)
	return MeshKit.build(k.bake())


func _build_flash() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	# Una stella di fronte e due lingue incrociate in avanti.
	for q: Array in [[Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)],
			[Vector3(-0.45, 0, 0.5), Vector3(0.45, 0, 0.5), Vector3(0.45, 0, -2.2), Vector3(-0.45, 0, -2.2)],
			[Vector3(0, -0.45, 0.5), Vector3(0, 0.45, 0.5), Vector3(0, 0.45, -2.2), Vector3(0, -0.45, -2.2)]]:
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[i])
			st.add_vertex(q[i])
	_flash.mesh = st.commit()
	var m := FxLook.glow(FxLook.texture("flash"))
	_view_rules(m)
	_flash.material_override = m
	_flash.scale = Vector3.ONE * 0.0001
	_flash_left = FLASH_TIME # Invisibile, ma prepara il materiale prima del primo colpo.
	_gun.add_child(_flash)


## Bordo scuro attorno al cerchio del cannocchiale. Il reticolo lo disegna l'HUD.
func _build_scope() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [[0.86, 0.0], [0.90, 0.55], [0.915, 1.0], [6.0, 1.0]]
	for i in rings.size() - 1:
		for s in 64:
			var a := Vector3(cos(TAU * s / 64), sin(TAU * s / 64), 0)
			var b := Vector3(cos(TAU * (s + 1) / 64), sin(TAU * (s + 1) / 64), 0)
			for v: Array in [[a, i], [b, i], [b, i + 1], [a, i], [b, i + 1], [a, i + 1]]:
				st.set_color(Color(0.005, 0.006, 0.008, rings[v[1]][1]))
				st.add_vertex(v[0] * rings[v[1]][0])
	_scope.mesh = st.commit()
	var m := FxLook.glow(null, false)
	m.no_depth_test = true
	m.render_priority = 100
	_scope.material_override = m
	_scope.visible = false
	add_child(_scope)


func show_weapon(index: int, cfg: GameConfig) -> void:
	_shown = index
	model = WeaponModels.model(cfg.weapons[index].model)
	_dress(_body, model.body)
	_dress(_magazine, model.magazine)
	_dress(_action, model.action)
	_flash.position = model.muzzle


## Il modello è cambiato dalle impostazioni: posa, tempi e animazioni proseguono.
func refresh_model(cfg: GameConfig) -> void:
	if _shown >= 0 and _shown < cfg.weapons.size():
		show_weapon(_shown, cfg)


## Da chiamare quando parte un proprio colpo.
func fire(w: WeaponDef) -> void:
	_kick_speed += 0.55 + 0.42 * minf(w.recoil_up, 4.0)
	_since_shot = 0.0
	_flash_left = FLASH_TIME
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * (0.040 + 0.010 * minf(w.recoil_up, 4.0)) * randf_range(0.85, 1.15) * lerpf(1.0, 0.6, aim)


## Bocca dell'arma nel mondo, dove la si vede davvero con il campo visivo della telecamera.
func muzzle_world(camera: Camera3D) -> Vector3:
	if model == null or scoped:
		return camera.global_transform * Vector3(0, -0.06, -0.6)
	var p := camera.global_transform.affine_inverse() * (_gun.global_transform * model.muzzle)
	var k := tan(deg_to_rad(camera.fov * 0.5)) / tan(deg_to_rad(FOV * 0.5))
	return camera.global_transform * Vector3(p.x * k, p.y * k, p.z)


func update(delta: float, c: GameClient, look: Vector2, camera: Camera3D, bob: bool) -> void:
	var s := c.state
	visible = not s.dead
	if s.dead:
		_scope.visible = false
		scoped = false
		_shown = -1
		_wanted = -1
		aim = 0.0
		_ticks = Vector2.ZERO
		_climb = 0.0
		return
	var w := c.cfg.weapons[s.weapon]
	var draw := _update_shown(s, c.cfg, w)
	_since_shot += delta
	_flash_left -= delta
	_flash.visible = _flash_left > 0.0
	# Molla del rinculo.
	_kick_speed += (-_kick * 420.0 - _kick_speed * 34.0) * minf(delta, 0.03)
	_kick += _kick_speed * minf(delta, 0.03)
	var pose := _pose(delta, s, w, draw, look, bob)
	_gun.transform = pose
	_reach_ledge(s, camera)
	var hands := _animate(s, c.cfg, w)
	_place_arms(hands)
	scoped = model.scope > 0.0 and aim >= SCOPE_FROM
	_gun.visible = not scoped
	_arm_l.visible = not scoped
	_arm_r.visible = not scoped
	_scope.visible = scoped
	if scoped:
		var half := tan(deg_to_rad(camera.fov * 0.5)) * 0.2
		_scope.transform = Transform3D(Basis.from_scale(Vector3(half, half, 1)), Vector3(0, 0, -0.2))
	var shield := c.vitals.protection > 0
	for mi: MeshInstance3D in [_body, _magazine, _action, _right, _left, _arm_r, _arm_l]:
		mi.material_overlay = _shield if shield else null


## Durante il cambio prima scende l'arma vecchia, poi sale la nuova. Restituisce quanto è abbassata.
func _update_shown(s: PlayerState, cfg: GameConfig, w: WeaponDef) -> float:
	var left := float(s.draw) / maxi(w.draw_ticks, 1)
	if _wanted != s.weapon:
		if _wanted >= 0:
			cue.emit("cambio")
		_wanted = s.weapon
	if _shown < 0 or _shown >= cfg.weapons.size() or (_shown != s.weapon and left < 0.65):
		show_weapon(s.weapon, cfg)
	if _shown != s.weapon:
		return clampf((1.0 - left) / 0.35, 0.0, 1.0)
	return smoothstep(0.0, 0.65, left)


## Mira mostrata in questo fotogramma, interpolata tra due passi. Prima della telecamera: decide lo zoom.
func advance_aim(c: GameClient, fraction: float) -> void:
	if c._clock != _last_tick:
		_last_tick = c._clock
		_ticks = Vector2(_ticks.y, WeaponSim.aim_amount(c.state, c.cfg) if not c.state.dead else 0.0)
	aim = lerpf(_ticks.x, _ticks.y, fraction)


## Trasformazione dell'arma rispetto alla telecamera. A mira completa e a riposo la linea di mira
## coincide con l'asse della telecamera, qualunque cosa faccia il giocatore.
func _pose(delta: float, s: PlayerState, w: WeaponDef, lowered: float, look: Vector2, bob: bool) -> Transform3D:
	var ground := s.mode == PlayerState.Mode.GROUND
	var speed := s.horizontal_speed()
	var sprinting := ground and s.sprinting and s.reload == 0 and s.raise == 0 and s.draw == 0 and speed > 5.5
	_sprint = move_toward(_sprint, float(sprinting), delta / 0.16)
	_slide = move_toward(_slide, float(s.mode == PlayerState.Mode.SLIDE), delta / 0.14)
	var climbing := s.climb != PlayerState.Climb.NONE
	_climb = move_toward(_climb, float(climbing), delta / (CLIMB_IN if climbing else CLIMB_OUT))
	_walk = move_toward(_walk, float(ground and speed > 0.8 and bob), delta / 0.2)
	_drop = lerpf(_drop, clampf(-s.vel.y * 0.004, -0.022, 0.030) if not ground else 0.0, 1.0 - exp(-12.0 * delta))
	_phase = fmod(_phase + delta * (1.6 + speed * 1.25), TAU * 2.0)
	if _look.is_finite() and delta > 0.0:
		var turn := Vector2(angle_difference(_look.x, look.x), look.y - _look.y) / delta
		_sway = _sway.lerp((turn * 0.012).limit_length(0.05), 1.0 - exp(-10.0 * delta))
	_look = look
	var free := 1.0 - smoothstep(0.0, 1.0, aim)
	var run := smoothstep(0.0, 1.0, _sprint)
	var hip: Vector3 = HIP[model.key]
	var at := hip.lerp(Vector3(-model.sight.x, -model.sight.y, -model.eye - model.sight.z), smoothstep(0.0, 1.0, aim))
	var turn3 := Vector3.ZERO
	# A riposo la canna converge verso il centro.
	turn3 += Vector3(0.012, 0.030, 0.0) * free
	var breath := Time.get_ticks_msec() * 0.001
	at += Vector3(sin(breath * 0.9) * 0.0010, sin(breath * 1.7) * 0.0016, 0) * free
	at += Vector3(sin(_phase) * 0.0050, -absf(cos(_phase)) * 0.0060, 0) * _walk * free * (1.0 + run * 1.6)
	turn3 += Vector3(0, 0, sin(_phase) * 0.012) * _walk * free
	at += Vector3(-0.026, 0.002, 0.010) * run * free
	turn3 += Vector3(-0.10, 0.60, 0.20) * run * free
	turn3 += Vector3(0.02, 0.05, 0.26) * smoothstep(0.0, 1.0, _slide) * free
	at += Vector3(_sway.x * 0.25, -_sway.y * 0.25 + _drop, 0) * free
	turn3 += Vector3(-_sway.y * 0.7, -_sway.x * 0.7, _sway.x * 0.5) * free
	at += Vector3(0.045, -0.085, 0.03) * smoothstep(0.0, 1.0, _climb)
	turn3 += Vector3(0.30, 0.30, -0.45) * smoothstep(0.0, 1.0, _climb)
	# Cambio e ricarica prevalgono sulla mira, che la simulazione annulla.
	at += Vector3(0.01, -0.26, 0.06) * lowered
	turn3 += Vector3(-0.75, 0.15, 0.25) * lowered
	var busy := _busy(s, w)
	if model.magazine != null:
		at += Vector3(-0.020, 0.030, 0.015) * busy
		turn3 += Vector3(0.20, 0.10, -0.42) * busy
	else:
		at += Vector3(-0.020, 0.045, 0.0) * busy
		turn3 += Vector3(0.24, 0.16, -0.62) * busy
	var cycle := _cycle(s, w)
	if model.bolt:
		turn3 += Vector3(0.03, 0.0, 0.10) * cycle.y * free
	at.z += _kick * lerpf(1.0, 0.45, aim)
	at.y += _kick * 0.10 * free
	turn3.x += _kick * lerpf(1.5, 0.12, aim)
	turn3.z += _kick * 0.35 * free
	# Si ruota attorno all'impugnatura; in mira il punto fisso è l'occhio.
	return Transform3D(Basis.from_euler(turn3), at)


## Quanto l'arma è girata per la ricarica: 0 = in posizione.
func _busy(s: PlayerState, w: WeaponDef) -> float:
	if s.reload == 0:
		return 0.0
	var p := 1.0 - float(s.reload) / w.reload_ticks
	return smoothstep(0.0, 0.13, p) * (1.0 - smoothstep(0.86, 1.0, p))


## La mano sinistra resta sul bordo vero finché è davanti, nel campo visivo dell'arma; superato, spinge in basso.
func _reach_ledge(s: PlayerState, camera: Camera3D) -> void:
	if s.climb == PlayerState.Climb.NONE:
		return
	var p := camera.global_transform.affine_inverse() * (ClimbSim.ledge(s) + Vector3(0, 0.02, 0))
	var k := tan(deg_to_rad(FOV * 0.5)) / tan(deg_to_rad(camera.fov * 0.5))
	var ahead := smoothstep(0.10, 0.50, -p.z)
	_ledge = Vector3(clampf(p.x * k - 0.16, -0.24, -0.10), clampf(p.y * k, lerpf(-0.36, -0.17, ahead), 0.10), -clampf(-p.z, 0.40, 0.58))


## Pompa e otturatore manuale dopo lo sparo: x = arretramento da 0 a 1, y = mano impegnata.
func _cycle(s: PlayerState, w: WeaponDef) -> Vector2:
	if not (model.bolt or model.support_moves) or _shown != s.weapon:
		return Vector2.ZERO
	var left := s.cool >> s.weapon * 8 & 0xFF
	var p := 1.0 - float(left) / w.interval_ticks if s.reload == 0 else 1.0
	if left == 0:
		p = 1.0
	if _was_cycle < 0.30 and p >= 0.30 and p < 0.9:
		cue.emit("otturatore" if model.bolt else "pompa")
	_was_cycle = p
	var from := 0.28 if model.bolt else 0.22
	return Vector2(smoothstep(from, from + 0.20, p) * (1.0 - smoothstep(from + 0.28, from + 0.50, p)),
			smoothstep(from - 0.14, from, p) * (1.0 - smoothstep(from + 0.50, minf(from + 0.68, 0.99), p)))


## Parti mobili e mani; restituisce la posizione delle due mani nelle coordinate dell'arma.
func _animate(s: PlayerState, cfg: GameConfig, w: WeaponDef) -> Array[Transform3D]:
	var cycle := _cycle(s, w)
	var back := cycle.x
	if not model.bolt and not model.support_moves:
		back = maxf(0.0, 1.0 - absf(_since_shot - 0.018) / 0.030)
	var right := Transform3D.IDENTITY
	var left := Transform3D(Basis.IDENTITY, model.support)
	var mag := Transform3D.IDENTITY
	_magazine.visible = model.magazine != null
	_shell.visible = false
	var held := Transform3D(Basis.from_euler(Vector3(0.35, 0.25, 0.35)), model.magazine_at + Vector3(0, -0.075, 0))
	var belt := Vector3(-0.06, -0.34, 0.12)
	if s.reload > 0 and _shown == s.weapon:
		var p := 1.0 - float(s.reload) / w.reload_ticks
		if model.magazine != null:
			var out := smoothstep(0.17, 0.30, p) * (1.0 - smoothstep(0.44, 0.60, p))
			mag = Transform3D(Basis.from_euler(Vector3(0.5, 0, 0.3) * out), belt * out)
			left = left.interpolate_with(Transform3D(held.basis, held.origin + belt * out), smoothstep(0.05, 0.16, p) * (1.0 - smoothstep(0.72, 0.86, p)))
			_events(p, [[0.18, "caricatore_via"], [0.58, "caricatore_dentro"], [0.78, "otturatore"]])
			var pull := smoothstep(0.76, 0.81, p) * (1.0 - smoothstep(0.83, 0.86, p))
			back = maxf(back, pull)
			if model.bolt:
				right = _on_bolt(smoothstep(0.66, 0.75, p) * (1.0 - smoothstep(0.88, 0.97, p)), back)
		else:
			# Una cartuccia alla volta dal fianco allo sportello.
			var rounds := mini(cfg.weapons[s.weapon].magazine, 6)
			var q := clampf((p - 0.10) / 0.72, 0.0, 1.0) * rounds
			var f := q - floorf(q)
			var away := 0.5 + 0.5 * cos(f * TAU) if q < rounds else 0.0
			var port := model.magazine_at + Vector3(0, -0.030, 0.01)
			var hand := Transform3D(Basis.from_euler(Vector3(0.5, 0.35, 0.2)), port + Vector3(-0.03, -0.17, 0.08) * away)
			left = left.interpolate_with(hand, smoothstep(0.02, 0.10, p) * (1.0 - smoothstep(0.82, 0.88, p)))
			_shell.visible = q < rounds and f < 0.62 and p > 0.08
			_shell.transform = Transform3D(Basis.IDENTITY, hand.origin + Vector3(0.0, 0.016, -0.02))
			var times := [[0.89, "pompa"]]
			for i in rounds:
				times.append([0.10 + (i + 0.5) / rounds * 0.72, "cartuccia"])
			_events(p, times)
			back = maxf(back, smoothstep(0.88, 0.92, p) * (1.0 - smoothstep(0.93, 0.97, p)))
		_was_progress = p
	else:
		_was_progress = 0.0
		if model.bolt:
			right = _on_bolt(cycle.y, back)
	_action.position = Vector3(0, 0, model.action_travel * back)
	if model.support_moves:
		left.origin.z += model.action_travel * back
	if _climb > 0.0:
		var palm := Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0)).rotated(Vector3.UP, 0.75)
		left = left.interpolate_with(_gun.transform.affine_inverse() * Transform3D(palm, _ledge), smoothstep(0.0, 1.0, _climb))
	_magazine.transform = mag
	_right.transform = right
	_left.transform = left
	return [right, left]


func _on_bolt(weight: float, back: float) -> Transform3D:
	var hand := Transform3D(Basis.from_euler(Vector3(0.0, 0.25, -0.75)), model.action_grip + Vector3(0.018, 0.022, model.action_travel * back - 0.012))
	return Transform3D.IDENTITY.interpolate_with(hand, weight)


func _events(p: float, times: Array) -> void:
	for t: Array in times:
		if _was_progress < t[0] and p >= t[0]:
			cue.emit(t[1])


## Avambracci dal polso al gomito, che resta fuori dallo schermo.
func _place_arms(hands: Array[Transform3D]) -> void:
	var wrist_r := _gun.transform * hands[0] * Vector3(0.016, -0.056, 0.106)
	var wrist_l := _gun.transform * hands[1] * Vector3(-0.014, -0.0345, 0.084)
	_arm_r.transform = _reach(wrist_r, ELBOW_R)
	_arm_l.transform = _reach(wrist_l, ELBOW_L)


static func _reach(wrist: Vector3, elbow: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(wrist - elbow, Vector3.UP), wrist)
