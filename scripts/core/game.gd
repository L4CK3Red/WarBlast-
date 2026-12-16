extends Node
## Глобальные настройки, параметры матча и раскладка управления.

const T := 0
const CT := 1
const TEAM_NAME := ["Рейдеры", "Спецназ"]
const TEAM_COLOR := [Color("ffb02e"), Color("3fa9f5")]

const MODE_BOMB := 0
const MODE_TDM := 1
const MODE_ZONES := 2
const MODE_BATTLE := 3
const MODE_ZOMBIE := 4
const MODES := ["Закладка бомбы", "Командный бой", "Захват точек", "Большая битва", "Зомби"]

const MODE_TEXT := [
	"5 на 5. Рейдеры закладывают бомбу, спецназ мешает. Раунды и деньги",
	"5 на 5. Кто быстрее наберёт фраги. Возрождение, магазин бесплатный",
	"5 на 5. Занимай точки и держи их. Возрождение, магазин бесплатный",
	"15 на 15. Четыре класса бойцов. У команды запас жизней, кончились — проиграли",
	"Ты и четверо ботов против волн зомби. Погибших поднимают после волны, магазин бесплатный",
]

const MAPS := [
	{id = "port", name = "Порт", text = "Контейнеры, ангар и длинный причал. Много узких углов.", script = "res://scripts/maps/map_port.gd"},
	{id = "city", name = "Центр", text = "Город: ломаные улицы, переулки и площадь посередине.", script = "res://scripts/maps/map_city.gd"},
	{id = "suburb", name = "Пригород", text = "Дворы, заборы и парк. Точки стоят по диагонали.", script = "res://scripts/maps/map_suburb.gd"},
	{id = "depot", name = "Автобаза", text = "Стоянка, полная машин. Одна искра, и всё взлетит.", script = "res://scripts/maps/map_depot.gd"},
	{id = "valley", name = "Долина", text = "Холмы, деревни и форт на горе. Пять точек, простор для большой битвы.", script = "res://scripts/maps/map_valley.gd", modes = [MODE_ZONES, MODE_BATTLE], big = true},
	{id = "canyon", name = "Каньон", text = "Пустыня, шоссе и сухое русло. Заправки, нефтебазы и красные скалы.", script = "res://scripts/maps/map_canyon.gd", modes = [MODE_ZONES, MODE_BATTLE], big = true},
]

## reaction — сек. до первого выстрела; err — ошибка прицеливания в градусах;
## turn — скорость доводки; head — шанс целиться в голову; comp — контроль отдачи;
## wit — тактика: укрытия, обходы, работа в паре, щиты (0 — не умеет, 1 — всегда).
const DIFFICULTY := [
	{name = "Новичок", text = "Боты медленно реагируют и часто мажут", reaction = 0.85, err = 5.2, turn = 4.0, head = 0.05, comp = 0.15, fov = 50.0, nades = 0.1, hear = 14.0, strafe = 0.1, wit = 0.1},
	{name = "Обычный", text = "Ровный бой для разминки", reaction = 0.52, err = 3.1, turn = 6.5, head = 0.18, comp = 0.45, fov = 58.0, nades = 0.35, hear = 20.0, strafe = 0.4, wit = 0.4},
	{name = "Опытный", text = "Прячутся, обходят, ставят щиты, стреляют метко", reaction = 0.32, err = 1.8, turn = 10.0, head = 0.38, comp = 0.7, fov = 66.0, nades = 0.6, hear = 26.0, strafe = 0.7, wit = 0.75},
	{name = "Эксперт", text = "Действуют командой и почти не прощают ошибок", reaction = 0.19, err = 0.95, turn = 15.0, head = 0.6, comp = 0.9, fov = 75.0, nades = 0.85, hear = 32.0, strafe = 0.9, wit = 1.0},
]

## До скольких побед играем: режим с бомбой / фраги в командном бою / очки за точки / запас жизней в большой битве / волны зомби.
const LENGTHS := [
	{name = "Быстрый", wins = 4, frags = 30, points = 200, tickets = 150, waves = 5},
	{name = "Обычный", wins = 7, frags = 50, points = 400, tickets = 300, waves = 10},
	{name = "Полный", wins = 13, frags = 100, points = 700, tickets = 600, waves = 20},
]
const QUALITY := ["Низкое", "Среднее", "Высокое"]
const CROSS_COLORS := [Color("5dff8f"), Color("ffffff"), Color("42d4ff"), Color("ff5a5a"), Color("ffe14a")]

const PATH := "user://settings.cfg"

var setup := {map = 0, difficulty = 1, team = CT, mode = MODE_BOMB, length = 1, time = 0, weather = 0, role = 0}
var opts := {sens = 1.0, volume = 0.8, fov = 80.0, quality = 2, fullscreen = false, cross = 0, name = "Игрок"}

signal options_changed


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.physics_ticks_per_second = 120  # ровная стрельба и движение
	_bind_input()
	load_settings()
	apply_options()


## Подходит ли карта режиму. Без списка modes — любому.
func fits(map: int, mode: int) -> bool:
	return mode in MAPS[map].get("modes", [mode])


## Большая ли карта: только там продаются флаер и гранатомёт.
func big_map() -> bool:
	return MAPS[setup.map].get("big", false)


func diff() -> Dictionary:
	return DIFFICULTY[setup.difficulty]


func load_settings() -> void:
	var f := ConfigFile.new()
	if f.load(PATH) != OK:
		return
	for k in setup:
		setup[k] = int(f.get_value("setup", k, setup[k]))
	for k in opts:
		opts[k] = f.get_value("opts", k, opts[k])
	setup.mode = clampi(setup.mode, 0, MODES.size() - 1)
	setup.map = clampi(setup.map, 0, MAPS.size() - 1)
	setup.difficulty = clampi(setup.difficulty, 0, DIFFICULTY.size() - 1)
	setup.length = clampi(setup.length, 0, LENGTHS.size() - 1)
	setup.time = clampi(setup.time, 0, DayLight.TIMES.size() - 1)
	setup.weather = clampi(setup.weather, 0, DayLight.WEATHER.size() - 1)
	setup.role = clampi(setup.role, 0, Weapons.ROLES.size() - 1)


func save_settings() -> void:
	var f := ConfigFile.new()
	for k in setup:
		f.set_value("setup", k, setup[k])
	for k in opts:
		f.set_value("opts", k, opts[k])
	f.save(PATH)


func apply_options() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(opts.volume, 0.0001)))
	var win := get_window()
	if not OS.get_cmdline_user_args().has("--autotest"):
		var want := Window.MODE_FULLSCREEN if opts.fullscreen else Window.MODE_WINDOWED
		if opts.fullscreen != (win.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]):
			win.mode = want
	win.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][opts.quality]
	win.scaling_3d_scale = [0.75, 1.0, 1.0][opts.quality]
	options_changed.emit()


func _bind_input() -> void:
	var keys := {
		forward = [KEY_W], back = [KEY_S], left = [KEY_A], right = [KEY_D],
		jump = [KEY_SPACE], crouch = [KEY_CTRL, KEY_C], walk = [KEY_SHIFT],
		reload = [KEY_R], use = [KEY_E], drop = [KEY_G], buy = [KEY_B], skill = [KEY_X], torch = [KEY_F], score = [KEY_TAB],
		slot1 = [KEY_1], slot2 = [KEY_2], slot3 = [KEY_3], slot4 = [KEY_4], slot5 = [KEY_5],
		quickswap = [KEY_Q], pause = [KEY_ESCAPE],
	}
	for action in keys:
		InputMap.add_action(action)
		for k in keys[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
	# Режим наблюдателя: Ctrl+F
	InputMap.add_action("observe")
	var combo := InputEventKey.new()
	combo.physical_keycode = KEY_F
	combo.ctrl_pressed = true
	InputMap.action_add_event("observe", combo)
	var buttons := {fire = MOUSE_BUTTON_LEFT, aim = MOUSE_BUTTON_RIGHT, next_weapon = MOUSE_BUTTON_WHEEL_DOWN, prev_weapon = MOUSE_BUTTON_WHEEL_UP}
	for action in buttons:
		InputMap.add_action(action)
		var m := InputEventMouseButton.new()
		m.button_index = buttons[action]
		InputMap.action_add_event(action, m)
