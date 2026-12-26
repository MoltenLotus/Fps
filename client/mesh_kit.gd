class_name MeshKit
extends RefCounted
## Costruisce modelli da codice: profili estrusi con smusso, solidi di rivoluzione, tubi e
## sezioni raccordate. Il colore sta nei vertici, quindi un modello usa pochi materiali.

var xf := Transform3D.IDENTITY ## Applicata a tutto ciò che si aggiunge.
var slot := 0 ## Superficie corrente: un materiale ciascuna.
var color := Color.WHITE
var wear := 0.16 ## Quanto sono più chiari gli spigoli.
var light := false ## Meno passi e meno facce, per ciò che si vede solo da lontano.
var bones := PackedInt32Array([0, 0]) ## Solo per i modelli con scheletro.

var _data := {} ## superficie -> [vertici, normali, colori, ossa, pesi]


func _tri(p: Array[Vector3], n: Array[Vector3], c: Array[Color], w: Array[float] = []) -> void:
	var face := (p[1] - p[0]).cross(p[2] - p[0])
	if face.length_squared() < 1e-16:
		return
	# Godot vuole le facce in senso orario: il verso si ricava dalle normali.
	var order := [0, 2, 1] if face.dot(n[0] + n[1] + n[2]) > 0.0 else [0, 1, 2]
	if not _data.has(slot):
		_data[slot] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array(), PackedFloat32Array()]
	var d: Array = _data[slot]
	var rot := xf.basis.orthonormalized()
	for i: int in order:
		d[0].append(xf * p[i])
		d[1].append((rot * n[i]).normalized())
		d[2].append(c[i])
		var k: float = w[i] if not w.is_empty() else 0.0
		d[3].append_array([bones[0], bones[1], 0, 0])
		d[4].append_array([1.0 - k, k, 0.0, 0.0])


func _quad(p: Array[Vector3], n: Array[Vector3], c: Array[Color], w: Array[float] = []) -> void:
	for t: Array in [[0, 1, 2], [0, 2, 3]]:
		var pw: Array[float] = []
		if not w.is_empty():
			pw = [w[t[0]], w[t[1]], w[t[2]]]
		_tri([p[t[0]], p[t[1]], p[t[2]]], [n[t[0]], n[t[1]], n[t[2]]], [c[t[0]], c[t[1]], c[t[2]]], pw)


## Profilo chiuso nel piano (z, y), estruso lungo X per `width` attorno a `x`, con spigoli smussati.
func extrude(profile: PackedVector2Array, width: float, bevel := 0.003, x := 0.0) -> void:
	var pts := profile.duplicate()
	if Geometry2D.is_polygon_clockwise(pts):
		pts.reverse()
	var n := pts.size()
	var edge: Array[Vector2] = []
	for i in n:
		var d := (pts[(i + 1) % n] - pts[i]).normalized()
		edge.append(Vector2(d.y, -d.x))
	if light and n > 12:
		# Da lontano bastano metà dei punti sugli angoli tondi.
		var fewer := PackedVector2Array()
		for i in range(0, n, 2):
			fewer.append(pts[i])
		pts = fewer
		n = pts.size()
		edge.clear()
		for i in n:
			var d := (pts[(i + 1) % n] - pts[i]).normalized()
			edge.append(Vector2(d.y, -d.x))
	# Smusso in più passi: da vicino gli spigoli grandi risultano tondi.
	var steps := 3 if bevel >= 0.0055 and not light else 1
	var levels: Array[PackedVector2Array] = []
	for k in steps + 1:
		var inset := bevel * (1.0 - cos(PI * 0.5 * k / steps))
		var level := PackedVector2Array()
		for i in n:
			var a := edge[(i + n - 1) % n]
			var b := edge[i]
			level.append(pts[i] - (a + b) / maxf(1.0 + a.dot(b), 0.35) * inset)
		levels.append(level)
	var inner := levels[steps]
	var half := width * 0.5
	var bright := color.lightened(wear * (0.3 if steps > 1 else 1.0)) # Il consumo si vede sugli spigoli vivi.
	for i in n:
		var j := (i + 1) % n
		var n0 := edge[i]
		var n1 := edge[i]
		if edge[(i + n - 1) % n].dot(edge[i]) > 0.7:
			n0 = (edge[(i + n - 1) % n] + edge[i]).normalized()
		if edge[j].dot(edge[i]) > 0.7:
			n1 = (edge[j] + edge[i]).normalized()
		var na := Vector3(0, n0.y, n0.x)
		var nb := Vector3(0, n1.y, n1.x)
		_quad([_side(pts[i], x - half + bevel), _side(pts[j], x - half + bevel), _side(pts[j], x + half - bevel), _side(pts[i], x + half - bevel)],
				[na, nb, nb, na], [color, color, color, color])
		for s: float in [-1.0, 1.0]:
			var cap := Vector3(s, 0, 0)
			for k in steps:
				var u0 := PI * 0.5 * (k + 0.24 * float(k == 0)) / steps
				var u1 := PI * 0.5 * (k + 1 - 0.24 * float(k == steps - 1)) / steps
				var x0 := x + s * (half - bevel + bevel * sin(PI * 0.5 * k / steps))
				var x1 := x + s * (half - bevel + bevel * sin(PI * 0.5 * (k + 1) / steps))
				_quad([_side(levels[k][i], x0), _side(levels[k][j], x0), _side(levels[k + 1][j], x1), _side(levels[k + 1][i], x1)],
						[na * cos(u0) + cap * sin(u0), nb * cos(u0) + cap * sin(u0), nb * cos(u1) + cap * sin(u1), na * cos(u1) + cap * sin(u1)],
						[bright, bright, bright, bright])
	# Si triangola il profilo intero: quello interno può ripiegarsi negli angoli stretti.
	var tris := Geometry2D.triangulate_polygon(pts)
	for s: float in [-1.0, 1.0]:
		var cap := Vector3(s, 0, 0)
		for t in range(0, tris.size(), 3):
			_tri([_side(inner[tris[t]], x + s * half), _side(inner[tris[t + 1]], x + s * half), _side(inner[tris[t + 2]], x + s * half)],
					[cap, cap, cap], [color, color, color])


func _side(p: Vector2, x: float) -> Vector3:
	return Vector3(x, p.y, p.x)


## Rettangolo (z, y) tra due angoli, con gli angoli arrotondati.
static func rect(z0: float, y0: float, z1: float, y1: float, r := 0.0) -> PackedVector2Array:
	return rounded(PackedVector2Array([Vector2(z0, y0), Vector2(z1, y0), Vector2(z1, y1), Vector2(z0, y1)]), r)


## Arrotonda ogni angolo di un profilo.
static func rounded(p: PackedVector2Array, r: float, steps := 3) -> PackedVector2Array:
	if r <= 0.0:
		return p
	var out := PackedVector2Array()
	var n := p.size()
	for i in n:
		var a := p[(i + n - 1) % n]
		var b := p[i]
		var c := p[(i + 1) % n]
		var k := minf(r, minf(a.distance_to(b), b.distance_to(c)) * 0.45)
		var from := b + (a - b).normalized() * k
		var to := b + (c - b).normalized() * k
		for s in steps + 1:
			var t := s / float(steps)
			out.append(from.lerp(b, t).lerp(b.lerp(to, t), t))
	return out


## Blocco smussato: centro e misure.
func block(at: Vector3, size: Vector3, bevel := 0.003, r := 0.0) -> void:
	extrude(rect(at.z - size.z * 0.5, at.y - size.y * 0.5, at.z + size.z * 0.5, at.y + size.y * 0.5, r), size.x, minf(bevel, size.x * 0.45), at.x)


## Come `extrude`, ma il profilo è (x, y) e lo spessore va lungo Z, da z0 a z1.
func prism(profile: PackedVector2Array, z0: float, z1: float, bevel := 0.003) -> void:
	var keep := xf
	xf = xf * Transform3D(Basis(Vector3(0, 0, -1), Vector3.UP, Vector3.RIGHT), Vector3(0, 0, (z0 + z1) * 0.5))
	extrude(profile, absf(z1 - z0), bevel)
	xf = keep


## Cornice estrusa lungo X: due profili con lo stesso numero di punti, in ordine.
func hollow(outer: PackedVector2Array, inner: PackedVector2Array, width: float, x := 0.0) -> void:
	var n := outer.size()
	var half := width * 0.5
	for i in n:
		var j := (i + 1) % n
		for side: Array in [[outer, 1.0], [inner, -1.0]]:
			var a: Vector2 = side[0][i]
			var b: Vector2 = side[0][j]
			var nn := Vector2((b - a).y, -(b - a).x).normalized()
			if nn.dot((outer[i] - inner[i]) * side[1]) < 0.0:
				nn = -nn
			var n3 := Vector3(0, nn.y, nn.x)
			_quad([_side(a, x - half), _side(b, x - half), _side(b, x + half), _side(a, x + half)], [n3, n3, n3, n3], [color, color, color, color])
		for s: float in [-1.0, 1.0]:
			var cap := Vector3(s, 0, 0)
			var bright := color.lightened(wear * 0.5)
			_quad([_side(outer[i], x + s * half), _side(outer[j], x + s * half), _side(inner[j], x + s * half), _side(inner[i], x + s * half)],
					[cap, cap, cap, cap], [bright, bright, bright, bright])


## Cornice con lo spessore lungo Z, come `prism`.
func ring(outer: PackedVector2Array, inner: PackedVector2Array, z0: float, z1: float) -> void:
	var keep := xf
	xf = xf * Transform3D(Basis(Vector3(0, 0, -1), Vector3.UP, Vector3.RIGHT), Vector3(0, 0, (z0 + z1) * 0.5))
	hollow(outer, inner, absf(z1 - z0))
	xf = keep


## Solido di rivoluzione attorno all'asse Z locale: punti (z, raggio), dal primo all'ultimo.
## Un raggio 0 chiude il solido.
func lathe(points: PackedVector2Array, segments := 16, at := Vector3.ZERO, squash := Vector2.ONE) -> void:
	if light:
		segments = maxi(segments * 3 / 5, 6)
	var outward := 1.0 if points[points.size() - 1].x > points[0].x else -1.0
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var d := (b - a).normalized()
		var nn := Vector2(-d.y, d.x) * outward # (z, r)
		var edge := absf(d.x) > 0.1 and absf(d.y) > 0.3 # Uno smusso: più chiaro.
		var c := color.lightened(wear) if edge else color
		for s in segments:
			var u0 := TAU * s / segments
			var u1 := TAU * (s + 1) / segments
			var r0 := Vector2(cos(u0), sin(u0))
			var r1 := Vector2(cos(u1), sin(u1))
			var p: Array[Vector3] = []
			var nrm: Array[Vector3] = []
			for q: Array in [[a, r0], [a, r1], [b, r1], [b, r0]]:
				p.append(at + Vector3(q[1].x * q[0].y * squash.x, q[1].y * q[0].y * squash.y, q[0].x))
				nrm.append(Vector3(q[1].x * nn.y / squash.x, q[1].y * nn.y / squash.y, nn.x).normalized())
			_quad(p, nrm, [c, c, c, c])


## Cilindro lungo Z da z0 a z1 con i bordi smussati.
func rod(at: Vector3, r: float, length: float, bevel := 0.0015, segments := 16) -> void:
	var h := length * 0.5
	lathe(PackedVector2Array([Vector2(-h, 0), Vector2(-h, r - bevel), Vector2(-h + bevel, r), Vector2(h - bevel, r), Vector2(h, r - bevel), Vector2(h, 0)]), segments, at)


## Tubo cavo lungo Z.
func pipe(at: Vector3, r: float, inner: float, length: float, bevel := 0.0015, segments := 16) -> void:
	var h := length * 0.5
	lathe(PackedVector2Array([Vector2(-h, inner), Vector2(-h, r - bevel), Vector2(-h + bevel, r), Vector2(h - bevel, r), Vector2(h, r - bevel), Vector2(h, inner)]), segments, at)
	var keep := color
	color = color.darkened(0.55)
	lathe(PackedVector2Array([Vector2(h, inner), Vector2(-h, inner)]), segments, at)
	color = keep


## Superficie raccordata tra anelli: ognuno è {at, x, y, rx, ry, w, c}: centro, assi del piano,
## raggi, peso del secondo osso, colore. `power` > 2 rende le sezioni più squadrate.
func skin(rings: Array, segments := 14, power := 2.0, close := true) -> void:
	if light and segments > 8:
		segments = segments * 4 / 5
	var grid := []
	for r: Dictionary in rings:
		var row: Array[Vector3] = []
		for s in segments:
			var u := TAU * s / segments
			var cx := signf(cos(u)) * pow(absf(cos(u)), 2.0 / power)
			var cy := signf(sin(u)) * pow(absf(sin(u)), 2.0 / power)
			row.append(r.at + r.x * (cx * r.rx) + r.y * (cy * r.ry))
		grid.append(row)
	var normals := []
	var count := rings.size()
	for i in count:
		var row: Array[Vector3] = []
		for s in segments:
			var along: Vector3 = grid[mini(i + 1, count - 1)][s] - grid[maxi(i - 1, 0)][s]
			var around: Vector3 = grid[i][(s + 1) % segments] - grid[i][(s + segments - 1) % segments]
			var nn := around.cross(along)
			var out: Vector3 = grid[i][s] - rings[i].at
			if nn.length_squared() < 1e-14:
				nn = out
			row.append(nn.normalized() * (1.0 if nn.dot(out) >= 0.0 else -1.0))
		normals.append(row)
	for i in count - 1:
		var ca: Color = rings[i].get("c", color)
		var cb: Color = rings[i + 1].get("c", color)
		var wa: float = rings[i].get("w", 0.0)
		var wb: float = rings[i + 1].get("w", 0.0)
		for s in segments:
			var t := (s + 1) % segments
			_quad([grid[i][s], grid[i][t], grid[i + 1][t], grid[i + 1][s]],
					[normals[i][s], normals[i][t], normals[i + 1][t], normals[i + 1][s]], [ca, ca, cb, cb], [wa, wa, wb, wb])
	if not close:
		return
	for i: int in [0, count - 1]:
		var out: Vector3 = (rings[i].at - rings[1 if i == 0 else count - 2].at).normalized()
		var c: Color = rings[i].get("c", color)
		var w: float = rings[i].get("w", 0.0)
		for s in segments:
			var t := (s + 1) % segments
			_tri([rings[i].at, grid[i][s], grid[i][t]], [out, (out + normals[i][s]).normalized(), (out + normals[i][t]).normalized()], [c, c, c], [w, w, w])


## Tubo a punte tonde lungo una curva morbida: dita, cinghie, ponticelli.
func tube(points: Array[Vector3], radii: Array[float], segments := 10, flat := 1.0, steps := 4) -> void:
	if light:
		steps = maxi(steps - 1, 1)
		segments = maxi(segments * 2 / 3, 5)
	var path: Array[Vector3] = []
	var rad: Array[float] = []
	var last := points.size() - 1
	for i in last:
		for s in steps:
			var t := s / float(steps)
			path.append(points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, last)], t))
			rad.append(lerpf(radii[i], radii[i + 1], t))
	path.append(points[last])
	rad.append(radii[last])
	var rings := []
	var side := Vector3.RIGHT
	for i in path.size():
		var d := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side = (side - d * side.dot(d)).normalized() if absf(side.dot(d)) < 0.95 else d.cross(Vector3.UP).normalized()
		var up := d.cross(side)
		if i == 0:
			for k in 3:
				var u := PI * 0.5 * (k + 0.35) / 3.0
				rings.append({"at": path[0] - d * rad[0] * cos(u), "x": side, "y": up, "rx": rad[0] * sin(u), "ry": rad[0] * sin(u) * flat})
		rings.append({"at": path[i], "x": side, "y": up, "rx": rad[i], "ry": rad[i] * flat})
		if i == path.size() - 1:
			for k in 3:
				var u := PI * 0.5 * (2.65 - k) / 3.0
				rings.append({"at": path[i] + d * rad[i] * cos(u), "x": side, "y": up, "rx": rad[i] * sin(u), "ry": rad[i] * sin(u) * flat})
	skin(rings, segments)


## Unisce tutto in superfici, una per materiale, in ordine di `slot`: [[slot, vertici...]...].
## Solo calcolo: si può fare in un altro thread.
func bake(skinned := false) -> Array:
	var out := []
	var slots := _data.keys()
	slots.sort()
	for s: int in slots:
		var d: Array = _data[s]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = d[0]
		arrays[Mesh.ARRAY_NORMAL] = d[1]
		arrays[Mesh.ARRAY_COLOR] = d[2]
		if skinned:
			arrays[Mesh.ARRAY_BONES] = d[3]
			arrays[Mesh.ARRAY_WEIGHTS] = d[4]
		var st := SurfaceTool.new()
		st.create_from_arrays(arrays)
		st.index()
		out.append([s, st.commit_to_arrays()])
	return out


## Mesh dalle superfici calcolate da bake(); il nome di ogni superficie è il suo `slot`.
static func build(baked: Array) -> ArrayMesh:
	if baked.is_empty():
		return null
	var mesh := ArrayMesh.new()
	for b: Array in baked:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b[1])
		mesh.surface_set_name(mesh.get_surface_count() - 1, str(b[0]))
	return mesh
