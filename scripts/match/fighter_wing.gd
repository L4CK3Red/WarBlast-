class_name FighterWing
extends Node3D
## Истребители крейсера. Вылетают, когда на орбите есть враг, и дерутся с его звеном.
## Только картинка: на бой внизу они не влияют, подбитые падают за пределами карты.

const COUNT := 12
const SIZE := 0.55                       # мельче — крейсеры рядом кажутся огромнее
const LAUNCH_GAP := 0.18                 # вылетают из ангара друг за другом
const SPEED := 78.0
const TURN := 1.9                        # скорость поворота, рад/с
const FIRE_RANGE := 150.0
const HIT_CHANCE := 0.11
const HP := 4
const RECALL := 4.5                      # за сколько секунд до ухода крейсера отбой
const ARENA := 190.0                     # дальше от середины боя не улетают
const HANGAR := Vector3(0, -17, 44)      # в координатах корабля
const GRAVITY := 15.0

enum State {WAIT, LAUNCH, FIGHT, LAND, ESCORT, JUMP, FALL, GONE}


class Fighter:
	var node: Node3D
	var wing: FighterWing
	var state := State.WAIT
	var pos := Vector3.ZERO
	var dir := Vector3.DOWN
	var speed := SPEED
	var bank := 0.0
	var spin := 0.0
	var time := 0.0                      # сколько длится текущее состояние
	var hp := HP
	var target: Fighter
	var think := 0.0
	var away := 0.0                      # пролетел мимо цели, ещё столько отходит
	var weave := Vector3.ZERO            # манёвр: сбивает погоню с хвоста
	var gun := 0.0
	var slot := Vector3.ZERO             # место рядом с крейсером перед прыжком
	var fall := Vector3.ZERO

	func alive() -> bool:
		return state in [State.LAUNCH, State.FIGHT]


static var _parts := {}

var cruiser: Cruiser
var list: Array[Fighter] = []
var _recalled := false


func setup() -> void:
	if _parts.is_empty():
		_build()
	var side := cruiser.game.side_of(cruiser.team)
	var color: Color = Fx.BOLT_COLOR[side]
	var skin := _paint(Color("c3cad6"))
	var trim := _paint(color.lerp(Color("3a4254"), 0.25))
	var fire := Fx._hot(color.lerp(Color.WHITE, 0.45), 3.0)
	for i in COUNT:
		var f := Fighter.new()
		f.wing = self
		f.time = -i * LAUNCH_GAP
		f.slot = Vector3((1.0 if i % 2 else -1.0) * (88.0 + 13.0 * (i / 2)), -14.0 - 5.0 * (i % 3), -30.0 + 26.0 * (i / 2))
		f.node = Node3D.new()
		add_child(f.node)
		f.node.hide()
		for part in [[_parts.body, skin], [_parts.trim, trim], [_parts.flame, fire]]:
			var mi := MeshInstance3D.new()
			mi.mesh = part[0]
			mi.material_override = part[1]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			f.node.add_child(mi)
		list.append(f)


func done() -> bool:
	return list.all(func(f): return f.state == State.GONE)


## Бой окончен: часть садится в ангар, часть пристраивается к крейсеру для прыжка.
func recall(landing_only := false) -> void:
	if _recalled:
		return
	_recalled = true
	for f in list:
		if f.state == State.WAIT:
			f.state = State.GONE
		elif f.alive():
			_go(f, State.LAND if landing_only or randf() < 0.5 else State.ESCORT)


func jump() -> void:
	recall()
	for f in list:
		if f.state in [State.LAND, State.ESCORT]:
			_go(f, State.JUMP)
			cruiser.game.fx.warp_streak(Transform3D(cruiser._base.basis, f.pos))


func tick(delta: float, foe: Cruiser) -> void:
	for f in list:
		f.time += delta
		match f.state:
			State.WAIT:
				if f.time >= 0.0 and cruiser._ship:
					_go(f, State.LAUNCH)
					f.pos = _at_ship(HANGAR)
					f.dir = (Vector3.DOWN + cruiser._base.basis.x * randf_range(-0.5, 0.5)).normalized()
					f.node.show()
			State.LAUNCH:
				f.speed = lerpf(40.0, SPEED, minf(f.time, 1.0))
				_steer(f, Vector3(f.dir.x, -0.25, f.dir.z) - cruiser._base.basis.z * 0.6, TURN, delta)
				if f.time > 1.3:
					_go(f, State.FIGHT)
			State.FIGHT:
				_fight(f, foe, delta)
			State.LAND:
				_land(f, delta)
			State.ESCORT:
				var spot := _at_ship(f.slot)
				var d := f.pos.distance_to(spot)
				# Рядом с местом выравнивается по курсу крейсера и держится возле него
				f.speed = lerpf(f.speed, clampf(d * 0.9, 1.4, SPEED * 1.4), 1.0 - exp(-4.0 * delta))
				_steer(f, (spot - f.pos) / maxf(d, 1.0) if d > 25.0 else -cruiser._base.basis.z, TURN * 2.0, delta)
				if d < 25.0:
					f.pos = f.pos.lerp(spot, 1.0 - exp(-1.5 * delta))
			State.JUMP:
				f.dir = f.dir.slerp(-cruiser._base.basis.z, 1.0 - exp(-12.0 * delta)).normalized()
				f.speed = 80.0 + 2400.0 * f.time * f.time
				f.bank = lerpf(f.bank, 0.0, 0.1)
				if f.time > 0.75:
					_gone(f)
			State.FALL:
				_tumble(f, delta)
		if f.state in [State.WAIT, State.GONE]:
			continue
		if f.state != State.FALL:
			f.pos += f.dir * f.speed * delta
		_place(f)


func _go(f: Fighter, s: State) -> void:
	f.state = s
	f.time = 0.0


func _gone(f: Fighter) -> void:
	f.state = State.GONE
	f.node.hide()


func _at_ship(local: Vector3) -> Vector3:
	return cruiser._ship.global_transform * local if cruiser._ship else cruiser._base * (local * Cruiser.SIZE)


func _place(f: Fighter) -> void:
	var up := Vector3.UP if absf(f.dir.y) < 0.97 else cruiser._base.basis.z
	var b := Basis.looking_at(f.dir, up) * Basis(Vector3.BACK, f.bank + f.spin)
	if f.state == State.JUMP:
		b = b * Basis.from_scale(Vector3(1, 1, 1.0 + f.time * 9.0))
	f.node.transform = Transform3D(b * Basis.from_scale(Vector3.ONE * SIZE), f.pos)


## Поворот носа к нужному направлению с креном в сторону виража.
func _steer(f: Fighter, want: Vector3, turn: float, delta: float) -> void:
	if want.length_squared() < 0.0001:
		return
	want = want.normalized()
	var angle := f.dir.angle_to(want)
	if angle > 0.001:
		var axis := f.dir.cross(want)
		axis = axis.normalized() if axis.length_squared() > 0.00001 else Vector3.UP
		f.dir = f.dir.rotated(axis, minf(angle, turn * delta)).normalized()
		var lean := clampf(axis.y * minf(angle * 2.0, 1.0), -1.0, 1.0) * 1.25
		f.bank = lerpf(f.bank, lean, 1.0 - exp(-4.0 * delta))


# --- Воздушный бой ----------------------------------------------------------------

func _fight(f: Fighter, foe: Cruiser, delta: float) -> void:
	f.think -= delta
	f.away -= delta
	f.gun -= delta
	var rivals: Array[Fighter] = []
	if foe and foe._wing:
		rivals = foe._wing.list.filter(func(o): return o.alive())
	if f.think <= 0.0 or f.target and not f.target.alive():
		f.think = randf_range(2.5, 5.0)
		f.weave = Vector3(randf_range(-1, 1), randf_range(-0.7, 0.7), randf_range(-1, 1))
		f.target = null
		var best := INF
		for o in rivals:
			var d := o.pos.distance_to(f.pos) * randf_range(0.5, 1.6)
			if d < best:
				best = d
				f.target = o
	# Врагов в воздухе не осталось — заходит на вражеский крейсер
	var goal := f.pos + f.dir * 100.0
	if f.target:
		goal = f.target.pos + f.target.dir * 12.0
	elif foe and foe._ship:
		goal = foe._ship.global_position + Vector3(0, -30, 0)
	var to := goal - f.pos
	var dist := to.length()
	if dist < (26.0 if f.target else 130.0) and f.away <= 0.0:
		f.away = randf_range(0.8, 1.7)
	var want := to / maxf(dist, 1.0)
	if f.away > 0.0:
		want = (f.dir + f.weave * 0.9).normalized()
	elif rivals.any(func(o): return o.target == f and o.pos.distance_to(f.pos) < 90.0 and o.dir.dot((f.pos - o.pos).normalized()) > 0.85):
		want = (want + f.weave * 1.1).normalized()  # кто-то на хвосте: уворачивается
	want += _keep_clear(f, foe)
	_steer(f, want, TURN, delta)
	f.speed = lerpf(f.speed, SPEED * (1.12 if f.away > 0.0 else 1.0), 1.0 - exp(-2.0 * delta))
	if f.gun <= 0.0 and f.away <= 0.0 and dist < FIRE_RANGE * (1.0 if f.target else 1.6) and f.dir.angle_to(to) < 0.2:
		f.gun = 0.13 if randf() < 0.85 else 0.7
		_shoot(f, goal)


## Не залетать в корпуса крейсеров, под горы и слишком далеко.
func _keep_clear(f: Fighter, foe: Cruiser) -> Vector3:
	var push := Vector3.ZERO
	for c: Cruiser in [cruiser, foe]:
		if c == null or c._ship == null:
			continue
		var local := c._base.basis.inverse() * (f.pos + f.dir * 30.0 - c._ship.global_position)
		var box := Vector3(125, 48, 215)
		if absf(local.x) < box.x and absf(local.y) < box.y and absf(local.z) < box.z:
			push += Vector3.UP * (2.5 if local.y > 8.0 else -2.5)
	var mid: Vector2 = cruiser.game.map.bounds.get_center()
	var off := Vector3(mid.x, Cruiser.HEIGHT - 25.0, mid.y) - f.pos
	if off.length() > ARENA:
		push += off.normalized() * 1.5
	if f.pos.y < 135.0:
		push += Vector3.UP * 2.0
	for o in list:
		if o != f and o.alive() and o.pos.distance_squared_to(f.pos) < 400.0:
			push += (f.pos - o.pos).normalized() * 0.5
	return push


func _shoot(f: Fighter, goal: Vector3) -> void:
	var from := f.pos + f.dir * 5.0
	var to := goal + Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))
	cruiser.tracer(from, from + (to - from) * (1.4 if f.target else 1.0), f.target == null)
	if randf() < 0.2:
		Sfx.at("cruiser_gun", from, -8.0, 500.0, 0.1)
	if f.target and randf() < HIT_CHANCE:
		f.target.hp -= 1
		f.target.wing.struck(f.target)


func struck(f: Fighter) -> void:
	if not f.alive():
		return
	if f.hp > 0:
		cruiser.game.fx.sky_blast(f.pos, 3.0, Color("ff8a3a"), 0.25)
		return
	Sfx.at("fighter_down", f.pos, 0.0, 600.0)
	cruiser.game.fx.sky_blast(f.pos, 10.0, Color("ff6a1a"), 0.6)
	if randf() < 0.3:
		_gone(f)                         # разлетелся сразу
		return
	_go(f, State.FALL)
	f.fall = f.dir * f.speed
	f.node.get_child(2).hide()
	f.node.add_child(_smoke())


## Подбитый уходит по дуге наружу, чтобы упасть за картой, и взрывается у земли.
func _tumble(f: Fighter, delta: float) -> void:
	var mid: Vector2 = cruiser.game.map.bounds.get_center()
	var out := Vector3(f.pos.x - mid.x, 0, f.pos.z - mid.y)
	out = out.normalized() if out.length() > 5.0 else Vector3(f.dir.x, 0, f.dir.z).normalized()
	var flat := Vector3(f.fall.x, 0, f.fall.z).lerp(out * 85.0, 1.0 - exp(-1.3 * delta))
	f.fall = Vector3(flat.x, f.fall.y - GRAVITY * delta, flat.z)
	f.pos += f.fall * delta
	f.dir = f.dir.slerp(f.fall.normalized(), 1.0 - exp(-2.0 * delta)).normalized()
	f.spin += 5.0 * delta
	if f.pos.y < 6.0:
		cruiser.game.fx.sky_blast(f.pos, 24.0, Color("ff6a1a"), 0.8)
		Sfx.at("fighter_down", f.pos, 3.0, 700.0)
		_gone(f)


func _land(f: Fighter, delta: float) -> void:
	var door := _at_ship(HANGAR)
	var gate := _at_ship(HANGAR + Vector3(0, -38, 30))
	# Сначала под корму, потом вверх в ангар
	if f.think >= 0.0 and f.pos.distance_to(gate) < 45.0:
		f.think = -1.0
	elif f.think < 0.0 and f.time < 0.1:
		f.think = 0.0
	var goal := door if f.think < 0.0 else gate
	_steer(f, goal - f.pos, TURN * 2.2, delta)
	f.speed = lerpf(f.speed, 50.0 if goal == door else SPEED * 1.5, 1.0 - exp(-3.0 * delta))
	if goal == door and f.pos.distance_to(door) < 14.0:
		_gone(f)


# --- Внешний вид ----------------------------------------------------------------------

func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.12
	return m


func _smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 110
	p.lifetime = 2.0
	p.local_coords = false
	p.direction = Vector3.BACK
	p.spread = 12.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, 2, 0)
	p.scale_amount_min = 1.6
	p.scale_amount_max = 3.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color("ff8a30"))
	ramp.set_color(1, Color("3a3a40"))
	ramp.add_point(0.18, Color("55504e"))
	p.color_ramp = ramp
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 8
	m.rings = 4
	var mt := StandardMaterial3D.new()
	mt.vertex_color_use_as_albedo = true
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.disable_fog = true
	m.material = mt
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Нос в -Z, длина около 16 метров до уменьшения в SIZE раз.
static func _build() -> void:
	var body := CruiserModel._begin()
	var trim := CruiserModel._begin()
	var flame := CruiserModel._begin()
	CruiserModel._tube(body, Vector3(0, 0, -3), 0.25, 1.3, 10, 10)
	CruiserModel._tube(body, Vector3(0, 0, 4), 1.3, 1.0, 4, 10)
	CruiserModel._ball(trim, Vector3(0, 0.85, -1.4), 0.85, 1.3)
	for s: float in [-1.0, 1.0]:
		# Крылья обратной стреловидности и двигатели на них
		var wing := PackedVector2Array([Vector2(0.8 * s, -1.0), Vector2(7.2 * s, -4.4), Vector2(7.2 * s, -1.8), Vector2(0.8 * s, 4.8)])
		CruiserModel._add(body, CruiserModel._slab([[-0.25, wing], [0.25, wing]]))
		CruiserModel._box(trim, Vector3(4.6 * s, 0.0, -0.9), Vector3(1.5, 0.64, 3.0), Vector3(0, 0.25 * s, 0))
		CruiserModel._tube(body, Vector3(2.5 * s, 0, 3.2), 0.8, 1.05, 6, 10)
		CruiserModel._tube(body, Vector3(7.2 * s, 0, -4.4), 0.16, 0.35, 5.5, 6)
		CruiserModel._box(trim, Vector3(2.5 * s, 1.7, 4.4), Vector3(0.3, 2.6, 2.4), Vector3(0, 0, -0.3 * s))
		CruiserModel._tube(flame, Vector3(2.5 * s, 0, 10.4), 0.85, 0.05, 8.5, 10)
	_parts = {body = body.commit(), trim = trim.commit(), flame = flame.commit()}
