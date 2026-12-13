extends Node
## Точка входа: переключает меню и матч, держит облёт карты на фоне меню.

var menu: MainMenu
var ui: CanvasLayer
var game: Match
var camera: Camera3D
var _maps := {}
var _shown := -1
var _angle := 0.6


func _ready() -> void:
	randomize()
	ui = CanvasLayer.new()
	add_child(ui)
	open_menu()


## Карта для меню (без навмеша). Строится один раз и переиспользуется.
func map_data(i: int) -> MapBase:
	if not _maps.has(i):
		var m: MapBase = load(Game.MAPS[i].script).new()
		add_child(m)
		m.setup(false)
		remove_child(m)
		_maps[i] = m
	return _maps[i]


func show_backdrop(i: int) -> void:
	# Второй клик в том же кадре не должен вернуть фон поверх матча.
	if game:
		return
	if map_data(i).time != Game.setup.time or map_data(i).weather != Game.setup.weather:
		map_data(i).set_time(Game.setup.time)
	if _shown == i:
		return
	if _shown >= 0:
		remove_child(_maps[_shown])
	_shown = i
	add_child(map_data(i))
	if camera == null:
		camera = Camera3D.new()
		camera.fov = 52
		camera.far = 900
		add_child(camera)
	camera.current = true
	_orbit(0.0)


func _orbit(delta: float) -> void:
	_angle += delta * 0.045
	var b := map_data(_shown).bounds
	var c := Vector3(b.get_center().x, 0, b.get_center().y)
	var r := maxf(b.size.x, b.size.y) * 0.62
	camera.look_at_from_position(c + Vector3(cos(_angle) * r, 30, sin(_angle) * r), c + Vector3(0, -2, 0))


func _process(delta: float) -> void:
	if camera and menu:
		_orbit(delta)


func open_menu() -> void:
	_close_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.ambient("")
	Sfx.music(true)
	menu = MainMenu.new()
	menu.main = self
	menu.play.connect(start_game)
	ui.add_child(menu)


func start_game() -> void:
	if menu:
		menu.hide()
		menu.queue_free()
		menu = null
	if _shown >= 0:
		remove_child(_maps[_shown])
		_shown = -1
	for m in _maps.values():
		m.free()
	_maps.clear()
	if camera:
		camera.queue_free()
		camera = null
	_close_game()
	Sfx.music(false)
	game = Match.new()
	add_child(game)
	game.exit_requested.connect(open_menu, CONNECT_DEFERRED)
	game.restart_requested.connect(start_game, CONNECT_DEFERRED)
	game.start()


func _close_game() -> void:
	get_tree().paused = false
	if game:
		game.free()
		game = null


func _exit_tree() -> void:
	for i in _maps:
		if i != _shown:
			_maps[i].free()
