class_name Hud
extends Control
## Barra del carburante e velocità, lette a ogni fotogramma dalla simulazione locale, e
## contatore dei fotogrammi disegnati.

const FULL := Color("35d0c0")
const LOW := Color("ff9838")
const BACK := Color(0.03, 0.05, 0.08, 0.6)
const FPS_INTERVAL_USEC := 500_000

var client: GameClient
var settings: Settings
var online := false
var fuel_shown := 1.0
var speed_text := ""
var fps_text := "" ## Vuoto fino alla prima misura.
var _players := 0
var _fps_since := 0 ## Inizio dell'intervallo in corso, in microsecondi.
var _fps_frames := 0 ## Fotogrammi disegnati fino a quell'inizio.


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _ready() -> void:
	_fps_since = Time.get_ticks_usec()
	_fps_frames = Engine.get_frames_drawn()


func _process(_delta: float) -> void:
	_measure_fps()
	refresh()


## Misura anche da nascosto, così appena riacceso il contatore ha già un valore attuale.
func _measure_fps() -> void:
	var now := Time.get_ticks_usec()
	var elapsed := now - _fps_since
	if elapsed < FPS_INTERVAL_USEC:
		return
	var drawn := Engine.get_frames_drawn()
	fps_text = "%d FPS" % roundi((drawn - _fps_frames) * 1e6 / elapsed)
	_fps_since = now
	_fps_frames = drawn


func fuel_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 172, size.y - 90, 344, 60)


func speed_rect() -> Rect2:
	return Rect2(size.x - 196, size.y - 90, 160, 60)


func players_rect() -> Rect2:
	return Rect2(24, 20, 160, 34)


func fps_rect() -> Rect2:
	return Rect2(size.x - 144, 20, 120, 34)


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
	draw_rect(fuel_rect(), BACK)
	draw_rect(r, Color(1, 1, 1, 0.16))
	draw_rect(Rect2(r.position, Vector2(w * fuel_shown, r.size.y)), color)
	for i in range(1, 10):
		draw_line(r.position + Vector2(w * i / 10.0, 0), r.position + Vector2(w * i / 10.0, 16), Color(0, 0, 0, 0.35), 1.0)
	draw_string(font, r.position + Vector2(0, -8), "JETPACK", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.85))
	draw_string(font, r.position + Vector2(0, -8), "%d%%" % roundi(fuel_shown * 100), HORIZONTAL_ALIGNMENT_RIGHT, w, 16, color)
	# Velocità, in basso a destra.
	var s := speed_rect()
	draw_rect(s, BACK)
	draw_string(font, s.position + Vector2(8, 43), speed_text, HORIZONTAL_ALIGNMENT_RIGHT, 90, 38, Color.WHITE)
	draw_string(font, s.position + Vector2(106, 43), "m/s", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.75))
	if online:
		var text := "Giocatori %d/%d" % [_players, GameConfig.MAX_PLAYERS]
		draw_rect(players_rect(), BACK)
		draw_string(font, Vector2(36, 43), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.85))
	if settings.show_fps and fps_text != "":
		var f := fps_rect()
		draw_rect(f, BACK)
		draw_string(font, f.position + Vector2(8, 24), fps_text, HORIZONTAL_ALIGNMENT_RIGHT, f.size.x - 20, 20, Color.WHITE)
