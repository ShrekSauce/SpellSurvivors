extends Node
## Autoload "Audio": every sound and all music (docs/DECISIONS.md "Audio (2026-12-17)", godot/audio/CREDITS.md).
##
## Presentation only. It reads Sim's event signals (the same ones VfxDirector uses) and never feeds anything
## back into the sim, so a client plays what the host's events tell it to.
##
## Buses (created here, no .tres): Master <- Music, SFX, UI. World sounds go through five SFX sub-buses with an
## AudioEffectPanner (light stereo pan from the screen x of the event), all sending to SFX.
##
## Voice management ("hundreds of hits per second"): every sound id has a SoundDef with a voice cap, a minimum
## retrigger interval and a priority. HIGH / CRIT sounds (player hurt, level up, bosses, death) steal a voice
## instead of being dropped, CRIT ignores the retrigger gap. A per-frame start cap and a global pool cap sit on top.
##
## Silence: headless, `--mute`, any bot / shot / stress dev run, an off-screen window (--position -10000,...) and
## Engine.time_scale > 1 play nothing (the bookkeeping still runs, so tests see the same limiter decisions).
## `--audio` forces sound on in a dev run.

enum Prio { LOW, NORMAL, HIGH, CRIT }

const SFX_DIR := "res://audio/sfx/"
const MUSIC_DIR := "res://audio/music/"
const POOL_SIZE := 28
const FRAME_START_CAP := 7        # non-HIGH sounds started per frame
const MUSIC_TRIM_DB := 5.0        # measured (tests/audio_test.gd): music ~9 dB under a busy effects mix, ~-26 dB RMS alone
const SFX_TRIM_DB := -4.0        # a busy late-game mix sat on the master limiter without it
const PAN_MAX := 0.5              # "light" stereo pan
const SILENT_DB := -80.0
const MAP_TRACKS := {"park": "run_park", "graveyard": "run_graveyard", "park_big": "run_park", "graveyard_big": "run_graveyard"}
const MUSIC_DB := {"menu_uku": 1.5, "run_park": 0.0, "run_graveyard": 0.0, "boss": -3.0}
const SAMPLE_ALIAS := {"ui_emote": "ui_click",
	# 2026-12-18 spells: no new samples, layers of the existing foley (pitched per call, see _on_fx_event)
	"cast_ricochet": "cast_bolt", "cast_trail": "hit_orbit", "hit_ricochet": "hit_glaive",
	"cast_tentacle": "cast_thorn", "fx_thud": "hit_orbit", "cast_garlic": "cast_orbit", "cast_blasts": "hit_bolt", "fx_boom": "hit_fireball",
	"cast_megabomb": "cast_fireball", "cast_traps": "hit_thorn", "cast_timebomb": "hit_orbit",
	"blink": "cast_orbit", "blink_pop": "hit_wisp"}   # sound ids that play another id's sample files
## SpellDef.Kind (in enum order) -> sound tag: cast_<tag> / hit_<tag>
const KIND_TAGS := ["bolt", "orbit", "nova", "fireball", "chain", "thorn", "beam", "glaive", "wisp",
	"tentacle", "garlic", "trail", "blasts", "megabomb", "traps", "ricochet", "timebomb"]

var enabled := true            # false: nothing is played (bookkeeping continues)
var clock_override_ms := -1    # tests: fake clock for the limiter
var stats := {"played": 0, "dropped": 0}

var _defs: Dictionary = {}     # id -> Dictionary(SoundDef)
var _streams: Dictionary = {}  # id -> Array[AudioStream]
var _last_variant: Dictionary = {}
var _last_start: Dictionary = {}   # id -> ms of the last accepted play
var _live: Array = []          # {id, prio, start, end, player}
var _pool: Array[AudioStreamPlayer] = []
var _frame := -1
var _frame_n := 0
var _warned: Dictionary = {}

# music
var _mus: Array[AudioStreamPlayer] = []   # two decks for crossfades
var _mus_amp := [0.0, 0.0]
var _mus_target := [0.0, 0.0]
var _mus_rate := [1.0, 1.0]
var _mus_name := ["", ""]
var _mus_cur := -1
var _music_name := ""
var _stinger: AudioStreamPlayer
var _duck := 0.0               # 0..1 smoothed
var _duck_target := 0.0
var _lp: AudioEffectLowPassFilter
var _last_us := 0

# polling / state
var _poll_t := 0.0
var _waves_ref: WaveDirector
var _elites := 0
var _boss_alive := false
var _was_running := false
var _hb_t := 0.0
var _roster_n := 0
var _roster_ready := 0
var _dev_silent := false
var _forced_on := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for a in args:
		if a == "--audio":
			_forced_on = true
		elif a == "--mute" or a.begins_with("--bot") or a.begins_with("--kitebot") or a.begins_with("--shot") \
				or a.begins_with("--stress") or a.begins_with("--speed") or a == "--netbot":
			_dev_silent = true
	_setup_buses()
	_define()
	_load_streams()
	var headless := DisplayServer.get_name() == "headless"
	enabled = not headless
	if enabled:
		for i in POOL_SIZE:
			var p := AudioStreamPlayer.new()
			p.bus = &"SFX"
			add_child(p)
			_pool.append(p)
		for i in 2:
			var m := AudioStreamPlayer.new()
			m.bus = &"Music"
			add_child(m)
			_mus.append(m)
		_stinger = AudioStreamPlayer.new()
		_stinger.bus = &"Music"
		add_child(_stinger)
	_last_us = Time.get_ticks_usec()
	if "--audio-off" in args:   # dev: no hooks at all (bisecting regressions)
		set_process(false)
		set_process_input(false)
		return
	_connect_sim()
	call_deferred("_late_connect")
	apply_settings()

## Off-screen windows (--position -10000,...) are test runs: they stay silent unless `--audio` is passed.
func _audible() -> bool:
	if not enabled or Engine.time_scale > 1.01:
		return false
	if _forced_on:
		return true
	if _dev_silent:
		return false
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_position().x < -5000:
		return false
	return true

# ---------------------------------------------------------------------------------------- buses / settings

func _setup_buses() -> void:
	for n in ["Music", "SFX", "UI"]:
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, &"Master")
	# pan sub-buses of SFX
	for k in [-2, -1, 1, 2]:
		var n := "SFX_P%d" % k
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, &"SFX")
			var pan := AudioEffectPanner.new()
			pan.pan = PAN_MAX * k / 2.0
			AudioServer.add_bus_effect(i, pan)
	var mi := AudioServer.get_bus_index("Music")
	if AudioServer.get_bus_effect_count(mi) == 0:
		_lp = AudioEffectLowPassFilter.new()
		_lp.cutoff_hz = 20500.0
		AudioServer.add_bus_effect(mi, _lp)
	else:
		_lp = AudioServer.get_bus_effect(mi, 0) as AudioEffectLowPassFilter
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectLimiter.new()
		lim.ceiling_db = -1.0
		lim.threshold_db = -4.0
		AudioServer.add_bus_effect(0, lim)

func set_bus_linear(bus: String, v: float, trim_db := 0.0) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)) + trim_db)

## Reads GameSettings (master, music, sfx, muted) into the buses. The UI bus follows the effects slider.
func apply_settings() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	if gs == null:
		return
	var i := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(i, gs.muted or gs.volume <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(gs.volume, 0.0001)))
	set_bus_linear("Music", gs.music_volume, MUSIC_TRIM_DB)
	set_bus_linear("SFX", gs.sfx_volume, SFX_TRIM_DB)
	set_bus_linear("UI", gs.sfx_volume, SFX_TRIM_DB + 1.0)

# ---------------------------------------------------------------------------------------- definitions

func _d(id: String, db := 0.0, voices := 2, gap := 60, prio := Prio.NORMAL, bus := "SFX", pitch := 0.05, vol := 1.5) -> void:
	_defs[id] = {"db": db, "voices": voices, "gap": gap, "prio": prio, "bus": bus, "pitch": pitch, "vol": vol}

func _define() -> void:
	var L := Prio.LOW
	var N := Prio.NORMAL
	var H := Prio.HIGH
	var C := Prio.CRIT
	# --- UI (bus UI, no pan). No hover sounds: only press / confirm / back / error.
	_d("ui_click", 0.0, 3, 30, N, "UI", 0.03, 1.0)
	_d("ui_back", 0.0, 2, 40, N, "UI", 0.02, 0.5)
	_d("ui_confirm", 0.0, 2, 60, N, "UI", 0.02, 0.5)
	_d("ui_error", 0.0, 2, 80, N, "UI", 0.02, 0.5)
	_d("ui_buy", 0.0, 3, 50, N, "UI", 0.04, 1.0)
	_d("ui_refund", 0.0, 2, 80, N, "UI", 0.02, 0.5)
	_d("ui_open", 0.0, 2, 60, N, "UI", 0.02, 0.5)
	_d("ui_close", 0.0, 2, 60, N, "UI", 0.02, 0.5)
	_d("ui_toggle", 0.0, 2, 50, N, "UI", 0.02, 0.5)
	_d("ui_select_wizard", 0.0, 2, 80, N, "UI", 0.02, 0.5)
	_d("ui_emote", -8.0, 1, 150, L, "UI", 0.06, 1.0)   # emote bubble pop: the click sample, quiet, one voice, 150 ms apart
	_d("ui_unlock", 0.0, 1, 300, H, "UI", 0.0, 0.0)
	_d("lobby_join", 0.0, 2, 150, N, "UI", 0.0, 0.0)
	_d("lobby_leave", 0.0, 2, 150, N, "UI", 0.0, 0.0)
	_d("lobby_ready", 0.0, 2, 150, N, "UI", 0.0, 0.0)
	_d("card_select", 0.0, 2, 100, H, "UI", 0.02, 0.5)
	_d("reroll", 0.0, 1, 150, H, "UI", 0.0, 0.0)
	_d("banish", 0.0, 1, 150, H, "UI", 0.0, 0.0)
	_d("skip", 0.0, 1, 150, H, "UI", 0.0, 0.0)
	_d("chest_open", 0.0, 1, 200, H, "UI", 0.0, 0.0)
	_d("reel_tick", 0.0, 4, 18, L, "UI", 0.0, 1.0)
	_d("reel_thunk", 0.0, 4, 80, H, "UI", 0.03, 0.5)
	_d("coin_shower", 0.0, 1, 300, H, "UI", 0.0, 0.0)
	for t in 4:
		_d("fanfare_%d" % t, 0.0, 1, 200, H, "UI", 0.0, 0.0)
	# --- spells: casts are a quiet bed (voice caps keep four wizards from stacking), hits a few dull thuds
	_d("cast_bolt", 0.0, 2, 90, L, "SFX", 0.07)
	_d("hit_bolt", -2.0, 2, 110, L, "SFX", 0.08)
	_d("cast_orbit", 0.0, 1, 250, L)
	_d("hit_orbit", -2.0, 2, 120, L, "SFX", 0.08)
	_d("cast_nova", 0.0, 2, 150, L)
	_d("cast_fireball", 0.0, 2, 150, L)
	_d("hit_fireball", 0.0, 2, 150, L)
	_d("cast_chain", 0.0, 2, 120, L)
	_d("cast_thorn", 0.0, 2, 120, L)
	_d("hit_thorn", -2.0, 2, 110, L, "SFX", 0.08)
	_d("cast_beam", 0.0, 2, 200, L)
	_d("cast_glaive", 0.0, 2, 120, L)
	_d("hit_glaive", -2.0, 2, 110, L, "SFX", 0.08)
	_d("cast_wisp", 0.0, 2, 120, L)
	_d("hit_wisp", -2.0, 2, 120, L)
	_d("cast_evo", 0.0, 1, 400, L, "SFX", 0.03, 0.5)
	# 2026-12-18 spells. Ricochet is a bolt that clinks like the glaive; the rest are layers of existing samples played from
	# fx events (_on_fx_event): slaps, one ward hum, one chime per mark volley, booms, trap clicks. Few voices, long gaps.
	_d("cast_ricochet", 0.0, 2, 120, L, "SFX", 0.07)
	_d("hit_ricochet", -1.0, 2, 90, L, "SFX", 0.08)
	_d("cast_trail", -12.0, 1, 400, L, "SFX", 0.04)   # defined for the tag table; Trail plays nothing (it would be constant footsteps)
	_d("cast_tentacle", -1.0, 2, 110, L, "SFX", 0.06)
	_d("fx_thud", -1.0, 2, 110, L, "SFX", 0.06)
	_d("cast_garlic", -9.0, 1, 650, L, "SFX", 0.04)
	_d("cast_blasts", -6.0, 1, 250, L, "SFX", 0.03)
	_d("fx_boom", -2.0, 2, 140, L, "SFX", 0.06)
	_d("cast_megabomb", -2.0, 1, 300, L, "SFX", 0.03)
	_d("cast_traps", -7.0, 2, 200, L, "SFX", 0.05)
	_d("cast_timebomb", -5.0, 2, 150, L, "SFX", 0.05)
	# Blink Pearl (2026-12-18): a short soft airy swish where you left plus a small bubbly pop where you land. Existing samples
	# (orbit hum, wisp pop), quiet, one voice each, 250 ms apart. Dash and Dodge are silent.
	_d("blink", -9.0, 1, 250, L, "SFX", 0.04)
	_d("blink_pop", -11.0, 1, 250, L, "SFX", 0.04)
	# --- combat: a soft bed, not a sound per hit
	_d("enemy_hit", 0.0, 1, 170, L, "SFX", 0.1, 2.0)
	_d("enemy_die", 0.0, 2, 130, L, "SFX", 0.12, 2.0)
	_d("enemy_die_elite", 0.0, 2, 150, N)
	_d("player_hurt", 3.0, 2, 120, H, "SFX", 0.04)
	_d("heartbeat", 0.0, 1, 250, H, "SFX", 0.0, 0.0)
	_d("player_death", 3.0, 1, 0, C, "SFX", 0.0, 0.0)
	_d("downed", 0.0, 2, 200, H)
	_d("revive", 0.0, 2, 200, H)
	_d("bled_out", 0.0, 2, 200, H)
	_d("second_wind", 0.0, 2, 200, H)
	_d("bomb", 2.0, 1, 200, H)
	_d("freeze", 0.0, 1, 300, H)
	# --- pickups / progress
	_d("pickup_soft", 0.0, 1, 280, L, "SFX", 0.0, 0.0)   # gold and XP gems: one identical soft sound, a few per second at most
	_d("heal", 0.0, 1, 250, N)
	_d("spell_gained", 0.0, 1, 150, H)
	_d("levelup", 0.0, 1, 300, C, "SFX", 0.0, 0.0)
	_d("fusion", 0.0, 1, 300, C, "SFX", 0.0, 0.0)
	_d("evolution", 0.0, 1, 300, C, "SFX", 0.0, 0.0)
	# --- bosses / events
	_d("boss_spawn", 0.0, 1, 0, C, "SFX", 0.0, 0.0)
	_d("elite_spawn", 0.0, 2, 300, H, "SFX", 0.02, 0.5)
	_d("boss_warn", 0.0, 1, 0, C, "SFX", 0.0, 0.0)
	_d("wave_warn", 0.0, 1, 500, H, "SFX", 0.0, 0.0)
	_d("haz_boss", 0.0, 2, 150, H, "SFX", 0.04)
	_d("boss_phase", 0.0, 1, 0, C, "SFX", 0.0, 0.0)
	_d("boss_defeated", 0.0, 1, 0, C, "SFX", 0.0, 0.0)
	_d("shrine", 0.0, 1, 150, H)
	_d("curse", 0.0, 1, 150, H)
	_d("obj_start", 0.0, 1, 300, H)
	_d("obj_fail", 0.0, 1, 300, H)
	_d("obj_win", 0.0, 1, 300, H)

func _load_streams() -> void:
	for id in _defs:
		var list: Array = []
		var base := str(SAMPLE_ALIAS.get(id, id))   # a few ids reuse another id's sample files
		var p: String = SFX_DIR + base + ".ogg"
		if ResourceLoader.exists(p):
			list.append(load(p))
		else:
			var k := 1
			while ResourceLoader.exists(SFX_DIR + "%s_%d.ogg" % [base, k]):
				list.append(load(SFX_DIR + "%s_%d.ogg" % [base, k]))
				k += 1
		if list.is_empty():
			push_warning("Audio: no stream for sound '%s'" % id)
		_streams[id] = list

func has_sound(id: String) -> bool:
	return _defs.has(id) and not (_streams.get(id, []) as Array).is_empty()

func sound_ids() -> Array:
	return _defs.keys()

func now_ms() -> int:
	return clock_override_ms if clock_override_ms >= 0 else Time.get_ticks_msec()

## Tests: forget all voices and retrigger timers.
func reset_limiter() -> void:
	for e in _live:
		if e.player:
			e.player.stop()
	_live.clear()
	_last_start.clear()
	_frame = -1
	_frame_n = 0
	stats = {"played": 0, "dropped": 0}

func live_count(id := "") -> int:
	_purge(now_ms())
	if id == "":
		return _live.size()
	var n := 0
	for e in _live:
		if e.id == id:
			n += 1
	return n

# ---------------------------------------------------------------------------------------- playing

func _purge(now: int) -> void:
	var i := _live.size() - 1
	while i >= 0:
		if _live[i].end <= now:
			_live.remove_at(i)
		i -= 1

func _steal(min_prio: int, id := "") -> bool:
	var best := -1
	for i in _live.size():
		var e: Dictionary = _live[i]
		if id != "" and e.id != id:
			continue
		if e.prio > min_prio:
			continue
		if best < 0 or e.prio < _live[best].prio or (e.prio == _live[best].prio and e.start < _live[best].start):
			best = i
	if best < 0:
		return false
	if _live[best].player:
		_live[best].player.stop()
	_live.remove_at(best)
	return true

## Plays `id` (UI bus sounds ignore `pos`). `pos` is a sim ground position: only its screen x is used, for the pan.
## Returns whether the limiter accepted it.
func play(id: String, pos := Vector2.INF, pitch_mul := 1.0, db := 0.0) -> bool:
	if clock_override_ms < 0 and ((_dev_silent and not _forced_on) or Engine.time_scale > 1.01):
		return false   # bot / time-scale runs: not even the bookkeeping
	var d: Dictionary = _defs.get(id, {})
	if d.is_empty():
		if not _warned.has(id):
			_warned[id] = true
			push_warning("Audio: unknown sound '%s'" % id)
		return false
	var list: Array = _streams[id]
	if list.is_empty():
		return false
	var now := now_ms()
	var prio: int = d.prio
	if prio < Prio.CRIT and now - int(_last_start.get(id, -100000)) < int(d.gap):
		stats.dropped += 1
		return false
	_purge(now)
	var f := Engine.get_process_frames()
	if f != _frame:
		_frame = f
		_frame_n = 0
	if prio < Prio.HIGH and _frame_n >= FRAME_START_CAP:
		stats.dropped += 1
		return false
	var same := 0
	for e in _live:
		if e.id == id:
			same += 1
	if same >= int(d.voices):
		if prio < Prio.HIGH or not _steal(prio, id):
			stats.dropped += 1
			return false
	if _live.size() >= POOL_SIZE and not _steal(prio):
		stats.dropped += 1
		return false
	_frame_n += 1
	_last_start[id] = now
	var vi := 0
	if list.size() > 1:   # random variant, never the same twice in a row
		vi = randi() % list.size()
		if vi == int(_last_variant.get(id, -1)):
			vi = (vi + 1) % list.size()
		_last_variant[id] = vi
	var stream: AudioStream = list[vi]
	var pitch := pitch_mul * (1.0 + randf_range(-1.0, 1.0) * float(d.pitch))
	var entry := {"id": id, "prio": prio, "start": now, "end": now + int(stream.get_length() / maxf(pitch, 0.1) * 1000.0) + 40, "player": null}
	stats.played += 1
	if _audible():
		var pl: AudioStreamPlayer = null
		for p in _pool:
			if not p.playing:
				pl = p
				break
		if pl:
			pl.stream = stream
			pl.pitch_scale = pitch
			pl.volume_db = float(d.db) + db + randf_range(-1.0, 1.0) * float(d.vol)
			pl.bus = StringName(_pan_bus(d.bus, pos))
			pl.play()
			entry.player = pl
	_live.append(entry)
	return true

## UI / non-world sound.
func ui(id: String, pitch_mul := 1.0, db := 0.0) -> bool:
	return play(id, Vector2.INF, pitch_mul, db)

func _pan_bus(bus: String, pos: Vector2) -> String:
	if bus != "SFX" or pos == Vector2.INF:
		return bus
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp else null
	if cam == null:
		return bus
	var p3 := Vector3(pos.x, 0.0, pos.y)
	if cam.is_position_behind(p3):
		return bus
	var w := vp.get_visible_rect().size.x
	var x := cam.unproject_position(p3).x / maxf(w, 1.0)
	var q := clampi(roundi((x - 0.5) * 2.0 * 2.0), -2, 2)   # -2..2 over the screen width
	return bus if q == 0 else "SFX_P%d" % q

# ---------------------------------------------------------------------------------------- spell routing

var _tag_cache: Dictionary = {}

## Sound tags of a spell: base spells give their own kind; a fusion layers both parents; an evolution keeps its kind
## (and plays a little lower and louder, see _evolved).
func spell_tags(spell_id: String) -> Array:
	if _tag_cache.has(spell_id):
		return _tag_cache[spell_id]
	var out: Array = []
	var d: SpellDef = Sim.spell_def(spell_id) if Sim else null
	if d:
		if d.fusion_parents.size() > 0:
			for pid in d.fusion_parents:
				var pd: SpellDef = Sim.spell_def(pid)
				if pd and int(pd.kind) < KIND_TAGS.size() and not out.has(KIND_TAGS[int(pd.kind)]):
					out.append(KIND_TAGS[int(pd.kind)])
		if out.is_empty() and int(d.kind) < KIND_TAGS.size():
			out.append(KIND_TAGS[int(d.kind)])
	_tag_cache[spell_id] = out
	return out

func _evolved(spell_id: String) -> bool:
	var d: SpellDef = Sim.spell_def(spell_id)
	return d != null and d.evolves_from != ""

func spell_sound(prefix: String, spell_id: String, pos: Vector2) -> void:
	var tags := spell_tags(spell_id)
	var evo := _evolved(spell_id)
	for i in mini(tags.size(), 2):
		var id: String = prefix + str(tags[i])
		if _defs.has(id):
			play(id, pos, 0.9 if evo else 1.0, (-4.0 if i > 0 else 0.0) + (1.0 if evo else 0.0))
	if evo and prefix == "cast_":
		play("cast_evo", pos)   # evolutions: the parent sounds, lower, plus a low thump

# ---------------------------------------------------------------------------------------- event hooks

func _connect_sim() -> void:
	Sim.fx_event.connect(_on_fx_event)
	Sim.bolt_cast.connect(func(p, _d, s, _l): spell_sound("cast_", s, p))
	Sim.thorn_cast.connect(func(p, _d, s, _l): spell_sound("cast_", s, p))
	Sim.fireball_cast.connect(func(p, _d, s, _l): spell_sound("cast_", s, p))
	Sim.glaive_cast.connect(func(p, _d, s, _l): spell_sound("cast_", s, p))
	Sim.beam_cast.connect(func(p, _d, _len, _w, _du, s, _l): spell_sound("cast_", s, p))
	Sim.nova_cast.connect(func(p, _r, s, _l): spell_sound("cast_", s, p))
	Sim.echo_cast.connect(func(p): play("cast_orbit", p))
	Sim.player_blink.connect(_on_player_blink)   # also fires on a co-op client (host event)
	Sim.projectile_hit.connect(func(p, s, _l): spell_sound("hit_", s, p))
	Sim.orbit_hit.connect(func(p, s, _l): spell_sound("hit_", s, p))
	Sim.glaive_hit.connect(func(p, s, _l): spell_sound("hit_", s, p))
	Sim.fireball_land.connect(_on_fireball_land)
	Sim.chain_arc.connect(_on_chain_arc)
	Sim.thorn_spike.connect(func(p, _r, s, _l): play("hit_thorn", p))
	Sim.enemy_damaged.connect(_on_enemy_damaged)
	Sim.enemy_died.connect(func(p, _t, elite): play("enemy_die_elite" if elite else "enemy_die", p))
	Sim.xp_collected.connect(_on_xp)
	Sim.gold_collected.connect(func(p, _a): play("pickup_soft", p))
	Sim.pickup_collected.connect(_on_pickup)
	Sim.bomb_blast.connect(func(p, _r): play("bomb", p))
	Sim.freeze_started.connect(func(_d): play("freeze"))
	Sim.player_leveled.connect(func(pid, _p): play("levelup", Vector2.INF, 1.0, 0.0 if pid == Sim.local_player_id else -8.0))
	Sim.pick_taken.connect(func(_pid, _k, _c): ui("card_select"))
	Sim.spell_gained.connect(func(pid, _p, _s): play("spell_gained", Vector2.INF, 1.0, 0.0 if pid == Sim.local_player_id else -6.0))
	Sim.spell_fused.connect(func(_pid, _p, _r, _par): play("fusion"))
	Sim.spell_evolved.connect(func(_pid, _p, _r, _f): play("evolution"))
	Sim.chest_opened.connect(_on_chest_opened)
	Sim.chest_bought.connect(func(_p, _c): ui("ui_buy"))
	Sim.player_hurt.connect(_on_player_hurt)
	Sim.player_downed.connect(func(pid, _p): play("downed", Vector2.INF, 1.0, 0.0 if pid == Sim.local_player_id else -6.0))
	Sim.player_revived.connect(func(pid, _p): play("revive", Vector2.INF, 1.0, 0.0 if pid == Sim.local_player_id else -6.0))
	Sim.player_bled_out.connect(func(_pid, _p): play("bled_out"))
	Sim.second_wind.connect(func(_pid, _p): play("second_wind"))
	Sim.hazard_fired.connect(_on_hazard)
	Sim.boss_phase.connect(func(_ph, p): play("boss_phase", p))
	Sim.boss_defeated.connect(func(_p): play("boss_defeated"))
	Sim.shrine_charged.connect(func(_i, p, _pid): play("shrine", p))
	Sim.curse_shrine_taken.connect(func(_i, p, _pid, _r): play("curse", p))
	# Summoning altars reuse existing cues (no new sample): the wave warning when the summon starts, a pitched phase hit when it lands.
	Sim.altar_started.connect(func(_i, p, _t): play("wave_warn", p))
	Sim.altar_summoned.connect(func(_i, p, t): play("boss_phase", p, 1.25 if t == 0 else 0.9))
	Sim.objective_started.connect(func(_k, _p): play("obj_start"))
	Sim.objective_succeeded.connect(func(_k, _p): play("obj_win"))
	Sim.objective_failed.connect(func(_k, _p, _r): play("obj_fail"))
	Sim.final_pressure_started.connect(func(): play("boss_warn"))
	Sim.objective_beat.connect(_on_objective_beat)   # the new objectives (seal, brazier, orb, shard) reuse existing cues, pitched
	# Map events reuse existing cues (no new sample): a rush opens with the coin shower; the goblin kill gets the chest fanfare,
	# its escape the objective-failed cue; its portal a low phase hit. The goblin appearing is covered by the elite-spawn scan.
	Sim.map_event_started.connect(func(k, _p, _d): if k == MapEventManager.Kind.GOLD_RUSH: play("coin_shower"))
	Sim.map_event_ended.connect(func(k, p, o): if k == MapEventManager.Kind.TREASURE_GOBLIN: play("obj_win" if o == MapEventManager.Outcome.KILLED else "obj_fail", p))
	Sim.enemy_burst.connect(func(p, k, _s): if k == EnemyManager.BURST_PORTAL: play("boss_phase", p, 0.8))
	Sim.run_ended.connect(_on_run_ended)
	Sim.run_restarted.connect(_on_run_restarted)

## Blink Pearl: a soft swish at the start point and a small pop at the landing; other wizards' blinks are 6 dB quieter.
func _on_player_blink(pid: int, from: Vector2, to: Vector2) -> void:
	var db := 0.0 if pid == Sim.local_player_id else -6.0
	play("blink", from, 1.5, db)
	play("blink_pop", to, 1.3, db)

## Sounds of the 2026-12-18 base spells (their events come through Sim.fx_event, on a client too). Other fx names are silent.
func _on_fx_event(fx: String, pos: Vector2, _dir: Vector2, _size: float, time: float, _spell: String, _level: int) -> void:
	match fx:
		"tentacle":   # the slap lands `time` seconds after the tentacle rises
			get_tree().create_timer(maxf(time, 0.01)).timeout.connect(func():
				play("cast_tentacle", pos, 0.7)
				play("fx_thud", pos, 0.6))
		"garlic_tick": play("cast_garlic", pos, 0.85)
		"mark": play("cast_blasts", pos, 1.5)
		"mark_pop": play("fx_boom", pos, 1.1)
		"bomb_throw": play("cast_megabomb", pos, 0.6)
		"bomb_blast":
			play("bomb", pos, 0.85)
			play("fx_boom", pos, 0.6)
		"trap_set": play("cast_traps", pos, 1.5)
		"trap_burst":
			play("cast_traps", pos, 0.8)
			play("cast_timebomb", pos, 0.6)
		"timebomb_stick": play("cast_timebomb", pos, 1.7)
		"timebomb_pop":
			play("fx_boom", pos, 0.9)
			play("bomb", pos, 1.25, -6.0)

## Beats of the 2026-12-18 objectives. No new samples: pitched copies of the shrine, pick-up and phase cues.
func _on_objective_beat(pos: Vector2, what: String, idx: int) -> void:
	match what:
		"seal": play("shrine", pos)
		"lit": play("spell_gained", pos, 0.9 + 0.12 * idx)   # each brazier a step higher than the last
		"flash": play("pickup_soft", pos, 1.0 + 0.18 * idx)    # the sequence shown at the start and after a reset
		"reset": play("boss_phase", pos, 0.7)
		"pickup": play("spell_gained", pos, 1.3)
		"drop": play("haz_boss", pos, 0.8)
		"shard": play("spell_gained", pos, 1.1 + 0.05 * idx)
		"deliver": play("obj_win", pos)

func _late_connect() -> void:
	get_tree().node_added.connect(_on_node_added)
	if has_node("/root/Net"):
		Net.lobby_changed.connect(_on_lobby_changed)

func _on_fireball_land(p: Vector2, _r: float, _t: float, s: String, _l: int) -> void:
	if spell_tags(s).has("fireball"):
		spell_sound("hit_", s, p)

func _on_chain_arc(_f: Vector2, to: Vector2, s: String, _l: int) -> void:
	if spell_tags(s).has("chain"):
		spell_sound("cast_", s, to)

func _on_chest_opened(pid: int, _items: Array, _source: String) -> void:
	if pid == Sim.local_player_id:
		ui("chest_open")

func _on_enemy_damaged(pos: Vector2, _amount: float, _crit: bool, _spell: String, _owner: int) -> void:
	play("enemy_hit", pos)

## Gold and XP share one soft sound (same sample, same pitch), rate-limited by its def.
func _on_xp(pos: Vector2, _amount: int, _big: bool) -> void:
	play("pickup_soft", pos)

func _on_pickup(kind: String, pos: Vector2, _pid: int) -> void:
	match kind:
		"food": play("heal", pos)
		_: pass   # magnet is routine; bomb / freeze have their own sounds

func _on_player_hurt(pid: int, _amount: float, _dir: Vector2) -> void:
	var local := pid == Sim.local_player_id
	var p: PlayerState = Sim.players.get(pid)
	play("player_hurt", p.pos if p else Vector2.INF, 1.0, 0.0 if local else -7.0)

func _on_hazard(kind: int, pos: Vector2, _radius: float, style: int, _dir: Vector2, _len: float) -> void:
	if kind != HazardManager.Kind.LINE and style == HazardManager.Style.BOSS:   # only boss impacts; ordinary hazards are silent
		play("haz_boss", pos)

func _on_run_ended(state: int) -> void:
	_was_running = false
	if state == Sim.RunState.VICTORY:
		music_stop(1.2)
		get_tree().create_timer(0.6, true, false, true).timeout.connect(func(): stinger("stinger_win"))
	else:
		play("player_death")
		music_stop(0.8)
		get_tree().create_timer(1.0, true, false, true).timeout.connect(func(): stinger("stinger_defeat"))

func _on_run_restarted() -> void:
	_elites = 0
	_boss_alive = false
	_was_running = false
	stop_stinger()

# --- co-op lobby
func _on_lobby_changed() -> void:
	var n := Net.roster.size()
	var ready_n := 0
	for e in Net.roster:
		if e is Dictionary and bool(e.get("ready", false)):
			ready_n += 1
	if n > _roster_n:
		ui("lobby_join")
	elif n < _roster_n:
		ui("lobby_leave")
	elif ready_n > _roster_ready:
		ui("lobby_ready")
	_roster_n = n
	_roster_ready = ready_n

# --- waves (the director is rebuilt for every run)
func _hook_waves() -> void:
	if Sim.waves == null or Sim.waves == _waves_ref:
		return
	_waves_ref = Sim.waves
	_waves_ref.encircle_warning.connect(func(_s): play("wave_warn"))
	_waves_ref.swarm_spawned.connect(func(_c, _d): play("wave_warn"))
	_waves_ref.shade_spawned.connect(func(p): play("elite_spawn", p))

# ---------------------------------------------------------------------------------------- UI hooking

func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		var b: BaseButton = n
		b.pressed.connect(_btn_press.bind(b))
	elif n is CardView:
		n.picked.connect(func(_i): ui("card_select"))

func _btn_press(b: BaseButton) -> void:
	if b.has_meta("silent"):
		return
	var t := ""
	if b is Button:
		t = (b as Button).text.to_upper()
	if t in ["BACK", "CLOSE", "CANCEL", "LEAVE", "NO"] or t.begins_with("BACK") or t.begins_with("CLOSE"):
		ui("ui_back")
	elif b is CheckButton or b is CheckBox or (b is Button and b.toggle_mode):
		ui("ui_toggle")
	else:
		ui("ui_click")

func _input(e: InputEvent) -> void:
	# M mutes / unmutes everything (not while typing in a text field)
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_M \
			and not (get_viewport().gui_get_focus_owner() is LineEdit):
		GameSettings.muted = not GameSettings.muted
		apply_settings()
		GameSettings.save_settings()

# ---------------------------------------------------------------------------------------- loot reel cues
## For scenes/ui/chest_panel.gd (see docs/DECISIONS.md "Audio"): speed 0..1 is LootReel.ticked's speed.

## One tick per cell crossing the payline. Pitch rises as the reel slows (speed 1 -> 0.85, speed 0 -> 1.6).
func reel_tick(speed: float) -> void:
	ui("reel_tick", lerpf(1.6, 0.85, clampf(speed, 0.0, 1.0)))

## A reel stopped: the thunk, heavier with the tier (0 common .. 3 legendary).
func reel_stop(tier: int) -> void:
	ui("reel_thunk", 1.0 - 0.06 * tier, 0.0 + 1.0 * tier)

## All reels landed: the rarity fanfare (0 common .. 3 legendary).
func reel_fanfare(tier: int) -> void:
	ui("fanfare_%d" % clampi(tier, 0, 3))

func coin_shower() -> void:
	ui("coin_shower")

## A chest with several items (2+): a rising run of confirm chimes and thunks, one per item, then the big fanfare and the coin shower under
## the reel's own tier fanfare. Built from the sounds that exist (no new samples).
func chest_multi(items: int) -> void:
	var n := clampi(items, 2, 5)
	for k in n:
		get_tree().create_timer(0.11 * k).timeout.connect(func():
			ui("ui_confirm", 1.0 + 0.14 * k)
			ui("reel_thunk", 1.1 + 0.05 * k, 1.0 + 0.4 * k))
	get_tree().create_timer(0.11 * n + 0.05).timeout.connect(func():
		ui("fanfare_3", 1.0 + 0.04 * n, -2.0)
		ui("coin_shower"))

# ---------------------------------------------------------------------------------------- music

func _track_path(name: String) -> String:
	return MUSIC_DIR + name + ".ogg"

func music(name: String, fade := 1.4) -> void:
	if name == _music_name:
		return
	_music_name = name
	if _forced_on:
		print("AUDIO music -> '%s'" % name)
	if _mus.is_empty():
		return
	# fade the current deck out, bring the other one in
	var old := _mus_cur
	if old >= 0:
		_mus_target[old] = 0.0
		_mus_rate[old] = 1.0 / maxf(fade, 0.05)
	if name == "":
		_mus_cur = -1
		return
	var nd := 0 if old != 0 else 1
	var st: AudioStream = load(_track_path(name))
	if st == null:
		return
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	_mus[nd].stream = st
	_mus_name[nd] = name
	_mus_amp[nd] = 0.0
	_mus_target[nd] = 1.0
	_mus_rate[nd] = 1.0 / maxf(fade, 0.05)
	_mus_cur = nd
	if _audible():
		_mus[nd].volume_db = SILENT_DB
		_mus[nd].play()

func music_stop(fade := 1.2) -> void:
	music("", fade)

func stinger(name: String) -> void:
	if _stinger == null or not _audible():
		return
	var st: AudioStream = load(_track_path(name))
	if st == null:
		return
	_stinger.stream = st
	_stinger.volume_db = MUSIC_DB.get(name, 0.0) + 3.0
	_stinger.play()

func stop_stinger() -> void:
	if _stinger:
		_stinger.stop()

func current_music() -> String:
	return _music_name

func _process(delta: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := minf(float(us - _last_us) / 1000000.0, 0.25)   # real time, so fades survive pauses and time scale
	_last_us = us
	_poll_t += dt
	if _poll_t >= 0.1:
		_poll(_poll_t)
		_poll_t = 0.0
	# duck: lowpass + dip while a card / pick / chest screen or the pause menu is up
	var paused := get_tree().paused
	var cards: bool = Sim.paused_for_levelup
	_duck_target = 1.0 if paused else (0.6 if cards else 0.0)
	_duck = move_toward(_duck, _duck_target, dt * 3.0)
	if _lp:
		_lp.cutoff_hz = lerpf(20500.0, 900.0, pow(_duck, 0.6))
	for i in _mus.size():
		_mus_amp[i] = move_toward(_mus_amp[i], _mus_target[i], dt * _mus_rate[i])
		var p := _mus[i]
		if p.playing or _mus_amp[i] > 0.0:
			if _mus_amp[i] <= 0.0 and _mus_target[i] <= 0.0:
				p.stop()
				continue
			p.volume_db = (linear_to_db(maxf(_mus_amp[i], 0.0001)) + float(MUSIC_DB.get(_mus_name[i], 0.0))
				- 5.0 * _duck)

## ~10 Hz: which music, boss / elite arrivals, the low-HP heartbeat.
func _poll(dt: float) -> void:
	_hook_waves()
	var scene := get_tree().current_scene
	var sp := scene.scene_file_path if scene else ""
	var want := _music_name   # other scenes (tests, viewers) keep whatever is playing
	var in_run := sp.ends_with("/main.tscn")
	if sp.ends_with("/main_menu.tscn"):
		want = "menu_uku"
	elif in_run:
		if Sim.run_state == Sim.RunState.RUNNING:
			var pre := _boss_alive
			_scan_enemies()
			want = "boss" if _boss_alive else MAP_TRACKS.get(Sim.map_id, "run_park")
			if _boss_alive and not pre:
				play("boss_spawn")
			_was_running = true
			_heartbeat(dt)
		else:
			want = _music_name   # the run is over: leave it to the stinger / fade
			return
	if want != _music_name:
		music(want, 1.6 if in_run else 1.2)

func _scan_enemies() -> void:
	var en: EnemyManager = Sim.enemies
	if en == null:
		return
	var n_elite := 0
	var boss := false
	for i in en.count:
		if en.hp[i] > 0.0:
			var k := en.elite[i]
			if k == 2:
				boss = true
			elif k == 1:
				n_elite += 1
	if n_elite > _elites and _elites >= 0 and _was_running:
		play("elite_spawn")
	_elites = n_elite
	_boss_alive = boss

func _heartbeat(dt: float) -> void:
	var pl: PlayerState = Sim.players.get(Sim.local_player_id)
	if pl == null or not pl.alive or pl.downed or pl.max_hp <= 0.0:
		return
	var frac := pl.hp / pl.max_hp
	if frac > 0.3:
		_hb_t = 0.0
		return
	_hb_t -= dt
	if _hb_t <= 0.0:
		_hb_t = lerpf(0.55, 0.95, clampf(frac / 0.3, 0.0, 1.0))
		play("heartbeat", Vector2.INF, 1.0, -2.0 * clampf(frac / 0.3, 0.0, 1.0))
