class_name WeaponDef
extends RefCounted
## Le armi come dati [REG]. Aggiungere un'arma = aggiungere una riga a ROWS: simulazione, rete,
## HUD e bot leggono solo questi valori. Il server li impone ai client all'ingresso.
## Tempi in secondi, angoli in gradi, distanze in metri.

const MAX := 8 ## Limite del formato di rete.
const RANGE := 100.0
const MAX_PELLETS := 16
const TEXT_MAX := 32

const ROWS: Array[Dictionary] = [
	{
		"name": "Fucile d'assalto", "model": "assalto", "sound": "assalto", "automatic": true,
		"pellets": 1, "damage": 20, "head_mult": 1.5, "near": 20, "far": 45, "damage_far": 15,
		"interval": 0.10, "magazine": 30, "reload": 2.0,
		"spread_still": 1.0, "spread_move": 1.6, "spread_fly": 2.2, "spread_aim": 0.2, "spread_aim_fly": 0.6,
		"recoil_up": 0.35, "recoil_side": 0.15, "recoil_max": 3.5, "recoil_return": 12,
		"aim_time": 0.20, "zoom": 1.3, "raise_time": 0.15, "draw_time": 0.40,
	},
	{
		"name": "Fucile a pompa", "model": "pompa", "sound": "pompa", "automatic": false,
		"pellets": 8, "damage": 15, "head_mult": 1, "near": 6, "far": 16, "damage_far": 5,
		"interval": 0.80, "magazine": 6, "reload": 2.4,
		"spread_still": 3.0, "spread_move": 3.0, "spread_fly": 3.5, "spread_aim": 2.5, "spread_aim_fly": 3.0,
		"recoil_up": 3.0, "recoil_side": 0, "recoil_max": 3.5, "recoil_return": 10,
		"aim_time": 0.20, "zoom": 1.1, "raise_time": 0.15, "draw_time": 0.40,
	},
	{
		"name": "Fucile di precisione", "model": "precisione", "sound": "precisione", "automatic": false,
		"pellets": 1, "damage": 80, "head_mult": 2, "near": 0, "far": 100, "damage_far": 80,
		"interval": 1.20, "magazine": 5, "reload": 2.6,
		"spread_still": 3.0, "spread_move": 4.0, "spread_fly": 5.0, "spread_aim": 0, "spread_aim_fly": 0.4,
		"recoil_up": 4.0, "recoil_side": 0, "recoil_max": 4.0, "recoil_return": 8,
		"aim_time": 0.35, "zoom": 4, "raise_time": 0.25, "draw_time": 0.50,
	},
]

## Valori che viaggiano in rete, con minimo e massimo accettati.
const FIELDS := {
	&"automatic": [0, 1], &"pellets": [1, MAX_PELLETS], &"damage": [0, 1000], &"head_mult": [0, 100],
	&"near": [0, 1000], &"far": [0, 1000], &"damage_far": [0, 1000], &"interval": [0.016, 4.2],
	&"magazine": [1, 255], &"reload": [0.016, 60], &"spread_still": [0, 45], &"spread_move": [0, 45],
	&"spread_fly": [0, 45], &"spread_aim": [0, 45], &"spread_aim_fly": [0, 45], &"recoil_up": [0, 45],
	&"recoil_side": [0, 45], &"recoil_max": [0, 45], &"recoil_return": [0.1, 1000], &"aim_time": [0, 4.2],
	&"zoom": [1, 20], &"raise_time": [0, 4.2], &"draw_time": [0, 4.2],
}
const TEXTS: Array[StringName] = [&"name", &"model", &"sound"]

var name := "Arma" ## Mostrato in italiano.
var model := "" ## Chiave del modello; sconosciuta o vuota = predefinito.
var sound := "" ## Chiave dei suoni; sconosciuta o vuota = predefiniti.
var automatic := false
var pellets := 1
var damage := 0.0 ## Per pallino, entro `near`; cala in linea retta fino a `damage_far` a `far`.
var head_mult := 1.0
var near := 0.0
var far := 0.0
var damage_far := 0.0
var interval := 0.0
var magazine := 1
var reload := 0.0
var spread_still := 0.0
var spread_move := 0.0
var spread_fly := 0.0
var spread_aim := 0.0
var spread_aim_fly := 0.0
var recoil_up := 0.0
var recoil_side := 0.0
var recoil_max := 0.0
var recoil_return := 0.0 ## Gradi al secondo.
var aim_time := 0.0
var zoom := 1.0
var raise_time := 0.0
var draw_time := 0.0

# Gli stessi tempi in passi.
var interval_ticks := 0
var reload_ticks := 0
var aim_ticks := 0
var raise_ticks := 0
var draw_ticks := 0


static func table() -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	for row in ROWS:
		out.append(from_row(row))
	return out


static func from_row(row: Dictionary) -> WeaponDef:
	var w := WeaponDef.new()
	for key: String in row:
		w.set(key, row[key])
	w.apply_floats(w.to_floats()) # Alla precisione di rete, come GameConfig.
	return w


func to_floats() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for key: StringName in FIELDS:
		out.append(float(get(key)))
	return out


## Falso se un valore è assurdo.
func apply_floats(values: PackedFloat32Array) -> bool:
	if values.size() != FIELDS.size():
		return false
	var i := 0
	for key: StringName in FIELDS:
		var v := values[i]
		if not is_finite(v) or v < FIELDS[key][0] - 1e-4 or v > FIELDS[key][1] + 1e-4:
			return false
		set(key, v)
		i += 1
	interval_ticks = maxi(GameConfig.ticks(interval), 1)
	reload_ticks = maxi(GameConfig.ticks(reload), 1)
	aim_ticks = maxi(GameConfig.ticks(aim_time), 1)
	raise_ticks = GameConfig.ticks(raise_time)
	draw_ticks = GameConfig.ticks(draw_time)
	return far >= near


## Danno di un pallino arrivato a `distance` metri: intero, la metà verso l'alto.
func damage_at(distance: float, head: bool) -> int:
	var d := damage
	if distance > near:
		d = damage_far if distance >= far else lerpf(damage, damage_far, (distance - near) / (far - near))
	return floori(d * (head_mult if head else 1.0) + 0.5)


static func write_all(list: Array[WeaponDef]) -> PackedByteArray:
	var b := PackedByteArray([list.size()])
	for w in list:
		b.append_array(w.to_floats().to_byte_array())
		for key in TEXTS:
			var text := str(w.get(key)).left(TEXT_MAX)
			while text.to_utf8_buffer().size() > TEXT_MAX:
				text = text.left(-1)
			var t := text.to_utf8_buffer()
			b.append(t.size())
			b.append_array(t)
	return b


## Vuoto se i dati sono incompleti o assurdi.
static func read_all(b: PackedByteArray) -> Array[WeaponDef]:
	var none: Array[WeaponDef] = []
	if b.is_empty() or b[0] < 1 or b[0] > MAX:
		return none
	var out: Array[WeaponDef] = []
	var at := 1
	var size := FIELDS.size() * 4
	for i in b[0]:
		var w := WeaponDef.new()
		if at + size > b.size() or not w.apply_floats(b.slice(at, at + size).to_float32_array()):
			return none
		at += size
		for key in TEXTS:
			if at >= b.size() or b[at] > TEXT_MAX or at + 1 + b[at] > b.size():
				return none
			w.set(key, b.slice(at + 1, at + 1 + b[at]).get_string_from_utf8())
			at += 1 + b[at]
		out.append(w)
	return out if at == b.size() else none
