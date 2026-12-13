extends MapBase
## Порт. Три линии: западный ангар → B, центр, восточный причал → A.

func build() -> void:
	bounds = r(-44, -36, 44, 36)
	ground_color = Color("5f6670")
	sky(Color("4f7fae"), Color("d9dfe0"), Vector3(-42, -52, 0), Color("fff0d8"), 1.5, 0.95, 0.004, Color("c8d6dc"))
	var conc := Color("8d95a1")
	var steel := Color("59616f")

	# --- Кварталы
	row([IND + "building-a.glb", IND + "building-t.glb"], r(-33, 10, -8, 27), 10.0)
	row([IND + "building-g.glb", IND + "building-b.glb"], r(8, 11, 32, 27), 10.5)
	fit(IND + "building-k.glb", r(-28, -7, -8, 2), 7.0)
	fit(IND + "building-s.glb", r(10, -6, 30, 3), 7.0)
	fit(IND + "building-d.glb", r(-17, -27, -7, -12), 11.0)
	fit(IND + "building-o.glb", r(7, -27, 16, -12), 8.5)

	# --- Западная линия: ангар, под крышей темно и тесно
	wall(-38.5, 9, -38.5, 23, 4.2, steel)
	roof(r(-44, 9, -33, 23), 4.2, Color("3f4754"), false)
	crate(-35.6, 16, 1.3, 12)
	crate(-35.0, 17.5, 1.1, 40)
	container("c", -41.6, 2.5, 90)
	container("a", -35.2, -2.0, 8)
	crate(-40, -3.4, 1.35, 20)

	# --- Точка B: склад контейнеров
	site("B", r(-36, -24, -25, -14))
	container("b", -38.8, -18, 0)
	container("a", -30.5, -26.6, 90)
	container("a", -30.5, -26.6, 90, 2.6)
	container("c", -22.2, -20.5, 0)
	crate(-29.5, -18.5, 1.3, 8)
	crate(-28.1, -18.2, 1.3, 30)
	crate(-29.3, -18.4, 1.1, 20, 1.3)
	crate(-33.6, -15.4, 1.3, 55)
	dumpster(-42, -27.5, 90)
	model(IND + "detail-tank.glb", v(-41, -33.2), 0, 5.5)
	model(IND + "detail-tank.glb", v(-23.5, -11.0), 0, 4.0)

	# --- Центр
	container("b", -3.2, 19.5, 0)
	container("c", 6.2, 12.0, 0)
	container("a", -3.0, 5.2, 90)
	crate(0.6, 5.0, 1.3, 15)
	container("a", 4.6, -1.4, 0)
	container("b", -5.6, -10.2, 0)
	crate(4.7, -8.2, 1.3, 25)
	crate(4.4, -9.6, 1.2, 70)
	barrier(0, -18, 90)
	barrier(2.0, -18, 90)
	crate(-5.0, -21, 1.3)

	# --- Проходы центр → точки
	crate(-19, 6.6, 1.3, 30)
	dumpster(-25.5, 4.0, 0)
	crate(20, 8.8, 1.3, 10)
	dumpster(26.5, 4.8, 0)

	# --- Восточный причал
	vehicle(CAR + "truck-flat.glb", v(40.6, 22), 4, 1.9)
	container("b", 35.4, 14.5, 0)
	crate(40.8, 10.4, 1.35, 12)
	crate(39.3, 10.2, 1.2, 50)
	container("c", 41.6, 2.6, 0)
	barrier(35, 4.5, 90)
	barrier(37.0, 4.5, 90)

	# --- Точка A: погрузочная платформа
	platform(r(22, -25, 35, -14), 1.2, conc)
	ramp(r(25, -14, 31, -10.5), 1.2, Vector2(0, -1), conc)
	ramp(r(18, -22, 22, -17), 1.2, Vector2(1, 0), conc)
	ramp(r(35, -23, 39, -18), 1.2, Vector2(-1, 0), conc)
	site("A", r(23.5, -24, 33.5, -15), 1.2)
	crate(28.5, -20, 1.3, 10, 1.2)
	crate(29.9, -19.8, 1.3, 35, 1.2)
	crate(28.8, -19.9, 1.1, 22, 2.5)
	crate(24.2, -16, 1.2, 0, 1.2)
	container("a", 40.8, -13.5, 0)
	container("b", 20.5, -10.6, 90)
	container("c", 27, -29.2, 90)
	crate(33.4, -28.2, 1.3, 25)
	model(IND + "detail-tank-large.glb", v(40, -30.5), 0, 4.4)
	crate(17.8, -14.0, 1.3)

	# --- Спавны
	vehicle(CAR + "truck.glb", v(-9.5, 33.0), 90, 1.7)
	vehicle(CAR + "van.glb", v(10, 33.2), -80, 1.6)
	vehicle(CAR + "police.glb", v(-9, -33), 80, 1.55)
	vehicle(CAR + "police.glb", v(9, -33), -95, 1.55)
	container("a", -24, 32.5, 90)
	container("c", 24, 32.0, 90)
	crate(-30, 30.5, 1.3, 20)
	crate(32, 31, 1.3, 20)
	crate(-16, -31.0, 1.3, 10)
	crate(16, -30.5, 1.3, 35)

	for z in [28, 4, -10]:
		road("road-straight", 0, z, 90)
	for p in [[-6.7, 27, 90], [6.8, -11, -90], [-31, 8.8, 0], [33, 8, 90], [-23, -8, 0], [17, -28.5, 0]]:
		lamp(p[0], p[1], p[2], Color("ffe2b8"))

	sign_text("A", v(33.9, 5.6, 3.0), 90)
	sign_text("B", v(-33.8, 1.2, 3.2), 0)
	sign_text("B", v(-7.6, 7.6, 3.0), 90)
	sign_text("A", v(7.7, 7.6, 3.0), -90)

	# --- Ширмы: базы закрыты, выходы разведены по разным сторонам
	var brick := Color("7d8592")
	wall(-8, 23.5, 2.5, 23.5, 4.2, brick)
	wall(-2.0, -23.0, 7, -23.0, 4.2, brick)
	for s in [-1, 1]:
		wall(20 * s, 27, 20 * s, 32, 3.6, brick)
		wall(26 * s, 31, 26 * s, 36, 3.6, brick)
		wall(20 * s, 2, 20 * s, 6.6, 3.6, brick)
		wall(14 * s, 5.6, 14 * s, 11, 3.6, brick)
	wall(-17.5, -36, -17.5, -33.4, 3.6, brick)
	wall(-17.5, -30.4, -17.5, -24, 3.6, brick)
	wall(17.5, -36, 17.5, -30.2, 3.6, brick)
	wall(17.5, -27.2, 17.5, -24, 3.6, brick)
	wall(-2.5, -5.0, 4.8, -5.0, 3.6, brick)
	wall(-12, -33.2, -12, -28.6, 3.6, brick)
	wall(-13, -7, -13, -9.6, 3.6, brick)
	wall(-40, 8.4, -31, 8.4, 4.2, brick)
	wall(32, 8.6, 39.4, 8.6, 3.6, brick)
	wall(30, -6, 36, -6, 3.6, brick)

	fill_lamps()
	spawn_grid(Game.T, v(0, 32), v(2.2, 0), v(0, 1.3), v(0, 0, 1.6))
	spawn_grid(Game.CT, v(0, -32), v(2.2, 0), v(0, -1.3), v(0, 0, 1.6))

	zones = {A = [v(35, 0), 4.5], B = [v(-32, 4), 4.5], C = [v(0, 1.0), 5.0]}

	holds.A = [[v(24.5, -22.5, 1.2), v(34, -4)], [v(32.5, -22.5, 1.2), v(36, -9)], [v(40, -20), v(37, -9)], [v(19.5, -25.0), v(13, -9)], [v(32.5, -27.5), v(37, 0)]]
	holds.B = [[v(-40.8, -14), v(-37, 8)], [v(-27.5, -24), v(-20, -9)], [v(-34.5, -22.5), v(-37, 6)], [v(-20, -25.5), v(-21, -9)], [v(-26.8, -17), v(-36, 4)]]
	holds.mid = [[v(5, -21.5), v(1, -10)], [v(-5, -23.2), v(0, 10)], [v(-5, -28), v(-4, -12)]]
	routes.A = [[v(38, 16), v(38, -6)], [v(17, 6.4), v(30, 6), v(34, -8)], [v(0, 1), v(8.5, -9), v(16, -9)]]
	routes.B = [[v(-36, 25), v(-35.6, 10), v(-38, -8)], [v(-17, 6), v(-31, 6), v(-32, -8)], [v(0, 1), v(-10, -9.5), v(-20, -9.5)]]

	places = [
		[r(-44, 25, 44, 36), "Спавн рейдеров"], [r(-44, 8, -33, 25), "Ангар"], [r(-44, -10, -28, 8), "Выход B"],
		[r(-44, -36, -18, -10), "Точка B"], [r(18, -36, 44, -8), "Точка A"], [r(32, -8, 44, 25), "Причал"],
		[r(-28, 2, -8, 10), "Переход B"], [r(8, 3, 32, 11), "Переход A"], [r(-18, -36, 18, -27), "Спавн спецназа"],
		[r(-28, -12, -6, -7), "Дверь B"], [r(6, -12, 30, -6), "Дверь A"], [r(-8, -27, 8, 25), "Центр"],
	]


func skyline() -> void:
	ring([IND + "building-a.glb", IND + "building-c.glb", IND + "building-f.glb", IND + "building-l.glb", IND + "building-r.glb", IND + "chimney-large.glb", IND + "water-tower.glb", IND + "building-m.glb"], 17.0, 12.0, 8.5)
	ring([IND + "chimney-medium.glb", IND + "windmill.glb", IND + "building-f.glb", COM + "low-detail-building-d.glb"], 34.0, 42.0, 13.0)
