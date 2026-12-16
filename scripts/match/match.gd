class_name Match
extends Node3D
## Правила матча: раунды, счёт, экономика, стрельба, гранаты, звуковые события.

enum Phase {FREEZE, LIVE, END, OVER}

const FREEZE_TIME := 6.0
const ROUND_TIME := 110.0
const BUY_TIME := 18.0
const END_TIME := 5.5
const TDM_TIME := 480.0
const BUY_RADIUS := 9.0                 # зона закупки у своей базы
const ZONES_TIME := 720.0
const RESPAWN := 3.0
const BATTLE_TIME := 1200.0
const BATTLE_RESPAWN := 5.0
const BATTLE_SIZE := 15                  # бойцов в команде в большой битве
## Классы ботов в большой битве по номеру бойца: шесть штурмовиков, три медика, четыре инженера, два снайпера
const ROLE_MIX := [0, 2, 1, 3, 0, 2, 0, 1, 0, 2, 3, 0, 1, 2, 0]
const ZOMBIE_BREAK := 10.0               # пауза между волнами зомби
const ZOMBIE_FIRST := 6.0                # до первой волны
const CORPSE_TIME := 8.0                 # сколько лежит убитый зомби
const FLARE_PAUSE := 180.0               # через сколько секунд снова дают флаер в режимах с возрождением
const MAX_MONEY := 16000
const START_MONEY := 800
const WIN_MONEY := 3250
const LOSS_MONEY := 1400
const LOSS_STEP := 500
const NAMES := [
	["Гром", "Лис", "Шило", "Кабан", "Туман", "Барс", "Резкий", "Филин", "Штык", "Клещ", "Ржавый", "Коготь", "Жук", "Вихрь", "Сыч", "Крот"],
	["Сокол", "Вектор", "Ясень", "Маяк", "Рубин", "Север", "Атлас", "Заслон", "Байкал", "Квант", "Буран", "Гранит", "Рысь", "Витязь", "Полюс", "Кедр"],
]

signal exit_requested
signal restart_requested

var map: MapBase
var hud: Hud
var fx: Fx
var bomb: Bomb
var zones: Zones                         # в захвате точек и большой битве, иначе null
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
## План атаки на раунд: точка, на которую идёт группа.
var plan := {site = "A"}
var contacts := {}                       # команда → [{pos, time, site}]
var smokes := []                         # [{pos, from, until}]
var pickups: Array[Pickup] = []
var domes: Array[Dome] = []
var strikes: Array[Cruiser] = []         # крейсеры на орбите
var stations: Array[Station] = []         # аптечки, ящики и датчики
var weather: Weather                     # null в ясную погоду
var tanks: Array[Tank] = []              # танки обеих команд, если они есть на карте
var flaks: Array[Flak] = []              # зенитки на базах
var wave := 0                            # номер идущей волны зомби
var zombies_left := 0                    # зомби волны, которые ещё не вышли
var wave_break := 0.0                    # сколько ещё до следующей волны
var _spawn_t := 0.0
var _zombie_no := 0
var _corpses: Array[Actor] = []
var _bot_flare := [0.0, 0.0]             # когда боты команды снова могут взять флаер
var autoplay := false                    # все десять — боты (для проверки)
var last_winner := -1
var benched: Player                      # игрок, пока он наблюдает за боем
var _stand_in: Bot                       # бот, который играет вместо него
var _respawns := {}
var _radio_at := 0.0
var _buy_ring: MeshInstance3D


func start() -> void:
	mode = Game.setup.mode
	# В большой битве втрое больше бойцов, поэтому считаем их реже
	Engine.physics_ticks_per_second = 80 if battle() else 120
	var cfg: Dictionary = Game.LENGTHS[Game.setup.length]
	wins_needed = [cfg.wins, cfg.frags, cfg.points, cfg.tickets, cfg.waves][mode]
	map = load(Game.MAPS[Game.setup.map].script).new()
	add_child(map)
	map.setup(true)
	for b in map.breakables:
		b.game = self
	for c in map.vehicles:
		c.game = self
	var zonal := mode in [Game.MODE_ZONES, Game.MODE_BATTLE]
	if zonal:
		map.use_zones()
	if Game.setup.weather > 0:
		weather = Weather.new()
		weather.game = self
		add_child(weather)
	fx = Fx.new()
	add_child(fx)
	bomb = Bomb.new()
	add_child(bomb)
	bomb.game = self
	spectator = Spectator.new()
	spectator.game = self
	add_child(spectator)

	var my_team: int = Game.setup.team
	if zombie():
		my_team = Game.CT  # зомби всегда по другую сторону
	elif my_team < 0 or my_team > 1:
		my_team = randi() % 2
	var names := [NAMES[0].duplicate(), NAMES[1].duplicate()]
	names[0].shuffle()
	names[1].shuffle()
	for team in 2:
		for i in (0 if zombie() and team == Game.T else team_size()):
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
			if battle():
				a.role = Game.setup.get("role", 0) if a.is_player else ROLE_MIX[i % ROLE_MIX.size()]
			add_child(a)
			actors.append(a)

	if zonal:
		zones = Zones.new()
		zones.game = self
		add_child(zones)
		zones.setup()
	for team in 2:
		for p: Vector3 in map.flak[team]:
			var gun := Flak.new()
			gun.game = self
			gun.team = team
			gun.position = p
			add_child(gun)
			gun.setup()
			flaks.append(gun)
		for p: Array in map.tanks[team]:
			var t := Tank.new()
			t.game = self
			t.team = team
			t.index = tanks.size() % 2
			add_child(t)
			t.setup(p[0], p[1])
			tanks.append(t)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	Sfx.ambient(map.ambient_file)
	if arcade():
		_start_arcade()
	else:
		_next_round()


## Режимы с возрождением и бесплатным магазином.
func arcade() -> bool:
	return mode != Game.MODE_BOMB


func battle() -> bool:
	return mode == Game.MODE_BATTLE


func zombie() -> bool:
	return mode == Game.MODE_ZOMBIE


func team_size() -> int:
	return BATTLE_SIZE if battle() else 5


func team_of(t: int) -> Array[Actor]:
	return actors.filter(func(a): return a.team == t)


func alive_of(t: int) -> Array[Actor]:
	return actors.filter(func(a): return a.team == t and a.alive)


func frozen() -> bool:
	return phase == Phase.FREEZE or phase == Phase.OVER


func can_buy(a: Actor) -> bool:
	if not a.alive or a.tank or phase == Phase.OVER or phase == Phase.END:
		return false
	if arcade():
		# Возродился вдали от базы — можно закупиться, не отходя от места.
		return in_buy_zone(a) or a.global_position.distance_to(a.spawn_pos) < 4.0
	if phase == Phase.LIVE and phase_time > BUY_TIME:
		return false
	return in_buy_zone(a)


func in_buy_zone(a: Actor) -> bool:
	return a.global_position.distance_to(map.spawns[a.team][2]) < BUY_RADIUS


## Зелёное кольцо вокруг своей базы.
func _show_buy_zone() -> void:
	if player == null:
		return
	if _buy_ring == null:
		_buy_ring = MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = BUY_RADIUS - 0.08
		t.outer_radius = BUY_RADIUS + 0.08
		t.rings = 72
		t.ring_segments = 6
		_buy_ring.mesh = t
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color("6fe39a")
		_buy_ring.material_override = m
		_buy_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_buy_ring)
	_buy_ring.position = map.spawns[player.team][2] + Vector3(0, 0.03, 0)


# --- Наблюдатель ----------------------------------------------------------------

## Ctrl+F: игрок уходит в наблюдатели, за него играет бот. Повторно — возвращается на место бота.
func toggle_observe() -> void:
	if phase == Phase.OVER or autoplay:
		return
	if player:
		hud.toggle_buy(false)
		if _stand_in == null:
			_stand_in = Bot.new()
			_stand_in.display_name = player.display_name + " (бот)"
			_stand_in.index = player.index
			_stand_in.voice = player.voice
			_stand_in.team = player.team
			_stand_in.game = self
			add_child(_stand_in)
		benched = player
		player = null
		_replace(benched, _stand_in)
		if _buy_ring:
			_buy_ring.hide()
		spectator.observe_begin(benched)
	else:
		player = benched
		benched = null
		spectator.observe = false
		_replace(_stand_in, player)
		_show_buy_zone()
		_buy_ring.show()
		if player.alive:
			spectator.stop()
		else:
			spectator.target = null
	for a in actors:
		a.panel.set_side(side_of(a.team))
	hud.observe_changed()


func _replace(from: Actor, to: Actor) -> void:
	actors[actors.find(from)] = to
	to.take_over(from)
	if _respawns.has(from):
		_respawns[to] = _respawns[from]
		_respawns.erase(from)
	if bomb.planter == from:
		bomb.planter = to
	for s in strikes:
		if s.by == from:
			s.by = to
	for s in stations:
		if s.by == from:
			s.by = to
	for t in tanks:
		t.swap_crew(from, to)
	for n in get_children():
		if n is Rocket and n.by == from:
			n.by = to
	for a in actors:
		if a is Bot and a.target == from:
			a.target = to
		a.damage_from.erase(from)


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
	for d in domes:
		d.queue_free()
	domes.clear()
	for s in strikes:
		s.queue_free()
	strikes.clear()
	_bot_flare = [0.0, 0.0]
	for a in actors:
		a.flare_next = 0.0
	fx.clear()
	for b in map.breakables:
		b.repair()
	for c in map.vehicles:
		c.repair()
	_show_buy_zone()
	bomb.reset()
	plan = {site = ["A", "B"].pick_random()}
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
	for t in tanks:
		t.tick(delta)
	smokes = smokes.filter(func(s): return s.until > now)
	for d: Dome in domes.duplicate():
		if not d.tick(delta):
			domes.erase(d)
			d.queue_free()
	for s: Station in stations.duplicate():
		if not s.tick(delta):
			stations.erase(s)
			s.queue_free()
	for s: Cruiser in strikes.duplicate():
		if not s.tick(delta):
			strikes.erase(s)
			s.queue_free()
	for g in flaks:
		g.tick(delta)
	for c in map.vehicles:
		c.tick(delta)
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
			if zombie():
				_tick_zombie(delta)
			elif arcade():
				_tick_arcade(delta)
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
	if phase != Phase.LIVE or arcade():
		return
	if alive_of(Game.CT).is_empty():
		end_round(Game.T, "Спецназ уничтожен")
	elif alive_of(Game.T).is_empty() and bomb.state != Bomb.State.PLANTED:
		end_round(Game.CT, "Рейдеры уничтожены")


# --- Командный бой и захват точек ---------------------------------------------------------------

func _start_arcade() -> void:
	_show_buy_zone()
	phase = Phase.LIVE
	time_left = [0.0, TDM_TIME, ZONES_TIME, BATTLE_TIME, 0.0][mode]
	if battle():
		score = [wins_needed, wins_needed]
	for a in actors:
		_arcade_spawn(a)
		a.on_round_start()
	hud.new_round()
	spectator.stop()
	if zombie():
		wave_break = ZOMBIE_FIRST
	if player:
		Sfx.announce("deathmatch" if mode == Game.MODE_TDM else "begin")
		if battle():
			hud.hint("Каждая смерть отнимает у команды жизнь. Держи больше точек, и враг теряет их быстрее")
			hud.toggle_buy.call_deferred(true)  # выбор класса
		elif zombie():
			hud.hint("Отбивайся от волн зомби. Ближе к концу волны бейся плотнее: погибших поднимут только после неё")
		elif mode == Game.MODE_ZONES:
			hud.hint("Захватывай точки и держи их. B — магазин, всё бесплатно")


## Точка возрождения: подальше от врагов, поближе к своим.
## В захвате точек — своя база, если её не заняли враги.
func _arcade_spawn(a: Actor) -> void:
	var pts: Array = _base_points(a.team)
	var base: Vector3 = pts[2]
	var raided := actors.any(func(o): return o.alive and o.team != a.team and o.global_position.distance_to(base) < 16.0)
	if mode == Game.MODE_TDM or raided and not battle():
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
	if battle() and not a.items.has(Weapons.Slot.PRIMARY):
		# Ствол кладём заранее, чтобы при появлении не создавать в руках две модели подряд
		a.items[Weapons.Slot.PRIMARY] = Weapons.Item.new(Weapons.ROLES[a.role].guns[0])
	a.spawn(best, Vector3.ZERO)
	if battle():
		_outfit(a)
	a.protected_until = now + (3.0 if battle() else 1.5)


## Снаряжение класса выдаётся само: броня, гранаты, гранатомёт инженера. Ствол остаётся тот, что выбран раньше.
func _outfit(a: Actor) -> void:
	var r: Dictionary = Weapons.ROLES[a.role]
	if not a.items.has(Weapons.Slot.PRIMARY) or a.items[Weapons.Slot.PRIMARY].id not in r.guns:
		a.give(Weapons.Item.new(r.guns[0]))
	if r.has("heavy") and Game.big_map():
		if not a.items.has(Weapons.Slot.HEAVY):
			a.give(Weapons.Item.new(r.heavy), false)
	else:
		a.items.erase(Weapons.Slot.HEAVY)
	a.armor = 100.0
	a.helmet = true
	for n: String in r.nades:
		# Сменой класса гранаты за ту же жизнь не пополнить
		if a.bought.get(n, 0) < r.nades[n]:
			a.bought[n] = r.nades[n]
			a.nades[n] = r.nades[n]


## Сменить класс можно там же, где и закупиться.
func pick_role(a: Actor, role: int) -> String:
	if not can_buy(a):
		return "Ты не в зоне закупки"
	if role == a.role:
		return ""
	a.role = role
	for n in a.nades:
		if n != "flare" or not Weapons.ROLES[role].has("flare"):
			a.nades[n] = 0
	_outfit(a)
	if not a.items.has(a.slot) or a.slot == Weapons.Slot.GRENADE:
		a.equip_best()
	return ""


## Поставить аптечку, ящик или датчик перед собой. У бойца он один: прежний исчезает.
func place_station(a: Actor, kind: String) -> void:
	for s in stations:
		if s.by == a:
			s.left = 0.0
	var at := a.global_position
	var ahead := at + Vector3(-sin(a.yaw), 0, -cos(a.yaw)) * 1.1
	if clear_line(a.chest_pos(), ahead + Vector3(0, 1.1, 0)):
		at = ahead
	var hit := ray_world(at + Vector3(0, 1.1, 0), at - Vector3(0, 3.0, 0))
	var s := Station.new()
	s.game = self
	s.by = a
	s.team = a.team
	s.kind = kind
	add_child(s)
	s.global_position = at if hit.is_empty() else hit.position
	s.rotation.y = a.yaw
	stations.append(s)
	Sfx.at("station", s.global_position, 0.0, 25.0)


## В большой битве все возрождаются на своей базе. Десяти мест мало: добавляем промежутки между ними.
func _base_points(team: int) -> Array:
	var base: Array = map.spawns[team]
	var pts := base.duplicate()
	if battle():
		for i in base.size() - 1:
			if i != 4:
				pts.append((base[i] + base[i + 1]) / 2.0)
	return pts


func _tick_arcade(delta: float) -> void:
	for b in map.breakables:
		b.tick(delta)
	if zones:
		zones.tick(delta)
		for t in 2:
			if battle():
				if score[t] <= 0:
					score[t] = 0
					_finish(1 - t)
					return
			elif score[t] >= wins_needed:
				_finish(t)
				return
	for a: Actor in _respawns.keys():
		if _respawns[a] <= now:
			_respawns.erase(a)
			_arcade_spawn(a)
			a.on_round_start()
			if a.is_player:
				spectator.stop()
	if time_left <= 0.0:
		_finish(Game.T if score[0] > score[1] else Game.CT)


## taken — точка захвачена командой team, иначе она только выбила прежних хозяев.
func zone_changed(z: Zones.Zone, team: int, taken: bool) -> void:
	if player == null:
		return
	var mine := team == player.team
	if taken:
		hud.hint("Точка %s %s" % [z.id, "наша" if mine else "у врага"])
		Sfx.ui("zone_taken" if mine else "zone_lost")
		if mine and z.has(player.global_position):
			Sfx.voice("objective_achieved", player.voice)
	elif not mine:
		hud.hint("Теряем точку " + z.id)


func respawn_in(a: Actor) -> float:
	return maxf(0.0, _respawns.get(a, now) - now)


# --- Зомби --------------------------------------------------------------------

## Сколько зомби в волне. Сложность добавляет и убавляет.
func _wave_size() -> int:
	return roundi((8 + 4 * wave) * [0.8, 1.0, 1.2, 1.4][Game.setup.difficulty])


## Сколько зомби гуляет одновременно: сверх этого ждут своей очереди.
func _wave_cap() -> int:
	return mini(14 + 2 * wave, 34)


func _pick_kind() -> String:
	var r := randf()
	if wave >= 3 and r < minf(0.04 * wave, 0.2):
		return "brute"
	if wave >= 2 and r < 0.25 + minf(0.03 * wave, 0.15):
		return "runner"
	return "walker"


func _tick_zombie(delta: float) -> void:
	for b in map.breakables:
		b.tick(delta)
	for z in _corpses.duplicate():
		if _respawns.get(z, 0.0) <= now:
			_corpses.erase(z)
			_respawns.erase(z)
			actors.erase(z)
			z.queue_free()
	if wave_break > 0.0:
		wave_break -= delta
		if wave_break <= 0.0:
			_begin_wave()
		return
	var alive_z := alive_of(Game.T).size()
	if zombies_left > 0:
		_spawn_t -= delta
		if _spawn_t <= 0.0 and alive_z < _wave_cap():
			_spawn_t = randf_range(0.35, 0.9)
			zombies_left -= 1
			_spawn_zombie()
	elif alive_z == 0:
		_end_wave()


func _begin_wave() -> void:
	wave += 1
	zombies_left = _wave_size()
	score[Game.CT] = wave - 1
	_spawn_t = 0.0
	hud.hint("Волна %d из %d: зомби %d" % [wave, wins_needed, zombies_left])
	if player:
		Sfx.ui("round_start")


func _end_wave() -> void:
	score[Game.CT] = wave
	if wave >= wins_needed:
		_finish(Game.CT)
		return
	wave_break = ZOMBIE_BREAK
	hud.hint("Волна %d отбита. Погибшие встают, патроны и здоровье пополнены" % wave)
	if player:
		Sfx.ui("round_win")
	for a in team_of(Game.CT):
		if a.alive:
			a.hp = 100.0
			a.armor = maxf(a.armor, 100.0)
			a.helmet = true
			for it in a.items.values():
				it.ammo = it.def.mag
				it.reserve = it.def.reserve
		else:
			_arcade_spawn(a)
			a.on_round_start()
			if a.is_player:
				spectator.stop()
	if player and player.alive:
		hud.toggle_buy.call_deferred(true)


## Зомби выходит там, где его не видно, метрах в тридцати от живых (не ближе 18).
func _spawn_zombie() -> void:
	var pts: Array = []
	for z in map.holds:
		for h in map.holds[z]:
			pts.append(h[0])
	for rt in map.routes.values():
		for path: Array in rt:
			pts.append_array(path)
	pts.append_array(map.spawns[Game.T])
	pts.shuffle()
	var humans := alive_of(Game.CT)
	var best: Vector3 = pts[0]
	var best_score := -INF
	for p: Vector3 in pts.slice(0, 24):
		var s := randf() * 6.0
		for h in humans:
			var d := h.global_position.distance_to(p)
			s -= absf(d - 28.0) * 0.12  # выходят с расстояния метров в тридцать
			if d < 18.0:
				s -= (18.0 - d) * 3.0
			elif clear_line(h.eye_pos(), p + Vector3(0, 1.2, 0)):
				s -= 12.0
		if s > best_score:
			best_score = s
			best = p
	best = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, best + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)))
	var z := Zombie.new()
	z.display_name = "Зомби"
	z.team = Game.T
	z.index = _zombie_no
	_zombie_no += 1
	z.game = self
	add_child(z)
	actors.append(z)
	z.arise(best, _pick_kind(), wave)


func _zombie_died(v: Actor) -> void:
	if v is Zombie:
		_corpses.append(v)
		_respawns[v] = now + CORPSE_TIME
		return
	if alive_of(Game.CT).is_empty():
		_finish(Game.T)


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

func ray_world(from: Vector3, to: Vector3, skip: Array[RID] = []) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, skip))


func clear_line(from: Vector3, to: Vector3) -> bool:
	return ray_world(from, to).is_empty()


## Дальше этого в дождь, туман и бурю не видно никого. Молния на миг открывает всё.
func clear_sight() -> float:
	return weather.kind.sight if weather and weather.flash <= 0.0 else Bot.SIGHT


func hearing() -> float:
	return weather.kind.hear if weather else 1.0


## Как далеко в темноте видно того, кто ничем не освещён.
func dark_sight() -> float:
	if weather and weather.flash > 0.0:
		return Bot.SIGHT
	return lerpf(Bot.SIGHT, 30.0, smoothstep(0.5, 1.0, map.lit))


## Выдаёт ли бойца фонарик, фонарь рядом, свежий выстрел или танк.
func is_lit(a: Actor) -> bool:
	return a.tank != null or a.torch != null and a.torch.visible or now - a.last_shot < 1.2 or map.lamp_near(a.global_position)


## Чьи заряды: 0 — свои (синие), 1 — враги (красные). Пока игрок наблюдает, «свои» —
## по-прежнему его команда, иначе цвета поменялись бы посреди боя. Совсем без игрока — спецназ.
func side_of(team: int) -> int:
	var viewer := player if player else benched
	return 0 if team == (viewer.team if viewer else Game.CT) else 1


## Выстрел из гранатомёта: ракета выходит из ствола и идёт туда, куда смотрит прицел.
func launch(a: Actor, spread: float) -> void:
	var eye := a.eye_pos()
	var r := deg_to_rad(spread) * sqrt(randf())
	var ang := randf() * TAU
	var view := (a.view_basis() * Vector3(tan(r) * cos(ang), tan(r) * sin(ang), -1.0)).normalized()
	var hit := ray_world(eye, eye + view * 160.0)
	var to: Vector3 = eye + view * 160.0 if hit.is_empty() else hit.position
	var from := a.muzzle()
	if not clear_line(eye, from) or eye.distance_to(to) < 2.0:
		from = eye
	var n := Rocket.new()
	n.game = self
	n.by = a
	n.dir = (to - from).normalized()
	add_child(n)
	n.look_at_from_position(from, from + n.dir, Vector3.UP if absf(n.dir.y) < 0.95 else Vector3.RIGHT)
	Sfx.at("rocket", from, 0.0, 130.0)
	noise(a, eye, 70.0, true)


func fire(a: Actor, d: Dictionary, spread: float) -> void:
	var from := a.eye_pos()
	var view := a.view_basis()
	var muzzle := a.muzzle()
	var hits := {}
	var blocked := false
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
		var holder: Actor = null           # чей переносной щит поймал заряд
		var dome: Dome = null
		var zone := ""
		for s in domes:
			var t := s.ray(from, dir)
			if t >= 0.0 and t < dist:
				dist = t
				dome = s
		for o in actors:
			if o == a or not o.alive or o.team == a.team:
				continue
			var sh := o.shield_ray(from, dir)
			if sh >= 0.0 and sh < dist:
				dist = sh
				holder = o
				victim = null
				dome = null
			var h := o.ray_hit(from, dir)
			if not h.is_empty() and h.dist < dist:
				dist = h.dist
				victim = o
				holder = null
				dome = null
				zone = h.zone
		if victim:
			end = from + dir * dist
			var mult: float = {head = 4.0, body = 1.0, legs = 0.75}[zone]
			if d.pellets > 1 and zone == "head":
				mult = 2.0
			fx.blood(end, -dir, zone == "head")
			victim.hurt(d.dmg * pow(d.fall, dist / 10.0) * mult, a, "tank" if a.tank else a.cur_id(), zone, from)
			if not hits.has(victim) or zone == "head":
				hits[victim] = zone
		elif holder or dome:
			end = from + dir * dist
			var dmg: float = d.dmg * pow(d.fall, dist / 10.0)
			if holder:
				holder.shield_struck(dmg, end)
			else:
				dome.struck(end, dmg, a)
			blocked = blocked or dome == null or dome.team != a.team
		var normal := Vector3.INF
		if victim or holder or dome:
			normal = Vector3.ZERO
		elif not w.is_empty():
			normal = w.normal
			if w.collider.has_meta("prop"):
				var prop: Node3D = w.collider.get_meta("prop")
				prop.strike(end - normal * 0.05, d.dmg * pow(d.fall, dist / 10.0), a)
				if prop is Breakable or prop is Tank:
					normal = Vector3.ZERO  # без следа: кусок, на котором он был бы, отвалится
		fx.bolt(muzzle, end, side_of(a.team), normal, i == 0)
	Sfx.at(d.sound, muzzle, -4.0 if a.is_player else 0.0, 110.0, 0.04)
	noise(a, from, 60.0, true)
	for v: Actor in hits:
		Sfx.at("headshot" if hits[v] == "head" else "hit", v.chest_pos(), 0.0, 45.0)
		if a.is_player:
			hud.hitmark(hits[v] == "head", not v.alive)
			Sfx.ui("hitmark")
	if a.is_player and blocked and hits.is_empty():
		hud.hitmark(false, false, true)


func stab(a: Actor) -> void:
	var from := a.eye_pos()
	var dir := a.forward()
	var best: Actor = null
	var bd := 2.1
	for o in actors:
		if o == a or not o.alive or o.tank or o.team == a.team:
			continue
		var to := o.chest_pos() - from
		if to.length() < bd and dir.angle_to(to) < 0.75 and clear_line(from, o.chest_pos()):
			bd = to.length()
			best = o
	if best and best.shield_faces(from):
		best.shield_struck(60.0, best.chest_pos() + (from - best.chest_pos()).normalized() * Actor.SHIELD_R)
		if a.is_player:
			hud.hitmark(false, false, true)
	elif best:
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
	if v.nades.flare > 0 and arcade():
		v.flare_next = 0.0  # не успел бросить — не считается
		if v is Bot:
			_bot_flare[v.team] = now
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
	if not v is Zombie:
		hud.kill(by, v, weapon, head, helper)
	if by and by.is_player and by != v:
		Sfx.ui("kill")
		if by.round_kills == 3 and mode == Game.MODE_BOMB:
			Sfx.announce("multi_kill")
	elif by and not by.is_player and randf() < 0.25:
		radio(by, "war_target_destroyed", "Минус один!")
	if v.is_player:
		spectator.begin(v, by)
	if zombie():
		_zombie_died(v)
	elif arcade() and phase == Phase.LIVE:
		_respawns[v] = now + (BATTLE_RESPAWN if battle() else RESPAWN)
		if battle():
			score[v.team] -= 1
		if mode == Game.MODE_TDM and by and by.team != v.team:
			score[by.team] += 1
			if score[by.team] >= wins_needed:
				_finish(by.team)
	_check_wipe()


func explode(pos: Vector3, radius: float, dmg: float, by: Actor, weapon: String) -> void:
	fx.explosion(pos, radius * 0.8)
	Sfx.at("he", pos, 2.0, 110.0)
	if weapon != "flare":
		noise(by, pos, 50.0)  # иначе обстрел созывал бы к себе ботов
	var dome := dome_at(pos)
	for b in map.breakables:
		if dome_at(b.global_position) == dome:
			b.blast(pos, radius * 0.65, dmg * 1.6)
	for c in map.vehicles:
		if dome_at(c.center) == dome:
			c.blast(pos, radius, dmg, by)
	for t in tanks:
		if dome_at(t.center()) == dome:
			t.blast(pos, radius, dmg, by)
	for s in stations:
		if s.team != by.team and s.left > 0.0 and s.global_position.distance_to(pos) < radius * 0.6 and dome_at(s.global_position) == dome:
			s.crash()
	for s in domes:
		if absf(s.global_position.distance_to(pos) - Dome.RADIUS) < radius * 0.5:
			s.struck(s.global_position + (pos - s.global_position).normalized() * Dome.RADIUS, dmg * 1.6, by)
	for a in actors:
		if not a.alive:
			if a.model.ragdoll:
				a.model.ragdoll.blast(pos, radius)
			continue
		if a.tank or a.team == by.team and a != by:
			continue
		var d := a.chest_pos().distance_to(pos)
		if d < radius and clear_line(pos + Vector3(0, 0.2, 0), a.chest_pos()) and dome_between(pos + Vector3(0, 0.2, 0), a.chest_pos()) == null:
			var power := dmg * (1.0 - pow(d / radius, 1.5))
			if a.shield_faces(pos):
				a.shield_struck(power * 1.5, a.chest_pos() + (pos - a.chest_pos()).normalized() * Actor.SHIELD_R)
				power *= 0.3
			a.hurt(power, by, weapon, "body", pos)
			if by.is_player and a != by:
				hud.hitmark(false, not a.alive)
	if player and player.alive:
		hud.shake(clampf(1.0 - player.global_position.distance_to(pos) / 18.0, 0.0, 0.6))


func flash(pos: Vector3, by: Actor) -> void:
	fx.flash_pop(pos)
	Sfx.at("flash", pos, 2.0, 90.0)
	noise(by, pos, 40.0)
	for a in actors:
		if not a.alive or a.tank or (a.team == by.team and a != by):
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


func add_dome(pos: Vector3, by: Actor) -> void:
	var d := Dome.new()
	d.game = self
	d.team = by.team
	var floor_hit := ray_world(pos + Vector3(0, 0.1, 0), pos - Vector3(0, 6, 0))
	d.position = floor_hit.position if not floor_hit.is_empty() else pos
	add_child(d)
	domes.append(d)


## Флаер сработал: через пару секунд сюда придёт крейсер.
func call_cruiser(pos: Vector3, by: Actor) -> void:
	var s := Cruiser.new()
	s.game = self
	s.by = by
	s.team = by.team
	var floor_hit := ray_world(pos + Vector3(0, 0.1, 0), pos - Vector3(0, 12, 0))
	s.center = floor_hit.position if not floor_hit.is_empty() else pos
	add_child(s)
	strikes.append(s)
	Sfx.at("flare", pos, 0.0, 60.0)
	hud.hint("Наш крейсер выходит на орбиту" if side_of(by.team) == 0 else "Вражеский крейсер выходит на орбиту!")


## Обстрел, под которым стоит боец.
func strike_over(a: Actor, margin := 2.0) -> Cruiser:
	for s in strikes:
		if s.threatens(a, margin):
			return s
	return null


## Боты берут флаер по одному на команду, иначе небо не опустеет.
func bot_flare(a: Actor) -> void:
	if Game.big_map() and now >= _bot_flare[a.team] and buy(a, "flare") == "":
		_bot_flare[a.team] = a.flare_next


## Купол, оболочка которого разделяет две точки.
func dome_between(a: Vector3, b: Vector3) -> Dome:
	var d := a.distance_to(b)
	for s in domes:
		var t := s.ray(a, (b - a) / maxf(d, 0.001))
		if t >= 0.0 and t < d:
			return s
	return null


func dome_at(p: Vector3) -> Dome:
	for s in domes:
		if s.has(p):
			return s
	return null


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
			if a.alive and not a.tank and not a.items.has(p.item.def.slot) and a.global_position.distance_to(p.global_position) < 1.2:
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
		return "Ты не в зоне закупки"
	var d := Weapons.info(id)
	if not role_has(a, id):
		return "Этого нет у твоего класса"
	if not arcade() and a.money < d.price:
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
			if a.team != Game.CT or arcade():
				return "Нужен только спецназу"
			if a.kit:
				return "Уже есть"
			a.kit = true
		"he", "flash", "smoke", "dome":
			if a.nades[id] >= d.max:
				return "Больше не унести"
			if arcade() and a.bought.get(id, 0) >= d.max:
				return "Ещё одну дадут после возрождения"
			a.bought[id] = a.bought.get(id, 0) + 1
			a.nades[id] += 1
		"flare":
			if not Game.big_map():
				return "Флаер есть только на большой карте"
			if a.nades.flare > 0:
				return "Больше не унести"
			if now < a.flare_next:
				return "Флаер будет через " + flare_wait(a) if arcade() else "Флаер один на раунд"
			a.nades.flare = 1
			a.flare_next = now + FLARE_PAUSE if arcade() else INF
		_:
			if d.slot == Weapons.Slot.HEAVY and not Game.big_map():
				return "Гранатомёт есть только на больших картах"
			if a.items.has(d.slot) and a.items[d.slot].id == id:
				return "Уже есть"
			var it := Weapons.Item.new(id)
			if arcade():
				it.shield = minf(it.shield, a.shield_left)
			var old := a.give(it)
			if old and old.id != "shmel" and mode == Game.MODE_BOMB:
				drop_item(a, old, true)
	if not arcade():
		a.money -= d.price
	return ""


## Доступен ли предмет классу бойца. Вне большой битвы классов нет, и доступно всё.
func role_has(a: Actor, id: String) -> bool:
	if a.role < 0 or Weapons.GEAR.has(id) or Weapons.DB[id].slot == Weapons.Slot.PISTOL:
		return true
	var r: Dictionary = Weapons.ROLES[a.role]
	return id in r.guns or r.nades.has(id) or r.get("heavy", "") == id or id == "flare" and r.has("flare")


## Сколько ждать следующий флаер: «2:05».
func flare_wait(a: Actor) -> String:
	var s := ceili(a.flare_next - now)
	return "%d:%02d" % [s / 60, s % 60]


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
	for o in actors:
		if o is Bot and o != a and o.alive and o.team == a.team:
			o.tip(pos)


func near_site(pos: Vector3) -> String:
	var best := ""
	var bd := 24.0
	for s: String in map.sites:
		var d := pos.distance_to(map.sites[s].center)
		if d < bd:
			bd = d
			best = s
	return best


## Видели ли врага рядом с местом за последние window секунд.
func recent_near(team: int, pos: Vector3, radius: float, window: float) -> bool:
	for c in contacts.get(team, []):
		if now - c.time < window and c.pos.distance_to(pos) < radius:
			return true
	return false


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
