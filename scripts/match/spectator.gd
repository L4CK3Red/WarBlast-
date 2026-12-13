class_name Spectator
extends Camera3D
## Камера после смерти: сначала показывает убийцу, потом следует за союзниками.

var game: Match
var target: Actor
var active := false
var _intro := 0.0
var _yaw := 0.0
var _pitch := -0.25
var _killer: Actor


func _ready() -> void:
	fov = 75


func begin(victim: Actor, killer: Actor) -> void:
	active = true
	_intro = 1.8
	_killer = killer
	target = null
	_yaw = victim.yaw
	global_position = victim.global_position + Vector3(0, 2.4, 0) + Vector3(sin(_yaw), 0, cos(_yaw)) * 1.2
	global_basis = Basis.from_euler(Vector3(-0.4, _yaw, 0))
	current = true


func stop() -> void:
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
	if l.is_empty():
		target = null
		return
	target = l[posmod(l.find(target) + step, l.size())]


func _unhandled_input(e: InputEvent) -> void:
	if not active:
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


func _physics_process(delta: float) -> void:
	if not active:
		return
	if _intro > 0.0:
		_intro -= delta
		if _killer and _killer.chest_pos().distance_to(global_position) > 1.0:
			var want := global_transform.looking_at(_killer.chest_pos()).basis
			global_basis = global_basis.orthonormalized().slerp(want, 1.0 - exp(-5.0 * delta))
		return
	if target == null or not target.alive:
		next()
		if target == null:
			return
		_yaw = target.yaw
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0))
	var pivot := target.global_position + Vector3(0, 1.75, 0)
	var want_pos := pivot + b * Vector3(0.5, 0.25, 3.0)
	var hit := game.ray_world(pivot, want_pos)
	if not hit.is_empty():
		want_pos = hit.position + (pivot - want_pos).normalized() * 0.25
	global_position = global_position.lerp(want_pos, 1.0 - exp(-16.0 * delta))
	global_basis = b
