class_name Spectator
extends Camera3D
## Камера после смерти: сначала показывает, как падает тело, затем убийцу, потом следует за союзниками.

## В режиме наблюдателя (Ctrl+F) летает свободно, следует за любым бойцом или смотрит сверху.

enum View {FREE, FOLLOW, TOP}

var game: Match
var observe := false
var view := View.FREE
var marks := true                        # подписи, пути и цели ботов
var target: Actor
var active := false
var _intro := 0.0
var _yaw := 0.0
var _pitch := -0.25
var _killer: Actor
var _victim: Actor
var _speed := 12.0
var _dist := 3.0
var _top := Vector3.ZERO


func _ready() -> void:
	fov = 75


func begin(victim: Actor, killer: Actor) -> void:
	active = true
	_intro = 2.6
	_killer = killer
	_victim = victim
	target = null
	_yaw = victim.yaw
	var eye := victim.global_position + Vector3(0, 1.5, 0)
	var back := eye + Vector3(sin(_yaw) * 2.6, 0.9, cos(_yaw) * 2.6)
	var wall := game.ray_world(eye, back)
	global_position = back if wall.is_empty() else wall.position.lerp(eye, 0.15)
	global_basis = Basis.from_euler(Vector3(-0.4, _yaw, 0))
	current = true


func observe_begin(p: Player) -> void:
	observe = true
	active = true
	_intro = 0.0
	target = null
	view = View.FREE
	_yaw = p.yaw
	_pitch = -0.45
	var b := game.map.bounds
	var tall := maxf(b.size.y, b.size.x / get_viewport().get_visible_rect().size.aspect())
	_top = Vector3(b.get_center().x, tall / 2.0 / tan(deg_to_rad(fov / 2.0)) * 1.3, b.get_center().y)
	global_position = p.global_position + Vector3(sin(_yaw) * 4.0, 5.0, cos(_yaw) * 4.0)
	current = true


func stop() -> void:
	if observe:
		return
	active = false
	target = null
	if game.player:
		game.player.camera.current = true
	else:
		active = true
		current = true


func next(step := 1) -> void:
	var team: int = game.player.team if game.player else -1
	var l: Array = game.actors.filter(func(a): return a.alive and (team < 0 or a.team == team))
	l.sort_custom(func(a, b): return a.team * 10 + a.index < b.team * 10 + b.index)
	if l.is_empty():
		target = null
		return
	target = l[posmod(l.find(target) + step, l.size())]


func _unhandled_input(e: InputEvent) -> void:
	if not active:
		return
	if observe:
		_observe_input(e)
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= e.relative.x * 0.0025 * Game.opts.sens
		_pitch = clampf(_pitch - e.relative.y * 0.0025 * Game.opts.sens, -1.2, 0.4)
	elif e.is_action_pressed("fire"):
		_intro = 0.0
		next(1)
	elif e.is_action_pressed("aim"):
		_intro = 0.0
		next(-1)


func _observe_input(e: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if e is InputEventMouseMotion:
		_yaw -= e.relative.x * 0.0022 * Game.opts.sens
		_pitch = clampf(_pitch - e.relative.y * 0.0022 * Game.opts.sens, -1.5, 1.5)
	elif e.is_action_pressed("fire") or e.is_action_pressed("aim"):
		next(1 if e.is_action_pressed("fire") else -1)
		view = View.FOLLOW
	elif e.is_action_pressed("slot1"):
		view = View.FREE
	elif e.is_action_pressed("slot2"):
		view = View.FOLLOW
	elif e.is_action_pressed("slot3"):
		view = View.TOP
	elif e.is_action_pressed("quickswap"):
		marks = not marks
	elif e.is_action_pressed("next_weapon") or e.is_action_pressed("prev_weapon"):
		var k := 1.15 if e.is_action_pressed("next_weapon") else 1.0 / 1.15
		match view:
			View.FREE: _speed = clampf(_speed / k, 3.0, 45.0)
			View.FOLLOW: _dist = clampf(_dist * k, 1.5, 14.0)
			View.TOP: _top.y = clampf(_top.y * k, 18.0, 130.0)


func _process(delta: float) -> void:
	if not observe:
		return
	var v := Vector2.ZERO
	var lift := 0.0
	if game.hud.overlay == null:
		v = Input.get_vector("left", "right", "forward", "back")
		lift = Input.get_axis("crouch", "jump")
	var fast := 2.5 if Input.is_action_pressed("walk") else 1.0
	var b := game.map.bounds.grow(25.0)
	if view == View.FOLLOW and v != Vector2.ZERO:
		view = View.FREE
	match view:
		View.FREE:
			global_basis = Basis.from_euler(Vector3(_pitch, _yaw, 0))
			global_position += (global_basis * Vector3(v.x, 0, v.y) + Vector3(0, lift, 0)) * _speed * fast * delta
			global_position = global_position.clamp(Vector3(b.position.x, 0.4, b.position.y), Vector3(b.end.x, 90.0, b.end.y))
		View.FOLLOW:
			_follow(delta)
		View.TOP:
			_top += Vector3(v.x, 0, v.y) * _top.y * 0.6 * fast * delta
			_top = _top.clamp(Vector3(b.position.x, 18.0, b.position.y), Vector3(b.end.x, 130.0, b.end.y))
			global_position = global_position.lerp(_top, 1.0 - exp(-8.0 * delta))
			global_basis = global_basis.orthonormalized().slerp(Basis.from_euler(Vector3(-PI / 2.0, 0, 0)), 1.0 - exp(-8.0 * delta))


func _physics_process(delta: float) -> void:
	if not active or observe:
		return
	if _intro > 0.0:
		_intro -= delta
		if _intro > 1.2 and _victim.model.ragdoll:
			var body := _victim.model.ragdoll.center()
			if body.distance_to(global_position) > 0.6:
				var look := global_transform.looking_at(body).basis
				global_basis = global_basis.orthonormalized().slerp(look, 1.0 - exp(-7.0 * delta))
		elif _killer and _killer.chest_pos().distance_to(global_position) > 1.0:
			var want := global_transform.looking_at(_killer.chest_pos()).basis
			global_basis = global_basis.orthonormalized().slerp(want, 1.0 - exp(-5.0 * delta))
		return
	_follow(delta)


func _follow(delta: float) -> void:
	if target == null or not target.alive:
		next()
		if target == null:
			return
		_yaw = target.yaw
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0))
	var t := target.tank
	var pivot := target.global_position + Vector3(0, 1.75, 0)
	var want_pos := pivot + b * Vector3(0.5, 0.25, _dist if observe else 3.0)
	var skip: Array[RID] = []
	if t:
		skip = [t.get_rid()]
		pivot = t.smooth() * Vector3(0, 2.9, 0)
		want_pos = pivot + b * Vector3(0, 1.0, maxf(_dist + 5.0, 8.0))
	var hit := game.ray_world(pivot, want_pos, skip)
	if not hit.is_empty():
		want_pos = hit.position + (pivot - want_pos).normalized() * 0.25
	global_position = global_position.lerp(want_pos, 1.0 - exp(-16.0 * delta))
	global_basis = b
