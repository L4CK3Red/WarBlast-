extends MapWide
## Долина. Большая открытая карта под битву 15 на 15: базы на западе и востоке, между ними пять точек.
## Всё поставлено центрально-симметрично через пары (x, z) и (-x, -z), поэтому стороны равны.

## Холмы: центр, радиус, высота. Каждый повторяется напротив.
const HILLS := [[-24.0, 6.0, 19.0, 4.2], [-4.0, -50.0, 17.0, 4.5], [-60.0, -36.0, 24.0, 6.5], [-55.0, 12.0, 13.0, 3.0], [-24.0, 50.0, 18.0, 4.5], [-44.0, -10.0, 12.0, 2.2]]
const FORT := [0.0, 0.0, 34.0, 6.5]
## Ровные места: центр, где ровно, где сходит на нет, высота.
const FLATS := [[-74.0, 0.0, 11.0, 20.0, 0.5], [-42.0, 28.0, 14.0, 23.0, 0.8], [-20.0, -34.0, 13.0, 22.0, 1.0]]
const ROADS := [
	[Vector2(-74, 0), Vector2(-62, 18), Vector2(-42, 28), Vector2(-18, 30), Vector2(2, 38), Vector2(20, 34)],
	[Vector2(-74, 0), Vector2(-58, -16), Vector2(-40, -26), Vector2(-20, -34)],
	[Vector2(-42, 28), Vector2(-26, 22), Vector2(-9, 11), Vector2(0, 0)],
]

func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := (_noise.get_noise_2d(x, z) + _noise.get_noise_2d(-x, -z)) * 0.7 + 0.8
	for k in HILLS:
		h += k[3] * (_bump(p.distance_to(Vector2(k[0], k[1])), k[2]) + _bump(p.distance_to(Vector2(-k[0], -k[1])), k[2]))
	for f in FLATS:
		for s in [1.0, -1.0]:
			h = lerpf(h, f[4], 1.0 - smoothstep(f[2], f[3], p.distance_to(Vector2(f[0], f[1]) * s)))
	# Форт: плоская вершина, к ней поднимаются ровные склоны
	var d := p.length()
	h = lerpf(h, FORT[3], 1.0 - smoothstep(11.0, FORT[2], d))
	# За границей поднимаются горы
	var b := bounds
	var out := Vector2(maxf(maxf(b.position.x - x, x - b.end.x), 0.0), maxf(maxf(b.position.y - z, z - b.end.y), 0.0)).length()
	if out > 0.0:
		h += pow(out / 45.0, 1.3) * 26.0 * (1.0 + _noise.get_noise_2d(x * 0.8, z * 0.8) * 0.9)
	return h


func _road(p: Vector2) -> float:
	var best := INF
	for path in ROADS:
		for i in path.size() - 1:
			for s in [1.0, -1.0]:
				best = minf(best, Geometry2D.get_closest_point_to_segment(p, path[i] * s, path[i + 1] * s).distance_to(p))
	return best


func paint(x: float, z: float, steep: float) -> Color:
	var n := _noise.get_noise_2d(x * 2.3 + 50.0, z * 2.3)
	var c := Color("7fae52").lerp(Color("5f9448"), clampf(n * 1.6 + 0.5, 0.0, 1.0))
	if bounds.grow(6.0).has_point(Vector2(x, z)):
		var d := _road(Vector2(x, z))
		c = c.lerp(Color("c2a06c"), 1.0 - smoothstep(1.8, 3.4, d + n))
		for k in [[0.0, 0.0, 11.0], [-74.0, 0.0, 10.0], [74.0, 0.0, 10.0], [-20.0, -34.0, 10.0], [20.0, 34.0, 10.0]]:
			c = c.lerp(Color("b39a72"), (1.0 - smoothstep(k[2] - 3.0, k[2] + 2.0, Vector2(x - k[0], z - k[1]).length() + n * 3.0)) * 0.85)
	return c.lerp(Color("8b8378"), smoothstep(0.1, 0.22, steep))


## Стог сена.
func _hay(x: float, z: float, rot: float) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.85
	c.bottom_radius = 0.85
	c.height = 1.5
	c.radial_segments = 12
	c.material = mat(Color("d9b451"))
	mi.mesh = c
	mi.position = v(x, z, 0.8)
	mi.rotation_degrees = Vector3(0, rot, 90)
	_geo.add_child(mi)
	_collide(_wrap(mi), 1)


func build() -> void:
	bounds = r(-86, -62, 86, 62)
	terrain = true
	ground_color = Color("6fa04d")
	surface = "step_grass"
	ambient_file = ""
	sky(Color("3d86d8"), Color("ffe3bd"), Vector3(-38, 52, 0), Color("ffedcf"), 1.75, 1.0, 0.0007, Color("d5e2ea"))
	var stone := Color("a49a8a")
	var wood := Color("9a7249")

	_camp(Color("c98a3a"), Color("4a7fb0"), stone)

	# --- A и E: деревни
	for q in [["n", -51.0, 34.0, 0], ["d", -40.5, 38.5, 1], ["b", -33.0, 33.0, 2], ["e", -48.5, 20.0, 3], ["t", -34.5, 20.5, 0]]:
		for s in [1, -1]:
			fit(SUB + "building-type-%s.glb" % q[0], Rect2(q[1] * s - 3.6, q[2] * s - 3.4, 7.2, 6.8), 6.5, q[3] + (2 if s < 0 else 0))
	_pair(-44.6, 25.0, 20, func(x, z, a): car("truck", x, z, a))
	_pair(-38.6, 30.6, 12, func(x, z, a): crate(x, z, 1.3, a))
	_pair(-40.0, 25.2, 0, func(x, z, _a): planter(x, z, 90))
	_pair(-45.8, 29.6, 0, func(x, z, _a): planter(x, z, 0))
	_pair(-28.6, 26.0, 90, func(x, z, a): fence(x, z, a, 1))
	_pair(-55.5, 26.0, 90, func(x, z, a): fence(x, z, a, 1))
	for q in [[-57, 40, 30], [-54.5, 43.5, 75], [-60.5, 37.5, 10], [-28, 43, 50], [-63, 27, 20]]:
		_pair(q[0], q[1], q[2], _hay)

	# --- B и D: лесопилка
	for s in [1, -1]:
		fit(IND + "building-k.glb", Rect2(-27.5 * s - 4.5, -42.0 * s - 3.5, 9, 7), 6.0, 0 if s > 0 else 2)
		fit(IND + "building-b.glb", Rect2(-11.0 * s - 3.5, -41.0 * s - 3.5, 7, 7), 7.0, 1)
	_pair(-27.6, -29.5, 20, func(x, z, a): container("b", x, z, a))
	_pair(-12.6, -29.6, 80, func(x, z, a): container("c", x, z, a))
	_pair(-19.0, -42.5, 5, func(x, z, a): vehicle(CAR + "tractor-shovel.glb", v(x, z), a, 1.6))
	_pair(-21.8, -36.4, 15, func(x, z, a): crate(x, z, 1.3, a))
	_pair(-17.6, -32.2, 40, func(x, z, a): crate(x, z, 1.3, a))
	_pair(-24.0, -33.0, 0, func(x, z, _a): barrier(x, z, 90))
	for k in 3:
		_pair(-15.2, -36.0 - k * 1.1, 0, func(x, z, _a): box(v(x, z), Vector3(5.0, 0.9, 0.9), wood.darkened(0.08 * k)))

	# --- C: форт на вершине. Стены с проломами, башня в середине
	for s in [1, -1]:
		wall(-10.5 * s, -10 * s, -3.5 * s, -10 * s, 2.6, stone, 0.8)
		wall(3.5 * s, -10 * s, 7.0 * s, -10 * s, 1.1, stone, 0.8)
		wall(10.5 * s, -10 * s, 10.5 * s, -4.0 * s, 2.6, stone, 0.8)
		wall(10.5 * s, 0.5 * s, 10.5 * s, 5.0 * s, 1.1, stone, 0.8)
		box(v(10.5 * s, -10 * s), Vector3(2.4, 4.2, 2.4), stone.darkened(0.12), true, 0)
		box(v(-10.5 * s, -10 * s), Vector3(2.4, 3.2, 2.4), stone.darkened(0.12), true, 0)
		crate(-6.5 * s, 4.6 * s, 1.3, 12)
		crate(4.6 * s, 6.2 * s, 1.3, 50)
		barrier(-5.2 * s, -4.4 * s, 90)
	box(v(0, 0), Vector3(3.6, 7.5, 3.6), stone, true, 0)
	box(v(0, 0, 7.5), Vector3(4.4, 0.7, 4.4), stone.darkened(0.2), false)

	# --- Укрытия в поле: скалы, стога, брошенные машины
	for q in [[-13, 17, 1.9], [-17, -12, 2.1], [-31, -8, 1.7], [-35, 6, 1.8], [-50, -2, 1.6], [-54, -22, 2.0], [-37, -18, 1.5], [-5, 25, 1.7],
			[-30, 12, 1.5], [-66, 24, 2.2], [-8, -22, 1.8], [-40, -43, 2.4], [-46, 48, 2.0], [-12, 45, 2.1], [-22, 17, 1.4], [-70, -28, 2.3], [-19, 2, 1.7], [-3, -34, 1.5]]:
		_pair(q[0], q[1], 0, func(x, z, _a): _rock(x, z, q[2]))
	for q in [["sedan", -58, 15, 120], ["van", -24, 28, 70], ["suv", -43, -24, 60], ["hatchback-sports", -6, 34, 95], ["delivery", -31, -27, 40], ["taxi", -14, 13, 140]]:
		_pair(q[1], q[2], q[3], func(x, z, a): car(q[0], x, z, a))
	for q in [[-52, 4, 20], [-49, 8, 70], [-34, -34, 10], [-20, 40, 35], [-60, -10, 60], [-9, 20, 15]]:
		_pair(q[0], q[1], q[2], _hay)

	# --- Свет: фонари у дорог и точек, костры в лагерях
	for q in [[-67.5, -6.5, 90], [-67.5, 6.0, 90], [-47.5, 27.0, -90], [-36.0, 28.5, 90], [-26.5, -33.5, -90], [-14.0, -32.0, 90], [-8.5, -7.5, 0], [-55.0, 9.0, 0], [-33.0, 0.0, 0], [-40.0, -12.0, 0], [-25.0, 24.0, 0], [-7.0, 18.0, 0]]:
		_pair(q[0], q[1], q[2], func(x, z, a): lamp(x, z, a))
	for q in [[-76.5, -4.5], [-76.5, 4.5], [-42.0, 31.5], [-22.5, -30.5]]:
		_pair(q[0], q[1], 0, func(x, z, _a): campfire(x, z))

	_forest()

	zones = {
		A = [v(-42, 28), 6.0], B = [v(-20, -34), 6.0], C = [v(0, 5.4), 7.0], D = [v(20, 34), 6.0], E = [v(42, -28), 6.0],
	}
	zones.C = [v(0, 0), 7.5]

	for s in [1, -1]:
		for q in [[-36, 25], [-20, -28], [-13, 17], [-40, -43], [-50, -2]]:
			holds.mid.append([v(q[0] * s + 2.5 * s, q[1] * s + 2.5 * s), v(0, 0)])

	places = [
		[r(-86, -18, -62, 18), "База рейдеров"], [r(62, -18, 86, 18), "База спецназа"], [r(-12, -12, 12, 12), "Форт"],
		[r(-58, 14, -26, 46), "Западная деревня"], [r(26, -46, 58, -14), "Восточная деревня"],
		[r(-34, -50, -6, -24), "Северная лесопилка"], [r(6, 24, 34, 50), "Южная лесопилка"],
		[r(-86, -62, 86, -24), "Северный лес"], [r(-86, 24, 86, 62), "Южный лес"], [r(-62, -24, -12, 24), "Западные холмы"], [r(12, -24, 62, 24), "Восточные холмы"],
	]


## Деревья рощами: не на дорогах, не на точках и не вплотную к постройкам.
func _forest() -> void:
	var done := 0
	var tries := 0
	while done < 75 and tries < 1500:
		tries += 1
		var p := Vector2(_rng.randf_range(-84, 84), _rng.randf_range(-60, 60))
		var dense := _noise.get_noise_2d(p.x * 1.4 + 90.0, p.y * 1.4) + absf(p.y) / 110.0
		if dense < 0.28 or _road(p) < 4.0 or p.length() < 17.0:
			continue
		var ok: bool = not (tanks[0] + tanks[1]).any(func(t): return minf(p.distance_to(Vector2(t[0].x, t[0].z)), p.distance_to(-Vector2(t[0].x, t[0].z))) < 7.0)
		for f in FLATS:
			if p.distance_to(Vector2(f[0], f[1])) < 14.5 or p.distance_to(-Vector2(f[0], f[1])) < 14.5:
				ok = false
		for it in solids:
			if it[0].grow(1.6).has_point(p) or it[0].grow(1.6).has_point(-p):
				ok = false
				break
		if ok:
			done += 1
			tree(p.x, p.y, 10.0)
			tree(-p.x, -p.y, 10.0)


func _perimeter() -> void:
	super._perimeter()
	for i in 170:
		var a := _rng.randf() * TAU
		var k := _rng.randf_range(1.06, 1.6)
		var p := Vector2(cos(a) * 92.0, sin(a) * 68.0)
		# Овал вытягиваем до прямоугольника, чтобы лес шёл вдоль всей границы
		p *= minf(92.0 / maxf(absf(p.x), 0.1), 68.0 / maxf(absf(p.y), 0.1)) * k
		model(SUB + ("tree-large.glb" if _rng.randf() > 0.45 else "tree-small.glb"), v(p.x, p.y, -0.2), _rng.randf() * 360.0, _rng.randf_range(9.0, 15.0), false)
