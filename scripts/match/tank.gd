class_name Tank
extends CharacterBody3D
## Лазерный танк. Экипаж — один боец (игрок или бот): пока он внутри, его Actor скрыт и ездит вместе
## с танком, а урон принимает броня. Начало координат на земле, нос в -Z.

const HP := 1100.0
const SPEED := 8.5
const REVERSE := 4.5
const ACCEL := 6.5
const TURN := 1.15                       # поворот корпуса, рад/с
const TURRET := 1.5                      # поворот башни, рад/с
const SHELL_SPEED := 130.0
const SHELL_DAMAGE := 110.0              # взрывом по пехоте
const SHELL_DIRECT := 230.0              # добавка к взрыву при попадании прямо в танк
const SHELL_RADIUS := 5.0
const RELOAD := 2.4
const BULLETS := 0.2                     # доля урона, которую броня пропускает от стрелкового оружия
const MG := {name = "Пулемёт", dmg = 15.0, rpm = 560.0, spread = 0.55, pellets = 1, fall = 0.96, sound = "tank_gun"}
const WRECK := 12.0                      # сколько стоит остов
const RETURN := 40.0                     # через сколько после гибели появится новый
const LOST := 45.0                       # брошенный вдали от базы возвращается
const REPAIR := 35.0                     # прочности в секунду у своей базы
const GUN := Vector3(0, 2.12, -0.55)     # ось качания пушки
const BARREL := 3.6

static var _parts := {}
static var _char: StandardMaterial3D

var game: Match
var team := 0
var index := 0
var home := Transform3D.IDENTITY
var driver: Actor
var hp := HP
var intact := true                        # цел и стоит на поле
var claim: Bot                           # бот, который к нему бежит
var since := 0.0                         # сколько секунд в этом состоянии (пустой, остов)
# Управление
var throttle := 0.0
var steer := 0.0
var want_shell := false
var want_mg := false
var aim := Vector3.ZERO

var speed := 0.0
var reload := 0.0
var _heading := 0.0
var _turret_yaw := 0.0
var _gun_pitch := 0.0
var _mg_wait := 0.0
var _calm := 9.0                         # секунд без попаданий
var _by: Actor
var _shells: Array[Dictionary] = []
var _prev := Transform3D.IDENTITY
var _look: Node3D                        # видимая часть, сглажена между кадрами физики
var _turret: Node3D
var _gun: Node3D
var _barrel: Node3D
var _wheels: Array[Node3D] = []
var _smoke: CPUParticles3D
var _beams: SpotLight3D
var _engine: AudioStreamPlayer3D


func setup(pos: Vector3, heading: float) -> void:
	collision_layer = 1
	collision_mask = 1
	set_meta("prop", self)
	for part in [[Vector3(3.3, 1.15, 5.1), Vector3(0, 1.15, 0)], [Vector3(2.0, 0.8, 2.5), Vector3(0, 2.1, 0.3)]]:
		var s := BoxShape3D.new()
		s.size = part[0]
		var c := CollisionShape3D.new()
		c.shape = s
		c.position = part[1]
		add_child(c)
	_make_look()
	_heading = heading
	global_position = pos
	_settle(1.0)
	home = global_transform
	_prev = home


# --- Экипаж ---------------------------------------------------------------------

func enter(a: Actor) -> void:
	if not intact or not a.alive:
		return
	if driver:
		leave()
	driver = a
	claim = null
	since = 0.0
	a.tank = self
	a.zoom = 0
	a.reload_left = 0.0
	a.use_kind = ""
	a.velocity = Vector3.ZERO
	a._col.disabled = true
	a.panel.hide()
	a.model.hide()
	if a.torch:
		a.torch.hide()
	a.yaw = _heading + _turret_yaw
	a.pitch = -0.08
	aim = sight() + gun_dir() * 40.0
	Sfx.at("tank_hatch", global_position, 0.0, 25.0)
	a.on_tank()


func leave() -> void:
	var a := driver
	if a == null:
		return
	_release()
	# Свободное место рядом: слева, справа, сзади
	for p: Vector3 in [Vector3(-2.6, 0, 0.5), Vector3(2.6, 0, 0.5), Vector3(0, 0, 3.6), Vector3(0, 0, -3.8)]:
		var at := global_transform * p
		at.y = game.map.height(at.x, at.z) + 0.15
		if game.ray_world(sight(), at + Vector3(0, 0.9, 0), [get_rid()]).is_empty() or p.z < -3.0:
			a.global_position = at
			break
	Sfx.at("tank_hatch", global_position, 0.0, 25.0)
	a.on_tank()


## Игрок ушёл в наблюдатели или вернулся: снаряды и заслуги переходят к тому, кто его заменил.
func swap_crew(from: Actor, to: Actor) -> void:
	for s in _shells:
		if s.by == from:
			s.by = to
	if _by == from:
		_by = to
	if claim == from:
		claim = null


func _release() -> void:
	var a := driver
	driver = null
	since = 0.0
	throttle = 0.0
	steer = 0.0
	want_shell = false
	want_mg = false
	a.tank = null
	a.velocity = Vector3.ZERO
	a._col.disabled = false
	a.model.show()
	if a.torch and not a.is_player and a.alive:
		a.torch.show()


## Можно ли бойцу сесть прямо сейчас.
func open_for(a: Actor) -> bool:
	return intact and (driver == null or a.is_player and not driver.is_player) and a.team == team and a.alive and a.global_position.distance_to(global_position) < 4.3


## Бот может занять: танк свободен, никем не обещан, а последний танк команды сначала ждёт игрока.
func free_for(b: Bot) -> bool:
	if not intact or driver or (claim and claim != b and claim.alive):
		return false
	var human := game.player
	var last: bool = game.tanks.filter(func(t): return t.team == team).back() == self
	return not (last and human and human.team == team and human.tank == null and since < 25.0)


# --- Геометрия -------------------------------------------------------------------

func center() -> Vector3:
	return global_transform * Vector3(0, 1.3, 0)


## Глаза экипажа: чуть выше башни, чтобы собственная броня не закрывала обзор.
func sight() -> Vector3:
	return global_transform * Vector3(0, 2.85, 0.3)


func gun_pos() -> Vector3:
	return global_transform * GUN


func gun_dir() -> Vector3:
	return -(global_basis * Basis.from_euler(Vector3(_gun_pitch, _turret_yaw, 0))).z


func gun_yaw() -> float:
	var d := gun_dir()
	return atan2(-d.x, -d.z)


func muzzle() -> Vector3:
	return gun_pos() + gun_dir() * BARREL


func mg_pos() -> Vector3:
	var b := global_basis * Basis.from_euler(Vector3(_gun_pitch, _turret_yaw, 0))
	return gun_pos() + b * Vector3(0.5, 0.05, -1.9)


## Взгляд от глаз экипажа в точку, куда сейчас смотрит ствол.
func mg_view() -> Basis:
	var far := maxf(12.0, gun_pos().distance_to(aim))
	return Basis.looking_at(gun_pos() + gun_dir() * far - sight())


# --- Кадр физики -----------------------------------------------------------------

func tick(delta: float) -> void:
	_prev = global_transform
	since += delta
	_calm += delta
	reload = maxf(0.0, reload - delta)
	_mg_wait -= delta
	_move_shells(delta)
	if not intact:
		_beams.hide()
		if since > WRECK and visible:
			_show(false)
		if since > RETURN:
			_respawn()
		return
	if driver == null or game.phase == Match.Phase.OVER:
		throttle = 0.0
		steer = 0.0
		want_shell = false
		want_mg = false
	_drive(delta)
	_crowd(delta)
	if driver:
		driver.global_position = global_position
		driver.velocity = -global_basis.z * speed
		_turn_gun(delta)
		if want_shell and reload <= 0.0:
			_shoot()
		if want_mg and _mg_wait <= 0.0:
			_mg_wait = 60.0 / MG.rpm
			game.fire(driver, MG, MG.spread)
	elif since > LOST and global_position.distance_to(home.origin) > 12.0 and not game.actors.any(func(a): return a.alive and a.global_position.distance_to(global_position) < 14.0):
		_respawn()
	if _calm > 5.0 and hp < HP and global_position.distance_to(game.map.spawns[team][2]) < 20.0:
		hp = minf(HP, hp + REPAIR * delta)
	_smoke.emitting = hp < HP * 0.45
	_beams.visible = driver != null and game.map.lit > 0.0
	_engine.pitch_scale = 0.8 + absf(speed) / SPEED * 0.7
	_engine.volume_db = -20.0 + absf(speed) / SPEED * 6.0 if driver else -60.0


func _drive(delta: float) -> void:
	var want := throttle * (SPEED if throttle > 0.0 else REVERSE)
	var rate := ACCEL * (2.2 if want * speed <= 0.0 else 1.0)
	speed = move_toward(speed, want, rate * delta)
	_heading = wrapf(_heading + steer * TURN * delta, -PI, PI)
	var motion := -global_basis.z * speed * delta
	for i in 3:
		if motion.length_squared() < 0.0000001:
			break
		var hit := move_and_collide(motion)
		if hit == null:
			break
		var n := hit.get_normal()
		var rest := hit.get_remainder()
		if _crush(hit.get_collider()):
			motion = rest
		elif n.y > 0.75:
			global_position += rest           # бугор под днищем, высоту поправит _settle
			break
		else:
			n.y = 0.0
			motion = rest.slide(n.normalized())
			speed *= 1.0 - 2.5 * delta
	_settle(1.0 - exp(-12.0 * delta))
	for w in _wheels:
		w.rotation.x -= speed * delta / 0.42


## Поставить на землю и наклонить по склону.
func _settle(k: float) -> void:
	var flat := Basis(Vector3.UP, _heading)
	var p := global_position
	var hs := []
	for c: Vector3 in [Vector3(-1.4, 0, -2.2), Vector3(1.4, 0, -2.2), Vector3(-1.4, 0, 2.2), Vector3(1.4, 0, 2.2)]:
		var q := p + flat * c
		hs.append(game.map.height(q.x, q.z))
	var front: float = (hs[0] + hs[1]) / 2.0
	var back: float = (hs[2] + hs[3]) / 2.0
	var tilt := Basis(Vector3.RIGHT, atan2(front - back, 4.4)) * Basis(Vector3.BACK, atan2(hs[1] + hs[3] - hs[0] - hs[2], 5.6))
	var b := flat * tilt
	global_basis = b.orthonormalized() if k >= 1.0 else global_basis.orthonormalized().slerp(b, k).orthonormalized()
	global_position.y = lerpf(p.y, maxf((front + back) / 2.0, game.map.height(p.x, p.z)), k)


## Ящики, барьеры и деревья танк ломает на ходу.
func _crush(what: Object) -> bool:
	if what == null or absf(speed) < 1.0:
		return false
	if what.has_meta("tree"):
		game.map.fell(what, -global_basis.z * signf(speed))
		Sfx.at("crumble", center(), 0.0, 40.0)
		return true
	if what.has_meta("prop") and what.get_meta("prop") is Breakable:
		what.get_meta("prop").collapse()
		return true
	return false


## Пехота вокруг: врагов давит на ходу, своих расталкивает.
func _crowd(delta: float) -> void:
	var inv := global_transform.affine_inverse()
	for a in game.actors:
		if not a.alive or a.tank:
			continue
		var l := inv * a.global_position
		if absf(l.x) > 2.05 or absf(l.z) > 2.95 or l.y > 1.6 or l.y < -1.5:
			continue
		if a.team != team and driver and absf(speed) > 2.5 and l.z * speed < 0.0:
			a.hurt(400.0, driver, "tank", "blast", center())
			continue
		a.move_and_collide(global_basis.x * (1.0 if l.x >= 0.0 else -1.0) * 4.0 * delta)


func _turn_gun(delta: float) -> void:
	var d := global_basis.inverse() * (aim - gun_pos())
	var flat := Vector2(d.x, d.z).length()
	if flat < 0.5:
		return
	var off := wrapf(atan2(-d.x, -d.z) - _turret_yaw, -PI, PI)
	_turret_yaw = wrapf(_turret_yaw + clampf(off, -TURRET * delta, TURRET * delta), -PI, PI)
	_gun_pitch = move_toward(_gun_pitch, clampf(atan2(d.y, flat), -0.3, 0.7), 0.9 * delta)


# --- Стрельба --------------------------------------------------------------------

func _shoot() -> void:
	reload = RELOAD
	driver.protected_until = 0.0
	var side := game.side_of(team)
	var dir := gun_dir()
	var from := muzzle()
	# Ствол мог упереться в стену: тогда взрыв прямо перед ней
	var wall := game.ray_world(gun_pos(), from, [get_rid()])
	if not wall.is_empty():
		from = wall.position - dir * 0.3
	var n := game.fx.heavy_bolt(side, 3.6, 0.3)
	game.add_child(n)
	n.look_at_from_position(from, from + dir)
	_shells.append({node = n, pos = from, dir = dir, left = 190.0, by = driver})
	game.fx.sky_blast(from + dir * 0.4, 1.7, Fx.BOLT_COLOR[side], 0.16)
	Sfx.at("tank_shot", from, 0.0, 180.0)
	game.noise(driver, from, 80.0, true)
	speed -= 0.8
	var t := _barrel.create_tween()
	t.tween_property(_barrel, "position:z", 0.6, 0.06)
	t.tween_property(_barrel, "position:z", 0.0, 0.5).set_ease(Tween.EASE_OUT)
	if driver.is_player:
		game.hud.shake(0.35)


func _move_shells(delta: float) -> void:
	for i in range(_shells.size() - 1, -1, -1):
		var s: Dictionary = _shells[i]
		var step := minf(SHELL_SPEED * delta, s.left)
		var to: Vector3 = s.pos + s.dir * step
		var hit := game.ray_world(s.pos, to, [get_rid()])
		var dist: float = step if hit.is_empty() else s.pos.distance_to(hit.position)
		var struck := not hit.is_empty()
		for d in game.domes:
			var t := d.ray(s.pos, s.dir)
			if t >= 0.0 and t < dist:
				dist = t
				struck = true
				hit = {}
		for a in game.actors:
			if a.alive and a.team != team and a.tank == null:
				var near := Geometry3D.get_closest_point_to_segment(a.chest_pos(), s.pos, s.pos + s.dir * dist)
				if near.distance_to(a.chest_pos()) < 0.65:
					dist = s.pos.distance_to(near)
					struck = true
					hit = {}
		s.left -= step
		if not struck and s.left > 0.0:
			s.pos = to
			s.node.global_position = to
			continue
		_shells.remove_at(i)
		s.node.queue_free()
		if struck:
			if not hit.is_empty() and hit.collider is Tank and hit.collider.team != team:
				hit.collider.damage(SHELL_DIRECT, s.by)
			game.explode(s.pos + s.dir * maxf(0.0, dist - 0.2), SHELL_RADIUS, SHELL_DAMAGE, s.by, "tank")


# --- Урон ------------------------------------------------------------------------

## Попадание из стрелкового оружия (так же, как у ящиков и машин).
func strike(pos: Vector3, dmg: float, by: Actor) -> void:
	if not intact or by == null or by.team == team:
		return
	if randf() < 0.3:
		Sfx.at("impact_metal", pos, 2.0, 30.0)
	damage(dmg * BULLETS, by)


func blast(pos: Vector3, radius: float, dmg: float, by: Actor) -> void:
	var d := maxf(0.0, pos.distance_to(center()) - 1.8)
	if intact and d < radius and by.team != team:
		damage(dmg * 1.5 * (1.0 - d / radius), by)


func damage(amount: float, by: Actor) -> void:
	if not intact or amount <= 0.0:
		return
	hp -= amount
	_calm = 0.0
	_by = by
	if by and by.is_player:
		game.hud.hitmark(false, hp <= 0.0, hp > 0.0)
	if driver and by:
		if driver.is_player:
			game.hud.hurt(minf(amount * 0.1, 12.0), by.eye_pos())
		else:
			driver.on_hurt(0.0, by, by.eye_pos())
	if hp <= 0.0:
		_destroy()


func _destroy() -> void:
	intact = false
	claim = null
	speed = 0.0
	var a := driver
	if a:
		_release()
	since = 0.0
	_engine.volume_db = -60.0
	if _char == null:
		_char = StandardMaterial3D.new()
		_char.albedo_color = Color("1d1b1c")
		_char.roughness = 1.0
	_paint(_char)
	_smoke.emitting = true
	_turret.rotation.z = 0.16
	if a:
		a.global_position = center() + Vector3(0, 1.3, 0)  # выбрасывает из люка, а не внутрь остова
		a.protected_until = 0.0
		a.hurt(9999.0, _by, "tank", "blast", center())
	var by := _by if _by else a
	if by:
		# Остов не должен заслонять собственный взрыв
		collision_layer = 0
		game.explode(center(), 6.0, 90.0, by, "tank")
		collision_layer = 1
	game.fx.explosion(center() + Vector3(0, 1, 0), 9.0)
	Sfx.at("explosion", center(), -8.0, 140.0)


func _respawn() -> void:
	if game.actors.any(func(a): return a.alive and a.tank == null and a.global_position.distance_to(home.origin) < 3.6):
		return
	intact = true
	hp = HP
	since = 0.0
	speed = 0.0
	reload = 0.0
	_turret_yaw = 0.0
	_gun_pitch = 0.0
	_turret.rotation.z = 0.0
	_smoke.emitting = false
	global_transform = home
	_heading = home.basis.get_euler().y
	_prev = home
	_paint(null)
	_show(true)


func _show(on: bool) -> void:
	visible = on
	_look.visible = on
	collision_layer = 1 if on else 0


# --- Внешний вид -------------------------------------------------------------------

## Положение между кадрами физики: за ним же следует камера игрока.
func smooth() -> Transform3D:
	return _prev.interpolate_with(global_transform, Engine.get_physics_interpolation_fraction())


func _process(_delta: float) -> void:
	if not visible:
		return
	_look.global_transform = smooth()
	_turret.rotation.y = _turret_yaw
	_gun.rotation.x = _gun_pitch


func _paint(m: Material) -> void:
	for mi: MeshInstance3D in _look.find_children("*", "MeshInstance3D", true, false):
		if not mi.has_meta("own"):
			mi.set_meta("own", mi.material_override)
		mi.material_override = m if m else mi.get_meta("own")


func _part(mesh: Mesh, m: Material, parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	parent.add_child(mi)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.75
	return m


func _make_look() -> void:
	if _parts.is_empty():
		_build()
	var skin := _mat(Color("b08d55") if team == Game.T else Color("61788f"))
	var dark := _mat(Color("353a44"))
	var glow := Fx._hot(Fx.BOLT_COLOR[game.side_of(team)], 2.2)
	var lamp := Fx._hot(Color("fff0c8"), 1.8)
	_look = Node3D.new()
	_look.top_level = true
	add_child(_look)
	_turret = Node3D.new()
	_turret.position = Vector3(0, 1.72, 0.3)
	_gun = Node3D.new()
	_gun.position = GUN - _turret.position
	_barrel = Node3D.new()
	_look.add_child(_turret)
	_turret.add_child(_gun)
	_gun.add_child(_barrel)
	for p in [["hull", skin, _look], ["tracks", dark, _look], ["hull_glow", glow, _look], ["lamp", lamp, _look],
			["turret", skin, _turret], ["turret_dark", dark, _turret], ["turret_glow", glow, _turret],
			["mantlet", skin, _gun], ["barrel", dark, _barrel], ["barrel_glow", glow, _barrel]]:
		_part(_parts[p[0]], p[1], p[2])
	# Катки из набора машин, поклажа на корме из набора бластеров
	for s: float in [-1.0, 1.0]:
		for i in 5:
			var size := 0.86 if i in [1, 2, 3] else 0.66
			var axle := Node3D.new()
			axle.position = Vector3(s * 1.62, 0.45 if i in [1, 2, 3] else 0.62, -2.05 + i * 1.02)
			_look.add_child(axle)
			_asset(MapBase.CAR + "wheel-tractor-dark-back.glb", axle, size, Vector3.ZERO)
			_wheels.append(axle)
	_asset(Weapons.DIR + "crate-medium.glb", _look, 0.95, Vector3(-0.55, 1.74, 1.85), true)
	_asset(Weapons.DIR + "crate-small.glb", _look, 0.6, Vector3(0.55, 1.74, 1.9), true)
	_beams = DayLight.beam(26.0, 34.0, 6.0)
	_beams.position = Vector3(0, 1.4, -2.95)
	_beams.rotation_degrees.x = -5.0
	_look.add_child(_beams)
	_smoke = CPUParticles3D.new()
	_smoke.emitting = false
	_smoke.amount = 26
	_smoke.lifetime = 1.8
	_smoke.local_coords = false
	_smoke.direction = Vector3.UP
	_smoke.spread = 14.0
	_smoke.gravity = Vector3(0, 0.8, 0)
	_smoke.initial_velocity_min = 1.2
	_smoke.initial_velocity_max = 2.6
	_smoke.scale_amount_min = 0.6
	_smoke.scale_amount_max = 1.4
	var m := SphereMesh.new()
	m.radius = 0.32
	m.height = 0.64
	m.radial_segments = 8
	m.rings = 4
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.12, 0.12, 0.14, 0.7)
	m.material = sm
	_smoke.mesh = m
	_smoke.position = Vector3(0, 1.8, 1.4)
	_look.add_child(_smoke)
	_engine = AudioStreamPlayer3D.new()
	var s: AudioStreamOggVorbis = load("res://Assets/Audio/Sci-Fi Sounds/Audio/spaceEngineLow_002.ogg").duplicate()
	s.loop = true
	_engine.stream = s
	_engine.unit_size = 5.0
	_engine.max_distance = 60.0
	_engine.volume_db = -60.0
	_engine.autoplay = true
	add_child(_engine)


## Модель из набора, подогнанная под размер и отцентрованная.
func _asset(path: String, parent: Node3D, size: float, at: Vector3, stand := false) -> void:
	var n: Node3D = load(path).instantiate()
	var b := Weapons.bounds(n)
	var k := size / maxf(b.size.y, maxf(b.size.x, b.size.z))
	n.scale = Vector3.ONE * k
	n.position = at - b.get_center() * k
	if stand:
		n.position.y = at.y - b.position.y * k  # at — куда поставить дном
	parent.add_child(n)


## Контур для CruiserModel._slab. Обход нужен в одну сторону, иначе стенки вывернутся наизнанку.
static func _poly(points: Array, k := 1.0) -> PackedVector2Array:
	var area := 0.0
	for i in points.size():
		area += points[i].cross(points[(i + 1) % points.size()])
	var out := CruiserModel._scaled(points, k)
	if area > 0.0:
		out.reverse()
	return out


static func _build() -> void:
	var hull := CruiserModel._begin()
	var tracks := CruiserModel._begin()
	var hull_glow := CruiserModel._begin()
	var lamp := CruiserModel._begin()
	var turret := CruiserModel._begin()
	var turret_dark := CruiserModel._begin()
	var turret_glow := CruiserModel._begin()
	var mantlet := CruiserModel._begin()
	var barrel := CruiserModel._begin()
	var barrel_glow := CruiserModel._begin()

	var deck := [Vector2(-1.0, -2.75), Vector2(1.0, -2.75), Vector2(1.68, -2.1), Vector2(1.68, 2.35), Vector2(1.35, 2.7), Vector2(-1.35, 2.7), Vector2(-1.68, 2.35), Vector2(-1.68, -2.1)]
	CruiserModel._box(hull, Vector3(0, 0.75, 0), Vector3(1.9, 0.7, 4.9))
	CruiserModel._add(hull, CruiserModel._slab([[1.0, _poly(deck, 0.97)], [1.22, _poly(deck)], [1.45, _poly(deck)], [1.74, _poly(deck, 0.83)]]))
	for s: float in [-1.0, 1.0]:
		# Гусеница: профиль сбоку (высота, длина), выдавленный по ширине
		var side := [Vector2(0.0, -1.9), Vector2(0.0, 1.9), Vector2(0.4, 2.55), Vector2(0.8, 2.6), Vector2(1.02, 2.2), Vector2(1.02, -2.2), Vector2(0.8, -2.65), Vector2(0.4, -2.6)]
		tracks.append_from(CruiserModel._slab([[-0.33, _poly(side)], [0.33, _poly(side)]]), 0, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(s * 1.32, 0, 0)))
		for i in 15:
			CruiserModel._box(tracks, Vector3(s * 1.32, 0.0, -1.9 + i * 0.27), Vector3(0.74, 0.08, 0.13))
		# Экраны над катками, фары, огни
		CruiserModel._box(hull, Vector3(s * 1.74, 1.12, 0.1), Vector3(0.07, 0.42, 4.1))
		CruiserModel._box(hull_glow, Vector3(s * 1.79, 1.16, 0.1), Vector3(0.03, 0.07, 3.4))
		CruiserModel._box(tracks, Vector3(s * 0.72, 1.34, -2.78), Vector3(0.42, 0.24, 0.2))
		CruiserModel._box(lamp, Vector3(s * 0.72, 1.34, -2.89), Vector3(0.3, 0.14, 0.04))
		CruiserModel._tube(tracks, Vector3(s * 0.95, 1.35, 2.75), 0.14, 0.18, 0.5, 10)
		CruiserModel._box(hull_glow, Vector3(s * 0.4, 1.32, 2.74), Vector3(0.3, 0.1, 0.05))
	for i in 4:
		CruiserModel._box(tracks, Vector3(0, 1.77, 1.2 + i * 0.2), Vector3(1.4, 0.05, 0.1))

	var top := [Vector2(-0.6, -1.25), Vector2(0.6, -1.25), Vector2(1.1, -0.4), Vector2(1.0, 1.15), Vector2(0.55, 1.5), Vector2(-0.55, 1.5), Vector2(-1.0, 1.15), Vector2(-1.1, -0.4)]
	CruiserModel._post(turret_dark, Vector3(0, 0.03, 0), 0.95, 0.95, 0.14)
	CruiserModel._add(turret, CruiserModel._slab([[0.08, _poly(top, 0.9)], [0.3, _poly(top)], [0.5, _poly(top, 0.97)], [0.78, _poly(top, 0.68)]]))
	CruiserModel._post(turret_dark, Vector3(0.35, 0.82, 0.25), 0.3, 0.27, 0.14)
	CruiserModel._box(turret_dark, Vector3(-0.38, 0.86, -0.1), Vector3(0.3, 0.2, 0.36))
	CruiserModel._box(turret_glow, Vector3(-0.38, 0.88, -0.29), Vector3(0.2, 0.1, 0.03))
	CruiserModel._post(turret_dark, Vector3(-0.65, 1.3, 0.95), 0.025, 0.01, 1.5)
	for s: float in [-1.0, 1.0]:
		CruiserModel._box(turret_dark, Vector3(s * 1.06, 0.36, 0.5), Vector3(0.16, 0.34, 0.9), Vector3(0, s * 0.07, 0))
		CruiserModel._box(turret_glow, Vector3(s * 1.15, 0.36, 0.5), Vector3(0.03, 0.07, 0.6), Vector3(0, s * 0.07, 0))
		for i in 3:
			CruiserModel._tube(turret_dark, Vector3(s * 0.95, 0.5, -0.55 + i * 0.16), 0.06, 0.06, 0.26, 8)

	# Лазерная пушка: два рельса, между ними светящийся сердечник с кольцами
	CruiserModel._box(mantlet, Vector3(0, 0, -0.15), Vector3(1.0, 0.5, 0.55))
	CruiserModel._tube(barrel, Vector3(0.5, 0.05, -1.0), 0.06, 0.09, 1.6, 8)
	CruiserModel._tube(barrel, Vector3(0, 0, -0.8), 0.22, 0.28, 0.9, 12)
	for s: float in [-1.0, 1.0]:
		CruiserModel._box(barrel, Vector3(0, s * 0.14, -2.2), Vector3(0.2, 0.09, 2.5))
	for i in 5:
		CruiserModel._box(barrel, Vector3(0, 0, -1.4 - i * 0.45), Vector3(0.3, 0.42, 0.1))
	CruiserModel._tube(barrel, Vector3(0, 0, -BARREL + 0.15), 0.2, 0.2, 0.3, 12)
	CruiserModel._tube(barrel_glow, Vector3(0, 0, -2.2), 0.075, 0.075, 2.5, 10)
	CruiserModel._tube(barrel_glow, Vector3(0, 0, -BARREL - 0.01), 0.12, 0.12, 0.04, 12)

	_parts = {hull = hull.commit(), tracks = tracks.commit(), hull_glow = hull_glow.commit(), lamp = lamp.commit(),
		turret = turret.commit(), turret_dark = turret_dark.commit(), turret_glow = turret_glow.commit(),
		mantlet = mantlet.commit(), barrel = barrel.commit(), barrel_glow = barrel_glow.commit()}
