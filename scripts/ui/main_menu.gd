class_name MainMenu
extends Control
## Главное меню: выбор карты, режима, сложности, стороны и длины матча.

signal play

var main: Node
var _cards := []
var _diff_note: Label
var _side: Control
var _root: Control


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var title := VBoxContainer.new()
	title.position = Vector2(56, 40)
	title.add_theme_constant_override("separation", -8)
	var big := UiKit.label("Пять на пять", 76, Color.WHITE, true)
	big.add_theme_constant_override("shadow_offset_y", 4)
	big.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	title.add_child(big)
	var sub := UiKit.label("Командный шутер против ботов", 22, Color.WHITE)
	sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	title.add_child(sub)
	_root.add_child(title)

	# Параметры матча
	var w := UiKit.window("Матч")
	var panel: Control = w[0]
	panel.position = Vector2(56, 196)
	panel.custom_minimum_size.x = 520
	_root.add_child(panel)
	var box: VBoxContainer = w[1]
	_field(box, "Режим", UiKit.segments(Game.MODES, Game.setup.mode, func(i): Game.setup.mode = i))
	_field(box, "Сложность ботов", UiKit.segments(Game.DIFFICULTY.map(func(d): return d.name), Game.setup.difficulty, func(i):
		Game.setup.difficulty = i
		_diff_note.text = Game.DIFFICULTY[i].text))
	_diff_note = UiKit.label(Game.diff().text, 15, UiKit.INK_SOFT)
	box.add_child(_diff_note)
	var side_i: int = {Game.CT: 0, Game.T: 1}.get(Game.setup.team, 2)
	_field(box, "Твоя команда", UiKit.segments(["Спецназ", "Рейдеры", "Случайно"], side_i, func(i): Game.setup.team = [Game.CT, Game.T, -1][i]))
	_field(box, "Длина матча", UiKit.segments(Game.LENGTHS.map(func(l): return l.name), Game.setup.length, func(i): Game.setup.length = i))
	var go := UiKit.button("В бой", func():
		Game.save_settings()
		play.emit(), 28)
	go.add_theme_stylebox_override("normal", _accent(Color("ffd25e")))
	go.add_theme_stylebox_override("hover", _accent(Color("ffe08a")))
	go.custom_minimum_size.y = 68
	box.add_child(go)

	var links := HBoxContainer.new()
	links.add_theme_constant_override("separation", 8)
	links.add_child(_wide(UiKit.button("Настройки", _settings, 16)))
	links.add_child(_wide(UiKit.button("Управление", _help, 16)))
	links.add_child(_wide(UiKit.button("Выход", func(): get_tree().quit(), 16)))
	box.add_child(links)

	# Карты
	var maps := HBoxContainer.new()
	maps.add_theme_constant_override("separation", 16)
	maps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	maps.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(maps)
	for i in Game.MAPS.size():
		maps.add_child(_card(i))
	maps.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 44)
	_select(Game.setup.map)


func _wide(b: Button) -> Button:
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _accent(c: Color) -> StyleBoxTexture:
	var s := UiKit.nine("Extra/Default/button_rectangle_depth", 12, 12, 12, 16, c)
	s.content_margin_bottom = 14
	s.content_margin_top = 8
	return s


func _field(box: Control, title: String, c: Control) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.add_child(UiKit.label(title, 16, UiKit.INK_SOFT, true))
	v.add_child(c)
	box.add_child(v)


func _card(i: int) -> Button:
	var m: Dictionary = Game.MAPS[i]
	var b := Button.new()
	b.custom_minimum_size = Vector2(286, 316)
	b.toggle_mode = true
	var pic := Radar.new()
	pic.follow = false
	pic.map = main.map_data(i)
	pic.position = Vector2(14, 14)
	pic.size = Vector2(258, 190)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pic)
	var n := UiKit.label(m.name, 26, UiKit.INK, true)
	n.position = Vector2(18, 208)
	b.add_child(n)
	var t := UiKit.label(m.text, 14, UiKit.INK_SOFT)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.position = Vector2(18, 242)
	t.custom_minimum_size = Vector2(250, 0)
	b.add_child(t)
	b.pressed.connect(func():
		Sfx.ui("ui_click")
		_select(i))
	b.mouse_entered.connect(func(): Sfx.ui("ui_hover"))
	_cards.append(b)
	return b


func _select(i: int) -> void:
	Game.setup.map = i
	for k in _cards.size():
		_cards[k].button_pressed = k == i
	main.show_backdrop(i)


func _overlay(c: Control) -> void:
	_root.hide()
	if _side:
		_side.queue_free()
	_side = c
	add_child(c)


func _back() -> void:
	if _side:
		_side.queue_free()
		_side = null
	_root.show()


func _settings() -> void:
	var s := SettingsPanel.new()
	s.closed.connect(_back)
	_overlay(s)


func _help() -> void:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var w := UiKit.window("Управление")
	w[0].custom_minimum_size.x = 680
	c.add_child(w[0])
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 30)
	g.add_theme_constant_override("v_separation", 7)
	for p in [["WASD", "Движение"], ["Shift", "Тихий шаг: враги не слышат"], ["Ctrl или C", "Присесть, точнее стрелять"], ["Пробел", "Прыжок"],
			["Левая кнопка мыши", "Огонь, бросок гранаты"], ["Правая кнопка мыши", "Оптика или короткий бросок"], ["R", "Перезарядка"],
			["1 — 5, колесо, Q", "Смена оружия; повторное 4 листает гранаты"], ["E", "Взять оружие, заложить или обезвредить бомбу"],
			["G", "Выбросить оружие или бомбу"], ["B", "Магазин в начале раунда"], ["Tab", "Таблица счёта"], ["Esc", "Пауза"]]:
		g.add_child(UiKit.label(p[0], 17, UiKit.INK, true))
		g.add_child(UiKit.label(p[1], 17, UiKit.INK_SOFT))
	w[1].add_child(g)
	var b := UiKit.button("Назад", _back)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.custom_minimum_size.x = 150
	w[1].add_child(b)
	_overlay(c)
