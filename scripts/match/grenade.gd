class_name Grenade
extends Node3D
## Брошенная граната: баллистика с отскоками и срабатывание по таймеру.

const GRAV := 15.0
const SMOKE_RADIUS := 4.6
const SMOKE_LIFE := 16.0

var game: Match
var kind := "he"
var thrower: Actor
var vel := Vector3.ZERO
var fuse := 1.6
var _rest := false
var _age := 0.0


func _ready() -> void:
	var m := Weapons.make_model(kind)
	m.scale = Vector3.ONE * 1.1
	add_child(m)
	if kind == "smoke":
		fuse = 1.4
	elif kind in ["dome", "flare"]:
		fuse = 0.5


func _physics_process(delta: float) -> void:
	_age += delta
	if not _rest:
		vel.y -= GRAV * delta
		var step := vel * delta
		var hit := game.ray_world(global_position, global_position + step + step.normalized() * 0.09)
		if hit.is_empty():
			global_position += step
		else:
			var n: Vector3 = hit.normal if hit.normal != Vector3.ZERO else Vector3.UP
			global_position = hit.position + n * 0.09
			if vel.length() > 2.0:
				Sfx.at("bounce", global_position, -2.0, 20.0)
			vel = vel.bounce(n) * 0.46
			if n.y > 0.7 and vel.length() < 0.9:
				_rest = true
		rotation += Vector3(vel.length(), 0, vel.length() * 0.6) * delta
	fuse -= delta
	if fuse <= 0.0 and (kind in ["he", "flash"] or _rest or _age > 4.0):
		_pop()


func _pop() -> void:
	match kind:
		"he": game.explode(global_position, 7.0, 98.0, thrower, "he")
		"flash": game.flash(global_position, thrower)
		"smoke": game.add_smoke(global_position)
		"dome": game.add_dome(global_position, thrower)
		"flare": game.call_cruiser(global_position, thrower)
	queue_free()
