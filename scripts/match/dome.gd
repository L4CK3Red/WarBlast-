class_name Dome
extends Node3D
## Купол щит-гранаты: держит заряды и взрывы в обе стороны, но сквозь него можно пройти
## и бросить гранату. Прочность снимают только враги.

const RADIUS := 3.4
const LIFE := 9.0
const HP := 520.0

var game: Match
var team := 0
var hp := HP
var left := LIFE
var _shell: EnergyShield


func _ready() -> void:
	var m := SphereMesh.new()
	m.radius = RADIUS
	m.height = RADIUS * 2.0
	m.radial_segments = 40
	m.rings = 20
	var side := game.side_of(team)
	_shell = EnergyShield.make(m, side, 0.0, 1.6)
	add_child(_shell)
	_shell.scale = Vector3.ONE * 0.05
	_shell.create_tween().tween_property(_shell, "scale", Vector3.ONE, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var l := OmniLight3D.new()
	l.light_color = Fx.BOLT_COLOR[side]
	l.light_energy = 0.8
	l.omni_range = RADIUS * 1.5
	l.position.y = 1.6
	add_child(l)
	Sfx.at("shield_up", global_position, 0.0, 45.0)


## Прочность и время убывают в общем такте матча. false — купола больше нет.
func tick(delta: float) -> bool:
	left -= delta
	_shell.set_power(minf(hp / HP, left / 2.0))
	if hp > 0.0 and left > 0.0:
		return true
	Sfx.at("shield_break" if hp <= 0.0 else "shield_down", global_position, 0.0, 45.0)
	if hp <= 0.0:
		game.fx.burst(global_position + Vector3(0, 1.6, 0), Vector3.UP, Color.WHITE, 26, 7.0, 0.05, 0.5, game.fx.spark_mat(game.side_of(team)))
	return false


func has(p: Vector3) -> bool:
	return global_position.distance_to(p) < RADIUS


## Расстояние по лучу до оболочки (снаружи или изнутри), -1 — мимо.
func ray(from: Vector3, dir: Vector3) -> float:
	var m := from - global_position
	var b := m.dot(dir)
	var disc := b * b - (m.length_squared() - RADIUS * RADIUS)
	if disc < 0.0:
		return -1.0
	var q := sqrt(disc)
	return -b - q if -b - q > 0.0 else (-b + q if -b + q > 0.0 else -1.0)


func struck(pos: Vector3, dmg: float, by: Actor) -> void:
	_shell.hit(pos)
	if by == null or by.team != team:
		hp -= dmg
	Sfx.at("shield_hit", pos, -3.0, 35.0)
