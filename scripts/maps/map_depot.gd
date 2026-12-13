extends MapBase
## Автобаза, по умолчанию ночная. Рейдеры с юга, спецназ с севера. В центре сквозной ангар,
## по бокам стоянки с машинами. Половины зеркальны, поэтому захват точек честный.

func build() -> void:
	bounds = r(-42, -40, 42, 40)
	ground_color = Color("5a5f6c")
	ambient_file = "Sci-Fi Sounds/Audio/spaceEngineLow_001.ogg"
	sky(Color("0b1230"), Color("34477c"), Vector3(-48, -35, 0), Color("a9c0ff"), 0.55, 0.62, 0.003, Color("26345e"), 1.0)
	var steel := Color("566078")
	var warm := Color("ffc98a")

	# --- Ангар: по два входа с севера и юга, по одному с боков
	# ворота разнесены: ни одна пара не стоит напротив другой
	for s in [-1, 1]:
		wall(-12 * s, 9 * s, 4 * s, 9 * s, 4.5, steel)
		wall(8.5 * s, 9 * s, 12 * s, 9 * s, 4.5, steel)
		wall(12 * s, -9 * s, 12 * s, 1.5 * s, 4.5, steel)
		wall(12 * s, 6 * s, 12 * s, 9 * s, 4.5, steel)
	roof(r(-12.6, -9.6, 12.6, 9.6), 4.5, Color("3c4558"), false)
	car("van", -8.6, 5.4, 90)
	car("sedan", 8.6, -5.4, 90)
	crate(0.2, -5.6, 1.3, 12)
	crate(-0.2, 5.6, 1.3, 12)
	barrier(-6.0, -1.6, 90)
	barrier(6.0, 1.6, 90)
	crate(9.8, 6.6, 1.3, 30)
	crate(-9.8, -6.6, 1.3, 30)
	for x in [-7, 7]:
		_bulb(x, 0, warm)

	# --- Мастерские по углам
	fit(IND + "building-g.glb", r(14, 12, 24, 26), 9.0)
	fit(IND + "building-b.glb", r(-24, 12, -14, 26), 9.0)
	fit(IND + "building-k.glb", r(14, -26, 24, -12), 9.0)
	fit(IND + "building-s.glb", r(-24, -26, -14, -12), 9.0)

	# --- Боковые стоянки
	var east := ["sedan", "taxi", "suv", "hatchback-sports", "van", "sedan-sports"]
	var west := ["taxi", "suv-luxury", "sedan", "van", "hatchback-sports", "suv"]
	for side in [1, -1]:
		var list: Array = east if side > 0 else west
		for s in [1, -1]:
			var k := 0 if s > 0 else 3
			car(list[k], 17.5 * side, 6.6 * s, 4)
			car(list[k + 1], 22.0 * side, 8.0 * s, -5)
			car(list[k + 2], 38.6 * side, 6.4 * s, 178)
			container("a" if s > 0 else "c", 30.5 * side, 10.2 * s, 90)
			barrier(23.6 * side, 2.2 * s, 90)
		crate(28.2 * side, -2.6, 1.3, 14)
		crate(31.8 * side, 2.6, 1.3, 14)

	# --- Центральный проезд к базам
	for s in [1, -1]:
		container("b", -4.5 * s, 15.5 * s, 90)
		car("suv", 9.0 * s, 15.0 * s, 82)
		barrier(-4.2, 23.5 * s, 0)
		barrier(4.2, 23.5 * s, 0)
		crate(11.0 * s, 25.0 * s, 1.3, 20)
		crate(-11.0 * s, 24.0 * s, 1.3, 40)

	# --- Южные углы: свалка на пути рейдеров
	for side in [1, -1]:
		container("c", 33.0 * side, 20.0, 0)
		car("truck-flat", 28.2 * side, 17.5, 3)
		car("sedan", 38.2 * side, 27.0, 12)
		crate(28.5 * side, 27.5, 1.35, 25)
		dumpster(18.0 * side, 29.0, 0)

	# --- Точки закладки
	for side in [1, -1]:
		site("A" if side > 0 else "B", r(27, -26, 39, -14) if side > 0 else r(-39, -26, -27, -14))
		crate(31.6 * side, -21.4, 1.3, 10)
		crate(33.0 * side, -21.2, 1.3, 35)
		crate(32.0 * side, -21.3, 1.1, 22, 1.3)
		car("hatchback-sports" if side > 0 else "taxi", 36.4 * side, -17.6, 70)
		container("a" if side > 0 else "b", 33.0 * side, -29.2, 90)
		barrier(28.4 * side, -16.0, 0)
		crate(39.6 * side, -27.4, 1.3, 15)
		dumpster(18.0 * side, -29.0, 0)

	# --- Базы
	vehicle(CAR + "truck.glb", v(-13.0, 36.2), 90, 1.7)
	vehicle(CAR + "garbage-truck.glb", v(13.5, 36.2), -90, 1.65)
	car("police", -12.5, -36.2, 88)
	car("police", 12.5, -36.2, -92)

	# --- Свет
	for p in [[-13.2, 11.0, 0], [13.2, -11.0, 180], [26.0, 12.5, 0], [-26.0, 12.5, 0], [26.0, -12.5, 180], [-26.0, -12.5, 180], [41.0, 0, 90], [-41.0, 0, -90], [5.5, 28.5, 0], [-5.5, -28.5, 180], [40.5, -21, 90], [-40.5, -21, -90], [40.5, 21, 90], [-40.5, 21, -90]]:
		lamp(p[0], p[1], p[2], warm, 3.4)

	sign_text("A", v(12.4, 5.8, 3.2), 90)
	sign_text("B", v(-12.4, 5.8, 3.2), -90)
	sign_text("A", v(9.5, 9.4, 3.2), 0)
	sign_text("B", v(-9.5, 9.4, 3.2), 0)

	# --- Ширмы: базы закрыты, выходы в разные стороны
	for s in [1, -1]:
		wall(-10.2 * s, 26 * s, 6 * s, 26 * s, 4.2, steel)
		wall(-14 * s, 17.5 * s, -10 * s, 17.5 * s, 3.6, steel)
		container("a" if s > 0 else "c", 9.4 * s, 20.8 * s, 90)
		# Проход вдоль стоянки: с юга у забора, с севера у мастерских (на западе наоборот)
		wall(24 * s, 12.5 * s, 28 * s, 12.5 * s, 3.6, steel)
		wall(33 * s, -10.2 * s, 42 * s, -10.2 * s, 3.6, steel)
		wall(12 * s, 9 * s, 12 * s, 10.5 * s, 3.6, steel)
		wall(-3.6 * s, -7 * s, -3.6 * s, 1 * s, 3.0, steel)
		for side in [1, -1]:
			if side * s > 0:
				wall(17 * side, 26 * s, 17 * side, 33 * s, 3.6, steel)
				wall(24 * side, 32 * s, 24 * side, 40 * s, 3.6, steel)
			else:
				wall(17 * side, 35 * s, 17 * side, 40 * s, 3.6, steel)
				wall(24 * side, 26 * s, 24 * side, 34 * s, 3.6, steel)

	spawn_grid(Game.T, v(0, 33), v(2.2, 0), v(0, 1.3), v(0, 0, 1.6))
	spawn_grid(Game.CT, v(0, -33), v(2.2, 0), v(0, -1.3), v(0, 0, 1.6))

	zones = {A = [v(30, -4), 5.0], B = [v(-30, 4), 5.0], C = [v(0, 0), 5.0]}

	for side in [1, -1]:
		var id := "A" if side > 0 else "B"
		routes[id] = [[v(36 * side, 30), v(35 * side, 5), v(35 * side, -11)], [v(13 * side, 10.6), v(19.5 * side, 0), v(26 * side, -10.5)], [v(5 * side, 12), v(4 * side, 0), v(5 * side, -11), v(26 * side, -11)]]
	# К точке A рейдеры выходят вдоль мастерских, к точке B вдоль забора
	holds.A = [[v(38, -24), v(26, -9)], [v(30, -24.5), v(26, -9)], [v(26.5, -28), v(26, -9)], [v(40, -14), v(26, -12.5)], [v(25.8, -19), v(26.5, -5)]]
	holds.B = [[v(-38, -24), v(-39.5, 0)], [v(-30, -24.5), v(-36, -8)], [v(-26.5, -28), v(-35, -12)], [v(-40, -14), v(-35.5, 2)], [v(-25.8, -19), v(-37, -9)]]
	holds.mid = [[v(-6, -12.5), v(-6, 2)], [v(-12.8, -12), v(-13, 8)], [v(0, -20), v(-9, -9)]]

	places = [
		[r(-14, 27, 14, 40), "Спавн рейдеров"], [r(-14, -40, 14, -27), "Спавн спецназа"], [r(-12, -9, 12, 9), "Ангар"],
		[r(24, -40, 42, -12), "Точка A"], [r(-42, -40, -24, -12), "Точка B"], [r(12, -12, 42, 12), "Восточная стоянка"],
		[r(-42, -12, -12, 12), "Западная стоянка"], [r(24, 12, 42, 40), "Восточная свалка"], [r(-42, 12, -24, 40), "Западная свалка"],
		[r(-14, 9, 14, 27), "Южный проезд"], [r(-14, -27, 14, -9), "Северный проезд"], [r(14, -40, 24, -26), "Тыл A"], [r(-24, -40, -14, -26), "Тыл B"],
	]


## Лампа под крышей ангара.
func _bulb(x: float, z: float, color: Color) -> void:
	var mi := box(v(x, z, 4.25), Vector3(2.4, 0.1, 0.4), color, false)
	mi.material_override = glow_mat(color, 3.0)
	var l := OmniLight3D.new()
	l.position = v(x, z, 3.7)
	l.light_color = color
	l.light_energy = 2.6
	l.omni_range = 12.0
	_geo.add_child(l)


func skyline() -> void:
	ring([IND + "building-a.glb", IND + "building-f.glb", IND + "building-l.glb", IND + "chimney-large.glb", IND + "building-m.glb", IND + "water-tower.glb"], 16.0, 12.0, 8.5)
	ring([COM + "building-skyscraper-a.glb", COM + "building-skyscraper-c.glb", COM + "low-detail-building-d.glb"], 30.0, 45.0, 13.0)
