class_name Bot
extends Actor
## ИИ бойца: зрение и слух, прицеливание с ошибкой, маршруты по навмешу,
## атака/оборона точек, бомба, гранаты, закупка.

enum Job {IDLE, ROUTE, HOLD, GOTO, PLANT, DEFUSE}

const SIGHT := 85.0
const MEMORY := 5.0

var cfg := {}

# Восприятие
var target: Actor
var target_seen := false
var seen_at := 0.0
var last_pos := Vector3.ZERO
var last_time := -99.0
var sound_pos := Vector3.ZERO
var sound_time := -99.0

# Задача
var job := Job.IDLE
var goal := Vector3.ZERO
var look := Vector3.ZERO
var route: Array = []
var route_i := 0
var lurker := false
var home := "mid"                        # за какую зону отвечает в обороне
var rotated := ""                        # куда переместился на помощь

# Движение
var path := PackedVector3Array()
var path_i := 0
var _repath := 0.0
var _stuck_t := 0.0
var _stuck_pos := Vector3.ZERO
var _unstick := 0.0
var _unstick_dir := Vector3.ZERO
var _strafe := 1.0
var _strafe_t := 0.0

# Стрельба
var _aim_t := 0.0
var _err := Vector2.ZERO
var _err_goal := Vector2.ZERO
var _err_t := 0.0
var _head := false
var _react := 0.5
var _burst := 0
var _pause := 0.0
var _last_heat := 0.0
var _think := 0.0
var _nade_t := 0.0
var _hold_pick := 0.0
var _glance := 0.0


func on_round_start() -> void:
	cfg = Game.diff()
	target = null
	target_seen = false
	last_time = -99.0
	sound_time = -99.0
	path = PackedVector3Array()
	job = Job.IDLE
	rotated = ""
	_think = randf() * 0.15
	_nade_t = game.now + randf_range(4.0, 12.0)
	_stuck_pos = global_position
	_unstick = 0.0
	want_walk = false
	want_crouch = false
	want_jump = false
	if game.mode == Game.MODE_TDM:
		_shop_tdm()
		_roam()
		return
	_assign()
	_shop()


# --- Закупка --------------------------------------------------------------

func _shop() -> void:
	var full := money >= 3700
	var first := game.round_no == 1 or game.round_no == game.wins_needed
	if not items.has(Weapons.Slot.PRIMARY):
		if full:
			var pool := ["vepr", "sokol"]
			if money >= 5750 and index == 4 and cfg.err < 4.0:
				pool = ["grom"]
			elif money >= 6500 and randf() < 0.12:
				pool = ["uragan"]
			game.buy(self, pool.pick_random())
		elif money >= 2300 or (money >= 1900 and game.losses[team] >= 1):
			game.buy(self, ["osa", "shershen", "medved", "osa", "igla"].pick_random())
	elif items[Weapons.Slot.PRIMARY].def.price < 2000 and money >= 4700:
		game.buy(self, ["vepr", "sokol"].pick_random())
	var armed := items.has(Weapons.Slot.PRIMARY)
	if armed or first:
		if money >= 1000 and not helmet:
			game.buy(self, "helmet")
		elif money >= 650 and armor < 60.0:
			game.buy(self, "armor")
	if armed:
		if team == Game.CT and not kit and money >= 400:
			game.buy(self, "kit")
		for n in ["he", "flash", "smoke"]:
			if money >= 300 and randf() < 0.3 + cfg.nades * 0.6:
				game.buy(self, n)
	equip_best()


func _shop_tdm() -> void:
	var main: String = ["vepr", "sokol", "vepr", "sokol", "shershen", "osa", "medved", "igla", "grom"].pick_random()
	game.buy(self, main)
	game.buy(self, "helmet")
	if randf() < cfg.nades:
		game.buy(self, "he")
	equip_best()


# --- Роли --------------------------------------------------------------------

func _assign() -> void:
	if team == Game.T:
		lurker = index == 3 and not has_bomb and randf() < 0.5
		var site: String = game.plan.site
		if lurker:
			site = "B" if site == "A" else "A"
		route = game.map.routes[site].pick_random().duplicate()
		route_i = 0
		job = Job.ROUTE
		_go(route[0])
	else:
		home = ["A", "B", "mid", "A", "B"][(index + game.round_no) % 5]
		_take_hold(home)


func _take_hold(zone: String) -> void:
	var list: Array = game.map.holds[zone].duplicate()
	list.shuffle()
	var pick: Array = list[0]
	for h in list:
		var free := true
		for o in game.actors:
			if o != self and o is Bot and o.alive and o.team == team and o.job == Job.HOLD and o.goal.distance_to(h[0]) < 1.5:
				free = false
		if free:
			pick = h
			break
	job = Job.HOLD
	look = pick[1] + Vector3(0, 1.4, 0)
	_go(pick[0])
	_hold_pick = game.now + randf_range(16.0, 32.0)


func _roam() -> void:
	var pts := []
	for z in ["A", "B", "mid"]:
		for h in game.map.holds[z]:
			pts.append(h[0])
	for s in game.map.routes:
		for rt in game.map.routes[s]:
			pts.append_array(rt)
	var best: Vector3 = pts.pick_random()
	# Тянемся туда, где недавно видели врага.
	var c: Array = game.contacts.get(team, [])
	if not c.is_empty() and game.now - c[-1].time < 6.0 and randf() < 0.6:
		best = c[-1].pos
	job = Job.GOTO
	_go(best)


# --- Восприятие ---------------------------------------------------------------

func can_see(o: Actor, wide := false) -> bool:
	var e := eye_pos()
	var to := o.chest_pos() - e
	var d := to.length()
	if d > SIGHT or blind():
		return false
	if not wide:
		var flat := Vector2(to.x, to.z).angle_to(Vector2(-sin(yaw), -cos(yaw)))
		if absf(flat) > deg_to_rad(cfg.fov if d > 4.0 else 100.0):
			return false
	if not game.smokes.is_empty() and game.smoke_between(e, o.chest_pos()):
		return false
	return game.clear_line(e, o.model.head_pos()) or game.clear_line(e, o.chest_pos())


func hear(pos: Vector3, radius: float, shot: bool) -> void:
	var d := global_position.distance_to(pos)
	if d > radius or d > cfg.hear * (2.6 if shot else 1.0):
		return
	# Чем дальше звук, тем хуже понятно, откуда он.
	var blur := d * 0.08
	sound_pos = pos + Vector3(randf_range(-blur, blur), 0, randf_range(-blur, blur))
	sound_time = game.now


func on_hurt(_amount: float, by: Actor, from: Vector3) -> void:
	if by == null or by == self:
		return
	if not target_seen:
		sound_pos = from - Vector3(0, 1.4, 0)
		sound_time = game.now + 1.0
	if hp < 45.0 and randf() < 0.2:
		game.radio(self, "war_medic" if randf() < 0.5 else "war_cover_me", "Я ранен, прикройте!")


func on_died(_by: Actor) -> void:
	target = null
	target_seen = false


func _perceive() -> void:
	var best: Actor = null
	var bd := INF
	for o in game.actors:
		if not o.alive or o.team == team:
			continue
		var d := global_position.distance_to(o.global_position)
		if o == target:
			d *= 0.6
		if d < bd and can_see(o, o == target and target_seen):
			bd = d
			best = o
	if best:
		if best != target or not target_seen:
			var fresh := best != target or game.now - last_time > 1.5
			if fresh:
				seen_at = game.now
				_aim_t = 0.0
				_react = cfg.reaction * randf_range(0.75, 1.35)
				# Если уже смотрел в эту сторону — реагирует быстрее.
				if game.now - sound_time < 2.0 or job == Job.HOLD:
					_react *= 0.8
				_head = randf() < cfg.head
				_err_t = 0.0
				if randf() < 0.22:
					game.radio(self, "war_target_engaged", "Вижу врага! " + game.map.place_name(best.global_position))
			game.report(self, best.global_position)
		elif randf() < 0.1:
			game.report(self, best.global_position)
		target = best
		target_seen = true
		last_pos = best.global_position
		last_time = game.now
	else:
		target_seen = false
		if target and (not target.alive or game.now - last_time > MEMORY):
			target = null


# --- Решения --------------------------------------------------------------------

func tick(delta: float) -> void:
	if alive:
		_think -= delta
		if _think <= 0.0:
			_think = 0.1
			_perceive()
			if not game.frozen():
				_decide()
				_consider_nade()
		_aim(delta)
		_steer(delta)
		_trigger(delta)
	super.tick(delta)


func _decide() -> void:
	want_use = false
	if game.phase == Match.Phase.END:
		return
	if game.mode == Game.MODE_TDM:
		if _arrived() or path.is_empty():
			_roam()
		return
	var bomb := game.bomb
	if team == Game.T:
		match bomb.state:
			Bomb.State.PLANTED:
				_guard_bomb()
			Bomb.State.DROPPED:
				if _closest_to(bomb.global_position):
					if job != Job.GOTO or goal.distance_to(bomb.global_position) > 1.0:
						job = Job.GOTO
						_go(bomb.global_position)
				else:
					_attack()
			_:
				_attack()
	else:
		if bomb.state == Bomb.State.PLANTED:
			_retake()
		else:
			_defend()


func _attack() -> void:
	var site: String = game.plan.site
	var rushing: bool = game.phase_time > game.plan.go or game.time_left < 40.0
	if has_bomb and game.map.site_at(global_position) != "" and (job == Job.PLANT or _arrived()):
		job = Job.PLANT
		goal = global_position
		path = PackedVector3Array()
		if not target_seen:
			want_use = true
		return
	if job == Job.GOTO and not has_bomb and game.bomb.state != Bomb.State.DROPPED:
		job = Job.ROUTE
		route_i = route.size()
		_go(_spot_on_site(site))
	if job == Job.ROUTE:
		if not _arrived():
			return
		# Ждём остальных на точке сбора, потом заходим вместе.
		if route_i == 0 and not rushing and not lurker:
			look = route[1] + Vector3(0, 1.4, 0) if route.size() > 1 else game.map.sites[site].center
			return
		route_i += 1
		if route_i < route.size():
			_go(route[route_i])
		elif route_i == route.size() or has_bomb:
			if lurker and not has_bomb:
				site = "B" if site == "A" else "A"
			_go(_spot_on_site(site))
		else:
			job = Job.HOLD
			_take_hold(site if not lurker else ("B" if site == "A" else "A"))
	elif job == Job.HOLD:
		if has_bomb:
			job = Job.ROUTE
			route_i = route.size()
			_go(_spot_on_site(site))
		elif game.now > _hold_pick and _arrived():
			_take_hold(site)
	elif job != Job.PLANT:
		job = Job.ROUTE
		_go(_spot_on_site(site))
	elif not has_bomb:
		_take_hold(site)


func _guard_bomb() -> void:
	var s := game.bomb.site
	if job != Job.HOLD or goal.distance_to(game.bomb.global_position) > 26.0:
		_take_hold(s)
	if _arrived() and randf() < 0.02:
		look = game.bomb.global_position + Vector3(0, 0.8, 0)


func _defend() -> void:
	if rotated == "":
		for s: String in ["A", "B"]:
			if s != home and game.recent_contacts(team, s, 5.0) >= 2 and game.recent_contacts(team, home, 5.0) == 0:
				# На помощь уходит центр и один из защитников другой точки.
				if home == "mid" or index % 2 == 0 or randf() < 0.01:
					rotated = s
					_take_hold(s)
					if randf() < 0.4:
						game.radio(self, "war_call_for_backup", "Иду на " + s)
	if job != Job.HOLD:
		_take_hold(home if rotated == "" else rotated)
	elif _arrived() and game.now > _hold_pick and game.now - last_time > 6.0:
		_take_hold(home if rotated == "" else rotated)


func _retake() -> void:
	var bomb := game.bomb
	var d := global_position.distance_to(bomb.global_position)
	var need := DEFUSE_KIT if kit else DEFUSE_TIME
	if bomb.time_left < need - 1.0 and use_kind == "" and bomb.time_left < 7.0:
		# Не успеть — уходим от взрыва.
		if job != Job.GOTO or _arrived():
			job = Job.GOTO
			_go(game.map.spawns[Game.CT][2])
		return
	if _closest_to(bomb.global_position) or use_kind == "defuse":
		if d < USE_REACH - 0.3:
			job = Job.DEFUSE
			path = PackedVector3Array()
			goal = global_position
			var pressed: bool = bomb.time_left < need + 2.5
			want_use = not target_seen or pressed or use_left < 1.5 and use_kind == "defuse"
		elif job != Job.GOTO or goal.distance_to(bomb.global_position) > 1.2 or path.is_empty():
			job = Job.GOTO
			_go(bomb.global_position)
	elif job != Job.HOLD or goal.distance_to(bomb.global_position) > 26.0:
		_take_hold(bomb.site)


func _closest_to(p: Vector3) -> bool:
	var mine := global_position.distance_to(p)
	for o in game.actors:
		if o != self and o is Bot and o.alive and o.team == team and o.global_position.distance_to(p) < mine:
			return false
	return true


## Случайная свободная точка внутри зоны закладки.
func _spot_on_site(site: String) -> Vector3:
	var s: Dictionary = game.map.sites[site]
	var nav := get_world_3d().navigation_map
	var inner: Rect2 = s.rect.grow(-1.2)
	for i in 14:
		var p := Vector3(randf_range(inner.position.x, inner.end.x), s.center.y, randf_range(inner.position.y, inner.end.y))
		var q := NavigationServer3D.map_get_closest_point(nav, p)
		if absf(q.y - p.y) < 0.6 and Vector2(q.x - p.x, q.z - p.z).length() < 0.4:
			return q
	return NavigationServer3D.map_get_closest_point(nav, s.center)


# --- Гранаты ---------------------------------------------------------------------

func _consider_nade() -> void:
	if game.now < _nade_t or nade_count() == 0 or target_seen or use_kind != "" or slot == Weapons.Slot.GRENADE:
		return
	_nade_t = game.now + randf_range(1.5, 4.0)
	if randf() > cfg.nades:
		return
	var at := Vector3.INF
	var id := ""
	if game.now - last_time < 3.5 and last_time > 0.0:
		at = last_pos
		id = "he" if nades.he > 0 else "flash"
	elif team == Game.T and game.mode == Game.MODE_BOMB and job == Job.ROUTE and route_i >= route.size() - 1:
		at = game.map.holds[game.plan.site].pick_random()[0]
		id = "smoke" if nades.smoke > 0 else ("flash" if nades.flash > 0 else "he")
	elif game.now - sound_time < 1.5:
		at = sound_pos
		id = "he" if nades.he > 0 else "flash"
	if at == Vector3.INF or nades[id] <= 0:
		return
	var flat := Vector2(at.x - global_position.x, at.z - global_position.z)
	var d := flat.length()
	if d < 9.0 or d > 27.0:
		return
	if id == "he":
		for o in alive_mates():
			if o.global_position.distance_to(at) < 6.0:
				return
	# Навесной бросок под 35°, с поправкой на подъём в throw_velocity.
	var ang := deg_to_rad(35.0)
	var speed := sqrt(d * 0.82 * Grenade.GRAV / sin(2.0 * ang))
	if speed > 17.5:
		return
	var dir := Vector3(flat.x, 0, flat.y).normalized()
	if not game.clear_line(eye_pos(), eye_pos() + (dir + Vector3(0, tan(ang), 0)).normalized() * 4.0):
		return
	nade_id = id
	equip_nade(id)
	_cooldown = 0.0
	yaw = atan2(-dir.x, -dir.z)
	pitch = ang - 0.16
	throw_grenade(speed / 17.5)
	_nade_t = game.now + randf_range(7.0, 14.0)


func alive_mates() -> Array:
	return game.actors.filter(func(o): return o != self and o.alive and o.team == team)


# --- Прицеливание ------------------------------------------------------------------

func _aim(delta: float) -> void:
	if _throw_in >= 0.0:
		return
	var e := eye_pos()
	var at := e + Vector3(-sin(yaw), 0, -cos(yaw)) * 6.0
	var speed: float = cfg.turn * 0.65
	var recoil := Vector2.ZERO
	if target_seen and game.now - seen_at > _react * 0.45:
		_aim_t += delta
		at = target.model.head_pos() if _head else target.chest_pos() + Vector3(0, 0.1, 0)
		at += target.velocity * 0.05
		_err_t -= delta
		if _err_t <= 0.0:
			_err_t = randf_range(0.22, 0.5)
			# Ошибка велика в первый момент и на бегу, затем сходится.
			var k: float = cfg.err * lerpf(1.5, 0.45, clampf(_aim_t / 1.3, 0.0, 1.0))
			k *= 1.0 + clampf(target.ground_speed() / 6.0, 0.0, 1.0) * 0.5
			var r := sqrt(randf()) * k
			var a := randf() * TAU
			_err_goal = Vector2(cos(a), sin(a) * 0.6) * r
		_err = _err.lerp(_err_goal, 1.0 - exp(-9.0 * delta))
		speed = cfg.turn * (1.0 + 2.0 * clampf(1.0 - _aim_t, 0.0, 1.0) * 0.4)
		recoil = punch * cfg.comp
	elif target and game.now - last_time < 2.5:
		at = last_pos + Vector3(0, 1.4, 0)
		_err = Vector2.ZERO
	elif game.now - sound_time < 2.2:
		at = sound_pos + Vector3(0, 1.4, 0)
	elif job == Job.HOLD or (job == Job.ROUTE and route_i == 0):
		if _arrived():
			_glance -= delta
			if _glance < -2.5:
				_glance = randf_range(1.5, 4.0)
				_err_goal = Vector2(randf_range(-14, 14), 0)
			at = look
			_err = _err.lerp(_err_goal if _glance < 0.0 else Vector2.ZERO, 1.0 - exp(-3.0 * delta))
		else:
			at = _path_look()
			_err = Vector2.ZERO
	elif job == Job.DEFUSE or job == Job.PLANT:
		at = game.bomb.global_position if job == Job.DEFUSE else global_position + Vector3(-sin(yaw), 0.6, -cos(yaw))
		_err = Vector2.ZERO
	else:
		at = _path_look()
		_err = Vector2.ZERO
	var to := at - e
	var flat := Vector2(to.x, to.z).length()
	if flat < 0.05:
		return
	var want_yaw := atan2(-to.x, -to.z) + deg_to_rad(_err.x + recoil.x)
	var want_pitch := atan2(to.y, flat) + deg_to_rad(_err.y - recoil.y)
	var k := 1.0 - exp(-speed * delta)
	var dy := wrapf(want_yaw - yaw, -PI, PI) * k
	var top: float = deg_to_rad(180.0 + cfg.turn * 45.0) * delta
	yaw = wrapf(yaw + clampf(dy, -top, top), -PI, PI)
	pitch = clampf(lerpf(pitch, want_pitch, k), -1.3, 1.3)


func _path_look() -> Vector3:
	if path.is_empty():
		return eye_pos() + Vector3(-sin(yaw), 0, -cos(yaw)) * 5.0
	var i := path_i
	while i < path.size() - 1 and Vector2(path[i].x - global_position.x, path[i].z - global_position.z).length() < 4.0:
		i += 1
	return Vector3(path[i].x, maxf(path[i].y, global_position.y) + 1.5, path[i].z)


func _trigger(delta: float) -> void:
	want_fire = false
	_pause -= delta
	if slot == Weapons.Slot.GRENADE and _throw_in < 0.0 and _cooldown <= 0.0:
		equip_best()
	if not target_seen or game.frozen():
		zoom = 0 if not target_seen else zoom
		_top_up()
		return
	if slot == Weapons.Slot.KNIFE or slot == Weapons.Slot.BOMB:
		equip_best()
	var it := item()
	if it and it.def.mag > 0 and it.ammo == 0:
		if it.reserve == 0 or (slot == Weapons.Slot.PRIMARY and global_position.distance_to(target.global_position) < 14.0 and items.has(Weapons.Slot.PISTOL) and items[Weapons.Slot.PISTOL].ammo > 0):
			if slot == Weapons.Slot.PRIMARY:
				equip(Weapons.Slot.PISTOL)
			else:
				equip(Weapons.Slot.KNIFE)
		else:
			start_reload()
		return
	if game.now - seen_at < _react or blind():
		return
	var d := def()
	var dist := global_position.distance_to(target.global_position)
	if slot == Weapons.Slot.KNIFE:
		want_fire = dist < 2.0
		return
	if not d.has("rpm"):                     # в руке граната — бросок уже идёт
		return
	if not d.zoom.is_empty() and dist > 9.0 and zoom == 0 and _cooldown < 0.35:
		zoom = 1
		_pause = maxf(_pause, 0.22)
		return
	var goal_pt := target.model.head_pos() if _head else target.chest_pos()
	var off := rad_to_deg(forward().angle_to(goal_pt - eye_pos()))
	var tol: float = rad_to_deg(atan(0.42 / maxf(dist, 1.0))) + cfg.err * 0.75 + 0.35
	if d.pellets > 1 and dist > 22.0:
		return
	if _pause > 0.0 or off > tol:
		return
	# Издалека — короткими очередями, вблизи — зажимом.
	if d.auto:
		if heat < 0.5 and _last_heat >= 0.5:
			_burst = 0
		_last_heat = heat
		if _burst <= 0:
			_burst = 30 if dist < 8.0 else (randi_range(4, 8) if dist < 20.0 else randi_range(2, 4))
		want_fire = true
	else:
		want_fire = not _prev_fire and _cooldown <= 0.0


func on_shot() -> void:
	_burst -= 1
	if def().get("auto", false):
		if _burst <= 0:
			_pause = randf_range(0.18, 0.42)
	else:
		_pause = randf_range(0.04, 0.2) + (0.12 if cfg.err > 2.5 else 0.0)
	if randf() < 0.2:
		_head = randf() < cfg.head


func _top_up() -> void:
	if reload_left > 0.0 or game.now - last_time < 2.2 or use_kind != "" or _throw_in >= 0.0:
		return
	var it := item()
	if it and it.def.mag > 0 and it.ammo < it.def.mag * 0.6 and it.reserve > 0:
		start_reload()
	elif slot == Weapons.Slot.PISTOL and items.has(Weapons.Slot.PRIMARY) or slot == Weapons.Slot.KNIFE:
		equip_best()


# --- Движение ------------------------------------------------------------------------

func _go(p: Vector3) -> void:
	goal = p
	_repath = 0.0
	_find_path()


func _find_path() -> void:
	path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, goal, true)
	path_i = 1 if path.size() > 1 else 0
	_repath = randf_range(1.6, 2.6)


func _arrived() -> bool:
	if path.is_empty():
		return Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 1.2
	var e := path[path.size() - 1]
	return Vector2(e.x - global_position.x, e.z - global_position.z).length() < 0.7


func _steer(delta: float) -> void:
	wish = Vector3.ZERO
	want_jump = false
	want_crouch = false
	want_walk = false
	if game.frozen() or job == Job.IDLE or want_use:
		_stuck_t = 0.0
		return
	var move := Vector3.ZERO
	if not _arrived() and not path.is_empty():
		_repath -= delta
		if _repath <= 0.0:
			_find_path()
		while path_i < path.size() - 1 and Vector2(path[path_i].x - global_position.x, path[path_i].z - global_position.z).length() < 0.5:
			path_i += 1
		if path_i < path.size():
			move = path[path_i] - global_position
			move.y = 0.0
			move = move.normalized()

	if target_seen and slot != Weapons.Slot.KNIFE:
		move = _combat_move(delta, move)
	elif target_seen:
		move = target.global_position - global_position
		move.y = 0.0
		move = move.normalized()
	elif team == Game.T and job == Job.ROUTE and route_i >= 1 and game.mode == Game.MODE_BOMB and not has_bomb:
		# Подход к точке: крадёмся, если рядом слышали врага.
		want_walk = game.now - sound_time < 1.5 and cfg.err < 3.5

	# Свои не толпятся в одной точке.
	for o in game.actors:
		if o != self and o.alive:
			var away := global_position - o.global_position
			away.y = 0.0
			var d := away.length()
			if d < 1.1 and d > 0.01:
				move += away / d * (1.1 - d) * 1.2
	wish = move
	_check_stuck(delta, move)


func _combat_move(delta: float, move: Vector3) -> Vector3:
	var to := target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var fwd := to.normalized()
	var side := fwd.cross(Vector3.UP)
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(0.35, 1.0)
		_strafe = [-1.0, 1.0, 0.0].pick_random() if randf() < cfg.strafe else 0.0
	# Пустой магазин или мало здоровья — отходим боком назад.
	if reload_left > 0.0 or (hp < 30.0 and dist > 10.0 and cfg.strafe > 0.5):
		return (side * (_strafe if _strafe != 0.0 else 1.0) - fwd * 0.7).normalized()
	if d_is_close_range() and dist > 7.0:
		return (fwd + side * _strafe * 0.5).normalized()
	if dist > 24.0 and _strafe == 0.0 and cfg.strafe > 0.3 and _burst > 1:
		want_crouch = true
	# Перед выстрелом останавливаемся: на бегу пули летят мимо.
	var shooting := _pause <= 0.0 and game.now - seen_at > _react * 0.6
	if shooting and dist > 6.0:
		return Vector3.ZERO
	if dist < 6.0:
		return side * _strafe
	return (side * _strafe + move * 0.35).limit_length(1.0)


func d_is_close_range() -> bool:
	return def().get("pellets", 1) > 1


func _check_stuck(delta: float, move: Vector3) -> void:
	if _unstick > 0.0:
		_unstick -= delta
		wish = _unstick_dir
		want_jump = _unstick > 0.4
		return
	if move.length() < 0.5:
		_stuck_t = 0.0
		_stuck_pos = global_position
		return
	_stuck_t += delta
	if _stuck_t > 0.8:
		if global_position.distance_to(_stuck_pos) < 0.5:
			_unstick = 0.5
			_unstick_dir = move.rotated(Vector3.UP, [-1.3, 1.3, 2.4].pick_random())
			_find_path()
		_stuck_t = 0.0
		_stuck_pos = global_position
