class_name Hud
extends CanvasLayer
## Боевой интерфейс: прицел, здоровье, патроны, счёт, лента убийств, радар, магазин, пауза.

const W := Color("f2f4fa")
const SOFT := Color(0.95, 0.96, 1.0, 0.62)
const SLOTS := [Weapons.Slot.PRIMARY, Weapons.Slot.PISTOL, Weapons.Slot.KNIFE, Weapons.Slot.GRENADE, Weapons.Slot.BOMB]

var game: Match
var paint: Control
var radar: Radar
var buy_menu: BuyMenu
var overlay: Control                     # пауза, настройки или итог матча

var _feed := []
var _radio := []
var _hint := ""
var _hint_t := 0.0
var _banner := {}
var _mark_t := 0.0
var _mark_head := false
var _mark_kill := false
var _hurts := []
var _pain := 0.0
var _shake := 0.0
var _gap := 6.0
var _white: ColorRect
var _hp_shown := 100.0


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	paint = Control.new()
	paint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paint.draw.connect(_paint)
	add_child(paint)
	radar = Radar.new()
	radar.game = game
	radar.map = game.map
	radar.position = Vector2(22, 22)
	radar.size = Vector2(218, 218)
	radar.clip_contents = true
	radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(radar)
	_white = ColorRect.new()
	_white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_white.color = Color(1, 1, 1, 0)
	add_child(_white)
	buy_menu = BuyMenu.new()
	buy_menu.game = game
	buy_menu.hide()
	add_child(buy_menu)
	_mouse()


func _mouse() -> void:
	var free := overlay != null or buy_menu.visible or game.player == null
	if OS.get_cmdline_user_args().has("--autotest"):
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and game and game.player and overlay == null and game.phase != Match.Phase.OVER and not OS.get_cmdline_user_args().has("--autotest"):
		open_pause()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause"):
		if buy_menu.visible:
			toggle_buy(false)
		elif overlay == null:
			open_pause()
		elif game.phase != Match.Phase.OVER:
			close_overlay()
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("buy") and overlay == null and game.player:
		if not buy_menu.visible and not game.can_buy(game.player):
			hint("Закупка закрыта" if game.player.alive else "Дождись следующего раунда")
			Sfx.ui("deny")
		else:
			toggle_buy(not buy_menu.visible)


func toggle_buy(on: bool) -> void:
	buy_menu.visible = on
	if on:
		buy_menu.refresh()
	_mouse()


# --- Пауза и конец матча ------------------------------------------------------

func _open(c: Control) -> void:
	if overlay:
		overlay.queue_free()
	overlay = c
	add_child(c)
	_mouse()


func close_overlay() -> void:
	if overlay:
		overlay.queue_free()
		overlay = null
	get_tree().paused = false
	_mouse()


func _shade() -> Control:
	var root := ColorRect.new()
	root.color = Color(0.05, 0.06, 0.1, 0.55)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UiKit.theme()
	return root


func open_pause() -> void:
	toggle_buy(false)
	get_tree().paused = true
	var root := _shade()
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	var w := UiKit.window("Пауза")
	w[0].custom_minimum_size.x = 360
	c.add_child(w[0])
	w[1].add_child(UiKit.button("Продолжить", close_overlay, 20))
	w[1].add_child(UiKit.button("Настройки", func():
		var s := SettingsPanel.new()
		c.hide()
		root.add_child(s)
		s.closed.connect(func():
			s.queue_free()
			c.show())))
	w[1].add_child(UiKit.button("Начать заново", func():
		get_tree().paused = false
		game.restart_requested.emit()))
	w[1].add_child(UiKit.button("Выйти в меню", func():
		get_tree().paused = false
		game.exit_requested.emit()))
	w[1].add_child(UiKit.label("WASD — движение, Shift — тихий шаг, Ctrl — присесть\nЛКМ — огонь, ПКМ — оптика или короткий бросок\nR — перезарядка, E — взять, заложить, обезвредить\nB — магазин, G — выбросить, Tab — счёт, 1–5 — оружие", 14, UiKit.INK_SOFT))
	_open(root)


func match_over(winner: int) -> void:
	toggle_buy(false)
	var mine: int = game.player.team if game.player else winner
	var won := winner == mine
	var root := _shade()
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	var w := UiKit.window("Итог", "Green" if won else "Red")
	w[0].custom_minimum_size.x = 760
	c.add_child(w[0])
	var v: VBoxContainer = w[1]
	var head := HBoxContainer.new()
	var l := UiKit.label("Победа" if won else "Поражение", 46, UiKit.INK, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	var sc := UiKit.label("%d : %d" % [game.score[mine], game.score[1 - mine]], 46)
	sc.add_theme_font_override("font", UiKit.num())
	head.add_child(sc)
	v.add_child(head)
	var board := Control.new()
	board.custom_minimum_size = Vector2(716, 372)
	board.draw.connect(func(): _board(board, Vector2.ZERO, 716.0, true))
	v.add_child(board)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.alignment = BoxContainer.ALIGNMENT_END
	h.add_child(UiKit.button("В меню", func(): game.exit_requested.emit()))
	h.add_child(UiKit.button("Ещё матч", func(): game.restart_requested.emit(), 20))
	v.add_child(h)
	var t := create_tween()
	t.tween_interval(1.6)
	t.tween_callback(func(): _open(root))


# --- События из матча ------------------------------------------------------------

func new_round() -> void:
	_banner = {}
	_radio.clear()
	_hurts.clear()
	_pain = 0.0
	_white.color.a = 0.0
	_feed.clear()


func hint(text: String) -> void:
	_hint = text
	_hint_t = 3.2


func radio_line(a: Actor, text: String) -> void:
	_radio.append({name = a.display_name, team = a.team, text = text, t = 5.0})
	if _radio.size() > 4:
		_radio.pop_front()


func round_result(winner: int, reason: String) -> void:
	var title: String = "Победа: " + Game.TEAM_NAME[winner]
	if game.player:
		title = "Раунд за нами" if winner == game.player.team else "Раунд проигран"
	_banner = {title = title, sub = reason, team = winner, t = 0.0}


func kill(by: Actor, v: Actor, weapon: String, head: bool, helper: Actor) -> void:
	_feed.append({by = by, by_name = by.display_name if by else "", by_team = by.team if by else 0, v_name = v.display_name, v_team = v.team, weapon = weapon, head = head, helper = helper.display_name if helper else "", mine = (by and by.is_player) or v.is_player, t = 7.0})
	if _feed.size() > 6:
		_feed.pop_front()


func hitmark(head: bool, killed: bool) -> void:
	_mark_t = 0.28 if killed else 0.16
	_mark_head = head
	_mark_kill = killed


func hurt(amount: float, from: Vector3) -> void:
	_pain = minf(1.0, _pain + amount / 45.0)
	if from != Vector3.INF:
		_hurts.append({from = from, t = 1.0})


func shake(k: float) -> void:
	_shake = maxf(_shake, k)


func shake_roll() -> float:
	return sin(Time.get_ticks_msec() * 0.045) * _shake * 0.035


# --- Отрисовка ---------------------------------------------------------------------

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	for f in _feed:
		f.t -= delta
	_feed = _feed.filter(func(f): return f.t > 0.0)
	for f in _radio:
		f.t -= delta
	_radio = _radio.filter(func(f): return f.t > 0.0)
	for h in _hurts:
		h.t -= delta * 1.1
	_hurts = _hurts.filter(func(h): return h.t > 0.0)
	_hint_t -= delta
	_mark_t -= delta
	_pain = move_toward(_pain, 0.0, delta * 1.3)
	_shake = move_toward(_shake, 0.0, delta * 1.4)
	if not _banner.is_empty():
		_banner.t += delta
	var p := game.player
	if p:
		var left := p.blind_until - game.now
		_white.color.a = clampf(left / minf(1.4, p.blind_total), 0.0, 1.0) if p.alive else 0.0
		_hp_shown = lerpf(_hp_shown, p.hp, 1.0 - exp(-10.0 * delta))
		if buy_menu.visible and not game.can_buy(p):
			toggle_buy(false)
	radar.visible = p == null or p.zoom == 0
	paint.queue_redraw()


func _text(pos: Vector2, s: String, size: int, c: Color, align := 0, heavy := false, number := false) -> float:
	var f: Font = UiKit.num() if number else (UiKit.bold() if heavy else UiKit.font())
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := pos.x - (w if align == 1 else (w / 2 if align == 2 else 0.0))
	paint.draw_string(f, Vector2(x + 1, pos.y + 1.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.5 * c.a))
	paint.draw_string(f, Vector2(x, pos.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)
	return w


func _plate(r: Rect2, c := UiKit.DARK, cut := 12.0) -> void:
	var a := r.position
	var b := r.end
	paint.draw_colored_polygon(PackedVector2Array([a, Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut), b, Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut)]), c)


func _bar(r: Rect2, k: float, c: Color) -> void:
	paint.draw_rect(r, Color(1, 1, 1, 0.14))
	paint.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0, 1), r.size.y)), c)


func _paint() -> void:
	var s := paint.size
	var p := game.player
	var cam := paint.get_viewport().get_camera_3d()
	if p and p.alive:
		_screen_effects(s, p)
		_names(p, cam)
		if p.zoom > 0:
			_scope(s)
		_crosshair(s / 2, p)
		_status(s, p)
		_prompt(s, p)
	elif game.spectator.active:
		_spectate(s)
	_top(s)
	_feed_draw(s)
	_radio_draw(s)
	if radar.visible:
		var who: Actor = p if p and p.alive else game.spectator.target
		paint.draw_rect(Rect2(radar.position - Vector2(2, 2), radar.size + Vector2(4, 4)), Color(0.95, 0.96, 1, 0.35), false, 2.0)
		if who:
			_text(Vector2(22, 264), game.map.place_name(who.global_position), 17, W, 0, true)
	if _hint_t > 0.0:
		_text(Vector2(s.x / 2, s.y * 0.27), _hint, 22, Color(W, clampf(_hint_t * 2.0, 0, 1)), 2, true)
	if not _banner.is_empty():
		_banner_draw(s)
	if Input.is_action_pressed("score") and overlay == null:
		_plate(Rect2(s.x / 2 - 400, s.y / 2 - 225, 800, 450), Color(0.07, 0.085, 0.12, 0.9), 18)
		_text(Vector2(s.x / 2 - 376, s.y / 2 - 190), "%s, %s" % [Game.MAPS[Game.setup.map].name, Game.diff().name.to_lower()], 18, SOFT)
		_board(paint, Vector2(s.x / 2 - 376, s.y / 2 - 168), 752.0, false)


func _top(s: Vector2) -> void:
	var c := s.x / 2
	_plate(Rect2(c - 62, 14, 124, 52), Color(0.07, 0.085, 0.12, 0.85))
	var planted := game.bomb.state == Bomb.State.PLANTED
	if planted:
		var k := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.012)
		paint.draw_circle(Vector2(c, 40), 15, Color(UiKit.RED, k))
		_text(Vector2(c, 47), game.bomb.site, 20, W, 2, false, true)
	else:
		var t := ceili(maxf(0.0, game.time_left))
		var urgent := game.phase == Match.Phase.LIVE and t <= 10
		_text(Vector2(c, 50), "%d:%02d" % [t / 60, t % 60], 28, UiKit.RED.lightened(0.2) if urgent else W, 2, false, true)
	var left := Game.CT
	if game.player:
		left = game.player.team
	for i in 2:
		var team: int = left if i == 0 else 1 - left
		var dir := -1 if i == 0 else 1
		var x := c + dir * 98
		var col: Color = Game.TEAM_COLOR[team]
		_plate(Rect2(x - 32, 14, 64, 52), Color(col, 0.92))
		_text(Vector2(x, 51), str(game.score[team]), 30, Color("161a24"), 2, false, true)
		var n := 0
		for a in game.actors:
			if a.team != team:
				continue
			var r := Rect2(x + dir * (52 + n * 34) - 14, 18, 28, 34)
			paint.draw_rect(r, Color(col, 0.85) if a.alive else Color(0.1, 0.12, 0.16, 0.6))
			if a.alive:
				paint.draw_circle(r.position + Vector2(14, 12), 6, Color("161a24"))
				paint.draw_rect(Rect2(r.position + Vector2(5, 20), Vector2(18, 10)), Color("161a24"))
				var show_hp: bool = game.player == null or a.team == game.player.team
				if show_hp:
					_bar(Rect2(r.position.x, r.end.y + 3, 28, 4), a.hp / 100.0, W)
			else:
				paint.draw_line(r.position + Vector2(8, 11), r.end - Vector2(8, 11), Color(1, 1, 1, 0.35), 2.0)
				paint.draw_line(Vector2(r.end.x - 8, r.position.y + 11), Vector2(r.position.x + 8, r.end.y - 11), Color(1, 1, 1, 0.35), 2.0)
			n += 1
	if game.phase == Match.Phase.FREEZE:
		_text(Vector2(c, s.y * 0.19), "Раунд %d" % game.round_no, 34, W, 2, true)
		if game.player:
			_text(Vector2(c, s.y * 0.19 + 32), "Ты за команду «%s». B — магазин" % Game.TEAM_NAME[game.player.team], 19, Game.TEAM_COLOR[game.player.team].lightened(0.35), 2)


func _status(s: Vector2, p: Player) -> void:
	# Здоровье и броня
	_plate(Rect2(22, s.y - 92, 336, 70))
	var low := p.hp <= 25.0
	_text(Vector2(42, s.y - 46), str(ceili(p.hp)), 38, UiKit.RED.lightened(0.15) if low else W, 0, false, true)
	_text(Vector2(134, s.y - 63), "Здоровье", 14, SOFT)
	_bar(Rect2(134, s.y - 55, 96, 9), _hp_shown / 100.0, UiKit.RED if low else Color("6fe39a"))
	_text(Vector2(250, s.y - 63), "Броня и шлем" if p.helmet else "Броня", 14, SOFT)
	_bar(Rect2(250, s.y - 55, 88, 9), p.armor / 100.0, Color("6fb9f2"))
	if p.kit:
		_text(Vector2(250, s.y - 32), "Набор сапёра", 14, Color("6fe39a"))
	if game.mode == Game.MODE_BOMB:
		var mw := _text(Vector2(24, s.y - 104), "$ %d" % p.money, 26, Color("b7f28f"), 0, false, true)
		if game.can_buy(p):
			_text(Vector2(44 + mw, s.y - 106), "B — магазин", 16, SOFT)
	# Оружие
	var x := s.x - 22
	_plate(Rect2(x - 320, s.y - 92, 320, 70))
	var it := p.item()
	var d := p.def()
	_text(Vector2(x - 300, s.y - 36), d.name, 17, W, 0, true)
	if it and d.mag > 0:
		var empty: bool = it.ammo <= d.mag * 0.25
		_text(Vector2(x - 92, s.y - 44), str(it.ammo), 38, UiKit.RED.lightened(0.15) if empty else W, 1, false, true)
		_text(Vector2(x - 80, s.y - 44), "/ %d" % it.reserve, 22, SOFT, 0, false, true)
		if p.reload_left > 0.0:
			_text(Vector2(x - 300, s.y - 62), "Перезарядка", 14, Color("ffd773"))
			_bar(Rect2(x - 300, s.y - 30, 280, 4), 1.0 - p.reload_left / d.reload, Color("ffd773"))
	elif p.slot == Weapons.Slot.GRENADE:
		_text(Vector2(x - 20, s.y - 44), "× %d" % p.nades[p.nade_id], 30, W, 1, false, true)
	# Инвентарь
	var y := s.y - 112
	for k in range(SLOTS.size() - 1, -1, -1):
		var slot: int = SLOTS[k]
		var nm := ""
		match slot:
			Weapons.Slot.GRENADE:
				var parts := []
				for n in Weapons.NADES:
					if p.nades[n] > 0:
						parts.append(Weapons.DB[n].name + (" ×2" if p.nades[n] > 1 else ""))
				nm = ", ".join(parts)
			Weapons.Slot.BOMB:
				nm = "Бомба" if p.has_bomb else ""
			_:
				nm = p.items[slot].def.name if p.items.has(slot) else ""
		if nm == "":
			continue
		var on: bool = p.slot == slot
		_text(Vector2(x - 24, y), nm, 16, W if on else SOFT, 1, on)
		_text(Vector2(x, y), str(k + 1), 16, Color("ffd773") if on else SOFT, 1, false, true)
		y -= 24


func _prompt(s: Vector2, p: Player) -> void:
	var c := Vector2(s.x / 2, s.y * 0.66)
	if p.use_kind != "":
		var k := 1.0 - p.use_left / p.use_total
		_plate(Rect2(c.x - 170, c.y - 30, 340, 58))
		_text(Vector2(c.x, c.y - 6), ("Устанавливаю бомбу" if p.use_kind == "plant" else "Обезвреживаю") + "  %.1f" % p.use_left, 18, W, 2, true)
		_bar(Rect2(c.x - 150, c.y + 8, 300, 8), k, Color("ffd773"))
		return
	var msg := ""
	if game.phase == Match.Phase.LIVE and game.mode == Game.MODE_BOMB:
		if p.has_bomb and game.map.site_at(p.global_position) != "":
			msg = "Удерживай E, чтобы установить бомбу"
		elif p.team == Game.CT and game.bomb.can_defuse(p):
			msg = "Удерживай E, чтобы обезвредить"
	if msg == "":
		var g := p.ground_item()
		if g:
			msg = "E — взять " + g.item.def.name
	if msg != "":
		_text(c, msg, 19, W, 2, true)


func _screen_effects(s: Vector2, p: Player) -> void:
	if _pain > 0.0 or p.hp < 25.0:
		var a := maxf(_pain * 0.55, 0.14 if p.hp < 25.0 else 0.0)
		var red := Color(0.85, 0.08, 0.12, a)
		var none := Color(0.85, 0.08, 0.12, 0.0)
		var w := 170.0
		paint.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, s.y), Vector2(0, s.y)]), PackedColorArray([red, none, none, red]))
		paint.draw_polygon(PackedVector2Array([Vector2(s.x - w, 0), Vector2(s.x, 0), s, Vector2(s.x - w, s.y)]), PackedColorArray([none, red, red, none]))
	for h in _hurts:
		var to: Vector3 = h.from - p.global_position
		var ang := atan2(-to.x, -to.z) - p.yaw
		var d := Vector2(0, -1).rotated(-ang)
		var base := s / 2 + d * 130.0
		var n := d.orthogonal()
		paint.draw_colored_polygon(PackedVector2Array([base + d * 26, base + n * 26, base + d * 8, base - n * 26]), Color(1, 0.22, 0.25, h.t * 0.85))
	for sm in game.smokes:
		if sm.from < game.now and p.eye_pos().distance_to(sm.pos) < Grenade.SMOKE_RADIUS * 0.8:
			paint.draw_rect(Rect2(Vector2.ZERO, s), Color(0.76, 0.79, 0.84, 0.82))


func _names(p: Player, cam: Camera3D) -> void:
	if cam == null or p.zoom > 0:
		return
	for a in game.actors:
		if a == p or not a.alive or a.team != p.team:
			continue
		var top := a.global_position + Vector3(0, 2.15 if not a.crouched else 1.6, 0)
		if cam.is_position_behind(top):
			continue
		var d := cam.global_position.distance_to(top)
		var sp := cam.unproject_position(top)
		if not paint.get_rect().grow(60.0).has_point(sp):
			continue  # сбоку от камеры координаты улетают в бесконечность
		var fade := clampf(1.0 - (d - 28.0) / 30.0, 0.25, 0.9)
		var col: Color = Color(Game.TEAM_COLOR[a.team].lightened(0.3), fade)
		paint.draw_colored_polygon(PackedVector2Array([sp, sp + Vector2(-5, -8), sp + Vector2(5, -8)]), col)
		if d < 26.0:
			_text(sp + Vector2(0, -13), a.display_name, 15, col, 2, true)


func _scope(s: Vector2) -> void:
	var c := s / 2
	var r := s.y * 0.44
	var wide := s.length()
	paint.draw_arc(c, r + wide / 2, 0, TAU, 128, Color.BLACK, wide)
	paint.draw_arc(c, r, 0, TAU, 128, Color(0, 0, 0, 0.8), 6.0, true)
	paint.draw_line(Vector2(c.x - r, c.y), Vector2(c.x + r, c.y), Color(0, 0, 0, 0.9), 1.5)
	paint.draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y + r), Color(0, 0, 0, 0.9), 1.5)
	for k in [-1, 1]:
		paint.draw_line(Vector2(c.x + k * r, c.y), Vector2(c.x + k * r * 0.35, c.y), Color.BLACK, 5.0)
	paint.draw_line(Vector2(c.x, c.y + r), Vector2(c.x, c.y + r * 0.35), Color.BLACK, 5.0)


func _crosshair(c: Vector2, p: Player) -> void:
	var col: Color = Game.CROSS_COLORS[Game.opts.cross]
	if p.zoom == 0 and p.def().get("zoom", []).is_empty():
		var px := tan(deg_to_rad(p.spread())) / tan(deg_to_rad(Game.opts.fov / 2.0)) * c.y
		_gap = lerpf(_gap, clampf(px, 3.0, 90.0), 0.35)
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var a := c + d * _gap
			paint.draw_line(a - d, a + d * 10.0, Color(0, 0, 0, 0.55), 4.0)
			paint.draw_line(a, a + d * 9.0, col, 2.0)
		paint.draw_rect(Rect2(c - Vector2.ONE, Vector2(2, 2)), col)
	if _mark_t > 0.0:
		var mc := UiKit.RED if _mark_kill else (Color("ffd773") if _mark_head else Color.WHITE)
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			paint.draw_line(c + d * 7, c + d * (15 if _mark_kill else 12), Color(mc, clampf(_mark_t * 9.0, 0, 1)), 2.5)


func _feed_draw(s: Vector2) -> void:
	var y := 24.0
	for f in _feed:
		var wn: String = {fall = "падение", bomb = "взрыв"}.get(f.weapon, "")
		if wn == "":
			wn = Weapons.DB[f.weapon].name
		if f.head:
			wn += ", в голову"
		var killer: String = f.by_name + (" + " + f.helper if f.helper != "" else "")
		var fb := UiKit.bold()
		var w1 := fb.get_string_size(killer, 0, -1, 16).x
		var w2 := UiKit.font().get_string_size(wn, 0, -1, 14).x
		var w3 := fb.get_string_size(f.v_name, 0, -1, 16).x
		var w := w1 + w2 + w3 + 56
		var a := clampf(f.t, 0.0, 1.0)
		var r := Rect2(s.x - 22 - w, y, w, 30)
		_plate(r, Color(0.07, 0.085, 0.12, 0.78 * a), 7)
		if f.mine:
			paint.draw_rect(Rect2(r.position, Vector2(3, 23)), Color(1, 0.85, 0.45, a))
		_text(r.position + Vector2(14, 21), killer, 16, Color(Game.TEAM_COLOR[f.by_team].lightened(0.2), a), 0, true)
		_text(r.position + Vector2(28 + w1, 20), wn, 14, Color(SOFT, 0.75 * a))
		_text(r.position + Vector2(42 + w1 + w2, 21), f.v_name, 16, Color(Game.TEAM_COLOR[f.v_team].lightened(0.2), a), 0, true)
		y += 35


func _radio_draw(s: Vector2) -> void:
	var y := s.y * 0.62
	for f in _radio:
		var a := clampf(f.t, 0.0, 1.0)
		var w := _text(Vector2(24, y), f.name + ":", 17, Color(Game.TEAM_COLOR[f.team].lightened(0.2), a), 0, true)
		_text(Vector2(32 + w, y), f.text, 17, Color(W, a))
		y += 25


func _banner_draw(s: Vector2) -> void:
	var k: float = 1.0 - pow(1.0 - clampf(_banner.t / 0.3, 0.0, 1.0), 3.0)
	var w := 560.0 * k
	var col: Color = Game.TEAM_COLOR[_banner.team]
	var r := Rect2(s.x / 2 - w / 2, 96, w, 92)
	_plate(r, Color(col, 0.94), 16)
	if k > 0.8:
		_text(Vector2(s.x / 2, 140), _banner.title, 34, Color("161a24"), 2, true)
		_text(Vector2(s.x / 2, 170), _banner.sub, 19, Color("161a24"), 2)


func _spectate(s: Vector2) -> void:
	var t := game.spectator.target
	if game.mode == Game.MODE_TDM and game.player:
		_text(Vector2(s.x / 2, s.y * 0.72), "Возрождение через %d" % ceili(game.respawn_in(game.player)), 24, W, 2, true)
	if t == null:
		return
	_plate(Rect2(s.x / 2 - 190, s.y - 96, 380, 68))
	_text(Vector2(s.x / 2, s.y - 64), t.display_name, 23, Game.TEAM_COLOR[t.team].lightened(0.25), 2, true)
	_text(Vector2(s.x / 2, s.y - 41), "%s, здоровье %d" % [t.def().name, ceili(t.hp)], 15, SOFT, 2)
	if game.player:
		_text(Vector2(s.x / 2, s.y - 108), "ЛКМ и ПКМ — сменить бойца", 15, SOFT, 2)


## Таблица счёта. light — на светлой панели конца матча.
func _board(c: Control, o: Vector2, w: float, light: bool) -> void:
	var fg := UiKit.INK if light else W
	var soft := UiKit.INK_SOFT if light else SOFT
	var f := UiKit.font()
	var fb := UiKit.bold()
	var cols := [["Убийства", 0.52], ["Помощь", 0.65], ["Смерти", 0.78], ["Деньги", 0.93]]
	var y := o.y
	var first: int = game.player.team if game.player else 1
	for team in [first, 1 - first]:
		c.draw_rect(Rect2(o.x, y, w, 32), Color(Game.TEAM_COLOR[team], 0.95))
		c.draw_string(fb, Vector2(o.x + 12, y + 22), "%s   %d" % [Game.TEAM_NAME[team], game.score[team]], 0, -1, 18, Color("161a24"))
		for k in cols:
			c.draw_string(f, Vector2(o.x + w * k[1] - 50, y + 21), k[0], HORIZONTAL_ALIGNMENT_CENTER, 100, 14, Color("161a24"))
		y += 34
		var list := game.team_of(team)
		list.sort_custom(func(a, b): return a.kills * 3 + a.assists - a.deaths > b.kills * 3 + b.assists - b.deaths)
		for a in list:
			if a.is_player:
				c.draw_rect(Rect2(o.x, y, w, 28), Color(Game.TEAM_COLOR[team], 0.22))
			var dim := 1.0 if a.alive or light else 0.5
			c.draw_string(fb if a.is_player else f, Vector2(o.x + 12, y + 20), a.display_name, 0, -1, 17, Color(fg, dim))
			if not light and a.alive == false:
				c.draw_string(f, Vector2(o.x + 200, y + 20), "убит", 0, -1, 14, Color(soft, 0.6))
			var mine: bool = game.player == null or a.team == game.player.team
			var vals := [str(a.kills), str(a.assists), str(a.deaths), ("$%d" % a.money) if mine and game.mode == Game.MODE_BOMB else ""]
			for k in 4:
				c.draw_string(UiKit.num(), Vector2(o.x + w * cols[k][1] - 50, y + 20), vals[k], HORIZONTAL_ALIGNMENT_CENTER, 100, 17, Color(fg, dim))
			y += 29
		y += 14
