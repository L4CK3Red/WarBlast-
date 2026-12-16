class_name Zombie
extends Bot
## Зомби: идёт к ближайшему живому бойцу по навигационной сетке и бьёт в ближнем бою.
## Оружия и тактики нет, поэтому почти всё, что есть у Bot, отключено. От Bot взяты путь, застревание и проверки «бот ли это».

## hp — здоровье в первой волне, speed — доля от бега бойца, dmg — урон за удар, rate — пауза между ударами,
## size — масштаб модели, weight — вес в выборе вида для волны (см. Match._pick_kind).
const KINDS := {
	walker = {name = "Зомби", hp = 95.0, speed = 0.68, dmg = 16.0, rate = 1.0, size = 1.0},
	runner = {name = "Бегун", hp = 60.0, speed = 1.0, dmg = 11.0, rate = 0.7, size = 0.95},
	brute = {name = "Громила", hp = 480.0, speed = 0.58, dmg = 36.0, rate = 1.35, size = 1.2},
}
const REACH := 1.75
const DAMAGE_MULT := [0.7, 1.0, 1.25, 1.5]   # по сложности

var kind := "walker"
var max_hp := 95.0
var _hit_t := 0.0
var _bite := 16.0
var _speed := 0.68


func _init() -> void:
	undead = true


## Встать из земли в точке pos. Вызывать после add_child.
func arise(pos: Vector3, k: String, wave: int) -> void:
	kind = k
	var d: Dictionary = KINDS[k]
	cfg = Game.diff()
	spawn(pos, pos + Vector3(0, 0, -1))
	equip(Weapons.Slot.KNIFE, true)
	max_hp = d.hp * (1.0 + 0.07 * (wave - 1))
	hp = max_hp
	_bite = d.dmg * DAMAGE_MULT[Game.setup.difficulty] * (1.0 + 0.02 * (wave - 1))
	_speed = minf(d.speed * (1.0 + 0.015 * (wave - 1)), 1.1)
	_hit_t = randf_range(0.2, 0.8)
	_repath = randf() * 0.5
	model.scale = Vector3.ONE * d.size
	protected_until = 0.0
	path = PackedVector3Array()
	var t := _nearest()
	if t:
		var to := t.global_position - pos
		yaw = atan2(-to.x, -to.z)


func max_speed() -> float:
	return RUN * _speed * slow


func plan_text() -> String:
	return KINDS[kind].name + (", идёт за " + target.display_name if target else "")


# --- Всё остальное у Bot отключено -------------------------------------------------

func _make_torch() -> void: pass
func on_round_start() -> void: pass
func on_hurt(_amount: float, _by: Actor, _from: Vector3) -> void: pass
func _consider_nade() -> void: pass
func _decide() -> void: pass
func _trigger(_delta: float) -> void: pass


func _nearest() -> Actor:
	var best: Actor = null
	var bd := INF
	for o in game.actors:
		if not o.alive or o.team == team or o.tank:
			continue
		var d := global_position.distance_to(o.global_position)
		if o == target:
			d *= 0.7  # не метаться между двумя жертвами
		if d < bd:
			bd = d
			best = o
	return best


func _perceive() -> void:
	target = _nearest()
	target_seen = target != null
	if target:
		last_pos = target.global_position
		last_time = game.now


func _aim(delta: float) -> void:
	pitch = 0.0
	var dir := wish
	if target and global_position.distance_to(target.global_position) < 4.0:
		dir = target.global_position - global_position
	dir.y = 0.0
	if dir.length() > 0.1:
		yaw = lerp_angle(yaw, atan2(-dir.x, -dir.z), minf(1.0, delta * 9.0))


func _steer(delta: float) -> void:
	wish = Vector3.ZERO
	want_jump = false
	want_crouch = false
	want_walk = false
	if game.frozen() or target == null:
		_stuck_t = 0.0
		return
	var to := target.global_position - global_position
	to.y = 0.0
	var move := to.normalized()
	# Вблизи и на виду идём напрямую, иначе по сетке: прямой путь упирается в стены
	var direct := to.length() < 2.5 or (to.length() < 9.0 and game.clear_line(eye_pos(), target.chest_pos()))
	if not direct and NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) != 0:
		_repath -= delta
		if _repath <= 0.0 or path.is_empty():
			goal = target.global_position
			_find_path()
			_repath = randf_range(0.45, 0.8)
		while path_i < path.size() - 1 and Vector2(path[path_i].x - global_position.x, path[path_i].z - global_position.z).length() < 0.6:
			path_i += 1
		if path_i < path.size():
			var step := path[path_i] - global_position
			step.y = 0.0
			if step.length() > 0.05:
				move = step.normalized()
	# Друг на друге не стоят
	for o in game.actors:
		if o != self and o.alive and o is Zombie:
			var away := global_position - o.global_position
			away.y = 0.0
			var d := away.length()
			if d < 0.9 and d > 0.01:
				move += away / d * (0.9 - d) * 1.4
	wish = move
	_check_stuck(delta, move)


func tick(delta: float) -> void:
	super.tick(delta)
	if not alive or game.frozen():
		return
	_hit_t -= delta
	if target == null or _hit_t > 0.0:
		return
	var from := chest_pos()
	var to := target.chest_pos() - from
	if to.length() > REACH or not game.clear_line(from, target.chest_pos()):
		return
	if absf(Vector2(to.x, to.z).angle_to(Vector2(-sin(yaw), -cos(yaw)))) > 0.9:
		return
	_hit_t = KINDS[kind].rate
	_claw(to)


func _claw(to: Vector3) -> void:
	var dir := to.normalized()
	if target.shield_faces(global_position):
		target.shield_struck(_bite * 1.5, target.chest_pos() - dir * Actor.SHIELD_R)
		return
	Sfx.at("knife_hit", target.chest_pos(), 0.0, 25.0)
	game.fx.blood(target.chest_pos(), -dir, false)
	target.hurt(_bite, self, "claw", "body", global_position)
	velocity += dir * 1.5  # короткий рывок вперёд
