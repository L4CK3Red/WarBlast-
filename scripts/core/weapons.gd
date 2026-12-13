class_name Weapons
## База оружия и снаряжения. Баланс правится здесь.

const DIR := "res://Assets/Blaster Kit/Models/GLB format/"
const SWORD := "res://Assets/Animated Characters Bundle/Accessories/GLB format/sword.glb"

enum Slot {PRIMARY, PISTOL, KNIFE, GRENADE, BOMB}

## spread/move — разброс стоя и добавка на бегу (градусы), kick — отдача за выстрел,
## pen — доля урона сквозь броню, fall — множитель урона на каждые 10 м.
const DB := {
	knife = {name = "Клинок", slot = Slot.KNIFE, price = 0, model = SWORD, scale = 0.36, dmg = 40.0, rpm = 110.0, mag = 0, reserve = 0, reload = 0.0, auto = true, spread = 0.0, move = 0.0, kick = 0.0, side = 0.0, pen = 0.85, fall = 1.0, speed = 1.06, reward = 1500, sound = "knife", pellets = 1, zoom = []},

	shmel = {name = "П-9 «Шмель»", slot = Slot.PISTOL, price = 200, model = "blaster-b", dmg = 30.0, rpm = 380.0, mag = 18, reserve = 72, reload = 1.9, auto = false, spread = 0.45, move = 1.5, kick = 0.75, side = 0.2, pen = 0.5, fall = 0.88, speed = 1.0, reward = 300, sound = "shot_pistol", pellets = 1, zoom = []},
	kobra = {name = "Р-50 «Кобра»", slot = Slot.PISTOL, price = 700, model = "blaster-i", dmg = 58.0, rpm = 230.0, mag = 7, reserve = 35, reload = 2.1, auto = false, spread = 0.35, move = 4.2, kick = 2.6, side = 0.5, pen = 0.92, fall = 0.9, speed = 0.97, reward = 300, sound = "shot_heavy", pellets = 1, zoom = []},

	osa = {name = "ПП «Оса»", slot = Slot.PRIMARY, price = 1250, model = "blaster-k", dmg = 25.0, rpm = 840.0, mag = 30, reserve = 120, reload = 2.1, auto = true, spread = 0.8, move = 1.1, kick = 0.42, side = 0.3, pen = 0.55, fall = 0.84, speed = 1.0, reward = 600, sound = "shot_smg", pellets = 1, zoom = []},
	shershen = {name = "ПП «Шершень»", slot = Slot.PRIMARY, price = 2100, model = "blaster-o", dmg = 25.0, rpm = 780.0, mag = 50, reserve = 100, reload = 2.9, auto = true, spread = 0.75, move = 1.2, kick = 0.4, side = 0.26, pen = 0.68, fall = 0.86, speed = 0.97, reward = 500, sound = "shot_smg", pellets = 1, zoom = []},

	medved = {name = "Дробовик «Медведь»", slot = Slot.PRIMARY, price = 1500, model = "blaster-l", dmg = 22.0, rpm = 75.0, mag = 7, reserve = 28, reload = 2.8, auto = false, spread = 2.9, move = 0.8, kick = 3.2, side = 0.6, pen = 0.6, fall = 0.62, speed = 0.93, reward = 900, sound = "shot_shotgun", pellets = 9, zoom = []},

	vepr = {name = "АШ «Вепрь»", slot = Slot.PRIMARY, price = 2700, model = "blaster-d", dmg = 36.0, rpm = 600.0, mag = 30, reserve = 90, reload = 2.4, auto = true, spread = 0.32, move = 3.6, kick = 0.78, side = 0.42, pen = 0.78, fall = 0.97, speed = 0.9, reward = 300, sound = "shot_rifle", pellets = 1, zoom = []},
	sokol = {name = "ШВ «Сокол»", slot = Slot.PRIMARY, price = 3000, model = "blaster-p", dmg = 32.0, rpm = 660.0, mag = 30, reserve = 90, reload = 2.6, auto = true, spread = 0.26, move = 3.2, kick = 0.6, side = 0.3, pen = 0.72, fall = 0.96, speed = 0.92, reward = 300, sound = "shot_rifle2", pellets = 1, zoom = []},
	uragan = {name = "Пулемёт «Ураган»", slot = Slot.PRIMARY, price = 4200, model = "blaster-r", dmg = 33.0, rpm = 720.0, mag = 90, reserve = 180, reload = 4.6, auto = true, spread = 0.6, move = 4.4, kick = 0.62, side = 0.5, pen = 0.76, fall = 0.95, speed = 0.8, reward = 300, sound = "shot_rifle", pellets = 1, zoom = []},

	igla = {name = "СВ «Игла»", slot = Slot.PRIMARY, price = 1700, model = "blaster-f", dmg = 78.0, rpm = 48.0, mag = 10, reserve = 40, reload = 2.8, auto = false, spread = 3.2, move = 1.4, kick = 1.8, side = 0.3, pen = 0.85, fall = 0.98, speed = 0.98, reward = 300, sound = "shot_heavy", pellets = 1, zoom = [30.0, 14.0]},
	grom = {name = "СВ «Гром»", slot = Slot.PRIMARY, price = 4750, model = "blaster-e", dmg = 115.0, rpm = 41.0, mag = 5, reserve = 25, reload = 3.5, auto = false, spread = 4.5, move = 6.0, kick = 3.4, side = 0.4, pen = 0.97, fall = 0.99, speed = 0.8, reward = 100, sound = "shot_sniper", pellets = 1, zoom = [30.0, 12.0]},

	he = {name = "Осколочная", slot = Slot.GRENADE, price = 300, model = "grenade-b", speed = 1.0, max = 1},
	flash = {name = "Световая", slot = Slot.GRENADE, price = 200, model = "grenade-a", speed = 1.0, max = 2},
	smoke = {name = "Дымовая", slot = Slot.GRENADE, price = 300, model = "grenade-a", tint = Color(0.45, 0.8, 0.6), speed = 1.0, max = 1},

	bomb = {name = "Бомба", slot = Slot.BOMB, price = 0, model = "crate-small", scale = 0.5, speed = 1.0},
}

## Предметы без модели в руках.
const GEAR := {
	armor = {name = "Бронежилет", price = 650},
	helmet = {name = "Броня и шлем", price = 1000},
	kit = {name = "Набор сапёра", price = 400},
}

const BUY_MENU := [
	{name = "Пистолеты", items = ["shmel", "kobra"]},
	{name = "Ближний бой", items = ["osa", "shershen", "medved"]},
	{name = "Винтовки", items = ["vepr", "sokol", "uragan", "igla", "grom"]},
	{name = "Снаряжение", items = ["armor", "helmet", "kit"]},
	{name = "Гранаты", items = ["he", "flash", "smoke"]},
]
const NADES := ["he", "flash", "smoke"]


## Экземпляр оружия в инвентаре.
class Item:
	var id: String
	var def: Dictionary
	var ammo := 0
	var reserve := 0

	func _init(weapon_id: String) -> void:
		id = weapon_id
		def = DB[weapon_id]
		ammo = def.get("mag", 0)
		reserve = def.get("reserve", 0)


static func info(id: String) -> Dictionary:
	return DB[id] if DB.has(id) else GEAR[id]


## Создаёт модель, отцентрованную по габаритам; ствол смотрит в -Z.
static func make_model(id: String) -> Node3D:
	var d: Dictionary = DB[id]
	var path: String = d.model if d.model.begins_with("res://") else DIR + d.model + ".glb"
	var holder := Node3D.new()
	var m: Node3D = load(path).instantiate()
	holder.add_child(m)
	m.scale = Vector3.ONE * d.get("scale", 1.0)
	if id == "knife":
		m.basis = (Basis(Vector3.RIGHT, -PI / 2) * Basis(Vector3.UP, PI / 2)).scaled(Vector3.ONE * d.scale)
		m.position = Vector3(0, 0, -0.05)
	else:
		var box := bounds(m)
		m.position = -(m.transform * box.get_center())
		holder.set_meta("length", (m.transform * box).size.z)
	if d.has("tint"):
		for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var mat: StandardMaterial3D = mi.get_active_material(s).duplicate()
				mat.albedo_color = d.tint
				mi.set_surface_override_material(s, mat)
	return holder


## Габариты модели в её собственных координатах.
static func bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var list := root.find_children("*", "MeshInstance3D", true, false)
	for mi: MeshInstance3D in list:
		var xf := Transform3D.IDENTITY
		var n: Node3D = mi
		while n != root:
			xf = n.transform * xf
			n = n.get_parent()
		var b := xf * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out
