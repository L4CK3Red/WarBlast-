extends MapBase
## Центр. Рейдеры с запада, спецназ с востока. A — сквер на севере, B — парковка на юге.

func build() -> void:
	bounds = r(-48, -36, 48, 36)
	ground_color = Color("75757f")
	ambient_file = "Sci-Fi Sounds/Audio/spaceEngineLow_001.ogg"
	sky(Color("5c74b8"), Color("ffc9a3"), Vector3(-30, 118, 0), Color("ffd0a0"), 2.0, 1.35, 0.0022, Color("e8b9a8"), 0.5)
	var stone := Color("9a93a0")

	# --- Северные кварталы
	row([COM + "building-g.glb", COM + "building-f.glb"], r(-38, -22, -25, -6), 18.0)
	fit(COM + "building-i.glb", r(-19, -22, -8, -6), 17.0)
	fit(COM + "building-l.glb", r(0, -20, 13, -6), 20.0)
	fit(COM + "building-h.glb", r(20, -15, 34, -6), 13.0)
	# --- Южные кварталы
	row([COM + "building-a.glb", COM + "building-c.glb"], r(-38, 6, -23, 23), 14.0)
	fit(COM + "building-m.glb", r(-16, 6, -3, 23), 24.0)
	fit(COM + "building-d.glb", r(4, 6, 16, 17), 13.0)
	fit(COM + "building-e.glb", r(22, 6, 35, 15), 9.0)

	# --- Дороги
	for x in range(-36, 41, 8):
		road("road-straight", x, 0)
	for x in range(-36, 41, 8):
		road("road-straight", x, -29)
		road("road-straight", x, 29)
	for z in [-21, -13, 13, 21]:
		road("road-straight", -43, z, 90)
		road("road-straight", 41, z, 90)
	road("road-crossroad", -43, 0)
	road("road-crossing", -5, 0)
	road("road-crossing", 17, 0)

	# --- Главная улица
	car("taxi", -30, -2.6, 90)
	vehicle(CAR + "delivery.glb", v(-11.5, -2.4), 96, 1.7)
	car("suv", -2, 2.8, -84)
	car("sedan-sports", 15.5, -3.4, 88)
	planter(13, 3.4, 0)
	vehicle(CAR + "ambulance.glb", v(37.5, 3.2), -97, 1.6)
	barrier(31, -2.6, 0)
	planter(-16, 4.2, 0)

	# --- Северная улица и переулки
	car("hatchback-sports", -33, -31, 92)
	vehicle(CAR + "garbage-truck.glb", v(-12.5, -25), 78, 1.65)
	planter(-9, -33.0, 0)
	car("van", -5, -33.5, 92)
	dumpster(-23.8, -15, 180)
	crate(-20.2, -10, 1.2, 15)
	dumpster(-6.2, -13, 0)
	crate(-1.2, -17, 1.2, 40)
	crate(14.4, -10, 1.2, 22)
	dumpster(18.2, -8.6, 180)

	# --- Точка A: сквер
	platform(r(16.5, -29, 27.5, -20), 0.6, stone)
	for s in [[r(19.5, -20, 24.5, -17.6), Vector2(0, -1)], [r(14.1, -27, 16.5, -22), Vector2(1, 0)], [r(27.5, -27, 29.9, -22), Vector2(-1, 0)]]:
		ramp(s[0], 0.6, s[1], stone)
	site("A", r(17.1, -28.4, 26.9, -20.6), 0.6)
	model(SUB + "planter.glb", v(22, -24.5, 0.6), 0, Vector3(9, 8, 9))
	crate(18.5, -27, 1.2, 10, 0.6)
	crate(25.9, -21.8, 1.2, 30, 0.6)
	planter(32, -25, 90)
	planter(36, -19, 90)
	planter(20, -33.6, 0)
	car("suv-luxury", 13.5, -32, 86)
	tree(16.4, -33.5, 7.5)
	tree(29, -33.5, 7.5)
	tree(34.4, -33.0, 7.5)
	barrier(15, -18.0, 90)

	# --- Южная улица и переулки
	car("sedan", -30, 31, -92)
	vehicle(CAR + "delivery-flat.glb", v(-14, 27.5), -76, 1.65)
	planter(-4, 32.8, 0)
	car("taxi", 5, 25, 80)
	dumpster(-21.4, 14, 0)
	crate(-17.4, 9.5, 1.2, 12)
	dumpster(2.4, 12, 180)
	crate(-1.6, 18.5, 1.2, 33)
	crate(17.5, 10, 1.2, 10)
	dumpster(17.4, 14, 180)

	# --- Точка B: парковка
	site("B", r(14.5, 21, 26.5, 31))
	vehicle(CAR + "firetruck.glb", v(20.5, 26), 90, 1.75)
	car("sedan", 16.0, 33.4, 90)
	car("van", 30, 20.4, 12)
	crate(16.1, 22, 1.3, 16)
	crate(25.3, 30, 1.3, 40)
	crate(24.0, 30.2, 1.2, 5)
	dumpster(36, 24, 90)
	barrier(19, 18.4, 90)
	planter(33, 33, 0)

	# --- Спавны и восточная сторона
	vehicle(CAR + "truck.glb", v(-45.5, 8.5), 4, 1.7)
	car("suv", -45.5, -9, 176)
	car("police", 45, 8, 4)
	car("police", 45.2, -8, 182)
	barrier(39, -14, 90)
	barrier(41.2, -14, 90)
	barrier(40, 16, 90)
	barrier(42.2, 16, 90)
	car("sedan", -44.5, -24, 12)
	car("hatchback-sports", -44.8, 24, 170)

	for p in [[-21, -5.4, 180], [-7, 5.4, 0], [7, -5.4, 180], [19, 5.4, 0], [-28, -23, 0], [-1, -22.6, 0], [17.5, -34.6, 180], [33.4, -29, 90], [-27, 24, 180], [-1.6, 24.4, 180], [17, 19.6, 180], [34.5, 30, 90], [37.6, -5.5, 0], [-39.4, 5.4, 180]]:
		lamp(p[0], p[1], p[2], Color("ffdcae"))
	model(ROAD + "traffic-light.glb", v(-38.6, -5.2), 90, 8.0, false)
	model(ROAD + "traffic-light.glb", v(13.4, -5.2), 90, 8.0, false)
	model(COM + "detail-parasol-a.glb", v(-5.5, -9), 0, 6.5)
	model(COM + "detail-parasol-b.glb", v(-2.2, -11.5), 40, 6.5)

	sign_text("A", v(13.1, -6.6, 3.0), 90)
	sign_text("B", v(16.2, 6.8, 3.0), 90)
	sign_text("A", v(-38.2, -21, 3.6), -90)
	sign_text("B", v(-38.2, 21, 3.6), -90)

	# --- Застройка поперёк улиц: базы закрыты, выходы разведены
	fit(COM + "building-b.glb", r(-33, -6.5, -24, 1.2), 11.0)
	fit(COM + "building-b.glb", r(25, -1.2, 34, 6.5), 11.0, 2)
	fit(COM + "building-j.glb", r(6, -2.6, 12.5, 2.6), 9.0)
	fit(COM + "building-k.glb", r(-27, -31, -17, -21.5), 11.0)
	fit(COM + "building-k.glb", r(1, -36, 9, -28), 10.0, 2)
	fit(COM + "building-n.glb", r(-27, 22.5, -17, 31), 11.0)
	fit(COM + "building-n.glb", r(3, 28, 11, 36), 10.0, 2)
	wall(-4, -21, 0, -21, 3.6, stone)
	wall(0, 21, 4, 21, 3.6, stone)
	wall(16.6, -14, 20, -14, 3.6, stone)
	wall(16, 12, 19, 12, 3.6, stone)
	wall(-20, 0.2, -20, 6, 3.6, stone)
	wall(21, -6, 21, -0.2, 3.6, stone)
	for s in [-1, 1]:
		wall(-30, 22 * s, -30, 25.5 * s, 3.6, stone)
		wall(-48, 13 * s, -42.6, 13 * s, 3.6, stone)
		wall(-43.6, 19 * s, -38, 19 * s, 3.6, stone)
		wall(42.6, 13 * s, 48, 13 * s, 3.6, stone)
		wall(-34, 36 * s, -34, 32.4 * s, 3.6, stone)
		wall(13, 27 * s, 13, 21.2 * s, 3.6, stone)
		wall(35, 17.5 * s, 43.5, 17.5 * s, 3.6, stone)

	spawn_grid(Game.T, v(-42.5, 0), v(0, 2.2), v(1.3, 0), v(0, 0, 1.6))
	spawn_grid(Game.CT, v(44, 0), v(0, 2.2), v(-1.3, 0), v(0, 0, 1.6))

	zones = {A = [v(-4.5, -28), 5.0], B = [v(-5.5, 28.5), 5.0], C = [v(0.8, 0), 5.0]}

	holds.A = [[v(32.2, -30.0), v(10, -27)], [v(24, -27, 0.6), v(10.5, -24)], [v(26, -23.4, 0.6), v(16.8, -8)], [v(36.2, -22), v(14, -24)], [v(35, -16), v(17, -20)]]
	holds.B = [[v(30.4, 32.6), v(6, 29)], [v(24, 22.4), v(19, 10)], [v(33.4, 22.5), v(8, 27)], [v(32.5, 29), v(6, 26)], [v(34, 17.0), v(17, 17)]]
	holds.mid = [[v(34, -3.8), v(0, 0)], [v(19, 2), v(2, 4.2)], [v(24, -3.5), v(19, 3)]]
	routes.A = [[v(-20, -33.4), v(-8, -31.5), v(0, -25.5)], [v(-22, -2), v(-5, -8), v(-6, -22)], [v(0, -3), v(16.6, -5), v(15, -14)]]
	routes.B = [[v(-20, 33.4), v(-8, 31.5), v(0, 26)], [v(-19, 1), v(-19.4, 20), v(-4, 26)], [v(1, 1), v(19, 5), v(20.4, 12), v(21, 18)]]

	places = [
		[r(-48, -12, -38, 12), "Спавн рейдеров"], [r(36, -12, 48, 12), "Спавн спецназа"],
		[r(12, -36, 38, -15), "Точка A"], [r(12, 17, 38, 36), "Точка B"], [r(-48, -36, 12, -22), "Северная улица"],
		[r(-48, 23, 12, 36), "Южная улица"], [r(-8, -22, 0, -6), "Кафе"], [r(13, -15, 20, -6), "Переулок A"],
		[r(16, 6, 22, 17), "Переулок B"], [r(-25, -22, -19, -6), "Север. переулок"], [r(-23, 6, -16, 23), "Южный переулок"],
		[r(-3, 6, 4, 23), "Арка"], [r(38, -36, 48, -12), "Тыл A"], [r(38, 12, 48, 36), "Тыл B"],
		[r(-48, -22, -38, -12), "Запад"], [r(-48, 12, -38, 23), "Запад"], [r(-38, -6, 36, 6), "Главная улица"],
	]


func skyline() -> void:
	ring([COM + "building-skyscraper-a.glb", COM + "building-skyscraper-b.glb", COM + "building-skyscraper-c.glb", COM + "building-n.glb", COM + "building-j.glb", COM + "building-l.glb", COM + "building-k.glb"], 15.0, 10.0, 9.0)
	ring([COM + "low-detail-building-a.glb", COM + "low-detail-building-c.glb", COM + "low-detail-building-h.glb", COM + "low-detail-building-m.glb", COM + "low-detail-building-wide-a.glb"], 22.0, 45.0, 26.0)
