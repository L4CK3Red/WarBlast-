class_name AimRig
extends SkeletonModifier3D
## Поверх анимации ног доворачивает корпус, держит ствол по линии прицела
## и ставит обе руки на оружие (двухкостная IK).

var pitch := 0.0
var leg_yaw := 0.0
var gun: Node3D
var two_hands := true
var grip := Vector3(0, -0.07, 0.14)
var fore := Vector3(0, -0.03, -0.18)
var kick := 0.0
var lower := 0.0   # 0 — готов к стрельбе, 1 — опущен (перезарядка)
var swing := 0.0   # удар ножом
var base := Vector3(-0.2, 0.02, 0.8)

var pose := {}     # итоговые позы костей: с них начинается падение тела

var _b := {}


func _bone(n: String) -> int:
	if not _b.has(n):
		_b[n] = get_skeleton().find_bone(n)
	return _b[n]


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_aim(sk)
	for k in Ragdoll.PARTS:
		for i in 2:
			var n: String = Ragdoll.PARTS[k][i]
			if n != "":
				pose[n] = sk.get_bone_global_pose(_bone(n))


func _aim(sk: Skeleton3D) -> void:
	var spine := _bone("Spine")
	var g := sk.get_bone_global_pose(spine)
	g.basis = Basis(Vector3.UP, -leg_yaw) * Basis(Vector3.RIGHT, -pitch * 0.45) * g.basis
	sk.set_bone_global_pose(spine, g)

	var aim := Basis(Vector3.UP, -leg_yaw) * Basis(Vector3.RIGHT, -pitch)
	var head := _bone("Head")
	var h := sk.get_bone_global_pose(head)
	h.basis = aim * sk.get_bone_global_rest(head).basis
	sk.set_bone_global_pose(head, h)
	if gun == null:
		return

	var chest := sk.get_bone_global_pose(_bone("UpperChest")).origin
	var off := base + Vector3(swing * 0.5, -0.35 * lower, -0.35 * kick - 0.2 * lower)
	var gb := aim * Basis(Vector3.RIGHT, 0.7 * lower - 0.12 * kick) * Basis(Vector3.UP, PI + swing * 1.1)
	var s := gun.scale.x
	gun.transform = Transform3D(gb.scaled_local(Vector3.ONE * s), chest + aim * off)
	_reach("RightArm", "RightForeArm", "RightHand", gun.transform * grip, aim * Vector3(-0.7, -1.0, -0.3))
	if two_hands:
		_reach("LeftArm", "LeftForeArm", "LeftHand", gun.transform * fore, aim * Vector3(0.7, -1.0, -0.2))


func _reach(upper: String, lower_bone: String, hand: String, target: Vector3, pole: Vector3) -> void:
	var sk := get_skeleton()
	var a := _bone(upper)
	var b := _bone(lower_bone)
	var c := _bone(hand)
	var pa := sk.get_bone_global_pose(a).origin
	var pb := sk.get_bone_global_pose(b).origin
	var pc := sk.get_bone_global_pose(c).origin
	var l1 := pa.distance_to(pb)
	var l2 := pb.distance_to(pc)
	var to := target - pa
	var d := clampf(to.length(), 0.15, (l1 + l2) * 0.995)
	var dir := to.normalized()
	var side := (pole - dir * pole.dot(dir)).normalized()
	var x := (d * d + l1 * l1 - l2 * l2) / (2.0 * d)
	var y := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var elbow := pa + dir * x + side * y
	_point(a, pb - pa, elbow - pa)
	var gp := sk.get_bone_global_pose(b)
	_point(b, sk.get_bone_global_pose(c).origin - gp.origin, pa + dir * d - gp.origin)


func _point(bone: int, from: Vector3, to: Vector3) -> void:
	var sk := get_skeleton()
	var gp := sk.get_bone_global_pose(bone)
	gp.basis = Basis(Quaternion(from.normalized(), to.normalized())) * gp.basis
	sk.set_bone_global_pose(bone, gp)
