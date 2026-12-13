class_name Ragdoll
extends Node3D
## Тело погибшего: 11 твёрдых частей на суставах. Скелет модели следует за ними.
## Сталкивается только с картой (слой 8, маска 1), пулям и живым бойцам не мешает.

const SETTLE := 9.0    # через столько секунд тело застывает и больше не считается
## часть: [кость, конец, родитель, толщина, масса, размах сустава, скручивание]; колени и локти — шарниры
const PARTS := {
	pelvis = ["Hips", "Spine", "", 0.12, 12.0, 0.0, 0.0],
	chest = ["Spine", "Neck", "pelvis", 0.14, 20.0, 35.0, 25.0],
	head = ["Head", "", "chest", 0.15, 5.0, 45.0, 35.0],
	arm_l = ["LeftArm", "LeftForeArm", "chest", 0.055, 3.0, 75.0, 40.0],
	arm_r = ["RightArm", "RightForeArm", "chest", 0.055, 3.0, 75.0, 40.0],
	fore_l = ["LeftForeArm", "LeftHand", "arm_l", 0.05, 2.0, -1.0, 0.0],
	fore_r = ["RightForeArm", "RightHand", "arm_r", 0.05, 2.0, -1.0, 0.0],
	thigh_l = ["LeftUpLeg", "LeftLeg", "pelvis", 0.08, 7.0, 55.0, 20.0],
	thigh_r = ["RightUpLeg", "RightLeg", "pelvis", 0.08, 7.0, 55.0, 20.0],
	shin_l = ["LeftLeg", "LeftFoot", "thigh_l", 0.07, 4.0, -1.0, 0.0],
	shin_r = ["RightLeg", "RightFoot", "thigh_r", 0.07, 4.0, -1.0, 0.0],
}
const FLEX := 2.3      # насколько сгибаются колено и локоть

var _sk: Skeleton3D
var _parts := {}       # имя → {body, bone, off}
var _age := 0.0


## pose — позы костей в момент смерти, speed — скорость бойца.
func start(sk: Skeleton3D, pose: Dictionary, speed: Vector3) -> void:
	_sk = sk
	top_level = true
	global_transform = Transform3D.IDENTITY
	var slick := PhysicsMaterial.new()
	slick.friction = 0.9
	var at := func(bone: String) -> Transform3D:
		return sk.global_transform * (pose[bone] if pose.has(bone) else sk.get_bone_global_pose(sk.find_bone(bone)))
	var dirs := {}
	for k in PARTS:
		var d: Array = PARTS[k]
		var bone: Transform3D = at.call(d[0])
		var a := bone.origin
		var b: Vector3 = at.call(d[1]).origin if d[1] != "" else a + bone.basis.y.normalized() * 0.3
		var y := (b - a).normalized()
		var x := y.cross(sk.global_basis.z.normalized())
		if x.length() < 0.1:
			x = y.cross(sk.global_basis.x.normalized())
		x = x.normalized()
		dirs[k] = y

		var body := RigidBody3D.new()
		body.mass = d[4]
		body.collision_layer = 8
		body.collision_mask = 1
		body.physics_material_override = slick
		body.linear_damp = 0.1
		body.angular_damp = 2.0
		body.continuous_cd = true
		var shape := CapsuleShape3D.new()
		shape.radius = d[3]
		shape.height = maxf(a.distance_to(b), d[3] * 2.0 + 0.01)
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		add_child(body)
		body.global_transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) / 2.0)
		body.linear_velocity = speed
		_parts[k] = {body = body, bone = sk.find_bone(d[0]), off = body.global_transform.affine_inverse() * bone}
		if d[2] != "":
			_joint(k, d, a, dirs, sk)


func _joint(k: String, d: Array, at: Vector3, dirs: Dictionary, sk: Skeleton3D) -> void:
	var up: Vector3 = dirs[d[2]]
	var dir: Vector3 = dirs[k]
	var j: Joint3D
	if d[5] < 0.0:
		# Ось шарнира берётся из текущего сгиба, чтобы сустав не выворачивался назад.
		var bend := up.angle_to(dir)
		var axis := up.cross(dir)
		if bend < 0.15:
			axis = sk.global_basis.x if k.begins_with("shin") else dir.cross(sk.global_basis.z)
			bend = 0.0
		axis = axis.normalized()
		j = HingeJoint3D.new()
		add_child(j)
		j.global_transform = Transform3D(Basis(dir, axis.cross(dir).normalized(), axis).orthonormalized(), at)
		j.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
		j.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -bend)
		j.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, maxf(FLEX - bend, 0.1))
	else:
		j = ConeTwistJoint3D.new()
		add_child(j)
		var y := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		j.global_transform = Transform3D(Basis(dir, y, dir.cross(y)), at)
		j.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(d[5]))
		j.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(d[6]))
	j.node_a = j.get_path_to(_parts[d[2]].body)
	j.node_b = j.get_path_to(_parts[k].body)


## Толчок от попадания: сильнее всего в голову или грудь.
func hit(dir: Vector3, power: float, head: bool) -> void:
	var main: RigidBody3D = _parts.head.body if head else _parts.chest.body
	main.linear_velocity += dir * power * (1.5 if head else 1.0)
	for k in _parts:
		_parts[k].body.linear_velocity += dir * power * 0.35
	_parts.chest.body.angular_velocity += Vector3.UP * randf_range(-3.0, 3.0)


## Взрыв рядом: разбрасывает и уже лежащие тела.
func blast(pos: Vector3, radius: float, power := 9.0) -> void:
	if center().distance_to(pos) > radius:
		return
	_age = 0.0
	for k in _parts:
		var b: RigidBody3D = _parts[k].body
		var d := b.global_position - pos
		var f := power * (1.0 - clampf(d.length() / radius, 0.0, 0.85))
		b.freeze = false
		b.sleeping = false
		b.linear_velocity += (d.normalized() + Vector3(0, 0.7, 0)).normalized() * f * randf_range(0.85, 1.15)
		b.angular_velocity += Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4))


func center() -> Vector3:
	return _parts.chest.body.global_position


func _physics_process(delta: float) -> void:
	if _age > SETTLE:
		return
	_age += delta
	if _age > SETTLE:
		for k in _parts:
			_parts[k].body.freeze = true


func _process(_delta: float) -> void:
	if _age > SETTLE + 0.1 or _sk == null:
		return
	var inv := _sk.global_transform.affine_inverse()
	for k in PARTS:     # родители идут раньше детей
		var p: Dictionary = _parts[k]
		_sk.set_bone_global_pose(p.bone, inv * p.body.global_transform * p.off)
