class_name RemoteAvatar
extends Node3D
## Un altro giocatore: corpo con scheletro, arma vera in mano, animazione da codice. Il centro
## della testa sta dove dice HitZones; il resto del corpo si adatta sotto di essa.

const COLORS := [Color("e8604c"), Color("4c9be8"), Color("f0b83c"), Color("7bc862"),
		Color("b678e0"), Color("f08a3c"), Color("4cd0c4"), Color("e86ca8")]
const FADE_FROM := 0.45 ## Dopo la morte: cade, poi svanisce fino a 1 s.
const FADE_TIME := 1.0
const STANCE := 0.35 ## Parte del ciclo con il piede a terra.

signal footstep(at: Vector3, speed: float)

var weapon_index := -1
var model: WeaponModels.Model
var cfg := GameConfig.new() ## Per le quote della testa; GameView mette quella della partita.
var ledge := Vector3.INF ## Bordo a cui ci si aggrappa, nel mondo; INF = davanti al petto.
var floor_y := NAN ## Dove cade chi muore in volo; NAN = sul posto.

var _skeleton := Skeleton3D.new()
var _body := MeshInstance3D.new()
var _weapon := MeshInstance3D.new()
var _flames: Array[MeshInstance3D] = []
var _materials: Array[BaseMaterial3D] = [] ## Corpo.
var _gun_materials: Array[BaseMaterial3D] = []
var _shield := FxLook.shield()
var _phase := 0.0 ## Ciclo del passo, 0..1.
var _time := 0.0
var _pose := {} ## Valori correnti, avvicinati gradualmente a quelli voluti.
var _feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _foot_pitch := [0.0, 0.0]
var _kick := 0.0
var _hands := 0.0 ## Avanzamento della ricarica mostrata.
var _dead_for := -1.0
var _drop := 0.0
var _fade := 1.0
var _teleports := -1
var _bones: Array[Transform3D] = []
var _gun_drop := Transform3D.IDENTITY


func _init(id := 1) -> void:
	var color: Color = COLORS[(id - 1) % COLORS.size()]
	var suit := _material(0.78)
	suit.vertex_color_use_as_albedo = true
	suit.vertex_color_is_srgb = true
	suit.albedo_color = Color.WHITE.lerp(color, 0.12)
	var accent := _material(0.55)
	accent.albedo_color = color.lerp(Color("5a5a5a"), 0.30).darkened(0.16)
	var visor := _material(0.12)
	visor.albedo_color = Color("10181f").lerp(color, 0.10)
	visor.metallic = 0.75
	visor.metallic_specular = 0.8
	_materials = [suit, accent, visor]
	for m in WeaponModels.materials():
		_gun_materials.append(m.duplicate())
	add_child(_skeleton)
	for b in BodyModel.COUNT:
		_skeleton.add_bone(str(b))
		var at := Transform3D(Basis.IDENTITY, BodyModel.rest(b))
		_skeleton.set_bone_rest(b, at)
		_bones.append(at)
	_body.mesh = BodyModel.mesh()
	_skeleton.add_child(_body)
	_body.skeleton = NodePath("..")
	_body.skin = _skeleton.create_skin_from_rest_transforms()
	for i in 3:
		_body.set_surface_override_material(i, _materials[i])
	# Il riquadro della posa a riposo taglierebbe via scivolata e caduta.
	_body.custom_aabb = AABB(Vector3(-1.6, -0.6, -1.6), Vector3(3.2, 3.0, 3.2))
	add_child(_weapon)
	for side: float in [-1.0, 1.0]:
		var flame := MeshInstance3D.new()
		flame.mesh = _flame_mesh()
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.visible = false
		add_child(flame)
		_flames.append(flame)


static func _material(rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.roughness = rough
	m.metallic_specular = 0.4
	return m


static var _flame: ArrayMesh

## Getto: due cartoccetti sfumati, bianco dentro e azzurro-arancio fuori.
static func _flame_mesh() -> ArrayMesh:
	if _flame != null:
		return _flame
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cone: Array in [[0.036, 0.44, Color(1.0, 0.50, 0.16, 0.75)], [0.022, 0.24, Color(0.85, 0.93, 1.0, 1.0)]]:
		var faded: Color = cone[2]
		faded.a = 0.0
		for i in 12:
			var a := Vector3(cos(TAU * i / 12), 0, sin(TAU * i / 12))
			var b := Vector3(cos(TAU * (i + 1) / 12), 0, sin(TAU * (i + 1) / 12))
			var mid := Vector3(0, -cone[1] * 0.35, 0)
			for v: Array in [[a * cone[0], cone[2]], [b * cone[0], cone[2]], [b * cone[0] * 1.15 + mid, cone[2]], [a * cone[0], cone[2]], [b * cone[0] * 1.15 + mid, cone[2]], [a * cone[0] * 1.15 + mid, cone[2]],
					[a * cone[0] * 1.15 + mid, cone[2]], [b * cone[0] * 1.15 + mid, cone[2]], [Vector3(0, -cone[1], 0), faded]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	_flame = st.commit()
	_flame.surface_set_material(0, FxLook.glow(null))
	return _flame


## Centro della testa disegnata, nel mondo.
func head_center() -> Vector3:
	return global_transform * (_bones[BodyModel.HEAD] * Vector3(0, BodyModel.HEAD_CENTER - BodyModel.NECK, 0))


func muzzle() -> Vector3:
	return _weapon.global_transform * model.muzzle if model != null else global_position + Vector3(0, 1.4, 0)


func fire() -> void:
	_kick = 1.0


## Aggiorna posizione e posa a partire dalla vista interpolata.
func apply(v: Protocol.RemoteView, delta: float) -> void:
	_time += delta
	if v.teleports != _teleports: # Ricomparso altrove: niente passaggi graduali.
		_teleports = v.teleports
		_pose.clear()
		_dead_for = -1.0
	position = v.pos
	rotation.y = v.yaw
	if v.weapon != weapon_index or model == null:
		_show_weapon(v.weapon)
	_kick = move_toward(_kick, 0.0, delta * 9.0)
	_hands = _hands + delta / 2.2 if v.reloading else 0.0
	if v.dead:
		_die(v, delta)
		return
	if _dead_for >= 0.0:
		_dead_for = -1.0
		_pose.clear()
	_set_fade(1.0)
	visible = true
	floor_y = NAN
	_drop = 0.0
	_alive(v, delta)
	_write_bones()
	var overlay: Material = _shield if v.protected else null
	_body.material_overlay = overlay
	_weapon.material_overlay = overlay


func _show_weapon(index: int) -> void:
	weapon_index = index
	model = WeaponModels.model(cfg.weapons[index].model if index < cfg.weapons.size() else "")
	_weapon.mesh = model.whole
	WeaponModels.dress(_weapon, _gun_materials)


## Il modello è cambiato dalle impostazioni.
func refresh_model() -> void:
	if model != null:
		_show_weapon(weapon_index)


# --- Vivo ---

func _alive(v: Protocol.RemoteView, delta: float) -> void:
	var local := v.vel.rotated(Vector3.UP, -v.yaw)
	var flat := Vector2(local.x, -local.z) # x a destra, y in avanti
	var speed := flat.length()
	var mode := v.mode
	var ground := mode == PlayerState.Mode.GROUND
	var run := clampf(speed / 7.5, 0.0, 1.1) if ground else 0.0
	# Chi va all'indietro tiene il bacino in avanti e fa i passi al contrario.
	var back := flat.y < -0.3 * speed and ground
	var dir := flat.normalized() * (-1.0 if back else 1.0) if speed > 0.4 else Vector2(0, 1)
	var course := clampf(atan2(dir.x, dir.y), -1.3, 1.3)
	var want := {"head": 0.0, "lean": 7.0 + 13.0 * run * (-0.3 if back else 1.0), "side": 0.0, "pelvis": 0.4, "blade": 24.0, "hips": -course * 0.65, "stride": minf(speed / 1.5, 1.0) if ground else 0.0,
			"spread": 0.11, "aim": float(v.aiming), "busy": float(v.reloading), "low": 0.0, "switch": float(v.switching), "air": 0.0, "slide": 0.0, "roll": 0.0, "up": 0.0, "vault": 0.0}
	if mode == PlayerState.Mode.SLIDE:
		want.merge({"lean": -17.0, "slide": 1.0, "low": 1.0, "blade": 16.0, "pelvis": 1.0}, true)
	elif v.crouched:
		want.merge({"lean": 47.0 + 3.0 * run, "low": 1.0, "blade": 14.0, "pelvis": 0.45, "spread": 0.14}, true)
		if mode == PlayerState.Mode.AIR:
			want.air = 0.4
	elif v.climb == PlayerState.Climb.UP:
		want.merge({"lean": 13.0, "blade": 2.0, "hips": 0.0, "pelvis": 0.8, "up": 1.0}, true)
	elif v.climb == PlayerState.Climb.VAULT:
		want.merge({"lean": 30.0, "blade": -16.0, "hips": 0.0, "roll": -9.0, "pelvis": 0.2, "vault": 1.0}, true)
	elif mode == PlayerState.Mode.WALL:
		want.merge({"lean": 12.0, "side": float(v.wall_side), "hips": 0.0, "stride": 1.0, "spread": 0.07, "roll": 9.0 * v.wall_side}, true)
	elif v.jet_on:
		want.merge({"lean": 15.0, "air": 1.0, "hips": -course * 0.3}, true)
	elif mode == PlayerState.Mode.AIR:
		want.merge({"lean": 14.0, "air": 0.6, "hips": -course * 0.4}, true)
	var first := _pose.is_empty()
	for key: String in want:
		# La quota della testa segue in fretta la zona colpibile, il resto con calma.
		var rate := 30.0 if key in ["low", "up", "vault"] else 14.0
		_pose[key] = want[key] if first else lerpf(_pose[key], want[key], 1.0 - exp(-rate * delta))
	if absf(_pose.low - want.low) < 0.02:
		_pose.low = want.low
	var p := _pose
	var pace := lerpf(1.1, 1.75, clampf(speed / 7.5, 0.0, 1.0)) * (1.35 if v.crouched else 1.0)
	var was := _phase
	_phase = fposmod(_phase + delta * (pace if speed > 0.4 else 0.0) * (-1.0 if back else 1.0), 1.0)
	if (ground or mode == PlayerState.Mode.WALL) and speed > 1.5 and floorf(was * 2.0) != floorf(_phase * 2.0):
		footstep.emit(global_position, speed)

	# Testa, colonna e bacino: si parte dalla testa e si scende.
	var bounce: float = cos(_phase * TAU * 2.0) * 0.018 * p.stride * (0.4 + run)
	var target := HitZones.head(false, cfg).lerp(HitZones.head(true, cfg), p.low) + Vector3(0, bounce, 0)
	if mode == PlayerState.Mode.AIR and v.jet_on:
		target.y += sin(_time * 7.0) * 0.008
	var sway: float = sin(_phase * TAU) * p.stride
	var chest := Basis.from_euler(Vector3(deg_to_rad(-p.lean), deg_to_rad(-p.blade) + sway * 0.06, deg_to_rad(p.roll) + sway * 0.03))
	var pelvis := Basis.from_euler(Vector3(deg_to_rad(-p.lean * p.pelvis), p.hips - deg_to_rad(p.blade * 0.35) - sway * 0.10, deg_to_rad(p.roll * 0.6)))
	var look := clampf(v.pitch, -1.2, 1.2)
	var head := Basis.from_euler(Vector3(look * 0.75, 0, deg_to_rad(-7.0) * p.aim))
	_spine(target, head, chest, pelvis)
	_place_feet(v, dir, speed, run)
	for i in 2:
		_solve_leg(i, pelvis)
	_hold_weapon(v, chest, look)
	for i in 2:
		_flames[i].visible = v.jet_on
		if v.jet_on:
			var at := _bones[BodyModel.CHEST] * (Vector3((i * 2 - 1) * 0.083, 1.085, 0.186) - BodyModel.rest(BodyModel.CHEST))
			var flicker := 0.85 + 0.25 * sin(_time * 63.0 + i * 2.0) * sin(_time * 41.0)
			_flames[i].transform = Transform3D(_bones[BodyModel.CHEST].basis.scaled_local(Vector3(1, flicker, 1)), at)


func _spine(target: Vector3, head: Basis, chest: Basis, pelvis: Basis) -> void:
	var neck := target - head * Vector3(0, BodyModel.HEAD_CENTER - BodyModel.NECK, 0)
	var waist := neck - chest * Vector3(0, BodyModel.NECK - BodyModel.WAIST, 0)
	_bones[BodyModel.HEAD] = Transform3D(head, neck)
	_bones[BodyModel.CHEST] = Transform3D(chest, waist)
	_bones[BodyModel.PELVIS] = Transform3D(pelvis, waist - pelvis * Vector3(0, BodyModel.WAIST - 0.96, 0))


## Caviglie nelle coordinate della sagoma.
func _place_feet(v: Protocol.RemoteView, dir: Vector2, speed: float, run: float) -> void:
	var p := _pose
	var ahead := Vector3(dir.x, 0, -dir.y)
	var hips: Vector3 = _bones[BodyModel.PELVIS].origin
	for i in 2:
		var s := i * 2.0 - 1.0
		# Fermo: piede sinistro avanti, destro indietro.
		var still := Vector3(s * (p.spread + 0.015), 0.09, 0.15 * s + 0.02).lerp(Vector3(s * 0.13, 0.09, -0.24 if i == 0 else 0.36), p.low)
		var still_pitch := lerpf(0.0, -0.75 if i == 1 else 0.0, p.low)
		var phase := fposmod(_phase + i * 0.5, 1.0)
		var pace := lerpf(1.1, 1.75, clampf(speed / 7.5, 0.0, 1.0))
		var reach := clampf(speed * STANCE / pace * 0.5, 0.0, 0.40) * lerpf(1.0, 0.75, p.low)
		var along := 0.0
		var lift := 0.0
		var pitch := 0.0
		if phase < STANCE:
			var q := phase / STANCE
			along = lerpf(reach, -reach, q)
			pitch = -0.55 * smoothstep(0.55, 1.0, q)
			lift = 0.05 * smoothstep(0.55, 1.0, q)
		else:
			var q := (phase - STANCE) / (1.0 - STANCE)
			along = lerpf(-reach * lerpf(1.0, 1.25, run), reach, smoothstep(0.1, 1.0, q))
			lift = 0.05 * (1.0 - q) + sin(PI * pow(q, 0.75)) * lerpf(0.09, 0.27, run) * lerpf(1.0, 0.4, p.low)
			pitch = lerpf(-0.95 * maxf(run, 0.5), 0.25, smoothstep(0.1, 0.85, q))
		var step := ahead * along + Vector3(ahead.z, 0, -ahead.x) * -s * 0.075 + Vector3(0, 0.09 + lift, 0)
		# In corsa i piedi lavorano sotto il bacino, un po' avanti.
		step += Vector3(hips.x, 0, hips.z) * 0.45
		if v.mode == PlayerState.Mode.WALL:
			step += Vector3(v.wall_side * 0.26, 0.10, 0)
			hips.x = v.wall_side * 0.10
		var at := still.lerp(step, p.stride)
		pitch = lerpf(still_pitch, pitch, p.stride)
		if p.air > 0.01:
			var drift := sin(_time * 2.3 + i * 2.0) * 0.03
			var tucked := hips + Vector3(s * 0.12, -0.62, -0.16 if i == 0 else 0.20)
			var hanging := hips + Vector3(s * 0.10, -0.76 + drift, 0.10 if i == 0 else 0.24)
			var weight := clampf(p.air / 0.6, 0.0, 1.0)
			at = at.lerp(tucked.lerp(hanging, clampf((p.air - 0.6) / 0.4, 0.0, 1.0)), weight)
			pitch = lerpf(pitch, -0.6, weight)
		if p.up > 0.01:
			# Un ginocchio al petto, l'altra gamba che spinge.
			at = at.lerp(hips + (Vector3(-0.13, -0.40, -0.30) if i == 0 else Vector3(0.11, -0.80, 0.16)), p.up)
			pitch = lerpf(pitch, 0.15 if i == 0 else -0.7, p.up)
		if p.vault > 0.01:
			# Gambe raccolte, che passano di lato alla mano appoggiata.
			at = at.lerp(hips + (Vector3(0.10, -0.36, -0.34) if i == 0 else Vector3(0.27, -0.42, -0.16)), p.vault)
			pitch = lerpf(pitch, -0.15, p.vault)
		if p.slide > 0.01:
			# Gambe distese nel verso della scivolata: una tesa, una piegata sotto.
			var way := Vector3(v.vel.x, 0, v.vel.z).rotated(Vector3.UP, -v.yaw)
			way = way.normalized() if way.length() > 0.5 else Vector3.FORWARD
			var turn := clampf(atan2(way.x, -way.z), -1.2, 1.2)
			way = Vector3(sin(turn), 0, -cos(turn))
			var across := Vector3(-way.z, 0, way.x)
			var foot := Vector3(hips.x, 0, hips.z) + way * (0.80 if i == 0 else 0.42) + across * s * (0.10 if i == 0 else 0.20) + Vector3(0, 0.13 if i == 0 else 0.10, 0)
			at = at.lerp(foot, p.slide)
			pitch = lerpf(pitch, 0.75 if i == 0 else 0.1, p.slide)
		_feet[i] = at
		_foot_pitch[i] = pitch


func _solve_leg(i: int, pelvis: Basis) -> void:
	var s := i * 2.0 - 1.0
	var thigh := BodyModel.THIGH_L + i * 3
	var hip := _bones[BodyModel.PELVIS] * (BodyModel.rest(thigh) - BodyModel.rest(BodyModel.PELVIS))
	var forward := -pelvis.z
	forward.y = 0.0
	var pole := (forward.normalized() + Vector3(s * lerpf(0.18, 0.28, _pose.get("low", 0.0)), 0.25, 0)).normalized()
	_two_bones(thigh, hip, _feet[i], BodyModel.THIGH, BodyModel.SHIN, pole, -1.0)
	var shin: Transform3D = _bones[thigh + 1]
	var ankle := shin * Vector3(0, -BodyModel.SHIN, 0)
	var yaw := atan2(-forward.x, -forward.z) - s * 0.12
	_bones[thigh + 2] = Transform3D(Basis.from_euler(Vector3(_foot_pitch[i], yaw, 0)), ankle)


## Arto di due ossa da `from` a `to`, piegato verso `pole`. Le ossa a riposo puntano in basso;
## `front` dice se il loro davanti (-Z) guarda verso il gomito o il ginocchio (-1) o opposto (1).
func _two_bones(bone: int, from: Vector3, to: Vector3, l1: float, l2: float, pole: Vector3, front: float) -> void:
	var d := to - from
	var length := clampf(d.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.997)
	d = d.normalized()
	var bend := (pole - d * pole.dot(d)).normalized()
	var along := (l1 * l1 - l2 * l2 + length * length) / (2.0 * length)
	var mid := from + d * along + bend * sqrt(maxf(l1 * l1 - along * along, 0.0))
	var end := from + d * length
	_bones[bone] = Transform3D(_aim_down(mid - from, bend * front), from)
	_bones[bone + 1] = Transform3D(_aim_down(end - mid, bend * front), mid)


## Base che porta il "basso" di un osso lungo `down`, con +Z verso `back`.
static func _aim_down(down: Vector3, back: Vector3) -> Basis:
	var y := -down.normalized()
	var z := (back - y * back.dot(y)).normalized()
	return Basis(y.cross(z), y, z)


## Arma alla spalla, orientata allo sguardo, con le due mani dove servono.
func _hold_weapon(v: Protocol.RemoteView, chest: Basis, look: float) -> void:
	var p := _pose
	var aimed := Basis(Vector3.RIGHT, clampf(v.pitch, -1.45, 1.45))
	var shoulder: Vector3 = _bones[BodyModel.CHEST] * (BodyModel.rest(BodyModel.ARM_R) - BodyModel.rest(BodyModel.CHEST))
	var butt := shoulder + aimed * Vector3(-0.055, 0.0, -0.045)
	# Mirando l'arma sale verso l'occhio.
	var eye := _bones[BodyModel.HEAD] * Vector3(0.030, 0.135, -0.06)
	var raised := eye + aimed * Vector3(0, model.butt.y - model.sight.y, 0.02)
	butt = butt.lerp(Vector3(lerpf(butt.x, raised.x, 0.75), raised.y, lerpf(butt.z, raised.z, 0.3)), 0.35 + 0.65 * p.aim)
	butt += aimed * Vector3(0, 0, 0.035 * _kick) + Vector3(0, sin(_phase * TAU * 2.0) * 0.010 * p.stride, 0)
	var tilt := Basis.from_euler(Vector3(-0.55 * p.switch, 0, -0.32 * p.busy))
	var hold := Transform3D(aimed * tilt, butt - aimed * tilt * model.butt + Vector3(0, -0.10 * p.switch, 0))
	if p.up > 0.01:
		# Appesa al fianco destro: servono entrambe le mani.
		var hip := _bones[BodyModel.PELVIS] * Vector3(0.24, 0.12, 0.02)
		hold = hold.interpolate_with(Transform3D(Basis.from_euler(Vector3(-1.25, 0.10, 0.0)), hip), p.up)
	elif p.vault > 0.01:
		hold = hold.interpolate_with(Transform3D(aimed * Basis.from_euler(Vector3(0.45, 0.35, -0.35)), hold.origin + Vector3(0.05, 0.02, -0.02)), p.vault)
	_weapon.transform = hold
	var grip := Basis(Vector3.RIGHT, Vector3(0, 0.30, 0.95).normalized(), Vector3(0, -0.95, 0.30).normalized())
	var ledge_at := to_local(ledge) if ledge.is_finite() else Vector3(0, 1.15, -0.45)
	var on_ledge := _aim_down(Vector3(0, -0.35, -1), Vector3.UP)
	_solve_arm(1, chest, (hold * Vector3(0.012, -0.030, 0.088)).lerp(ledge_at + Vector3(0.21, 0.05, 0.08), p.up),
			(hold.basis * grip).orthonormalized().slerp(on_ledge, p.up), Vector3(0.65, -0.75, 0.2))
	var rest := Vector3(0, model.support.y, maxf(model.support.z, -0.34)) + Vector3(-0.030, -0.040, 0.072)
	if p.busy > 0.05:
		# Mano dal caricatore alla cintura e ritorno.
		var away := 0.5 - 0.5 * cos(_hands * TAU * 1.5)
		var belt := hold.affine_inverse() * (_bones[BodyModel.PELVIS] * Vector3(-0.14, 0.10, -0.16))
		rest = rest.lerp((model.magazine_at + Vector3(-0.03, -0.06, 0.06)).lerp(belt, away), p.busy)
	if model.support_moves:
		rest.z += 0.07 * _kick
	var y := Vector3(-0.45, -0.30, 0.84).normalized()
	var x := (Vector3.UP - y * y.y).normalized()
	var free: float = maxf(p.up, p.vault)
	_solve_arm(0, chest, (hold * rest).lerp(ledge_at + Vector3(-0.21, 0.05, 0.08), free),
			(hold.basis * Basis(x, y, x.cross(y))).orthonormalized().slerp(on_ledge, free), Vector3(-0.55, -0.85, 0.1))


func _solve_arm(i: int, chest: Basis, wrist: Vector3, hand: Basis, pole: Vector3) -> void:
	var arm := BodyModel.ARM_L + i * 3
	var shoulder := _bones[BodyModel.CHEST] * (BodyModel.rest(arm) - BodyModel.rest(BodyModel.CHEST))
	# La spalla accompagna un poco la mano, così il braccio non si stira.
	var gap := wrist - shoulder
	shoulder += gap.normalized() * clampf(gap.length() - 0.48, 0.0, 0.05)
	_two_bones(arm, shoulder, wrist, BodyModel.UPPER_ARM, BodyModel.FOREARM, chest * pole.normalized(), 1.0)
	_bones[arm + 2] = Transform3D(hand.orthonormalized(), _bones[arm + 1] * Vector3(0, -BodyModel.FOREARM, 0))


func _write_bones() -> void:
	for b in BodyModel.COUNT:
		_skeleton.set_bone_pose(b, _bones[b])


# --- Morto ---

## Cede sulle ginocchia, cade all'indietro e svanisce entro un secondo. Niente sangue.
func _die(v: Protocol.RemoteView, delta: float) -> void:
	if _dead_for < 0.0:
		if _pose.is_empty(): # Mai visto vivo: niente da far cadere.
			_dead_for = FADE_TIME
		else:
			_dead_for = 0.0
		_gun_drop = _weapon.transform
	_dead_for += delta
	var t := _dead_for
	visible = t < FADE_TIME
	if not visible:
		return
	for f in _flames:
		f.visible = false
	_body.material_overlay = null
	_weapon.material_overlay = null
	if not is_nan(floor_y):
		_drop = minf(8.0 * t * t, maxf(position.y - floor_y, 0.0))
	position.y -= _drop
	_set_fade(1.0 - smoothstep(FADE_FROM, FADE_TIME, t))
	var buckle := smoothstep(0.0, 0.40, t)
	var fall := pow(clampf(t / 0.62, 0.0, 1.0), 2.2)
	var low: float = _pose.low
	var start := lerpf(cfg.head_center, cfg.head_center_low, low)
	var target := Vector3(0, lerpf(start, 1.18 if low < 0.5 else 0.80, buckle), lerpf(0.0, 0.10, buckle))
	var lean := lerpf(_pose.lean, -10.0, buckle)
	var chest := Basis.from_euler(Vector3(deg_to_rad(-lean), deg_to_rad(-_pose.blade), 0.10 * buckle))
	var pelvis := Basis.from_euler(Vector3(deg_to_rad(-lean * 0.5), _pose.hips * (1.0 - buckle), 0))
	_spine(target, Basis.from_euler(Vector3(lerpf(0.0, 0.45 * (1.0 - fall), buckle), 0.25 * buckle, 0.2 * buckle)), chest, pelvis)
	for i in 2:
		var s := i * 2.0 - 1.0
		_feet[i] = _feet[i].lerp(Vector3(s * 0.15, 0.09, -0.12 if i == 0 else 0.10), minf(delta * 8.0, 1.0))
		_foot_pitch[i] = lerpf(_foot_pitch[i], 0.0, minf(delta * 8.0, 1.0))
		_solve_leg(i, pelvis)
		var shoulder := _bones[BodyModel.CHEST] * (BodyModel.rest(BodyModel.ARM_L + i * 3) - BodyModel.rest(BodyModel.CHEST))
		var limp := shoulder + chest * Vector3(s * lerpf(0.10, 0.30, fall), lerpf(-0.42, -0.12, fall), lerpf(-0.18, -0.10, fall))
		var wrist: Vector3 = (_bones[BodyModel.HAND_L + i * 3].origin).lerp(limp, clampf(t * 5.0, 0.0, 1.0))
		_solve_arm(i, chest, wrist, _aim_down(limp - shoulder, Vector3.BACK), Vector3(s * 0.7, -0.5, 0.6))
	# Tutto il corpo ruota attorno ai talloni fino a stendersi.
	var angle := fall * deg_to_rad(80.0)
	var turn := Transform3D(Basis(Vector3(1, 0, 0.18).normalized(), angle), Vector3(0, 0.07 * sin(angle), 0))
	for b in BodyModel.COUNT:
		_skeleton.set_bone_pose(b, turn * _bones[b])
	var g := _gun_drop
	g.origin.y = maxf(g.origin.y + 0.6 * t - 5.5 * t * t, 0.05)
	g.origin += Vector3(0.25, 0, -0.35) * t
	g.basis = g.basis * Basis.from_euler(Vector3(-0.5, 0.6, 1.5) * minf(t * 2.0, 1.0))
	_weapon.transform = g


func _set_fade(alpha: float) -> void:
	if alpha == _fade:
		return
	_fade = alpha
	for m: BaseMaterial3D in _materials + _gun_materials:
		m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if alpha >= 1.0 else BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		m.albedo_color.a = alpha
