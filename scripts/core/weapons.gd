class_name Weapons
## База оружия и снаряжения. Баланс правится здесь.

const DIR := "res://Assets/Blaster Kit/Models/GLB format/"
const SWORD := "res://Assets/Animated Characters Bundle/Accessories/GLB format/sword.glb"

## HEAVY — гранатомёт: только на больших картах, где бомбы не бывает, поэтому клавиша у них общая.
enum Slot {PRIMARY, PISTOL, KNIFE, GRENADE, BOMB, HEAVY}

## spread/move — разброс стоя и добавка на бегу (градусы), kick — отдача за выстрел,
## pen — доля урона сквозь броню, fall — множитель урона на каждые 10 м.
const DB := {
	knife = {name = "Клинок", slot = Slot.KNIFE, price = 0, model = SWORD, scale = 0.36, dmg = 40.0, rpm = 110.0, mag = 0, reserve = 0, reload = 0.0, auto = true, spread = 0.0, move = 0.0, kick = 0.0, side = 0.0, pen = 0.85, fall = 1.0, speed = 1.06, reward = 1500, sound = "knife", pellets = 1, zoom = []},

	shmel = {name = "П-9 «Шмель»", slot = Slot.PISTOL, price = 200, model = "blaster-b", dmg = 30.0, rpm = 380.0, mag = 18, reserve = 72, reload = 1.9, auto = false, spread = 0.45, move = 1.5, kick = 0.75, side = 0.2, pen = 0.5, fall = 0.88, speed = 1.0, reward = 300, sound = "shot_pistol", pellets = 1, zoom = []},
	kobra = {name = "Р-50 «Кобра»", slot = Slot.PISTOL, price = 700, model = "blaster-i", dmg = 58.0, rpm = 230.0, mag = 7, reserve = 35, reload = 2.1, auto = false, spread = 0.35, move = 4.2, kick = 2.6, side = 0.5, pen = 0.92, fall = 0.9, speed = 0.97, reward = 300, sound = "shot_heavy", pellets = 1, zoom = []},

	osa = {name = "ПП «Оса»", slot = Slot.PRIMARY, price = 1250, model = "blaster-k", dmg = 25.0, rpm = 840.0, mag = 30, reserve = 120, reload = 2.1, auto = true, spread = 0.8, move = 1.1, kick = 0.42, side = 0.3, pen = 0.55, fall = 0.84, speed = 1.0, reward = 600, sound = "shot_smg", pellets = 1, zoom = []},
	shershen = {name = "ПП «Шершень»", slot = Slot.PRIMARY, price = 2100, model = "blaster-o", dmg = 25.0, rpm = 780.0, mag = 50, reserve = 100, reload = 2.9, auto = true, spread = 0.75, move = 1.2, kick = 0.4, side = 0.26, pen = 0.68, fall = 0.86, speed = 0.97, reward = 500, sound = "shot_smg", pellets = 1, zoom = []},

	medved = {name = "Дробовик «Медведь»", slot = Slot.PRIMARY, price = 1500, model = "blaster-l", dmg = 22.0, rpm = 75.0, mag = 7, reserve = 28, reload = 2.8, auto = false, spread = 2.9, move = 0.8, kick = 3.2, side = 0.6, pen = 0.6, fall = 0.62, speed = 0.93, reward = 900, sound = "shot_shotgun", pellets = 9, zoom = []},

	## shield — прочность энергощита перед бойцом: держит, пока пушка в руках и не перезаряжается.
	bastion = {name = "Пушка «Бастион»", slot = Slot.PRIMARY, price = 3400, model = "blaster-m", dmg = 27.0, rpm = 450.0, mag = 35, reserve = 105, reload = 3.4, auto = true, spread = 0.9, move = 1.6, kick = 0.5, side = 0.3, pen = 0.65, fall = 0.88, speed = 0.76, reward = 300, sound = "shot_heavy", pellets = 1, zoom = [], shield = 220.0},

	vepr = {name = "АШ «Вепрь»", slot = Slot.PRIMARY, price = 2700, model = "blaster-d", dmg = 36.0, rpm = 600.0, mag = 30, reserve = 90, reload = 2.4, auto = true, spread = 0.32, move = 3.6, kick = 0.78, side = 0.42, pen = 0.78, fall = 0.97, speed = 0.9, reward = 300, sound = "shot_rifle", pellets = 1, zoom = []},
	sokol = {name = "ШВ «Сокол»", slot = Slot.PRIMARY, price = 3000, model = "blaster-p", dmg = 32.0, rpm = 660.0, mag = 30, reserve = 90, reload = 2.6, auto = true, spread = 0.26, move = 3.2, kick = 0.6, side = 0.3, pen = 0.72, fall = 0.96, speed = 0.92, reward = 300, sound = "shot_rifle2", pellets = 1, zoom = []},
	uragan = {name = "Пулемёт «Ураган»", slot = Slot.PRIMARY, price = 4200, model = "blaster-r", dmg = 33.0, rpm = 720.0, mag = 90, reserve = 180, reload = 4.6, auto = true, spread = 0.6, move = 4.4, kick = 0.62, side = 0.5, pen = 0.76, fall = 0.95, speed = 0.8, reward = 300, sound = "shot_rifle", pellets = 1, zoom = []},

	igla = {name = "СВ «Игла»", slot = Slot.PRIMARY, price = 1700, model = "blaster-f", dmg = 78.0, rpm = 48.0, mag = 10, reserve = 40, reload = 2.8, auto = false, spread = 3.2, move = 1.4, kick = 1.8, side = 0.3, pen = 0.85, fall = 0.98, speed = 0.98, reward = 300, sound = "shot_heavy", pellets = 1, zoom = [30.0, 14.0]},
	grom = {name = "СВ «Гром»", slot = Slot.PRIMARY, price = 4750, model = "blaster-e", dmg = 115.0, rpm = 41.0, mag = 5, reserve = 25, reload = 3.5, auto = false, spread = 4.5, move = 6.0, kick = 3.4, side = 0.4, pen = 0.97, fall = 0.99, speed = 0.8, reward = 100, sound = "shot_sniper", pellets = 1, zoom = [30.0, 12.0]},

	## Стреляет ракетой, настройки в rocket.gd.
	taran = {name = "РПГ «Таран»", slot = Slot.HEAVY, price = 2500, model = "blaster-q", scale = 1.35, rocket = true, dmg = 95.0, rpm = 60.0, mag = 1, reserve = 2, reload = 3.6, auto = false, spread = 0.3, move = 2.5, kick = 5.0, side = 0.6, pen = 0.9, fall = 1.0, speed = 0.82, reward = 300, sound = "rocket", pellets = 1, zoom = []},

	he = {name = "Осколочная", slot = Slot.GRENADE, price = 300, model = "grenade-b", speed = 1.0, max = 1},
	flash = {name = "Световая", slot = Slot.GRENADE, price = 200, model = "grenade-a", speed = 1.0, max = 2},
	dome = {name = "Щит", slot = Slot.GRENADE, price = 500, model = "grenade-b", tint = Color(0.3, 0.6, 1.0), speed = 1.0, max = 1},
	smoke = {name = "Дымовая", slot = Slot.GRENADE, price = 300, model = "grenade-a", tint = Color(0.45, 0.8, 0.6), speed = 1.0, max = 1},

	## Сигнал для орбитального удара: настройки самого удара в cruiser.gd.
	flare = {name = "Флаер", slot = Slot.GRENADE, price = 4000, model = "grenade-a", tint = Color(1.0, 0.3, 0.2), speed = 1.0, max = 1},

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
	{name = "Ближний бой", items = ["osa", "shershen", "medved", "bastion"]},
	{name = "Винтовки", items = ["vepr", "sokol", "uragan", "igla", "grom", "taran"]},
	{name = "Снаряжение", items = ["armor", "helmet", "kit"]},
	{name = "Гранаты", items = ["he", "flash", "smoke", "dome", "flare"]},
]
const NADES := ["he", "flash", "smoke", "dome", "flare"]


## Классы большой битвы. guns — что есть в магазине, первое выдаётся сразу; nades и heavy тоже выдаются.
## kind — что ставит клавиша X (station.gd), без него это стимулятор: BOOST_* в actor.gd.
const ROLES := [
	{name = "Штурмовик", mark = "ШТ", guns = ["vepr", "sokol", "bastion", "uragan"], nades = {he = 2, flash = 1}, skill = "Стимулятор", pause = 28.0,
		text = "X — стимулятор: лечит 40 и на 6 секунд ускоряет бег и перезарядку. Две осколочные гранаты."},
	{name = "Медик", mark = "МД", guns = ["shershen", "osa", "sokol"], nades = {smoke = 1, dome = 1}, skill = "Аптечка", kind = "med", pause = 30.0,
		text = "X — аптечка: 22 секунды лечит всех своих в 5 метрах. Раненые видны сквозь стены."},
	{name = "Инженер", mark = "ИН", guns = ["shershen", "vepr", "medved"], nades = {he = 1, dome = 1}, heavy = "taran", skill = "Снабжение", kind = "supply", pause = 30.0,
		text = "X — ящик: даёт патроны и ракеты, быстро чинит танки. Только у инженера есть гранатомёт."},
	{name = "Снайпер", mark = "СН", guns = ["igla", "grom"], nades = {smoke = 1}, flare = true, skill = "Датчик", kind = "radar", pause = 32.0,
		text = "X — датчик: показывает команде врагов в 30 метрах сквозь стены. Только у снайпера есть флаер."},
]


## Экземпляр оружия в инвентаре.
class Item:
	var id: String
	var def: Dictionary
	var ammo := 0
	var reserve := 0
	var shield := 0.0

	func _init(weapon_id: String) -> void:
		id = weapon_id
		def = DB[weapon_id]
		ammo = def.get("mag", 0)
		reserve = def.get("reserve", 0)
		shield = def.get("shield", 0.0)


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
