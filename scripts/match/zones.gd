class_name Zones
extends Node3D
## Захват точек: кто стоит на точке, кому она принадлежит и сколько приносит очков.

const SPEED := 0.17                      # доля захвата в секунду для одного бойца
const EXTRA := 0.07                      # прибавка за каждого следующего, не больше двух
const COMEBACK := 1.6                    # ускорение, когда у команды не осталось точек
const INCOME := 1.0                      # очков в секунду за точку
const BLEED := 0.2                       # большая битва: жизней в секунду за каждую лишнюю точку врага

const WALL := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color;
void fragment() {
	ALBEDO = tint * 1.6;
	ALPHA = pow(UV.y * 2.0, 2.0) * 0.4;
}
"""


class Zone:
	var id := ""
	var center := Vector3.ZERO
	var radius := 4.5
	var owner := -1
	var k := 0.0                         # -1 — рейдеры, +1 — спецназ
	var count := [0, 0]
	var contested := false
	var mats := []

	func has(p: Vector3) -> bool:
		return absf(p.y - center.y) < 2.5 and Vector2(p.x - center.x, p.z - center.z).length() < radius


var game: Match
var list: Array[Zone] = []
var _bank := [0.0, 0.0]


func setup() -> void:
	var shader := Shader.new()
	shader.code = WALL
	for id: String in game.map.zones:
		var z := Zone.new()
		z.id = id
		z.center = game.map.zones[id][0]
		z.radius = game.map.zones[id][1]
		list.append(z)
		var wall := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = z.radius
		c.bottom_radius = z.radius
		c.height = 1.1
		c.radial_segments = 48
		c.cap_top = false
		c.cap_bottom = false
		wall.mesh = c
		var wm := ShaderMaterial.new()
		wm.shader = shader
		wall.material_override = wm
		wall.position = z.center + Vector3(0, 0.55, 0)
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = z.radius - 0.09
		t.outer_radius = z.radius + 0.09
		t.rings = 64
		t.ring_segments = 6
		ring.mesh = t
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.material_override = rm
		ring.position = z.center + Vector3(0, 0.03, 0)
		ring.scale.y = 0.4
		for mi: MeshInstance3D in [wall, ring]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
		z.mats = [wm, rm]
		_paint(z)


## Цвет точки: свои синие, враги красные, ничья белая.
func color_of(team: int) -> Color:
	return Color("e6eaf4") if team < 0 else Fx.BOLT_COLOR[game.side_of(team)].lightened(0.15)


func _paint(z: Zone) -> void:
	var c := color_of(z.owner)
	z.mats[0].set_shader_parameter("tint", c)
	z.mats[1].albedo_color = c


func zone_at(p: Vector3) -> Zone:
	for z in list:
		if z.has(p):
			return z
	return null


func tick(delta: float) -> void:
	for z in list:
		z.count = [0, 0]
		for a in game.actors:
			if a.alive and z.has(a.global_position):
				z.count[a.team] += 1
		z.contested = z.count[0] > 0 and z.count[1] > 0
		if not z.contested:
			_advance(z, delta)
		if z.owner >= 0 and not game.battle():
			_bank[z.owner] += INCOME * delta
	if game.battle():
		var lead := 0
		for z in list:
			lead += 0 if z.owner < 0 else (1 if z.owner == 1 else -1)
		if lead != 0:
			_bank[0 if lead > 0 else 1] += BLEED * absi(lead) * delta
	for t in 2:
		var whole := int(_bank[t])
		_bank[t] -= whole
		game.score[t] += -whole if game.battle() else whole


func _advance(z: Zone, delta: float) -> void:
	var team := 0 if z.count[0] > 0 else (1 if z.count[1] > 0 else -1)
	if team < 0:
		# Без людей недоделанный захват откатывается.
		z.k = move_toward(z.k, 0.0 if z.owner < 0 else (1.0 if z.owner == 1 else -1.0), SPEED * 0.5 * delta)
		return
	var goal := 1.0 if team == 1 else -1.0
	var before := z.k
	var speed := SPEED + EXTRA * mini(z.count[team] - 1, 2)
	if not list.any(func(o): return o.owner == team):
		speed *= COMEBACK
	z.k = move_toward(z.k, goal, speed * delta)
	if z.owner == 1 - team and z.k * goal >= 0.0:
		z.owner = -1
		_paint(z)
		game.zone_changed(z, team, false)
	if z.k == goal and before != goal and z.owner != team:
		z.owner = team
		_paint(z)
		for a in game.actors:
			if a.alive and a.team == team and z.has(a.global_position):
				a.captures += 1
		game.zone_changed(z, team, true)
