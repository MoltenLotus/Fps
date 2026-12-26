class_name ArenaData
extends RefCounted
## Arena di prova descritta come dati: la usano fisica (SimWorld) e grafica (ArenaView).
## Assi: X lungo 60 m, Z largo 40 m, Y in alto. Misure in metri.

const HALF_X := 30.0
const HALF_Z := 20.0
const CEILING := 20.0

const SPAWNS: Array[Vector3] = [
	Vector3(-26, 0.01, -10), Vector3(26, 0.01, 14), Vector3(26, 0.01, -10), Vector3(-26, 0.01, 10),
	Vector3(0, 0.01, -12), Vector3(-4, 0.01, 17), Vector3(-13, 0.01, 2), Vector3(14, 0.01, 2),
	Vector3(13, 0.01, -11), Vector3(-13, 0.01, -12),
]


static func box(kind: String, from: Vector3, to: Vector3) -> Dictionary:
	return {"kind": kind, "pos": (from + to) * 0.5, "size": to - from}


## Cuneo che sale verso +X partendo da `from` (spigolo basso, Z minima).
static func ramp(kind: String, from: Vector3, height: float, angle_deg: float, width: float) -> Dictionary:
	var length := height / tan(deg_to_rad(angle_deg))
	return {"kind": kind, "pos": from, "points": PackedVector3Array([
		Vector3.ZERO, Vector3(length, 0, 0), Vector3(length, height, 0),
		Vector3(0, 0, width), Vector3(length, 0, width), Vector3(length, height, width)])}


static func boundary(from: Vector3, to: Vector3) -> Dictionary:
	var b := box("boundary", from, to)
	b.boundary = true
	return b


static func pieces() -> Array:
	var out := [
		box("floor", Vector3(-HALF_X, -0.5, -HALF_Z), Vector3(HALF_X, 0, HALF_Z)),
		# Vuoto di 28 m tra due piattaforme a 4 m, con parete laterale continua.
		box("platform", Vector3(-30, 0, -19.5), Vector3(-20, 4, -14.5)),
		box("platform", Vector3(8, 0, -19.5), Vector3(18, 4, -14.5)),
		box("run_wall", Vector3(-22, 0, -20), Vector3(10, 10, -19.5)),
		# Corridoio per i muri: 16 m, alto 6 m, pareti distanti 4 m.
		box("run_wall", Vector3(-8, 0, -9.5), Vector3(8, 6, -9)),
		box("run_wall", Vector3(-8, 0, -5), Vector3(8, 6, -4.5)),
		# Piattaforme: bassa, media, alta.
		box("platform", Vector3(12, 0, 10), Vector3(16, 1, 14)),
		box("platform", Vector3(21, 0, -4), Vector3(27, 4, 2)),
		box("platform_high", Vector3(21, 0, 2), Vector3(27, 8, 8)),
		# Muretti da scavalcare e casse su cui arrampicarsi.
		box("low_wall", Vector3(-9.2, 0, 3), Vector3(-8.8, 0.9, 7)),
		box("low_wall", Vector3(15, 0, 15.5), Vector3(15.4, 1, 18.5)),
		box("crate", Vector3(7, 0, 3.5), Vector3(9, 1.5, 5.5)),
		box("crate", Vector3(-11.5, 0, 9), Vector3(-9.5, 1.8, 11)),
		# Passaggio basso: luce 1,2 m, lungo 1 m.
		box("tunnel", Vector3(-14, 1.2, 12), Vector3(-13, 2.2, 15)),
		box("tunnel", Vector3(-14, 0, 12), Vector3(-13, 1.2, 12.4)),
		box("tunnel", Vector3(-14, 0, 14.6), Vector3(-13, 1.2, 15)),
		# Zona coperta: soffitto a 3 m.
		box("cover", Vector3(-26, 3, -3), Vector3(-16, 3.4, 5)),
		# Rampe da 30° e 50° verso lo stesso ripiano a 3 m.
		box("block", Vector3(3.2, 0, 8), Vector3(8.2, 3, 14.5)),
		ramp("ramp_ok", Vector3(3.2 - 3.0 / tan(deg_to_rad(30.0)), 0, 8), 3.0, 30.0, 3.25),
		ramp("ramp_no", Vector3(3.2 - 3.0 / tan(deg_to_rad(50.0)), 0, 11.25), 3.0, 50.0, 3.25),
	]
	for x: float in [-26.0, -16.5]:
		for z: float in [-3.0, 4.5]:
			out.append(box("cover", Vector3(x, 0, z), Vector3(x + 0.5, 3, z + 0.5)))
	out.append(boundary(Vector3(-HALF_X - 1, -12, -HALF_Z - 1), Vector3(-HALF_X, 21, HALF_Z + 1)))
	out.append(boundary(Vector3(HALF_X, -12, -HALF_Z - 1), Vector3(HALF_X + 1, 21, HALF_Z + 1)))
	out.append(boundary(Vector3(-HALF_X, -12, -HALF_Z - 1), Vector3(HALF_X, 21, -HALF_Z)))
	out.append(boundary(Vector3(-HALF_X, -12, HALF_Z), Vector3(HALF_X, 21, HALF_Z + 1)))
	out.append(boundary(Vector3(-HALF_X, CEILING, -HALF_Z), Vector3(HALF_X, 21, HALF_Z)))
	return out
