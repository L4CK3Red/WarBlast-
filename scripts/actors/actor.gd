class_name Actor
extends CharacterBody3D
## Общая механика бойца: движение, здоровье, инвентарь, стрельба.
## Игрок и бот только выставляют намерения (wish, want_*), остальное — здесь.

const GRAVITY := 17.0
const RUN := 5.9
const JUMP := 6.1
const HEIGHT := 1.8
const HEIGHT_CROUCH := 1.3
const EYE := 1.6
const EYE_CROUCH := 1.1
const PLANT_TIME := 3.2
const DEFUSE_TIME := 10.0
const DEFUSE_KIT := 5.0
const USE_REACH := 1.9
const STEP := 0.35

var game: Match
var team := Game.T
var index := 0
var display_name := ""
var is_player := false
var voice := 0

var hp := 100.0
var armor := 0.0
var helmet := false
var kit := false
var money := 800
var alive := true
var protected_until := 0.0

var kills := 0
var deaths := 0
var assists := 0
var round_kills := 0
var damage_from := {}

var items := {}                                  # Slot → Weapons.Item
var nades := {he = 0, flash = 0, smoke = 0}
var nade_id := "he"
var has_bomb := false
var drop_lock := 0.0                              # пауза перед повторным подбором бомбы
var last_shot := -9.0
var slot: int = Weapons.Slot.PISTOL
var last_slot: int = Weapons.Slot.KNIFE

# Намерения
var wish := Vector3.ZERO
var want_fire := false
var want_jump := false
var want_crouch := false
var want_walk := false
var want_use := false

var yaw := 0.0
var pitch := 0.0
var punch := Vector2.ZERO                         # увод ствола от отдачи, градусы (x — вбок, y — вверх)
var heat := 0.0                                  # длина текущей очереди
var zoom := 0
var crouched := false
var eye := EYE
var blind_until := 0.0
var slow := 1.0

var reload_left := 0.0
var use_left := 0.0
var use_total := 1.0
var use_kind := ""

var model: CharacterModel
var _shape: CapsuleShape3D
var _col: CollisionShape3D
var _cooldown := 0.0
var _since_shot := 9.0
var _prev_fire := false
var _throw_in := -1.0
var _throw_power := 1.0
var _step := 0.0
var _was_floor := true
var _fall_speed := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = 0.35
	_shape = CapsuleShape3D.new()
	_shape.radius = 0.34
	_shape.height = HEIGHT
	_col = CollisionShape3D.new()
	_col.shape = _shape
	_col.position.y = HEIGHT / 2
	add_child(_col)
	model = CharacterModel.new()
	add_child(model)


func spawn(pos: Vector3, look: Vector3) -> void:
	alive = true
	hp = 100.0
	damage_from.clear()
	round_kills = 0
	global_position = pos
	velocity = Vector3.ZERO
	var d := look - pos
	yaw = atan2(-d.x, -d.z)
	pitch = 0.0
	punch = Vector2.ZERO
	heat = 0.0
	zoom = 0
	slow = 1.0
	blind_until = 0.0
	reload_left = 0.0
	use_kind = ""
	_throw_in = -1.0
	_cooldown = 0.2
	want_fire = false
	want_use = false
	wish = Vector3.ZERO
	_col.disabled = false
	model.setup(team, index)
	if is_player:
		model.set_shadow_only(true)
	show()
	_set_crouch(false)
	if not items.has(Weapons.Slot.KNIFE):
		items[Weapons.Slot.KNIFE] = Weapons.Item.new("knife")
	if not items.has(Weapons.Slot.PISTOL):
		items[Weapons.Slot.PISTOL] = Weapons.Item.new("shmel")
	for it in items.values():
		it.ammo = it.def.mag
		it.reserve = it.def.reserve
	equip(Weapons.Slot.PRIMARY if items.has(Weapons.Slot.PRIMARY) else Weapons.Slot.PISTOL, true)


## Потеря всего снаряжения (после смерти или смены сторон).
func strip() -> void:
	items.clear()
	nades = {he = 0, flash = 0, smoke = 0}
	armor = 0.0
	helmet = false
	kit = false
	has_bomb = false


# --- Данные ---------------------------------------------------------------

func item() -> Weapons.Item:
	return items.get(slot)


func cur_id() -> String:
	match slot:
		Weapons.Slot.GRENADE: return nade_id
		Weapons.Slot.BOMB: return "bomb"
	return items[slot].id if items.has(slot) else "knife"


func def() -> Dictionary:
	return Weapons.DB[cur_id()]


func eye_pos() -> Vector3:
	return global_position + Vector3(0, eye, 0)


func view_basis() -> Basis:
	return Basis.from_euler(Vector3(pitch + deg_to_rad(punch.y), yaw - deg_to_rad(punch.x), 0))


func muzzle() -> Vector3:
	return model.muzzle_pos()


func forward() -> Vector3:
	return -view_basis().z


func chest_pos() -> Vector3:
	return global_position + Vector3(0, 0.75 if crouched else 1.1, 0)


func ground_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func blind() -> bool:
	return game.now < blind_until


func max_speed() -> float:
	var s: float = RUN * def().get("speed", 1.0)
	if zoom > 0:
		s *= 0.5
	if crouched:
		s *= 0.4
	elif want_walk:
		s *= 0.52
	return s * slow


## Текущий разброс в градусах — его же показывает прицел.
func spread() -> float:
	var d := def()
	if not d.has("spread"):
		return 0.4
	var s: float = d.spread
	if zoom > 0:
		s = 0.03
	if crouched:
		s *= 0.7
	s += d.move * clampf((ground_speed() - 1.6) / 3.8, 0.0, 1.0)
	if not is_on_floor():
		s += 5.0
	return s + minf(heat, 12.0) * 0.05


# --- Кадр физики ------------------------------------------------------------

func tick(delta: float) -> void:
	if not alive:
		return
	_tick_use(delta)
	_tick_move(delta)
	_tick_weapon(delta)
	rotation.y = yaw
	model.animate(velocity.rotated(Vector3.UP, -yaw), is_on_floor(), crouched, pitch + deg_to_rad(punch.y * 0.6), delta)


func _set_crouch(on: bool) -> void:
	crouched = on
	_shape.height = HEIGHT_CROUCH if on else HEIGHT
	_col.position.y = _shape.height / 2


func _can_stand() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.9, 0), global_position + Vector3(0, HEIGHT + 0.05, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _tick_move(delta: float) -> void:
	var crouch := want_crouch or use_kind != ""
	if crouch and not crouched:
		_set_crouch(true)
	elif not crouch and crouched and _can_stand():
		_set_crouch(false)
	eye = lerpf(eye, EYE_CROUCH if crouched else EYE, 1.0 - exp(-14.0 * delta))
	slow = minf(1.0, slow + delta * 1.6)

	var dir := wish
	dir.y = 0.0
	if dir.length_squared() > 1.0:
		dir = dir.normalized()
	if use_kind != "" or game.frozen():
		dir = Vector3.ZERO
	var h := Vector3(velocity.x, 0, velocity.z)
	if is_on_floor():
		var target := dir * max_speed()
		# Разгон и остановка как в классических шутерах: стоп почти мгновенный.
		h = h.move_toward(target, (42.0 if dir != Vector3.ZERO else 34.0) * delta)
		velocity.y = 0.0
		if want_jump and use_kind == "" and not game.frozen():
			velocity.y = JUMP
	else:
		var add := clampf(1.1 - h.dot(dir), 0.0, 30.0 * delta)
		h += dir * add
		velocity.y -= GRAVITY * delta
	velocity.x = h.x
	velocity.z = h.z
	_fall_speed = velocity.y
	if is_on_floor() and velocity.y <= 0.0 and h.length() > 0.5:
		_step_up(h * delta)
	move_and_slide()

	if is_on_floor():
		if not _was_floor:
			Sfx.at("land", global_position, -4.0 if _fall_speed > -7.0 else 0.0, 22.0)
			game.noise(self, global_position, 14.0)
			if _fall_speed < -11.0:
				hurt((-_fall_speed - 11.0) * 9.0, null, "fall", "body", global_position)
		var sp := ground_speed()
		_step += sp * delta
		if _step > 2.25:
			_step = 0.0
			if sp > 3.6 and not crouched:
				Sfx.at(_surface(), global_position, 0.0 if not is_player else -7.0, 26.0, 0.08)
				game.noise(self, global_position, 17.0)
	_was_floor = is_on_floor()


## Подняться на низкий уступ (бордюр, край рампы), не упираясь в него.
func _step_up(motion: Vector3) -> void:
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, motion, hit) or hit.get_normal().y > 0.65:
		return
	var up := Vector3(0, STEP, 0)
	var fwd := motion.normalized() * maxf(motion.length(), 0.08)
	var lifted := global_transform.translated(up)
	if test_move(global_transform, up) or test_move(lifted, fwd):
		return
	var land := KinematicCollision3D.new()
	if not test_move(lifted.translated(fwd), -up, land) or land.get_normal().y < 0.65:
		return
	var rise := STEP + land.get_travel().y
	if rise > 0.02:
		global_position += fwd + Vector3(0, rise, 0)
		on_step(rise)


func _surface() -> String:
	return game.map.surface if global_position.y < 0.3 else "step_hard"


# --- Оружие ---------------------------------------------------------------

func _tick_weapon(delta: float) -> void:
	_cooldown -= delta
	_since_shot += delta
	if _since_shot > 0.13:
		punch = punch.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
		heat = maxf(0.0, heat - 22.0 * delta)
	var just := want_fire and not _prev_fire
	_prev_fire = want_fire

	if _throw_in >= 0.0:
		_throw_in -= delta
		if _throw_in < 0.0:
			_release_grenade()
		return

	if reload_left > 0.0:
		reload_left -= delta
		var full: float = def().reload
		model.set_reload(clampf(minf(reload_left, full - reload_left) * 4.0, 0.0, 1.0))
		if reload_left <= 0.0:
			var it := item()
			var n: int = mini(it.def.mag - it.ammo, it.reserve)
			it.ammo += n
			it.reserve -= n
			model.set_reload(0.0)
			Sfx.at("cock", global_position + Vector3.UP, -2.0, 14.0)
		return

	if use_kind != "" or _cooldown > 0.0 or game.frozen():
		return
	match slot:
		Weapons.Slot.PRIMARY, Weapons.Slot.PISTOL:
			var it := item()
			if want_fire and (it.def.auto or just):
				if it.ammo <= 0:
					if just:
						Sfx.at("dry", eye_pos(), 0.0, 10.0)
					start_reload()
				else:
					_shoot(it)
		Weapons.Slot.KNIFE:
			if want_fire:
				_stab()
		Weapons.Slot.GRENADE:
			if just:
				throw_grenade(1.0)


func _shoot(it: Weapons.Item) -> void:
	var d := it.def
	it.ammo -= 1
	_cooldown = 60.0 / d.rpm
	protected_until = 0.0
	game.fire(self, d, spread())
	# Отдача: сначала вверх, затем ствол водит из стороны в сторону.
	var up: float = d.kick * (1.0 if heat < 8.0 else 0.3)
	punch.y = minf(punch.y + up, 11.0)
	punch.x += d.side * (sin(heat * 0.55) * minf(heat / 5.0, 1.0) + randf_range(-0.45, 0.45))
	heat += 1.0
	_since_shot = 0.0
	model.shot()
	on_shot()
	if zoom > 0:
		zoom = 0
	if it.ammo == 0 and it.reserve > 0 and not is_player:
		start_reload()


func _stab() -> void:
	_cooldown = 60.0 / def().rpm
	protected_until = 0.0
	model.stab()
	on_shot()
	Sfx.at("knife", eye_pos(), 0.0, 14.0)
	game.stab(self)


func start_reload() -> void:
	var it := item()
	if it == null or it.def.mag == 0 or reload_left > 0.0 or it.ammo >= it.def.mag or it.reserve <= 0:
		return
	zoom = 0
	reload_left = it.def.reload
	Sfx.at("reload_out", eye_pos(), 0.0, 16.0)
	var id := it.id
	get_tree().create_timer(it.def.reload * 0.6, false).timeout.connect(func():
		if alive and reload_left > 0.0 and cur_id() == id:
			Sfx.at("reload_in", eye_pos(), 0.0, 16.0))
	if not is_player and randf() < 0.3:
		game.radio(self, "war_reloading", "Перезаряжаюсь!")


func equip(s: int, silent := false) -> bool:
	match s:
		Weapons.Slot.GRENADE:
			if nade_count() == 0:
				return false
			if slot == s:    # повторное нажатие листает гранаты
				var i := Weapons.NADES.find(nade_id)
				for k in 3:
					i = (i + 1) % 3
					if nades[Weapons.NADES[i]] > 0:
						break
				nade_id = Weapons.NADES[i]
			elif nades[nade_id] == 0:
				for n in Weapons.NADES:
					if nades[n] > 0:
						nade_id = n
						break
		Weapons.Slot.BOMB:
			if not has_bomb:
				return false
		_:
			if not items.has(s):
				return false
	if s == slot and s != Weapons.Slot.GRENADE and not silent:
		return false
	if s != slot:
		last_slot = slot
	slot = s
	zoom = 0
	reload_left = 0.0
	_throw_in = -1.0
	_cooldown = maxf(_cooldown, 0.45) if not silent else 0.2
	heat = 0.0
	model.set_reload(0.0)
	model.set_weapon(cur_id())
	if is_player:
		model.set_shadow_only(true)
	if not silent:
		Sfx.at("draw_knife" if s == Weapons.Slot.KNIFE else "draw", eye_pos(), -3.0, 10.0)
	on_equip()
	return true


func equip_nade(id: String) -> void:
	if nades[id] > 0:
		nade_id = id
		if slot == Weapons.Slot.GRENADE:
			slot = Weapons.Slot.KNIFE
		equip(Weapons.Slot.GRENADE)


func equip_best() -> void:
	for s in [Weapons.Slot.PRIMARY, Weapons.Slot.PISTOL, Weapons.Slot.KNIFE]:
		if items.has(s) and (s == Weapons.Slot.KNIFE or items[s].ammo + items[s].reserve > 0):
			equip(s)
			return


func nade_count() -> int:
	return nades.he + nades.flash + nades.smoke


func throw_grenade(power: float) -> void:
	if slot != Weapons.Slot.GRENADE or _throw_in >= 0.0 or _cooldown > 0.0 or nades[nade_id] <= 0 or game.frozen():
		return
	_throw_power = power
	_throw_in = 0.28
	protected_until = 0.0
	Sfx.at("pin", eye_pos(), 0.0, 12.0)


func _release_grenade() -> void:
	nades[nade_id] -= 1
	model.stab()
	on_shot()
	game.throw_nade(self, nade_id, throw_velocity(_throw_power))
	Sfx.at("throw", eye_pos(), 0.0, 14.0)
	if not is_player and randf() < 0.8:
		game.radio(self, "war_fire_in_the_hole", "Бросаю гранату!")
	_cooldown = 0.4
	if nades[nade_id] <= 0:
		equip_best()


func throw_velocity(power: float) -> Vector3:
	return (forward() + Vector3(0, 0.18, 0)).normalized() * (17.5 * power) + velocity * 0.6


## Взять оружие; прежнее того же слота возвращается, чтобы его выбросить.
func give(it: Weapons.Item, switch := true) -> Weapons.Item:
	var s: int = it.def.slot
	var old: Weapons.Item = items.get(s)
	items[s] = it
	if switch or slot == s:
		if slot == s:
			slot = -1
		equip(s)
	return old


# --- Бомба ------------------------------------------------------------------

func _tick_use(delta: float) -> void:
	var kind := ""
	if game.phase == Match.Phase.LIVE and is_on_floor() and game.mode == Game.MODE_BOMB:
		if has_bomb and (want_use or (want_fire and slot == Weapons.Slot.BOMB)) and game.map.site_at(global_position) != "":
			kind = "plant"
		elif team == Game.CT and want_use and game.bomb.can_defuse(self):
			kind = "defuse"
	if kind != use_kind:
		use_kind = kind
		if kind != "":
			use_total = PLANT_TIME if kind == "plant" else (DEFUSE_KIT if kit else DEFUSE_TIME)
			use_left = use_total
			zoom = 0
			reload_left = 0.0
			model.set_reload(0.0)
			if kind == "plant":
				equip(Weapons.Slot.BOMB)
			Sfx.at("defuse_tick", global_position, 0.0, 25.0)
			game.noise(self, global_position, 20.0)
		elif slot == Weapons.Slot.BOMB and not is_player:
			equip_best()
	if use_kind == "":
		return
	var before := int(use_left * 2.5)
	use_left -= delta
	if int(use_left * 2.5) != before:
		Sfx.at("plant_tick" if use_kind == "plant" else "defuse_tick", global_position, -4.0, 18.0)
	if use_left <= 0.0:
		var done := use_kind
		use_kind = ""
		if done == "plant":
			has_bomb = false
			game.bomb.plant(self)
			equip_best()
		else:
			game.bomb.defuse(self)


# --- Урон -------------------------------------------------------------------

## Проверка луча по голове и корпусу. Возвращает {} или {dist, zone}.
func ray_hit(from: Vector3, dir: Vector3) -> Dictionary:
	var best := {}
	var head := model.head_pos()
	var t := _ray_sphere(from, dir, head, 0.27)
	if t >= 0.0:
		best = {dist = t, zone = "head"}
	var foot := global_position + Vector3(0, 0.25, 0)
	var neck := Vector3(lerpf(global_position.x, head.x, 0.6), head.y - 0.34, lerpf(global_position.z, head.z, 0.6))
	var pts := Geometry3D.get_closest_points_between_segments(from, from + dir * 200.0, foot, neck)
	if pts[0].distance_to(pts[1]) < 0.31:
		var d := maxf(0.0, from.distance_to(pts[0]) - 0.2)
		if best.is_empty() or d < best.dist - 0.25:
			var low: float = pts[1].y - global_position.y
			best = {dist = d, zone = "legs" if low < 0.5 else "body"}
	return best


func _ray_sphere(from: Vector3, dir: Vector3, c: Vector3, radius: float) -> float:
	var m := from - c
	var b := m.dot(dir)
	var k := m.length_squared() - radius * radius
	if k > 0.0 and b > 0.0:
		return -1.0
	var disc := b * b - k
	if disc < 0.0:
		return -1.0
	return maxf(0.0, -b - sqrt(disc))


func hurt(amount: float, by: Actor, weapon: String, zone: String, from: Vector3) -> void:
	if not alive or game.now < protected_until:
		return
	var pen: float = Weapons.DB.get(weapon, {}).get("pen", 0.6)
	if weapon != "fall" and armor > 0.0 and (zone == "body" or (zone == "head" and helmet)):
		var through := amount * pen
		armor = maxf(0.0, armor - (amount - through) * 0.5)
		if armor <= 0.0:
			helmet = false
		amount = through
	amount = minf(roundf(amount), hp) if amount >= 1.0 else 1.0
	hp -= amount
	slow = minf(slow, 0.55)
	if by and by != self:
		damage_from[by] = damage_from.get(by, 0.0) + amount
	on_hurt(amount, by, from)
	if hp <= 0.0:
		die(by, weapon, zone == "head")


func die(by: Actor, weapon: String, head: bool) -> void:
	alive = false
	hp = 0.0
	zoom = 0
	use_kind = ""
	want_fire = false
	velocity = Vector3.ZERO
	_col.disabled = true
	model.set_shadow_only(false)
	model.die()
	Sfx.at("death", global_position, 0.0, 30.0)
	on_died(by)
	game.actor_died(self, by, weapon, head)


# --- Точки расширения для игрока и бота ---------------------------------------

func on_step(_rise: float) -> void: pass
func on_shot() -> void: pass
func on_equip() -> void: pass
func on_hurt(_amount: float, _by: Actor, _from: Vector3) -> void: pass
func on_died(_by: Actor) -> void: pass
func on_round_start() -> void: pass
func flashed(seconds: float) -> void:
	blind_until = maxf(blind_until, game.now + seconds)
