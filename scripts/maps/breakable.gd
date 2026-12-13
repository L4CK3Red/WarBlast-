class_name Breakable
extends Node3D
## Разрушаемое укрытие. Пока целое — обычная модель. От первого попадания она
## распадается на кубики, и дальше они откалываются по одному.

const CELL := 0.32                       # примерный размер кубика
const PIECE_HP := 45.0
const REPAIR := 60.0                     # через сколько секунд без попаданий восстановится

static var _templates := {}

var game: Match
var below: Breakable                     # на чём стоит (для ящиков друг на друге)
var above: Array[Breakable] = []
var broken := false
var idle := 0.0
var _whole: Node3D
var _whole_body: StaticBody3D
var _t := {}
var _hp := PackedFloat32Array()
var _alive := 0
var _mesh: MultiMeshInstance3D
var _body: StaticBody3D


func setup(key: String, whole: Node3D, body: StaticBody3D) -> void:
	_whole = whole
	_whole_body = body
	body.set_meta("prop", self)
	transform = Transform3D(Basis(Vector3.UP, whole.rotation.y), whole.position)
	key += str(whole.scale)
	if not _templates.has(key):
		_templates[key] = _slice(whole)
	_t = _templates[key]


## Только на время сборки навигации для танков.
func set_solid(on: bool) -> void:
	_whole_body.collision_layer = 1 if on else 0


func top() -> float:
	return position.y + _t.box.end.y


func covers(p: Vector3) -> bool:
	var l := transform.affine_inverse() * p
	return _t.box.grow(0.15).has_point(Vector3(l.x, _t.box.get_center().y, l.z))


## Разрезать модель на кубики: {box, size, cells: [[ячейка, центр, цвет]], index}.
static func _slice(whole: Node3D) -> Dictionary:
	var tris := []                       # [a, b, c, цвет]
	for mi: MeshInstance3D in whole.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node3D = mi
		while n != whole:
			xf = n.transform * xf
			n = n.get_parent()
		xf = Transform3D(Basis().scaled(whole.scale), Vector3.ZERO) * xf
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as StandardMaterial3D
			var img: Image = null
			if mat and mat.albedo_texture:
				img = mat.albedo_texture.get_image()
				if img.is_compressed():
					img.decompress()
			var arr := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] else PackedVector2Array()
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] else PackedInt32Array(range(vs.size()))
			for i in range(0, ix.size(), 3):
				var col := mat.albedo_color if mat else Color.GRAY
				if img and not uv.is_empty():
					var u := (uv[ix[i]] + uv[ix[i + 1]] + uv[ix[i + 2]]) / 3.0
					col *= img.get_pixel(int(fposmod(u.x, 1.0) * (img.get_width() - 1)), int(fposmod(u.y, 1.0) * (img.get_height() - 1)))
				tris.append([xf * vs[ix[i]], xf * vs[ix[i + 1]], xf * vs[ix[i + 2]], col])
	var box := AABB(tris[0][0], Vector3.ZERO)
	for t in tris:
		for k in 3:
			box = box.expand(t[k])
	var n := Vector3i((box.size / CELL).round()).max(Vector3i.ONE)
	var size := box.size / Vector3(n)
	var cells := []
	var index := {}
	for x in n.x:
		for y in n.y:
			for z in n.z:
				var c := box.position + (Vector3(x, y, z) + Vector3.ONE * 0.5) * size
				if not _inside(tris, c, box):
					continue
				var best := INF
				var col := Color.GRAY
				for t in tris:
					var d := minf(c.distance_squared_to((t[0] + t[1] + t[2]) / 3.0), minf(c.distance_squared_to(t[0]), minf(c.distance_squared_to(t[1]), c.distance_squared_to(t[2]))))
					if d < best:
						best = d
						col = t[3]
				index[Vector3i(x, y, z)] = cells.size()
				cells.append([Vector3i(x, y, z), c, col.darkened(fmod(x * 0.37 + y * 0.61 + z * 0.23, 1.0) * 0.14)])
	return {box = box, size = size, cells = cells, index = index}


static func _inside(tris: Array, c: Vector3, box: AABB) -> bool:
	# Тонкие детали (доски забора) ловим по трём направлениям: достаточно одного.
	for dir: Vector3 in [Vector3(0.011, 1, 0.017), Vector3(1, 0.013, 0.019), Vector3(0.017, 0.011, 1)]:
		var hits := 0
		for t in tris:
			if Geometry3D.ray_intersects_triangle(c, dir, t[0], t[1], t[2]) != null:
				hits += 1
		if hits % 2 == 1:
			return true
	return box.size[box.size.min_axis_index()] < CELL


func _shatter() -> void:
	broken = true
	_whole.hide()
	_whole_body.collision_layer = 0
	var n: int = _t.cells.size()
	_alive = n
	_hp.resize(n)
	_hp.fill(PIECE_HP)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var m := BoxMesh.new()
	m.size = _t.size
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	m.material = mat
	mm.mesh = m
	mm.instance_count = n
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	_body.set_meta("prop", self)
	var shape := BoxShape3D.new()
	shape.size = _t.size
	for i in n:
		var at := Transform3D(Basis(), _t.cells[i][1])
		mm.set_instance_transform(i, at)
		mm.set_instance_color(i, _t.cells[i][2])
		var c := CollisionShape3D.new()
		c.shape = shape
		c.transform = at
		_body.add_child(c)
	_mesh = MultiMeshInstance3D.new()
	_mesh.multimesh = mm
	add_child(_mesh)
	add_child(_body)


## Попадание в точку pos. Лишний урон уходит в соседние кубики.
func strike(pos: Vector3, dmg: float, _by: Actor) -> void:
	idle = 0.0
	if not broken:
		_shatter()
	var l := to_local(pos)
	var lost := 0
	while dmg > 0.0 and _alive > 0:
		var i := _nearest(l)
		if i < 0 or l.distance_to(_t.cells[i][1]) > CELL * 2.2:
			break
		var take := minf(dmg, _hp[i])
		_hp[i] -= take
		dmg -= take
		if _hp[i] <= 0.0:
			_drop(i)
			lost += 1
	if lost > 0:
		Sfx.at("crumble", pos, -2.0, 30.0)
		_settle()


func blast(pos: Vector3, radius: float, dmg: float) -> void:
	var l := to_local(pos)
	var near: Vector3 = l.clamp(_t.box.position, _t.box.end)
	if near.distance_to(l) > radius:
		return
	idle = 0.0
	if not broken:
		_shatter()
	for i in _hp.size():
		if _hp[i] > 0.0:
			_hp[i] -= dmg * maxf(0.0, 1.0 - l.distance_to(_t.cells[i][1]) / radius)
			if _hp[i] <= 0.0:
				_drop(i)
	_settle()


func _nearest(l: Vector3) -> int:
	var best := -1
	var bd := INF
	for i in _hp.size():
		if _hp[i] > 0.0:
			var d := l.distance_squared_to(_t.cells[i][1])
			if d < bd:
				bd = d
				best = i
	return best


func _drop(i: int, quiet := false) -> void:
	_hp[i] = 0.0
	_alive -= 1
	_mesh.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), _t.cells[i][1]))
	_body.get_child(i).disabled = true
	if not quiet:
		game.fx.burst(to_global(_t.cells[i][1]), Vector3.UP, _t.cells[i][2], 4, 2.6, 0.09, 0.6)


## Кубики без опоры осыпаются; почти пустое укрытие рушится целиком.
func _settle() -> void:
	var held := {}
	var queue: Array[Vector3i] = []
	for c in _t.cells:
		if c[0].y == 0 and _hp[_t.index[c[0]]] > 0.0:
			held[c[0]] = true
			queue.append(c[0])
	while not queue.is_empty():
		var c: Vector3i = queue.pop_back()
		for d: Vector3i in [Vector3i.UP, Vector3i.DOWN, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
			var q := c + d
			if _t.index.has(q) and not held.has(q) and _hp[_t.index[q]] > 0.0:
				held[q] = true
				queue.append(q)
	if held.size() < _hp.size() * 0.22:
		held.clear()
	var fell := 0
	for i in _hp.size():
		if _hp[i] > 0.0 and not held.has(_t.cells[i][0]):
			_drop(i, fell % 3 != 0)
			fell += 1
	if _alive < _hp.size() * 0.45:
		for a in above:
			a.collapse()


func collapse() -> void:
	if broken and _alive == 0:
		return
	idle = 0.0
	if not broken:
		_shatter()
	for i in _hp.size():
		if _hp[i] > 0.0:
			_drop(i, i % 4 != 0)
	Sfx.at("crumble", global_position, 0.0, 35.0)
	for a in above:
		a.collapse()


func repair() -> void:
	if not broken:
		return
	broken = false
	_mesh.queue_free()
	_body.collision_layer = 0
	_body.queue_free()
	_whole.show()
	_whole_body.collision_layer = 1


## Возрождение укрытия в долгих режимах: когда давно не стреляли и рядом никого.
func tick(delta: float) -> void:
	if not broken:
		return
	idle += delta
	if idle < REPAIR or (below and below.broken):
		return
	for a in game.actors:
		if a.alive and a.global_position.distance_to(global_position) < 3.5:
			return
	repair()
