class_name FxLook
extends RefCounted
## Trame e materiali condivisi degli effetti, disegnati da codice.

## Alone azzurro della protezione. Con `fov` > 0 segue le regole dell'arma in prima persona:
## campo visivo proprio e profondità ridotta.
const SHIELD := "shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
uniform float strength = 1.0;
uniform float fov = 0.0;
void vertex() {
	if (fov > 0.0) {
		float flip_y = sign(PROJECTION_MATRIX[1][1]);
		float aspect = PROJECTION_MATRIX[1][1] / PROJECTION_MATRIX[0][0];
		float f = flip_y / tan(fov * PI / 360.0);
		PROJECTION_MATRIX[0][0] = f / aspect;
		PROJECTION_MATRIX[1][1] = f;
		Z_CLIP_SCALE = 0.1;
	}
}
void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 9.0);
	ALBEDO = vec3(0.25, 0.75, 1.0);
	ALPHA = (0.10 + 0.75 * rim) * pulse * strength;
}"

static var _textures := {}
static var _shield: Shader


static func shield(fov := 0.0) -> ShaderMaterial:
	if _shield == null:
		_shield = Shader.new()
		_shield.code = SHIELD
	var m := ShaderMaterial.new()
	m.shader = _shield
	m.set_shader_parameter("fov", fov)
	return m


## Materiale senza luce per piccoli effetti; il colore arriva dai vertici o dall'istanza.
static func glow(texture: Texture2D, additive := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_texture = texture
	m.disable_receive_shadows = true
	return m


## "flash" fiammata a punte, "soft" sfumatura tonda, "hole" foro sulla parete, "beam" scia.
static func texture(kind: String) -> Texture2D:
	if not _textures.has(kind):
		var n := 64
		var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				img.set_pixel(x, y, _pixel(kind, (x + 0.5) / n * 2.0 - 1.0, (y + 0.5) / n * 2.0 - 1.0))
		img.generate_mipmaps()
		_textures[kind] = ImageTexture.create_from_image(img)
	return _textures[kind]


static func _pixel(kind: String, u: float, v: float) -> Color:
	var r := sqrt(u * u + v * v)
	var a := atan2(v, u)
	match kind:
		"flash":
			var reach := 0.42 + 0.30 * pow(absf(cos(a * 2.5 + 0.4)), 3.0) + 0.16 * pow(absf(cos(a * 4.5 + 1.3)), 2.0)
			var k := clampf(1.0 - r / reach, 0.0, 1.0)
			return Color(1, lerpf(0.55, 1.0, k), lerpf(0.2, 0.92, k * k), clampf(k * 1.9, 0.0, 1.0))
		"soft":
			var k := clampf(1.0 - r, 0.0, 1.0)
			return Color(1, 1, 1, k * k * (3.0 - 2.0 * k))
		"hole":
			var ragged := r * (1.0 + 0.10 * sin(a * 5.0 + 1.0) + 0.07 * sin(a * 11.0))
			var core := 1.0 - smoothstep(0.20, 0.34, ragged)
			var dust := (1.0 - smoothstep(0.30, 0.95, ragged)) * 0.42
			var lip := smoothstep(0.26, 0.38, ragged) * (1.0 - smoothstep(0.38, 0.55, ragged)) * 0.5
			var shade := lerpf(0.16, 0.03, core) + lip * 0.55
			return Color(shade, shade, shade, maxf(core * 0.95, maxf(dust, lip)))
		_:
			var side := pow(clampf(1.0 - absf(v), 0.0, 1.0), 2.0)
			var along := clampf((1.0 - absf(u)) * 5.0, 0.0, 1.0)
			return Color(1, 1, 1, side * along)
