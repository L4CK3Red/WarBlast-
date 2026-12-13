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
## Захват точек: имя → [центр, радиус]. Путь от обеих баз должен быть примерно равным.
var zones := {}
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
var terrain := false                     # холмы вместо плоской земли: форма в height(), цвет в paint()
var flak := [[], []]                     # верх постаментов зениток: у рейдеров и у спецназа
var tanks := [[], []]                    # стоянки танков: [место, курс]
var tank_nav := RID()                    # отдельная навигация для танков: проходы шире, ящики не в счёт
var relief: ImageTexture                 # вид рельефа сверху для радара
var nav_region: NavigationRegion3D
var time := 0                            # номер в DayLight.TIMES
var weather := 0                         # номер в DayLight.WEATHER
var _floor_mat: StandardMaterial3D
var lit := 0.0                           # насколько горит искусственный свет: 0 — день, 1 — ночь
var _own_sky := {}
var _env: Environment
var _sun: DirectionalLight3D
var _lamps: Array[Array] = []            # [свет, его сила ночью]
var _glows: Array[Node3D] = []           # лампы и пламя, видные только при включённом свете
var _windows: Array[Array] = []          # [дом, дневной меш, ночной меш]
var _geo: Node3D
var _marks: Array[Node3D] = []           # разметка точек закладки и указатели
var _zone_mode := false
var breakables: Array[Breakable] = []    # укрытия, которые крошатся от попаданий
var vehicles: Array[Vehicle] = []        # машины, которые можно взорвать
var _last_body: StaticBody3D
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
	set_time(Game.setup.time)
	if bake:
		_bake()


## В режиме захвата свои точки: разметка закладки и указатели к ней не нужны.
func use_zones() -> void:
	_zone_mode = true
	for m in _marks:
		m.hide()


func place_name(p: Vector3) -> String:
	if _zone_mode:
		for id: String in zones:
			var c: Vector3 = zones[id][0]
			if Vector2(p.x - c.x, p.z - c.z).length() < zones[id][1]:
				return "Точка " + id
	for pl in places:
		if pl[0].has_point(Vector2(p.x, p.z)):
			return pl[1].replace("Точка", "Сектор") if _zone_mode else pl[1]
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
	return Vector3(x, y + height(x, z), z)


## Высота земли. Всё, что ставится через v(), само встаёт на склон.
func height(_x: float, _z: float) -> float:
	return 0.0


## Цвет земли на картах с рельефом. steep — крутизна, 0 — ровно.
func paint(_x: float, _z: float, _steep: float) -> Color:
	return ground_color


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


## Модель, которую можно раскрошить выстрелами.
func soft(path: String, pos: Vector3, rot: float, scl: Variant) -> void:
	var n := model(path, pos, rot, scl)
	if backdrop:
		return
	var b := Breakable.new()
	add_child(b)
	b.setup(path, n, _last_body)
	for o in breakables:
		if pos.y > 0.3 and absf(o.top() - pos.y) < 0.25 and o.covers(pos):
			b.below = o
			o.above.append(b)
	breakables.append(b)


## Машина, которую можно взорвать.
func vehicle(path: String, pos: Vector3, rot: float, scl: Variant) -> void:
	var n := model(path, pos, rot, scl)
	if backdrop:
		return
	var c := Vehicle.new()
	add_child(c)
	c.setup(n, _last_body)
	vehicles.append(c)
	if vehicles.size() % 3 == 1:
		c.add_beams()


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
	_last_body = b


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
	model(path, Vector3(ctr.x - c.x, height(ctr.x, ctr.y), ctr.y - c.z), turn * 90.0, s, true, 0)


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
	vehicle(CAR + kind + ".glb", v(x, z), rot, 1.55)


## Деревянный ящик из набора машин; s — сторона в метрах.
func crate(x: float, z: float, s := 1.25, rot := 0.0, y := 0.0) -> void:
	soft(CAR + "box.glb", v(x, z, y), rot, s / 0.71)


func barrier(x: float, z: float, rot := 0.0) -> void:
	soft(ROAD + "construction-barrier.glb", v(x, z), rot, Vector3(8, 8.4, 11))


func dumpster(x: float, z: float, rot := 0.0) -> void:
	model(ROAD + "dumpster.glb", v(x, z), rot, 7.0)


func planter(x: float, z: float, rot := 0.0) -> void:
	soft(SUB + "planter.glb", v(x, z), rot, Vector3(7.5, 7.0, 6.5))


func fence(x: float, z: float, rot := 0.0, count := 1) -> void:
	var d := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(rot)) * 3.6
	for i in count:
		soft(SUB + "fence.glb", v(x, z) + d * i, rot, 7.6)


## Дерево: столкновение только со стволом, чтобы крона не мешала стрельбе.
func tree(x: float, z: float, s := 8.0) -> void:
	var trunk := model(SUB + ("tree-large.glb" if _rng.randf() > 0.4 else "tree-small.glb"), v(x, z), _rng.randf() * 360.0, s * _rng.randf_range(0.85, 1.15), false)
	var c := CylinderShape3D.new()
	c.radius = 0.3
	c.height = 3.0
	_body(c, Transform3D(Basis(), v(x, z, 1.5)))
	_last_body.set_meta("tree", trunk)
	solids.append([r(x - 0.5, z - 0.5, x + 0.5, z + 0.5), 1])


## Танк повалил дерево.
func fell(body: StaticBody3D, dir: Vector3) -> void:
	var n: Node3D = body.get_meta("tree")
	body.remove_meta("tree")
	body.collision_layer = 0
	var axis := Vector3.UP.cross(Vector3(dir.x, 0, dir.z)).normalized()
	var from := n.quaternion
	var t := n.create_tween()
	t.tween_method(func(a: float): n.quaternion = Quaternion(axis, a) * from, 0.0, 1.5, 0.9).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func road(kind: String, x: float, z: float, rot := 0.0, s := 8.0) -> void:
	model(ROAD + kind + ".glb", v(x, z, 0.005), rot, Vector3(s, 0.6, s), false)


func lamp(x: float, z: float, rot := 0.0, color := DayLight.WARM, energy := 3.4) -> void:
	model(ROAD + "light-curved.glb", v(x, z), rot, 8.5, false)
	var at := v(x, z) + Vector3(0, 5.1, -1.5).rotated(Vector3.UP, deg_to_rad(rot))
	_lamp_light(at, color, energy, 13.0)
	_glow(DayLight.bulb(0.13, color), at + Vector3(0, 0.4, 0))
	_glow(DayLight.cone(5.4, 2.6, color), at - Vector3(0, 2.3, 0))


## Расставить фонари там, где до ближайшего дальше step: у стен и контейнеров, рожком к проходу.
func fill_lamps(step := 15.0) -> void:
	var area := bounds.grow(-2.0)
	for x in range(int(area.position.x), int(area.end.x), 2):
		for z in range(int(area.position.y), int(area.end.y), 2):
			var p := Vector2(x, z)
			if _lamps.any(func(l): return Vector2(l[0].position.x, l[0].position.z).distance_to(p) < step):
				continue
			var near := INF
			var away := Vector2.ZERO
			for s in solids:
				var q := p.clamp(s[0].position, s[0].end)
				var d := p.distance_to(q)
				if d < near:
					near = d
					away = p - q
			# Опора вплотную к стене, а под рожком и дальше свободно
			if near < 0.6 or near > 1.6:
				continue
			var dir := Vector2(signf(away.x), 0) if absf(away.x) > absf(away.y) else Vector2(0, signf(away.y))
			if solids.any(func(s): return s[0].grow(0.8).has_point(p + dir * 2.5)):
				continue
			lamp(x, z, rad_to_deg(atan2(-dir.x, -dir.y)))


## Точка закладки: разметка на полу и большая буква на стенде.
func site(id: String, rect: Rect2, y := 0.0) -> void:
	var c := rect.get_center()
	sites[id] = {center = v(c.x, c.y, y), rect = rect}
	var col := Color("ff5d3a")
	for s in [-1, 1]:
		_marks.append(box(v(c.x, c.y + s * rect.size.y / 2, y), Vector3(rect.size.x, 0.02, 0.25), col, false))
		_marks.append(box(v(c.x + s * rect.size.x / 2, c.y, y), Vector3(0.25, 0.02, rect.size.y), col, false))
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
	_marks.append(l)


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
	_marks.append(l)


func spawn_grid(team: int, c: Vector3, dx: Vector3, dz: Vector3, look: Vector3) -> void:
	for i in 5:
		spawns[team].append(c + dx * (i - 2) + dz * (i % 2))
	for i in 5:
		spawns[team].append(c + dx * (i - 2) - dz * (1 + i % 2))
	spawn_look[team] = look


## Собственное небо карты. lit_own — горят ли при нём фонари и окна: 0 — нет, 1 — ночь.
func sky(top: Color, horizon: Color, sun_rot: Vector3, sun_color: Color, sun_energy: float, ambient: float, fog := 0.0, fog_color := Color.WHITE, lit_own := 0.0) -> void:
	_own_sky = {top = top, horizon = horizon, pitch = sun_rot.x, sun = sun_color, energy = sun_energy, ambient = ambient, fog = fog, fog_color = fog_color, lit = lit_own}
	var e := Environment.new()
	_env = e
	e.sky = Sky.new()
	e.sky.sky_material = ProceduralSkyMaterial.new()
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 0.35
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
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = sun_rot
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 90.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if Game.opts.quality > 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.shadow_blur = 1.2
	add_child(_sun)


## Переключить время суток (номер в DayLight.TIMES). Можно вызывать и на готовой карте: так делает меню.
func set_time(t: int) -> void:
	time = t
	weather = Game.setup.weather
	var d: Dictionary = DayLight.TIMES[t] if t > 0 else _own_sky
	var w := DayLight.weather()
	lit = maxf(d.lit, w.get("lit", 0.0))
	var dark: bool = d.lit > 0.9
	if w.has("cloud"):
		# Тучи ночью тёмные, на закате ловят цвет горизонта
		d = d.duplicate()
		var cloud: Color = w.cloud.lerp(d.horizon, 0.35 * minf(d.lit, 0.6))
		cloud = Color(cloud.r * 0.13, cloud.g * 0.15, cloud.b * 0.22) if dark else cloud
		d.top = d.top.lerp(cloud.darkened(0.15), w.grey)
		d.horizon = d.horizon.lerp(cloud, w.grey)
		d.fog_color = cloud
		d.fog = w.fog
		d.energy *= w.sun
		d.ambient *= w.ambient
	_env.background_energy_multiplier = 1.0
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY if w.has("cloud") else DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	if _floor_mat:
		_floor_mat.roughness = 0.38 if w.get("wet", false) else 0.95
	var m: ProceduralSkyMaterial = _env.sky.sky_material
	m.sky_top_color = d.top
	m.sky_horizon_color = d.horizon
	m.ground_horizon_color = d.horizon
	m.ground_bottom_color = d.top.darkened(0.5)
	m.sun_angle_max = 5.0 if dark else 12.0
	m.sky_cover = DayLight.stars() if dark and not w.has("cloud") else null
	_env.ambient_light_energy = d.ambient
	_env.ambient_light_color = d.horizon.lerp(Color("dfe6f5"), 0.8)
	_env.fog_enabled = d.fog > 0.0 and (not backdrop or w.has("cloud"))
	# На большой карте та же дымка скрыла бы всё вдали
	_env.fog_density = d.fog * (minf(1.0, 90.0 / bounds.size.x) if t > 0 and not w.has("cloud") else 1.0) * (0.3 if backdrop else 1.0)
	_env.fog_light_color = d.fog_color
	_env.fog_sky_affect = 0.85 if w.has("cloud") else 0.25
	_sun.rotation_degrees.x = d.pitch
	_sun.light_color = d.sun
	_sun.light_energy = d.energy
	# Искусственный свет
	for l: Array in _lamps:
		l[0].visible = lit > 0.0
		l[0].light_energy = l[1] * lit
	for n in _glows:
		n.visible = lit > 0.0
	for c in vehicles:
		c.set_beams(lit > 0.0)
	if lit > 0.0 and _windows.is_empty():
		for mi: MeshInstance3D in _geo.find_children("*", "MeshInstance3D", true, false):
			var p := mi.mesh.resource_path if mi.mesh else ""
			if p.begins_with(COM) or p.begins_with(IND) or p.begins_with(SUB):
				var night := DayLight.night_mesh(mi.mesh)
				if night:
					_windows.append([mi, mi.mesh, night])
	for pane: Array in _windows:
		pane[0].mesh = pane[2] if lit > 0.0 else pane[1]
		if lit > 0.0:
			for i in pane[2].get_surface_count():
				pane[2].surface_get_material(i).set_shader_parameter("power", 0.7 + 0.9 * lit)


## Молния подсвечивает и небо.
func sky_flash(k: float) -> void:
	_env.background_energy_multiplier = 1.0 + k * 0.8


## Освещено ли место фонарём или костром.
func lamp_near(p: Vector3) -> bool:
	for l: Array in _lamps:
		var at: Vector3 = l[0].position
		if Vector2(at.x - p.x, at.z - p.z).length_squared() < 49.0:
			return true
	return false


func _lamp_light(at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.omni_range = reach
	l.omni_attenuation = 1.2
	_geo.add_child(l)
	_lamps.append([l, energy])
	return l


func _glow(n: Node3D, at: Vector3) -> void:
	n.position = at
	_geo.add_child(n)
	_glows.append(n)


## Костёр: днём только поленья и камни.
func campfire(x: float, z: float) -> void:
	for i in 7:
		var a := i * TAU / 7.0
		box(v(x + cos(a) * 0.62, z + sin(a) * 0.62, -0.06), Vector3(0.3, 0.26, 0.3), Color("8d877d"), false, -1, i * 40.0)
	for i in 3:
		box(v(x, z, 0.02 + i * 0.09), Vector3(0.95, 0.14, 0.16), Color("6b4a30"), false, -1, i * 60.0)
	var at := v(x, z, 0.3)
	var p := CPUParticles3D.new()
	p.amount = 22
	p.lifetime = 0.7
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.2
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0, 1.0, 0)
	p.initial_velocity_min = 0.7
	p.initial_velocity_max = 1.7
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var k := Curve.new()
	k.add_point(Vector2(0, 1.0))
	k.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = k
	var m := SphereMesh.new()
	m.radius = 0.17
	m.height = 0.34
	m.radial_segments = 8
	m.rings = 4
	var hot := Fx._hot(Color("ff8a30"), 1.8)
	hot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hot.albedo_color.a = 0.75
	m.material = hot
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow(p, at)
	_lamp_light(at + Vector3(0, 0.9, 0), Color("ff9a4a"), 3.6, 11.0)


# --- Служебное ------------------------------------------------------------

func _ground() -> void:
	if terrain:
		_terrain()
		return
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
	_floor_mat = m
	m.albedo_texture = g
	m.uv1_scale = Vector3(28, 28, 28)
	m.roughness = 0.95
	p.material = m
	mi.mesh = p
	add_child(mi)


## Сетка холмов: внутри карты с коллизией, дальше до гор только вид.
func _terrain() -> void:
	const CELL := 2.0
	const OUT := 70.0
	var area := bounds.grow(OUT)
	var nx := int(area.size.x / CELL)
	var nz := int(area.size.y / CELL)
	var hs := PackedFloat32Array()
	hs.resize((nx + 1) * (nz + 1))
	for i in nx + 1:
		for j in nz + 1:
			hs[i * (nz + 1) + j] = height(area.position.x + i * CELL, area.position.y + j * CELL)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var solid := PackedVector3Array()
	var inner := bounds.grow(4.0)
	for i in nx:
		for j in nz:
			var x := area.position.x + i * CELL
			var z := area.position.y + j * CELL
			var a := Vector3(x, hs[i * (nz + 1) + j], z)
			var b := Vector3(x + CELL, hs[(i + 1) * (nz + 1) + j], z)
			var c := Vector3(x + CELL, hs[(i + 1) * (nz + 1) + j + 1], z + CELL)
			var d := Vector3(x, hs[i * (nz + 1) + j + 1], z + CELL)
			for t in [[a, b, c], [a, c, d]]:
				var n: Vector3 = (t[2] - t[0]).cross(t[1] - t[0]).normalized()
				var mid: Vector3 = (t[0] + t[1] + t[2]) / 3.0
				var col := paint(mid.x, mid.z, 1.0 - n.y)
				for p in t:
					verts.append(p)
					norms.append(n)
					cols.append(col)
				if inner.has_point(Vector2(mid.x, mid.z)):
					solid.append_array(PackedVector3Array(t))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := StandardMaterial3D.new()
	_floor_mat = m
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	add_child(mi)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(solid)
	_body(shape, Transform3D.IDENTITY)
	# Картинка для радара: цвет земли с подсветкой высоты
	var img := Image.create(int(bounds.size.x), int(bounds.size.y), false, Image.FORMAT_RGB8)
	for i in img.get_width():
		for j in img.get_height():
			var x := bounds.position.x + i + 0.5
			var z := bounds.position.y + j + 0.5
			var h := height(x, z)
			var slope := h - height(x - 1.0, z - 1.0)
			var col := paint(x, z, 0.0).lerp(Color("3a4152"), 0.45)
			img.set_pixel(i, j, col.lightened(clampf(h * 0.02 + slope * 0.35, 0.0, 0.5)).darkened(clampf(-slope * 0.45, 0.0, 0.5)))
	relief = ImageTexture.create_from_image(img)


## Забор по краю карты, невидимая стена над ним и дальний силуэт города.
func _perimeter() -> void:
	var b := bounds
	var col := Color("78808f")
	var e := b.end
	var p := b.position
	for s in [[p.x, p.y, e.x, p.y], [p.x, e.y, e.x, e.y], [p.x, p.y, p.x, e.y], [e.x, p.y, e.x, e.y]]:
		if not terrain:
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
	nm.agent_max_climb = 0.2 if terrain else 0.1  # на склонах перепад между клетками больше
	nm.agent_max_slope = 40.0
	nm.region_min_size = 12.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.filter_baking_aabb = AABB(Vector3(bounds.position.x, -0.5, bounds.position.y), Vector3(bounds.size.x, 14.0 if terrain else 4.0, bounds.size.y))
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, _geo)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	if not tanks[0].is_empty():
		_bake_tanks(nm.duplicate())
	nav_region = NavigationRegion3D.new()
	nav_region.navigation_mesh = nm
	var nav_map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_height(nav_map, 0.1)
	NavigationServer3D.map_set_use_async_iterations(nav_map, false)
	NavigationServer3D.region_set_use_async_iterations(nav_region.get_rid(), false)
	add_child(nav_region)


func _bake_tanks(nm: NavigationMesh) -> void:
	nm.clear()
	nm.agent_radius = 2.25
	nm.agent_height = 2.6
	for b in breakables:
		b.set_solid(false)  # ящики и заборы танк сносит
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, _geo)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	for b in breakables:
		b.set_solid(true)
	tank_nav = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(tank_nav, nm.cell_size)
	NavigationServer3D.map_set_cell_height(tank_nav, nm.cell_height)
	NavigationServer3D.map_set_use_async_iterations(tank_nav, false)
	NavigationServer3D.map_set_active(tank_nav, true)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	NavigationServer3D.region_set_use_async_iterations(region.get_rid(), false)
	add_child(region)
	region.set_navigation_map(tank_nav)


func _exit_tree() -> void:
	if tank_nav.is_valid():
		NavigationServer3D.free_rid(tank_nav)
		tank_nav = RID()
