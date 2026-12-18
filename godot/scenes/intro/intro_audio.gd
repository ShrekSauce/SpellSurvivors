class_name IntroAudio
extends RefCounted
## Sound for the opening cutscene. The sounds are synthesised here (no files, so no licence question): a low drone and
## wind bed, a riser that peaks at the blast, "tick" swells for the eyes, a sub impact and a shimmering sting.
## They play on the Audio autoload's SFX bus (so the volume / mute settings apply) and stay silent whenever the
## Audio autoload says it is silent (off-screen test windows, headless, dev flags). The menu music is handed over
## through Audio.music(); the heartbeat is the existing sfx id. Hooks (all guarded): see HOOKS below.
##
## HOOKS used on the Audio autoload (each guarded with has_method): _audible(), has_sound(id), play(id, ...), music(name, fade).

const RATE := 22050
const BED_LEN := 7.3
const RISER_LEN := 3.3
const RISER_AT := 2.45
const BLAST_AT := 5.8

var _bed: AudioStreamWAV
var _riser: AudioStreamWAV
var _tick: AudioStreamWAV
var _impact: AudioStreamWAV
var _sting: AudioStreamWAV
var _thread: Thread
var _players: Array[AudioStreamPlayer] = []
var _bed_p: AudioStreamPlayer
var _owner: Node
var _audible := true
var _tick_times: Array[float] = []
var _tick_i := 0
var _riser_done := false
var _impact_done := false
var _heart: Array[float] = [3.25, 3.9]
var _heart_i := 0
var _music_done := false
var _fading := false

func start_synth() -> void:
	_thread = Thread.new()
	_thread.start(_synth)

func _synth() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_bed = _make_bed(rng)
	_riser = _make_riser(rng)
	_tick = _make_tick(rng)
	_impact = _make_impact(rng)
	_sting = _make_sting(rng)

func finish_synth() -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null

## `eye_times`: the moments eyes open (a handful are picked for ticks, denser as they multiply).
func begin(owner: Node, eye_times: PackedFloat32Array) -> void:
	_owner = owner
	var audio := _audio()
	_audible = true
	if audio:
		if audio.has_method("_audible"):
			_audible = audio.call("_audible")
	elif DisplayServer.get_name() == "headless" or DisplayServer.window_get_position().x < -5000:
		_audible = false
	var bus := "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_bed_p = _player(_bed, bus, -9.0)
	var sorted := Array(eye_times)
	sorted.sort()
	_tick_times.clear()
	var i := 0
	while i < sorted.size():
		_tick_times.append(sorted[i])
		i += 1 + int(i / 18)   # sparse at first, then every few eyes, never a machine gun
	if _audible:
		_bed_p.play()
	_bed_p.volume_db = -40.0
	_tick_i = 0
	_heart_i = 0
	_riser_done = false
	_impact_done = false
	_music_done = false

func _audio() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Audio") if tree else null

func _player(stream: AudioStream, bus: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus
	p.volume_db = db
	_owner.add_child(p)
	_players.append(p)
	return p

func _fire(stream: AudioStream, db: float, pitch := 1.0) -> void:
	if not _audible or _fading or stream == null:
		return
	var bus := "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	var p := _player(stream, bus, db)
	p.pitch_scale = pitch
	p.finished.connect(func():
		_players.erase(p)
		p.queue_free())
	p.play()

## Called every frame with the timeline time r and the world speed (the bed's pitch dips with the slow-mo).
func update(r: float, speed: float) -> void:
	if _fading:
		return
	if _bed_p:
		# fade in over 0.9 s, swell towards the blast, drop away right at it
		var v := -9.0 + 7.0 * clampf((r - 2.0) / 3.7, 0.0, 1.0)
		v = lerpf(-40.0, v, clampf(r / 0.9, 0.0, 1.0))
		if r > 5.7:
			v -= 40.0 * clampf((r - 5.7) / 0.1, 0.0, 1.0)
		_bed_p.volume_db = v
		_bed_p.pitch_scale = 0.8 + 0.2 * speed
	if not _riser_done and r >= RISER_AT:
		_riser_done = true
		_fire(_riser, -7.0)
	while _tick_i < _tick_times.size() and r >= _tick_times[_tick_i]:
		var n := float(_tick_i) / maxf(_tick_times.size(), 1.0)
		_fire(_tick, -17.0 + 7.0 * n, randf_range(0.8, 1.25) * (0.9 + 0.5 * n))
		_tick_i += 1
	while _heart_i < _heart.size() and r >= _heart[_heart_i]:
		_heart_i += 1
		_audio_play("heartbeat")
	if not _impact_done and r >= BLAST_AT:
		_impact_done = true
		_fire(_impact, -1.0)
		_fire(_sting, -9.0)
	if not _music_done and r >= 6.15:
		_music_done = true
		music_to_menu()

func _audio_play(id: String) -> void:
	var a := _audio()
	if a and _audible and a.has_method("has_sound") and a.call("has_sound", id) and a.has_method("play"):
		a.call("play", id)

func music_to_menu() -> void:
	var a := _audio()
	if a and a.has_method("music"):
		a.call("music", "menu_uku", 1.6)

## Skip / finish: fade everything out cleanly and free the players.
func fade_out(time := 0.15) -> void:
	_fading = true
	for p in _players:
		if is_instance_valid(p):
			var tw := p.create_tween()
			tw.tween_property(p, "volume_db", -60.0, time)
			tw.tween_callback(p.queue_free)
	_players.clear()

func stop_now() -> void:
	_fading = true
	for p in _players:
		if is_instance_valid(p):
			p.stop()
			p.queue_free()
	_players.clear()

# ---------------------------------------------------------------------------------------------- synthesis

func _wav(samples: PackedFloat32Array, peak := 0.85) -> AudioStreamWAV:
	var m := 0.0001
	for s in samples:
		m = maxf(m, absf(s))
	var k := peak / m
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i] * k, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w

func _make_bed(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(BED_LEN * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp1 := 0.0
	var lp2 := 0.0
	var saw := 0.0
	for i in n:
		var t := float(i) / RATE
		var drone := 0.55 * sin(TAU * 55.0 * t + 0.6 * sin(TAU * 0.11 * t))
		drone += 0.30 * sin(TAU * 82.41 * t + 1.3 * sin(TAU * 0.17 * t))
		drone += 0.16 * sin(TAU * 110.0 * 1.004 * t)
		saw = fmod(saw + 55.0 * 1.006 / RATE, 1.0)
		var tone := drone + 0.25 * (saw * 2.0 - 1.0) * (0.35 + 0.65 * smoothstep(1.5, 5.5, t))
		var nz := rng.randf() * 2.0 - 1.0
		var fc := 0.02 + 0.03 * (0.5 + 0.5 * sin(TAU * 0.23 * t)) + 0.03 * smoothstep(2.0, 5.6, t)
		lp1 += (nz - lp1) * fc
		lp2 += (lp1 - lp2) * fc
		var wind := lp2 * 7.0 * (0.5 + 0.5 * sin(TAU * 0.31 * t + 1.0)) * (0.5 + 0.9 * smoothstep(1.5, 5.4, t))
		out[i] = (tone * (0.55 + 0.7 * smoothstep(2.0, 5.6, t)) + wind * 0.55)
	return _wav(out, 0.8)

func _make_riser(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(RISER_LEN * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var band := 0.0
	var ph := 0.0
	for i in n:
		var u := float(i) / n
		var t := float(i) / RATE
		var nz := rng.randf() * 2.0 - 1.0
		var f := 0.012 + 0.55 * pow(u, 2.6)
		low += f * (nz - low - 0.5 * band)
		band += f * low
		var hz := 90.0 * pow(13.0, u * u)
		ph += TAU * hz / RATE
		var trem := 0.75 + 0.25 * sin(TAU * (3.0 + 14.0 * u * u) * t)
		var env := pow(u, 2.2) * (1.0 - smoothstep(0.985, 1.0, u))
		out[i] = (band * 3.0 * 0.7 + sin(ph) * 0.35 + sin(ph * 2.01) * 0.12) * trem * env
	return _wav(out, 0.8)

func _make_tick(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(0.28 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t * 28.0)
		var nz := rng.randf() * 2.0 - 1.0
		lp += (nz - lp) * 0.35
		out[i] = (sin(TAU * 520.0 * t) * 0.8 + sin(TAU * 1040.0 * t) * 0.3 * exp(-t * 60.0) + (nz - lp) * 0.25 * exp(-t * 150.0)) * env
		out[i] += sin(TAU * 58.0 * t) * exp(-t * 14.0) * 0.5   # a low tremor under the tick
	return _wav(out, 0.7)

func _make_impact(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var len := 2.6
	var n := int(len * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var hz := 34.0 + 70.0 * exp(-t * 7.0)
		ph += TAU * hz / RATE
		var sub := sin(ph) * exp(-t * 2.1)
		var nz := rng.randf() * 2.0 - 1.0
		lp += (nz - lp) * (0.5 * exp(-t * 6.0) + 0.02)
		var crack := lp * exp(-t * 5.0) * 1.3
		var click := nz * exp(-t * 90.0) * 0.8
		out[i] = sub * 1.1 + crack + click
	# a tail: two feedback taps
	var d1 := int(0.083 * RATE)
	var d2 := int(0.157 * RATE)
	for i in range(d2, n):
		out[i] += out[i - d1] * 0.32 + out[i - d2] * 0.2
	return _wav(out, 0.95)

func _make_sting(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var len := 2.8
	var n := int(len * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var notes := [1318.5, 1568.0, 1975.5, 2349.3, 2637.0, 3136.0, 3951.1]   # E6 G6 B6 D7 E7 G7 B7: a bright Em9 climb
	for k in notes.size():
		var st := 0.06 + k * 0.075
		var hz: float = notes[k]
		for i in int((len - st) * RATE):
			var t := float(i) / RATE
			var idx := i + int(st * RATE)
			if idx >= n:
				break
			var env := exp(-t * 2.4) * smoothstep(0.0, 0.004, t)
			out[idx] += (sin(TAU * hz * t) + 0.35 * sin(TAU * hz * 2.0 * t + 0.4)) * env * 0.25 * (1.0 - float(k) * 0.07)
	var hp := 0.0
	for i in n:
		var t := float(i) / RATE
		var nz := rng.randf() * 2.0 - 1.0
		hp += (nz - hp) * 0.6
		out[i] += (nz - hp) * exp(-t * 3.0) * 0.2 * (0.5 + 0.5 * sin(TAU * 9.0 * t))
	var d1 := int(0.19 * RATE)
	var d2 := int(0.31 * RATE)
	for i in range(d2, n):
		out[i] += out[i - d1] * 0.38 + out[i - d2] * 0.26
	return _wav(out, 0.7)
