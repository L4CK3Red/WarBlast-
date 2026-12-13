class_name UiKit
## Оформление интерфейса на базе UI Pack - Sci-fi: шрифты, панели, тема.

const P := "res://Assets/UI Pack - Sci-fi/"
const INK := Color("2b3142")
const INK_SOFT := Color("6a7184")
const PAPER := Color("dcdfe9")
const DARK := Color(0.07, 0.085, 0.12, 0.74)
const RED := Color("e8364f")
const GREEN := Color("2fbf71")

static var _font: Font
static var _bold: Font
static var _num: Font
static var _theme: Theme


static func font() -> Font:
	if _font == null:
		_font = _system(500)
	return _font


static func bold() -> Font:
	if _bold == null:
		_bold = _system(750)
	return _bold


## В шрифтах Kenney нет кириллицы, поэтому русский текст — системным, цифры — Kenney Future.
static func _system(weight: int) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Roboto Condensed", "Segoe UI", "Arial"])
	f.font_weight = weight
	f.multichannel_signed_distance_field = false
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	return f


static func num() -> Font:
	if _num == null:
		_num = load(P + "Font/Kenney Future Narrow.ttf")
	return _num


static func tex(path: String) -> Texture2D:
	return load(P + "PNG/" + path + ".png")


static func nine(path: String, l := 12.0, t := 12.0, r := 12.0, b := 12.0, tint := Color.WHITE) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = tex(path)
	s.texture_margin_left = l
	s.texture_margin_top = t
	s.texture_margin_right = r
	s.texture_margin_bottom = b
	s.modulate_color = tint
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 18
	t.set_color("font_color", "Label", INK)

	var normal := nine("Extra/Default/button_rectangle_depth", 12, 12, 12, 16)
	var hover := nine("Extra/Default/button_rectangle_depth", 12, 12, 12, 16, Color("fff0c9"))
	var pressed := nine("Extra/Default/button_rectangle", 12, 12, 12, 12, Color("ffd773"))
	var off := nine("Extra/Default/button_rectangle", 12, 12, 12, 12, Color(1, 1, 1, 0.45))
	for s: StyleBoxTexture in [normal, hover, pressed, off]:
		s.content_margin_left = 16
		s.content_margin_right = 16
		s.content_margin_top = 9
		s.content_margin_bottom = 14
	pressed.content_margin_top = 13
	pressed.content_margin_bottom = 10
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(2)
	focus.border_color = Color("ffb02e")
	focus.set_corner_radius_all(5)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", off)
	t.set_stylebox("focus", "Button", focus)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(INK, 0.45))
	t.set_font("font", "Button", bold())

	var line := nine("Extra/Default/panel_square", 10, 10, 10, 10)
	line.content_margin_left = 12
	line.content_margin_right = 12
	t.set_stylebox("normal", "LineEdit", line)
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK)

	var rail := nine("Grey/Default/bar_square_small", 8, 6, 8, 6, Color("8b90a3"))
	rail.content_margin_top = 8
	rail.content_margin_bottom = 8
	t.set_stylebox("slider", "HSlider", rail)
	var fill := nine("Blue/Default/bar_square_small", 8, 6, 8, 6)
	fill.content_margin_top = 8
	fill.content_margin_bottom = 8
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var knob := tex("Yellow/Default/bar_square_large_square")
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)
	_theme = t
	return t


static func label(text: String, size := 18, color := INK, heavy := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", bold() if heavy else font())
	return l


## Панель с цветной шапкой-«лезвием» из пака. Возвращает [панель, контейнер содержимого].
static func window(title: String, color := "Blue") -> Array:
	var p := PanelContainer.new()
	var s := nine(color + "/Default/button_square_header_blade_rectangle_screws", 120, 34, 16, 16)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 4
	s.content_margin_bottom = 20
	p.add_theme_stylebox_override("panel", s)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	var l := label(title, 17, Color.WHITE, true)
	l.custom_minimum_size.y = 34
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(l)
	return [p, v]


static func button(text: String, on_click: Callable, size := 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func():
		Sfx.ui("ui_click")
		on_click.call())
	b.mouse_entered.connect(func(): Sfx.ui("ui_hover"))
	return b


## Ряд переключателей «один из». on_pick получает индекс.
static func segments(names: Array, current: int, on_pick: Callable, columns := 0) -> GridContainer:
	var row := GridContainer.new()
	row.columns = columns if columns > 0 else names.size()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	var g := ButtonGroup.new()
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = i == current
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(func():
			Sfx.ui("ui_click")
			on_pick.call(i))
		b.mouse_entered.connect(func(): Sfx.ui("ui_hover"))
		row.add_child(b)
	return row


static func blaster_icon(id: String) -> Texture2D:
	var d: Dictionary = Weapons.DB.get(id, {})
	if d.is_empty() or d.model.begins_with("res://"):
		return null
	return load("res://Assets/Blaster Kit/Previews/" + d.model + ".png")
