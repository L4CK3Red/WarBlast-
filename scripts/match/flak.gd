class_name Flak
extends Node3D
## Зенитка на базе. Сама наводится на вражеский крейсер и его истребители и стреляет
## спаренными стволами. Только для вида: сбить может лишь истребитель.

const SPEED := 330.0
const GAP := 0.17                        # между выстрелами очереди
const YAW_TURN := 1.5                    # скорость наведения, рад/с
const PITCH_TURN := 1.0
const BARREL := 3.9
const IDLE_PITCH := 0.45
const MAX_SHOTS := 24
const PREY := 0.55                       # доля очередей по истребителям, когда они в воздухе
const HIT_CHANCE := 0.12                 # разрыв рядом задел истребитель

static var _parts := {}

var game: Match
var team := 0
var _yaw: Node3D
var _pitch: Node3D
var _barrels: Array[Node3D] = []
var _next := 0
var _rest_yaw := 0.0
var _burst := 0
var _wait := 0.0
var _spot := Vector3.ZERO                # точка на корпусе крейсера в его координатах
var _prey: FighterWing.Fighter           # или истребитель
var _shots: Array[Dictionary] = []
var _trails: Array[MultiMeshInstance3D] = []


func setup() -> void:
	if _parts.is_empty():
		_build()
	var side := game.side_of(team)
	var skin := _paint(Color("6f7b62"))
	var dark := _paint(Color("3c424c"))
	_yaw = Node3D.new()
	add_child(_yaw)
	_pitch = Node3D.new()
	_yaw.add_child(_pitch)
	_pitch.position = Vector3(0, 0.75, 0)
	_mesh(_parts.base, skin, _yaw)
	_mesh(_parts.glow, Fx._hot(Fx.BOLT_COLOR[side], 2.0), _yaw)
	_mesh(_parts.cradle, dark, _pitch)
	for x: float in [-0.42, 0.42]:
		var b := Node3D.new()
		_pitch.add_child(b)
		b.position.x = x
		_mesh(_parts.barrel, dark, b)
		_barrels.append(b)
	var to: Vector3 = game.map.spawns[1 - team][2] - global_position
	_rest_yaw = atan2(-to.x, -to.z)
	_yaw.rotation.y = _rest_yaw
	_pitch.rotation.x = IDLE_PITCH
	_wait = randf() * 0.8
	_trails = game.fx.tracers(side, MAX_SHOTS, self)
	for t in _trails:
		t.top_level = true
		t.global_transform = Transform3D.IDENTITY  # иначе останется сдвиг на место зенитки


func tick(delta: float) -> void:
	_move_shots(delta)
	for b in _barrels:
		b.position.z = move_toward(b.position.z, 0.0, 3.5 * delta)
	var foe: Cruiser = null
	if game.phase != Match.Phase.OVER:
		for s in game.strikes:
			if s.team != team and s.on_orbit() and s._ship:
				foe = s
				break
	var yaw := _rest_yaw
	var pitch := IDLE_PITCH
	var goal := Vector3.ZERO
	if foe:
		goal = _aim_at(foe)
		var d := goal - _pitch.global_position
		yaw = atan2(-d.x, -d.z)
		pitch = asin(clampf(d.normalized().y, -0.1, 0.99))
	var off := wrapf(yaw - _yaw.rotation.y, -PI, PI)
	_yaw.rotation.y += clampf(off, -YAW_TURN * delta, YAW_TURN * delta)
	_pitch.rotation.x = move_toward(_pitch.rotation.x, pitch, PITCH_TURN * delta)
	_wait -= delta
	if foe == null or _wait > 0.0 or absf(off) > 0.08 or absf(_pitch.rotation.x - pitch) > 0.08:
		return
	if _burst <= 0:
		_pick(foe)
		_burst = randi_range(5, 9)
		_wait = randf_range(0.7, 1.5)
		return
	_burst -= 1
	_wait = GAP
	_shoot(goal)


## Новая цель для очереди: крейсер или один из его истребителей.
func _pick(foe: Cruiser) -> void:
	var z := randf_range(-90.0, 85.0)
	_spot = Vector3(CruiserModel.half_width(z) * randf_range(-0.75, 0.75), -9.5, z)
	_prey = null
	if foe._wing and randf() < PREY:
		var flying := foe._wing.list.filter(func(f): return f.alive())
		if not flying.is_empty():
			_prey = flying.pick_random()


func _aim_at(foe: Cruiser) -> Vector3:
	if _prey and _prey.alive():
		# С упреждением: истребитель успеет пролететь, пока летит заряд
		return _prey.pos + _prey.dir * _prey.speed * (_prey.pos.distance_to(global_position) / SPEED)
	_prey = null
	return foe._ship.global_transform * _spot


func _shoot(goal: Vector3) -> void:
	var b := _barrels[_next]
	_next = 1 - _next
	var from := b.global_transform * Vector3(0, 0, -BARREL)
	b.position.z = 0.55
	game.fx.sky_blast(from, 1.1, Fx.BOLT_COLOR[game.side_of(team)], 0.12)
	Sfx.at("flak", from, 0.0, 150.0)
	if _shots.size() >= MAX_SHOTS:
		return
	var to := goal + Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
	var dist := from.distance_to(to)
	if _prey or randf() < 0.3:
		dist *= randf_range(0.86, 0.98)      # разрыв в воздухе, не долетев до брони
	_shots.append({from = from, dir = (to - from).normalized(), basis = Basis.looking_at(to - from, Vector3.RIGHT), pos = 4.0, dist = dist, prey = _prey})


func _move_shots(delta: float) -> void:
	for i in range(_shots.size() - 1, -1, -1):
		var s: Dictionary = _shots[i]
		s.pos += SPEED * delta
		if s.pos >= s.dist:
			_shots.remove_at(i)
			game.fx.sky_blast(s.from + s.dir * s.dist, randf_range(6.0, 10.0), Color("ff9a3a"), 0.4)
			if s.prey and s.prey.alive() and randf() < HIT_CHANCE:
				s.prey.hp -= 1
				s.prey.wing.struck(s.prey)
	for t in _trails:
		t.multimesh.visible_instance_count = _shots.size()
		for i in _shots.size():
			var s: Dictionary = _shots[i]
			t.multimesh.set_instance_transform(i, Transform3D(s.basis, s.from + s.dir * s.pos))


# --- Внешний вид ----------------------------------------------------------------------

func _paint(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.7
	return m


func _mesh(mesh: Mesh, m: Material, parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	parent.add_child(mi)


## Стволы смотрят в -Z, начало координат — верх постамента.
static func _build() -> void:
	var base := CruiserModel._begin()
	var glow := CruiserModel._begin()
	var cradle := CruiserModel._begin()
	var barrel := CruiserModel._begin()
	CruiserModel._post(base, Vector3(0, 0.1, 0), 1.15, 1.05, 0.3)
	CruiserModel._box(base, Vector3(0, 0.35, 0.75), Vector3(1.5, 0.6, 1.1))
	for s: float in [-1.0, 1.0]:
		CruiserModel._box(base, Vector3(s * 1.0, 0.72, 0.1), Vector3(0.2, 1.15, 1.5))
		CruiserModel._box(base, Vector3(s * 1.3, 0.75, -0.65), Vector3(0.9, 1.3, 0.1), Vector3(-0.2, s * -0.35, 0))
		CruiserModel._box(glow, Vector3(s * 1.12, 0.9, 0.2), Vector3(0.06, 0.14, 0.9))
		CruiserModel._ball(cradle, Vector3(s * 0.85, 0, 0), 0.26)
		CruiserModel._tube(cradle, Vector3(s * 0.42, 0.42, 0.5), 0.26, 0.26, 0.7, 12)
	CruiserModel._box(cradle, Vector3(0, 0, 0.15), Vector3(1.5, 0.55, 1.5))
	CruiserModel._tube(barrel, Vector3(0, 0, -BARREL / 2), 0.1, 0.13, BARREL, 10)
	CruiserModel._tube(barrel, Vector3(0, 0, -1.2), 0.19, 0.23, 1.3, 10)
	CruiserModel._tube(barrel, Vector3(0, 0, -BARREL + 0.25), 0.18, 0.15, 0.5, 10)
	_parts = {base = base.commit(), glow = glow.commit(), cradle = cradle.commit(), barrel = barrel.commit()}
