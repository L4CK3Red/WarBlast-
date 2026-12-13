class_name CruiserModel
extends Node3D
## Внешний вид крейсера: корпус, надстройка, двигатели, башни и скорострелки. Нос смотрит в -Z.
## Всё собирается из кода один раз и хранится в _parts, дальше меняется только цвет команды.

## Правая половина корпуса: [x, z].
const HULL := [[0, -62], [6, -130], [14, -127], [42, 18], [68, 58], [68, 84], [42, 104], [18, 96], [0, 96]]
const TURRETS := [Vector3(16, -14, -50), Vector3(-16, -14, -50), Vector3(30, -14, 10), Vector3(-30, -14, 10), Vector3(50, -14, 62), Vector3(-50, -14, 62), Vector3(0, -20, 0)]
const GUN_ROWS := [-98.0, -72.0, -22.0, 34.0, 82.0]  # скорострелки вдоль каждого борта
const BARREL := 20.0
const GUN_BARREL := 9.0
const ENGINES := [Vector3(-32, 1, 100), Vector3(-11.5, 2, 97), Vector3(11.5, 2, 97), Vector3(32, 1, 100)]
const SMALL_ENGINES := [Vector3(-47, 0, 99), Vector3(-21.5, -5, 98), Vector3(21.5, -5, 98), Vector3(47, 0, 99)]

## Листы обшивки: швы и разный тон. Швы тают, когда становятся тоньше пикселя.
const PLATING := """
shader_type spatial;
render_mode cull_disabled, fog_disabled, shadows_disabled;
uniform vec3 base : source_color;
varying vec3 p;
varying vec3 n;
float hash(vec2 v) { return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { p = VERTEX; n = abs(NORMAL); }
void fragment() {
	vec2 q = n.y > 0.5 ? p.xz : (n.x > n.z ? p.yz : p.xy);
	vec2 size = vec2(8.0, 12.0);
	q.x += floor(hash(vec2(floor(q.y / size.y), 3.0)) * 4.0) * 2.0;
	vec2 cell = floor(q / size);
	float h = hash(cell);
	if (h > 0.35) { size.y *= 0.5; }
	if (h > 0.7) { size.x *= 0.5; }
	cell = floor(q / size);
	vec2 f = q - cell * size;
	float edge = min(min(f.x, size.x - f.x), min(f.y, size.y - f.y));
	float w = length(fwidth(p));
	float seam = (1.0 - smoothstep(0.13, 0.13 + w, edge)) * clamp(0.6 / w, 0.0, 1.0);
	vec3 c = base * mix(0.78, 1.12, hash(cell + 17.0)) * (1.0 - 0.5 * seam);
	ALBEDO = c;
	ROUGHNESS = 0.62;
	METALLIC = 0.15;
	EMISSION = c * 0.1;
}
"""


## Башня: ведёт свою цель и стреляет стволами по очереди.
class Turret:
	var node: Node3D
	var barrels: Array[Node3D] = []
	var length := BARREL
	var next := 0
	var foe: Cruiser                     # в кого целится, null — по земле
	var spot := Vector3.ZERO             # точка на корпусе foe или на земле
	# Только у скорострелок
	var flash: MeshInstance3D
	var burst := 0
	var wait := 0.0
	var sweep := Vector3.ZERO            # сдвиг прицела за выстрел: очередь ложится строчкой


static var _parts := {}

var turrets: Array[Turret] = []
var guns: Array[Turret] = []
var _flames: Array[Node3D] = []
var _beacons: MeshInstance3D


func setup(side: int) -> void:
	if _parts.is_empty():
		_build()
	var team: Color = Fx.BOLT_COLOR[side]
	var glow := Fx._hot(team, 2.2)
	var hull := _plating(Color("a9b2c2"))
	var dark := _plating(Color("515a6d"))
	var paint := _plating(team.lerp(Color("3a4254"), 0.35))
	var lamp := Fx._hot(Color("ffe9b8"), 1.6)
	_mesh(_parts.hull, hull, self)
	_mesh(_parts.dark, dark, self)
	_mesh(_parts.paint, paint, self)
	_mesh(_parts.glow, glow, self)
	_mesh(_parts.lamp, lamp, self)
	_beacons = _mesh(_parts.beacon, Fx._hot(Color("fff3d0"), 4.0), self)
	var bits := StandardMaterial3D.new()
	bits.vertex_color_use_as_albedo = true
	bits.roughness = 0.7
	bits.disable_fog = true
	bits.emission_enabled = true
	bits.emission = Color("6f7a90")
	bits.emission_energy_multiplier = 0.1
	var mm := MultiMeshInstance3D.new()
	mm.multimesh = _parts.bits
	mm.material_override = bits
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mm)

	for p: Vector3 in TURRETS:
		turrets.append(_turret(p, _parts.turret, _parts.barrel, [-2.2, 2.2], hull, dark))
	for z: float in GUN_ROWS:
		for s: float in [-1.0, 1.0]:
			var g := _turret(Vector3(half_width(z) * 0.88 * s, -10.5, z), _parts.gun, _parts.gun_barrel, [0.0], dark, dark)
			g.length = GUN_BARREL
			g.wait = randf() * 1.5
			g.flash = _mesh(_parts.flash, glow, g.node)
			g.flash.position.z = -GUN_BARREL - 1.5
			g.flash.hide()
			guns.append(g)

	var fire := Fx._hot(Color("a8dcff"), 3.0)
	for p: Vector3 in ENGINES:
		_flame(p + Vector3(0, 0, 9), 1.0, fire)
	for p: Vector3 in SMALL_ENGINES:
		_flame(p + Vector3(0, 0, 5), 0.42, fire)


## Пламя двигателей и мигание габаритных огней.
func animate(age: float, thrust: float) -> void:
	for f in _flames:
		f.scale = Vector3(1, 1, thrust)
	_beacons.visible = fmod(age, 1.1) < 0.16 or fmod(age + 0.82, 1.1) < 0.1


func _plating(c: Color) -> ShaderMaterial:
	if not _parts.has("shader"):
		_parts.shader = Shader.new()
		_parts.shader.code = PLATING
	var m := ShaderMaterial.new()
	m.shader = _parts.shader
	m.set_shader_parameter("base", c)
	return m


func _mesh(m: Mesh, material: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _turret(pos: Vector3, body: Mesh, barrel: Mesh, offsets: Array, skin: Material, dark: Material) -> Turret:
	var t := Turret.new()
	t.node = Node3D.new()
	add_child(t.node)
	t.node.position = pos
	_mesh(body, skin, t.node)
	for x: float in offsets:
		var slide := Node3D.new()
		t.node.add_child(slide)
		slide.position.x = x
		_mesh(barrel, dark, slide)
		t.barrels.append(slide)
	return t


func _flame(pos: Vector3, size: float, m: Material) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.position = pos
	_mesh(_parts.flame, m, holder).scale = Vector3.ONE * size
	_flames.append(holder)


# --- Сборка ------------------------------------------------------------------------

static func _outline(k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in HULL:
		out.append(Vector2(p[0] * k, (p[1] - 30.0) * k + 30.0))
	for i in range(HULL.size() - 2, 0, -1):
		out.append(Vector2(-HULL[i][0] * k, (HULL[i][1] - 30.0) * k + 30.0))
	return out


## Полуширина корпуса на срезе z.
static func half_width(z: float) -> float:
	for i in range(1, 6):
		if z <= HULL[i + 1][1]:
			return remap(z, HULL[i][1], HULL[i + 1][1], HULL[i][0], HULL[i + 1][0])
	return 50.0


## Многоугольник вокруг его середины, увеличенный в k раз.
static func _scaled(poly: Array, k: float) -> PackedVector2Array:
	var mid := Vector2.ZERO
	for p: Vector2 in poly:
		mid += p / poly.size()
	var out := PackedVector2Array()
	for p: Vector2 in poly:
		out.append(mid + (p - mid) * k)
	return out


## Тело из срезов [высота, контур], снизу вверх.
static func _slab(cuts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in cuts.size() - 1:
		var lo: PackedVector2Array = cuts[i][1]
		var hi: PackedVector2Array = cuts[i + 1][1]
		for j in lo.size():
			var n := (j + 1) % lo.size()
			var a := Vector3(lo[j].x, cuts[i][0], lo[j].y)
			var b := Vector3(lo[n].x, cuts[i][0], lo[n].y)
			var c := Vector3(hi[n].x, cuts[i + 1][0], hi[n].y)
			var d := Vector3(hi[j].x, cuts[i + 1][0], hi[j].y)
			for v: Vector3 in [a, c, b, a, d, c]:
				st.add_vertex(v)
	for top: bool in [false, true]:
		var cap: Array = cuts[-1] if top else cuts[0]
		var poly: PackedVector2Array = cap[1]
		var tris := Geometry2D.triangulate_polygon(poly)
		for i in range(0, tris.size(), 3):
			var t := [poly[tris[i]], poly[tris[i + 1]], poly[tris[i + 2]]]
			if ((t[1] - t[0]).cross(t[2] - t[0]) > 0.0) != top:
				t.reverse()
			for q: Vector2 in t:
				st.add_vertex(Vector3(q.x, cap[0], q.y))
	st.generate_normals()
	st.index()  # append_from теряет вершины без индексов, если в поверхности они уже есть
	return st.commit()


static func _add(st: SurfaceTool, m: Mesh, pos := Vector3.ZERO, rot := Vector3.ZERO) -> void:
	st.append_from(m, 0, Transform3D(Basis.from_euler(rot), pos))


static func _box(st: SurfaceTool, pos: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var b := BoxMesh.new()
	b.size = size
	_add(st, b, pos, rot)


## Цилиндр вдоль Z: front — радиус со стороны носа, back — кормы.
static func _tube(st: SurfaceTool, pos: Vector3, front: float, back: float, length: float, sides := 20) -> void:
	var c := CylinderMesh.new()
	c.top_radius = front
	c.bottom_radius = back
	c.height = length
	c.radial_segments = sides
	c.rings = 1
	_add(st, c, pos, Vector3(-PI / 2, 0, 0))


static func _post(st: SurfaceTool, pos: Vector3, bottom: float, top: float, h: float) -> void:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 16
	c.rings = 1
	_add(st, c, pos)


static func _ball(st: SurfaceTool, pos: Vector3, r: float, h := 0.0) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h if h > 0.0 else r * 2.0
	s.radial_segments = 16
	s.rings = 8
	_add(st, s, pos)


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _build() -> void:
	var hull := _begin()
	var dark := _begin()
	var paint := _begin()
	var glow := _begin()
	var lamp := _begin()
	var beacon := _begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7

	# Две половины корпуса, между ними утопленный пояс с окнами
	_add(hull, _slab([[-9.0, _outline(0.8)], [-7.6, _outline(0.86)], [-2.8, _outline(1.0)], [-1.9, _outline(1.0)]]))
	_add(dark, _slab([[-2.0, _outline(0.95)], [2.0, _outline(0.95)]]))
	_add(hull, _slab([[1.9, _outline(1.0)], [2.8, _outline(1.0)], [7.4, _outline(0.86)], [9.0, _outline(0.78)]]))
	# Накладная броня в два слоя сверху и снизу
	_add(hull, _slab([[-11.6, _outline(0.55)], [-10.6, _outline(0.61)], [-8.9, _outline(0.61)]]))
	_add(hull, _slab([[8.9, _outline(0.66)], [11.0, _outline(0.66)], [12.4, _outline(0.6)]]))
	_add(dark, _slab([[12.3, _outline(0.46)], [14.6, _outline(0.43)]]))

	# Пояс: окна рядами и техника между ними
	for s: float in [-1.0, 1.0]:
		var z := -122.0
		while z < 82.0:
			var x := half_width((z - 30.0) / 0.95 + 30.0) * 0.95 * s
			if rng.randf() < 0.28:
				_box(dark, Vector3(x, 0, z), Vector3(3.0, 3.2, rng.randf_range(1.5, 4.5)))
			else:
				for y: float in [-0.9, 0.9]:
					if rng.randf() < 0.75:
						_box(lamp, Vector3(x, y, z), Vector3(1.0, 0.45, rng.randf_range(0.8, 2.0)))
			z += rng.randf_range(2.4, 4.2)

	# Нос: два рога с антеннами, между ними излучатель
	for s: float in [-1.0, 1.0]:
		_box(dark, Vector3(s * 10, 0, -124), Vector3(9, 6.5, 8))
		_tube(dark, Vector3(s * 10, 1.5, -137), 0.2, 0.7, 20, 8)
		_tube(dark, Vector3(s * 10, -2, -133), 0.3, 0.8, 12, 8)
		for i in 5:
			_box(dark, Vector3(s * (4.2 - i * 0.2), 0, -112 + i * 10), Vector3(3, 5, 2.4))
	_tube(dark, Vector3(0, 0, -60), 3.4, 4.6, 12)
	_ball(glow, Vector3(0, 0, -66), 2.7)

	# Днище: ангар со светом, рёбрами и посадочными огнями
	_add(dark, _slab([[-15.0, _scaled([Vector2(-10, 8), Vector2(10, 8), Vector2(15, 20), Vector2(15, 70), Vector2(9, 80), Vector2(-9, 80), Vector2(-15, 70), Vector2(-15, 20)], 0.92)],
		[-11.0, _scaled([Vector2(-10, 8), Vector2(10, 8), Vector2(15, 20), Vector2(15, 70), Vector2(9, 80), Vector2(-9, 80), Vector2(-15, 70), Vector2(-15, 20)], 1.0)]]))
	_box(glow, Vector3(0, -15.1, 44), Vector3(14, 0.4, 46))
	for i in 7:
		_box(hull, Vector3(0, -15.7, 23 + i * 7), Vector3(17, 1.0, 1.1))
	for s: float in [-1.0, 1.0]:
		_box(hull, Vector3(s * 8, -15.8, 44), Vector3(2, 1.4, 50))
		for i in 12:
			_box(lamp, Vector3(s * 11.2, -15.2, 23 + i * 3.8), Vector3(0.8, 0.5, 0.8))
		# Трубы вдоль киля
		for k in 3:
			_tube(dark, Vector3(s * (4.0 + k * 2.2), -11.9, -26 + k * 4), 0.8, 0.8, 44 - k * 8, 8)
		# Воздухозаборники и решётки на крыльях
		_box(dark, Vector3(s * 41, -9.6, 34), Vector3(9, 2.2, 13), Vector3(0, s * 0.5, 0))
		for i in 5:
			_box(hull, Vector3(s * (41 + (i - 2) * 1.3), -10.9, 34 + (i - 2) * 2.4), Vector3(8.4, 0.7, 0.8), Vector3(0, s * 0.5, 0))
		# Цвет команды: полосы на крыльях и светящиеся линии вдоль носа
		_box(paint, Vector3(s * 48, -8.95, 76), Vector3(20, 0.8, 5))
		_box(paint, Vector3(s * 48, -8.95, 84), Vector3(17, 0.8, 2.4))
		_box(paint, Vector3(s * 44, 9.0, 74), Vector3(18, 0.8, 6))
		_box(glow, Vector3(s * 18.6, -9.2, -30), Vector3(0.9, 0.7, 74), Vector3(0, s * -0.155, 0))
		_box(glow, Vector3(s * 50, -9.2, 70.5), Vector3(18, 0.7, 0.8))

	# Кили на концах крыльев: большой вверх, малый вниз, с гондолами
	for s: float in [-1.0, 1.0]:
		var up := [Vector2(0, -16), Vector2(0, 20), Vector2(26, 30), Vector2(26, 14)]
		var low := [Vector2(0, -8), Vector2(0, 16), Vector2(-13, 20), Vector2(-13, 10)]
		for fin: Array in [up, low]:
			var m := _slab([[-1.8, _scaled(fin, 1.0)], [0.0, _scaled(fin, 1.05)], [1.8, _scaled(fin, 1.0)]])
			# Контур нарисован как (высота, длина), ставим его на ребро
			hull.append_from(m, 0, Transform3D(Basis(Vector3.BACK, PI / 2 - s * 0.16), Vector3(s * 64, 0, 64)))
		_tube(dark, Vector3(s * 68.3, 26, 86), 1.0, 2.2, 30, 12)
		_ball(glow, Vector3(s * 68.3, 26, 101.5), 2.0)
		_tube(dark, Vector3(s * 62, -13.5, 80), 0.6, 1.5, 20, 12)
		_ball(beacon, Vector3(s * 68.3, 26, 70.5), 1.5)
		_ball(beacon, Vector3(s * 62, -13.5, 69.5), 1.3)
		_ball(beacon, Vector3(s * 10, 1.5, -147), 1.0)
	_ball(beacon, Vector3(0, -12.4, 86), 1.4)

	# Надстройка: ступени, мостик, купола и мачты
	var deck := [Vector2(-14, 16), Vector2(14, 16), Vector2(24, 36), Vector2(26, 82), Vector2(-26, 82), Vector2(-24, 36)]
	_add(hull, _slab([[14.0, _scaled(deck, 1.0)], [20.0, _scaled(deck, 0.93)]]))
	_add(dark, _slab([[20.0, _scaled(deck, 0.8)], [22.0, _scaled(deck, 0.8)]]))
	_add(hull, _slab([[22.0, _scaled(deck, 0.74)], [28.0, _scaled(deck, 0.6)]]))
	_box(dark, Vector3(0, 31, 62), Vector3(14, 8, 14))
	var bridge := [Vector2(-25, 60), Vector2(-9, 52), Vector2(9, 52), Vector2(25, 60), Vector2(25, 70), Vector2(-25, 70)]
	_add(hull, _slab([[33.0, _scaled(bridge, 0.9)], [35.0, _scaled(bridge, 1.0)], [38.5, _scaled(bridge, 1.0)], [41.0, _scaled(bridge, 0.8)]]))
	for i in 11:
		_box(lamp, Vector3(-8 + i * 1.6, 36.8, 51.9), Vector3(1.0, 1.1, 0.5))
	for s: float in [-1.0, 1.0]:
		_ball(hull, Vector3(s * 15, 42.5, 65), 4.2)
		_post(dark, Vector3(s * 5, 47, 66), 0.7, 0.2, 16)
		_box(dark, Vector3(s * 5, 49, 66), Vector3(6, 0.5, 0.5))
		for i in 8:
			_box(lamp, Vector3(s * 24.4, 17.2, 40 + i * 5), Vector3(1.2, 0.8, 2.2))
	_post(dark, Vector3(0, 18, 26), 3.0, 2.0, 8)
	_ball(hull, Vector3(0, 23, 26), 4.0, 5.0)

	# Корма: блок двигателей и сопла с кольцами
	_box(dark, Vector3(0, 0, 94), Vector3(84, 11, 9))
	for p: Vector3 in ENGINES:
		_tube(dark, p, 7.0, 9.0, 16, 24)
		_tube(hull, p + Vector3(0, 0, -2), 9.3, 9.6, 4, 24)
		_tube(hull, p + Vector3(0, 0, 6.6), 9.8, 9.8, 2.2, 24)
		for i in 8:
			var a := TAU * i / 8.0
			_box(dark, p + Vector3(cos(a) * 9.2, sin(a) * 9.2, 2.5), Vector3(1.2, 1.2, 9))
	for p: Vector3 in SMALL_ENGINES:
		_tube(dark, p, 3.2, 4.0, 10, 14)
		_tube(hull, p + Vector3(0, 0, 3.8), 4.4, 4.4, 1.4, 14)

	# Основания башен
	for p: Vector3 in TURRETS:
		_post(dark, p + Vector3(0, 3.5, 0), 3.6, 5.2, 5)
		_post(hull, p + Vector3(0, 5.6, 0), 6.0, 6.8, 1.6)
	for z: float in GUN_ROWS:
		for s: float in [-1.0, 1.0]:
			_post(dark, Vector3(half_width(z) * 0.88 * s, -8.2, z), 1.7, 2.4, 4)

	_parts.hull = hull.commit()
	_parts.dark = dark.commit()
	_parts.paint = paint.commit()
	_parts.glow = glow.commit()
	_parts.lamp = lamp.commit()
	_parts.beacon = beacon.commit()
	_build_guns()
	_parts.bits = _greebles(rng)


static func _build_guns() -> void:
	var st := _begin()
	_ball(st, Vector3.ZERO, 5.0, 8.6)
	_box(st, Vector3(0, 0, -2.6), Vector3(8.4, 5.2, 5))
	_box(st, Vector3(0, 0, 4.2), Vector3(6, 4.2, 4))
	_parts.turret = st.commit()
	st = _begin()
	_tube(st, Vector3(0, 0, -BARREL / 2), 1.0, 1.3, BARREL, 12)
	_tube(st, Vector3(0, 0, -7.5), 1.7, 1.9, 5, 12)
	_tube(st, Vector3(0, 0, -BARREL + 1.5), 1.6, 1.6, 3.4, 12)
	_parts.barrel = st.commit()
	st = _begin()
	_ball(st, Vector3.ZERO, 2.5)
	_box(st, Vector3(0, 0, 1.2), Vector3(3.4, 2.6, 3.6))
	_parts.gun = st.commit()
	st = _begin()
	for i in 3:
		var a := TAU * i / 3.0
		_tube(st, Vector3(cos(a) * 0.65, sin(a) * 0.65, -GUN_BARREL / 2), 0.4, 0.45, GUN_BARREL, 8)
	_tube(st, Vector3(0, 0, -GUN_BARREL + 1.6), 1.25, 1.25, 1.0, 10)
	_parts.gun_barrel = st.commit()
	st = _begin()
	_tube(st, Vector3.ZERO, 0.1, 1.7, 5.0, 8)
	_parts.flash = st.commit()
	st = _begin()
	_tube(st, Vector3(0, 0, 17), 7.2, 0.6, 34, 20)
	_parts.flame = st.commit()


## Мелкая техника, разбросанная по обшивке.
static func _greebles(rng: RandomNumberGenerator) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = 620
	var edge := _outline(0.78)
	var inner := _outline(0.55)
	var i := 0
	while i < mm.instance_count:
		var p := Vector2(rng.randf_range(-52, 52), rng.randf_range(-112, 92))
		if not Geometry2D.is_point_in_polygon(p, edge):
			continue
		var raised := Geometry2D.is_point_in_polygon(p, inner)
		var under := i % 3 != 0
		if raised and not under:
			continue
		var s := Vector3(rng.randf_range(0.8, 3.6), rng.randf_range(0.6, 2.2), rng.randf_range(1.0, 5.5))
		if rng.randf() < 0.12:
			s = Vector3(rng.randf_range(3, 7), 0.9, rng.randf_range(5, 11))
		var y := (-11.6 if raised else -9.0) if under else 9.0
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(s), Vector3(p.x, y, p.y)))
		mm.set_instance_color(i, Color("6d778b").lerp(Color("a2abbb"), rng.randf()))
		i += 1
	return mm
