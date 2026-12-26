class_name ArenaView
extends Node3D
## Disegna l'arena dagli stessi dati usati dalla fisica. Una sola mesh per tipo di
## superficie: poche chiamate di disegno, adatte alla grafica integrata.

const COLORS := {
	"floor": Color("59626d"), "platform": Color("76828f"), "platform_high": Color("7d759c"),
	"run_wall": Color("1c8580"), "tunnel": Color("a98a3c"), "cover": Color("66707d"),
	"block": Color("76828f"), "ramp_ok": Color("5c8f50"), "ramp_no": Color("a35044"),
	"low_wall": Color("6f7d74"), "crate": Color("7b7263"),
}
const EDGE := {"run_wall": Color("6ffff0"), "platform": Color("ffb35c"), "platform_high": Color("ffb35c"), "tunnel": Color("ffe28a"),
	"low_wall": Color("ffb35c"), "crate": Color("ffb35c")}


func _ready() -> void:
	var grid := _grid_texture()
	var tools := {}
	var edges := {}
	for p: Dictionary in ArenaData.pieces():
		if p.get("boundary", false):
			continue
		var st: SurfaceTool = tools.get(p.kind)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[p.kind] = st
		if p.has("points"):
			_wedge(st, p)
		else:
			_box(st, p.pos, p.size)
			if EDGE.has(p.kind):
				_top_edges(edges, p)
	for kind: String in tools:
		var m := StandardMaterial3D.new()
		m.albedo_color = COLORS[kind]
		m.albedo_texture = grid
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.roughness = 0.85
		m.metallic_specular = 0.25
		_add(tools[kind], m)
	for color: Color in edges:
		_add(edges[color], _glow(color))
	_fence()
	_lights()


func _add(st: SurfaceTool, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)
	return mi


func _glow(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	return m


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	# Coordinate della trama in metri reali.
	var u_axis := Vector3.RIGHT if absf(n.x) < 0.7 else Vector3.BACK
	var v_axis := n.cross(u_axis).normalized()
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_uv(Vector2(v.dot(u_axis), v.dot(v_axis)) * 0.5)
		st.add_vertex(v)


func _box(st: SurfaceTool, pos: Vector3, size: Vector3) -> void:
	var a := pos - size * 0.5
	var b := pos + size * 0.5
	_quad(st, Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z))
	_quad(st, Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z))
	_quad(st, Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z))
	_quad(st, Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z))
	_quad(st, Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z))
	_quad(st, Vector3(a.x, b.y, a.z), Vector3(a.x, b.y, b.z), Vector3(a.x, a.y, b.z), Vector3(a.x, a.y, a.z))


func _wedge(st: SurfaceTool, p: Dictionary) -> void:
	var q: Array[Vector3] = []
	for v: Vector3 in p.points:
		q.append(v + p.pos)
	_quad(st, q[0], q[2], q[5], q[3])
	for t: Array in [[q[0], q[1], q[2]], [q[3], q[5], q[4]]]:
		var n: Vector3 = (t[2] - t[0]).cross(t[1] - t[0]).normalized()
		for v: Vector3 in t:
			st.set_normal(n)
			st.set_uv(Vector2(v.x, v.y) * 0.5)
			st.add_vertex(v)


## Strisce luminose sul bordo superiore.
func _top_edges(edges: Dictionary, p: Dictionary) -> void:
	var color: Color = EDGE[p.kind]
	var st: SurfaceTool = edges.get(color)
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		edges[color] = st
	var top: Vector3 = p.pos + Vector3(0, p.size.y * 0.5 - 0.05, 0)
	var h: Vector3 = p.size * 0.5
	for s: float in [-1.0, 1.0]:
		_box(st, top + Vector3(0, 0, s * h.z), Vector3(p.size.x + 0.04, 0.08, 0.04))
		_box(st, top + Vector3(s * h.x, 0, 0), Vector3(0.04, 0.08, p.size.z + 0.04))


## Recinto luminoso che rende leggibili i confini invisibili.
func _fence() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := ArenaData.HALF_X
	var z := ArenaData.HALF_Z
	var c: Array[Vector3] = [Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, z)]
	for i in 4:
		var a := c[i]
		var b := c[(i + 1) % 4]
		var up := Vector3(0, 2.2, 0)
		for v: Array in [[a, 0.5], [b, 0.5], [b + up, 0.0], [a, 0.5], [b + up, 0.0], [a + up, 0.0]]:
			st.set_color(Color(0.45, 0.8, 1.0, v[1]))
			st.add_vertex(v[0])
	var m := _glow(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add(st, m).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _lights() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = Color("fff0d8")
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("2f5f94")
	sky_mat.sky_horizon_color = Color("b9d3e2")
	sky_mat.ground_horizon_color = Color("9db4c2")
	sky_mat.ground_bottom_color = Color("2b3a48")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b4c6dc")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


## Trama a griglia: quadrati da 1 m con riga principale ogni 2 m.
func _grid_texture() -> ImageTexture:
	var n := 256
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var major := x < 3 or y < 3 or x >= n - 3 or y >= n - 3
			var minor := absi(x - n / 2) < 1 or absi(y - n / 2) < 1
			var v := 0.70 if major else (0.86 if minor else 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
