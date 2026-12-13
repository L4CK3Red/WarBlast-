class_name Player
extends Actor
## Управление игрока и камера от первого лица.

var camera: Camera3D
var view: ViewModel
var blind_total := 1.0
var deny := ""
var _fov := 80.0
var _prev_pos := Vector3.ZERO
var _prev_eye := EYE
var _bob := 0.0
var _land := 0.0
var _toggle_crouch := false


func _ready() -> void:
	super._ready()
	camera = Camera3D.new()
	camera.top_level = true
	camera.near = 0.04
	camera.far = 900.0
	add_child(camera)
	view = ViewModel.new()
	view.actor = self
	camera.add_child(view)
	# Свой щит ведём за камерой, чтобы он не дрожал, и делаем почти прозрачным.
	panel.top_level = true
	panel.set_clarity(0.22)


func on_round_start() -> void:
	_prev_pos = global_position
	camera.current = true
	view.setup_arms(team)
	view.equip(cur_id())


func _make_torch() -> void:
	torch = DayLight.beam(40.0, 32.0, 7.0, true)
	torch.spot_angle_attenuation = 2.2  # мягкий край
	torch.light_cull_mask = ~DayLight.OWN & 0xFFFFF
	torch.shadow_caster_mask = ~DayLight.OWN & 0xFFFFF
	torch.position = Vector3(0.1, -0.08, 0.0)
	torch.hide()
	camera.add_child(torch)
	if game.map.lit > 0.9:
		game.hud.hint.call_deferred("Темно. F — фонарик, но с ним тебя видно издалека")


func controls_active() -> bool:
	return alive and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _unhandled_input(e: InputEvent) -> void:
	if not controls_active() or game.phase == Match.Phase.OVER:
		return
	if e is InputEventMouseMotion:
		var k: float = 0.0022 * Game.opts.sens
		if zoom > 0:
			k *= def().zoom[zoom - 1] / float(Game.opts.fov)
		yaw = wrapf(yaw - e.relative.x * k, -PI, PI)
		pitch = clampf(pitch - e.relative.y * k, -1.54, 1.54)
		view.look(e.relative)
		return
	if tank:
		if e.is_action_pressed("use"):
			tank.leave()
		return
	if e.is_action_pressed("skill") and role >= 0:
		if not use_skill() and not game.frozen():
			Sfx.ui("deny")
			game.hud.hint("%s: ещё %d с" % [Weapons.ROLES[role].skill, ceili(skill_at - game.now)])
	elif e.is_action_pressed("torch") and torch and not e.ctrl_pressed:
		torch.visible = not torch.visible
		Sfx.ui("zoom")
	elif e.is_action_pressed("reload"):
		start_reload()
	elif e.is_action_pressed("slot1"):
		equip(Weapons.Slot.PRIMARY)
	elif e.is_action_pressed("slot2"):
		equip(Weapons.Slot.PISTOL)
	elif e.is_action_pressed("slot3"):
		equip(Weapons.Slot.KNIFE)
	elif e.is_action_pressed("slot4"):
		equip(Weapons.Slot.GRENADE)
	elif e.is_action_pressed("slot5"):
		equip(Weapons.Slot.HEAVY if items.has(Weapons.Slot.HEAVY) else Weapons.Slot.BOMB)
	elif e.is_action_pressed("quickswap"):
		if not equip(last_slot):
			equip_best()
	elif e.is_action_pressed("next_weapon"):
		_cycle(1)
	elif e.is_action_pressed("prev_weapon"):
		_cycle(-1)
	elif e.is_action_pressed("drop"):
		_drop()
	elif e.is_action_pressed("use"):
		_swap_from_ground()
	elif e.is_action_pressed("aim"):
		_secondary()


func _cycle(step: int) -> void:
	var order := [Weapons.Slot.PRIMARY, Weapons.Slot.PISTOL, Weapons.Slot.KNIFE, Weapons.Slot.GRENADE, Weapons.Slot.BOMB, Weapons.Slot.HEAVY]
	var i := order.find(slot)
	for k in order.size():
		i = posmod(i + step, order.size())
		if order[i] != slot and equip(order[i]):
			return


func _secondary() -> void:
	if slot == Weapons.Slot.GRENADE:
		throw_grenade(0.45)
		return
	var z: Array = def().get("zoom", [])
	if z.is_empty() or reload_left > 0.0 or _cooldown > 0.5:
		return
	zoom = (zoom + 1) % (z.size() + 1)
	Sfx.ui("zoom")


func _drop() -> void:
	if use_kind != "":
		return
	if slot == Weapons.Slot.BOMB:
		game.bomb.drop(self)
		equip_best()
	elif slot in [Weapons.Slot.PRIMARY, Weapons.Slot.PISTOL] and items.has(slot) and game.mode == Game.MODE_BOMB:
		var it: Weapons.Item = items[slot]
		items.erase(slot)
		game.drop_item(self, it, true)
		slot = Weapons.Slot.KNIFE
		equip_best()
		if slot == Weapons.Slot.KNIFE:
			equip(Weapons.Slot.KNIFE, true)


## Ближайшее оружие под ногами — для подсказки и клавиши E.
func ground_item() -> Pickup:
	var best: Pickup = null
	var bd := 2.2
	for p in game.pickups:
		var d := p.global_position.distance_to(global_position)
		if d < bd and p.age > 0.5:
			bd = d
			best = p
	return best


## Свой танк рядом, в который можно сесть. Бот уступит место.
func near_tank() -> Tank:
	for t in game.tanks:
		if t.open_for(self):
			return t
	return null


func _swap_from_ground() -> void:
	var t := near_tank()
	if t:
		t.enter(self)
		return
	if game.bomb.can_defuse(self) and team == Game.CT or (has_bomb and game.map.site_at(global_position) != ""):
		return
	var p := ground_item()
	if p == null:
		return
	game.remove_pickup(p)
	var old := give(p.item)
	if old:
		game.drop_item(self, old)
	Sfx.ui("pickup")


func tick(delta: float) -> void:
	_prev_pos = global_position
	_prev_eye = eye
	if tank:
		_drive()
		return
	if controls_active():
		var v := Input.get_vector("left", "right", "forward", "back")
		wish = (Basis(Vector3.UP, yaw) * Vector3(v.x, 0, v.y))
		want_fire = Input.is_action_pressed("fire")
		want_jump = Input.is_action_pressed("jump")
		want_crouch = Input.is_action_pressed("crouch")
		want_walk = Input.is_action_pressed("walk")
		want_use = Input.is_action_pressed("use")
	else:
		wish = Vector3.ZERO
		want_fire = false
		want_jump = false
		want_use = false
	var fell := velocity.y
	var air := not is_on_floor()
	super.tick(delta)
	if air and is_on_floor() and fell < -4.0:
		_land = clampf(-fell * 0.012, 0.0, 0.16)


func _drive() -> void:
	var on := controls_active() and not game.frozen()
	tank.throttle = Input.get_axis("back", "forward") if on else 0.0
	tank.steer = Input.get_axis("right", "left") if on else 0.0
	tank.want_shell = on and Input.is_action_pressed("fire")
	tank.want_mg = on and Input.is_action_pressed("aim")
	# Пушка наводится туда, куда смотрит середина экрана
	var from := camera.global_position
	var dir := -Basis.from_euler(Vector3(pitch, yaw, 0)).z
	var hit := game.ray_world(from, from + dir * 190.0, [tank.get_rid()])
	var dist := 190.0 if hit.is_empty() else from.distance_to(hit.position)
	for a in game.actors:
		if a.alive and a.team != team:
			var h := a.ray_hit(from, dir)
			if not h.is_empty():
				dist = minf(dist, h.dist)
	tank.aim = from + dir * maxf(dist, 14.0)


func on_tank() -> void:
	_prev_pos = global_position
	_land = 0.0
	if tank:
		game.hud.hint("WASD — ехать, ЛКМ — пушка, ПКМ — пулемёт, E — вылезти")


func _process(delta: float) -> void:
	if game == null or not alive:
		return
	if tank:
		view.visible = false
		var b := Basis.from_euler(Vector3(pitch, yaw, 0))
		var pivot := tank.smooth() * Vector3(0, 2.9, 0)
		var at := pivot + b * Vector3(0, 1.1, 8.0)
		var wall := game.ray_world(pivot, at, [tank.get_rid()])
		if not wall.is_empty():
			at = wall.position.lerp(pivot, 0.08)
		camera.global_position = at
		camera.global_basis = b * Basis(Vector3.BACK, game.hud.shake_roll())
		_fov = Game.opts.fov
		camera.fov = _fov
		return
	var f := Engine.get_physics_interpolation_fraction()
	var pos := _prev_pos.lerp(global_position, f)
	_land = lerpf(_land, 0.0, 1.0 - exp(-9.0 * delta))
	var sp := ground_speed()
	if is_on_floor() and sp > 0.5:
		_bob += delta * sp * 1.75
	var bob := sin(_bob * 2.0) * 0.018 * clampf(sp / RUN, 0.0, 1.0)
	camera.global_position = pos + Vector3(0, lerpf(_prev_eye, eye, f) - _land + bob, 0)
	camera.global_basis = view_basis() * Basis(Vector3.BACK, game.hud.shake_roll())
	var want: float = Game.opts.fov
	if zoom > 0:
		want = def().zoom[zoom - 1]
	_fov = lerpf(_fov, want, 1.0 - exp(-22.0 * delta))
	camera.fov = _fov
	view.visible = zoom == 0
	view.animate(delta, sp, _bob)
	panel.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, SHIELD_LOW + _shield_base(), 0))


func muzzle() -> Vector3:
	if tank:
		return tank.mg_pos()
	return view.muzzle_pos() if zoom == 0 else camera.global_position - camera.global_basis.y * 0.12


func on_shot() -> void:
	view.kick(def())


## Камера догоняет подъём плавно.
func on_step(rise: float) -> void:
	_prev_pos.y += rise
	_land += rise


func on_equip() -> void:
	if view:
		view.equip(cur_id())


func on_hurt(amount: float, by: Actor, from: Vector3) -> void:
	Sfx.ui("hurt")
	game.hud.hurt(amount, from if by else Vector3.INF)
	punch += Vector2(randf_range(-0.6, 0.6), minf(amount * 0.03, 1.2))


func on_died(_by: Actor) -> void:
	view.visible = false


func flashed(seconds: float) -> void:
	super.flashed(seconds)
	blind_total = maxf(blind_until - game.now, 0.1)
	if seconds > 0.8:
		Sfx.ui("ring", linear_to_db(clampf(seconds / 3.0, 0.1, 1.0)))
