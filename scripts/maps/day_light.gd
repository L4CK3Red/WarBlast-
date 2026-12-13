class_name DayLight
extends RefCounted
## Время суток: небо и солнце для утра, дня, заката и ночи, звёзды, светящиеся окна домов, свет фонарей и костров.

## lit — насколько горит искусственный свет: 0 — выключен, 1 — полная ночь.
const TIMES := [
	{name = "Своё"},                     # как задумано у карты
	{name = "Утро", top = Color("6c9fdc"), horizon = Color("ffd9bd"), pitch = -20.0, sun = Color("ffd6b0"), energy = 1.45, ambient = 0.95, fog = 0.0018, fog_color = Color("ecdcd6"), lit = 0.0},
	{name = "День", top = Color("3d86d8"), horizon = Color("cfe9f7"), pitch = -52.0, sun = Color("fff6e0"), energy = 1.7, ambient = 1.0, fog = 0.0006, fog_color = Color("d5e2ea"), lit = 0.0},
	{name = "Закат", top = Color("48559c"), horizon = Color("ff9d68"), pitch = -15.0, sun = Color("ffab70"), energy = 1.8, ambient = 1.05, fog = 0.0022, fog_color = Color("e2a58e"), lit = 0.55},
	{name = "Ночь", top = Color("0a1029"), horizon = Color("2d3f70"), pitch = -48.0, sun = Color("a9c0ff"), energy = 0.5, ambient = 0.55, fog = 0.003, fog_color = Color("212e55"), lit = 1.0},
]
## cloud — цвет туч и дымки, grey — насколько они закрывают небо, sun и ambient — множители света,
## sight — дальше этого боты не видят никого, hear — множитель слуха, lit — насколько включаются фонари днём.
const WEATHER := [
	{name = "Ясно"},
	{name = "Дождь", cloud = Color("8793a3"), grey = 0.8, sun = 0.3, ambient = 0.85, fog = 0.008, sight = 65.0, hear = 0.75, lit = 0.45, wet = true, drops = 2600},
	{name = "Гроза", cloud = Color("566072"), grey = 0.9, sun = 0.14, ambient = 0.62, fog = 0.011, sight = 55.0, hear = 0.6, lit = 0.7, wet = true, drops = 4200, storm = true},
	{name = "Туман", cloud = Color("c3cbd4"), grey = 0.92, sun = 0.3, ambient = 0.9, fog = 0.042, sight = 40.0, hear = 1.0, lit = 0.45, puffs = Color(1, 1, 1, 0.10), drift = 0.7},
	{name = "Буря", cloud = Color("cf9a60"), grey = 0.92, sun = 0.4, ambient = 0.85, fog = 0.033, sight = 42.0, hear = 0.65, lit = 0.45, puffs = Color(0.86, 0.62, 0.36, 0.16), drift = 11.0, dust = 900},
]
const OWN := 2                           # слой рук и тела игрока: его фонарик их не освещает и тени от них не даёт
const WARM := Color("ffc98a")

const PANES := "
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float power = 1.0;
void fragment() {
	ALBEDO = texture(tex, UV).rgb;
	ROUGHNESS = 1.0;
	EMISSION = COLOR.rgb * power;
}
"
const CONE := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
uniform float power = 1.0;
void fragment() {
	ALBEDO = tint;
	float edge = pow(abs(dot(NORMAL, VIEW)), 1.5);
	ALPHA = pow(clamp(1.0 - UV.y * 2.0, 0.0, 1.0), 1.6) * edge * 0.14 * power;
}
"

static var _night := {}                  # меш → такой же, но с окнами, или null, если окон нет
static var _stars: ImageTexture
static var _panes: Shader
static var _cone: Shader


static func weather() -> Dictionary:
	return WEATHER[Game.setup.weather]


static func stars() -> ImageTexture:
	if _stars == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		var im := Image.create(2048, 1024, false, Image.FORMAT_RGB8)
		for i in 1500:
			# Ближе к зениту строки картинки сжимаются, там звёзд нужно меньше
			var y := int(acos(1.0 - rng.randf()) / PI * 1024.0)
			var b := pow(rng.randf(), 3.0) * 0.85 + 0.15
			im.set_pixel(rng.randi() % 2048, clampi(y, 0, 511), Color(b, b, minf(1.0, b * 1.15)))
		_stars = ImageTexture.create_from_image(im)
	return _stars


## Копия меша дома, у которой горит часть окон. Окна — голубой градиент палитры Kenney.
## Соприкасающиеся треугольники одного цвета — это одно окно, оно горит или нет целиком.
static func night_mesh(mesh: Mesh) -> ArrayMesh:
	if _night.has(mesh):
		return _night[mesh]
	_night[mesh] = null
	var out := ArrayMesh.new()
	var found := false
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(mesh.resource_path)
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var m := mesh.surface_get_material(s) as BaseMaterial3D
		if m == null or m.albedo_texture == null or (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return null
		var im := m.albedo_texture.get_image()
		if im.is_compressed():
			im.decompress()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var idx := PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] == null:
			idx.resize(v.size())
			for i in v.size():
				idx[i] = i
		else:
			idx = arr[Mesh.ARRAY_INDEX]
		var v2 := PackedVector3Array()
		var n2 := PackedVector3Array()
		var u2 := PackedVector2Array()
		var tri := []                    # номера оконных треугольников
		var lead := {}                   # вершина → представитель своего окна
		for i in range(0, idx.size() - 2, 3):
			var c := Vector2.ZERO
			for k in 3:
				v2.append(v[idx[i + k]])
				n2.append(nrm[idx[i + k]])
				u2.append(uv[idx[i + k]])
				c += uv[idx[i + k]] / 3.0
			var px := im.get_pixel(clampi(int(c.x * im.get_width()), 0, im.get_width() - 1), clampi(int(c.y * im.get_height()), 0, im.get_height() - 1))
			if px.b > 0.86 and px.g > 0.62 and px.g - px.r > 0.07:
				tri.append(i)
				var root: Vector3i = _key(v[idx[i]])
				for k in 3:
					var q := _find(lead, _key(v[idx[i + k]]))
					var r := _find(lead, root)
					if q != r:
						lead[q] = r
		var col := PackedColorArray()
		col.resize(v2.size())
		col.fill(Color.BLACK)
		var glow := {}
		for i: int in tri:
			found = true
			var r := _find(lead, _key(v2[i]))
			if not glow.has(r):
				var c: Color = [Color("ffa53a"), Color("ffb550"), Color("ff9a30"), Color("ffc878"), Color("6fa2ff")][rng.randi() % 5]
				glow[r] = c * rng.randf_range(0.4, 0.8) if rng.randf() < 0.55 else Color.BLACK
			for k in 3:
				col[i + k] = glow[r]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v2
		a[Mesh.ARRAY_NORMAL] = n2
		a[Mesh.ARRAY_TEX_UV] = u2
		a[Mesh.ARRAY_COLOR] = col
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		if _panes == null:
			_panes = Shader.new()
			_panes.code = PANES
		var sm := ShaderMaterial.new()
		sm.shader = _panes
		sm.set_shader_parameter("tex", m.albedo_texture)
		out.surface_set_material(out.get_surface_count() - 1, sm)
	if found:
		_night[mesh] = out
	return _night[mesh]


static func _key(p: Vector3) -> Vector3i:
	return Vector3i((p * 500.0).round())


static func _find(lead: Dictionary, k: Vector3i) -> Vector3i:
	while lead.has(k):
		k = lead[k]
	return k


## Яркая точка: лампа, фара.
static func bulb(size: float, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = size
	m.height = size * 2.0
	m.radial_segments = 10
	m.rings = 5
	m.material = Fx._hot(c.lerp(Color.WHITE, 0.4), 2.6)
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Столб света под фонарём.
static func cone(h: float, radius: float, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.12
	m.bottom_radius = radius
	m.height = h
	m.radial_segments = 24
	m.rings = 1
	m.cap_top = false
	m.cap_bottom = false
	mi.mesh = m
	if _cone == null:
		_cone = Shader.new()
		_cone.code = CONE
	var sm := ShaderMaterial.new()
	sm.shader = _cone
	sm.set_shader_parameter("tint", c)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Фонарик или фара: конус света вдоль -Z. Тени дорогие, поэтому только у фонарика игрока.
static func beam(reach: float, angle: float, energy: float, shadow := false) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = Color("fff1d6")
	l.light_energy = energy
	l.spot_range = reach
	l.spot_angle = angle
	l.spot_attenuation = 0.8
	l.shadow_enabled = shadow
	l.distance_fade_enabled = not shadow
	l.distance_fade_begin = 70.0
	l.distance_fade_length = 20.0
	return l
