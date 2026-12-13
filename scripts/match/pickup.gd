class_name Pickup
extends Node3D
## Оружие на земле. Подбирается касанием при пустом слоте или клавишей E.

var game: Match
var item: Weapons.Item
var age := 0.0
var _vel := Vector3.ZERO
var _ground := false


func _ready() -> void:
	var m := Weapons.make_model(item.id)
	m.rotation_degrees.z = 90
	add_child(m)


func toss(v: Vector3) -> void:
	_vel = v


func _physics_process(delta: float) -> void:
	age += delta
	if _ground:
		return
	_vel.y -= 15.0 * delta
	var step := _vel * delta
	var hit := game.ray_world(global_position, global_position + step + step.normalized() * 0.1)
	if hit.is_empty():
		global_position += step
		rotation.y += 4.0 * delta
	elif hit.normal.y > 0.6:
		global_position = hit.position + Vector3(0, 0.09, 0)
		_ground = true
	else:
		_vel = Vector3(0, minf(_vel.y, 0.0), 0)
