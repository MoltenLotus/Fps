class_name Hud
extends Control
## Barra del carburante e velocità, lette a ogni fotogramma dalla simulazione locale.

const FULL := Color("35d0c0")
const LOW := Color("ff9838")

var client: GameClient
var online := false
var fuel_shown := 1.0
var speed_text := ""
var _players := 0


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	if client == null:
		return
	fuel_shown = client.state.fuel
	speed_text = "%.1f" % client.state.horizontal_speed()
	_players = client.remote_ids().size() + 1
	queue_redraw()


func _draw() -> void:
	if client == null:
		return
	var font := get_theme_default_font()
	var c := size * 0.5
	draw_circle(c, 4.0, Color(0, 0, 0, 0.55))
	draw_circle(c, 2.5, Color.WHITE)
	# Carburante, in basso al centro.
	var w := 320.0
	var r := Rect2(c.x - w * 0.5, size.y - 58, w, 16)
	var color := FULL if fuel_shown >= 0.3 else LOW
	draw_rect(r.grow(12).grow_side(SIDE_TOP, 20), Color(0.03, 0.05, 0.08, 0.6))
	draw_rect(r, Color(1, 1, 1, 0.16))
	draw_rect(Rect2(r.position, Vector2(w * fuel_shown, r.size.y)), color)
	for i in range(1, 10):
		draw_line(r.position + Vector2(w * i / 10.0, 0), r.position + Vector2(w * i / 10.0, 16), Color(0, 0, 0, 0.35), 1.0)
	draw_string(font, r.position + Vector2(0, -8), "JETPACK", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.85))
	draw_string(font, r.position + Vector2(0, -8), "%d%%" % roundi(fuel_shown * 100), HORIZONTAL_ALIGNMENT_RIGHT, w, 16, color)
	# Velocità, in basso a destra.
	var s := Rect2(size.x - 196, size.y - 90, 160, 60)
	draw_rect(s, Color(0.03, 0.05, 0.08, 0.6))
	draw_string(font, s.position + Vector2(8, 43), speed_text, HORIZONTAL_ALIGNMENT_RIGHT, 90, 38, Color.WHITE)
	draw_string(font, s.position + Vector2(106, 43), "m/s", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.75))
	if online:
		var text := "Giocatori %d/%d" % [_players, GameConfig.MAX_PLAYERS]
		draw_rect(Rect2(24, 20, 160, 34), Color(0.03, 0.05, 0.08, 0.6))
		draw_string(font, Vector2(36, 43), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.85))
