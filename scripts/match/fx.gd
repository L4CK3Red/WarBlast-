class_name Fx
extends Node3D
## Визуальные эффекты: заряды бластеров, следы попаданий, взрывы, дым.

const SMOKE := "res://Assets/Blaster Kit/Models/GLB format/smoke.glb"
const MAX_MARKS := 90
## Цвета зарядов: [свои, враги] относительно игрока. Выбирает Match.side_of().
const BOLT_COLOR := [Color("1f6bff"), Color("ff1a12")]
const BOLT_SPEED := 140.0
const BOLT_LENGTH := 1.9
## Сколько зарядов одновременно освещают всё вокруг, по качеству графики.
const BOLT_LIGHTS := [0, 10, 24]
const HALO := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
uniform float fade = 1.0;
void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = tint * 3.0;
	ALPHA = pow(f, 1.3) * 0.9 * fade;
}
"""

## Свечение варпа. kind 0 — полоса света (мягкая по бокам и к концам), 1 — кольцо, 2 — блик.
const WARP := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
uniform float fade = 1.0;
uniform int kind = 0;
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float a;
	if (kind == 0) {
		a = pow(max(0.0, 1.0 - abs(c.x)), 2.5) * smoothstep(1.0, 0.35, abs(c.y));
	} else if (kind == 1) {
		float r = length(c);
		a = smoothstep(0.62, 0.9, r) * smoothstep(1.0, 0.92, r) * 0.5;
	} else {
		a = pow(max(0.0, 1.0 - length(c)), 3.0) + pow(max(0.0, 1.0 - abs(c.y) * 9.0), 2.0) * pow(max(0.0, 1.0 - abs(c.x)), 2.0) * 0.6;
	}
	ALBEDO = tint * 1.8;
	ALPHA = clamp(a, 0.0, 1.0) * fade;
}
"""

static var _warp_shader: Shader
static var _flash_mesh: ArrayMesh
static var _flash_mats: Array[StandardMaterial3D] = []

var _bolts: Array[Dictionary] = []       # летящие заряды
var _idle: Array[Node3D] = []            # отработавшие, ждут повторного использования
var _lit := 0
var _marks: Array[MeshInstance3D] = []
var _mark_mesh: QuadMesh
var _core_mesh: CapsuleMesh
var _halo_mesh: CapsuleMesh
var _core_mats: Array[StandardMaterial3D] = []
var _halo_mats: Array[ShaderMaterial] = []
var _ember_mats: Array[StandardMaterial3D] = []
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
	_core_mesh = _capsule(0.026, BOLT_LENGTH)
	_halo_mesh = _capsule(0.12, BOLT_LENGTH + 0.14)
	var shader := Shader.new()
	shader.code = HALO
	for c: Color in BOLT_COLOR:
		_core_mats.append(_hot(c.lerp(Color.WHITE, 0.5), 3.0))
		var h := ShaderMaterial.new()
		h.shader = shader
		h.set_shader_parameter("tint", c)
		_halo_mats.append(h)
		var e := _hot(c.lerp(Color.WHITE, 0.08), 3.0)
		e.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		e.albedo_texture = m.albedo_texture
		_ember_mats.append(e)
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(0.05, 0.05, 0.05)


static func _capsule(radius: float, height: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	c.radial_segments = 12
	c.rings = 4
	return c


## Материал ярче белого: такие цвета подхватывает свечение (glow) окружения.
static func _hot(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	var l := c.srgb_to_linear() * energy
	m.albedo_color = Color(l.r, l.g, l.b, 1.0).linear_to_srgb()
	return m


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
	return _flash_mesh


## Цвет дульной вспышки: side 0 — свои, 1 — враги.
static func flash_mat(side: int) -> StandardMaterial3D:
	if _flash_mats.is_empty():
		for c: Color in BOLT_COLOR:
			var m := _hot(c.lerp(Color.WHITE, 0.12), 3.0)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			_flash_mats.append(m)
	return _flash_mats[side]


func _process(delta: float) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		var b: Dictionary = _bolts[i]
		if b.fresh:
			b.fresh = false  # первый кадр заряд виден у самого ствола
			continue
		b.pos += BOLT_SPEED * delta
		if b.pos >= b.dist:
			_bolts.remove_at(i)
			_retire(b.node)
			_land(b.to, b.normal, b.side)
		else:
			b.node.position = b.from + b.dir * b.pos


## Заряд бластера. Урон уже посчитан, это только картинка; искры появляются, когда он долетит.
## normal — нормаль стены, Vector3.ZERO — попал в бойца или щит, Vector3.INF — ушёл в небо.
func bolt(from: Vector3, to: Vector3, side: int, normal: Vector3, lit := true) -> void:
	var d := from.distance_to(to)
	var length := minf(BOLT_LENGTH, d * 0.5)
	if d < 1.2:
		_land(to, normal, side)
		return
	var n: Node3D = _idle.pop_back() if not _idle.is_empty() else _make_bolt()
	var dir := (to - from) / d
	var start := length * 0.5 + 0.1
	n.look_at_from_position(from + dir * start, to, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT)
	n.scale = Vector3(1, 1, length / BOLT_LENGTH)
	n.get_child(0).material_override = _core_mats[side]
	n.get_child(1).material_override = _halo_mats[side]
	var light: OmniLight3D = n.get_child(2)
	light.visible = lit and _lit < BOLT_LIGHTS[Game.opts.quality]
	light.light_color = BOLT_COLOR[side]
	if light.visible:
		_lit += 1
	n.show()
	_bolts.append({node = n, from = from, to = to, dir = dir, pos = start, dist = d - length * 0.5, side = side, normal = normal, fresh = true})


func _make_bolt() -> Node3D:
	var n := Node3D.new()
	for mesh: Mesh in [_core_mesh, _halo_mesh]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.rotation.x = PI / 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	var l := OmniLight3D.new()
	l.light_energy = 2.0
	l.omni_range = 4.5
	l.light_specular = 0.3
	n.add_child(l)
	add_child(n)
	return n


## Заряд корабельного орудия. Двигает и убирает его тот, кто выстрелил.
func heavy_bolt(side: int, length: float, k := 1.0) -> Node3D:
	var n := Node3D.new()
	for part in [[0.65 * k, length, _core_mats[side]], [1.95 * k, length + 3.5 * k, _halo_mats[side]]]:
		var mi := MeshInstance3D.new()
		mi.mesh = _capsule(part[0], part[1])
		mi.material_override = part[2]
		mi.rotation.x = PI / 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	return n


## Трассеры скорострелок: два мультимеша (ядро и свечение), иначе сотня зарядов слишком дорогая.
func tracers(side: int, count: int, parent: Node) -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	for part in [[0.22, 8.0, _core_mats[side]], [0.75, 9.5, _halo_mats[side]]]:
		# Капсула стоит вдоль Y, а заряд летит вдоль Z
		var st := SurfaceTool.new()
		st.append_from(_capsule(part[0], part[1]), 0, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = st.commit()
		mm.instance_count = count
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = part[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-600, -50, -600), Vector3(1200, 700, 1200))
		parent.add_child(mi)
		out.append(mi)
	return out


## Добавка к взрыву от корабельного снаряда: ударная волна, столб земли, отсвет цвета команды.
func heavy_blast(pos: Vector3, side: int) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.86
	tm.outer_radius = 1.0
	tm.rings = 40
	tm.ring_segments = 6
	var rm := _hot(BOLT_COLOR[side].lerp(Color.WHITE, 0.5), 2.5)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.material = rm
	ring.mesh = tm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = pos + Vector3(0, 0.25, 0)
	var t := ring.create_tween()
	t.tween_property(ring, "scale", Vector3(11, 5, 11), 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.parallel().tween_property(rm, "albedo_color:a", 0.0, 0.45)
	t.tween_callback(ring.queue_free)
	var l := OmniLight3D.new()
	l.light_color = BOLT_COLOR[side]
	l.light_energy = 16.0
	l.omni_range = 26.0
	add_child(l)
	l.global_position = pos + Vector3(0, 3, 0)
	var lt := l.create_tween()
	lt.tween_property(l, "light_energy", 0.0, 0.4)
	lt.tween_callback(l.queue_free)
	# Столб: клубы идут вверх друг за другом, земля летит фонтаном
	for i in 5:
		var s := _puff(pos + Vector3(randf_range(-0.6, 0.6), 0.6 + i * 0.7, randf_range(-0.6, 0.6)), Color("6b6054").darkened(i * 0.05))
		var tw := s.create_tween()
		tw.tween_property(s, "scale", Vector3.ONE * randf_range(6.0, 9.0), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
		tw.parallel().tween_property(s, "position:y", s.position.y + 1.0 + i * 1.1, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(s, "scale", Vector3.ONE * 0.01, 1.2).set_ease(Tween.EASE_IN)
		tw.tween_callback(s.queue_free)
	burst(pos, Vector3.UP, Color("4a3f35"), 26, 17.0, 0.3, 1.5)


## Варп-след корабля: главный луч, тонкие полосы вокруг, кольцо и неяркий блик.
## xf — место корабля, нос в -Z. arriving — влетает, иначе уходит.
func warp(xf: Transform3D, arriving: bool) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_transform = xf
	var blue := Color("7fb8ff")
	# Луч тянется оттуда, откуда корабль пришёл, или туда, куда уходит
	var dir := 1.0 if arriving else -1.0
	for i in 34:
		var main := i < 2                  # две скрещённые плоскости: луч виден с любой стороны
		var a := i * PI / 2 if main else randf() * TAU
		var off := 0.0 if main else randf_range(35.0, 130.0)
		var length := 1300.0 if main else randf_range(120.0, 420.0)
		var width := 46.0 if main else randf_range(1.6, 4.0)
		var q := _warp_quad(Vector2(width, length), 0, blue.lerp(Color.WHITE, 0.35 if main else randf() * 0.6), root)
		var z := dir * (length * 0.42 if main else randf_range(0.0, 700.0))
		# Полоса лежит вдоль Z и развёрнута вокруг оси корабля
		q.transform = Transform3D(Basis(Vector3.BACK, a) * Basis(Vector3.RIGHT, PI / 2), Vector3(cos(a) * off, sin(a) * off, z))
		var wait := 0.0 if main else randf_range(0.0, 0.35)
		var life := 1.1 if main else randf_range(0.35, 0.7)
		q.visible = false
		var mt: ShaderMaterial = q.material_override
		var t := q.create_tween()
		t.tween_interval(wait)
		t.tween_callback(q.show)
		t.tween_method(func(k: float): mt.set_shader_parameter("fade", k), 0.0, 0.75 if main else 0.6, life * 0.3)
		t.tween_method(func(k: float): mt.set_shader_parameter("fade", k), 0.75 if main else 0.6, 0.0, life * 0.7)
		if main:
			# К концу луч истончается в нить
			t.parallel().tween_property(q, "scale:x", 0.05, life * 0.7).set_ease(Tween.EASE_IN)
		else:
			t.parallel().tween_property(q, "position:z", z - 320.0, life * 0.7)
	var ring := _warp_quad(Vector2(2, 2), 1, blue, root)
	ring.position.z = 120.0
	ring.scale = Vector3.ONE * 20.0
	var flare := _warp_quad(Vector2(420, 420), 2, blue.lerp(Color.WHITE, 0.3), root)
	flare.position.z = 150.0
	flare.material_override.set_shader_parameter("fade", 0.0)
	var rt := ring.create_tween()
	if arriving:
		ring.hide()
		rt.tween_interval(0.5)             # кольцо расходится, когда корабль затормозил
		rt.tween_callback(ring.show)
	rt.tween_property(ring, "scale", Vector3.ONE * 190.0, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	rt.parallel().tween_method(func(k: float): ring.material_override.set_shader_parameter("fade", k), 0.7, 0.0, 0.9)
	var camera := get_viewport().get_camera_3d()
	if camera:
		flare.look_at(camera.global_position, Vector3.UP, true)
	var ft := flare.create_tween()
	ft.tween_method(func(k: float): flare.material_override.set_shader_parameter("fade", k), 0.0, 0.55, 0.2)
	ft.tween_method(func(k: float): flare.material_override.set_shader_parameter("fade", k), 0.55, 0.0, 0.6)
	_free_later(root, 2.0)


## Короткий след от прыжка истребителя.
func warp_streak(xf: Transform3D) -> void:
	for i in 2:
		var q := _warp_quad(Vector2(3, 420), 0, Color("a9d0ff"), self)
		q.global_transform = xf * Transform3D(Basis(Vector3.BACK, i * PI / 2) * Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, -190))
		var mt: ShaderMaterial = q.material_override
		mt.set_shader_parameter("fade", 0.0)
		var t := q.create_tween()
		t.tween_interval(0.25)
		t.tween_method(func(k: float): mt.set_shader_parameter("fade", k), 0.0, 0.8, 0.2)
		t.tween_method(func(k: float): mt.set_shader_parameter("fade", k), 0.8, 0.0, 0.6)
		t.tween_callback(q.queue_free)


func _warp_quad(size: Vector2, kind: int, tint: Color, parent: Node3D) -> MeshInstance3D:
	if _warp_shader == null:
		_warp_shader = Shader.new()
		_warp_shader.code = WARP
	var m := ShaderMaterial.new()
	m.shader = _warp_shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("kind", kind)
	var mesh := QuadMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Мягкий огненный шар для вспышек в небе.
func sky_blast(pos: Vector3, size: float, color: Color, time: float) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 24
	m.rings = 12
	for part in [[1.0, color], [0.5, color.lerp(Color.WHITE, 0.7)]]:
		var mt := ShaderMaterial.new()
		mt.shader = _halo_mats[0].shader
		mt.set_shader_parameter("tint", part[1])
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mt
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.position = pos
		mi.scale = Vector3.ONE * size * 0.2
		var t := mi.create_tween()
		t.tween_property(mi, "scale", Vector3.ONE * size * part[0], time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		t.parallel().tween_method(func(k: float): mt.set_shader_parameter("fade", k), 1.0, 0.0, time)
		t.tween_callback(mi.queue_free)


func _retire(n: Node3D) -> void:
	if n.get_child(2).visible:
		_lit -= 1
	n.hide()
	_idle.append(n)


func spark_mat(side: int) -> Material:
	return _core_mats[side]


func _land(pos: Vector3, normal: Vector3, side: int) -> void:
	if normal == Vector3.INF:
		return
	if normal == Vector3.ZERO:
		_glint(pos, side)
		burst(pos, Vector3.UP, BOLT_COLOR[side], 5, 2.5, 0.035, 0.3, _core_mats[side])
	else:
		impact(pos, normal, side)


## Короткий отсвет в месте попадания.
func _glint(pos: Vector3, side: int) -> void:
	if Game.opts.quality == 0:
		return
	var l := OmniLight3D.new()
	l.light_color = BOLT_COLOR[side]
	l.light_energy = 4.0
	l.omni_range = 3.0
	add_child(l)
	l.global_position = pos
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, 0.16)
	t.tween_callback(l.queue_free)


## След на стене. side < 0 — удар клинка, без свечения.
func impact(pos: Vector3, normal: Vector3, side := -1) -> void:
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
	if side < 0:
		burst(pos + normal * 0.05, normal, Color("c9ccd4"), 5, 2.2, 0.05)
	else:
		burst(pos + normal * 0.05, normal, BOLT_COLOR[side], 7, 3.2, 0.035, 0.4, _core_mats[side])
		_glint(pos + normal * 0.25, side)
		# Раскалённое пятно остывает до обычной подпалины.
		var e := MeshInstance3D.new()
		e.mesh = _mark_mesh
		e.material_override = _ember_mats[side]
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(e)
		e.global_transform = m.global_transform.translated(normal * 0.006)
		e.scale = Vector3.ONE * 1.7
		var t := e.create_tween()
		t.tween_property(e, "transparency", 1.0, 0.7).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(e, "scale", Vector3.ONE * 0.6, 0.7)
		t.tween_callback(e.queue_free)
	if randf() < 0.5:
		Sfx.at("impact", pos, -4.0, 22.0)


func blood(pos: Vector3, dir: Vector3, head: bool) -> void:
	burst(pos, dir, Color("e2383f"), 14 if head else 8, 3.2, 0.07)


func burst(pos: Vector3, dir: Vector3, color: Color, count: int, speed: float, size: float, life := 0.45, mat: Material = null) -> void:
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
	if mat == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		mat = m
	p.material_override = mat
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
	_bolts.clear()
	_idle.clear()
	_lit = 0
	_marks.clear()
