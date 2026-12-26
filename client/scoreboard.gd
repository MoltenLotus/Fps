class_name Scoreboard
extends Control
## Classifica. Durante la partita sta nella metà alta e lascia libero il mirino; a fine partita
## occupa il centro, con il risultato.

const COLUMNS := [["#", 0.08, HORIZONTAL_ALIGNMENT_CENTER], ["Nome", 0.48, HORIZONTAL_ALIGNMENT_LEFT],
		["Uccisioni", 0.24, HORIZONTAL_ALIGNMENT_RIGHT], ["Morti", 0.16, HORIZONTAL_ALIGNMENT_RIGHT]]

var hud: Hud
var winners: Array[int] = []


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _over() -> bool:
	return hud.client.phase == Protocol.Phase.OVER


## Righe mostrate: posizione, nome, uccisioni, morti. A pari merito la posizione è la stessa.
func rows() -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	var scores := hud.client.scores
	var place := 0
	for i in scores.size():
		var v := scores[i]
		if i == 0 or not v.ties(scores[i - 1]):
			place = i + 1
		out.append(PackedStringArray([str(place), hud.client.display_name(v.id), str(v.kills), str(v.deaths)]))
	return out


func result_text() -> String:
	if winners.size() > 1:
		return "Pari merito: " + ", ".join(winners.map(func(id: int) -> String: return hud.client.display_name(id)))
	if winners.is_empty():
		return "Partita finita"
	return "Hai vinto" if winners[0] == hud.client.id else "Vince " + hud.client.display_name(winners[0])


func row_height() -> float:
	return 32.0 if _over() else 22.0


func panel_rect() -> Rect2:
	var count := hud.client.scores.size() + 1
	if _over():
		var h := count * row_height() + 76.0
		return Rect2(size.x * 0.5 - 240, size.y * 0.5 - h * 0.5, 480, h)
	return Rect2(size.x * 0.5 - 215, 68, 430, count * row_height() + 10.0)


func _draw() -> void:
	if hud.client == null or hud.client.sim == null:
		return
	var r := panel_rect()
	var h := row_height()
	var font_size := 20 if _over() else 15
	draw_rect(r, Color(Hud.BACK, 0.85 if _over() else 0.74))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Hud.OWN)
	var y := r.position.y + 5.0
	if _over():
		Hud.write(self, Vector2(r.position.x + 20, y + 46), result_text(), 30, Hud.TEXT, r.size.x - 40, HORIZONTAL_ALIGNMENT_CENTER)
		y += 68.0
	_row(r, y, h, COLUMNS.map(func(c: Array) -> String: return c[0]), font_size - 2, Hud.SOFT)
	var scores := hud.client.scores
	var lines := rows()
	for i in lines.size():
		y += h
		var own := scores[i].id == hud.client.id
		if own:
			draw_rect(Rect2(r.position.x, y, r.size.x, h), Color(Hud.OWN, 0.16))
		_row(r, y, h, lines[i], font_size, Hud.OWN if own else Hud.TEXT)


func _row(r: Rect2, y: float, h: float, cells: Variant, font_size: int, color: Color) -> void:
	var x := r.position.x + 8.0
	for i in COLUMNS.size():
		var w: float = (r.size.x - 16.0) * COLUMNS[i][1]
		Hud.write(self, Vector2(x + 4, y + h * 0.5 + font_size * 0.36), cells[i], font_size, color, w - 8.0, COLUMNS[i][2])
		x += w
