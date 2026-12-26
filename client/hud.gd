class_name Hud
extends Control
## Interfaccia di gioco: solo lettura della partita locale, a ogni fotogramma. Qui stanno i
## pannelli; mirino, reticolo, colpi a segno e direzione dei danni sono in HudAim, dietro ai
## pannelli, la classifica in Scoreboard, davanti.

const TEXT := Color(0.96, 0.96, 0.95)
const SOFT := Color(0.96, 0.96, 0.95, 0.68)
const OWN := Color("e0b566") ## Tutto ciò che riguarda il giocatore locale.
const FUEL := Color("a9bccb")
const LOW := Color("ff9838")
const DANGER := Color("e5533d")
const BACK := Color(0.04, 0.045, 0.055, 0.66)
const FPS_INTERVAL_USEC := 500_000
const LOW_HP := 35
const FEED_TIME := 5.0
const FEED_ROWS := 4
const FEED_WIDTH := 372.0

var client: GameClient: set = _set_client
var player_input: PlayerInput
var settings: Settings
var online := false
var frozen := false ## Pausa in solitaria: il tempo di avvisi e segni non scorre.
var menu_open := false ## Con un menu aperto resta solo il contatore FPS.

# Valori mostrati.
var fuel_shown := 1.0
var speed_text := ""
var fps_text := "" ## Vuoto fino alla prima misura.
var hp_shown := 0
var weapon_text := ""
var ammo_text := ""
var reload_shown := -1.0 ## Avanzamento della ricarica da 0 a 1; negativo = nessuna.
var time_text := ""
var own_text := ""
var rival_text := ""
var protection_text := ""
var death_text := ""
var respawn_text := ""
var feed: Array[Dictionary] = [] ## {killer, victim, weapon, head, until}: il più recente in fondo.
var aim := HudAim.new()
var board := Scoreboard.new()

var _now := 0.0
var _humans := 0
var _time_low := false
var _killed_by: Protocol.Kill
var _fps_since := 0 ## Inizio dell'intervallo in corso, in microsecondi.
var _fps_frames := 0 ## Fotogrammi disegnati fino a quell'inizio.


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	aim.hud = self
	board.hud = self
	add_child(aim)
	add_child(board)


func _ready() -> void:
	_fps_since = Time.get_ticks_usec()
	_fps_frames = Engine.get_frames_drawn()


func _set_client(c: GameClient) -> void:
	var links := {&"killed": _on_killed, &"respawned": _on_respawned, &"match_changed": _on_match_changed,
			&"hit_confirmed": aim.on_hit, &"damaged": aim.on_damage}
	for name_: StringName in links:
		if client != null:
			client.disconnect(name_, links[name_])
		if c != null:
			c.connect(name_, links[name_])
	client = c
	feed.clear()
	_killed_by = null
	board.winners = []
	aim.clear()
	refresh()


func _process(delta: float) -> void:
	_measure_fps()
	if not frozen:
		advance(delta)
	refresh()


## Fa scorrere il tempo di avvisi, segni e archi.
func advance(delta: float) -> void:
	_now += delta
	feed = feed.filter(func(f: Dictionary) -> bool: return f.until > _now)
	aim.advance(delta)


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


# --- Posizioni: nessun riquadro tocca gli altri né l'area del mirino ---

func fuel_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 172, size.y - 82, 344, 52)


func speed_rect() -> Rect2:
	return Rect2(size.x - 176, size.y - 82, 152, 52)


func weapon_rect() -> Rect2:
	return Rect2(size.x - 284, size.y - 186, 260, 96)


func hp_rect() -> Rect2:
	return Rect2(24, size.y - 82, 260, 52)


func protection_rect() -> Rect2:
	return Rect2(24, size.y - 118, 260, 28)


func match_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 200, 14, 400, 46)


func players_rect() -> Rect2:
	return Rect2(24, 20, 160, 34)


func fps_rect() -> Rect2:
	return Rect2(size.x - 144, 20, 120, 34)


func feed_rect(row: int) -> Rect2:
	return Rect2(size.x - 24 - FEED_WIDTH, 64 + row * 30, FEED_WIDTH, 26)


func death_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 270, size.y * 0.5 + 100, 540, 84)


# --- Eventi ---

func _on_killed(k: Protocol.Kill) -> void:
	feed.append({"killer": k.killer, "victim": k.victim, "weapon": _weapon_name(k.weapon), "head": k.head,
			"names": [client.display_name(k.killer), client.display_name(k.victim)], "until": _now + FEED_TIME})
	if feed.size() > FEED_ROWS:
		feed.pop_front()
	if k.victim == client.id:
		_killed_by = k


func _on_respawned() -> void:
	_killed_by = null
	aim.clear()


func _on_match_changed(m: Protocol.MatchChange) -> void:
	board.winners = m.winners
	if m.phase != Protocol.Phase.OVER:
		feed.clear()


func _weapon_name(index: int) -> String:
	return client.cfg.weapons[index].name if index < client.cfg.weapons.size() else "Arma"


# --- Valori ---

func refresh() -> void:
	queue_redraw()
	aim.queue_redraw()
	board.queue_redraw()
	if client == null or client.sim == null:
		return
	var s := client.state
	var w := client.cfg.weapons[s.weapon]
	fuel_shown = s.fuel
	speed_text = "%.1f" % s.horizontal_speed()
	hp_shown = client.vitals.hp
	weapon_text = w.name
	ammo_text = "%d / %d" % [s.ammo(client.cfg), w.magazine]
	reload_shown = 1.0 - float(s.reload) / w.reload_ticks if s.reload > 0 else -1.0
	protection_text = "Protezione %s s" % _decimal(client.vitals.protection) if client.vitals.protection > 0 and not s.dead else ""
	_refresh_match()
	death_text = ""
	respawn_text = ""
	if s.dead and client.phase != Protocol.Phase.OVER:
		if _killed_by == null:
			death_text = "Sei morto"
		elif _killed_by.killer == 0:
			death_text = "Sei caduto"
		else:
			death_text = "Ucciso da %s con %s" % [client.display_name(_killed_by.killer), _weapon_name(_killed_by.weapon)]
		respawn_text = "Ricompari tra %s s" % _decimal(client.vitals.respawn_in)
	board.visible = not menu_open and (client.phase == Protocol.Phase.OVER or (player_input != null and player_input.wants_scores()))


func _refresh_match() -> void:
	var secs := ceili(client.time_left / float(GameConfig.TICK_RATE))
	own_text = ""
	rival_text = ""
	_humans = 0
	_time_low = client.phase == Protocol.Phase.PLAYING and secs <= 30
	for v in client.scores:
		_humans += int(not v.bot)
		if v.id == client.id:
			own_text = "Tu  %d" % v.kills
		elif rival_text == "":
			rival_text = "%s  %d" % [v.display_name(), v.kills]
	match client.phase:
		Protocol.Phase.PLAYING:
			time_text = "%d:%02d" % [secs / 60, secs % 60]
		Protocol.Phase.OVER:
			time_text = "Nuova partita tra %d s" % secs
		_:
			time_text = "Allenamento"


static func _decimal(ticks: int) -> String:
	return ("%.1f" % (ticks / float(GameConfig.TICK_RATE))).replace(".", ",")


# --- Disegno ---

func _draw() -> void:
	if client == null or client.sim == null:
		return
	if settings.show_fps and fps_text != "":
		var f := fps_rect()
		draw_rect(f, BACK)
		write(self, f.position + Vector2(8, 24), fps_text, 20, TEXT, f.size.x - 20, HORIZONTAL_ALIGNMENT_RIGHT)
	if menu_open:
		return
	_draw_hp()
	_draw_fuel()
	_draw_weapon()
	_draw_match()
	_draw_feed()
	_draw_death()


## Testo con un'ombra sottile, leggibile anche fuori dai riquadri.
static func write(on: CanvasItem, at: Vector2, text: String, font_size: int, color: Color, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	on.draw_string(font, at + Vector2(1, 1), text, align, width, font_size, Color(0, 0, 0, 0.5 * color.a))
	on.draw_string(font, at, text, align, width, font_size, color)


static func text_width(text: String, font_size: int) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _bar(r: Rect2, value: float, color: Color) -> void:
	draw_rect(r, Color(1, 1, 1, 0.16))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(value, 0.0, 1.0), r.size.y)), color)


func _draw_hp() -> void:
	var r := hp_rect()
	var color := DANGER if hp_shown < LOW_HP else TEXT
	draw_rect(r, BACK)
	draw_rect(Rect2(r.position, Vector2(3, r.size.y)), color)
	write(self, r.position + Vector2(14, 38), str(hp_shown), 34, color, 66)
	write(self, r.position + Vector2(86, 22), "VITA", 13, SOFT)
	_bar(Rect2(r.position + Vector2(86, 30), Vector2(160, 8)), hp_shown / float(client.cfg.max_hp), color)
	if protection_text != "":
		var p := protection_rect()
		draw_rect(p, BACK)
		draw_rect(Rect2(p.position, Vector2(3, p.size.y)), OWN)
		write(self, p.position + Vector2(14, 20), protection_text, 16, OWN)


func _draw_fuel() -> void:
	var r := fuel_rect()
	var color := FUEL if fuel_shown >= 0.3 else LOW
	draw_rect(r, BACK)
	write(self, r.position + Vector2(12, 22), "JETPACK", 13, SOFT)
	write(self, r.position + Vector2(12, 22), "%d%%" % roundi(fuel_shown * 100), 14, color, 320, HORIZONTAL_ALIGNMENT_RIGHT)
	_bar(Rect2(r.position + Vector2(12, 30), Vector2(320, 8)), fuel_shown, color)
	var s := speed_rect()
	draw_rect(s, BACK)
	write(self, s.position + Vector2(8, 38), speed_text, 32, TEXT, 86, HORIZONTAL_ALIGNMENT_RIGHT)
	write(self, s.position + Vector2(102, 38), "m/s", 16, SOFT)


func _draw_weapon() -> void:
	var r := weapon_rect()
	draw_rect(r, BACK)
	write(self, r.position + Vector2(14, 24), weapon_text, 16, TEXT, r.size.x - 28)
	# Una tacca per arma: quella in mano è piena.
	var count := client.cfg.weapons.size()
	for i in count:
		var tick := Rect2(r.position + Vector2(14 + i * 22, 86), Vector2(18, 3))
		draw_rect(tick, OWN if i == client.state.weapon else Color(1, 1, 1, 0.25))
	if reload_shown >= 0.0:
		write(self, r.position + Vector2(14, 56), "Ricarica", 20, OWN)
		write(self, r.position + Vector2(14, 56), "%d%%" % floori(reload_shown * 100), 20, OWN, r.size.x - 28, HORIZONTAL_ALIGNMENT_RIGHT)
		_bar(Rect2(r.position + Vector2(14, 66), Vector2(r.size.x - 28, 6)), reload_shown, OWN)
	else:
		var few: bool = client.state.ammo(client.cfg) * 4 <= client.cfg.weapons[client.state.weapon].magazine
		write(self, r.position + Vector2(14, 66), ammo_text, 36, LOW if few else TEXT, r.size.x - 28, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_match() -> void:
	var r := match_rect()
	draw_rect(r, BACK)
	if client.phase == Protocol.Phase.PLAYING:
		write(self, r.position + Vector2(150, 33), time_text, 26, LOW if _time_low else TEXT, 100, HORIZONTAL_ALIGNMENT_CENTER)
		write(self, r.position + Vector2(8, 30), own_text, 18, OWN, 138, HORIZONTAL_ALIGNMENT_CENTER)
		write(self, r.position + Vector2(254, 30), rival_text, 17, TEXT, 138, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		write(self, r.position + Vector2(10, 30), time_text, 20, TEXT, r.size.x - 20, HORIZONTAL_ALIGNMENT_CENTER)
	if online:
		var p := players_rect()
		draw_rect(p, BACK)
		write(self, p.position + Vector2(12, 23), "Giocatori %d/%d" % [_humans, GameConfig.MAX_PLAYERS], 17, SOFT)


## Chi, arma, vittima. Le righe si allineano a destra; la più recente è in basso.
func _draw_feed() -> void:
	for i in feed.size():
		var f := feed[i]
		var parts := []
		if f.killer == 0:
			parts = [[f.names[1], f.victim], ["sei caduto" if f.victim == client.id else "è caduto", -1]]
		else:
			parts = [[f.names[0], f.killer], [f.weapon + (" · testa" if f.head else ""), -1], [f.names[1], f.victim]]
		var font_size := 15
		var width := INF
		while width > FEED_WIDTH - 20:
			font_size -= 1
			width = -12.0
			for p: Array in parts:
				width += text_width(p[0], font_size) + 12.0
		var r := feed_rect(i)
		var mine: bool = client.id in [f.killer, f.victim]
		var x := r.end.x - width - 10
		draw_rect(Rect2(x - 10, r.position.y, width + 20, r.size.y), BACK)
		if mine:
			draw_rect(Rect2(x - 10, r.position.y, 2, r.size.y), OWN)
		for p: Array in parts:
			var color := SOFT if p[1] < 0 else OWN if p[1] == client.id else TEXT
			write(self, Vector2(x, r.position.y + 18), p[0], font_size, color)
			x += text_width(p[0], font_size) + 12.0


func _draw_death() -> void:
	if death_text == "":
		return
	var r := death_rect()
	draw_rect(r, BACK)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), DANGER)
	write(self, r.position + Vector2(16, 36), death_text, 22, TEXT, r.size.x - 32, HORIZONTAL_ALIGNMENT_CENTER)
	write(self, r.position + Vector2(16, 66), respawn_text, 18, SOFT, r.size.x - 32, HORIZONTAL_ALIGNMENT_CENTER)
