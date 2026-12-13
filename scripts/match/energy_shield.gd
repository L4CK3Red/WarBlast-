class_name EnergyShield
extends MeshInstance3D
## Внешний вид энергощита: купол гранаты и щит перед бойцом с пушкой «Бастион».
## Только картинка: прочность и попадания считают Dome и Actor.

const CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
uniform float power = 1.0;       // остаток прочности
uniform float clarity = 1.0;     // меньше — прозрачнее (щит перед глазами владельца)
uniform float frame = 0.0;       // 1 — светящаяся кромка по краям
uniform float cells = 3.0;
uniform vec4 hits[6];            // точка попадания и сила вспышки
varying vec3 local;

float hexes(vec2 p) {
	vec2 s = vec2(1.0, 1.7320508);
	vec2 a = mod(p, s) - s * 0.5;
	vec2 b = mod(p - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	return smoothstep(0.42, 0.5, max(dot(g, s * 0.5), g.x));
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	float edge = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	float r = length(local.xz);
	vec2 p = vec2(atan(local.x, -local.z) * max(r, 0.8), local.y);
	float grid = hexes(p * cells);
	float flash = 0.0;
	for (int i = 0; i < 6; i++) {
		float d = distance(local, hits[i].xyz);
		flash += hits[i].w * exp(-d * d * 16.0) * 0.8;
		flash += hits[i].w * 0.4 * smoothstep(0.07, 0.0, abs(d - (1.0 - hits[i].w) * 1.1));
	}
	vec2 q = min(UV, 1.0 - UV);
	float border = frame * smoothstep(0.035, 0.0, min(q.x, q.y));
	float weak = smoothstep(0.45, 0.0, power);
	float flicker = 1.0 - weak * 0.6 * step(0.45, fract(sin(floor(TIME * 22.0)) * 43758.5));
	float a = (0.09 + pow(edge, 2.0) * 0.4 + grid * (0.16 + weak * 0.25)) * clarity + border * mix(0.35, 0.85, clarity);
	ALBEDO = mix(tint, vec3(1.0), clamp(flash * 0.6 + border * 0.25, 0.0, 0.8)) * (1.5 + flash * 1.5 + border);
	ALPHA = clamp(a * flicker + flash * 0.55 * max(clarity, 0.4), 0.0, 0.92);
}
"""

static var _shader: Shader

var _mat: ShaderMaterial
var _hits: Array[Vector4] = []
var _next := 0


static func make(shape: Mesh, side: int, frame: float, cells: float) -> EnergyShield:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var s := EnergyShield.new()
	s.mesh = shape
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s._mat = ShaderMaterial.new()
	s._mat.shader = _shader
	s._mat.set_shader_parameter("frame", frame)
	s._mat.set_shader_parameter("cells", cells)
	s.material_override = s._mat
	s.set_side(side)
	for i in 6:
		s._hits.append(Vector4.ZERO)
	return s


## Изогнутая пластина: дуга ±half радиуса r, высотой h, серединой в сторону -Z.
static func arc_mesh(r: float, half: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 20
	for i in n + 1:
		var k := float(i) / n
		var a := lerpf(-half, half, k)
		var d := Vector3(sin(a), 0, -cos(a))
		for j in 2:
			st.set_normal(d)
			st.set_uv(Vector2(k, j))
			st.add_vertex(d * r + Vector3(0, h * j, 0))
	for i in n:
		for v in [0, 1, 2, 1, 3, 2]:
			st.add_index(i * 2 + v)
	return st.commit()


func set_side(side: int) -> void:
	_mat.set_shader_parameter("tint", Fx.BOLT_COLOR[side])


func set_power(k: float) -> void:
	_mat.set_shader_parameter("power", k)


func set_clarity(k: float) -> void:
	_mat.set_shader_parameter("clarity", k)


## Вспышка в точке попадания.
func hit(pos: Vector3) -> void:
	var l := to_local(pos)
	_hits[_next] = Vector4(l.x, l.y, l.z, 1.0)
	_next = (_next + 1) % 6


func _process(delta: float) -> void:
	for i in 6:
		_hits[i].w = maxf(0.0, _hits[i].w - delta * 3.2)
	_mat.set_shader_parameter("hits", _hits)
