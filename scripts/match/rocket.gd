class_name Rocket
extends Node3D
## Ракета гранатомёта «Таран»: летит заметно медленнее заряда, поэтому по едущему танку нужно упреждение.

const SPEED := 52.0
const RADIUS := 5.0
const DAMAGE := 95.0                     # взрывом по пехоте
const DIRECT := 260.0                    # добавка при попадании прямо в танк: вместе со взрывом около трети брони

var game: Match
var by: Actor
var dir := Vector3.FORWARD
var _age := 0.0
var _trail: CPUParticles3D


func _ready() -> void:
	var m: Node3D = load(Weapons.DIR + "bullet-foam-thick.glb").instantiate()
	var b := Weapons.bounds(m)
	var k := 0.42 / maxf(b.size.x, maxf(b.size.y, b.size.z))
	var along := b.size.y >= b.size.z
	m.scale = Vector3.ONE * k
	if along:
		m.rotation.x = -PI / 2
	m.position = m.basis * -b.get_center()
	add_child(m)
	var flame := DayLight.bulb(0.09, Color("ff9a3c"))
	flame.position.z = 0.26
	add_child(flame)
	var l := OmniLight3D.new()
	l.light_color = Color("ff9a4a")
	l.light_energy = 2.5
	l.omni_range = 6.0
	l.position.z = 0.4
	add_child(l)
	_trail = CPUParticles3D.new()
	_trail.amount = 150
	_trail.lifetime = 1.1
	_trail.local_coords = false
	_trail.direction = Vector3.BACK
	_trail.spread = 8.0
	_trail.gravity = Vector3(0, 0.5, 0)
	_trail.initial_velocity_min = 1.0
	_trail.initial_velocity_max = 2.5
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(0.4, 1.0))
	c.add_point(Vector2(1, 0.0))
	_trail.scale_amount_curve = c
	var s := SphereMesh.new()
	s.radius = 0.17
	s.height = 0.34
	s.radial_segments = 8
	s.rings = 4
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.82, 0.82, 0.85, 0.5)
	s.material = sm
	_trail.mesh = s
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.position.z = 0.3
	add_child(_trail)


func _physics_process(delta: float) -> void:
	_age += delta
	var from := global_position
	var dist := SPEED * delta
	var hit := game.ray_world(from, from + dir * dist)
	var struck := not hit.is_empty()
	if struck:
		dist = from.distance_to(hit.position)
	for d in game.domes:
		var t := d.ray(from, dir)
		if t >= 0.0 and t < dist:
			dist = t
			struck = true
			hit = {}
	for a in game.actors:
		if a.alive and a.team != by.team and a.tank == null:
			var near := Geometry3D.get_closest_point_to_segment(a.chest_pos(), from, from + dir * dist)
			if near.distance_to(a.chest_pos()) < 0.6:
				dist = from.distance_to(near)
				struck = true
				hit = {}
	global_position = from + dir * dist
	if not struck and _age < 4.0:
		return
	if not hit.is_empty() and hit.collider is Tank and hit.collider.team != by.team:
		hit.collider.damage(DIRECT, by)
	# Дым рассеивается сам, уже без ракеты
	_trail.emitting = false
	_trail.reparent(game)
	get_tree().create_timer(1.5, false).timeout.connect(_trail.queue_free)
	game.explode(global_position - dir * 0.2, RADIUS, DAMAGE, by, "taran")
	queue_free()
