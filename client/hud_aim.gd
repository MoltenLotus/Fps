class_name HudAim
extends Control
## Parte dell'HUD attorno al centro dello schermo: bordi rossi a vita bassa, mirino con l'apertura
## reale, reticolo di precisione, colpi a segno, direzione dei danni.

enum Mark { BODY, HEAD, KILL }

const MARK_TIME := 0.15
const HURT_TIME := 1.0
const HURT_MAX := 4
const HURT_RADIUS := 72.0
const SCOPE_ZOOM := 2.0 ## Da questo ingrandimento in su l'arma mira con il reticolo.
const SCOPE_RADIUS := 0.38 ## Raggio del reticolo, in parti dell'altezza dello schermo.
const INK := Color(0.96, 0.96, 0.95, 0.95)
const EDGE := Color(0, 0, 0, 0.65)
const HEAD_COLOR := Color("ffc861")
const KILL_COLOR := Color("ff6a4d")

var hud: Hud
var mark := Mark.BODY
var mark_left := 0.0 ## Secondi rimasti al segno a X.
var hurts: Array[Dictionary] = [] ## {attacker, from, left}

var _mark_shot := -1
var _scope: GradientTexture2D
var _blood: GradientTexture2D


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true
	_scope = _radial([0.0, 0.985, 1.0], [Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.01, 0.012, 0.015, 0.93)], 1024)
	_blood = _radial([0.0, 0.7, 1.0], [Color(0.3, 0.01, 0.01, 0), Color(0.3, 0.01, 0.01, 0), Color(0.3, 0.01, 0.01, 1)], 256)


## Sfumatura dal centro al bordo del quadrato; oltre resta l'ultimo colore.
static func _radial(offsets: PackedFloat32Array, colors: PackedColorArray, pixels: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = offsets
	g.colors = colors
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = pixels
	t.height = pixels
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


func clear() -> void:
	mark_left = 0.0
	hurts.clear()


func advance(delta: float) -> void:
	mark_left = maxf(mark_left - delta, 0.0)
	for h in hurts:
		h.left -= delta
	hurts = hurts.filter(func(h: Dictionary) -> bool: return h.left > 0.0)


## Più vittime dello stesso colpo: resta il segno più importante.
func on_hit(h: Protocol.Hit) -> void:
	var kind := Mark.KILL if h.kill else Mark.HEAD if h.head else Mark.BODY
	if mark_left > 0.0 and h.number == _mark_shot and mark > kind:
		return
	mark = kind
	mark_left = MARK_TIME
	_mark_shot = h.number


## Un arco per attaccante: altri danni dello stesso lo rinnovano.
func on_damage(d: Protocol.Damage) -> void:
	hurts = hurts.filter(func(h: Dictionary) -> bool: return h.attacker != d.attacker)
	hurts.append({"attacker": d.attacker, "from": d.from, "left": HURT_TIME})
	if hurts.size() > HURT_MAX:
		hurts.pop_front()


## Direzione di un danno rispetto a dove si guarda, in radianti: 0 davanti, positivo a destra.
func hurt_angle(h: Dictionary) -> float:
	var d: Vector3 = h.from - hud.client.state.pos
	var camera := get_viewport().get_camera_3d()
	var yaw := camera.global_rotation.y if camera != null else hud.player_input.yaw
	return angle_difference(atan2(-d.x, -d.z), yaw)


## Raggio sullo schermo del cono di dispersione attuale, con l'ingrandimento della telecamera.
func gap() -> float:
	var camera := get_viewport().get_camera_3d()
	var fov := camera.fov if camera != null else GameView.vertical_fov()
	return size.y * 0.5 * tan(deg_to_rad(WeaponSim.spread(hud.client.state, hud.client.cfg))) / tan(deg_to_rad(fov * 0.5))


func shows_crosshair() -> bool:
	var s := hud.client.state
	return not s.dead and not s.frozen and hud.client.phase != Protocol.Phase.OVER


## Reticolo al posto del mirino: solo a mira completata.
func scoped() -> bool:
	var s := hud.client.state
	return shows_crosshair() and hud.client.cfg.weapons[s.weapon].zoom >= SCOPE_ZOOM \
			and WeaponSim.aim_amount(s, hud.client.cfg) >= 1.0


func low_life() -> float:
	return clampf(1.0 - hud.hp_shown / float(Hud.LOW_HP), 0.0, 1.0) if not hud.client.state.dead else 0.0


func _draw() -> void:
	if hud.client == null or hud.client.sim == null or hud.menu_open:
		return
	var c := size * 0.5
	var scope := scoped()
	if scope:
		_draw_scope(c)
	if hud.hp_shown < Hud.LOW_HP and not hud.client.state.dead:
		draw_texture_rect(_blood, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 0.4 + 0.45 * low_life()))
	if shows_crosshair() and not scope and not (mark_left > 0.0 and mark == Mark.KILL):
		_draw_crosshair(c)
	if mark_left > 0.0:
		_draw_mark(c)
	for h in hurts:
		var a := hurt_angle(h) - PI * 0.5
		var alpha := minf(h.left / 0.3, 1.0)
		draw_arc(c, HURT_RADIUS, a - 0.3, a + 0.3, 20, Color(0, 0, 0, 0.45 * alpha), 10.0, true)
		draw_arc(c, HURT_RADIUS, a - 0.28, a + 0.28, 20, Color(Hud.DANGER, 0.95 * alpha), 6.0, true)


func _line(from: Vector2, to: Vector2, color := INK, width := 2.0) -> void:
	var along := (to - from).normalized()
	draw_line(from - along, to + along, EDGE, width + 2.0, true)
	draw_line(from, to, color, width, true)


## Le punte interne segnano il bordo del cono. Con i pallini il cono si vede per intero.
func _draw_crosshair(c: Vector2) -> void:
	var r := gap()
	if hud.client.cfg.weapons[hud.client.state.weapon].pellets > 1:
		for i in 4:
			var a := i * PI * 0.5 + PI * 0.25
			draw_arc(c, r, a - 0.5, a + 0.5, 14, EDGE, 4.0, true)
			draw_arc(c, r, a - 0.48, a + 0.48, 14, INK, 2.0, true)
	else:
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			_line(c + d * r, c + d * (r + 8.0))
	draw_circle(c, 2.0, EDGE)
	draw_circle(c, 1.2, INK)


## I quattro bracci si aprono con la dispersione rimasta; a zero si toccano al centro.
func _draw_scope(c: Vector2) -> void:
	var radius := size.y * SCOPE_RADIUS
	draw_texture_rect(_scope, Rect2(c - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false)
	var dark: Color = _scope.gradient.get_color(2)
	draw_rect(Rect2(0, 0, c.x - radius, size.y), dark)
	draw_rect(Rect2(c.x + radius, 0, size.x - c.x - radius, size.y), dark)
	draw_rect(Rect2(c.x - radius, 0, radius * 2.0, c.y - radius), dark)
	draw_rect(Rect2(c.x - radius, c.y + radius, radius * 2.0, size.y - c.y - radius), dark)
	var r := gap()
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * r, c + d * radius, Color(1, 1, 1, 0.35), 3.0)
		draw_line(c + d * r, c + d * radius, Color(0, 0, 0, 0.9), 1.4)
		draw_line(c + d * radius * 0.45, c + d * radius, Color(0, 0, 0, 0.9), 4.0)
		for i in range(1, 5):
			var at := c + d * radius * 0.09 * i
			if at.distance_to(c) > r:
				draw_line(at - d.orthogonal() * 5.0, at + d.orthogonal() * 5.0, Color(0, 0, 0, 0.9), 1.4)
	draw_circle(c, 1.6, Hud.DANGER)


## Corpo: quattro tratti. Testa: tratti più lunghi e un rombo. Uccisione: X intera e squadrette.
func _draw_mark(c: Vector2) -> void:
	for i in 4:
		var d := Vector2.from_angle(PI * 0.25 + i * PI * 0.5)
		match mark:
			Mark.BODY:
				_line(c + d * 9.0, c + d * 17.0)
			Mark.HEAD:
				_line(c + d * 12.0, c + d * 25.0, HEAD_COLOR, 2.5)
				var a := c + Vector2.from_angle(i * PI * 0.5) * 8.0
				_line(a, c + Vector2.from_angle((i + 1) * PI * 0.5) * 8.0, HEAD_COLOR, 1.5)
			Mark.KILL:
				_line(c, c + d * 22.0, KILL_COLOR, 3.5)
				var corner := c + d * 34.0
				for side: Vector2 in [Vector2(-signf(d.x), 0), Vector2(0, -signf(d.y))]:
					_line(corner, corner + side * 12.0, KILL_COLOR, 2.5)
