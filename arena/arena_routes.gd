class_name ArenaRoutes
extends RefCounted
## Percorsi dell'arena come dati, per i bot: punti e passaggi speciali. I tratti a piedi tra punti
## alla stessa quota si ricavano da soli dalla geometria. Una mappa nuova = altri punti e passaggi.

enum Kind {
	WALK, ## A piedi, in linea retta. Vale anche per rampe e discese da un bordo.
	JUMP, ## Un salto semplice verso un piano poco più alto.
	JET, ## Salto e spinta verso un piano alto, partendo di fronte al bordo.
	SLIDE, ## Scivolata sotto un ostacolo a metà tratto; `at`: metri dalla partenza all'ingresso.
	WALL, ## Corsa su un muro; `at`: metri dalla partenza al salto, `side`: verso la parete.
	CLIMB, ## Salto contro un ostacolo da scavalcare, o su cui salire se `b` sta più in alto.
}

const MAX_WALK := 20.0 ## Lunghezza massima di un tratto ricavato da solo.

const POINTS := {
	# Suolo, a nord del corridoio.
	"nord_ovest": Vector3(-26, 0, -11), "nord_1": Vector3(-17, 0, -12), "nord_2": Vector3(-8, 0, -12),
	"nord_3": Vector3(1, 0, -12), "nord_4": Vector3(11, 0, -12), "nord_5": Vector3(20, 0, -11),
	"nord_est": Vector3(28.4, 0, -14), "sotto_ovest": Vector3(-17.5, 0, -17), "sotto_est": Vector3(20.5, 0, -17),
	# Corridoio, con le partenze delle corse sui muri.
	"corridoio_o": Vector3(-11, 0, -7), "corridoio": Vector3(0, 0, -7), "corridoio_e": Vector3(11, 0, -7),
	"muro_no": Vector3(-14, 0, -8.45), "muro_se": Vector3(14, 0, -5.55),
	"muro_so": Vector3(-14, 0, -5.55), "muro_ne": Vector3(14, 0, -8.45),
	# Centro e zona coperta.
	"ovest": Vector3(-28, 0, 0), "coperto": Vector3(-21, 0, 1), "coperto_n": Vector3(-21, 0, -6),
	"centro_o": Vector3(-13, 0, 1), "centro_1": Vector3(-5, 0, 1), "centro_2": Vector3(4, 0, 2),
	"centro_e": Vector3(13, 0, 1), "davanti_media": Vector3(18.8, 0, -1), "est": Vector3(28.5, 0, 1),
	# Sud, con passaggio basso, rampa e piattaforma bassa.
	"sud_ovest": Vector3(-26, 0, 12), "basso_o": Vector3(-21, 0, 13.5), "basso_e": Vector3(-6, 0, 13.5),
	"coperto_s": Vector3(-20, 0, 8), "sud_1": Vector3(-13.5, 0, 17.5), "sud_2": Vector3(-2, 0, 17),
	"dietro_rampa": Vector3(6, 0, 17), "sud_3": Vector3(11, 0, 17), "sud_4": Vector3(20, 0, 16), "sud_est": Vector3(28.4, 0, 12),
	"gradino_o": Vector3(10.3, 0, 12), "gradino_e": Vector3(18, 0, 12), "centro_s": Vector3(11, 0, 6),
	"piede_rampa": Vector3(-4, 0, 9.6), "davanti_alta": Vector3(18.5, 0, 6),
	# Ai lati dei muretti e davanti alle casse.
	"muretto_o": Vector3(-11.5, 0, 5), "muretto_e": Vector3(-6.5, 0, 5),
	"cassa_o": Vector3(4.5, 0, 4.5), "cassa_n": Vector3(-10.5, 0, 6.8),
	# In alto.
	"rampa": Vector3(6, 3, 9.6), "rampa_s": Vector3(6, 3, 13), "bassa": Vector3(14, 1, 12),
	"media": Vector3(24, 4, -1), "media_n": Vector3(24, 4, -3), "alta": Vector3(24, 8, 5),
	"cassa_c": Vector3(8, 1.5, 4.5), "cassa_s": Vector3(-10.5, 1.8, 10),
	"vuoto_o": Vector3(-28.5, 4, -18.95), "vuoto_o2": Vector3(-23, 4, -17),
	"vuoto_e": Vector3(16.5, 4, -18.95), "vuoto_e2": Vector3(11, 4, -17),
}

const PASSAGES: Array[Dictionary] = [
	{"from": "piede_rampa", "to": "rampa", "kind": Kind.WALK, "both": true},
	{"from": "gradino_o", "to": "bassa", "kind": Kind.JUMP},
	{"from": "gradino_e", "to": "bassa", "kind": Kind.JUMP},
	{"from": "bassa", "to": "gradino_o", "kind": Kind.WALK},
	{"from": "bassa", "to": "gradino_e", "kind": Kind.WALK},
	{"from": "davanti_media", "to": "media", "kind": Kind.JET},
	{"from": "media", "to": "alta", "kind": Kind.JET},
	{"from": "sotto_ovest", "to": "vuoto_o2", "kind": Kind.JET},
	{"from": "sotto_est", "to": "vuoto_e", "kind": Kind.JET},
	{"from": "dietro_rampa", "to": "rampa_s", "kind": Kind.JET},
	{"from": "media", "to": "davanti_media", "kind": Kind.WALK},
	{"from": "media_n", "to": "nord_5", "kind": Kind.WALK},
	{"from": "alta", "to": "davanti_alta", "kind": Kind.WALK},
	{"from": "rampa", "to": "centro_2", "kind": Kind.WALK},
	{"from": "rampa_s", "to": "sud_3", "kind": Kind.WALK},
	{"from": "vuoto_o2", "to": "nord_1", "kind": Kind.WALK},
	{"from": "vuoto_e2", "to": "nord_4", "kind": Kind.WALK},
	{"from": "basso_o", "to": "basso_e", "kind": Kind.SLIDE, "at": 7.0, "both": true},
	{"from": "muro_no", "to": "muro_ne", "kind": Kind.WALL, "at": 5.0, "side": Vector3(0, 0, -1)},
	{"from": "muro_ne", "to": "muro_no", "kind": Kind.WALL, "at": 5.0, "side": Vector3(0, 0, -1)},
	{"from": "muro_so", "to": "muro_se", "kind": Kind.WALL, "at": 5.0, "side": Vector3(0, 0, 1)},
	{"from": "muro_se", "to": "muro_so", "kind": Kind.WALL, "at": 5.0, "side": Vector3(0, 0, 1)},
	{"from": "muretto_o", "to": "muretto_e", "kind": Kind.CLIMB, "both": true},
	{"from": "sud_3", "to": "sud_4", "kind": Kind.CLIMB, "both": true},
	{"from": "cassa_o", "to": "cassa_c", "kind": Kind.CLIMB},
	{"from": "cassa_c", "to": "centro_s", "kind": Kind.WALK},
	{"from": "cassa_n", "to": "cassa_s", "kind": Kind.CLIMB},
	{"from": "cassa_s", "to": "cassa_n", "kind": Kind.WALK},
	# Il vuoto di 28 m: parete per tutta la sua durata, salto e jetpack.
	{"from": "vuoto_o", "to": "vuoto_e", "kind": Kind.WALL, "at": 8.0, "side": Vector3(0, 0, -1), "hold": 80, "jet": true},
	{"from": "vuoto_e", "to": "vuoto_o", "kind": Kind.WALL, "at": 8.0, "side": Vector3(0, 0, -1), "hold": 80, "jet": true},
]


class Link:
	var id := 0
	var from := 0
	var to := 0
	var kind := Kind.WALK
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	var dir := Vector3.ZERO ## Orizzontale.
	var length := 0.0 ## Orizzontale.
	var at := 0.0
	var side := Vector3.ZERO
	var hold := 0 ## Passi sulla parete prima del salto; 0 = a piacere.
	var jet := false ## Dopo il salto dalla parete si prosegue con il jetpack.


var names: Array[String] = []
var points: Array[Vector3] = []
var links: Array[Link] = []
var exits: Array = [] ## Per ogni punto, i Link che ne partono.
var passages: Array[Link] = [] ## Solo quelli speciali: né tratti a piedi né salti semplici.


func _init(world: SimWorld, points_ := POINTS, passages_ := PASSAGES) -> void:
	for key: String in points_:
		names.append(key)
		points.append(points_[key])
		exits.append([] as Array[Link])
	for p in passages_:
		_add(names.find(p.from), names.find(p.to), p)
		if p.get("both", false):
			_add(names.find(p.to), names.find(p.from), p)
	for l in passages:
		if l.kind == Kind.CLIMB: # Distanza dall'ostacolo, a un'altezza che non è un gradino.
			var hit := world.ray(l.a + Vector3(0, 0.4, 0), Vector3(l.b.x, l.a.y + 0.4, l.b.z), SimWorld.LAYER_SOLID)
			l.at = l.a.distance_to(hit.position - Vector3(0, 0.4, 0)) if not hit.is_empty() else 0.0
	for i in points.size():
		for k in range(i + 1, points.size()):
			if walkable(world, points[i], points[k]):
				_add(i, k, {"kind": Kind.WALK})
				_add(k, i, {"kind": Kind.WALK})


func _add(from: int, to: int, data: Dictionary) -> void:
	var l := Link.new()
	l.id = links.size()
	l.from = from
	l.to = to
	l.a = points[from]
	l.b = points[to]
	var flat := Vector3(l.b.x - l.a.x, 0, l.b.z - l.a.z)
	l.length = flat.length()
	l.dir = flat.normalized()
	for key: String in ["kind", "at", "side", "hold", "jet"]:
		if data.has(key):
			l.set(key, data[key])
	links.append(l)
	exits[from].append(l)
	if l.kind >= Kind.JET:
		passages.append(l)


## Linea retta alla stessa quota, libera per chi sta in piedi e con il suolo sotto.
static func walkable(world: SimWorld, a: Vector3, b: Vector3) -> bool:
	var d := b - a
	if absf(d.y) > 0.1 or d.length() > MAX_WALK or world.sweep(a + Vector3(0, 0.05, 0), d, false):
		return false
	var n := ceili(d.length())
	for i in range(1, n):
		var p := a + d * i / n
		if world.ray(p + Vector3(0, 0.1, 0), p - Vector3(0, 0.3, 0)).is_empty():
			return false
	return true
