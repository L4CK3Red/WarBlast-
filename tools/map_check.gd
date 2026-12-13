extends SceneTree
## Измеряет баланс карт без боёв: прострелы между базами, первую встречу, пути до точек.
## Запуск: godot --headless --path . --script tools/map_check.gd -- [карта] [--png папка]

const STEP := 2.5
const EYE := 1.5
const SPEED := 5.9
const EXIT := 22.0   # «выход с базы»: всё, что ближе этого пути

var out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := []
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		if args[i] == "--png":
			i += 1
			out = args[i]
		else:
			only.append(args[i])
		i += 1
	for m in root.get_node("Game").MAPS:
		if only.is_empty() or m.id in only:
			await _check(m)
	quit()


func _check(info: Dictionary) -> void:
	var map = load(info.script).new()
	root.add_child(map)
	map.setup(true)
	for k in 5:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	var nav: RID = map.get_world_3d().navigation_map
	var base := [map.spawns[0][2], map.spawns[1][2]]
	var cells := []
	var b: Rect2 = map.bounds
	var x := b.position.x + 1.0
	var step := STEP * (2.0 if map.terrain else 1.0)
	while x < b.end.x:
		var z := b.position.y + 1.0
		while z < b.end.y:
			var p := NavigationServer3D.map_get_closest_point(nav, Vector3(x, map.height(x, z), z))
			if Vector2(p.x - x, p.z - z).length() < 0.3 and p.y < map.height(x, z) + 1.8:
				var d0 := _path(nav, base[0], p)
				var d1 := _path(nav, base[1], p)
				if d0 >= 0.0 and d1 >= 0.0:
					cells.append([p, d0, d1])
			z += step
		x += step

	print("\n== %s" % info.name)
	var bad := []
	var named := {}
	for k in map.zones: named["захват " + k] = map.zones[k][0]
	for k in map.sites: named["точка " + k] = map.sites[k].center
	for t in 2:
		for k in map.spawns[t].size(): named["!спавн %d.%d" % [t, k]] = map.spawns[t][k]
	for k in map.holds:
		for j in map.holds[k].size(): named["!позиция %s%d" % [k, j]] = map.holds[k][j][0]
	for k in map.routes:
		for j in map.routes[k].size():
			for n in map.routes[k][j].size(): named["!маршрут %s%d.%d" % [k, j, n]] = map.routes[k][j][n]
	for k in named:
		var slack := 0.6 if k.begins_with("!") else 3.5  # в центре точки может стоять укрытие
		var d0 := _path(nav, base[0], named[k], slack)
		var d1 := _path(nav, base[1], named[k], slack)
		if d0 < 0.0 or d1 < 0.0:
			bad.append("%s %s" % [k, named[k]])
		elif not k.begins_with("!"):
			print("  %s: рейдеры %d м, спецназ %d м" % [k, d0, d1])
	print("  недоступно: ", bad if bad else "нет")

	for k in map.holds:
		for h in map.holds[k]:
			var eye: Vector3 = h[0] + Vector3(0, EYE, 0)
			var to: Vector3 = h[1] + Vector3(0, EYE, 0)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to, 1))
			if hit and eye.distance_to(hit.position) < 9.0:
				print("  позиция %s %s смотрит в стену через %d м" % [k, _s(h[0]), eye.distance_to(hit.position)])

	var spawn_pairs := 0
	for a in map.spawns[0]:
		for c in map.spawns[1]:
			if _clear(space, a, c): spawn_pairs += 1
	print("  спавн видит спавн: %d из 100" % spawn_pairs)
	# сколько врагу бежать, чтобы увидеть наш спавн
	for t in 2:
		var best := INF
		var from := Vector3.ZERO
		for c in cells:
			var d: float = c[2 - t]
			if d >= best: continue
			for s in map.spawns[t]:
				if _clear(space, c[0], s):
					best = d
					from = c[0]
					break
		print("  спавн %s виден врагу после %d м пути, из %s" % [["рейдеров", "спецназа"][t], best, _s(from)])

	var exits := []
	var longest := []
	var first := [INF, Vector3.ZERO, Vector3.ZERO]
	for i in cells.size():
		for j in range(i + 1, cells.size()):
			var p: Vector3 = cells[i][0]
			var q: Vector3 = cells[j][0]
			var far := p.distance_to(q)
			var m1 := maxf(cells[i][1], cells[j][2])
			var m2 := maxf(cells[j][1], cells[i][2])
			if far < 45.0 and minf(m1, m2) > EXIT and minf(m1, m2) >= first[0]: continue
			if not _clear(space, p, q): continue
			if minf(m1, m2) < first[0]:
				first = [minf(m1, m2), p if m1 < m2 else q, q if m1 < m2 else p]
			if minf(m1, m2) <= EXIT: exits.append([far, p, q])
			if far >= 45.0: longest.append([far, p, q])
	print("  выход видит выход: %d пар" % exits.size())
	print("  первая встреча: %.1f с, рейдер %s, спецназ %s, между ними %d м" % [first[0] / SPEED, _s(first[1]), _s(first[2]), first[1].distance_to(first[2])])
	longest.sort_custom(func(a, c): return a[0] > c[0])
	print("  прострелов от 45 м: %.1f на клетку" % (longest.size() * 2.0 / cells.size()))
	var shown := []
	for l in longest:
		if shown.size() >= 8: break
		var dup := false
		for s in shown:
			if (s[1].distance_to(l[1]) < 9 and s[2].distance_to(l[2]) < 9) or (s[1].distance_to(l[2]) < 9 and s[2].distance_to(l[1]) < 9): dup = true
		if not dup:
			shown.append(l)
			print("    %d м: %s - %s" % [l[0], _s(l[1]), _s(l[2])])
	exits.sort_custom(func(a, c): return a[0] < c[0])
	for n in mini(3, exits.size()):
		var e: Array = exits[n * (exits.size() - 1) / 2]
		print("    выходы: %s - %s" % [_s(e[1]), _s(e[2])])
	if out != "": _draw(map, space, info.id, shown, first)
	map.free()
	await physics_frame


## Схема сверху: стены, низкие укрытия, спавны, точки; жёлтое — длинные прострелы, красное — первая встреча.
func _draw(map, space: PhysicsDirectSpaceState3D, id: String, lines: Array, first: Array) -> void:
	var k := 10.0
	var b: Rect2 = map.bounds
	var img := Image.create(int(b.size.x * k), int(b.size.y * k), false, Image.FORMAT_RGB8)
	img.fill(Color("d8dce4"))
	for x in int(b.size.x * 2):
		for z in int(b.size.y * 2):
			var p := Vector3(b.position.x + x * 0.5 + 0.25, 30.0, b.position.y + z * 0.5 + 0.25)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p * Vector3(1, 0, 1), 1))
			if hit:
				hit.position.y -= map.height(p.x, p.z)
			if hit and hit.position.y > 0.4:
				img.fill_rect(Rect2i(x * 5, z * 5, 5, 5), Color("3a4152") if hit.position.y > EYE else Color("9aa3b5"))
	var dot := func(p: Vector3, c: Color, s: int) -> void:
		img.fill_rect(Rect2i(int((p.x - b.position.x) * k) - s / 2, int((p.z - b.position.y) * k) - s / 2, s, s), c)
	var line := func(p: Vector3, e: Vector3, c: Color) -> void:
		for n in 600: dot.call(p.lerp(e, n / 600.0), c, 3)
	for m in map.sites.values():
		var rc: Rect2 = m.rect
		for c in [[rc.position, Vector2(rc.end.x, rc.position.y)], [rc.position, Vector2(rc.position.x, rc.end.y)], [rc.end, Vector2(rc.end.x, rc.position.y)], [rc.end, Vector2(rc.position.x, rc.end.y)]]:
			line.call(Vector3(c[0].x, 0, c[0].y), Vector3(c[1].x, 0, c[1].y), Color.ORANGE_RED)
	for m in map.zones.values(): dot.call(m[0], Color.MEDIUM_SEA_GREEN, 26)
	for l in lines: line.call(l[1], l[2], Color.GOLD)
	line.call(first[1], first[2], Color.RED)
	for s in map.spawns[0]: dot.call(s, Color.DARK_ORANGE, 8)
	for s in map.spawns[1]: dot.call(s, Color.ROYAL_BLUE, 8)
	img.save_png(out.path_join(id + ".png"))


func _path(nav: RID, a: Vector3, b: Vector3, slack := 0.6) -> float:
	var p := NavigationServer3D.map_get_path(nav, a, b, true)
	if p.is_empty() or Vector2(p[-1].x - b.x, p[-1].z - b.z).length() > slack or absf(p[-1].y - b.y) > 0.9:
		return -1.0
	var l := 0.0
	for i in p.size() - 1: l += p[i].distance_to(p[i + 1])
	return l


func _clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var up := Vector3(0, EYE, 0)
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a + up, b + up, 1)).is_empty()


func _s(p: Vector3) -> String:
	return "(%d, %d)" % [roundi(p.x), roundi(p.z)]
