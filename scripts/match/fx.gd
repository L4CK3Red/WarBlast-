class_name Fx
extends Node3D
## Визуальные эффекты: трассеры, следы попаданий, взрывы, дым.

const SMOKE := "res://Assets/Blaster Kit/Models/GLB format/smoke.glb"
const MAX_MARKS := 90

static var _flash_mesh: ArrayMesh

var _tracers: Array = []
var _marks: Array[MeshInstance3D] = []
var _mark_mesh: QuadMesh
var _tracer_mesh: BoxMesh
var _tracer_mats := []
var _spark_mesh: BoxMesh


func _ready() -> void:
	_mark_mesh = QuadMesh.new()
	_mark_mesh.size = Vector2(0.11, 0.11)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.06, 0.06, 0.08, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _dot()
	_mark_mesh.material = m
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.022, 0.022, 1.0)
	for c: Color in Game.TEAM_COLOR:
		var t := StandardMaterial3D.new()
		t.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		t.albedo_color = Color(c.lightened(0.45), 0.85)
		t.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		t.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_tracer_mats.append(t)
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(0.05, 0.05, 0.05)


static func _dot() -> GradientTexture2D:
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	g.width = 32
	g.height = 32
	var gr := Gradient.new()
	gr.set_color(0, Color.WHITE)
	gr.set_color(1, Color(1, 1, 1, 0))
	gr.set_offset(0, 0.55)
	g.gradient = gr
	return g


## Звёздочка дульной вспышки.
static func flash_mesh() -> ArrayMesh:
	if _flash_mesh:
		return _flash_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for plane in 2:
		var b := Basis(Vector3.RIGHT, plane * PI / 2)
		for i in 10:
			var r0 := 0.17 if i % 2 == 0 else 0.06
			var r1 := 0.06 if i % 2 == 0 else 0.17
			var a0 := TAU * i / 10.0
			var a1 := TAU * (i + 1) / 10.0
			st.add_vertex(Vector3.ZERO)
			st.add_vertex(b * Vector3(cos(a0) * r0, sin(a0) * r0, 0))
			st.add_vertex(b * Vector3(cos(a1) * r1, sin(a1) * r1, 0))
	_flash_mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("ffe9a8")
	m.emission_enabled = true
	m.emission = Color("ffb545")
	m.emission_energy_multiplier = 3.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash_mesh.surface_set_material(0, m)
	return _flash_mesh


func _process(delta: float) -> void:
	for i in range(_tracers.size() - 1, -1, -1):
		var t: Dictionary = _tracers[i]
		t.pos += 170.0 * delta
		if t.pos >= t.dist:
			t.node.queue_free()
			_tracers.remove_at(i)
		else:
			t.node.position = t.from + t.dir * t.pos


func tracer(from: Vector3, to: Vector3, team: int) -> void:
	var d := from.distance_to(to)
	if d < 3.0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_mesh
	mi.material_override = _tracer_mats[team]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var dir := (to - from) / d
	mi.look_at_from_position(from + dir, to, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT)
	mi.scale.z = minf(2.5, d * 0.4)
	_tracers.append({node = mi, from = from, dir = dir, pos = 1.5, dist = d - 0.8})


func impact(pos: Vector3, normal: Vector3) -> void:
	if normal.length_squared() < 0.5:
		normal = Vector3.UP
	var m: MeshInstance3D
	if _marks.size() >= MAX_MARKS:
		m = _marks.pop_front()
	else:
		m = MeshInstance3D.new()
		m.mesh = _mark_mesh
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	_marks.append(m)
	m.look_at_from_position(pos + normal * 0.012, pos - normal, Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT)
	burst(pos + normal * 0.05, normal, Color("c9ccd4"), 5, 2.2, 0.05)
	if randf() < 0.5:
		Sfx.at("impact", pos, -4.0, 22.0)


func blood(pos: Vector3, dir: Vector3, head: bool) -> void:
	burst(pos, dir, Color("e2383f"), 14 if head else 8, 3.2, 0.07)


func burst(pos: Vector3, dir: Vector3, color: Color, count: int, speed: float, size: float, life := 0.45) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = life
	p.direction = dir
	p.spread = 50.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9, 0)
	p.scale_amount_min = size * 10.0
	p.scale_amount_max = size * 20.0
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	p.mesh = _spark_mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	p.material_override = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = pos
	p.emitting = true
	_free_later(p, life + 0.2)


func _free_later(n: Node, time: float) -> void:
	var t := n.create_tween()
	t.tween_interval(time)
	t.tween_callback(n.queue_free)


func explosion(pos: Vector3, size: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color("ffb35c")
	light.light_energy = 12.0
	light.omni_range = size * 3.0
	add_child(light)
	light.global_position = pos + Vector3(0, 1.2, 0)
	var lt := light.create_tween()
	lt.tween_property(light, "light_energy", 0.0, 0.5)
	lt.tween_callback(light.queue_free)

	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 14
	sm.rings = 7
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color = Color(1.0, 0.75, 0.35, 0.9)
	sm.material = bm
	ball.mesh = sm
	add_child(ball)
	ball.global_position = pos
	ball.scale = Vector3.ONE * 0.2
	var t := ball.create_tween()
	t.tween_property(ball, "scale", Vector3.ONE * size * 0.42, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.parallel().tween_property(bm, "albedo_color", Color(0.9, 0.35, 0.1, 0.0), 0.35)
	t.tween_callback(ball.queue_free)

	burst(pos, Vector3.UP, Color("ff9a3d"), 40, size * 2.2, 0.16, 0.9)
	burst(pos, Vector3.UP, Color("3a3d45"), 30, size * 1.6, 0.2, 1.2)
	for i in 5:
		var s := _puff(pos + Vector3(randf_range(-1, 1), randf_range(0, 1.2), randf_range(-1, 1)) * size * 0.16, Color("5a5d66"))
		var tw := s.create_tween()
		tw.tween_property(s, "scale", Vector3.ONE * size * randf_range(0.9, 1.4), 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
		tw.tween_property(s, "scale", Vector3.ONE * 0.01, 1.4).set_ease(Tween.EASE_IN)
		tw.tween_callback(s.queue_free)


func flash_pop(pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_energy = 30.0
	light.omni_range = 18.0
	add_child(light)
	light.global_position = pos
	var t := light.create_tween()
	t.tween_property(light, "light_energy", 0.0, 0.3)
	t.tween_callback(light.queue_free)
	burst(pos, Vector3.UP, Color.WHITE, 16, 6.0, 0.07, 0.4)


func _puff(pos: Vector3, tint: Color) -> Node3D:
	var n: Node3D = load(SMOKE).instantiate()
	add_child(n)
	n.global_position = pos
	n.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
	n.scale = Vector3.ONE * 0.01
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.albedo_color = tint
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
	return n


## Дымовая завеса: живёт life секунд, видимость блокирует Match.smoke_between.
func smoke_cloud(pos: Vector3, radius: float, life: float) -> void:
	for i in 26:
		var a := randf() * TAU
		var d := sqrt(randf()) * radius * 0.78
		var y := randf_range(0.2, 2.3) * (1.0 - d / radius * 0.4)
		var s := _puff(pos + Vector3(cos(a) * d, y, sin(a) * d), Color("c6ccd6").darkened(randf() * 0.15))
		var tw := s.create_tween()
		tw.tween_property(s, "scale", Vector3.ONE * randf_range(8.0, 12.0), randf_range(0.7, 1.5)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(s, "rotation:y", s.rotation.y + randf_range(-0.8, 0.8), life - 2.8)
		tw.tween_property(s, "scale", Vector3.ONE * 0.01, 1.3).set_ease(Tween.EASE_IN)
		tw.tween_callback(s.queue_free)


func clear() -> void:
	for c in get_children():
		c.queue_free()
	_tracers.clear()
	_marks.clear()
