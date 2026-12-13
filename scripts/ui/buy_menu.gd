class_name BuyMenu
extends CenterContainer
## Магазин: B открывает, клик покупает. Показывает цену и сравнение характеристик.

var game: Match
var _money: Label
var _note: Label
var _info: Control
var _hover := ""
var _buttons := {}
var _roles: Array[Button] = []           # классы, только в большой битве
var _role_text: Label


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := UiKit.window("Магазин")
	add_child(w[0])
	var box: VBoxContainer = w[1]
	var head := HBoxContainer.new()
	_money = UiKit.label("", 30, Color("1c8a4d"))
	_money.add_theme_font_override("font", UiKit.num())
	_money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_money)
	_note = UiKit.label("", 17, UiKit.RED, true)
	head.add_child(_note)
	box.add_child(head)

	if game.battle():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var group := ButtonGroup.new()
		for i in Weapons.ROLES.size():
			var b := Button.new()
			b.text = Weapons.ROLES[i].name
			b.toggle_mode = true
			b.button_group = group
			b.focus_mode = Control.FOCUS_NONE
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(212, 56)
			b.add_theme_font_size_override("font_size", 20)
			b.pressed.connect(func(): _pick_role(i))
			b.mouse_entered.connect(func():
				Sfx.ui("ui_hover")
				_role_text.text = Weapons.ROLES[i].text)
			b.mouse_exited.connect(refresh)
			_roles.append(b)
			row.add_child(b)
		box.add_child(row)
		_role_text = UiKit.label("", 16, UiKit.INK_SOFT)
		box.add_child(_role_text)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	box.add_child(cols)
	for cat in Weapons.BUY_MENU:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.add_child(UiKit.label(cat.name, 16, UiKit.INK_SOFT, true))
		for id: String in cat.items:
			if id in ["flare", "taran"] and not Game.big_map():
				continue
			col.add_child(_item(id))
		cols.add_child(col)
	_info = Control.new()
	_info.custom_minimum_size = Vector2(0, 86)
	_info.draw.connect(_draw_info)
	box.add_child(_info)


func _item(id: String) -> Button:
	var d := Weapons.info(id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(212, 72)
	b.clip_contents = true
	b.focus_mode = Control.FOCUS_NONE
	var icon := UiKit.blaster_icon(id)
	if icon:
		var t := TextureRect.new()
		t.texture = icon
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.position = Vector2(146, 5)
		t.size = Vector2(58, 54)
		t.modulate = d.get("tint", Color.WHITE)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(t)
	var n := UiKit.label(d.name, 15, UiKit.INK, true)
	n.position = Vector2(12, 9)
	b.add_child(n)
	var p := UiKit.label("$%d" % d.price, 18, UiKit.INK_SOFT)
	p.add_theme_font_override("font", UiKit.num())
	p.position = Vector2(12, 31)
	b.add_child(p)
	b.pressed.connect(func(): _buy(id))
	b.mouse_entered.connect(func():
		_hover = id
		Sfx.ui("ui_hover")
		_info.queue_redraw())
	_buttons[id] = [b, n, p]
	return b


func _pick_role(i: int) -> void:
	var err := game.pick_role(game.player, i)
	_note.text = err
	Sfx.ui("buy" if err == "" else "deny")
	if err == "":
		Game.setup.role = i
		Game.save_settings()
	refresh()


func _buy(id: String) -> void:
	var err := game.buy(game.player, id)
	_note.text = err
	Sfx.ui("buy" if err == "" else "deny")
	refresh()


func refresh() -> void:
	var p := game.player
	var free := game.arcade()
	_money.text = "Всё бесплатно" if free else "$ %d" % p.money
	_money.add_theme_font_override("font", UiKit.bold() if free else UiKit.num())
	if not visible:
		_note.text = ""
	if p.role >= 0:
		for i in _roles.size():
			_roles[i].set_pressed_no_signal(i == p.role)
		_role_text.text = Weapons.ROLES[p.role].text
	for id in _buttons:
		_buttons[id][0].visible = game.role_has(p, id) and not (p.role >= 0 and id == "kit")
		var ok: bool = free or p.money >= Weapons.info(id).price
		if id == "kit" and (p.team != Game.CT or free):
			ok = false
		if id == "flare" and game.now < p.flare_next:
			ok = false
		_buttons[id][0].modulate = Color(1, 1, 1, 1.0 if ok else 0.5)
		var owned: bool = (id == "armor" and p.armor >= 100) or (id == "helmet" and p.helmet) or (id == "kit" and p.kit) or (p.nades.get(id, 0) > 0)
		for it in p.items.values():
			owned = owned or it.id == id
		if id == "flare" and not owned and game.now < p.flare_next:
			_buttons[id][2].text = game.flare_wait(p) if free else "Уже был"
			owned = not free  # надпись буквами, а не цифрами
		elif free:
			_buttons[id][2].text = "Есть" if owned else ""
		else:
			_buttons[id][2].text = ("Есть, $%d" if owned else "$%d") % Weapons.info(id).price
		_buttons[id][2].add_theme_font_override("font", UiKit.bold() if owned else UiKit.num())
	_info.queue_redraw()


func _draw_info() -> void:
	var f := UiKit.font()
	if _hover == "":
		_info.draw_string(f, Vector2(0, 30), "Наведи на предмет, чтобы увидеть характеристики", 0, -1, 16, UiKit.INK_SOFT)
		return
	var d := Weapons.info(_hover)
	var title: String = d.name
	if d.has("shield"):
		title += ". Щит у плеч держит %d урона. Живот, ноги и бока открыты, при перезарядке гаснет" % d.shield
	_info.draw_string(UiKit.bold(), Vector2(0, 20), title, 0, -1, 18, UiKit.INK)
	var texts := {
		taran = "Против танков: три попадания уничтожают танк. В запасе две ракеты до возрождения.",
		armor = "Снижает урон в корпус. Ломается от попаданий.", helmet = "Бронежилет и защита от попаданий в голову.",
		kit = "Обезвреживание за 5 секунд вместо 10.", he = "Урон по площади, до 98 вблизи.",
		flash = "Ослепляет врагов, которые смотрят на вспышку.", smoke = "Закрывает обзор на 16 секунд. Боты сквозь дым не видят.",
		flare = "Вызывает крейсер: 20 секунд обстрела круга в 10 метров. Можно брать раз в 3 минуты.",
		dome = "Купол на 9 секунд. Держит заряды и взрывы в обе стороны, но сквозь него можно пройти.",
	}
	if texts.has(_hover):
		_info.draw_string(f, Vector2(0, 48), texts[_hover], 0, -1, 16, UiKit.INK_SOFT)
		return
	var stats := [
		["Урон", d.dmg * d.pellets / 120.0], ["Темп стрельбы", d.rpm / 850.0],
		["Точность", 1.0 - minf(d.spread, 3.0) / 3.4 if d.zoom.is_empty() else 1.0],
		["Контроль", 1.0 - minf(d.kick, 3.4) / 3.8], ["Против брони", d.pen], ["Подвижность", (d.speed - 0.7) / 0.32],
	]
	var w := _info.size.x / 6.0
	for i in stats.size():
		var x := i * w
		_info.draw_string(f, Vector2(x, 48), stats[i][0], 0, -1, 14, UiKit.INK_SOFT)
		_info.draw_rect(Rect2(x, 56, w - 18, 10), Color("a9aec0"))
		_info.draw_rect(Rect2(x, 56, (w - 18) * clampf(stats[i][1], 0.05, 1.0), 10), Color("1e9fdc"))
