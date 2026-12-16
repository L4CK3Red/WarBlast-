class_name MainMenu
extends Control
## Главное меню: слева режим, справа сетка карт, внизу настройки матча и «В бой».
## Новые карты и режимы встают сами: сетка карт прокручивается.

signal play

const GOLD := Color("ffd25e")
const GAP := 14

var main: Node
var _cards := []
var _modes := []
var _diff_note: Label
var _length_note: Label
var _side: Control
var _root: Control


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var page := MarginContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["left", "right"]:
		page.add_theme_constant_override("margin_" + k, 44)
	page.add_theme_constant_override("margin_top", 24)
	page.add_theme_constant_override("margin_bottom", 30)
	_root = page
	add_child(_root)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", GAP)
	_root.add_child(rows)
	rows.add_child(_header())
	var middle := HBoxContainer.new()
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", GAP)
	middle.add_child(_mode_panel())
	middle.add_child(_map_panel())
	rows.add_child(middle)
	rows.add_child(_match_panel())
	_pick_mode(Game.setup.mode)


func _header() -> Control:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 10)
	var big := UiKit.label("Пять на пять", 58, Color.WHITE, true)
	big.add_theme_constant_override("shadow_offset_y", 4)
	big.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	big.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(big)
	for b in [["Настройки", _settings], ["Управление", _help], ["Выход", func(): get_tree().quit()]]:
		var btn := UiKit.button(b[0], b[1], 17)
		btn.custom_minimum_size = Vector2(140, 46)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(btn)
	return h


func _mode_panel() -> Control:
	var w := UiKit.window("Режим")
	w[0].custom_minimum_size.x = 400
	for i in Game.MODES.size():
		var b := _choice(func(): _pick_mode(i))
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 92
		var v := _inside(b)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(UiKit.label(Game.MODES[i], 23, UiKit.INK, true))
		v.add_child(_small(Game.MODE_TEXT[i], 15))
		_modes.append(b)
		w[1].add_child(b)
	return w[0]


func _map_panel() -> Control:
	var w := UiKit.window("Карта")
	w[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for i in Game.MAPS.size():
		grid.add_child(_map_card(i))
	scroll.add_child(grid)
	w[1].add_child(scroll)
	for k in [["Время суток", "time", DayLight.TIMES], ["Погода", "weather", DayLight.WEATHER]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		var l := UiKit.label(k[0], 16, UiKit.INK, true)
		l.custom_minimum_size.x = 100
		h.add_child(l)
		var seg := UiKit.segments(k[2].map(func(t): return t.name), Game.setup[k[1]], func(i):
			Game.setup[k[1]] = i
			main.show_backdrop(Game.setup.map))
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(seg)
		w[1].add_child(h)
	return w[0]


func _map_card(i: int) -> Button:
	var m: Dictionary = Game.MAPS[i]
	var b := _choice(func(): _pick_map(i))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 236
	var v := _inside(b)
	var pic := Radar.new()
	pic.follow = false
	pic.map = main.map_data(i)
	pic.custom_minimum_size.y = 130
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(pic)
	v.add_child(UiKit.label(m.name, 22, UiKit.INK, true))
	var t := _small(m.text, 14)
	t.custom_minimum_size.y = 36
	t.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	v.add_child(t)
	_cards.append(b)
	return b


func _match_panel() -> Control:
	var p := PanelContainer.new()
	var s := UiKit.nine("Extra/Default/button_rectangle", 12, 12, 12, 12)
	s.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", s)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 26)
	p.add_child(h)
	_diff_note = _small(Game.diff().text, 14)
	_field(h, "Сложность ботов", UiKit.segments(Game.DIFFICULTY.map(func(d): return d.name), Game.setup.difficulty, func(i):
		Game.setup.difficulty = i
		_diff_note.text = Game.DIFFICULTY[i].text), _diff_note, 1.35)
	var side_i: int = {Game.CT: 0, Game.T: 1}.get(Game.setup.team, 2)
	_field(h, "Твоя команда", UiKit.segments(["Спецназ", "Рейдеры", "Случайно"], side_i, func(i): Game.setup.team = [Game.CT, Game.T, -1][i]), _small("Свои на экране всегда синие", 14))
	_length_note = _small("", 14)
	_field(h, "Длина матча", UiKit.segments(Game.LENGTHS.map(func(l): return l.name), Game.setup.length, func(i):
		Game.setup.length = i
		_refresh_length()), _length_note)
	var go := UiKit.button("В бой", func():
		Game.save_settings()
		play.emit(), 32)
	go.add_theme_stylebox_override("normal", _accent(GOLD))
	go.add_theme_stylebox_override("hover", _accent(Color("ffe08a")))
	go.custom_minimum_size = Vector2(230, 86)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(go)
	return p


func _field(box: Control, title: String, c: Control, note: Label, ratio := 1.0) -> void:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_stretch_ratio = ratio
	v.add_theme_constant_override("separation", 4)
	v.add_child(UiKit.label(title, 16, UiKit.INK, true))
	v.add_child(c)
	v.add_child(note)
	box.add_child(v)


## Подпись, которая переносится по словам и не мешает нажимать на карточку.
func _small(text: String, size: int) -> Label:
	var l := UiKit.label(text, size, UiKit.INK_SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _choice(on_pick: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.pressed.connect(func():
		Sfx.ui("ui_click")
		on_pick.call())
	b.mouse_entered.connect(func():
		if not b.disabled:
			Sfx.ui("ui_hover"))
	return b


func _inside(b: Button) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 13)
	v.offset_bottom = -17
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	b.add_child(v)
	return v


func _accent(c: Color) -> StyleBoxTexture:
	var s := UiKit.nine("Extra/Default/button_rectangle_depth", 12, 12, 12, 16, c)
	s.content_margin_bottom = 14
	s.content_margin_top = 8
	return s


func _pick_mode(i: int) -> void:
	Game.setup.mode = i
	for k in _modes.size():
		_modes[k].button_pressed = k == i
	# Карты, которые режиму не подходят, гаснут
	for k in _cards.size():
		var ok := Game.fits(k, i)
		_cards[k].disabled = not ok
		_cards[k].modulate.a = 1.0 if ok else 0.45
		_cards[k].tooltip_text = "" if ok else "Эта карта слишком большая для режима «%s»" % Game.MODES[i]
	_refresh_length()
	var map: int = Game.setup.map
	if not Game.fits(map, i):
		for k in Game.MAPS.size():
			if Game.fits(k, i):
				map = k
				break
	_pick_map(map)


func _pick_map(i: int) -> void:
	Game.setup.map = i
	for k in _cards.size():
		_cards[k].button_pressed = k == i
	main.show_backdrop(i)


func _refresh_length() -> void:
	var l: Dictionary = Game.LENGTHS[Game.setup.length]
	_length_note.text = ["До %d выигранных раундов" % l.wins, "До %d фрагов" % l.frags, "До %d очков за точки" % l.points, "По %d жизней у команды" % l.tickets, "Продержаться %d волн" % l.waves][Game.setup.mode]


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
			["1 — 5, колесо, Q", "Смена оружия; повторное 4 листает гранаты, 5 — бомба или гранатомёт"], ["E", "Взять оружие, заложить или обезвредить бомбу, сесть в танк"],
			["G", "Выбросить оружие или бомбу"], ["B", "Магазин в зоне закупки у базы"], ["X", "Способность класса в большой битве"], ["Tab", "Таблица счёта"], ["F", "Фонарик. С ним тебя видно издалека"], ["Ctrl + F", "Наблюдать за ботами и картой, ещё раз — вернуться в бой"], ["Esc", "Пауза"]]:
		g.add_child(UiKit.label(p[0], 17, UiKit.INK, true))
		g.add_child(UiKit.label(p[1], 17, UiKit.INK_SOFT))
	w[1].add_child(g)
	var b := UiKit.button("Назад", _back)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.custom_minimum_size.x = 150
	w[1].add_child(b)
	_overlay(c)
