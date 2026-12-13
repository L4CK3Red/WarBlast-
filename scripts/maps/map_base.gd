class_name MapBase
extends Node3D
## Конструктор уровней. Наследники описывают карту в build(), здесь — кубики:
## здания, контейнеры, машины, стены, рампы, навмеш и данные для ботов/радара.

const COM := "res://Assets/City Kit - Commercial/Models/GLB format/"
const IND := "res://Assets/City Kit - Industrial/Models/GLB format/"
const SUB := "res://Assets/City Kit - Suburban/Models/GLB format/"
const ROAD := "res://Assets/City Kit - Roads/Models/GLB format/"
const CAR := "res://Assets/Car Kit/Models/GLB format/"
const BLA := "res://Assets/Blaster Kit/Models/GLB format/"

## Границы карты (X, Z).
var bounds := Rect2(-44, -36, 88, 72)
var spawns := [[], []]
## Точка возле спавна, куда смотрят бойцы в начале раунда.
var spawn_look := [Vector3.ZERO, Vector3.ZERO]
## {A = {center, rect}, B = {...}}
var sites := {}
## Позиции обороны: имя зоны → [[позиция, куда смотреть], ...]
var holds := {A = [], B = [], mid = []}
## Маршруты атаки: имя точки → список маршрутов, маршрут = [точка сбора, ...точки]
var routes := {A = [], B = []}
## Названия мест: [Rect2, имя]
var places := []
## Для радара: [Rect2, тип] (0 — здание, 1 — укрытие, 2 — крыша/навес)
var solids := []
var surface := "step_hard"
var ambient_file := "Sci-Fi Sounds/Audio/spaceEngineLow_000.ogg"
var ground_color := Color("6b6f76")

## Карта только как фон меню: без навмеша и тумана.
var backdrop := false
var nav_region: NavigationRegion3D
var _geo: Node3D
var _scenes := {}
var _mats := {}
var _rng := RandomNumberGenerator.new()


func build() -> void:
	pass


## Создать карту. bake=false — только картинка (фон меню).
func setup(bake := true) -> void:
	_rng.seed = 11
	backdrop = not bake
	_geo = Node3D.new()
	_geo.name = "Geometry"
	add_child(_geo)
	build()
	_ground()
	_perimeter()
	if bake:
		_bake()


func place_name(p: Vector3) -> String:
	for pl in places:
		if pl[0].has_point(Vector2(p.x, p.z)):
			return pl[1]
	return ""


func site_at(p: Vector3) -> String:
	for s in sites:
		if sites[s].rect.has_point(Vector2(p.x, p.z)):
			return s
	return ""


# --- Кубики -------------------------------------------------------------

func r(x0: float, z0: float, x1: float, z1: float) -> Rect2:
	return Rect2(x0, z0, x1 - x0, z1 - z0)


func v(x: float, z: float, y := 0.0) -> Vector3:
	return Vector3(x, y, z)


func mat(c: Color, rough := 0.9) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		_mats[c] = m
	return _mats[c]


func glow_mat(c: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


## Поставить модель. xf-размещение: позиция основания, поворот в градусах, масштаб.
func model(path: String, pos: Vector3, rot := 0.0, scl: Variant = 1.0, collide := true, kind := 1) -> Node3D:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	var n: Node3D = _scenes[path].instantiate()
	n.scale = scl if scl is Vector3 else Vector3.ONE * scl
	n.position = pos
	n.rotation_degrees.y = rot
	_geo.add_child(n)
	if collide:
		_collide(n, kind)
	return n


func _collide(n: Node3D, kind: int) -> void:
	var faces := PackedVector3Array()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var xf := mi.global_transform
		for p in mi.mesh.get_faces():
			faces.append(xf * p)
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	_body(shape, Transform3D.IDENTITY)
	var lo := faces[0]
	var hi := faces[0]
	for p in faces:
		lo = lo.min(p)
		hi = hi.max(p)
	if kind >= 0:
		solids.append([r(lo.x, lo.z, hi.x, hi.z), kind])


func _body(shape: Shape3D, xf: Transform3D) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = shape
	b.add_child(c)
	b.transform = xf
	b.collision_layer = 1
	b.collision_mask = 0
	_geo.add_child(b)


## Здание, подогнанное под прямоугольник. turn — число поворотов по 90°.
func fit(path: String, rect: Rect2, h: float, turn := 0) -> void:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	var probe: Node3D = _scenes[path].instantiate()
	var box := Weapons.bounds(probe)
	probe.free()
	var odd := turn % 2 != 0
	var want := Vector2(rect.size.y, rect.size.x) if odd else rect.size
	var s := Vector3(want.x / box.size.x, h / box.size.y, want.y / box.size.z)
	var b := Basis(Vector3.UP, turn * PI / 2.0)
	var c := b * (box.get_center() * s)
	var ctr := rect.get_center()
	model(path, Vector3(ctr.x - c.x, 0, ctr.y - c.z), turn * 90.0, s, true, 0)


## Ряд зданий, делящих прямоугольник поровну вдоль длинной стороны.
func row(paths: Array, rect: Rect2, h: float, turn := 0, along_x := true) -> void:
	var n := paths.size()
	for i in n:
		var part := rect
		if along_x:
			part.size.x /= n
			part.position.x += i * part.size.x
		else:
			part.size.y /= n
			part.position.y += i * part.size.y
		fit(paths[i], part, h * _rng.randf_range(0.85, 1.12), turn)


## Параллелепипед: центр основания, размер, цвет.
func box(pos: Vector3, size: Vector3, color: Color, collide := true, kind := 1, rot := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	m.material = mat(color)
	mi.mesh = m
	mi.position = pos + Vector3(0, size.y / 2, 0)
	mi.rotation_degrees.y = rot
	_geo.add_child(mi)
	if collide:
		var s := BoxShape3D.new()
		s.size = size
		_body(s, mi.transform)
		if kind >= 0:
			var ext := Vector2(size.x, size.z)
			if absf(fmod(rot, 180.0)) > 45.0:
				ext = Vector2(size.z, size.x)
			solids.append([Rect2(Vector2(pos.x, pos.z) - ext / 2, ext), kind])
	return mi


func wall(x0: float, z0: float, x1: float, z1: float, h := 3.2, color := Color("8b93a3"), thick := 0.5) -> void:
	var sx := maxf(absf(x1 - x0), thick)
	var sz := maxf(absf(z1 - z0), thick)
	var c := v((x0 + x1) / 2, (z0 + z1) / 2)
	box(c, Vector3(sx, h, sz), color, true, 0)
	box(c + Vector3(0, h, 0), Vector3(sx + 0.16, 0.18, sz + 0.16), color.darkened(0.35), false)


## Платформа с бортиком.
func platform(rect: Rect2, h: float, color: Color) -> void:
	var c := rect.get_center()
	box(v(c.x, c.y), Vector3(rect.size.x, h, rect.size.y), color, true, 2)
	for s in [-1, 1]:
		box(v(c.x, c.y + s * (rect.size.y / 2 - 0.1), h), Vector3(rect.size.x, 0.02, 0.2), Color("ffb02e"), false)
		box(v(c.x + s * (rect.size.x / 2 - 0.1), c.y, h), Vector3(0.2, 0.02, rect.size.y), Color("ffb02e"), false)


## Рампа: rect — основание, dir — сторона, в которую она поднимается.
func ramp(rect: Rect2, h: float, dir: Vector2, color: Color) -> void:
	var along_x := absf(dir.x) > 0.5
	var prism := PrismMesh.new()
	var length := rect.size.x if along_x else rect.size.y
	var width := rect.size.y if along_x else rect.size.x
	prism.size = Vector3(length, h, width)
	prism.left_to_right = 1.0
	prism.material = mat(color)
	var mi := MeshInstance3D.new()
	mi.mesh = prism
	mi.position = v(rect.get_center().x, rect.get_center().y, h / 2)
	mi.rotation.y = atan2(-dir.y, dir.x)
	_geo.add_child(mi)
	_collide(_wrap(mi), 2)


func _wrap(mi: MeshInstance3D) -> Node3D:
	var n := Node3D.new()
	_geo.add_child(n)
	mi.reparent(n)
	return n


## Крыша на столбах.
func roof(rect: Rect2, h: float, color: Color, pillars := true) -> void:
	var c := rect.get_center()
	box(v(c.x, c.y, h), Vector3(rect.size.x, 0.35, rect.size.y), color, true, 2)
	if pillars:
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				box(v(c.x + sx * (rect.size.x / 2 - 0.4), c.y + sz * (rect.size.y / 2 - 0.4)), Vector3(0.5, h, 0.5), color.darkened(0.3))


func container(kind: String, x: float, z: float, rot := 0.0, y := 0.0) -> void:
	model(IND + "shipping-container-" + kind + ".glb", v(x, z, y), rot, 7.4)


func car(kind: String, x: float, z: float, rot := 0.0) -> void:
	model(CAR + kind + ".glb", v(x, z), rot, 1.55)


## Деревянный ящик из набора машин; s — сторона в метрах.
func crate(x: float, z: float, s := 1.25, rot := 0.0, y := 0.0) -> void:
	model(CAR + "box.glb", v(x, z, y), rot, s / 0.71)


func barrier(x: float, z: float, rot := 0.0) -> void:
	model(ROAD + "construction-barrier.glb", v(x, z), rot, Vector3(8, 8.4, 11))


func dumpster(x: float, z: float, rot := 0.0) -> void:
	model(ROAD + "dumpster.glb", v(x, z), rot, 7.0)


func planter(x: float, z: float, rot := 0.0) -> void:
	model(SUB + "planter.glb", v(x, z), rot, Vector3(7.5, 7.0, 6.5))


func fence(x: float, z: float, rot := 0.0, count := 1) -> void:
	var d := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(rot)) * 3.6
	for i in count:
		model(SUB + "fence.glb", v(x, z) + d * i, rot, 7.6)


## Дерево: столкновение только со стволом, чтобы крона не мешала стрельбе.
func tree(x: float, z: float, s := 8.0) -> void:
	model(SUB + ("tree-large.glb" if _rng.randf() > 0.4 else "tree-small.glb"), v(x, z), _rng.randf() * 360.0, s * _rng.randf_range(0.85, 1.15), false)
	var c := CylinderShape3D.new()
	c.radius = 0.3
	c.height = 3.0
	_body(c, Transform3D(Basis(), v(x, z, 1.5)))
	solids.append([r(x - 0.5, z - 0.5, x + 0.5, z + 0.5), 1])


func road(kind: String, x: float, z: float, rot := 0.0, s := 8.0) -> void:
	model(ROAD + kind + ".glb", v(x, z, 0.005), rot, Vector3(s, 0.6, s), false)


func lamp(x: float, z: float, rot := 0.0, color := Color("ffc98a"), energy := 3.0) -> void:
	model(ROAD + "light-curved.glb", v(x, z), rot, 8.5, false)
	if energy <= 0.0:
		return
	var off := Vector3(0, 5.1, -1.5).rotated(Vector3.UP, deg_to_rad(rot))
	var l := OmniLight3D.new()
	l.position = v(x, z) + off
	l.light_color = color
	l.light_energy = energy
	l.omni_range = 13.0
	l.omni_attenuation = 1.2
	_geo.add_child(l)


## Точка закладки: разметка на полу и большая буква на стенде.
func site(id: String, rect: Rect2, y := 0.0) -> void:
	var c := rect.get_center()
	sites[id] = {center = v(c.x, c.y, y), rect = rect}
	var col := Color("ff5d3a")
	for s in [-1, 1]:
		box(v(c.x, c.y + s * rect.size.y / 2, y), Vector3(rect.size.x, 0.02, 0.25), col, false)
		box(v(c.x + s * rect.size.x / 2, c.y, y), Vector3(0.25, 0.02, rect.size.y), col, false)
	var l := Label3D.new()
	l.text = id
	l.font = load("res://Assets/UI Pack - Sci-fi/Font/Kenney Future.ttf")
	l.font_size = 256
	l.pixel_size = 0.016
	l.modulate = Color(col, 0.75)
	l.outline_size = 0
	l.position = v(c.x, c.y, y + 0.04)
	l.rotation_degrees = Vector3(-90, 0, 0)
	_geo.add_child(l)


## Буква-указатель на стене.
func sign_text(text: String, pos: Vector3, rot: float, color := Color("ff5d3a"), size := 0.012) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://Assets/UI Pack - Sci-fi/Font/Kenney Future.ttf")
	l.font_size = 192
	l.pixel_size = size
	l.modulate = color
	l.outline_size = 24
	l.outline_modulate = Color(0, 0, 0, 0.5)
	l.position = pos
	l.rotation_degrees.y = rot
	_geo.add_child(l)


func spawn_grid(team: int, c: Vector3, dx: Vector3, dz: Vector3, look: Vector3) -> void:
	for i in 5:
		spawns[team].append(c + dx * (i - 2) + dz * (i % 2))
	for i in 5:
		spawns[team].append(c + dx * (i - 2) - dz * (1 + i % 2))
	spawn_look[team] = look


func sky(top: Color, horizon: Color, sun_rot: Vector3, sun_color: Color, sun_energy: float, ambient: float, fog := 0.0, fog_color := Color.WHITE) -> void:
	var e := Environment.new()
	var s := Sky.new()
	var m := ProceduralSkyMaterial.new()
	m.sky_top_color = top
	m.sky_horizon_color = horizon
	m.ground_horizon_color = horizon
	m.ground_bottom_color = top.darkened(0.5)
	m.sun_angle_max = 12.0
	s.sky_material = m
	e.sky = s
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = ambient
	e.ambient_light_sky_contribution = 0.35
	e.ambient_light_color = horizon.lerp(Color("dfe6f5"), 0.8)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.tonemap_white = 4.0
	e.ssao_enabled = Game.opts.quality > 0
	e.ssao_radius = 1.4
	e.ssao_intensity = 2.4
	e.glow_enabled = true
	e.glow_intensity = 0.5
	e.glow_bloom = 0.03
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.15
	e.adjustment_contrast = 1.06
	if fog > 0.0 and not backdrop:
		e.fog_enabled = true
		e.fog_density = fog
		e.fog_light_color = fog_color
		e.fog_sky_affect = 0.25
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = sun_rot
	l.light_color = sun_color
	l.light_energy = sun_energy
	l.shadow_enabled = true
	l.directional_shadow_max_distance = 90.0
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if Game.opts.quality > 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	l.shadow_blur = 1.2
	add_child(l)


# --- Служебное ------------------------------------------------------------

func _ground() -> void:
	var c := bounds.get_center()
	var shape := BoxShape3D.new()
	shape.size = Vector3(bounds.size.x + 8, 2, bounds.size.y + 8)
	_body(shape, Transform3D(Basis(), v(c.x, c.y, -1.0)))
	var mi := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(700, 700)
	var m := StandardMaterial3D.new()
	var g := NoiseTexture2D.new()
	var n := FastNoiseLite.new()
	n.frequency = 0.012
	n.fractal_octaves = 4
	g.noise = n
	g.seamless = true
	g.width = 512
	g.height = 512
	var ramp_tex := Gradient.new()
	ramp_tex.set_color(0, ground_color.darkened(0.09))
	ramp_tex.set_color(1, ground_color.lightened(0.07))
	g.color_ramp = ramp_tex
	m.albedo_texture = g
	m.uv1_scale = Vector3(28, 28, 28)
	m.roughness = 0.95
	p.material = m
	mi.mesh = p
	add_child(mi)


## Забор по краю карты, невидимая стена над ним и дальний силуэт города.
func _perimeter() -> void:
	var b := bounds
	var col := Color("78808f")
	var e := b.end
	var p := b.position
	for s in [[p.x, p.y, e.x, p.y], [p.x, e.y, e.x, e.y], [p.x, p.y, p.x, e.y], [e.x, p.y, e.x, e.y]]:
		wall(s[0], s[1], s[2], s[3], 3.6, col, 0.6)
		solids.pop_back()
		var shape := BoxShape3D.new()
		shape.size = Vector3(maxf(absf(s[2] - s[0]), 0.6), 30, maxf(absf(s[3] - s[1]), 0.6))
		_body(shape, Transform3D(Basis(), v((s[0] + s[2]) / 2, (s[1] + s[3]) / 2, 15)))
	skyline()


func skyline() -> void:
	pass


## Кольцо декоративных зданий за забором.
func ring(paths: Array, step: float, dist: float, scl: float, jitter := 0.25) -> void:
	var b := bounds.grow(dist)
	var list := []
	var x := b.position.x
	while x <= b.end.x:
		list.append([v(x, b.position.y), 0.0])
		list.append([v(x, b.end.y), 180.0])
		x += step
	var z := b.position.y + step
	while z < b.end.y:
		list.append([v(b.position.x, z), 90.0])
		list.append([v(b.end.x, z), -90.0])
		z += step
	for it in list:
		var s := scl * _rng.randf_range(1.0 - jitter, 1.0 + jitter)
		model(paths[_rng.randi() % paths.size()], it[0], it[1], s, false)


func _bake() -> void:
	var nm := NavigationMesh.new()
	nm.cell_size = 0.25
	nm.cell_height = 0.1
	nm.agent_radius = 0.5
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.1
	nm.agent_max_slope = 40.0
	nm.region_min_size = 12.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.filter_baking_aabb = AABB(Vector3(bounds.position.x, -0.5, bounds.position.y), Vector3(bounds.size.x, 4.0, bounds.size.y))
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, _geo)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	nav_region = NavigationRegion3D.new()
	nav_region.navigation_mesh = nm
	var nav_map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_height(nav_map, 0.1)
	NavigationServer3D.map_set_use_async_iterations(nav_map, false)
	NavigationServer3D.region_set_use_async_iterations(nav_region.get_rid(), false)
	add_child(nav_region)
