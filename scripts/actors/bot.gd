class_name Bot
extends Actor
## ИИ бойца: зрение и слух, прицеливание с ошибкой, маршруты по навмешу,
## атака/оборона точек, бомба, гранаты, закупка.
## Тактика (укрытия, обходы, пары, щиты) включается с вероятностью cfg.wit.

enum Job {IDLE, ROUTE, HOLD, GOTO, PLANT, DEFUSE, COVER, HUNT}

const SIGHT := 85.0
const MEMORY := 5.0

const FLARE_REACH := 42.0
const GATHER := 3.0                      # дольше этого на точке сбора никого не ждём, секунд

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
var _gather_t := 0.0                      # до какого времени ждёт своих на точке сбора, 0 — ещё не дошёл
var rotated := ""                        # куда переместился на помощь

# Тактика
var _resume := {}                        # задача, к которой вернёмся из укрытия или погони
var _cover_until := 0.0
var _cover_next := 0.0
var _next := Vector3.INF                 # вторая часть пути при обходе
var _reload_seen := false
var _scared := 0.0                       # когда последний раз попали
var _wounded := false
var _hunted := -99.0                     # за какой потерей врага уже ходили (last_time)
var _seen_nades := {}
var _dome_t := 0.0
var _strike_t := 0.0
var _flare_t := 0.0
var _zone: Zones.Zone
var _zone_t := 0.0
var _follow_t := 0.0
var _duty := ""                           # куда идёт по делам класса, для подписи
var _role_t := 0.0
var _ride: Tank                          # танк, к которому бежит
var _ride_t := 0.0
var _back := 0.0                         # сколько ещё сдавать назад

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


## Фонарики у половины бойцов: их видно издалека, зато видно и врагов.
func _make_torch() -> void:
	if index % 2:
		return
	torch = DayLight.beam(20.0, 24.0, 3.2)
	torch.position = Vector3(0.2, 1.25, -0.45)
	torch.add_child(DayLight.bulb(0.045, Color("fff1d6")))
	add_child(torch)


func on_round_start() -> void:
	cfg = Game.diff()
	target = null
	target_seen = false
	last_time = -99.0
	sound_time = -99.0
	path = PackedVector3Array()
	job = Job.IDLE
	rotated = ""
	_gather_t = 0.0
	_think = randf() * 0.15
	_nade_t = game.now + randf_range(4.0, 12.0)
	_stuck_pos = global_position
	_unstick = 0.0
	want_walk = false
	want_crouch = false
	want_jump = false
	_resume = {}
	_cover_until = 0.0
	_cover_next = 0.0
	_next = Vector3.INF
	_reload_seen = false
	_wounded = false
	_scared = -99.0
	_hunted = -99.0
	_seen_nades.clear()
	_dome_t = 0.0
	_flare_t = 0.0
	_strike_t = 0.0
	_duty = ""
	_role_t = game.now + randf_range(1.0, 4.0)
	_zone = null
	_drop_ride()
	_back = 0.0
	if game.arcade():
		_shop_arcade()  # цель выберет _decide: в первый кадр навигация ещё не готова
		return
	_assign()
	_repath = 0.0  # в первый кадр навигации ещё нет или она от прошлой карты: путь найдём заново на старте
	_shop()


## Чем бот занят — подпись для наблюдателя.
func plan_text() -> String:
	if tank:
		return "в танке: " + ("ведёт бой" if target_seen else "едет на ремонт" if job == Job.COVER else "точка " + _zone.id if _zone else "")
	if _ride:
		return "бежит к танку"
	if use_kind != "":
		return "закладывает бомбу" if use_kind == "plant" else "обезвреживает бомбу"
	if job == Job.COVER or _cover_until > game.now:
		return _duty if _duty != "" else "в укрытии"
	if reload_left > 0.0:
		return "перезаряжается"
	if target and target.alive:
		return ("ведёт бой: " if target_seen else "потерял из виду: ") + target.display_name
	if job == Job.HUNT:
		return "ищет врага"
	if game.zones and _zone:
		return ("держит точку " if _zone.has(global_position) else "идёт на точку ") + _zone.id
	match job:
		Job.ROUTE: return "наступает на точку " + game.plan.site if team == Game.T and not game.arcade() else "в обходе"
		Job.HOLD: return "держит позицию"
		Job.GOTO: return "идёт к цели"
		Job.PLANT: return "несёт бомбу на точку"
		Job.DEFUSE: return "бежит обезвреживать"
	return "осматривается"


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
			elif money >= 4400 and not _mate_has("bastion") and randf() < 0.45 * cfg.wit:
				pool = ["bastion"]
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
		if money >= 500 and randf() < 0.6 * cfg.wit:
			game.buy(self, "dome")
		if money >= 4000 and randf() < 0.6 * cfg.wit:
			game.bot_flare(self)
	equip_best()


func _mate_has(id: String) -> bool:
	return alive_mates().any(func(o): return o.items.has(Weapons.Slot.PRIMARY) and o.items[Weapons.Slot.PRIMARY].id == id)


func _shop_arcade() -> void:
	if role >= 0:
		var guns: Array = Weapons.ROLES[role].guns.duplicate()
		if _mate_has("bastion") or randf() > 0.5 * cfg.wit:
			guns.erase("bastion")
		if Game.big_map():
			guns.erase("medved")  # в поле дробовик не достаёт
		game.buy(self, guns.pick_random())
		if Weapons.ROLES[role].has("flare") and randf() < 0.4 + 0.5 * cfg.wit:
			game.bot_flare(self)
		equip_best()
		return
	var main: String = ["vepr", "sokol", "vepr", "sokol", "shershen", "osa", "medved", "igla", "grom"].pick_random()
	# Щитовая пушка — одна на команду: идёт первой, остальные из-за неё стреляют.
	if randf() < 0.5 * cfg.wit and not _mate_has("bastion"):
		main = "bastion"
	game.buy(self, main)
	game.buy(self, "helmet")
	if Game.big_map() and (index % 4 == 1 or randf() < 0.2):
		game.buy(self, "taran")
	if randf() < cfg.nades:
		game.buy(self, "he")
	if randf() < (0.7 if game.zones else 0.4) * cfg.wit:
		game.buy(self, "dome")
	if randf() < 0.25 + 0.5 * cfg.wit:
		game.bot_flare(self)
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
		# С места на место, а не туда же
		var free: bool = list.size() < 2 or h[0].distance_to(global_position) > 1.5
		for o in game.actors:
			if o != self and o is Bot and o.alive and o.team == team and o.job == Job.HOLD and o.goal.distance_to(h[0]) < 1.5:
				free = false
		if free:
			pick = h
			break
	job = Job.HOLD
	look = pick[1] + Vector3(0, 1.4, 0)
	_go(pick[0])
	_hold_pick = game.now + randf_range(4.0, 8.0)


## Против зомби держимся вместе: позиции выбираем поближе к остальным своим, меняем каждые 4–8 с.
func _decide_horde() -> void:
	if job == Job.HOLD:
		if not target_seen and game.now > _hold_pick:
			_horde_spot()
	elif _arrived() or path.is_empty():
		_horde_spot()


func _horde_spot() -> void:
	var c := global_position
	var n := 1
	for o in alive_mates():
		c += o.global_position
		n += 1
	c /= n
	var best: Array = []
	var best_score := INF
	for z in game.map.holds:
		for h in game.map.holds[z]:
			var p: Vector3 = h[0]
			if p.distance_to(global_position) < 1.5 or alive_mates().any(func(o): return o is Bot and o.goal.distance_to(p) < 1.5):
				continue
			var s: float = p.distance_to(c) + randf() * 12.0
			if s < best_score:
				best_score = s
				best = h
	if best.is_empty():
		return
	job = Job.HOLD
	look = best[1] + Vector3(0, 1.4, 0)
	_go(best[0])
	_hold_pick = game.now + randf_range(4.0, 8.0)


func _roam() -> void:
	if _patrol():
		return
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


## Умный обход: нечётные бойцы держатся ведущего, остальные проверяют места,
## где врага видели недавно или где давно не было своих.
func _patrol() -> bool:
	if randf() > cfg.wit:
		return false
	job = Job.GOTO
	_next = Vector3.INF
	if index % 2 == 1:
		for o in alive_mates():
			# За стоящим не ходим, иначе встанем рядом
			if o.index == index - 1 and o.ground_speed() > 1.5 and o.global_position.distance_to(global_position) < 45.0:
				var back: Vector3 = o.global_position + Basis(Vector3.UP, o.yaw) * Vector3(1.6, 0, 2.6)
				_follow_t = game.now + 1.0
				_go(_on_nav(back))
				return true
	var list: Array = game.contacts.get(team, [])
	for i in range(list.size() - 1, -1, -1):
		if game.now - list[i].time > 12.0:
			break
		var p: Vector3 = list[i].pos
		if p.distance_to(global_position) > 8.0 and not _mate_heads_to(p, 5.0):
			_go_around(p)
			return true
	var best := Vector3.INF
	var score := -INF
	for z in game.map.holds:
		for h in game.map.holds[z]:
			var p: Vector3 = h[0]
			var d := p.distance_to(global_position)
			if d < 12.0 or _mate_heads_to(p, 12.0):
				continue
			var s := randf() * 22.0 - absf(d - 28.0) * 0.5
			for o in alive_mates():
				s += minf(o.global_position.distance_to(p), 30.0) * 0.15
			if s > score:
				score = s
				best = p
	if best == Vector3.INF:
		return false
	_go(best)
	return true


func _mate_heads_to(p: Vector3, r: float) -> bool:
	return alive_mates().any(func(o): return o is Bot and o.job in [Job.GOTO, Job.HUNT] and o.goal.distance_to(p) < r)


# --- Захват точек ----------------------------------------------------------------

func _decide_zones() -> void:
	if game.now >= _zone_t or _zone == null:
		_zone_t = game.now + randf_range(1.5, 3.0)
		var z := _pick_zone()
		if z != _zone:
			_zone = z
			_enter_zone()
			return
	if job == Job.HOLD:
		if game.now > _hold_pick and not target_seen and _arrived():
			_enter_zone()
	elif _arrived() or path.is_empty():
		if _next != Vector3.INF:
			_go(_next)
			_next = Vector3.INF
		elif _zone.has(global_position):
			job = Job.HOLD
			look = _watch_dir()
			_hold_pick = game.now + randf_range(5.0, 10.0)
		else:
			_enter_zone()


## Какая точка нужнее: чужая или под ударом, недалёкая и не занятая своими.
func _pick_zone() -> Zones.Zone:
	# На большой карте до точек дальше, иначе все засядут на ближней.
	var reach: float = 0.7 * 88.0 / maxf(88.0, game.map.bounds.size.x)
	var best: Zones.Zone = game.zones.list[0]
	var score := -INF
	for z in game.zones.list:
		var s := 6.0
		if z.owner != team:
			s = 32.0
		elif z.count[1 - team] > 0 or game.recent_near(team, z.center, 12.0, 4.0):
			s = 42.0
		s -= z.center.distance_to(global_position) * reach
		for o in alive_mates():
			if o is Bot and o._zone == z or o is Player and z.has(o.global_position):
				s -= 65.0 / game.team_size()
		if z == _zone:
			s += 9.0
		s += randf() * 45.0 * (1.0 - cfg.wit)
		if s > score:
			score = s
			best = z
	return best


func _enter_zone() -> void:
	job = Job.GOTO
	_next = Vector3.INF
	var spot := _zone_spot()
	var d := global_position.distance_to(_zone.center)
	# Занятую врагом точку обходим с разных сторон, а не идём гуськом.
	if d > 22.0 and _zone.owner == 1 - team and index % 3 != 0 and randf() < cfg.wit:
		_go_around(spot, 13.0)
	else:
		_go(spot)


## Место внутри точки, где меньше всего открытых направлений.
func _zone_spot() -> Vector3:
	var best := _on_nav(_zone.center)
	var score := -INF
	for i in 7:
		var a := randf() * TAU
		var r := sqrt(randf()) * (_zone.radius - 0.8)
		var p := _on_nav(_zone.center + Vector3(cos(a) * r, 0, sin(a) * r))
		if not _zone.has(p):
			continue
		var s := randf() * 1.5
		for k in 8:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
			if not game.clear_line(p + Vector3(0, 1.1, 0), p + Vector3(0, 1.1, 0) + dir * 5.0):
				s += 1.0 * cfg.wit
		for o in alive_mates():
			if o.global_position.distance_to(p) < 2.2 or o is Bot and o.goal.distance_to(p) < 2.2:
				s -= 4.0
		if s > score:
			score = s
			best = p
	return best


## Куда смотреть, стоя на месте: открытые стороны, в первую очередь к базе врага.
func _watch_dir() -> Vector3:
	var e := global_position + Vector3(0, 1.5, 0)
	var foe: Vector3 = (game.map.spawns[1 - team][2] - global_position).normalized()
	var best := foe
	var score := -INF
	for k in 12:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 12.0)
		var hit := game.ray_world(e, e + dir * 25.0)
		var open := 25.0 if hit.is_empty() else e.distance_to(hit.position)
		var s := open + foe.dot(dir) * 9.0 + randf() * 8.0
		for o in alive_mates():
			if o is Bot and o.job == Job.HOLD and o.global_position.distance_to(global_position) < 9.0 and o.forward().dot(dir) > 0.8:
				s -= 9.0
		if s > score:
			score = s
			best = dir
	return e + best * 8.0


# --- Укрытия, погоня, щиты ----------------------------------------------------------

## Навигация пешего или танка.
func _nav() -> RID:
	return game.map.tank_nav if tank else get_world_3d().navigation_map


func _on_nav(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(_nav(), p)


## Идти к цели не прямо, а через точку сбоку. Чётные обходят справа, нечётные слева.
func _go_around(p: Vector3, width := 10.0) -> void:
	_next = Vector3.INF
	var to := p - global_position
	to.y = 0.0
	if to.length() > 14.0:
		var side := to.normalized().cross(Vector3.UP) * (1.0 if index % 2 == 0 else -1.0)
		var via := _on_nav(global_position + to * 0.6 + side * width)
		if via.distance_to(global_position) > 5.0 and _way(via) + via.distance_to(p) < to.length() * 1.9:
			_go(via)
			_next = p
			return
	_go(p)


func _way(p: Vector3) -> float:
	var w := NavigationServer3D.map_get_path(_nav(), global_position, p, true)
	var l := 0.0
	for i in w.size() - 1:
		l += w[i].distance_to(w[i + 1])
	return l


## Ближайшее место, которое не видно из точки угрозы. INF — рядом нет.
func _find_cover(threat: Vector3) -> Vector3:
	var e := threat + Vector3(0, 1.5, 0)
	var away := (global_position - threat).normalized()
	for r: float in [2.2, 4.2, 6.5, 9.0]:
		var best := Vector3.INF
		var score := -INF
		for i in 12:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12.0)
			var p := global_position + dir * r
			var q := _on_nav(p)
			if q.distance_to(p) > 1.0 or q.distance_to(threat) < 5.0:
				continue
			if game.map.vehicles.any(func(c): return c.burning and c.center.distance_to(q) < Vehicle.RADIUS):
				continue
			if game.clear_line(e, q + Vector3(0, 1.55, 0)) or game.clear_line(e, q + Vector3(0, 0.8, 0)):
				continue
			var s := away.dot(dir) + randf() * 0.4
			if s > score:
				score = s
				best = q
		if best != Vector3.INF and _way(best) < r * 1.7 + 1.0:
			return best
	return Vector3.INF


func _take_cover(threat: Vector3, seconds: float) -> bool:
	if job in [Job.PLANT, Job.DEFUSE, Job.COVER] or use_kind != "" or game.now < _cover_next:
		return false
	var p := _find_cover(threat)
	if p == Vector3.INF:
		_cover_next = game.now + 1.0
		return false
	_pause_job()
	job = Job.COVER
	_cover_until = game.now + seconds
	_cover_next = game.now + seconds + 4.0
	_go(p)
	return true


## Отбежать от опасного места подальше.
func _run_from(p: Vector3, radius := Vehicle.RADIUS) -> bool:
	if job in [Job.PLANT, Job.DEFUSE] or use_kind != "":
		return false
	var away := global_position - p
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
	for a: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
		var q := _on_nav(p + away.rotated(Vector3.UP, a) * (radius + 3.5))
		if q.distance_to(p) > radius + 1.0 and _way(q) < radius * 2.2:
			if job != Job.COVER:
				_pause_job()
			job = Job.COVER
			_cover_until = game.now + 2.5
			_go(q)
			return true
	return false


func _pause_job() -> void:
	_duty = ""
	if job != Job.HUNT:
		_resume = {job = job, goal = goal, next = _next}
	_next = Vector3.INF


func _back_to_job() -> void:
	job = _resume.get("job", Job.IDLE)
	_next = _resume.get("next", Vector3.INF)
	_go(_resume.get("goal", global_position))


func _threat_pos() -> Vector3:
	return last_pos if game.now - last_time < 3.0 else sound_pos


## Срочные дела важнее плана. true — обычные решения пока не нужны.
func _react_first() -> bool:
	if _throw_in >= 0.0:
		return true
	# Граната под ногами
	for g in game.get_children():
		if g is Grenade and g.kind == "he" and not _seen_nades.has(g.get_instance_id()) and g.global_position.distance_to(global_position) < 7.0:
			_seen_nades[g.get_instance_id()] = true
			if randf() < cfg.wit and game.dome_at(global_position) == null:
				_cover_next = 0.0
				if _take_cover(g.global_position, 0.9):
					return true
	# Горящая машина рядом — уходим, пока не рванула.
	for c in game.map.vehicles:
		if c.burning and not _seen_nades.has(c.get_instance_id()) and c.center.distance_to(global_position) < Vehicle.RADIUS:
			_seen_nades[c.get_instance_id()] = true
			if randf() < 0.25 + cfg.wit and _run_from(c.center):
				return true
	# Обстрел с орбиты: бежим из круга, новички соображают не сразу.
	var strike := game.strike_over(self)
	if strike and game.now > _strike_t:
		_strike_t = game.now + 1.0
		if randf() < 0.3 + cfg.wit and _run_from(strike.center, Cruiser.RADIUS):
			return true
	if nades.flare > 0 and _call_cruiser():
		return true
	if _consider_dome():
		return true
	if role >= 0 and _use_role():
		return true
	if job == Job.COVER:
		var done := reload_left <= 0.0 and game.now > _cover_until
		if not done and game.now < _cover_until + 2.5:
			return true
		_back_to_job()
	var danger := target_seen or game.now - last_time < 2.5
	if reload_left <= 0.0:
		_reload_seen = false
	elif not _reload_seen:
		_reload_seen = true
		if danger and randf() < cfg.wit and _take_cover(_threat_pos(), reload_left):
			return true
	if _wounded:
		_wounded = false
		if not shield_up() and game.dome_at(global_position) == null and _take_cover(_threat_pos(), randf_range(1.5, 3.0)):
			return true
	if job == Job.HUNT:
		if not target_seen and game.now < _cover_until and (not _arrived() or _next != Vector3.INF):
			if _arrived():
				_go(_next)
				_next = Vector3.INF
			return true
		if target_seen:
			return true
		_back_to_job()
	return _start_hunt()


## Дела класса: вылечить, подвезти патроны и починить танк, поставить датчик, дойти до чужой аптечки.
func _use_role() -> bool:
	if game.now < _role_t or use_kind != "":
		return false
	_role_t = game.now + randf_range(0.4, 0.8)
	var calm := not target_seen and game.now - _scared > 1.5
	if hp < 60.0 and calm:
		for s in game.stations:
			var d := s.global_position.distance_to(global_position)
			if s.team == team and s.kind == "med" and s.left > 7.0 and d < 25.0:
				return d > 3.5 and _errand(s.global_position, 8.0, "идёт к аптечке")
	if game.now < skill_at or randf() > 0.25 + cfg.wit:
		return false
	match Weapons.ROLES[role].get("kind", ""):
		"med":
			var worst: Actor = self if hp < 65.0 else null
			for o: Actor in alive_mates():
				if o != self and o.tank == null and o.hp < 65.0 and o.global_position.distance_to(global_position) < 22.0 and (worst == null or o.hp < worst.hp):
					worst = o
			if worst and worst.global_position.distance_to(global_position) < 4.5:
				use_skill()
			elif worst and calm:
				return _errand(worst.global_position, 5.0, "идёт лечить: " + worst.display_name)
		"supply":
			for t in game.tanks:
				var d := t.global_position.distance_to(global_position)
				if t.intact and t.team == team and t.hp < Tank.HP * 0.7 and d < 30.0:
					if d < 7.5:
						use_skill()
						return false
					elif calm:
						return _errand(t.global_position, 6.0, "идёт чинить танк")
			var it: Weapons.Item = items.get(Weapons.Slot.PRIMARY)
			if it and it.reserve < it.def.reserve * 0.35 or _zone and job == Job.HOLD and randf() < 0.1:
				use_skill()
		"radar":
			if job == Job.HOLD or game.recent_near(team, global_position, 32.0, 4.0):
				use_skill()
		_:
			if hp < 65.0 and game.now - _scared < 4.0 or _zone and _zone.owner != team and _zone.center.distance_to(global_position) < 26.0 and game.recent_near(team, _zone.center, 14.0, 5.0):
				use_skill()
	return false


## Сходить по делу и вернуться к прежней задаче.
func _errand(p: Vector3, seconds: float, what: String) -> bool:
	if job in [Job.PLANT, Job.DEFUSE, Job.COVER]:
		return false
	_pause_job()
	_duty = what
	job = Job.COVER
	_cover_until = game.now + seconds
	_go(_on_nav(p))
	return true


## Враг пропал из виду — проверяем, куда он делся, заходя сбоку.
func _start_hunt() -> bool:
	if target == null or target_seen or last_time == _hunted or game.now - last_time < 0.6:
		return false
	_hunted = last_time
	var d := global_position.distance_to(last_pos)
	if d > 26.0 or hp < 40.0 or has_bomb or reload_left > 0.0 or randf() > cfg.wit * 0.8:
		return false
	if game.mode == Game.MODE_BOMB and (team == Game.CT or game.bomb.state != Bomb.State.CARRIED or job != Job.ROUTE):
		return false
	# Точку в одиночку не бросаем.
	if _zone and _zone.has(global_position) and (_zone.owner != team or d > 14.0):
		return false
	_pause_job()
	job = Job.HUNT
	_cover_until = game.now + 6.0
	_go_around(_on_nav(last_pos), 6.0)
	return true


## Купол: прикрыть захват, закладку, обезвреживание или себя под огнём.
func _consider_dome() -> bool:
	if nades.dome <= 0 or game.now < _dome_t or use_kind != "" or not is_on_floor() or game.dome_at(global_position):
		return false
	var fire := game.now - _scared < 1.2 or (target_seen and global_position.distance_to(last_pos) > 7.0)
	var near := game.recent_near(team, global_position, 30.0, 6.0)
	var need := false
	if game.zones:
		var z := game.zones.zone_at(global_position)
		need = fire and z != null and (z.owner != team or z.count[1 - team] > 0)
	elif game.mode == Game.MODE_BOMB:
		var b := game.bomb
		if team == Game.CT and b.state == Bomb.State.PLANTED:
			var time := DEFUSE_KIT if kit else DEFUSE_TIME
			need = global_position.distance_to(b.global_position) < 2.2 and b.time_left > time + 2.0 and (fire or near)
		elif has_bomb and game.map.site_at(global_position) != "":
			need = fire or near
	if not need and hp < 45.0 and game.now - _scared < 0.8 and target_seen:
		need = global_position.distance_to(last_pos) > 8.0 and not shield_up()
	if not need:
		return false
	_dome_t = game.now + 2.0
	if randf() > cfg.wit:
		return false
	nade_id = "dome"
	equip_nade("dome")
	_cooldown = 0.0
	pitch = -1.3
	throw_grenade(0.12)
	if _throw_in >= 0.0:
		game.radio(self, "war_cover_me", "Ставлю щит!")
	return _throw_in >= 0.0


## Купол между мной и целью (новички его не замечают и палят впустую).
func _dome_ahead() -> Dome:
	if game.domes.is_empty() or target == null or cfg.wit < 0.3:
		return null
	return game.dome_between(eye_pos(), target.chest_pos())


## Напарник сообщил о враге: посмотреть туда, если место просматривается.
func tip(pos: Vector3) -> void:
	if target_seen or game.now - sound_time < 1.5 or game.now - last_time < 1.5 or randf() > cfg.wit:
		return
	if global_position.distance_to(pos) < 45.0 and game.clear_line(eye_pos(), pos + Vector3(0, 1.3, 0)):
		sound_pos = pos
		sound_time = game.now


# --- Восприятие ---------------------------------------------------------------

func can_see(o: Actor, wide := false) -> bool:
	var e := eye_pos()
	var to := o.chest_pos() - e
	var d := to.length()
	if d > SIGHT or blind() or d > game.clear_sight() or d > game.dark_sight() and not game.is_lit(o):
		return false
	if not wide and (tank == null or d > 45.0):
		var flat := Vector2(to.x, to.z).angle_to(Vector2(-sin(yaw), -cos(yaw)))
		if absf(flat) > deg_to_rad(cfg.fov if d > 4.0 else 100.0):
			return false
	if not game.smokes.is_empty() and game.smoke_between(e, o.chest_pos()):
		return false
	return game.clear_line(e, o.model.head_pos()) or game.clear_line(e, o.chest_pos())


func hear(pos: Vector3, radius: float, shot: bool) -> void:
	var d := global_position.distance_to(pos)
	if d > radius or d > cfg.hear * (2.6 if shot else 1.0) * game.hearing():
		return
	# Чем дальше звук, тем хуже понятно, откуда он.
	var blur := d * 0.08
	sound_pos = pos + Vector3(randf_range(-blur, blur), 0, randf_range(-blur, blur))
	sound_time = game.now


func on_hurt(_amount: float, by: Actor, from: Vector3) -> void:
	if by == null or by == self:
		return
	_scared = game.now
	if hp < 45.0 and from.distance_to(global_position) > 7.0 and randf() < cfg.wit * 0.6:
		_wounded = true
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
		# Броню из автомата не взять: пехоте важнее пехота, танку — танк
		if o.tank:
			d *= 0.5 if tank else 0.7 if _rocket_left() else 2.2
		if cfg.wit > 0.3 and (o.shield_faces(global_position) or game.dome_between(eye_pos(), o.chest_pos())):
			d *= 1.7  # закрытого щитом оставляем напоследок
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
				if tank == null:
					_consider_nade()
		if tank:
			_tank_gun(delta)
			_tank_drive(delta)
			return
		_aim(delta)
		_steer(delta)
		_trigger(delta)
	super.tick(delta)


func _decide() -> void:
	if NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) == 0:
		return  # навигация ещё не построена
	want_use = false
	if tank:
		_decide_tank()
		return
	if game.phase == Match.Phase.END or _react_first() or _board():
		return
	if game.zombie():
		_decide_horde()
		return
	if game.zones:
		_decide_zones()
		return
	if game.mode == Game.MODE_TDM:
		if job == Job.HOLD:
			# Стоим в засаде, пока не надоест или пока рядом не начнётся бой.
			if not target_seen and (game.now > _hold_pick or game.recent_near(team, global_position, 30.0, 1.0)):
				_follow_t = 0.0
				_roam()
		elif _follow_t > 0.0 and game.now > _follow_t:
			_follow_t = 0.0
			_roam()
		elif _arrived() or path.is_empty():
			if _next != Vector3.INF:
				_go(_next)
				_next = Vector3.INF
			elif randf() < cfg.wit and not path.is_empty():
				job = Job.HOLD
				look = _watch_dir()
				_hold_pick = game.now + (0.3 if _follow_t > 0.0 else randf_range(1.5, 3.5))
			elif _follow_t == 0.0:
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
		# Недолго ждём отставших на точке сбора, потом заходим вместе.
		if route_i == 0 and not lurker and _gathering():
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


## Есть ли кого ждать: свои ещё идут к точке сбора, и время ожидания не вышло.
func _gathering() -> bool:
	if _gather_t == 0.0:
		_gather_t = game.now + GATHER
	if game.now > _gather_t or target_seen:
		return false
	return alive_mates().any(func(o): return o is Bot and not o.lurker and o.job == Job.ROUTE and o.route_i == 0 and o._gather_t == 0.0)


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
	elif _arrived() and game.now > _hold_pick and game.now - last_time > 3.0:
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
	var nav := _nav()
	var inner: Rect2 = s.rect.grow(-1.2)
	for i in 14:
		var p := Vector3(randf_range(inner.position.x, inner.end.x), s.center.y, randf_range(inner.position.y, inner.end.y))
		var q := NavigationServer3D.map_get_closest_point(nav, p)
		if absf(q.y - p.y) < 0.6 and Vector2(q.x - p.x, q.z - p.z).length() < 0.4:
			return q
	return NavigationServer3D.map_get_closest_point(nav, s.center)


# --- Гранаты ---------------------------------------------------------------------

func _consider_nade() -> void:
	# Щит в лоб не пробить — гранату за него.
	var armored: bool = target_seen and target.tank != null
	var walled: bool = armored or target_seen and cfg.wit > 0.3 and (target.shield_faces(global_position) or _dome_ahead() != null)
	if game.now < _nade_t or nade_count() == 0 or (target_seen and not walled) or use_kind != "" or slot == Weapons.Slot.GRENADE:
		return
	_nade_t = game.now + randf_range(1.5, 4.0)
	if randf() > cfg.nades:
		return
	var at := Vector3.INF
	var id := ""
	if walled and nades.he > 0:
		at = target.global_position
		if not armored:
			at += Vector3(sin(target.yaw), 0, cos(target.yaw)) * 0.8
		id = "he"
	elif game.now - last_time < 3.5 and last_time > 0.0:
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


## Куда вызвать крейсер: туда, где замечено больше врагов, или на чужую точку. Не под ноги себе.
func _flare_spot() -> Vector3:
	var fresh: Array = game.contacts.get(team, []).filter(func(c): return game.now - c.time < 6.0)
	var spots := fresh.map(func(c): return c.pos)
	for z in game.zones.list if game.zones else []:
		if z.owner == 1 - team:
			spots.append(z.center)
	var best := Vector3.INF
	var most := 0
	for p: Vector3 in spots:
		var d := p.distance_to(global_position)
		if d < Cruiser.RADIUS + 5.0 or d > FLARE_REACH or p.distance_to(game.map.spawns[1 - team][2]) < 18.0:
			continue
		if game.strikes.any(func(s): return s.team == team and s.center.distance_to(p) < 15.0):
			continue
		var n := fresh.filter(func(c): return c.pos.distance_to(p) < Cruiser.RADIUS).size()
		if n >= most:
			most = n
			best = p
	return best


## Бросок флаера навесом под 40°, с учётом того, выше цель или ниже.
func _call_cruiser() -> bool:
	if game.now < _flare_t or use_kind != "" or reload_left > 0.0 or not is_on_floor():
		return false
	_flare_t = game.now + 0.7
	# Враг вплотную: сейчас важнее стрелять
	if target_seen and target and target.global_position.distance_to(global_position) < 18.0:
		return false
	var at := _flare_spot()
	if at == Vector3.INF:
		return false
	var flat := Vector2(at.x - global_position.x, at.z - global_position.z)
	var d := flat.length() * 0.9  # остальное докатится
	var ang := deg_to_rad(40.0)
	var drop := d * tan(ang) - (at.y - eye_pos().y)
	if drop < 1.0:
		return false
	var speed := sqrt(Grenade.GRAV * d * d / (2.0 * pow(cos(ang), 2.0) * drop))
	var dir := Vector3(flat.x, 0, flat.y).normalized()
	if speed > FLARE_THROW or not game.clear_line(eye_pos(), eye_pos() + (dir + Vector3(0, tan(ang), 0)).normalized() * 6.0):
		return false
	nade_id = "flare"
	equip_nade("flare")
	_cooldown = 0.0
	yaw = atan2(-dir.x, -dir.z)
	pitch = ang - 0.16
	throw_grenade(speed / FLARE_THROW)
	if _throw_in >= 0.0:
		game.radio(self, "war_fire_in_the_hole", "Вызываю крейсер!")
	return _throw_in >= 0.0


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
		at = _aim_point()
		at += target.velocity * (global_position.distance_to(at) / Rocket.SPEED if slot == Weapons.Slot.HEAVY else 0.05)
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
	elif job == Job.COVER and _arrived():
		at = _threat_pos() + Vector3(0, 1.4, 0)
		_err = Vector2.ZERO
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


## Куда целиться. Щит «Бастиона» кончается у пояса: умный бот бьёт под него.
func _aim_point() -> Vector3:
	if target.tank:
		return target.tank.center()
	if cfg.wit > 0.3 and target.shield_faces(global_position):
		return target.global_position + Vector3(0, 0.3 if target.crouched else 0.7, 0)
	return target.model.head_pos() if _head else target.chest_pos() + Vector3(0, 0.1, 0)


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
	_pick_heavy()
	if not target_seen or game.frozen():
		zoom = 0 if not target_seen else zoom
		if slot != Weapons.Slot.HEAVY:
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
	# В чужой купол стреляем только издалека, из своего не стреляем вовсе.
	var dome := _dome_ahead()
	if dome and (dome.team == team or global_position.distance_to(dome.global_position) < 13.0):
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
	var goal_pt := _aim_point()
	var off := rad_to_deg(forward().angle_to(goal_pt - eye_pos()))
	var tol: float = rad_to_deg(atan(0.42 / maxf(dist, 1.0))) + cfg.err * 0.75 + 0.35
	if d.has("rocket"):
		# Вплотную задело бы самого
		if dist < 10.0:
			return
		tol += 3.0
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


func _rocket_left() -> bool:
	var it: Weapons.Item = items.get(Weapons.Slot.HEAVY)
	return it != null and it.ammo + it.reserve > 0


## Гранатомёт достаём только против танка. После выстрела дозаряжаем, если танк где-то рядом.
func _pick_heavy() -> void:
	var foe := target != null and target.tank != null and _rocket_left()
	if foe and target_seen:
		var d := global_position.distance_to(target.global_position)
		if slot != Weapons.Slot.HEAVY and reload_left <= 0.0 and _throw_in < 0.0 and d > 11.0 and d < 80.0:
			equip(Weapons.Slot.HEAVY)
			return
		if d > 11.0:
			return
	if slot == Weapons.Slot.HEAVY:
		if foe and item().ammo == 0:
			start_reload()
		else:
			equip_best()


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
	path = NavigationServer3D.map_get_path(_nav(), global_position, goal, true)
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
	if not _arrived():
		_repath -= delta
		if _repath <= 0.0:
			_find_path()
		while path_i < path.size() - 1 and Vector2(path[path_i].x - global_position.x, path[path_i].z - global_position.z).length() < 0.5:
			path_i += 1
		if path_i < path.size():
			move = path[path_i] - global_position
			move.y = 0.0
			move = move.normalized()

	if job == Job.COVER:
		want_crouch = _arrived() and reload_left > 0.0
	elif target_seen and slot != Weapons.Slot.KNIFE:
		move = _combat_move(delta, move)
	elif target_seen:
		move = target.global_position - global_position
		move.y = 0.0
		move = move.normalized()
	elif team == Game.T and job == Job.ROUTE and route_i >= 1 and game.mode == Game.MODE_BOMB and not has_bomb:
		# Подход к точке: крадёмся, если рядом слышали врага.
		want_walk = game.now - sound_time < 1.5 and cfg.err < 3.5

	# Танк обходим, а от едущего вражеского отскакиваем.
	for t in game.tanks:
		var off := global_position - t.global_position
		off.y = 0.0
		var foe := t.team != team and t.driver != null
		var r := 8.0 if foe else 4.2
		if t != _ride and t.visible and off.length() < r and off.length() > 0.1 and (foe or move.dot(off) < 0.0):
			var side := Vector3(-t.global_basis.z.z, 0, t.global_basis.z.x)
			side *= 1.0 if side.dot(off) >= 0.0 else -1.0
			move = (move * 0.6 + side + off / off.length() * 0.4).normalized()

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
	var dome := _dome_ahead()
	if dome:
		if dome.team == team and dome.has(global_position):
			return side * _strafe * 0.4        # под своим куполом ждём
		if dist < 18.0:
			return fwd                         # сквозь чужой проходим и бьём внутри
	if shield_up():
		# Со щитом идём прямо на врага и не подставляем бок.
		return fwd * (0.7 if dist > 6.0 else 0.0) + side * _strafe * 0.25
	if cfg.wit > 0.3 and dist < 16.0 and target.shield_faces(global_position):
		return (side * (1.0 if index % 2 == 0 else -1.0) + fwd * 0.25).normalized()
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


# --- Танк ------------------------------------------------------------------------------

func _drop_ride() -> void:
	if _ride and _ride.claim == self:
		_ride.claim = null
	_ride = null


## Сесть в свободный танк у базы. true — пока заняты этим.
func _board() -> bool:
	if _ride == null:
		if game.now < _ride_t or game.tanks.is_empty() or target_seen:
			return false
		_ride_t = game.now + randf_range(0.8, 1.6)
		for t in game.tanks:
			if t.free_for(self) and t.global_position.distance_to(global_position) < 34.0:
				_ride = t
				t.claim = self
				job = Job.GOTO
				_next = Vector3.INF
				_go(t.global_position)
				break
		if _ride == null:
			return false
		_ride_t = game.now + 14.0
	if game.now > _ride_t or not _ride.free_for(self):
		_drop_ride()
		_zone = null
		_ride_t = game.now + 10.0
		return false
	if _ride.open_for(self):
		_ride.enter(self)
	return true


func on_tank() -> void:
	_ride = null
	path = PackedVector3Array()
	job = Job.IDLE
	_zone = null
	_next = Vector3.INF
	_back = 0.0
	_stuck_t = 0.0
	_stuck_pos = global_position


func _tank_there(slack := 4.0) -> bool:
	var e := path[path.size() - 1] if not path.is_empty() else goal
	return Vector2(e.x - global_position.x, e.z - global_position.z).length() < slack


func _decide_tank() -> void:
	if NavigationServer3D.map_get_iteration_id(_nav()) == 0 or game.zones == null:
		return
	# Подбит — на ремонт к своей базе
	if job == Job.COVER:
		if tank.hp > Tank.HP * 0.8:
			job = Job.IDLE
		return
	if tank.hp < Tank.HP * 0.35 and cfg.wit > 0.3:
		job = Job.COVER
		_go(_on_nav(tank.home.origin))
		return
	if _zone == null or game.now >= _zone_t:
		_zone_t = game.now + randf_range(6.0, 10.0)
		var z := _pick_zone()
		if z != _zone or job == Job.IDLE:
			_zone = z
			job = Job.GOTO
			_go(_on_nav(z.center))
	elif _tank_there():
		job = Job.HOLD


func _tank_gun(delta: float) -> void:
	tank.want_shell = false
	tank.want_mg = false
	yaw = tank.gun_yaw()
	pitch = 0.0
	var from := tank.gun_pos()
	var armored := target_seen and target and target.tank != null
	if not target_seen or target == null:
		if target and game.now - last_time < 4.0:
			tank.aim = last_pos + Vector3(0, 1.0, 0)
		elif game.now - sound_time < 3.0:
			tank.aim = sound_pos + Vector3(0, 1.0, 0)
		else:
			tank.aim = from - tank.global_basis.z * 30.0
		return
	var at := target.tank.center() if armored else target.global_position + Vector3(0, 0.9, 0)
	var dist := from.distance_to(at)
	_err_t -= delta
	if _err_t <= 0.0:
		_err_t = randf_range(0.5, 1.1)
		var a := randf() * TAU
		_err_goal = Vector2(cos(a), sin(a) * 0.5) * sqrt(randf()) * cfg.err * 0.9
	_err = _err.lerp(_err_goal, 1.0 - exp(-4.0 * delta))
	at += target.velocity * dist / Tank.SHELL_SPEED
	var dir := (at - from).rotated(Vector3.UP, deg_to_rad(_err.x)) + Vector3(0, dist * tan(deg_to_rad(_err.y)), 0)
	tank.aim = from + dir
	if game.now - seen_at < _react * 1.5 or _dome_ahead():
		return
	var off := rad_to_deg(tank.gun_dir().angle_to(dir))
	tank.want_shell = off < 1.2 and dist > 7.0 and dist < 110.0
	# Пулемёт очередями, пока пушка заряжается
	tank.want_mg = not armored and off < 3.0 and dist < 60.0 and fmod(game.now + index * 0.7, 1.5) < 0.8


func _tank_drive(delta: float) -> void:
	tank.throttle = 0.0
	tank.steer = 0.0
	if game.frozen():
		return
	if _back > 0.0:
		_back -= delta
		tank.throttle = -1.0
		tank.steer = _strafe
		return
	_repath -= delta
	if _repath <= 0.0 and job != Job.IDLE:
		_find_path()
	if path.is_empty() or _tank_there(3.0):
		return
	# Танк на танк бьёмся с места, пехоту подпускать нельзя: держим ход
	if target_seen and target and job != Job.COVER:
		var d := global_position.distance_to(target.global_position)
		if target.tank and d < 75.0 or not target.tank and d < 32.0 and d > 14.0 and fmod(game.now + index * 2.0, 6.0) < 3.5:
			_stuck_t = 0.0
			_stuck_pos = global_position
			return
	while path_i < path.size() - 1 and Vector2(path[path_i].x - global_position.x, path[path_i].z - global_position.z).length() < 2.6:
		path_i += 1
	var to := path[path_i] - global_position
	var fwd := -tank.global_basis.z
	var off := wrapf(atan2(-to.x, -to.z) - atan2(-fwd.x, -fwd.z), -PI, PI)
	tank.steer = clampf(off * 2.5, -1.0, 1.0)
	tank.throttle = 1.0 if absf(off) < 0.5 else 0.45 if absf(off) < 1.0 else 0.0
	_stuck_t += delta
	if _stuck_t > 2.0:
		if global_position.distance_to(_stuck_pos) < 0.7 and absf(off) < 1.0:
			_back = randf_range(1.0, 1.8)
			_strafe = [-1.0, 1.0].pick_random()
		_stuck_t = 0.0
		_stuck_pos = global_position
