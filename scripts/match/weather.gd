class_name Weather
extends Node3D
## Погода: дождь, гроза с молниями, туман, песчаная буря. Небо и дымку меняет MapBase.set_time по таблице DayLight.WEATHER,
## здесь то, что падает, летит и звучит вокруг камеры.

const THUNDER := [7.0, 20.0]             # пауза между молниями, секунды

static var _noises := {}

var game: Match
var kind := {}
var flash := 0.0                         # молния: пока больше нуля, видно всех как днём
var _parts: Array[Node3D] = []
var _light: DirectionalLight3D
var _next := 5.0


func _ready() -> void:
	kind = DayLight.weather()
	var q: float = [0.4, 0.7, 1.0][Game.opts.quality]
	if kind.has("drops"):
		_rain(int(kind.drops * q))
		_hum("rain", -13.0 if not kind.has("storm") else -10.0)
	if kind.has("puffs"):
		_puffs()
	if kind.has("dust"):
		_dust(int(kind.dust * q))
		_hum("wind", -10.0)
	if kind.has("storm"):
		_light = DirectionalLight3D.new()
		_light.light_color = Color("cfdcff")
		_light.light_energy = 0.0
		_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		_light.rotation_degrees = Vector3(-60, 40, 0)
		add_child(_light)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var ahead := -cam.global_basis.z * Vector3(1, 0, 1)
		for p in _parts:
			p.global_position = cam.global_position + ahead * 6.0 + p.get_meta("up", Vector3.ZERO)
	if _light == null:
		return
	flash = maxf(0.0, flash - delta)
	# Две-три вспышки подряд, как у настоящей молнии
	var k := flash / 0.55
	_light.light_energy = 2.6 * k * (0.55 + 0.45 * signf(sin(flash * 38.0))) if flash > 0.0 else 0.0
	game.map.sky_flash(_light.light_energy)
	_next -= delta
	if _next <= 0.0:
		_next = randf_range(THUNDER[0], THUNDER[1])
		_strike(cam)


func _strike(cam: Camera3D) -> void:
	flash = 0.55
	var far := randf_range(110.0, 320.0)
	if cam:
		# Чаще впереди, чтобы её видели
		var a := atan2(-cam.global_basis.z.x, -cam.global_basis.z.z) + randf_range(-1.2, 1.2)
		var top := cam.global_position * Vector3(1, 0, 1) + Vector3(sin(a) * far, 130.0, cos(a) * far)
		var bolt := Node3D.new()
		add_child(bolt)
		_fork(bolt, top, 0.9, 13)
		get_tree().create_timer(0.3, false).timeout.connect(bolt.queue_free)
	get_tree().create_timer(far / 170.0, false).timeout.connect(func(): Sfx.ui("thunder", -far / 40.0))


func _fork(parent: Node3D, from: Vector3, width: float, left: int) -> void:
	var m := Fx._hot(Color("dfe8ff"), 3.0)
	while left > 0:
		left -= 1
		var to := from + Vector3(randf_range(-9, 9), randf_range(-14, -8), randf_range(-9, 9))
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(width, width, from.distance_to(to) + width)
		mi.mesh = b
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		mi.look_at_from_position((from + to) / 2.0, to, Vector3.RIGHT)
		if width > 0.5 and randf() < 0.3:
			_fork(parent, to, width * 0.45, mini(left, 5))
		from = to


# --- Частицы -----------------------------------------------------------------------

func _emitter(amount: int, life: float, area: Vector3, up: float, dir: Vector3, speed: float, mesh: Mesh) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = area
	m.direction = dir
	m.spread = 2.0
	m.gravity = Vector3.ZERO
	m.initial_velocity_min = speed * 0.9
	m.initial_velocity_max = speed * 1.1
	p.process_material = m
	p.draw_pass_1 = mesh
	p.visibility_aabb = AABB(Vector3(-45, -35, -45), Vector3(90, 70, 90))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.set_meta("up", Vector3(0, up, 0))
	add_child(p)
	_parts.append(p)
	return p


func _streak(size: Vector3, c: Color) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	b.material = m
	return b


## Капли гаснут на первой крыше: под навесом и в ангаре сухо.
func _rain(amount: int) -> void:
	var dim := 0.5 if game.map.lit > 0.9 else 1.0
	var p := _emitter(amount, 0.9, Vector3(20, 1, 20), 13.0, Vector3(0.12, -1, 0.05), 27.0, _streak(Vector3(0.014, 0.6, 0.014), Color(0.78 * dim, 0.85 * dim, 0.95 * dim, 0.38)))
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	(p.process_material as ParticleProcessMaterial).collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	var h := GPUParticlesCollisionHeightField3D.new()
	h.size = Vector3(56, 60, 56)
	h.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	h.follow_camera_enabled = true
	add_child(h)


func _dust(amount: int) -> void:
	var p := _emitter(amount, 1.6, Vector3(22, 6, 22), 2.0, Vector3(1, 0.02, 0.25), 19.0, _streak(Vector3(0.02, 0.45, 0.02), Color(0.95, 0.76, 0.5, 0.4)))
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY


func _puffs() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(13, 8)
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color.WHITE)
	g.gradient.set_color(1, Color(1, 1, 1, 0))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = g
	var c: Color = kind.puffs
	m.albedo_color = Color(c, 1.0) * (0.35 if game.map.lit > 0.9 else 1.0)
	m.albedo_color.a = c.a
	m.disable_fog = true
	# Рядом с камерой и стенами клубы тают, иначе видны края плоскостей
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 2.5
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.0
	m.distance_fade_max_distance = 9.0
	q.material = m
	var p := _emitter(34, 9.0, Vector3(26, 2.5, 26), 0.5, Vector3(1, 0, 0.25), kind.drift, q)
	var fade := CurveTexture.new()
	fade.curve = Curve.new()
	fade.curve.add_point(Vector2(0, 0))
	fade.curve.add_point(Vector2(0.3, 1))
	fade.curve.add_point(Vector2(0.7, 1))
	fade.curve.add_point(Vector2(1, 0))
	(p.process_material as ParticleProcessMaterial).scale_curve = fade


# --- Звук ---------------------------------------------------------------------------

## В наборах нет ни дождя, ни ветра, поэтому шум считаем сами: дождь — высокий ровный, ветер — низкий, волнами.
func _hum(id: String, db: float) -> void:
	if not _noises.has(id):
		const RATE := 22050
		var n := RATE * 4
		var data := PackedFloat32Array()
		data.resize(n)
		var low := 0.0
		var slow := 0.0
		var sum := 0.0
		for i in n:
			var w := randf_range(-1.0, 1.0)
			var v := 0.0
			if id == "rain":
				low += (w - low) * 0.45
				slow += (low - slow) * 0.06
				v = low - slow
			else:
				low += (w - low) * 0.05
				slow += (low - slow) * 0.004
				v = (low - slow) * (0.65 + 0.35 * sin(i * TAU / n) * sin(i * TAU * 3.0 / n + 1.0))
			data[i] = v
			sum += v * v
		var k := 0.1 / sqrt(sum / n)
		var bytes := PackedByteArray()
		bytes.resize(n * 2)
		for i in n:
			bytes.encode_s16(i * 2, int(clampf(data[i] * k, -1.0, 1.0) * 32000.0))
		var s := AudioStreamWAV.new()
		s.format = AudioStreamWAV.FORMAT_16_BITS
		s.mix_rate = RATE
		s.data = bytes
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = n
		_noises[id] = s
	var p := AudioStreamPlayer.new()
	p.stream = _noises[id]
	p.volume_db = db
	p.autoplay = true
	add_child(p)
