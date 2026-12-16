class_name CharacterModel
extends Node3D
## Внешний вид бойца: модель Kenney, скин команды, анимации и оружие в руках.

const ROOT := "res://Assets/Animated Characters Bundle/"
const SCALE := 0.48
const ANIMS := {idle = "idle", run = "run", walk = "walk", crouch_idle = "crouch-idle", crouch_walk = "crouch-walk", jump = "jump"}
const SKINS := [
	["survivorMaleA", "survivorMaleB", "casualMaleA", "survivorFemaleA", "survivorFemaleB"],
	["militaryMaleA", "militaryFemaleA", "militaryMaleA", "militaryFemaleA", "militaryMaleA"],
]

static var _library: AnimationLibrary

var rig: AimRig
var skeleton: Skeleton3D
var player: AnimationPlayer
var dead := false
var ragdoll: Ragdoll
var undead := false                      # зомби: зелёная кожа, без снаряжения и оружия
var hidden := false                      # от первого лица видна только тень
var muzzle := Vector3(0, 0.02, -0.4)
var _gun: Node3D
var _gun_id := ""
var _mesh: MeshInstance3D
var _extras: Array[Node3D] = []
var _head := -1
var _flash: Node3D
var _flash_t := 0.0


static func _anims() -> AnimationLibrary:
	if _library:
		return _library
	_library = AnimationLibrary.new()
	for k in ANIMS:
		var scn: Node = load(ROOT + "Animations/GLB format/" + ANIMS[k] + ".glb").instantiate()
		var ap: AnimationPlayer = scn.find_children("*", "AnimationPlayer", true, false)[0]
		for n in ap.get_animation_list():
			if n.contains("Targeting"):
				continue
			var a: Animation = ap.get_animation(n).duplicate()
			a.loop_mode = Animation.LOOP_NONE if k == "jump" else Animation.LOOP_LINEAR
			_library.add_animation(k, a)
		scn.free()
	return _library


func setup(team: int, index: int, role := -1, zombie := false) -> void:
	undead = zombie
	for c in get_children():
		c.free()
	_extras.clear()
	_gun = null
	_gun_id = ""
	dead = false
	ragdoll = null
	var body: Node3D = load(ROOT + "Models/GLB format/character-medium.glb").instantiate()
	body.scale = Vector3.ONE * SCALE
	add_child(body)
	skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	_mesh = body.find_children("*", "MeshInstance3D", true, false)[0]
	_head = skeleton.find_bone("Head")
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(ROOT + "Skins/" + SKINS[team][index % 5] + ".png")
	m.roughness = 0.9
	if undead:
		m.albedo_color = Color(0.55, 0.78, 0.5)
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	_mesh.material_override = m
	_mesh.extra_cull_margin = 6.0          # тело может отлететь от места смерти

	var col: Color = Game.TEAM_COLOR[team]
	if undead:
		pass
	elif team == Game.CT:
		_attach("military-helmet", "Head", Vector3(0, 3.36, 0.0), Color("2f6fb0"), 1.08)
		_attach("military-backpack", "UpperChest", Vector3(0, 1.95, -0.26), Color("eef0f5") if role == 1 else Color("2c4a6e"), 0.8)
	else:
		var hats := ["cap", "military-beret", "beard", "farmer-cap", "cap"]
		if hats[index % 5] == "beard":
			_attach("beard", "Head", Vector3(0, 3.12, 0.22), Color("30221c"), 1.0)
			_attach("glasses-retro", "Head", Vector3(0, 3.32, 0.52), Color("15171c"), 1.1)
		else:
			_attach(hats[index % 5], "Head", Vector3(0, 3.5, 0.0), col.darkened(0.1), 1.08)
		_attach("modern-backpack", "UpperChest", Vector3(0, 1.95, -0.26), Color("eef0f5") if role == 1 else col.darkened(0.25), 0.78)
	if role == 1:
		_cross()

	player = AnimationPlayer.new()
	body.add_child(player)
	player.add_animation_library("", _anims())
	player.play("idle")
	rig = AimRig.new()
	skeleton.add_child(rig)

	_flash = Node3D.new()
	var light := OmniLight3D.new()
	light.light_energy = 3.0
	light.omni_range = 5.0
	_flash.add_child(light)
	var q := MeshInstance3D.new()
	q.mesh = Fx.flash_mesh()
	_flash.add_child(q)
	_flash.hide()
	add_child(_flash)


## Красный крест на рюкзаке медика.
func _cross() -> void:
	var pack: Node3D = _extras.back()
	var b := Weapons.bounds(pack)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color("d8343f")
	var s := b.size.x * 0.42
	for size: Vector3 in [Vector3(s, s * 0.32, 0.04), Vector3(s * 0.32, s, 0.04)]:
		var mi := MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = size
		m.material = red
		mi.mesh = m
		mi.position = Vector3(b.get_center().x, b.get_center().y, b.position.z - 0.01)
		pack.add_child(mi)


func _attach(file: String, bone: String, at: Vector3, tint: Color, s: float) -> void:
	var ba := BoneAttachment3D.new()
	skeleton.add_child(ba)
	ba.bone_name = bone
	var n: Node3D = load(ROOT + "Accessories/GLB format/" + file + ".glb").instantiate()
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone(bone))
	n.transform = rest.affine_inverse() * Transform3D(Basis().scaled(Vector3.ONE * s), at)
	ba.add_child(n)
	# Самая крупная деталь красится в цвет команды, чтобы своих и чужих было видно издалека.
	var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	var all := file in ["cap", "military-beret", "farmer-cap"]
	for i in (mi.mesh.get_surface_count() if all else 1):
		var mat: StandardMaterial3D = mi.get_active_material(i).duplicate()
		mat.albedo_color = tint.darkened(0.15 * i)
		mi.set_surface_override_material(i, mat)
	_extras.append(n)


func set_weapon(id: String) -> void:
	if undead:
		id = ""
	if id == _gun_id or skeleton == null:
		return
	_gun_id = id
	if _gun:
		_gun.queue_free()
		_gun = null
	rig.gun = null
	if id == "":
		return
	_gun = Weapons.make_model(id)
	_gun.scale = Vector3.ONE / SCALE
	skeleton.add_child(_gun)
	rig.gun = _gun
	var slot: int = Weapons.DB[id].slot
	var length: float = _gun.get_meta("length", 0.4)
	rig.two_hands = slot in [Weapons.Slot.PRIMARY, Weapons.Slot.HEAVY, Weapons.Slot.PISTOL, Weapons.Slot.BOMB]
	rig.base = Vector3(-0.2, 0.02, 0.62 + length * 0.35)
	rig.grip = Vector3(0, -0.08, length * 0.2)
	rig.fore = Vector3(0, -0.05, -length * 0.2)
	muzzle = Vector3(0, 0.03, -length * 0.5)
	match slot:
		Weapons.Slot.PISTOL:
			rig.base = Vector3(-0.06, 0.12, 1.0)
			rig.fore = rig.grip + Vector3(0.02, -0.02, -0.03)
		Weapons.Slot.KNIFE:
			rig.base = Vector3(-0.42, -0.25, 0.75)
			rig.grip = Vector3.ZERO
		Weapons.Slot.GRENADE:
			rig.base = Vector3(-0.4, -0.05, 0.7)
			rig.grip = Vector3(0, -0.05, 0.05)
		Weapons.Slot.BOMB:
			rig.base = Vector3(0, -0.45, 0.8)
			rig.grip = Vector3(0.14, 0, 0.05)
			rig.fore = Vector3(-0.14, 0, 0.05)


func set_shadow_only(on: bool) -> void:
	hidden = on
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for g: GeometryInstance3D in skeleton.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = mode
		g.layers = DayLight.OWN if on else 1


## local_vel — скорость в осях бойца (вперёд = -Z).
func animate(local_vel: Vector3, grounded: bool, crouched: bool, pitch: float, delta: float) -> void:
	if dead:
		return
	var speed := Vector2(local_vel.x, local_vel.z).length()
	var yaw := 0.0
	var back := false
	if speed > 0.4:
		yaw = atan2(-local_vel.x, -local_vel.z)
		if absf(yaw) > 1.85:
			back = true
			yaw = wrapf(yaw + PI, -PI, PI)
	rig.leg_yaw = lerp_angle(rig.leg_yaw, yaw, 1.0 - exp(-10.0 * delta))
	rig.pitch = pitch
	rig.kick = lerpf(rig.kick, 0.0, 1.0 - exp(-14.0 * delta))
	rig.swing = lerpf(rig.swing, 0.0, 1.0 - exp(-9.0 * delta))
	rotation.y = PI + rig.leg_yaw
	var anim := "idle"
	var rate := 1.0
	if not grounded:
		anim = "jump"
	elif crouched:
		anim = "crouch_walk" if speed > 0.4 else "crouch_idle"
		rate = clampf(speed / 1.9, 0.6, 1.6) if speed > 0.4 else 1.0
	elif speed > 3.4:
		anim = "run"
		rate = speed / 5.2
	elif speed > 0.4:
		anim = "walk"
		rate = clampf(speed / 1.9, 0.6, 1.8)
	if player.current_animation != anim and not (anim == "jump" and player.assigned_animation == "jump"):
		player.play(anim, 0.15)
	player.speed_scale = -rate if back else rate
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash.hide()


## side: 0 — свои, 1 — враги (цвет вспышки).
func shot(side: int) -> void:
	rig.kick = 1.0
	_flash.get_child(0).light_color = Fx.BOLT_COLOR[side]
	_flash.get_child(1).material_override = Fx.flash_mat(side)
	_flash.global_position = muzzle_pos()
	_flash.rotation.z = randf() * TAU
	_flash.visible = not hidden
	_flash_t = 0.045


func stab() -> void:
	rig.swing = 1.0


func set_reload(t: float) -> void:
	rig.lower = t


func muzzle_pos() -> Vector3:
	return _gun.global_transform * muzzle if _gun else global_position + Vector3(0, 1.3, 0)


## Центр головы в мире — по нему считаются попадания.
func head_pos() -> Vector3:
	var g := skeleton.global_transform * skeleton.get_bone_global_pose(_head)
	return g.origin + g.basis.y.normalized() * 0.24


## speed — скорость бойца, push — направление и сила последнего попадания.
func die(speed: Vector3, push: Vector3, head: bool) -> void:
	dead = true
	rig.active = false
	_flash.hide()
	set_weapon("")
	player.stop(true)
	ragdoll = Ragdoll.new()
	add_child(ragdoll)
	ragdoll.start(skeleton, rig.pose, speed)
	ragdoll.hit(push.normalized(), push.length(), head)
