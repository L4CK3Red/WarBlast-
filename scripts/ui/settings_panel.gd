class_name SettingsPanel
extends CenterContainer
## Окно настроек: общее для главного меню и паузы.

signal closed


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var w := UiKit.window("Настройки")
	w[0].custom_minimum_size = Vector2(620, 0)
	add_child(w[0])
	var box: VBoxContainer = w[1]
	_slider(box, "Чувствительность мыши", "sens", 0.1, 4.0, 0.05, "%.2f")
	_slider(box, "Угол обзора", "fov", 65.0, 105.0, 1.0, "%.0f°")
	_slider(box, "Громкость", "volume", 0.0, 1.0, 0.05, "%.2f")
	_row(box, "Графика", UiKit.segments(Game.QUALITY, Game.opts.quality, func(i): _set_opt("quality", i)))
	_row(box, "Экран", UiKit.segments(["В окне", "Полный экран"], 1 if Game.opts.fullscreen else 0, func(i): _set_opt("fullscreen", i == 1)))
	var cross := HBoxContainer.new()
	cross.add_theme_constant_override("separation", 8)
	var g := ButtonGroup.new()
	for i in Game.CROSS_COLORS.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = i == Game.opts.cross
		b.custom_minimum_size = Vector2(52, 42)
		var dot := ColorRect.new()
		dot.color = Game.CROSS_COLORS[i]
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.position = Vector2(14, 10)
		dot.size = Vector2(24, 18)
		b.add_child(dot)
		b.pressed.connect(func():
			Sfx.ui("ui_click")
			_set_opt("cross", i))
		cross.add_child(b)
	_row(box, "Цвет прицела", cross)
	var name_edit := LineEdit.new()
	name_edit.text = Game.opts.name
	name_edit.max_length = 14
	name_edit.text_changed.connect(func(t): Game.opts.name = t if t.strip_edges() != "" else "Игрок")
	_row(box, "Имя", name_edit)
	var back := UiKit.button("Готово", func():
		Game.save_settings()
		closed.emit())
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	back.custom_minimum_size.x = 160
	box.add_child(back)


func _set_opt(key: String, value: Variant) -> void:
	Game.opts[key] = value
	Game.apply_options()


func _row(box: Control, title: String, c: Control) -> void:
	var h := HBoxContainer.new()
	var l := UiKit.label(title, 18)
	l.custom_minimum_size.x = 220
	h.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	box.add_child(h)


func _slider(box: Control, title: String, key: String, lo: float, hi: float, step: float, fmt: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = Game.opts[key]
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v := UiKit.label(fmt % Game.opts[key], 17, UiKit.INK_SOFT)
	v.custom_minimum_size.x = 52
	s.value_changed.connect(func(x):
		v.text = fmt % x
		_set_opt(key, x))
	h.add_child(s)
	h.add_child(v)
	_row(box, title, h)
