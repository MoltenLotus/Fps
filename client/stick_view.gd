class_name StickView
extends Control
## Riquadro dal vivo delle due levette: posizione letta, zona morta in scala e valore. Serve a
## vedere la deriva e a regolare la zona morta. Solo disegno.

const RADIUS := 84.0
const SIZE := Vector2(440, 330)

var player_input: PlayerInput
var settings: Settings

# Ciò che si vede adesso, per ogni levetta: sinistra e destra.
var shown := [Vector2.ZERO, Vector2.ZERO]
var zones := [0.0, 0.0]
var outside := [false, false]
var connected := false


func _init(input: PlayerInput, settings_: Settings) -> void:
	player_input = input
	settings = settings_
	custom_minimum_size = SIZE
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	connected = player_input.has_pad()
	shown = [player_input.raw_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y), player_input.raw_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)]
	zones = [settings.deadzone_left, settings.deadzone_right]
	for i in 2:
		outside[i] = shown[i].length() > zones[i]
	queue_redraw()


## Valore di una levetta come si legge nel riquadro.
func value_text(i: int) -> String:
	return ("%.2f" % shown[i].length()).replace(".", ",")


func _draw() -> void:
	var white := Color(1, 1, 1, 0.9)
	var dim := Color(1, 1, 1, 0.6)
	if not connected:
		_write("Nessun pad collegato", size.x * 0.5, size.y * 0.5 + 8, 22, white)
		return
	for i in 2:
		var at := Vector2(size.x * (0.25 + 0.5 * i), 138)
		_write(["Levetta sinistra", "Levetta destra"][i], at.x, 28, 20, white)
		draw_circle(at, RADIUS, Color(1, 1, 1, 0.05))
		draw_arc(at, RADIUS, 0, TAU, 64, Color(1, 1, 1, 0.4), 2.0, true)
		draw_line(at - Vector2(RADIUS, 0), at + Vector2(RADIUS, 0), Color(1, 1, 1, 0.12))
		draw_line(at - Vector2(0, RADIUS), at + Vector2(0, RADIUS), Color(1, 1, 1, 0.12))
		draw_circle(at, RADIUS * zones[i], Color(1, 1, 1, 0.16))
		draw_arc(at, RADIUS * zones[i], 0, TAU, 48, Color(1, 1, 1, 0.75), 1.5, true)
		var dot: Vector2 = at + shown[i].limit_length(1.0) * RADIUS
		if outside[i]:
			draw_line(at, dot, Color(Menu.ACCENT, 0.6), 2.0, true)
			draw_circle(dot, 8, Menu.ACCENT)
		else:
			draw_arc(dot, 5, 0, TAU, 24, Color.WHITE, 2.0, true)
		_write(value_text(i), at.x, 256, 26, Menu.ACCENT if outside[i] else white)
		_write("si muove" if outside[i] else "ferma", at.x, 282, 18, white if outside[i] else dim)
	_write("Se a levetta lasciata si muove, alza la zona morta", size.x * 0.5, 320, 17, dim)


func _write(text: String, x: float, y: float, font_size: int, color: Color) -> void:
	draw_string(get_theme_default_font(), Vector2(x - 220, y), text, HORIZONTAL_ALIGNMENT_CENTER, 440, font_size, color)
