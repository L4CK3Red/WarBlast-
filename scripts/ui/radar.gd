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
		_map(Transform2D(0, Vector2(s, s), 0, size / 2 - map.bounds.get_center() * s), s)


func _map(xf: Transform2D, s: float) -> void:
	draw_set_transform_matrix(xf)
	draw_rect(map.bounds, Color("3a4152"))
	draw_rect(map.bounds, Color("8f97ab"), false, 1.2)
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
		var c: Vector3 = map.sites[k].center
		var fs := int(maxf(15.0, 5.5 * s))
		draw_set_transform_matrix(Transform2D(0, xf * Vector2(c.x, c.z)))
		draw_string(f, Vector2(-fs * 0.32, fs * 0.36), k, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffd7cc"))
	draw_set_transform_matrix(Transform2D())


func sites_order() -> Array:
	return map.sites.keys()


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
	var b := game.bomb
	if b.state == Bomb.State.PLANTED or (b.state == Bomb.State.DROPPED and my_team != Game.CT):
		var bp := _clamp(xf * Vector2(b.global_position.x, b.global_position.z))
		draw_circle(bp, 6.0, UiKit.RED)
		draw_circle(bp, 3.0, Color.WHITE)
	for a in game.actors:
		if not a.alive or a == who:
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
