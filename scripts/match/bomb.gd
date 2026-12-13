class_name Bomb
extends Node3D
## Бомба: у бойца, на земле или установлена.

enum State {NONE, CARRIED, DROPPED, PLANTED, DONE}
const FUSE := 40.0

var game: Match
var state := State.NONE
var time_left := 0.0
var site := ""
var planter: Actor
var _beep := 0.0
var _light: OmniLight3D
var _label: Label3D


func _ready() -> void:
	var m := Weapons.make_model("bomb")
	m.scale = Vector3.ONE * 1.25
	m.position.y = 0.12
	add_child(m)
	_light = OmniLight3D.new()
	_light.light_color = Color("ff3b30")
	_light.omni_range = 4.0
	_light.light_energy = 0.0
	_light.position.y = 0.5
	add_child(_light)
	_label = Label3D.new()
	_label.font = load("res://Assets/UI Pack - Sci-fi/Font/Kenney Future.ttf")
	_label.font_size = 64
	_label.pixel_size = 0.004
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 0.55
	add_child(_label)
	hide()


func reset() -> void:
	state = State.NONE
	site = ""
	planter = null
	_light.light_energy = 0.0
	hide()


func carry(a: Actor) -> void:
	state = State.CARRIED
	a.has_bomb = true
	hide()
	if a.is_player:
		game.hud.hint("Бомба у тебя. Донеси её до точки A или B")
	elif game.player and game.player.team == a.team and game.phase == Match.Phase.LIVE:
		game.hud.hint(a.display_name + " подбирает бомбу")


func drop(a: Actor) -> void:
	a.has_bomb = false
	a.drop_lock = game.now + 1.5
	state = State.DROPPED
	var hit := game.ray_world(a.global_position + Vector3(0, 0.8, 0), a.global_position - Vector3(0, 12, 0))
	global_position = hit.position if not hit.is_empty() else a.global_position
	_label.text = ""
	show()
	if game.player and game.player.team == Game.T:
		game.hud.hint("Бомба выпала")


func plant(a: Actor) -> void:
	state = State.PLANTED
	planter = a
	time_left = FUSE
	site = game.map.site_at(a.global_position)
	var f := a.forward()
	global_position = a.global_position + Vector3(f.x, 0, f.z).normalized() * 0.5
	_beep = 0.0
	show()
	a.money = mini(a.money + 300, Match.MAX_MONEY)
	game.bomb_planted()


func can_defuse(a: Actor) -> bool:
	if state != State.PLANTED:
		return false
	for o in game.actors:
		if o != a and o.alive and o.use_kind == "defuse":
			return false
	return a.global_position.distance_to(global_position) < Actor.USE_REACH


func defuse(a: Actor) -> void:
	state = State.DONE
	_label.text = "OK"
	_label.modulate = Color("6dff9a")
	_light.light_energy = 0.0
	game.bomb_defused(a)


func _physics_process(delta: float) -> void:
	if game == null:
		return
	if state == State.DROPPED:
		for a in game.actors:
			if a.alive and a.team == Game.T and a.drop_lock < game.now and a.global_position.distance_to(global_position) < 1.3:
				carry(a)
				Sfx.at("pickup", global_position, 0.0, 15.0)
				return
	if state != State.PLANTED:
		return
	time_left -= delta
	_light.light_energy = move_toward(_light.light_energy, 0.0, delta * 9.0)
	_label.modulate = Color("ff5d4a")
	_label.text = "%d" % ceili(maxf(time_left, 0.0))
	_beep -= delta
	if _beep <= 0.0:
		_beep = clampf(time_left / FUSE, 0.07, 1.0) * 1.1
		_light.light_energy = 3.0
		Sfx.at("beep", global_position, 0.0, 55.0, 0.0)
	if time_left <= 0.0:
		state = State.DONE
		hide()
		game.bomb_exploded()
