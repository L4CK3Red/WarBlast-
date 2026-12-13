class_name ViewModel
extends Node3D
## Оружие и руки перед камерой: покачивание, отдача, перезарядка, смена.

const VIEW_FOV := 58.0

var actor: Player
var _gun: Node3D
var _id := ""
var _rest := Vector3(0.2, -0.2, -0.42)
var _tilt := Vector3.ZERO
var _muzzle := Vector3.ZERO
var _arms: Node3D
var _right: Node3D
var _left: Node3D
var _flash: Node3D
var _flash_t := 0.0
var _sway := Vector2.ZERO
var _back := 0.0
var _rise := 0.0
var _draw := 0.0
var _swing := 0.0
var _sleeve: StandardMaterial3D


func _ready() -> void:
	_arms = Node3D.new()
	add_child(_arms)
	_right = _arm(Vector3(0.16, -0.2, 0.36))
	_left = _arm(Vector3(-0.26, -0.22, 0.3))
	_flash = Node3D.new()
	add_child(_flash)
	var q := MeshInstance3D.new()
	q.mesh = Fx.flash_mesh()
	q.material_override = Fx.flash_mat(0)
	q.scale = Vector3.ONE * 0.7
	_flash.add_child(q)
	var l := OmniLight3D.new()
	l.light_color = Fx.BOLT_COLOR[0]
	l.light_energy = 1.2
	l.omni_range = 5.0
	_flash.add_child(l)
	_flash.hide()


## Рука: предплечье от локтя elbow (относительно кисти) и кулак в начале координат.
func _arm(elbow: Vector3) -> Node3D:
	if _sleeve == null:
		_sleeve = StandardMaterial3D.new()
		_sleeve.roughness = 0.9
	var n := Node3D.new()
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("23262e")
	skin.roughness = 0.8
	var hand := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.062, 0.07, 0.085)
	hm.material = skin
	hand.mesh = hm
	n.add_child(hand)
	var fore := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.034
	cm.bottom_radius = 0.05
	cm.height = elbow.length()
	cm.radial_segments = 8
	cm.rings = 1
	cm.material = _sleeve
	fore.mesh = cm
	fore.position = elbow * 0.53
	fore.basis = Basis(Quaternion(Vector3.UP, -elbow.normalized()))
	n.add_child(fore)
	_arms.add_child(n)
	for mi: MeshInstance3D in n.get_children():
		_as_view(mi)
	return n


func setup_arms(team: int) -> void:
	_sleeve.albedo_color = Color("2f6fb0") if team == Game.CT else Color("b8772a")
	for arm in [_right, _left]:
		arm.get_child(1).get_surface_override_material(0).albedo_color = _sleeve.albedo_color


## Свой угол обзора и «близкая» глубина, чтобы ствол не втыкался в стены.
func _as_view(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = DayLight.OWN
	for s in mi.mesh.get_surface_count():
		var m: StandardMaterial3D = mi.get_active_material(s).duplicate()
		m.use_fov_override = true
		m.fov_override = VIEW_FOV
		m.use_z_clip_scale = true
		m.z_clip_scale = 0.25
		mi.set_surface_override_material(s, m)


func equip(id: String) -> void:
	_draw = 1.0
	if id == _id and _gun:
		return
	_id = id
	if _gun:
		_gun.free()
	_gun = Weapons.make_model(id)
	add_child(_gun)
	for mi: MeshInstance3D in _gun.find_children("*", "MeshInstance3D", true, false):
		_as_view(mi)
	var l: float = _gun.get_meta("length", 0.3)
	var s := 0.5
	_left.visible = true
	_tilt = Vector3(0.45, 0.35, 0.2) if id == "knife" else Vector3.ZERO
	match int(Weapons.DB[id].slot):
		Weapons.Slot.PRIMARY, Weapons.Slot.HEAVY:
			_rest = Vector3(0.185, -0.185, -0.34 - l * 0.22)
			_right.position = Vector3(0, -0.07, l * 0.2)
			_left.position = Vector3(-0.01, -0.05, -l * 0.2)
		Weapons.Slot.PISTOL:
			_rest = Vector3(0.15, -0.16, -0.52)
			s = 0.5
			_right.position = Vector3(0.0, -0.07, 0.08)
			_left.position = Vector3(-0.045, -0.08, 0.06)
		Weapons.Slot.KNIFE:
			_rest = Vector3(0.24, -0.2, -0.5)
			s = 0.8
			_right.position = Vector3(0, 0, 0.0)
			_left.visible = false
		Weapons.Slot.GRENADE:
			_rest = Vector3(0.2, -0.17, -0.5)
			s = 0.5
			_right.position = Vector3(0.01, -0.06, 0.03)
			_left.visible = false
		Weapons.Slot.BOMB:
			_rest = Vector3(0.0, -0.24, -0.6)
			s = 0.8
			_right.position = Vector3(0.12, -0.02, 0.05)
			_left.position = Vector3(-0.12, -0.02, 0.05)
	_gun.scale = Vector3.ONE * s
	_arms.scale = Vector3.ONE
	_right.position *= s
	_left.position *= s
	_muzzle = Vector3(0, 0.03, -l * 0.5) * s


func look(rel: Vector2) -> void:
	_sway = (_sway + rel * 0.00035).limit_length(0.045)


func kick(d: Dictionary) -> void:
	if d.slot == Weapons.Slot.KNIFE or d.slot == Weapons.Slot.GRENADE:
		_swing = 1.0
		return
	_back = minf(_back + 0.035 + d.kick * 0.014, 0.12)
	_rise = minf(_rise + 0.03 + d.kick * 0.03, 0.22)
	_flash.position = _muzzle_view()
	_flash.rotation.z = randf() * TAU
	_flash.show()
	_flash_t = 0.04


func animate(delta: float, speed: float, bob: float) -> void:
	if _gun == null:
		return
	_sway = _sway.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	_back = lerpf(_back, 0.0, 1.0 - exp(-13.0 * delta))
	_rise = lerpf(_rise, 0.0, 1.0 - exp(-11.0 * delta))
	_draw = move_toward(_draw, 0.0, delta * 2.6)
	_swing = move_toward(_swing, 0.0, delta * 3.4)
	var k := clampf(speed / Actor.RUN, 0.0, 1.0)
	var p := _rest + Vector3(cos(bob) * 0.012 * k - _sway.x, -absf(sin(bob)) * 0.012 * k + _sway.y, _back)
	var rot := _tilt + Vector3(_rise - _sway.y * 1.5, _sway.x * 1.5, -_sway.x * 2.0)
	var ease_draw := _draw * _draw
	p.y -= ease_draw * 0.3
	rot.x -= ease_draw * 0.9
	if actor.reload_left > 0.0:
		# Опускаем ствол, меняем магазин, возвращаем.
		var full: float = actor.def().reload
		var t := 1.0 - actor.reload_left / full
		var dip := smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.82, 1.0, t))
		p += Vector3(-0.03, -0.07, 0.03) * dip
		rot += Vector3(0.35, 0.25, 0.5) * dip
		var pull := sin(clampf((t - 0.2) / 0.5, 0.0, 1.0) * PI)
		_left.rotation = Vector3(0, 0, 0)
		_left.get_child(0).position.y = -0.2 * pull
		_left.get_child(1).position.y = -0.117 - 0.2 * pull
	else:
		_left.get_child(0).position.y = 0.0
		_left.get_child(1).position.y = -0.117
	if actor._throw_in >= 0.0:
		p += Vector3(0.05, 0.1, 0.16)
	if _swing > 0.0:
		var s := sin(_swing * PI)
		p += Vector3(-0.22 * s, 0.05 * s, -0.16 * s)
		rot += Vector3(-0.3 * s, 0.9 * s, 0.6 * s)
	var gs := _gun.scale.x
	_gun.transform = Transform3D(Basis.from_euler(rot).scaled(Vector3.ONE * gs), p)
	_arms.transform = Transform3D(Basis.from_euler(rot), p)
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash.hide()


func muzzle_pos() -> Vector3:
	return global_transform * _muzzle_view() if _gun else global_position


## Срез ствола в осях камеры. Оружие рисуется со своим углом обзора VIEW_FOV, поэтому
## точка сдвигается туда, где ствол виден на экране.
func _muzzle_view() -> Vector3:
	var p := _gun.position + _gun.basis.orthonormalized() * _muzzle
	var k := tan(deg_to_rad(actor.camera.fov * 0.5)) / tan(deg_to_rad(VIEW_FOV * 0.5))
	return Vector3(p.x * k, p.y * k, p.z)
