class_name MapWide
extends MapBase
## Общее для больших карт с рельефом: центральная симметрия, скалы, палатки и лагеря команд
## на западе и востоке с танками, зенитками и местами возрождения.

var rock_color := Color("8f8c86")
var _noise := FastNoiseLite.new()


func _init() -> void:
	_noise.seed = 4
	_noise.frequency = 0.03


## Плавный спад от 1 в центре до 0 на расстоянии r.
static func _bump(d: float, r: float) -> float:
	return 1.0 - smoothstep(0.0, 1.0, clampf(d / r, 0.0, 1.0))


## Поставить предмет и его пару напротив: put получает x, z и поворот.
func _pair(x: float, z: float, rot: float, put: Callable) -> void:
	put.call(x, z, rot)
	put.call(-x, -z, rot + 180.0)


func _rock(x: float, z: float, s: float) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 7
	sphere.rings = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for p in sphere.get_faces():
		var k := 1.0 + 0.45 * _noise.get_noise_3d(p.x * 40.0 + x * 3.0, p.y * 40.0, p.z * 40.0 + z * 3.0)
		st.add_vertex(Vector3(p.x * 1.25, p.y * 0.95, p.z) * k * s)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat(rock_color)
	mi.position = v(x, z, s * 0.3)
	mi.rotation.y = x * 1.7 + z
	_geo.add_child(mi)
	_collide(_wrap(mi), 1)


func _tent(x: float, z: float, rot: float, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var p := PrismMesh.new()
	p.size = Vector3(4.2, 2.5, 5.0)
	p.material = mat(color)
	mi.mesh = p
	mi.position = v(x, z, 1.25)
	mi.rotation_degrees.y = rot
	_geo.add_child(mi)
	_collide(_wrap(mi), 0)


## Лагеря обеих команд: слева рейдеры, справа спецназ. Земля вокруг (-74, 0) и (74, 0) должна быть ровной.
func _camp(left: Color, right: Color, stone: Color) -> void:
	# --- Базы: палатки и грузовики, выезд прикрыт валом из контейнеров
	for s in [1, -1]:
		var camp := left if s > 0 else right
		_tent(-81.0 * s, -8.0 * s, 90, camp)
		_tent(-81.5 * s, 0.0, 90, camp)
		_tent(-81.0 * s, 8.0 * s, 90, camp)
	_pair(-64.5, -4.5, 0, func(x, z, a): container("a", x, z, a))
	_pair(-64.5, 1.8, 0, func(x, z, a): container("c", x, z, a))
	_pair(-64.8, -1.5, 0, func(x, z, a): container("b", x, z, a, 2.55))
	_pair(-72.0, -11.5, 80, func(x, z, a): vehicle(CAR + "truck.glb", v(x, z), a, 1.7))
	_pair(-72.0, 11.5, 100, func(x, z, a): vehicle(CAR + "truck-flat.glb", v(x, z), a, 1.7))
	_pair(-67.0, 8.6, 30, func(x, z, a): crate(x, z, 1.3, a))
	_pair(-67.5, -9.0, 10, func(x, z, a): crate(x, z, 1.3, a))

	# Зенитки по краям базы: постамент здесь, сама пушка — Flak
	for q in [[-79.5, 14.2], [-79.5, -14.2]]:
		for s in [1, -1]:
			var top := v(q[0] * s, q[1] * s)
			box(top - Vector3(0, 0.6, 0), Vector3(3.2, 1.9, 3.2), stone)
			box(top + Vector3(0, 1.3, 0), Vector3(1.5, 0.9, 1.5), stone.darkened(0.3), true, -1)
			flak[0 if s > 0 else 1].append(top + Vector3(0, 2.2, 0))

	# Танки по углам лагеря, носом к выезду
	for s in [1, -1]:
		for z in [17.0, -17.0]:
			tanks[0 if s > 0 else 1].append([v(-67.0 * s, z * s), -PI / 2 * s])

	spawn_grid(Game.T, v(-74, 0), Vector3(0, 0, 2.2), Vector3(1.6, 0, 0), Vector3(0, 1.6, 0))
	spawn_grid(Game.CT, v(74, 0), Vector3(0, 0, -2.2), Vector3(-1.6, 0, 0), Vector3(0, 1.6, 0))
