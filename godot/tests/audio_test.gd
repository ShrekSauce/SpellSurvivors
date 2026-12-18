extends Node
## Offline loudness / pan probe: run with `--write-movie out.wav --fixed-fps 30 -- --audio` (windowed, off-screen),
## then measure the segments of the wav (see docs/DECISIONS.md "Audio").
## 0-4 s menu music alone | 4-5 SFX bus: spell cast burst | 5-6 pan left | 6-7 pan right | 7-8 centre
## 8-12 park music alone | 12-14 busy mix: music + 4 spell casts / hits per 100 ms + hurt | 14-16 boss music alone

var _t := 0.0
var _step := 0

func _ready() -> void:
	Audio.music("menu_uku", 0.05)

func _bus_play(bus: String) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://audio/sfx/player_hurt_1.ogg")
	p.bus = bus
	add_child(p)
	p.play()

func _process(delta: float) -> void:
	_t += delta
	if _step == 0 and _t > 4.0:
		_step = 1
		for id in ["cast_bolt", "cast_fireball", "cast_nova", "cast_chain"]:
			Audio.play(id)
	if _step == 1 and _t > 5.0:
		_step = 2
		_bus_play("SFX_P-2")
	if _step == 2 and _t > 6.0:
		_step = 3
		_bus_play("SFX_P2")
	if _step == 3 and _t > 7.0:
		_step = 4
		_bus_play("SFX")
	if _step == 4 and _t > 8.0:
		_step = 5
		Audio.music("run_park", 0.05)
	if _step == 5 and _t > 12.0:
		_step = 6
	if _step == 6:
		if int(_t * 10.0) % 1 == 0:
			for id in ["cast_bolt", "hit_bolt", "enemy_hit", "enemy_die", "pickup_soft", "hit_orbit"]:
				Audio.play(id)
		if _t > 14.0:
			_step = 7
			Audio.music("boss", 0.05)
	if _step == 7 and _t > 16.0:
		get_tree().quit()
