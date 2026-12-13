class_name Vehicle
extends Node3D
## Машина, которую можно взорвать: дымится, горит, взрывается и остаётся обгоревшим остовом.

const SMOKE_AT := 0.65                   # доля прочности, с которой идёт дым
const FIRE_AT := 0.35                    # ниже — загорается и уже не потухнет
const BURN := 4.0                        # секунд от возгорания до взрыва
const RADIUS := 7.5
const DAMAGE := 120.0
const REPAIR := 75.0                     # восстановление в режимах с возрождением

static var _char: StandardMaterial3D

var game: Match
var center := Vector3.ZERO
var burning := false
var wreck := false
var _full := 1000.0
var _hp := 1000.0
var _fuse := 0.0
var _idle := 0.0
var _by: Actor                           # кто стрелял последним — ему и засчитают взрыв
var _whole: Node3D
var _body: StaticBody3D
var _rest := Transform3D.IDENTITY
var _smoke: CPUParticles3D
var _fire: CPUParticles3D
var _light: OmniLight3D
var _beams: Node3D                       # фары, есть не у всех
var _beams_on := false


func setup(whole: Node3D, body: StaticBody3D) -> void:
	_whole = whole
	_body = body
	_rest = whole.transform
	body.set_meta("prop", self)
	var box := whole.transform * Weapons.bounds(whole)
	center = box.get_center()
	_full = clampf(850.0 + box.get_volume() * 10.0, 1000.0, 1600.0)
	_hp = _full
	position = Vector3(center.x, box.end.y, center.z)
	_smoke = _particles(Color(0.12, 0.12, 0.14, 0.7), 18, 1.8, 2.2, 0.55, false)
	_fire = _particles(Color(1.0, 0.5, 0.12, 0.9), 26, 0.6, 2.4, 0.4, true)
	_light = OmniLight3D.new()
	_light.light_color = Color("ff8a3c")
	_light.omni_range = 7.0
	_light.light_energy = 2.5
	_light.position.y = 0.6
	_light.hide()
	add_child(_light)


## Включённые фары: машину бросили на ходу. Модели смотрят в +Z.
func add_beams() -> void:
	var b := Weapons.bounds(_whole)
	_beams = Node3D.new()
	add_child(_beams)
	_beams.global_transform = _whole.global_transform.orthonormalized()
	var s := _whole.scale
	for k: float in [-1.0, 1.0]:
		var at := Vector3((b.get_center().x + k * b.size.x * 0.3) * s.x, (b.position.y + b.size.y * 0.36) * s.y, b.end.z * s.z + 0.02)
		var dot := DayLight.bulb(0.09, Color("fff1d6"))
		dot.position = at
		_beams.add_child(dot)
	var l := DayLight.beam(15.0, 34.0, 5.0)
	l.position = Vector3(0, 0.75, b.end.z * s.z + 0.1)
	l.rotation_degrees = Vector3(-4, 180, 0)
	_beams.add_child(l)
	_beams.hide()


func set_beams(on: bool) -> void:
	_beams_on = on
	if _beams:
		_beams.visible = on and not wreck


func _particles(c: Color, amount: int, life: float, speed: float, size: float, hot: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.6, 0.1, 0.6)
	p.direction = Vector3.UP
	p.spread = 14.0
	p.gravity = Vector3(0, 0.6, 0)
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var k := Curve.new()
	k.add_point(Vector2(0, 0.4))
	k.add_point(Vector2(0.3, 1.0))
	k.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = k
	var m := SphereMesh.new()
	m.radius = size * 0.5
	m.height = size
	m.radial_segments = 8
	m.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = c
	if hot:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.material = mat
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func strike(_pos: Vector3, dmg: float, by: Actor) -> void:
	if wreck:
		_idle = 0.0
		return
	_by = by
	_hp -= dmg
	_smoke.emitting = _hp < _full * SMOKE_AT
	if not burning and _hp < _full * FIRE_AT:
		_ignite(BURN)


## Взрыв рядом. Если прочность кончилась, машина рванёт чуть позже: так выходит цепочка.
func blast(pos: Vector3, radius: float, dmg: float, by: Actor) -> void:
	var d := maxf(0.0, pos.distance_to(center) - 1.5)
	if wreck or d > radius:
		return
	strike(center, dmg * 6.0 * (1.0 - d / radius), by)
	if _hp <= 0.0:
		_fuse = minf(_fuse, randf_range(0.2, 0.45))


func _ignite(time: float) -> void:
	burning = true
	_fuse = time
	_fire.emitting = true
	_light.show()
	Sfx.at("car_fire", center, 0.0, 40.0)


func tick(delta: float) -> void:
	if burning:
		# Можно ускорить взрыв, продолжая стрелять.
		_fuse -= delta * (2.5 if _hp <= 0.0 else 1.0)
		_light.light_energy = randf_range(1.8, 3.0)
		if _fuse <= 0.0:
			_explode()
	elif wreck:
		_idle += delta
		if _idle > 12.0:
			_smoke.emitting = false
		if game.arcade() and _idle > REPAIR and not game.actors.any(func(a): return a.alive and a.global_position.distance_to(center) < 6.0):
			repair()


func _explode() -> void:
	burning = false
	wreck = true
	set_beams(_beams_on)
	_idle = 0.0
	_fire.emitting = false
	_light.hide()
	_smoke.emitting = true
	if _char == null:
		_char = StandardMaterial3D.new()
		_char.albedo_color = Color("1d1b1c")
		_char.roughness = 1.0
	_paint(_char)
	# Кузов не должен заслонять собственный взрыв.
	_body.collision_layer = 0
	game.explode(center, RADIUS, DAMAGE, _by, "car")
	_body.collision_layer = 1
	Sfx.at("explosion", center, -8.0, 120.0)
	var tilt := Basis(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized(), 0.22)
	var up := Transform3D(tilt * _rest.basis, _rest.origin + Vector3(0, 1.1, 0))
	var t := _whole.create_tween()
	t.tween_property(_whole, "transform", up, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_property(_whole, "transform", _rest, 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _paint(m: Material) -> void:
	for mi: MeshInstance3D in _whole.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = m


func repair() -> void:
	burning = false
	wreck = false
	set_beams(_beams_on)
	_hp = _full
	_idle = 0.0
	_by = null
	_fire.emitting = false
	_smoke.emitting = false
	_light.hide()
	_paint(null)
