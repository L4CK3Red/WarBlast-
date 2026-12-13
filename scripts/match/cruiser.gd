class_name Cruiser
extends Node3D
## Орбитальный удар по сигналу флаера: крейсер выходит из варпа, обстреливает круг и уходит.
## Если на орбите есть вражеский крейсер, они перестреливаются, но это только картинка.

const RADIUS := 10.0                     # радиус обстрела
const ARRIVE := 2.0                      # секунд от сигнала до появления корабля
const FIRE_FROM := 3.6                   # первый залп: столько времени есть, чтобы убежать
const FIRE_TIME := 20.0
const LEAVE := FIRE_FROM + FIRE_TIME + 1.2
const WARP_IN := 1.1
const WARP_OUT := 1.9
const CHARGE := 0.62                     # доля ухода, пока разгораются двигатели
const SALVO_EVERY := 1.35                # пауза между залпами
const SALVO_GAP := 0.24                  # между двумя снарядами залпа: «бам-бам»
const BLAST := 7.0                       # радиус взрыва одного заряда
const DAMAGE := 110.0
const BOLT_SPEED := 230.0                # медленнее обычных зарядов: так виден вес
const BOLT_LENGTH := 12.0
const SIZE := 1.5                        # масштаб корабля: длина корпуса 235 * SIZE метров
const HEIGHT := 250.0
const SHIFT := 175.0                     # корабль висит со стороны своей базы
const SAFE_BASE := 13.0                  # в режимах с возрождением базы не обстреливаются

const TURRET_TURN := 3.5                 # скорость поворота башен
# Скорострелки: очередь ложится строчкой, урон слабый, зато не дают стоять на месте
const GUN_TURN := 7.0
const GUN_GAP := 0.09
const GUN_SPEED := 420.0
const GUN_DAMAGE := 10.0
const GUN_REACH := 1.5                   # заденет бойца не дальше этого от места попадания
const MAX_TRACERS := 160

var game: Match
var by: Actor
var team := 0
var center := Vector3.ZERO
var age := 0.0
var _ship: CruiserModel
var _base := Transform3D.IDENTITY
var _salvo: CruiserModel.Turret
var _tracers: Array[Dictionary] = []
var _trails: Array[MultiMeshInstance3D] = []
var _marker: Node3D
var _shot := 0.0
var _second := false                     # следующий снаряд — второй в залпе
var _duel := 0.0
var _bolts: Array[Dictionary] = []
var _left := false
var _rift := false
var _wing: FighterWing                   # истребители, если на орбите есть враг


func _ready() -> void:
	_make_marker()
	var own: Vector3 = game.map.spawns[team][2]
	var axis: Vector3 = own - game.map.spawns[1 - team][2]
	axis.y = 0.0
	axis = axis.normalized()
	var heading := axis.rotated(Vector3.UP, PI / 2)
	var mid: Vector2 = game.map.bounds.get_center()
	var n := game.strikes.filter(func(s): return s.team == team).size()
	var pos := Vector3(mid.x, HEIGHT + 70.0 * n, mid.y) + axis * (SHIFT + 170.0 * n) - heading * 15.0
	_base = Transform3D(Basis.looking_at(heading), pos)


func firing() -> bool:
	return age > FIRE_FROM and age < FIRE_FROM + FIRE_TIME


func on_orbit() -> bool:
	return age > ARRIVE + WARP_IN and age < LEAVE


## Опасно ли бойцу стоять в этом месте. Своих, кроме вызвавшего, удар не задевает.
func threatens(a: Actor, margin := 2.0) -> bool:
	if age > FIRE_FROM + FIRE_TIME or (a.team == team and a != by):
		return false
	var d := a.global_position - center
	return Vector2(d.x, d.z).length() < RADIUS + margin


## false — корабль ушёл и всё долетело.
func tick(delta: float) -> bool:
	age += delta
	if game.phase == Match.Phase.OVER:
		age = maxf(age, LEAVE)
	_move_bolts(delta)
	_move_tracers(delta)
	if age >= ARRIVE - 0.35 and not _rift:
		_rift = true
		game.fx.warp(_base, true)  # след появляется чуть раньше корабля
	if age >= ARRIVE and _ship == null and not _left:
		_ship = CruiserModel.new()
		add_child(_ship)
		_ship.setup(game.side_of(team))
		_trails = game.fx.tracers(game.side_of(team), MAX_TRACERS, self)
		Sfx.ui("warp_in")
		game.hud.shake(0.15)
	if _ship:
		_fly()
		if _ship:
			_aim_turrets(delta)
	if firing():
		_shot -= delta
		if _shot <= 0.0:
			_second = not _second
			_shot = SALVO_GAP if _second else SALVO_EVERY
			_bombard()
	if on_orbit():
		_duel -= delta
		if _duel <= 0.0:
			_duel = randf_range(0.2, 0.6)
			_fight()
		_rattle(delta)
	_tick_wing(delta)
	if _marker and age > FIRE_FROM + FIRE_TIME:
		_marker.queue_free()
		_marker = null
	return not _left or not _bolts.is_empty() or not _tracers.is_empty() or _wing != null and not _wing.done()


func _enemy() -> Cruiser:
	for s in game.strikes:
		if s.team != team and s.on_orbit() and s._ship:
			return s
	return null


## Истребители вылетают, если драться есть с кем и хватит времени.
func _tick_wing(delta: float) -> void:
	var foe := _enemy()
	var last := LEAVE - FighterWing.RECALL
	if _wing == null and foe and on_orbit() and maxf(age, foe.age) < last - 5.0:
		_wing = FighterWing.new()
		_wing.cruiser = self
		add_child(_wing)
		_wing.setup()
	if _wing == null:
		return
	if age > last:
		_wing.recall()
	elif foe == null:
		_wing.recall(true)                 # враг ушёл, а свой крейсер остаётся: все в ангар
	_wing.tick(delta, foe)


## Трассер без урона. spark — в конце вспышка на броне.
func tracer(from: Vector3, to: Vector3, spark: bool) -> void:
	if _tracers.size() < MAX_TRACERS:
		_tracers.append({from = from, dir = (to - from).normalized(), basis = Basis.looking_at(to - from), pos = 0.0, dist = from.distance_to(to), hit = {to = to}, real = false, spark = spark})


func _fly() -> void:
	var pos := _base.origin - _base.basis.z * (age - ARRIVE) * 1.4
	var stretch := Vector3.ONE
	var glow := 1.0 + 0.12 * sin(age * 31.0)
	if age < ARRIVE + WARP_IN:
		var k := 1.0 - (age - ARRIVE) / WARP_IN
		pos += _base.basis.z * 1500.0 * pow(k, 4.0)  # влетает и мягко тормозит
		var thin := 1.0 - 0.45 * pow(k, 3.0)
		stretch = Vector3(thin, thin, 1.0 + 4.0 * pow(k, 3.0))
		glow += 1.5 * k
	elif age > LEAVE:
		var k := (age - LEAVE) / WARP_OUT
		if k >= 1.0:
			_ship.queue_free()
			_ship = null
			_left = true
			return
		# Двигатели разгораются, корабль чуть подаётся назад, потом срывается с места
		var c := minf(k / CHARGE, 1.0)
		glow += 1.8 * c * c
		pos += _base.basis.z * 7.0 * smoothstep(0.0, 1.0, c)
		var j := maxf(0.0, (k - CHARGE) / (1.0 - CHARGE))
		pos -= _base.basis.z * 1900.0 * pow(j, 3.0)
		stretch = Vector3(1.0 - 0.5 * j, 1.0 - 0.5 * j, 1.0 + 4.0 * j * j)
		if j > 0.0 and not _ship.has_meta("gone"):
			_ship.set_meta("gone", true)
			Sfx.ui("warp_out")
			game.fx.warp(Transform3D(_base.basis, pos), false)
			if _wing:
				_wing.jump()
	_ship.animate(age, glow)
	_ship.transform = Transform3D(_base.basis * Basis.from_scale(stretch * SIZE), pos)


# --- Стрельба --------------------------------------------------------------------

func _aim_turrets(delta: float) -> void:
	var foe := _enemy()
	var to_ship := _ship.global_transform.affine_inverse()
	var side := signf((to_ship * foe._ship.global_position).x) if foe else 0.0
	for t: CruiserModel.Turret in _ship.turrets + _ship.guns:
		# Борт, обращённый к врагу, занят перестрелкой, остальные бьют по земле
		var want := foe if foe and t.node.position.x * side > 1.0 else null
		if t.foe != want or t.spot == Vector3.ZERO:
			t.foe = want
			_pick_spot(t)
		var dir := to_ship * _target(t) - t.node.position
		var goal := Basis.looking_at(dir, Vector3.BACK)
		t.node.basis = t.node.basis.orthonormalized().slerp(goal, 1.0 - exp(-(GUN_TURN if t.flash else TURRET_TURN) * delta))
		for b in t.barrels:
			b.position.z = move_toward(b.position.z, 0.0, 14.0 * delta)
		if t.flash and t.barrels[0].position.z < 0.7:
			t.flash.hide()


func _pick_spot(t: CruiserModel.Turret) -> void:
	if t.foe:
		var z := randf_range(-70.0, 90.0)
		t.spot = Vector3(CruiserModel.half_width(z) * 0.95, randf_range(-6.0, 7.0), z)
		if (t.foe._ship.global_transform.affine_inverse() * _ship.global_position).x < 0.0:
			t.spot.x = -t.spot.x
	else:
		var r := RADIUS * sqrt(randf())
		var a := randf() * TAU
		t.spot = center + Vector3(cos(a) * r, 0, sin(a) * r)


func _target(t: CruiserModel.Turret) -> Vector3:
	return t.foe._ship.global_transform * t.spot if t.foe else t.spot


## Выстрел очередного ствола: откат и точка дула.
func _muzzle(t: CruiserModel.Turret) -> Vector3:
	var b := t.barrels[t.next]
	t.next = (t.next + 1) % t.barrels.size()
	var pos := b.global_transform * Vector3(0, 0, -t.length)
	b.position.z = 1.2 if t.flash else 7.0
	return pos


## Тяжёлый снаряд по земле. Оба снаряда залпа выпускает одна башня.
func _bombard() -> void:
	if _second or _salvo == null or _salvo.foe:
		_salvo = _ship.turrets.filter(func(t): return t.foe == null).pick_random()
	_pick_spot(_salvo)
	var from := _muzzle(_salvo)
	if not _near_base(_salvo.spot):
		_launch(from, _trace(from, _salvo.spot).to, true)


func _near_base(p: Vector3) -> bool:
	for t in 2:
		if game.arcade() and p.distance_to(game.map.spawns[t][2]) < SAFE_BASE:
			return true
	return false


## Куда на самом деле попадёт выстрел по точке p: крыша, стена или купол прикрывают.
func _trace(from: Vector3, p: Vector3) -> Dictionary:
	var dir := (p - from).normalized()
	# Луч начинаем внутри карты, иначе он упрётся в невидимые стены по краям
	var area: Rect2 = game.map.bounds.grow(-0.8)
	var back := 45.0
	while back > 2.0 and not area.has_point(Vector2(p.x - dir.x * back, p.z - dir.z * back)):
		back -= 1.0
	var start := p - dir * back
	var hit := game.ray_world(start, p + dir * 14.0)
	var out := {to = p, normal = Vector3.UP, prop = null, dome = null}
	if not hit.is_empty():
		out.to = hit.position + hit.normal * 0.3
		out.normal = hit.normal
		if hit.collider.has_meta("prop"):
			out.prop = hit.collider.get_meta("prop")
	var dist: float = start.distance_to(out.to)
	for d in game.domes:
		var t := d.ray(start, dir)
		if t >= 0.0 and t < dist:
			dist = t
			out.to = start + dir * (t - 0.4)
			out.dome = d
			out.prop = null
	return out


## Скорострелки: каждая сама чередует очереди и паузы.
func _rattle(delta: float) -> void:
	for g in _ship.guns:
		g.wait -= delta
		if g.wait > 0.0 or (g.foe == null and not firing()):
			continue
		if g.burst <= 0:
			g.burst = randi_range(8, 13)
			g.wait = randf_range(0.9, 2.3)
			_pick_spot(g)
			var a := randf() * TAU
			g.sweep = Vector3(0, 0, randf_range(-2.0, 2.0)) if g.foe else Vector3(cos(a), 0, sin(a)) * randf_range(0.4, 0.9)
			continue
		g.burst -= 1
		g.wait = GUN_GAP
		g.spot += g.sweep
		var from := _muzzle(g)
		g.flash.show()
		g.flash.rotation.z = randf() * TAU
		if g.burst % 3 == 0:
			Sfx.at("cruiser_gun", from, -5.0 if g.foe else 0.0, 600.0, 0.08)
		if _tracers.size() >= MAX_TRACERS or g.foe == null and _near_base(g.spot):
			continue
		var hit := {to = _target(g)} if g.foe else _trace(from, g.spot)
		var to: Vector3 = hit.to
		_tracers.append({from = from, dir = (to - from).normalized(), basis = Basis.looking_at(to - from), pos = 0.0, dist = from.distance_to(to), hit = hit, real = g.foe == null})


func _move_tracers(delta: float) -> void:
	if _trails.is_empty():
		return
	for i in range(_tracers.size() - 1, -1, -1):
		var b: Dictionary = _tracers[i]
		b.pos += GUN_SPEED * delta
		if b.pos >= b.dist:
			_tracers.remove_at(i)
			if b.real:
				_pepper(b.hit, b.from)
			elif b.get("spark", true) and randf() < 0.4:
				game.fx.sky_blast(b.hit.to, 5.0, Color("ff8a3a"), 0.25)
	for m in _trails:
		m.multimesh.visible_instance_count = _tracers.size()
		for i in _tracers.size():
			var b: Dictionary = _tracers[i]
			m.multimesh.set_instance_transform(i, Transform3D(b.basis, b.from + b.dir * b.pos))


## Мелкий заряд попал: искры и слабый урон тем, кто рядом.
func _pepper(hit: Dictionary, from: Vector3) -> void:
	var to: Vector3 = hit.to
	if is_instance_valid(hit.dome) and hit.dome:
		hit.dome.struck(to, GUN_DAMAGE, by)
		return
	if is_instance_valid(hit.prop) and hit.prop:
		hit.prop.strike(to - hit.normal * 0.35, GUN_DAMAGE, by)
	if randf() < 0.5:
		game.fx.impact(to - hit.normal * 0.3, hit.normal, game.side_of(team))
	else:
		game.fx.burst(to, hit.normal, Color("6b6054"), 5, 5.0, 0.07, 0.5)
	for a in game.actors:
		if not a.alive or a.team == team and a != by or a.chest_pos().distance_to(to) > GUN_REACH:
			continue
		if a.shield_faces(from):
			a.shield_struck(GUN_DAMAGE, a.chest_pos() + (from - a.chest_pos()).normalized() * Actor.SHIELD_R)
			continue
		a.hurt(GUN_DAMAGE, by, "flare", "body", from)
		if by.is_player and a != by:
			game.hud.hitmark(false, not a.alive)


func _fight() -> void:
	var ready := _ship.turrets.filter(func(t): return t.foe and is_instance_valid(t.foe) and t.foe._ship)
	if ready.is_empty():
		return
	var t: CruiserModel.Turret = ready.pick_random()
	_launch(_muzzle(t), _target(t), false)
	_pick_spot(t)  # до следующего выстрела башня успеет довернуться


func _launch(from: Vector3, to: Vector3, real: bool) -> void:
	var side := game.side_of(team)
	var n := game.fx.heavy_bolt(side, BOLT_LENGTH)
	add_child(n)
	n.look_at_from_position(from, to)
	_bolts.append({node = n, from = from, to = to, dir = (to - from).normalized(), pos = 0.0, dist = from.distance_to(to), real = real})
	game.fx.sky_blast(from, 13.0 if real else 8.0, Fx.BOLT_COLOR[side], 0.18)
	Sfx.at("cruiser_shot", from, 0.0 if real else -7.0, 700.0)


func _move_bolts(delta: float) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		var b: Dictionary = _bolts[i]
		b.pos += BOLT_SPEED * delta
		if b.pos < b.dist:
			b.node.position = b.from + b.dir * b.pos
			continue
		_bolts.remove_at(i)
		b.node.queue_free()
		if b.real:
			game.explode(b.to, BLAST, DAMAGE, by, "flare")
			game.fx.heavy_blast(b.to, game.side_of(team))
			Sfx.at("cruiser_hit", b.to, 0.0, 260.0)
			var cam := get_viewport().get_camera_3d()
			if cam:
				game.hud.shake(clampf(1.0 - cam.global_position.distance_to(b.to) / 55.0, 0.0, 0.9))
		else:
			game.fx.sky_blast(b.to, randf_range(14.0, 24.0), Color("ff6a1a"), 0.6)


# --- Внешний вид ---------------------------------------------------------------------

func _mesh(m: Mesh, material: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Луч и круг на земле: видно всем, куда сейчас прилетит.
func _make_marker() -> void:
	_marker = Node3D.new()
	add_child(_marker)
	_marker.position = center
	var color: Color = Fx.BOLT_COLOR[game.side_of(team)]
	var ring := CylinderMesh.new()
	ring.top_radius = RADIUS
	ring.bottom_radius = RADIUS
	ring.height = 6.0 if game.map.terrain else 3.0
	ring.radial_segments = 56
	ring.cap_top = false
	ring.cap_bottom = false
	var shader := Shader.new()
	shader.code = Zones.WALL
	var sm := ShaderMaterial.new()
	sm.shader = shader
	sm.set_shader_parameter("tint", color)
	_mesh(ring, sm, _marker).position.y = 0.6
	var beam := CylinderMesh.new()
	beam.top_radius = 0.1
	beam.bottom_radius = 0.22
	beam.height = 120.0
	var bm := Fx._hot(color.lightened(0.25), 2.5)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color.a = 0.55
	_mesh(beam, bm, _marker).position.y = 60.0
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = 3.0
	l.omni_range = 9.0
	l.position.y = 1.0
	_marker.add_child(l)
	var t := l.create_tween().set_loops()
	t.tween_property(l, "light_energy", 0.8, 0.35)
	t.tween_property(l, "light_energy", 3.0, 0.35)
