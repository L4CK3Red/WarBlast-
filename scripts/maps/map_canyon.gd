extends MapWide
## Каньон. Пустыня с сухим руслом посередине. Через него пять путей: две насыпи шоссе, пологие спуски
## в центре и по краям. Всё поставлено парами (x, z) и (-x, -z), поэтому стороны равны.

const LEVEL := 5.0                       # высота равнины, дно русла у нуля
const ROAD_Z := 24.0                     # шоссе идут вдоль X на z = ±24
## Красные скалы с отвесными боками: центр, радиус вершины, высота. Каждая повторяется напротив.
const MESAS := [[-48.0, -2.0, 5.5, 17.0], [-30.5, 11.5, 2.6, 16.0], [-57.0, -47.0, 8.0, 19.0], [-30.0, 53.0, 6.5, 18.0], [-64.0, 46.0, 7.0, 17.0], [-7.0, -56.0, 0.0, 0.0]]
## Ровные места: центр, где ровно, где сходит на нет.
const FLATS := [[-74.0, 0.0, 12.0, 20.0], [-43.0, 33.0, 11.0, 17.0], [-28.0, -41.0, 11.0, 17.0]]
const DIRT := [
	[Vector2(-74, 0), Vector2(-66, 14), Vector2(-60, 24)],
	[Vector2(-74, 0), Vector2(-66, -14), Vector2(-58, -24)],
	[Vector2(-38, -24), Vector2(-30, -32), Vector2(-28, -41)],
	[Vector2(-20, 24), Vector2(-19, 8), Vector2(0, 0)],
	[Vector2(-36, -24), Vector2(-32, -8), Vector2(-18, -3), Vector2(0, 0)],
]
const STRATA := [Color("b4552f"), Color("c9703f"), Color("9c4a2b"), Color("d6905c"), Color("ad5a36")]


## Середина русла: оно слегка петляет.
static func _bed(z: float) -> float:
	return 7.0 * sin(z * 0.07)


func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var az := absf(z)
	var h := LEVEL + (_noise.get_noise_2d(x, z) + _noise.get_noise_2d(-x, -z)) * 1.1
	for f in FLATS:
		for s in [1.0, -1.0]:
			h = lerpf(h, LEVEL, 1.0 - smoothstep(f[2], f[3], p.distance_to(Vector2(f[0], f[1]) * s)))
	var lane := 1.0 - smoothstep(5.0, 9.0, absf(az - ROAD_Z))
	h = lerpf(h, LEVEL, lane)
	# Русло: у центра и у краёв карты спуски пологие, в остальных местах обрыв
	var gentle := maxf(1.0 - smoothstep(7.0, 12.0, az), 1.0 - smoothstep(4.0, 8.0, absf(az - 48.0)))
	var wide := lerpf(8.0, 13.0, 1.0 - smoothstep(10.0, 17.0, az))
	var k := clampf((absf(x - _bed(z)) - wide) / lerpf(3.6, 17.0, gentle), 0.0, 1.0)
	k = lerpf(k, smoothstep(0.0, 1.0, k), gentle)
	var fill := 1.0 - smoothstep(5.0, 8.0, absf(az - ROAD_Z))   # насыпь
	h = lerpf(0.2 + _noise.get_noise_2d(x * 2.0, z * 2.0) * 0.2, h, maxf(k, fill))
	for m in MESAS:
		for s in [1.0, -1.0]:
			if m[3] > 0.0:
				var d := p.distance_to(Vector2(m[0], m[1]) * s) + _noise.get_noise_2d(x * 3.0 * s, z * 3.0 * s) * 1.6
				h = lerpf(h, m[3], 1.0 - smoothstep(m[2], m[2] + 3.6, d))
	# За границей уступами поднимаются стены каньона
	var b := bounds
	var out := Vector2(maxf(maxf(b.position.x - x, x - b.end.x), 0.0), maxf(maxf(b.position.y - z, z - b.end.y), 0.0)).length()
	if out > 0.0:
		var t := pow(out / 42.0, 1.1) * 4.0 * (1.0 + _noise.get_noise_2d(x * 0.7, z * 0.7) * 0.9)
		h = lerpf(h, LEVEL, smoothstep(0.0, 8.0, out)) + (floorf(t) + smoothstep(0.55, 1.0, t - floorf(t))) * 8.0
	return h


func _dirt(p: Vector2) -> float:
	var best := INF
	for path in DIRT:
		for i in path.size() - 1:
			for s in [1.0, -1.0]:
				best = minf(best, Geometry2D.get_closest_point_to_segment(p, path[i] * s, path[i + 1] * s).distance_to(p))
	return best


func paint(x: float, z: float, steep: float) -> Color:
	var n := _noise.get_noise_2d(x * 2.3 + 50.0, z * 2.3)
	var h := height(x, z)
	var c := Color("dcae6c").lerp(Color("c98f52"), clampf(n * 1.6 + 0.5, 0.0, 1.0))
	if h < 2.0:
		c = c.lerp(Color("e6cb98"), 0.7)                        # сухое дно светлее
	if bounds.grow(6.0).has_point(Vector2(x, z)):
		var d := _dirt(Vector2(x, z))
		c = c.lerp(Color("b98a58"), (1.0 - smoothstep(1.8, 3.6, d + n)) * 0.9)
		for k in [[-74.0, 0.0, 10.0], [74.0, 0.0, 10.0], [-28.0, -41.0, 9.0], [28.0, 41.0, 9.0], [-43.0, 33.0, 8.0], [43.0, -33.0, 8.0]]:
			c = c.lerp(Color("a98662"), (1.0 - smoothstep(k[2] - 3.0, k[2] + 2.0, Vector2(x - k[0], z - k[1]).length() + n * 3.0)) * 0.8)
	var rock: Color = STRATA[posmod(int(floor((h + n * 1.5) / 1.7)), STRATA.size())]
	if h > 9.0 and steep < 0.1:
		c = Color("c87a48")
	return c.lerp(rock, smoothstep(0.1, 0.2, steep))


## Кактус. Танк валит его так же, как дерево.
func _cactus(x: float, z: float, s: float) -> void:
	var n := Node3D.new()
	n.position = v(x, z, -0.1)
	n.rotation.y = x * 2.3 + z
	_geo.add_child(n)
	var green := mat(Color("4f8f5a"))
	for part in [[Vector3(0, 1.5, 0), 0.27, 3.2, 0.0], [Vector3(0.42, 1.35, 0), 0.16, 0.9, PI / 2], [Vector3(0.78, 1.85, 0), 0.17, 1.3, 0.0], [Vector3(-0.38, 1.8, 0), 0.15, 0.8, PI / 2], [Vector3(-0.68, 2.2, 0), 0.16, 1.05, 0.0]]:
		var mi := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = part[1] * s
		c.height = part[2] * s
		c.radial_segments = 8
		c.rings = 2
		c.material = green
		mi.mesh = c
		mi.position = part[0] * s
		mi.rotation.z = part[3]
		n.add_child(mi)
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 3.0
	_body(shape, Transform3D(Basis(), v(x, z, 1.5)))
	_last_body.set_meta("tree", n)
	solids.append([r(x - 0.5, z - 0.5, x + 0.5, z + 0.5), 1])


## Заправка: навес на столбах, колонки и цистерна.
func _station(x: float, z: float, s: float) -> void:
	var red := Color("c8452f")
	for k: float in [-3.6, 3.6]:
		box(v(x + k, z), Vector3(0.35, 4.2, 0.35), Color("e7e4de"), true, -1)
		for q: float in [-1.4, 1.4]:
			box(v(x + k, z + q), Vector3(0.7, 1.5, 0.95), red)
			box(v(x + k, z + q, 1.5), Vector3(0.8, 0.18, 1.05), Color("f1eee6"), false)
	box(v(x, z, 4.2), Vector3(11.0, 0.5, 7.0), Color("f1eee6"), true, -1)
	box(v(x, z, 4.3), Vector3(11.2, 0.22, 7.2), red, false)
	for k: float in [-3.0, 3.0]:
		_lamp_light(v(x + k, z, 3.6), Color("fff0d0"), 2.4, 9.0)
		var tube := box(v(x + k, z, 4.12), Vector3(2.2, 0.08, 0.35), Color("fff0d0"), false)
		tube.material_override = glow_mat(Color("fff0d0"), 2.0)
		_glows.append(tube)
	sign_text("АЗС", v(x, z - 3.65 * s, 4.45), 0 if s < 0 else 180, Color("ffffff"), 0.009)


func build() -> void:
	bounds = r(-86, -62, 86, 62)
	terrain = true
	rock_color = Color("b0623c")
	ground_color = Color("d8a866")
	surface = "step_grass"
	ambient_file = ""
	sky(Color("3f86cf"), Color("ffe0b4"), Vector3(-44, 40, 0), Color("ffeccb"), 1.85, 1.0, 0.0009, Color("ecd3ae"))
	var stone := Color("c49a6c")
	var steel := Color("7d8799")

	_camp(Color("b5653a"), Color("5f7f9e"), stone)

	# --- Шоссе и насыпи через русло
	for s in [1, -1]:
		for x in range(-84, 85, 8):
			road("road-straight", x, ROAD_Z * s)
		for k in [4.65, -4.65]:
			box(v(_bed(ROAD_Z * s), ROAD_Z * s + k), Vector3(23.0, 0.75, 0.4), Color("cfc9bf"))
	_pair(-30.0, 29.6, 0, func(x, z, a): model(ROAD + "sign-highway-wide.glb", v(x, z), a + 90.0, 10.0, false))
	for q in [[-20, 29.2, 90], [-21, -29.0, 90], [-68, 29.2, 90]]:
		_pair(q[0], q[1], q[2], func(x, z, a): model(ROAD + "road-sign-warning.glb", v(x, z), a, 5.5, false))

	# --- A и E: придорожный посёлок с заправкой
	for s in [1, -1]:
		_station(-43.0 * s, 33.0 * s, s)
		for q in [["building-k", -55.0, 34.5, 7.5, 6.0, 6.5, 1], ["building-a", -31.5, 35.0, 6.5, 6.5, 8.0, 3], ["building-j", -44.5, 44.0, 11.0, 6.0, 7.0, 2], ["building-c", -51.0, 16.0, 7.5, 6.5, 6.5, 0], ["building-h", -39.5, 14.0, 7.0, 5.5, 5.5, 0]]:
			fit((COM if q[0] != "building-h" else IND) + q[0] + ".glb", Rect2((q[1] * s) - q[3] / 2.0, (q[2] * s) - q[4] / 2.0, q[3], q[4]), q[5], q[6] + (2 if s < 0 else 0))
	_pair(-49.6, 38.6, 0, func(x, z, a): model(IND + "detail-tank.glb", v(x, z), a, 4.0))
	_pair(-45.2, 27.6, 92, func(x, z, a): car("sedan-sports", x, z, a))
	_pair(-38.0, 39.0, 30, func(x, z, a): car("suv", x, z, a))
	_pair(-36.2, 30.6, 20, func(x, z, a): crate(x, z, 1.3, a))
	_pair(-49.8, 30.8, 0, func(x, z, _a): barrier(x, z, 90))
	_pair(-35.8, 33.6, 0, func(x, z, _a): barrier(x, z, 90))

	# --- B и D: нефтебаза
	for s in [1, -1]:
		for q in [["detail-tank-large", -38.0, -45.0, 7.0, 7.0, 5.0, 0], ["detail-tank-large", -35.5, -53.5, 7.0, 7.0, 5.0, 0], ["building-c", -19.0, -50.0, 9.0, 8.5, 6.5, 2], ["building-p", -16.5, -38.5, 6.0, 8.0, 4.6, 1]]:
			fit(IND + q[0] + ".glb", Rect2((q[1] * s) - q[3] / 2.0, (q[2] * s) - q[4] / 2.0, q[3], q[4]), q[5], q[6] + (2 if s < 0 else 0))
		fit(IND + "chimney-medium.glb", Rect2(-27.0 * s - 1.2, -54.0 * s - 1.2, 2.4, 2.4), 13.0)
	_pair(-28.0, -48.6, 88, func(x, z, a): container("a", x, z, a))
	_pair(-36.6, -36.5, 30, func(x, z, a): container("c", x, z, a))
	_pair(-21.6, -33.4, 70, func(x, z, a): vehicle(CAR + "truck-flat.glb", v(x, z), a, 1.7))
	_pair(-31.6, -39.4, 10, func(x, z, a): crate(x, z, 1.3, a))
	_pair(-24.2, -42.8, 35, func(x, z, a): crate(x, z, 1.3, a))
	_pair(-25.2, -38.2, 0, func(x, z, _a): barrier(x, z, 90))
	_pair(-30.6, -45.0, 0, func(x, z, _a): barrier(x, z, 0))

	# --- C: буровая на дне русла
	box(v(0, 0), Vector3(4.4, 1.0, 4.4), steel.darkened(0.35), true, 0)
	box(v(0, 0, 1.0), Vector3(3.4, 6.4, 3.4), steel, true, -1)
	for x: float in [-1.7, 1.7]:
		for z: float in [-1.7, 1.7]:
			var leg := box(v(x * 0.62, z * 0.62, 1.0), Vector3(0.28, 13.0, 0.28), Color("d58a2e"), false)
			leg.rotation = Vector3(-0.085 * signf(z), 0, 0.085 * signf(x))
	for i in 5:
		var w := 3.0 - i * 0.45
		box(v(0, 0, 7.6 + i * 1.5), Vector3(w, 0.16, w), Color("d58a2e").darkened(0.15), false)
	_glow(DayLight.bulb(0.22, Color("ff4a3a")), v(0, 0, 14.5))
	_pair(-9.5, -8.5, 0, func(x, z, _a): box(v(x, z), Vector3(1.3, 1.0, 4.6), steel.darkened(0.2)))
	_pair(6.4, 5.2, 40, func(x, z, a): crate(x, z, 1.3, a))
	_pair(-7.4, -2.6, 0, func(x, z, _a): barrier(x, z, 90))
	_pair(1.8, -8.6, 15, func(x, z, a): crate(x, z, 1.3, a))
	_pair(-11.4, 9.4, 64, func(x, z, a): container("b", x, z, a))
	_pair(4.5, -12.6, 100, func(x, z, a): vehicle(CAR + "tractor-shovel.glb", v(x, z), a, 1.6))

	# --- Солнечная станция между базой и руслом
	for i in 2:
		for k in 2:
			_pair(-41.0 + i * 5.6, -13.0 + k * 5.0, 0, func(x, z, a): model(IND + "solar-panel-landscape-group.glb", v(x, z), a, 3.2))

	# --- Вдоль дорог: брошенные машины, скалы, башни. Насыпи через русло не загораживать: там ездят танки
	for q in [["van", -72, 26.2, 80], ["taxi", -22, 21.6, 100], ["suv-luxury", -50, -27.0, 84], ["race", -60, -22.0, 70], ["delivery", -33, -26.0, 96], ["hatchback-sports", -43, -21.6, 98]]:
		_pair(q[1], q[2], q[3], func(x, z, a): car(q[0], x, z, a))
	# Контейнеры поперёк шоссе закрывают сквозной обзор от базы до базы
	for q in [[-12.0, 21.6], [25.0, 26.4], [-58.0, -14.4]]:
		_pair(q[0], q[1], 0, func(x, z, a): container("a", x, z, a))
		_pair(q[0], q[1], 0, func(x, z, a): container("c", x, z, a, 2.55))
	_pair(-5.0, -47.0, 50, func(x, z, a): vehicle(CAR + "truck.glb", v(x, z), a, 1.7))
	for q in [[-61, -10, 1.9], [-57, 10, 1.7], [-66, -34, 2.2], [-44, -33, 1.9], [-71, 36, 2.3], [-18, 34, 1.7], [-15, 44, 2.0], [-25, 7, 1.6], [-19, -10, 1.7], [-48, 55, 2.2], [-72, -50, 2.4], [-44, -54, 2.0], [-8, 36, 1.5], [1, 46, 1.7], [4, 55, 1.6], [-2, 15.5, 1.5], [-80, 28, 2.0], [-56, -33, 1.6]]:
		_pair(q[0], q[1], 0, func(x, z, _a): _rock(x, z, q[2]))
	_pair(-62.0, 33.0, 0, func(x, z, a): model(IND + "water-tower.glb", v(x, z), a, 5.0))
	for q in [[-57.0, -47.0], [-30.0, 53.0], [-64.0, 46.0]]:
		_pair(q[0], q[1], 60, func(x, z, a): model(IND + "windmill.glb", v(x, z, -0.3), a, 7.5, false))

	# --- Свет
	for q in [[-67.5, -6.5, 90], [-67.5, 6.0, 90], [-60.0, 18.6, 180], [-27.0, 18.6, 180], [-58.0, -18.6, 0], [-26.0, -29.4, 180], [-23.0, -45.5, 90], [-33.5, -41.5, -90], [-10.5, 6.8, 90], [-11.0, 18.4, 180], [-38.5, 47.0, 90]]:
		_pair(q[0], q[1], q[2], func(x, z, a): lamp(x, z, a))
	for q in [[-76.5, -4.5], [-76.5, 4.5], [-7.0, -10.5]]:
		_pair(q[0], q[1], 0, func(x, z, _a): campfire(x, z))

	_scatter()

	zones = {
		A = [v(-43, 33), 6.0], B = [v(-28, -41), 6.0], C = [v(0, 0), 7.5], D = [v(28, 41), 6.0], E = [v(43, -33), 6.0],
	}

	for s in [1, -1]:
		for q in [[-36, 28], [-24, -35], [-12, 13], [-40, -30], [-56, 12]]:
			holds.mid.append([v(q[0] * s, q[1] * s), v(0, 0)])

	places = [
		[r(-86, -18, -62, 18), "База рейдеров"], [r(62, -18, 86, 18), "База спецназа"], [r(-13, -16, 13, 16), "Буровая"],
		[r(-60, 10, -26, 50), "Западный посёлок"], [r(26, -50, 60, -10), "Восточный посёлок"],
		[r(-42, -62, -12, -29), "Северная нефтебаза"], [r(12, 29, 42, 62), "Южная нефтебаза"],
		[r(-86, -29, 86, -19), "Северное шоссе"], [r(-86, 19, 86, 29), "Южное шоссе"], [r(-16, -62, 16, 62), "Русло"],
		[r(-86, -62, 0, 62), "Западная пустыня"], [r(0, -62, 86, 62), "Восточная пустыня"],
	]


func _scatter() -> void:
	var done := 0
	var tries := 0
	while done < 46 and tries < 1500:
		tries += 1
		var p := Vector2(_rng.randf_range(-84, 84), _rng.randf_range(-60, 60))
		if absf(absf(p.y) - ROAD_Z) < 6.5 or _dirt(p) < 4.0 or p.length() < 17.0:
			continue
		# Не на обрыве и не на вершинах скал
		var h := height(p.x, p.y)
		if h > 7.5 or absf(height(p.x + 1.5, p.y) - h) + absf(height(p.x, p.y + 1.5) - h) > 0.9:
			continue
		var ok: bool = not (tanks[0] + tanks[1]).any(func(t): return minf(p.distance_to(Vector2(t[0].x, t[0].z)), p.distance_to(-Vector2(t[0].x, t[0].z))) < 7.0)
		for f in FLATS:
			if p.distance_to(Vector2(f[0], f[1])) < 12.0 or p.distance_to(-Vector2(f[0], f[1])) < 12.0:
				ok = false
		for it in solids:
			if it[0].grow(1.6).has_point(p) or it[0].grow(1.6).has_point(-p):
				ok = false
				break
		if ok:
			done += 1
			var s := _rng.randf_range(0.8, 1.35)
			_cactus(p.x, p.y, s)
			_cactus(-p.x, -p.y, s)
