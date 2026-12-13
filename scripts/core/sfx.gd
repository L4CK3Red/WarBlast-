extends Node
## Все звуки игры. Таблица BANK связывает события с файлами из Assets/Audio.
## Событие = список слоёв, слой = [варианты файлов, громкость в дБ, высота тона].

const A := "res://Assets/Audio/"
const SCI := "Sci-Fi Sounds/Audio/"
const IMP := "Impact Sounds/Audio/"
const INT := "Interface Sounds/Audio/"
const RPG := "RPG Audio/Audio/"
const FOL := "Foley Sounds/Audio/"
const R2 := "Retro Sounds 2/Audio/"
const JING := "Music Jingles/"

const BANK := {
	shot_pistol = [[[SCI + "laserSmall_001"], 2.0, 1.1], [[SCI + "laserRetro_002"], -8.0, 1.5], [[SCI + "explosionCrunch_000"], -13.0, 2.3]],
	shot_heavy = [[[SCI + "laserSmall_004"], 2.0, 0.75], [[SCI + "laserLarge_002"], -6.0, 1.3], [[SCI + "explosionCrunch_000"], -8.0, 1.45]],
	shot_smg = [[[SCI + "laserSmall_002"], 2.0, 1.3], [[SCI + "explosionCrunch_000"], -15.0, 2.9]],
	shot_rifle = [[[SCI + "laserSmall_004"], 2.0, 1.0], [[SCI + "laserRetro_000"], -8.0, 1.4], [[SCI + "explosionCrunch_000"], -10.0, 1.85]],
	shot_rifle2 = [[[SCI + "laserSmall_003"], 3.0, 1.05], [[SCI + "laserRetro_001"], -8.0, 1.5], [[SCI + "explosionCrunch_000"], -11.0, 2.2]],
	shot_shotgun = [[[SCI + "laserLarge_003"], 1.0, 1.2], [[SCI + "laserSmall_000"], 0.0, 0.7], [[SCI + "explosionCrunch_003"], -6.0, 1.35]],
	shot_sniper = [[[SCI + "laserLarge_001", SCI + "laserLarge_000"], 3.0, 0.9], [[SCI + "explosionCrunch_001"], -5.0, 1.1]],
	dry = [[[INT + "click_001"], -4.0, 1.3]],
	reload_out = [[[RPG + "metalLatch"], -9.0, 1.1]],
	reload_in = [[[IMP + "impactMetal_light_001", IMP + "impactMetal_light_004"], -6.0, 0.9]],
	cock = [[[RPG + "metalClick"], 2.0, 1.3]],
	draw = [[[RPG + "beltHandle1", RPG + "beltHandle2"], -6.0, 1.2]],
	draw_knife = [[[RPG + "drawKnife3"], 8.0, 1.2]],
	zoom = [[[INT + "switch_004"], -10.0, 2.0]],
	knife = [[[FOL + "Woosh/woosh1", FOL + "Woosh/woosh4", FOL + "Woosh/woosh6"], -6.0, 1.2]],
	knife_hit = [[[RPG + "knifeSlice", RPG + "knifeSlice2"], -4.0, 1.0], [[IMP + "impactPunch_medium_000", IMP + "impactPunch_medium_001"], -4.0, 1.0]],
	step_hard = [[[IMP + "footstep_concrete_000", IMP + "footstep_concrete_001", IMP + "footstep_concrete_002", IMP + "footstep_concrete_003", IMP + "footstep_concrete_004"], -3.0, 1.0]],
	step_grass = [[[IMP + "footstep_grass_000", IMP + "footstep_grass_001", IMP + "footstep_grass_002", IMP + "footstep_grass_003", IMP + "footstep_grass_004"], 0.0, 1.0]],
	land = [[[IMP + "impactSoft_medium_000", IMP + "impactSoft_medium_001"], -4.0, 1.0]],
	impact = [[[IMP + "impactGeneric_light_000", IMP + "impactGeneric_light_001", IMP + "impactGeneric_light_002", IMP + "impactGeneric_light_003"], -9.0, 1.2]],
	impact_metal = [[[IMP + "impactMetal_light_000", IMP + "impactMetal_light_002", IMP + "impactMetal_light_003"], -10.0, 1.2]],
	hit = [[[IMP + "impactPunch_medium_000", IMP + "impactPunch_medium_001", IMP + "impactPunch_medium_003"], -4.0, 1.1]],
	headshot = [[[FOL + "Swords/hitHelmet1", FOL + "Swords/hitHelmet2", FOL + "Swords/hitHelmet3"], 1.0, 1.1], [[IMP + "impactBell_heavy_004"], -6.0, 1.7]],
	hitmark = [[[INT + "tick_002"], -9.0, 1.0]],
	kill = [[[INT + "confirmation_001"], -10.0, 1.15]],
	hurt = [[[IMP + "impactPunch_heavy_002", IMP + "impactPunch_heavy_003"], -5.0, 1.0]],
	death = [[[IMP + "impactSoft_heavy_000", IMP + "impactSoft_heavy_002"], -2.0, 0.95]],
	beep = [[[INT + "select_002"], 3.0, 1.5]],
	plant_tick = [[[INT + "tick_004"], 0.0, 1.4]],
	defuse_tick = [[[INT + "switch_002"], -4.0, 1.5]],
	planted = [[[INT + "error_005"], -4.0, 1.4]],
	defused = [[[INT + "confirmation_004"], -5.0, 1.0]],
	explosion = [[[SCI + "explosionCrunch_004"], 5.0, 0.8], [[SCI + "lowFrequency_explosion_000"], 5.0, 1.0], [[R2 + "explosion1"], -3.0, 0.7]],
	he = [[[SCI + "explosionCrunch_003"], 3.0, 0.95], [[SCI + "lowFrequency_explosion_001"], 3.0, 1.3]],
	flash = [[[SCI + "explosionCrunch_002"], 2.0, 1.5]],
	ring = [[[SCI + "forceField_001"], -10.0, 2.6]],
	smoke = [[[SCI + "thrusterFire_000"], -8.0, 1.2]],
	car_fire = [[[SCI + "thrusterFire_001"], -4.0, 0.8]],
	crumble = [[[IMP + "impactWood_medium_000", IMP + "impactWood_medium_001", IMP + "impactWood_medium_002"], -5.0, 1.1]],
	shield_up = [[[SCI + "forceField_000"], -2.0, 1.1], [[SCI + "doorOpen_001"], -10.0, 1.4]],
	shield_down = [[[SCI + "forceField_003"], -5.0, 0.8]],
	shield_hit = [[[SCI + "forceField_002", SCI + "forceField_004"], -9.0, 1.8]],
	shield_break = [[[SCI + "explosionCrunch_002"], -3.0, 1.9], [[SCI + "forceField_001"], -2.0, 0.6]],
	warp_in = [[[SCI + "lowFrequency_explosion_000"], -15.0, 0.7], [[SCI + "thrusterFire_003"], -12.0, 1.5], [[SCI + "forceField_003"], -23.0, 0.45]],
	warp_out = [[[SCI + "forceField_000"], -21.0, 0.6], [[SCI + "lowFrequency_explosion_001"], -15.0, 0.75], [[SCI + "thrusterFire_003"], -12.0, 1.9]],
	cruiser_shot = [[[SCI + "laserLarge_000", SCI + "laserLarge_001", SCI + "laserLarge_004"], 5.0, 0.42], [[SCI + "explosionCrunch_001"], -4.0, 0.6]],
	cruiser_gun = [[[SCI + "laserSmall_000", SCI + "laserSmall_002"], -3.0, 0.7], [[SCI + "explosionCrunch_000"], -12.0, 1.6]],
	rocket = [[[SCI + "thrusterFire_002"], -7.0, 1.3], [[SCI + "explosionCrunch_000"], -10.0, 0.9]],
	thunder = [[[SCI + "lowFrequency_explosion_000", SCI + "lowFrequency_explosion_001"], -10.0, 0.5], [[SCI + "explosionCrunch_004"], -22.0, 0.35]],
	tank_shot = [[[SCI + "laserLarge_000", SCI + "laserLarge_004"], -3.0, 0.6], [[SCI + "explosionCrunch_001"], -9.0, 0.8]],
	tank_gun = [[[SCI + "laserSmall_000", SCI + "laserSmall_002"], -8.0, 0.85]],
	tank_hatch = [[[SCI + "doorOpen_001"], -8.0, 0.7]],
	flak = [[[SCI + "laserLarge_003"], -9.0, 0.85], [[SCI + "explosionCrunch_000"], -14.0, 1.2]],
	fighter_down = [[[SCI + "explosionCrunch_001", SCI + "explosionCrunch_002"], -5.0, 0.8]],
	cruiser_hit = [[[SCI + "explosionCrunch_004"], -3.0, 0.55], [[SCI + "lowFrequency_explosion_000", SCI + "lowFrequency_explosion_001"], -2.0, 0.75], [[IMP + "impactPunch_heavy_002", IMP + "impactPunch_heavy_003"], -5.0, 0.4]],
	flare = [[[SCI + "thrusterFire_002"], -4.0, 1.3], [[INT + "confirmation_004"], -4.0, 0.7]],
	zone_taken = [[[INT + "confirmation_004"], -5.0, 1.0]],
	zone_lost = [[[INT + "error_005"], -6.0, 0.9]],
	bounce = [[[IMP + "impactMetal_light_001", IMP + "impactTin_medium_001"], -8.0, 1.1]],
	throw = [[[FOL + "Woosh/woosh5", FOL + "Woosh/woosh8"], -6.0, 1.1]],
	pin = [[[RPG + "metalClick"], 0.0, 1.7]],
	boost = [[[SCI + "forceField_001"], -8.0, 1.8], [[RPG + "metalClick"], -4.0, 1.2]],
	station = [[[RPG + "handleSmallLeather2"], -2.0, 0.8], [[SCI + "doorOpen_001"], -10.0, 1.5]],
	buy = [[[RPG + "handleSmallLeather2"], -2.0, 1.1], [[INT + "confirmation_001"], -14.0, 1.3]],
	deny = [[[INT + "error_004"], -10.0, 0.8]],
	pickup = [[[RPG + "beltHandle2"], -4.0, 1.0]],
	ui_hover = [[[INT + "tick_001"], -18.0, 1.0]],
	ui_click = [[[INT + "click_003"], -8.0, 1.0]],
	ui_back = [[[INT + "back_001"], -10.0, 1.0]],
	radio = [[[INT + "glitch_004"], -14.0, 1.0]],
	round_start = [[[JING + "Audio (Hit)/jingles-hit_10"], -8.0, 1.0]],
	round_win = [[[JING + "Audio (Steeldrum)/jingles-steel_16"], -8.0, 1.0]],
	round_lose = [[[JING + "Audio (Hit)/jingles-hit_14"], -8.0, 0.85]],
	match_end = [[[JING + "Audio (Steeldrum)/jingles-steel_05"], -6.0, 1.0]],
}

## Реплики бойцов (мужской и женский голос) и диктор.
const VOICES := [A + "Voiceover Pack/Audio (Male)/", A + "Voiceover Pack/Audio (Female)/"]
const ANNOUNCER := A + "Voiceover Pack Fighter/Audio/"
const MUSIC := A + "Music Loops/Retro/Retro Mystic.ogg"

var _cache := {}
var _ui: Array[AudioStreamPlayer] = []
var _pool: Array[AudioStreamPlayer3D] = []
var _next_ui := 0
var _next_3d := 0
var _ambient: AudioStreamPlayer
var _music: AudioStreamPlayer
var _speech: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Когда звуков много, они складываются: ограничитель не даёт сумме оглушить
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -3.0
	AudioServer.add_bus_effect(0, limiter)
	for i in 16:
		_ui.append(_player())
	for i in 72:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.attenuation_filter_cutoff_hz = 7000.0
		p.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(p)
		_pool.append(p)
	_ambient = _player()
	_music = _player()
	_speech = _player()


func _player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	add_child(p)
	return p


func _stream(path: String) -> AudioStream:
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path]


func ui(id: String, db := 0.0, pitch := 1.0) -> void:
	for layer in BANK[id]:
		var p := _ui[_next_ui]
		_next_ui = (_next_ui + 1) % _ui.size()
		p.stream = _stream(A + layer[0].pick_random() + ".ogg")
		p.volume_db = layer[1] + db
		p.pitch_scale = layer[2] * pitch
		p.play()


## Звук в точке мира; reach — дальность слышимости в метрах.
func at(id: String, pos: Vector3, db := 0.0, reach := 60.0, jitter := 0.05) -> void:
	for layer in BANK[id]:
		_play_3d(_stream(A + layer[0].pick_random() + ".ogg"), pos, layer[1] + db, reach, layer[2] * randf_range(1.0 - jitter, 1.0 + jitter))


func _play_3d(s: AudioStream, pos: Vector3, db: float, reach: float, pitch: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(pos) > reach:
		return
	var p := _pool[_next_3d]
	_next_3d = (_next_3d + 1) % _pool.size()
	p.stream = s
	p.global_position = pos
	p.volume_db = db
	p.max_distance = reach
	p.unit_size = reach * 0.14
	p.pitch_scale = pitch
	p.play()


## Реплика бойца: слышна как рация (без позиции), если pos не задан.
func voice(line: String, who := 0, pos := Vector3.INF) -> void:
	var path: String = VOICES[who % VOICES.size()] + line + ".ogg"
	if not ResourceLoader.exists(path):
		return
	if pos == Vector3.INF:
		ui("radio")
		_speech.stream = _stream(path)
		_speech.volume_db = -7.0
		_speech.play()
	else:
		_play_3d(_stream(path), pos, 0.0, 30.0, 1.0)


func announce(line: String) -> void:
	_speech.stream = _stream(ANNOUNCER + line + ".ogg")
	_speech.volume_db = -5.0
	_speech.play()


func ambient(file: String, db := -26.0) -> void:
	_loop(_ambient, "" if file == "" else A + file, db)


func music(on: bool) -> void:
	if on and _music.playing:
		return
	_loop(_music, MUSIC if on else "", -12.0)


func _loop(p: AudioStreamPlayer, path: String, db: float) -> void:
	p.stop()
	if path == "":
		return
	var s := _stream(path) as AudioStreamOggVorbis
	s.loop = true
	p.stream = s
	p.volume_db = db
	p.play()
