class_name Station
extends Node3D
## То, что ставят бойцы классов большой битвы: аптечка лечит, ящик снабжения даёт патроны и чинит танки,
## датчик подсвечивает врагов. Работает сама, пока не кончится время или рядом не рванёт взрыв.

const LIFE := 22.0
const PULSE := 0.5                       # как часто срабатывает
const KINDS := {
	med = {radius = 5.0, color = Color("6fe39a")},
	supply = {radius = 6.5, color = Color("ffd773")},
	radar = {radius = 30.0, color = Color("ff8a5c")},
}
const HEAL := 10.0                       # здоровья в секунду
const FIX := 45.0                        # прочности танка в секунду
const AMMO := 0.07                       # доля запаса патронов за срабатывание
const ROCKET_EVERY := 8.0                # через сколько секунд ящик даёт ещё одну ракету

var game: Match
var by: Actor
var team := 0
var kind := "med"
var radius := 5.0
var left := LIFE
var _pulse := 0.0
var _rocket := ROCKET_EVERY
var _tell := 0.0
var _wave: MeshInstance3D
var _wave_mat: StandardMaterial3D


func _ready() -> void:
	var d: Dictionary = KINDS[kind]
	radius = d.radius
	var color: Color = d.color
	var white := _mat(Color("eef0f5"))
	match kind:
		"med":
			_box(Vector3(0.62, 0.36, 0.42), Vector3(0, 0.18, 0), white)
			_box(Vector3(0.2, 0.06, 0.06), Vector3(0, 0.41, 0), _mat(Color("4a5264")))
			var red := _mat(Color("d8343f"))
			for z: float in [-0.215, 0.215]:
				_box(Vector3(0.24, 0.08, 0.02), Vector3(0, 0.18, z), red)
				_box(Vector3(0.08, 0.24, 0.02), Vector3(0, 0.18, z), red)
			_box(Vector3(0.3, 0.02, 0.1), Vector3(0, 0.365, 0), red)
			_box(Vector3(0.1, 0.02, 0.3), Vector3(0, 0.365, 0), red)
		"supply":
			_box(Vector3(0.84, 0.34, 0.46), Vector3(0, 0.17, 0), _mat(Color("66794a")))
			_box(Vector3(0.88, 0.05, 0.5), Vector3(0, 0.335, 0), _mat(Color("51613b")))
			for x: float in [-0.28, 0.28]:
				_box(Vector3(0.1, 0.37, 0.52), Vector3(x, 0.185, 0), _mat(color))
			_model("clip-large", 0.3, Vector3(0.22, 0.36, 0))
			_model("clip-large", 0.3, Vector3(-0.16, 0.36, 0.06))
		"radar":
			var dark := _mat(Color("4a5264"))
			for i in 3:
				var leg := _box(Vector3(0.05, 0.75, 0.05), Vector3(0, 0.32, 0), dark)
				leg.basis = Basis(Vector3.UP, i * TAU / 3.0) * Basis(Vector3.RIGHT, 0.5)
				leg.position += leg.basis * Vector3(0, -0.05, 0) + Basis(Vector3.UP, i * TAU / 3.0) * Vector3(0, 0, -0.17)
			_box(Vector3(0.3, 0.24, 0.3), Vector3(0, 0.75, 0), white)
			_box(Vector3(0.04, 0.5, 0.04), Vector3(0.08, 1.1, 0), dark)
			var lamp := DayLight.bulb(0.07, color)
			lamp.position = Vector3(0.08, 1.38, 0)
			add_child(lamp)
	# Волна по земле показывает, что предмет работает и чей он
	_wave = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.95
	t.outer_radius = 1.0
	t.rings = 48
	t.ring_segments = 4
	_wave.mesh = t
	_wave_mat = StandardMaterial3D.new()
	_wave_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wave_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wave_mat.albedo_color = color
	_wave.material_override = _wave_mat
	_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave.position.y = 0.12
	add_child(_wave)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


func _box(size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = m
	mi.mesh = b
	mi.position = at
	add_child(mi)
	return mi


func _model(file: String, size: float, at: Vector3) -> void:
	var n: Node3D = load(Weapons.DIR + file + ".glb").instantiate()
	var b := Weapons.bounds(n)
	var k := size / maxf(b.size.x, maxf(b.size.y, b.size.z))
	n.scale = Vector3.ONE * k
	var c := b.get_center()
	n.position = at - Vector3(c.x, b.position.y, c.z) * k
	add_child(n)


## Чужая подсвечена красным: её видно по волне.
func _process(_delta: float) -> void:
	var t := fposmod(left, 1.6) / 1.6
	var r := lerpf(minf(radius, 7.0), 0.5, t)
	_wave.scale = Vector3(r, 1.0, r)
	var c: Color = KINDS[kind].color if game.side_of(team) == 0 else Color("ff4a4a")
	_wave_mat.albedo_color = Color(c, 0.75 * t * minf(left, 1.0))


## false — время вышло.
func tick(delta: float) -> bool:
	left -= delta
	_rocket -= delta
	_tell -= delta
	_pulse -= delta
	if _pulse <= 0.0:
		_pulse = PULSE
		match kind:
			"med": _heal()
			"supply": _supply()
			"radar": _scan()
	return left > 0.0


func _near(a: Node3D, r := radius) -> bool:
	return a.global_position.distance_to(global_position) < r


func _heal() -> void:
	for a in game.actors:
		if a.alive and a.team == team and a.tank == null and a.hp < 100.0 and _near(a):
			a.hp = minf(100.0, a.hp + HEAL * PULSE)


func _supply() -> void:
	for t in game.tanks:
		if t.intact and t.team == team and _near(t, radius + 2.0):
			t.hp = minf(Tank.HP, t.hp + FIX * PULSE)
	var rocket := _rocket <= 0.0
	if rocket:
		_rocket = ROCKET_EVERY
	for a in game.actors:
		if not a.alive or a.team != team or a.tank or not _near(a):
			continue
		for it: Weapons.Item in a.items.values():
			if it.reserve >= it.def.reserve:
				continue
			if it.def.slot == Weapons.Slot.HEAVY:
				it.reserve += 1 if rocket else 0
			else:
				it.reserve = mini(it.def.reserve, it.reserve + ceili(it.def.reserve * AMMO))


func _scan() -> void:
	var told := 0
	for a in game.actors:
		if a.alive and a.team != team and _near(a):
			a.marked_until = game.now + PULSE + 0.4
			if _tell <= 0.0 and told < 2:
				told += 1
				game.report(by, a.global_position)
	if told > 0:
		_tell = 2.5


func crash() -> void:
	left = 0.0
	game.fx.burst(global_position + Vector3(0, 0.3, 0), Vector3.UP, KINDS[kind].color, 14, 4.0, 0.06, 0.6)
	Sfx.at("shield_break", global_position, -6.0, 30.0)
