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


func on_round_start() -> void:
	_prev_pos = global_position
	camera.current = true
	view.setup_arms(team)
	view.equip(cur_id())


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
	if e.is_action_pressed("reload"):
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
		equip(Weapons.Slot.BOMB)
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
	var order := [Weapons.Slot.PRIMARY, Weapons.Slot.PISTOL, Weapons.Slot.KNIFE, Weapons.Slot.GRENADE, Weapons.Slot.BOMB]
	var i := order.find(slot)
	for k in 5:
		i = posmod(i + step, 5)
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


func _swap_from_ground() -> void:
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


func _process(delta: float) -> void:
	if game == null or not alive:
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


func muzzle() -> Vector3:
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
