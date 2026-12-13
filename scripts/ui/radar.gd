class_name Radar
extends Control
## Схема карты сверху: миникарта в бою и превью на карточках меню.

var map: MapBase
var game: Match
var follow := true
var reach := 30.0                        # радиус обзора радара в метрах


func _process(_d: float) -> void:
	if follow:
		queue_redraw()


func _draw() -> void:
	if map == null:
		return
	if follow:
		_draw_live()
	else:
		var s := minf(size.x / (map.bounds.size.x + 2), size.y / (map.bounds.size.y + 2))
		var xf := Transform2D(0, Vector2(s, s), 0, size / 2 - map.bounds.get_center() * s)
		_map(xf, s)


func _map(xf: Transform2D, s: float) -> void:
	draw_set_transform_matrix(xf)
	if map.relief:
		draw_texture_rect(map.relief, map.bounds, false)
	else:
		draw_rect(map.bounds, Color("3a4152"))
	draw_rect(map.bounds, Color("8f97ab"), false, 1.2)
	var zones: Zones = game.zones if game else null
	var spots := zones != null or map.sites.is_empty()  # показывать места захвата, а не закладки
	if zones:
		for z in zones.list:
			draw_circle(Vector2(z.center.x, z.center.z), z.radius, Color(zones.color_of(z.owner), 0.5))
	elif spots:
		for k in map.zones:
			draw_circle(Vector2(map.zones[k][0].x, map.zones[k][0].z), map.zones[k][1], Color(1, 0.36, 0.23, 0.4))
	else:
		for k in sites_order():
			draw_rect(map.sites[k].rect, Color(1, 0.36, 0.23, 0.35))
	for it in map.solids:
		if it[1] == 1:
			draw_rect(it[0], Color("69728a"))
	for it in map.solids:
		if it[1] == 0:
			draw_rect(it[0], Color("aab1c4"))
		elif it[1] == 2:
			draw_rect(it[0], Color(0.55, 0.6, 0.7, 0.35))
	var f := UiKit.num()
	for k in sites_order():
		var c: Vector3 = map.zones[k][0] if spots else map.sites[k].center
		var fs := int(maxf(15.0, 5.5 * s))
		draw_set_transform_matrix(Transform2D(0, xf * Vector2(c.x, c.z)))
		draw_string(f, Vector2(-fs * 0.32, fs * 0.36), k, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE if zones else Color("ffd7cc"))
	draw_set_transform_matrix(Transform2D())


func sites_order() -> Array:
	return map.zones.keys() if game and game.zones or map.sites.is_empty() else map.sites.keys()


func _draw_live() -> void:
	var who: Actor = game.player if game.player and game.player.alive else game.spectator.target
	var center := map.bounds.get_center()
	var heading := 0.0
	if who:
		center = Vector2(who.global_position.x, who.global_position.z)
		heading = who.yaw
	var s := size.x / 2.0 / reach
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.085, 0.12, 0.8))
	var xf := Transform2D(heading, size / 2) * Transform2D(0, Vector2(s, s), 0, -center * s)
	_map(xf, s)
	var my_team: int = game.player.team if game.player else -1
	for sm in game.smokes:
		draw_circle(xf * Vector2(sm.pos.x, sm.pos.z), 4.2 * s, Color(0.8, 0.83, 0.88, 0.5))
	if game.player:
		var base: Vector3 = game.map.spawns[game.player.team][2]
		draw_arc(xf * Vector2(base.x, base.z), Match.BUY_RADIUS * s, 0, TAU, 40, Color("6fe39a"), 2.0)
	for d in game.domes:
		draw_circle(xf * Vector2(d.global_position.x, d.global_position.z), Dome.RADIUS * s, Color(Fx.BOLT_COLOR[game.side_of(d.team)], 0.45))
	for st in game.stations:
		if my_team < 0 or st.team == my_team:
			var sp := xf * Vector2(st.global_position.x, st.global_position.z)
			var sc: Color = Station.KINDS[st.kind].color
			draw_circle(sp, 3.5, sc)
			draw_arc(sp, st.radius * s, 0, TAU, 40, Color(sc, 0.5), 1.5)
	for k in game.strikes:
		if k.age < Cruiser.FIRE_FROM + Cruiser.FIRE_TIME:
			var c: Color = Fx.BOLT_COLOR[game.side_of(k.team)]
			var at := xf * Vector2(k.center.x, k.center.z)
			draw_circle(at, Cruiser.RADIUS * s, Color(c, 0.2 + 0.12 * sin(k.age * 8.0)))
			draw_arc(at, Cruiser.RADIUS * s, 0, TAU, 40, c, 2.0)
	var b := game.bomb
	if b.state == Bomb.State.PLANTED or (b.state == Bomb.State.DROPPED and my_team != Game.CT):
		var bp := _clamp(xf * Vector2(b.global_position.x, b.global_position.z))
		draw_circle(bp, 6.0, UiKit.RED)
		draw_circle(bp, 3.0, Color.WHITE)
	for t in game.tanks:
		# Пустые свои видно всегда, чтобы игрок знал, куда бежать
		if not t.intact or t.team != my_team and my_team >= 0 and (t.driver == null or not _spotted(t.driver)):
			continue
		var tp := xf * Vector2(t.global_position.x, t.global_position.z)
		if Rect2(Vector2.ZERO, size).grow(-8.0).has_point(tp):
			var tc: Color = Game.TEAM_COLOR[t.team] if my_team < 0 or t.team == my_team else UiKit.RED
			draw_set_transform(tp, heading - t.global_basis.get_euler().y)
			draw_rect(Rect2(-5, -8, 10, 16), Color(tc, 0.9 if t.driver else 0.45))
			draw_rect(Rect2(-5, -8, 10, 16), Color.BLACK, false, 1.5)
			draw_line(Vector2.ZERO, Vector2(0, -12), Color.WHITE, 2.0)
			draw_set_transform(Vector2.ZERO)
	for a in game.actors:
		if not a.alive or a == who or a.tank:
			continue
		var mine := my_team < 0 or a.team == my_team
		if not mine and not _spotted(a):
			continue
		var p := xf * Vector2(a.global_position.x, a.global_position.z)
		if mine:
			p = _clamp(p)
		elif not Rect2(Vector2.ZERO, size).has_point(p):
			continue
		_arrow(p, heading - a.yaw, Game.TEAM_COLOR[a.team] if my_team < 0 or mine else UiKit.RED)
		if a.has_bomb and mine:
			draw_circle(p + Vector2(7, -7), 3.0, Color.WHITE)
	if who:
		_arrow(size / 2, 0.0, Color.WHITE, 1.25)


## Врага видно на радаре, если его видит кто-то из своих или он недавно стрелял рядом.
func _spotted(e: Actor) -> bool:
	if game.now < e.marked_until:
		return true
	if game.now - e.last_shot < 0.8 and game.player.global_position.distance_to(e.global_position) < 34.0:
		return true
	for a in game.actors:
		if a is Bot and a.alive and a.team != e.team and a.target == e and a.target_seen:
			return true
	return false


func _clamp(p: Vector2) -> Vector2:
	return p.clamp(Vector2(7, 7), size - Vector2(7, 7))


func _arrow(p: Vector2, ang: float, c: Color, k := 1.0) -> void:
	var pts := PackedVector2Array()
	for v in [Vector2(0, -8), Vector2(5.5, 6), Vector2(0, 3), Vector2(-5.5, 6)]:
		pts.append(p + (v * k).rotated(ang))
	draw_colored_polygon(pts, c)
