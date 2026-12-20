extends Node
## Spell-preview recorder scene (dev tool, never exported: tools/* is excluded). One run = one clip of ONE spell in the real game.
## Driven by tools/record_spell_clip.py, which adds `--write-movie ... --fixed-fps 30` so the frames are exact whatever the load:
##   godot --path godot --position -10000,-10000 --audio-driver Dummy --resolution 640x360 --write-movie <scratch>/f.png --fixed-fps 30 \
##         res://tools/spell_clip.tscn -- --preview-spell=bolt [--level=4] [--seconds=5] [--warmup=3] [--cam-dist=15]
## It loads the normal main scene (arena, camera, spell renderers), hides every UI layer, gives the wizard only this spell and keeps a
## modest stream of ghouls walking in, then quits after warm-up + clip seconds. The script never writes the real save (test profile).
## Per-spell tuning (level, spawn rate, hp, whether the wizard walks) lives in CFG below: change it and re-record that one clip.

const DEFAULT_LEVEL := 4
const HP_MULT := 3.0   # ghouls have 8 hp: a spell at level 4 would clear the whole stream before it is on screen
const RING := [6.5, 8.5]   # new ghouls appear this far from the wizard (just off the edge of the framed view)
## id -> overrides. level: spell level; walk: scripted walking (trail needs it); rate: enemies spawned per second; alive: top-up cap;
## hp: enemy hp multiplier (the spell must not erase the stream before it reads); ring: [min, max] spawn distance; cam: camera distance;
## cd: the wizard's cooldown multiplier (long-cooldown spells cast a bit more often so the clip always has something in it);
## at_x / at_z: where the wizard stands, relative to the map spawn; enemy: model name.
const CFG := {
	"bolt": {"level": 4, "rate": 1.4, "alive": 10},
	"orbit": {"level": 4, "rate": 1.4, "alive": 12},
	"nova": {"level": 4, "rate": 2.2, "alive": 18, "cd": 0.55, "hp": 6.0, "ring": [3.5, 7.0]},
	"fireball": {"level": 4, "rate": 1.2, "alive": 12, "cd": 0.7},
	"chain_spark": {"level": 5, "rate": 1.6, "alive": 14, "hp": 4.0, "cd": 0.6, "ring": [4.0, 6.5]},
	"thornline": {"level": 4, "rate": 1.6, "alive": 14, "cd": 0.6, "ring": [4.0, 7.0]},
	"spirit_beam": {"level": 4, "rate": 1.6, "alive": 16, "cd": 0.4, "hp": 4.0, "ring": [4.0, 7.0]},
	"moon_glaive": {"level": 4, "rate": 1.6, "alive": 16, "cd": 0.45, "hp": 4.0, "ring": [4.0, 7.0]},
	"tentacle_slap": {"level": 4, "rate": 1.6, "alive": 14, "cd": 0.6, "hp": 4.0, "ring": [3.5, 6.5]},
	"garlic": {"level": 4, "rate": 1.6, "alive": 14},
	"trail": {"level": 4, "rate": 1.8, "alive": 14, "walk": 0.55, "at_x": -3.0, "at_z": -1.0},
	"delayed_blasts": {"level": 4, "rate": 1.4, "alive": 12, "cd": 0.7},
	"mega_bomb": {"level": 4, "rate": 1.6, "alive": 16, "cd": 0.3, "hp": 5.0},
	"traps": {"level": 4, "rate": 1.4, "alive": 12, "walk": 0.55, "at_x": -3.0, "at_z": -1.0},
	"ricochet": {"level": 4, "rate": 1.6, "alive": 16, "cd": 0.7, "hp": 4.0, "ring": [4.0, 7.0]},
	"time_bomb": {"level": 4, "rate": 1.4, "alive": 12, "cd": 0.7},
	"arc_bolt": {"level": 3, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
	"living_conduit": {"level": 3, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
	"prism_pulse": {"level": 3, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
	"thunderclap": {"level": 3, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
	"wildfire_vines": {"level": 3, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
	"storm_comet": {"level": 3, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
	"storm_lord": {"level": 2, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
	"eclipse_glaive": {"level": 2, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
	"starfall_volley": {"level": 2, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
	"cataclysm": {"level": 2, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
	"radiant_lance": {"level": 2, "rate": 1.8, "alive": 16, "cd": 0.4, "hp": 5.0, "ring": [4.0, 7.0]},
}

var _spell_id := "bolt"
var _level := DEFAULT_LEVEL
var _seconds := 5.0
var _warmup := 3.0
var _cam := 12.0
var _cfg := {}
var _rng := RandomNumberGenerator.new()
var _frames := 0
var _total_frames := 0
var _spawn_acc := 0.0
var _ghoul := -1

func _ready() -> void:
	var level_given := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preview-spell="):
			_spell_id = a.substr(16)
		elif a.begins_with("--level="):
			_level = int(a.substr(8))
			level_given = true
		elif a.begins_with("--seconds="):
			_seconds = float(a.substr(10))
		elif a.begins_with("--warmup="):
			_warmup = float(a.substr(9))
		elif a.begins_with("--cam-dist="):
			_cam = float(a.substr(11))
	_cfg = CFG.get(_spell_id, _cfg_for(_spell_id))
	if not level_given:
		_level = int(_cfg.get("level", DEFAULT_LEVEL))
	_cam = float(_cfg.get("cam", _cam))
	_rng.seed = hash(_spell_id) ^ 0x5eed
	Meta.use_test_profile("user://meta_spellclip_scratch.json")   # never the player's real profile
	Meta.unlock_all = true
	GameSettings.wizard = "clover"   # its passive (hp regen) changes nothing about spells
	var main_node: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	# Clean frame: no HUD, no pickers, no tip cards, no vignette. Only the arena (a Node3D) stays visible.
	var arena: Node = null
	for c in main_node.get_children():
		if c.get_script() and String(c.get_script().resource_path).ends_with("scenes/arena.gd"):
			arena = c
		elif "visible" in c:
			c.visible = false
	_setup.call_deferred(arena)

## A fusion / evolution with no CFG line: tools/data/clip_cfg/<id>.json ({"cfg": {...}, "line": "..."}) if it exists (one file per spell,
## so parallel work never edits a shared table), else the CFG of the base spell whose kind it is (a composed spell's delivery is its
## leading parent's kind, so it frames the same way), with a denser crowd.
func _cfg_for(id: String) -> Dictionary:
	var path := "res://tools/data/clip_cfg/%s.json" % id
	if FileAccess.file_exists(path):
		var j = JSON.parse_string(FileAccess.get_file_as_string(path))
		if j is Dictionary and j.has("cfg"):
			return j["cfg"]
	var d := Sim.spell_def(id)
	if d != null:
		for base in Sim.PROGRESSION.spell_pool:
			if base.kind == d.kind and CFG.has(base.id):
				# A composed spell hits harder and its parts happen around its targets: a denser, tougher, closer crowd so
				# they happen on screen (a clip_cfg json overrides all of this).
				var c: Dictionary = CFG[base.id].duplicate()
				c["alive"] = maxi(int(c.get("alive", 12)), 24)
				c["rate"] = maxf(float(c.get("rate", 1.4)), 4.0)
				c["hp"] = float(c.get("hp", HP_MULT)) * 6.0
				if not c.has("walk"):
					c["ring"] = [3.0, 6.0]
				return c
	return {}

func _setup(arena: Node) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	for c in arena.get_children():
		if c is LocalInput:
			c.queue_free()   # nothing but this script drives the wizard
	Sim.drop_enabled = false
	Sim.restart(12345)
	Sim.waves.enabled = false
	Sim.enemies.clear()
	Sim.paused = false
	var pl: PlayerState = Sim.players[0]
	pl.drop_left = 0.0
	pl.hurt_cd = 0.0
	pl.invulnerable = true
	pl.cooldown_mult = float(_cfg.get("cd", 1.0))
	var at: Vector2 = Sim.map.def.spawn + Vector2(float(_cfg.get("at_x", 0.0)), float(_cfg.get("at_z", 0.0)))
	if Sim.map.spawn_ok(at, 1.0):   # an open stretch of grass away from the pond
		pl.pos = at
		pl.prev_pos = at
	var def := Sim.spell_def(_spell_id)
	if def == null:
		push_error("spell_clip: unknown spell id " + _spell_id)
		get_tree().quit(2)
		return
	pl.spells.clear()
	var inst := SpellInstance.new(def)
	inst.level = clampi(_level, 1, def.max_level)
	pl.spells.append(inst)
	for k in Sim.enemies.defs.size():
		if Sim.enemies.defs[k].model_name() == String(_cfg.get("enemy", "ghoul")):
			_ghoul = k
	var rig: CameraRig = arena.rig
	rig.camera.position.z = _cam
	# Start with a crowd already walking in so the first recorded second is not empty.
	for k in int(_cfg.get("alive", 12)):
		_spawn_one(pl.pos, 2.5, _ring()[1])
	Sim.ticked.connect(_on_tick)
	_total_frames = int(round((_warmup + _seconds) * 30.0))   # --fixed-fps 30
	_frames = 0

func _ring() -> Array:
	return _cfg.get("ring", RING)

func _spawn_one(c: Vector2, r_min: float, r_max: float) -> void:
	var ang := _rng.randf() * TAU
	var r := _rng.randf_range(r_min, r_max)
	var p := c + Vector2.from_angle(ang) * r
	var i := Sim.enemies.spawn(_ghoul, p, 0, float(_cfg.get("hp", HP_MULT)), false, ang + PI)

func _on_tick() -> void:
	var pl: PlayerState = Sim.players[0]
	pl.hp = pl.max_hp
	Sim.pickups.count = 0   # no gems, gold or food on the ground: a clean frame
	Sim.progress.xp = 0.0   # ... and no kill may ever level the wizard up (the level-up screen would cover the clip)
	Sim.progress.xp_to_next = 1.0e12
	_spawn_acc += Sim.tick_dt * float(_cfg.get("rate", 1.4))
	while _spawn_acc >= 1.0:
		_spawn_acc -= 1.0
		if Sim.enemies.count < int(_cfg.get("alive", 12)):
			_spawn_one(pl.pos, _ring()[0], _ring()[1])
	if _cfg.has("walk"):   # a slow loop: the trail and the traps need a wizard that moves
		var t := float(Sim.tick) * Sim.tick_dt
		Sim.submit_input(0, InputCommand.make(Vector2(cos(t * 1.5), sin(t * 1.2)) * float(_cfg["walk"]), false))
	else:
		Sim.submit_input(0, InputCommand.make(Vector2.ZERO, false))

func _process(_dt: float) -> void:
	_frames += 1
	if _total_frames <= 0:
		if _frames > 600:   # the setup never finished (a script error somewhere): do not record forever
			push_error("spell_clip: setup did not finish")
			get_tree().quit(3)
		return
	if _frames >= _total_frames:
		print("SPELL_CLIP_DONE ", _spell_id, " frames=", _frames)
		get_tree().quit()
