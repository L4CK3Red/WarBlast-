extends MapBase
## Пригород. Спавны в углах, точки по диагонали, в центре парк.

func build() -> void:
	bounds = r(-42, -42, 42, 42)
	ground_color = Color("6fa65a")
	surface = "step_grass"
	ambient_file = ""
	sky(Color("3f8fe0"), Color("cfe9f7"), Vector3(-50, 35, 0), Color("fff6e0"), 1.7, 1.0)
	var deck := Color("b98d62")

	# --- Дома
	row([SUB + "building-type-n.glb", SUB + "building-type-d.glb"], r(-31, -9, -17, 8), 8.5, 1, false)
	row([SUB + "building-type-b.glb", SUB + "building-type-e.glb"], r(-31, 17, -17, 31), 8.0, 1, false)
	fit(SUB + "building-type-t.glb", r(-8, 17, 8, 31), 9.0, 2)
	fit(SUB + "building-type-n.glb", r(-8, -31, 8, -18), 9.0)
	row([SUB + "building-type-f.glb", SUB + "building-type-u.glb"], r(17, -8, 31, 9), 8.5, 3, false)
	box(v(24, 2.2), Vector3(13.0, 2.5, 3.6), Color("4f9a63"))  # живая изгородь в тупике между домами
	fit(SUB + "building-type-g.glb", r(28, -41, 41, -32), 6.0)

	# --- Дороги вокруг кварталов
	for i in range(-28, 29, 8):
		road("road-straight", i, 36.5)
		road("road-straight", i, -36.5)
		road("road-straight", -36.5, i, 90)
		road("road-straight", 36.5, i, 90)
	for p in [[-36.5, 36.5, 90], [36.5, 36.5, 180], [-36.5, -36.5, 0], [36.5, -36.5, -90]]:
		road("road-crossroad", p[0], p[1], p[2])

	# --- Парк
	for i in 8:
		var a := i * TAU / 8.0 + 0.3
		tree(cos(a) * 8.0, sin(a) * 7.5, 8.5)
	platform(r(-2.6, -2.6, 2.6, 2.6), 0.5, deck)
	roof(r(-2.8, -2.8, 2.8, 2.8), 3.4, Color("3fae74"))
	ramp(r(-1.5, 2.6, 1.5, 4.4), 0.5, Vector2(0, -1), deck)
	ramp(r(-1.5, -4.4, 1.5, -2.6), 0.5, Vector2(0, 1), deck)
	planter(-6.5, 0, 90)
	planter(6.5, 0.5, 90)
	planter(4.6, 9.5, 0)
	planter(-4.6, -10, 0)

	# --- Внутренние улочки
	car("sedan", -12.5, 22, 5)
	car("suv", 12.6, -22, 178)
	crate(-12, 2.5, 1.2, 20)
	crate(-13.2, 3.2, 1.2, 60)
	crate(12.2, -2.5, 1.2, 10)
	crate(13.3, -3.4, 1.2, 45)
	dumpster(-29.5, 9.5, 90)
	dumpster(24, -12.6, 90)

	# --- Точка A: задний двор с бассейном
	site("A", r(-32, -30, -20, -19))
	box(v(-26, -24.6), Vector3(5.2, 0.55, 4.0), Color("d7dbe2"))
	box(v(-26, -24.6, 0.55), Vector3(4.4, 0.02, 3.2), Color("35b5e5"), false)
	fence(-31.5, -14.2, 0, 2)
	fence(-21.0, -13.8, 0, 1)
	fence(-16.2, -29, 90, 2)
	crate(-21.4, -20.6, 1.3, 15)
	crate(-21.2, -22.1, 1.3, 40)
	crate(-30.6, -28.4, 1.3, 8)
	crate(-30.8, -20.4, 1.2, 33)
	car("van", -37.5, -20, 3)
	tree(-20, -32, 8)
	tree(-33.4, -32.4, 8)
	planter(-27, -32.2, 0)
	car("hatchback-sports", -27, -39, 92)

	# --- Точка B: стройка у мастерской
	site("B", r(20, 19, 32, 30))
	vehicle(CAR + "tractor-shovel.glb", v(26, 24.6), 60, 1.7)
	container("a", 18.2, 32.0, 90)
	fence(17.6, 14.4, 0, 1)
	fence(27.5, 14.0, 0, 2)
	fence(16.4, 24.4, 90, 2)
	crate(21.4, 28.6, 1.3, 12)
	crate(30.6, 20.4, 1.3, 30)
	crate(30.8, 21.9, 1.3, 5)
	crate(22, 20.6, 1.25, 50)
	barrier(33.5, 24, 0)
	barrier(33.5, 26, 0)
	car("truck", 38.2, 20, 178)
	model(ROAD + "construction-fence.glb", v(28, 32.4), 90, 9.0)
	model(ROAD + "construction-fence.glb", v(24.5, 32.4), 90, 9.0)
	car("taxi", 27, 39, -88)
	tree(32.5, 16.5, 8)

	# --- Внешние улицы: укрытия на длинных линиях
	car("suv-luxury", -38.6, 18, 2)
	car("sedan", -34.2, -1, 182)
	planter(-39, -6, 90)
	barrier(-35, -10, 90)
	car("delivery", -18, 34.8, 88)
	car("sedan", -2, 38.6, 92)
	planter(10, 34.4, 0)
	barrier(14, 38.5, 0)
	car("taxi", 6, -34.6, 90)
	car("sedan-sports", -9, -38.8, 88)
	planter(-15, -35.4, 0)
	car("suv", 34.6, -10, 4)
	car("police", 38.6, 2, 180)
	planter(35.2, 11.5, 90)

	# --- Спавны
	car("truck-flat", -39.5, 39.5, 45)
	car("police", 16.2, -29, 10)
	car("police", 30, -17, 95)
	for p in [[-32, 33, 0], [-12, 33, 0], [13, 33, 0], [33, 33, 90], [33, 12, 90], [33, -12, 90], [-33, 12, -90], [-33, -13, -90], [-12, -33, 180], [12, -33, 180]]:
		lamp(p[0], p[1], p[2])

	sign_text("A", v(-31.2, 12.6, 2.6), 0)
	sign_text("B", v(8.6, 31.4, 2.8), 0)
	sign_text("A", v(-8.3, -18.2, 2.8), -90)
	sign_text("B", v(16.6, 9.3, 2.8), 0)

	# --- Глухие ограды: базы закрыты, длинные улицы изломаны
	var brick := Color("c9b59a")
	var hedge := Color("4f9a63")
	wall(-42, 27, -36, 27, 3.2, brick)
	wall(-37.5, 22, -31, 22, 3.2, brick)
	wall(-27, 35.5, -27, 42, 3.2, brick)
	wall(-22, 31, -22, 37, 3.2, brick)
	wall(8, -14, 16, -14, 3.2, brick)
	wall(8, -31, 8, -37, 3.2, brick)
	wall(13.5, -42, 13.5, -35.5, 3.2, brick)
	wall(19, -11, 31, -11, 3.2, brick)
	wall(36, -13, 42, -13, 3.2, brick)
	wall(31, -8, 37, -8, 3.2, brick)
	fit(SUB + "building-type-g.glb", r(-16, -16, -9.5, -9.5), 5.5)
	fit(SUB + "building-type-g.glb", r(9.5, 9.5, 16, 16), 5.5, 2)
	wall(13, 2.5, 13, 9.5, 3.2, brick)
	wall(-13, -9.5, -13, -2.5, 3.2, brick)
	wall(-5, -18, -5, -13.8, 3.2, brick)
	wall(5, 13.8, 5, 17.5, 3.2, brick)
	wall(-2.4, 0, 2.4, 0, 3.4, brick)
	wall(-21, 8, -21, 13.6, 3.2, brick)
	wall(-27, 11.6, -27, 17, 3.2, brick)
	wall(-36.4, 3, -31, 3, 3.2, brick)
	wall(-42, -4, -36.6, -4, 3.2, brick)
	wall(36.4, 8, 42, 8, 3.2, brick)
	wall(31, 14, 36.6, 14, 3.2, brick)
	wall(3, 31, 3, 36.6, 3.2, brick)
	wall(10, 36.4, 10, 42, 3.2, brick)
	for q in [[-12.6, 4, 9.2, 1.4], [12.6, -1, 9.2, 1.4], [2.5, -12, 9, 1.4], [-2.5, 12, 9, 1.4]]:
		box(v(q[0], q[1]), Vector3(q[2], 2.6, q[3]), hedge)

	fill_lamps()
	spawn_grid(Game.T, v(-36, 35), v(1.6, 1.6), v(0.9, -0.9), v(-10, 10, 1.6))
	spawn_grid(Game.CT, v(22, -22), v(1.7, 1.7), v(-0.9, 0.9), v(0, 0, 1.6))

	zones = {A = [v(-32.5, -16.5), 4.5], B = [v(12.2, 24.5), 4.2], C = [v(-8, 8), 5.0]}

	holds.A = [[v(-22.6, -31), v(-37, -8)], [v(-32, -22), v(-14, -12)], [v(-18.4, -20.8), v(-34, -12)], [v(-29, -30.2), v(-24, -12)], [v(-14, -27), v(-14, 0)]]
	holds.B = [[v(31.8, 28.8), v(12, 36)], [v(31.8, 18.8), v(14, 12)], [v(19.2, 20.4), v(14, 36)], [v(23.2, 29.8), v(24, 12)], [v(36, 27), v(16, 36)]]
	holds.mid = [[v(12.4, -5.4), v(-10, 10)], [v(-3.5, -13.5), v(-6, 0)], [v(13.5, -11.5), v(-6, 8)]]
	routes.A = [[v(-37, 10), v(-36, -12)], [v(-13, 14), v(-8, -9), v(-9, -18), v(-17.8, -18)], [v(-24, 10.6), v(-35, 10), v(-33, -13)]]
	routes.B = [[v(-6, 35.4), v(13, 35)], [v(-12, 13.4), v(7.5, 14), v(9, 18), v(15, 18.5)], [v(-12, 10), v(8, 8), v(8.6, 18)]]

	places = [
		[r(-42, 31, -28, 42), "Спавн рейдеров"], [r(16, -32, 32, -9), "Спавн спецназа"], [r(-34, -33, -16, -14), "Точка A"],
		[r(16, 14, 34, 33), "Точка B"], [r(-9, -16, 9, 16), "Парк"], [r(-42, -33, -31, 31), "Западная улица"],
		[r(-42, -42, 42, -31), "Северная улица"], [r(-28, 31, 42, 42), "Южная улица"], [r(31, -32, 42, 31), "Восточная улица"],
		[r(-17, -31, -8, 31), "Дворы запад"], [r(8, -31, 17, 31), "Дворы восток"], [r(-31, 8, -17, 17), "Проезд A"], [r(17, 8, 31, 14), "Проезд B"],
	]


func skyline() -> void:
	var houses := []
	for c in "abcdefghijkmnorstu":
		houses.append(SUB + "building-type-" + c + ".glb")
	ring(houses, 14.0, 9.0, 8.5, 0.1)
	ring([SUB + "tree-large.glb", SUB + "tree-small.glb"], 6.0, 20.0, 12.0)
	ring([COM + "low-detail-building-a.glb", COM + "low-detail-building-d.glb", COM + "low-detail-building-h.glb"], 45.0, 90.0, 24.0)
