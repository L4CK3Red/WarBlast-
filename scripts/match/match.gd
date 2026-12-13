class_name Match
extends Node3D
## Правила матча: раунды, счёт, экономика, стрельба, гранаты, звуковые события.

enum Phase {FREEZE, LIVE, END, OVER}

const FREEZE_TIME := 6.0
const ROUND_TIME := 110.0
const BUY_TIME := 18.0
const END_TIME := 5.5
const TDM_TIME := 480.0
const RESPAWN := 3.0
const MAX_MONEY := 16000
const START_MONEY := 800
const WIN_MONEY := 3250
const LOSS_MONEY := 1400
const LOSS_STEP := 500
const NAMES := [
	["Гром", "Лис", "Шило", "Кабан", "Туман", "Барс", "Резкий", "Филин", "Штык", "Клещ"],
	["Сокол", "Вектор", "Ясень", "Маяк", "Рубин", "Север", "Атлас", "Заслон", "Байкал", "Квант"],
]

signal exit_requested
signal restart_requested

var map: MapBase
var hud: Hud
var fx: Fx
var bomb: Bomb
var spectator: Spectator
var player: Player
var actors: Array[Actor] = []
var mode := Game.MODE_BOMB
var phase := Phase.FREEZE
var now := 0.0
var time_left := 0.0
var phase_time := 0.0
var round_no := 0
var score := [0, 0]
var losses := [0, 0]
var wins_needed := 7
var swapped := false
## План атаки на раунд: точка и секунда, когда группа идёт в наступление.
var plan := {site = "A", go = 20.0}
var contacts := {}                       # команда → [{pos, time, site}]
var smokes := []                         # [{pos, from, until}]
var pickups: Array[Pickup] = []
var autoplay := false                    # все десять — боты (для проверки)
var last_winner := -1
var _respawns := {}
var _radio_at := 0.0


func start() -> void:
	mode = Game.setup.mode
	var cfg: Dictionary = Game.LENGTHS[Game.setup.length]
	wins_needed = cfg.wins if mode == Game.MODE_BOMB else cfg.frags
	map = load(Game.MAPS[Game.setup.map].script).new()
	add_child(map)
	map.setup(true)
	fx = Fx.new()
	add_child(fx)
	bomb = Bomb.new()
	add_child(bomb)
	bomb.game = self
	spectator = Spectator.new()
	spectator.game = self
	add_child(spectator)

	var my_team: int = Game.setup.team
	if my_team < 0 or my_team > 1:
		my_team = randi() % 2
	var names := [NAMES[0].duplicate(), NAMES[1].duplicate()]
	names[0].shuffle()
	names[1].shuffle()
	for team in 2:
		for i in 5:
			var a: Actor
			if team == my_team and i == 0 and not autoplay:
				player = Player.new()
				a = player
				a.display_name = Game.opts.name
				a.is_player = true
			else:
				a = Bot.new()
				a.display_name = names[team][i]
			a.team = team
			a.index = i
			a.voice = i % 2
			a.game = self
			add_child(a)
			actors.append(a)

	hud = Hud.new()
	hud.game = self
	add_child(hud)
	Sfx.ambient(map.ambient_file)
	if mode == Game.MODE_TDM:
		_start_tdm()
	else:
		_next_round()


func team_of(t: int) -> Array[Actor]:
	return actors.filter(func(a): return a.team == t)


func alive_of(t: int) -> Array[Actor]:
	return actors.filter(func(a): return a.team == t and a.alive)


func frozen() -> bool:
	return phase == Phase.FREEZE or phase == Phase.OVER


func can_buy(a: Actor) -> bool:
	if not a.alive or phase == Phase.OVER or phase == Phase.END:
		return false
	if mode == Game.MODE_TDM:
		return true
	if phase == Phase.LIVE and phase_time > BUY_TIME:
		return false
	return a.global_position.distance_to(map.spawns[a.team][2]) < 14.0


# --- Раунды -------------------------------------------------------------------

func _next_round() -> void:
	round_no += 1
	if round_no == wins_needed and not swapped:
		_swap_sides()
	phase = Phase.FREEZE
	phase_time = 0.0
	time_left = FREEZE_TIME
	contacts.clear()
	smokes.clear()
	for p in pickups:
		p.queue_free()
	pickups.clear()
	for g in get_children():
		if g is Grenade:
			g.queue_free()
	fx.clear()
	bomb.reset()
	plan = {site = ["A", "B"].pick_random(), go = randf_range(14.0, 32.0)}
	for team in 2:
		var pts: Array = map.spawns[team].slice(0, 5)
		pts.shuffle()
		var list := team_of(team)
		for i in list.size():
			if not list[i].alive:
				list[i].strip()
			list[i].has_bomb = false
			list[i].spawn(pts[i], map.spawn_look[team])
	bomb.carry(team_of(Game.T).pick_random())
	for a in actors:
		a.on_round_start()
	hud.new_round()
	spectator.stop()
	if player == null:
		return
	if round_no == 1:
		Sfx.announce("prepare_yourself")
	elif score[0] == wins_needed - 1 or score[1] == wins_needed - 1:
		Sfx.announce("final_round")


func _swap_sides() -> void:
	swapped = true
	for a in actors:
		a.team = 1 - a.team
		a.strip()
		a.money = START_MONEY
	score.reverse()
	losses = [0, 0]
	hud.hint("Смена сторон")


func _physics_process(delta: float) -> void:
	if hud == null:
		return
	now += delta
	phase_time += delta
	time_left -= delta
	for a in actors:
		a.tick(delta)
	smokes = smokes.filter(func(s): return s.until > now)
	_tick_pickups()
	match phase:
		Phase.FREEZE:
			if time_left <= 0.0:
				phase = Phase.LIVE
				phase_time = 0.0
				time_left = ROUND_TIME
				if player:
					Sfx.ui("round_start")
					var mates := alive_of(player.team).filter(func(a): return not a.is_player)
					if not mates.is_empty():
						radio(mates.pick_random(), "war_go_go_go", "Пошли, пошли!", true)
		Phase.LIVE:
			if mode == Game.MODE_TDM:
				_tick_tdm()
			elif bomb.state != Bomb.State.PLANTED and time_left <= 0.0:
				end_round(Game.CT, "Время вышло")
		Phase.END:
			if time_left <= 0.0:
				_next_round()


func end_round(winner: int, reason: String) -> void:
	if phase != Phase.LIVE:
		return
	phase = Phase.END
	phase_time = 0.0
	time_left = END_TIME
	last_winner = winner
	score[winner] += 1
	losses[winner] = maxi(losses[winner] - 1, 0)
	losses[1 - winner] = mini(losses[1 - winner] + 1, 5)
	for a in actors:
		var gain: int = WIN_MONEY if a.team == winner else LOSS_MONEY + LOSS_STEP * (losses[a.team] - 1)
		a.money = mini(a.money + gain, MAX_MONEY)
	hud.round_result(winner, reason)
	if player:
		Sfx.ui("round_win" if player.team == winner else "round_lose")
	if score[winner] >= wins_needed:
		_finish(winner)


func _finish(winner: int) -> void:
	phase = Phase.OVER
	last_winner = winner
	var won: bool = player != null and player.team == winner
	if player:
		Sfx.ui("match_end" if won else "round_lose")
		Sfx.announce("you_win" if won else "you_lose")
	hud.match_over(winner)


func _check_wipe() -> void:
	if phase != Phase.LIVE or mode == Game.MODE_TDM:
		return
	if alive_of(Game.CT).is_empty():
		end_round(Game.T, "Спецназ уничтожен")
	elif alive_of(Game.T).is_empty() and bomb.state != Bomb.State.PLANTED:
		end_round(Game.CT, "Рейдеры уничтожены")


# --- Командный бой ---------------------------------------------------------------

func _start_tdm() -> void:
	phase = Phase.LIVE
	time_left = TDM_TIME
	for a in actors:
		_tdm_spawn(a)
		a.on_round_start()
	hud.new_round()
	spectator.stop()
	if player:
		Sfx.announce("deathmatch")


## Точка возрождения: подальше от врагов, поближе к своим.
func _tdm_spawn(a: Actor) -> void:
	var pts: Array = map.spawns[a.team].duplicate()
	for z in ["A", "B", "mid"]:
		for h in map.holds[z]:
			pts.append(h[0])
	var best: Vector3 = pts[0]
	var best_score := -INF
	for p: Vector3 in pts:
		var s := randf() * 12.0
		for o in actors:
			if o == a or not o.alive:
				continue
			var d := o.global_position.distance_to(p)
			if o.team != a.team:
				s += minf(d, 34.0) * 1.2
			elif d < 2.0:
				s -= 60.0
			else:
				s -= minf(d, 40.0) * 0.25
		if s > best_score:
			best_score = s
			best = p
	a.money = MAX_MONEY
	a.spawn(best, Vector3.ZERO)
	a.protected_until = now + 1.5


func _tick_tdm() -> void:
	for a: Actor in _respawns.keys():
		if _respawns[a] <= now:
			_respawns.erase(a)
			_tdm_spawn(a)
			a.on_round_start()
			if a.is_player:
				spectator.stop()
	if time_left <= 0.0:
		_finish(Game.T if score[0] > score[1] else Game.CT)


func respawn_in(a: Actor) -> float:
	return maxf(0.0, _respawns.get(a, now) - now)


# --- Бомба -------------------------------------------------------------------

func bomb_planted() -> void:
	hud.hint("Бомба установлена на точке " + bomb.site)
	Sfx.ui("planted")
	if player == null:
		return
	var t := create_tween()
	t.tween_interval(0.7)
	t.tween_callback(func():
		if phase == Phase.LIVE:
			Sfx.voice("hurry_up" if player.team == Game.CT else "war_cover_me", 1))


func bomb_defused(by: Actor) -> void:
	by.money = mini(by.money + 300, MAX_MONEY)
	Sfx.ui("defused")
	end_round(Game.CT, by.display_name + " обезвредил бомбу" if not by.is_player else "Бомба обезврежена")


func bomb_exploded() -> void:
	var p := bomb.global_position
	Sfx.at("explosion", p, 6.0, 200.0)
	fx.explosion(p + Vector3(0, 1, 0), 14.0)
	hud.shake(1.0)
	end_round(Game.T, "Бомба взорвана")
	for a in actors:
		var d := a.global_position.distance_to(p)
		if a.alive and d < 24.0:
			a.hurt(500.0 * (1.0 - d / 24.0), null, "bomb", "blast", p)


# --- Стрельба и урон --------------------------------------------------------------

func ray_world(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func clear_line(from: Vector3, to: Vector3) -> bool:
	return ray_world(from, to).is_empty()


func fire(a: Actor, d: Dictionary, spread: float) -> void:
	var from := a.eye_pos()
	var view := a.view_basis()
	var muzzle := a.muzzle()
	var hits := {}
	for i: int in d.pellets:
		var r := deg_to_rad(spread) * sqrt(randf())
		var ang := randf() * TAU
		var dir := (view * Vector3(tan(r) * cos(ang), tan(r) * sin(ang), -1.0)).normalized()
		var end := from + dir * 160.0
		var w := ray_world(from, end)
		var dist := 160.0
		if not w.is_empty():
			end = w.position
			dist = from.distance_to(end)
		var victim: Actor = null
		var zone := ""
		for o in actors:
			if o == a or not o.alive or o.team == a.team:
				continue
			var h := o.ray_hit(from, dir)
			if not h.is_empty() and h.dist < dist:
				dist = h.dist
				victim = o
				zone = h.zone
		if victim:
			end = from + dir * dist
			var mult: float = {head = 4.0, body = 1.0, legs = 0.75}[zone]
			if d.pellets > 1 and zone == "head":
				mult = 2.0
			fx.blood(end, -dir, zone == "head")
			victim.hurt(d.dmg * pow(d.fall, dist / 10.0) * mult, a, a.cur_id(), zone, from)
			if not hits.has(victim) or zone == "head":
				hits[victim] = zone
		elif not w.is_empty():
			fx.impact(end, w.normal)
		if i % 2 == 0:
			fx.tracer(muzzle, end, a.team)
	Sfx.at(d.sound, muzzle, -4.0 if a.is_player else 0.0, 110.0, 0.04)
	noise(a, from, 60.0, true)
	for v: Actor in hits:
		Sfx.at("headshot" if hits[v] == "head" else "hit", v.chest_pos(), 0.0, 45.0)
		if a.is_player:
			hud.hitmark(hits[v] == "head", not v.alive)
			Sfx.ui("hitmark")


func stab(a: Actor) -> void:
	var from := a.eye_pos()
	var dir := a.forward()
	var best: Actor = null
	var bd := 2.1
	for o in actors:
		if o == a or not o.alive or o.team == a.team:
			continue
		var to := o.chest_pos() - from
		if to.length() < bd and dir.angle_to(to) < 0.75 and clear_line(from, o.chest_pos()):
			bd = to.length()
			best = o
	if best:
		var back := best.forward().dot(dir) > 0.5
		Sfx.at("knife_hit", best.chest_pos(), 0.0, 25.0)
		fx.blood(best.chest_pos(), -dir, back)
		best.hurt(160.0 if back else 42.0, a, "knife", "body", from)
		if a.is_player:
			hud.hitmark(false, not best.alive)
	else:
		var w := ray_world(from, from + dir * 1.7)
		if not w.is_empty():
			fx.impact(w.position, w.normal)


func actor_died(v: Actor, by: Actor, weapon: String, head: bool) -> void:
	v.deaths += 1
	if v.has_bomb:
		bomb.drop(v)
	if mode == Game.MODE_BOMB:
		for s in [Weapons.Slot.PRIMARY, Weapons.Slot.PISTOL]:
			if v.items.has(s) and (s == Weapons.Slot.PRIMARY or v.items[s].id == "kobra"):
				drop_item(v, v.items[s])
				v.items.erase(s)
				break
	var helper: Actor = null
	if by and by.team != v.team:
		by.kills += 1
		by.round_kills += 1
		by.money = mini(by.money + int(Weapons.DB.get(weapon, {}).get("reward", 300)), MAX_MONEY)
		for h: Actor in v.damage_from:
			if h != by and h.team != v.team and v.damage_from[h] >= 40.0:
				h.assists += 1
				helper = h
				break
	hud.kill(by, v, weapon, head, helper)
	if by and by.is_player and by != v:
		Sfx.ui("kill")
		if by.round_kills == 3 and mode == Game.MODE_BOMB:
			Sfx.announce("multi_kill")
	elif by and not by.is_player and randf() < 0.25:
		radio(by, "war_target_destroyed", "Минус один!")
	if v.is_player:
		spectator.begin(v, by)
	if mode == Game.MODE_TDM and phase == Phase.LIVE:
		_respawns[v] = now + RESPAWN
		if by and by.team != v.team:
			score[by.team] += 1
			if score[by.team] >= wins_needed:
				_finish(by.team)
	_check_wipe()


func explode(pos: Vector3, radius: float, dmg: float, by: Actor, weapon: String) -> void:
	fx.explosion(pos, radius * 0.8)
	Sfx.at("he", pos, 2.0, 110.0)
	noise(by, pos, 50.0)
	for a in actors:
		if not a.alive or (a.team == by.team and a != by):
			continue
		var d := a.chest_pos().distance_to(pos)
		if d < radius and clear_line(pos + Vector3(0, 0.2, 0), a.chest_pos()):
			a.hurt(dmg * (1.0 - pow(d / radius, 1.5)), by, weapon, "body", pos)
			if by.is_player and a != by:
				hud.hitmark(false, not a.alive)
	if player and player.alive:
		hud.shake(clampf(1.0 - player.global_position.distance_to(pos) / 18.0, 0.0, 0.6))


func flash(pos: Vector3, by: Actor) -> void:
	fx.flash_pop(pos)
	Sfx.at("flash", pos, 2.0, 90.0)
	noise(by, pos, 40.0)
	for a in actors:
		if not a.alive or (a.team == by.team and a != by):
			continue
		var to := pos - a.eye_pos()
		if to.length() > 26.0 or not clear_line(pos, a.eye_pos()) or smoke_between(pos, a.eye_pos()):
			continue
		var facing := clampf(a.forward().dot(to.normalized()), -0.4, 0.6)
		var power := clampf(1.15 - to.length() / 30.0, 0.0, 1.0) * remap(facing, -0.4, 0.6, 0.12, 1.0)
		if power > 0.1:
			a.flashed(power * 3.6)


func add_smoke(pos: Vector3) -> void:
	smokes.append({pos = pos + Vector3(0, 1.1, 0), until = now + Grenade.SMOKE_LIFE, from = now + 0.6})
	fx.smoke_cloud(pos, Grenade.SMOKE_RADIUS, Grenade.SMOKE_LIFE)
	Sfx.at("smoke", pos, 0.0, 40.0)


func smoke_between(a: Vector3, b: Vector3) -> bool:
	for s in smokes:
		if s.from < now and Geometry3D.get_closest_point_to_segment(s.pos, a, b).distance_to(s.pos) < Grenade.SMOKE_RADIUS * 0.72:
			return true
	return false


func throw_nade(a: Actor, kind: String, vel: Vector3) -> void:
	var g := Grenade.new()
	g.kind = kind
	g.game = self
	g.thrower = a
	g.vel = vel
	add_child(g)
	g.global_position = a.eye_pos() + a.forward() * 0.35


# --- Предметы -------------------------------------------------------------------

func drop_item(a: Actor, it: Weapons.Item, far := false) -> void:
	var p := Pickup.new()
	p.game = self
	p.item = it
	add_child(p)
	p.global_position = a.global_position + Vector3(0, 1.1, 0)
	p.rotation.y = randf() * TAU
	p.toss(a.forward() * (5.0 if far else 1.2) + Vector3(0, 2, 0))
	pickups.append(p)


func _tick_pickups() -> void:
	for p: Pickup in pickups.duplicate():
		if p.age < 0.9:
			continue
		for a in actors:
			if a.alive and not a.items.has(p.item.def.slot) and a.global_position.distance_to(p.global_position) < 1.2:
				a.give(p.item, a.slot != Weapons.Slot.BOMB and a.use_kind == "")
				Sfx.at("pickup", p.global_position, 0.0, 12.0)
				remove_pickup(p)
				break


func remove_pickup(p: Pickup) -> void:
	pickups.erase(p)
	p.queue_free()


## Покупка. Возвращает пустую строку или причину отказа.
func buy(a: Actor, id: String) -> String:
	if not can_buy(a):
		return "Закупка закрыта"
	var d := Weapons.info(id)
	if a.money < d.price:
		return "Не хватает денег"
	match id:
		"armor":
			if a.armor >= 100.0:
				return "Уже есть"
			a.armor = 100.0
		"helmet":
			if a.armor >= 100.0 and a.helmet:
				return "Уже есть"
			a.armor = 100.0
			a.helmet = true
		"kit":
			if a.team != Game.CT or mode == Game.MODE_TDM:
				return "Нужен только спецназу"
			if a.kit:
				return "Уже есть"
			a.kit = true
		"he", "flash", "smoke":
			if a.nades[id] >= d.max:
				return "Больше не унести"
			a.nades[id] += 1
		_:
			if a.items.has(d.slot) and a.items[d.slot].id == id:
				return "Уже есть"
			var old := a.give(Weapons.Item.new(id))
			if old and old.id != "shmel" and mode == Game.MODE_BOMB:
				drop_item(a, old, true)
	a.money -= d.price
	return ""


# --- Слух и рация ------------------------------------------------------------------

func noise(by: Actor, pos: Vector3, radius: float, shot := false) -> void:
	for a in actors:
		if a is Bot and a.alive and a.team != by.team:
			a.hear(pos, radius, shot)
	if shot:
		by.last_shot = now


## Боты одной команды делятся увиденным.
func report(a: Actor, pos: Vector3) -> void:
	var l: Array = contacts.get_or_add(a.team, [])
	l.append({pos = pos, time = now, site = near_site(pos)})
	if l.size() > 24:
		l.pop_front()


func near_site(pos: Vector3) -> String:
	var best := ""
	var bd := 24.0
	for s: String in map.sites:
		var d := pos.distance_to(map.sites[s].center)
		if d < bd:
			bd = d
			best = s
	return best


func recent_contacts(team: int, site: String, window: float) -> int:
	var n := 0
	for c in contacts.get(team, []):
		if c.site == site and now - c.time < window:
			n += 1
	return n


func radio(a: Actor, line: String, text: String, force := false) -> void:
	if player == null or a.team != player.team or (now < _radio_at and not force):
		return
	_radio_at = now + 5.0
	Sfx.voice(line, a.voice)
	hud.radio_line(a, text)
