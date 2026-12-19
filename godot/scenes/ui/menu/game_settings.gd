extends Node
## Autoload "GameSettings": loads, applies and saves user settings (user://settings.cfg).
## Applied once on startup; the settings panel edits it through set_* + apply() + save().

signal changed

const PATH := "user://settings.cfg"
const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const DEFAULT_SIZE := Vector2i(1280, 720)
const DEFAULT_VOLUME := 0.7
const DEFAULT_MUSIC_VOLUME := 0.7
const DEFAULT_SFX_VOLUME := 0.8
const TITLEBAR_ALLOWANCE := 48 # window decorations eat into the usable screen height

var window_size := DEFAULT_SIZE
var fullscreen := false
var volume := DEFAULT_VOLUME # 0..1 linear, drives the Master bus
var music_volume := DEFAULT_MUSIC_VOLUME # 0..1, the Music bus (core/audio.gd)
var sfx_volume := DEFAULT_SFX_VOLUME     # 0..1, the SFX and UI buses
var muted := false                       # mutes Master without losing the slider values
var damage_numbers := true  # floating damage numbers (scenes/damage_numbers.gd)
const JUICE := preload("res://content/juice_config.tres")
var shake_strength: float = JUICE.shake_default   # camera shake on hits, bombs and big blasts: 0..1 of the old full strength (Settings slider; 0 = off)
var hit_stop := true        # 2-3 frame freeze on elite kills, boss hits and player hits
var spell_previews := true  # looping clip of the focused spell beside the level-up cards and in the Grimoire (scenes/ui/preview_stage.gd)
var graphics_low := OS.has_feature("android") or OS.has_feature("ios") # Graphics: LOW preset (core/graphics_preset.gd); default on phones
var intro_enabled := true   # opening cutscene at launch (scenes/intro/intro.gd; --intro forces it, --no-intro suppresses it)
var pad_deadzone := 0.2    # left-stick dead zone for walking and menu navigation (Settings > Controller; core/pad.gd)
var pad_vibration := false # light rumble on a hit, a boss arriving and a landing slam (off until the player turns it on)
var tips_enabled := true   # first-run tip cards (core/tips.gd)
var tips_seen: Array = []   # ids of tips already shown (never shown again until "Reset tips")
var player_name := "" # co-op display name (PlayerName.clean, max 16); a random "Player123" until the player picks one
var wizard := WizardDef.DEFAULT_ID # last wizard picked on the select screen (WizardDef id)

var map := Sim.DEFAULT_MAP # last map picked (Sim.MAP_PATHS key)

func _ready() -> void:
	add_child(KbdNav.new())   # WASD / Space menu navigation + held-key guard (core/kbd_nav.gd)
	var had_file := load_settings()
	if player_name == "":
		player_name = PlayerName.random_default()
		if had_file:
			save_settings() # keep the generated name stable from the next launch on
	for a in OS.get_cmdline_user_args(): # dev: --wizard=kiln plays that wizard (not saved unless a pick is made)
		if a.begins_with("--wizard=") and WizardDef.has_id(a.substr(9)):
			wizard = a.substr(9)
		elif a.begins_with("--name=") and PlayerName.clean(a.substr(7)) != "": # dev: co-op name for this run (not saved)
			player_name = PlayerName.clean(a.substr(7))
		elif a.begins_with("--map=") and Sim.MAP_PATHS.has(a.substr(6)):
			map = a.substr(6)
		elif a.begins_with("--win=") and a.substr(6).contains("x"): # dev: window size for this run (not saved), e.g. --win=1280x720
			var wh := a.substr(6).split("x")
			window_size = Vector2i(int(wh[0]), int(wh[1]))
		elif a == "--gfx=low" or a == "--gfx=high": # dev: force the graphics preset (not saved)
			graphics_low = a == "--gfx=low"
	apply(had_file) # no saved file: leave the project's default window untouched

## Remembers the wizard picked on the select screen.
func set_wizard(id: String) -> void:
	if WizardDef.has_id(id):
		wizard = id
		save_settings()

## The co-op name (saved; sent to the lobby when a session is active).
func set_player_name(n: String) -> void:
	var c := PlayerName.clean(n)
	if c == "":
		return
	player_name = c
	save_settings()
	Net.name_changed()

func set_map(id: String) -> void:
	if Sim.MAP_PATHS.has(id):
		map = id
		save_settings()

## The saved shake strength, 0..1. New saves hold a number; older ones hold the on / off toggle ("screen_shake": off = 0, on = the new default).
static func shake_from_config(cfg: ConfigFile) -> float:
	if cfg.has_section_key("juice", "shake_strength"):
		return clampf(float(cfg.get_value("juice", "shake_strength", JUICE.shake_default)), 0.0, 1.0)
	return JUICE.shake_default if bool(cfg.get_value("juice", "screen_shake", true)) else 0.0

## Returns true if a settings file existed.
func load_settings() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return false
	window_size = Vector2i(int(cfg.get_value("display", "width", DEFAULT_SIZE.x)),
		int(cfg.get_value("display", "height", DEFAULT_SIZE.y)))
	fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	volume = clampf(float(cfg.get_value("audio", "master", DEFAULT_VOLUME)), 0.0, 1.0)
	music_volume = clampf(float(cfg.get_value("audio", "music", DEFAULT_MUSIC_VOLUME)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", DEFAULT_SFX_VOLUME)), 0.0, 1.0)
	muted = bool(cfg.get_value("audio", "muted", false))
	damage_numbers = bool(cfg.get_value("juice", "damage_numbers", true))
	shake_strength = shake_from_config(cfg)
	hit_stop = bool(cfg.get_value("juice", "hit_stop", true))
	spell_previews = bool(cfg.get_value("juice", "spell_previews", true))
	graphics_low = str(cfg.get_value("display", "graphics", "low" if graphics_low else "high")) == "low"
	intro_enabled = bool(cfg.get_value("game", "intro", true))
	pad_deadzone = clampf(float(cfg.get_value("controller", "deadzone", 0.2)), 0.05, 0.6)
	pad_vibration = bool(cfg.get_value("controller", "vibration", false))
	tips_enabled = bool(cfg.get_value("tips", "enabled", true))
	tips_seen = Array(cfg.get_value("tips", "seen", []))
	player_name = PlayerName.clean(str(cfg.get_value("game", "name", "")))
	var w := str(cfg.get_value("game", "wizard", WizardDef.DEFAULT_ID))
	wizard = w if WizardDef.has_id(w) else WizardDef.DEFAULT_ID
	var m := str(cfg.get_value("game", "map", Sim.DEFAULT_MAP))
	map = m if Sim.MAP_PATHS.has(m) else Sim.DEFAULT_MAP
	return true

func save_settings() -> int:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "width", window_size.x)
	cfg.set_value("display", "height", window_size.y)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "graphics", "low" if graphics_low else "high")
	cfg.set_value("audio", "master", volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("game", "intro", intro_enabled)
	cfg.set_value("controller", "deadzone", pad_deadzone)
	cfg.set_value("controller", "vibration", pad_vibration)
	cfg.set_value("tips", "enabled", tips_enabled)
	cfg.set_value("tips", "seen", tips_seen)
	cfg.set_value("game", "name", player_name)
	cfg.set_value("game", "wizard", wizard)
	cfg.set_value("game", "map", map)
	cfg.set_value("juice", "damage_numbers", damage_numbers)
	cfg.set_value("juice", "shake_strength", shake_strength)
	cfg.set_value("juice", "hit_stop", hit_stop)
	cfg.set_value("juice", "spell_previews", spell_previews)
	return cfg.save(PATH)

func apply(touch_window := true) -> void:
	Audio.apply_settings()
	Pad.apply_deadzone()
	if is_inside_tree():
		GraphicsPreset.apply(get_tree().root)
	if touch_window and not TouchMode.is_phone():
		_apply_window()
	changed.emit()

static func apply_volume(v: float) -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus, v <= 0.001)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(v, 0.0001)))

func _apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(window_size)
	var screen := DisplayServer.window_get_current_screen()
	var area := DisplayServer.screen_get_usable_rect(screen)
	DisplayServer.window_set_position(area.position + (area.size - window_size) / 2 \
		- Vector2i(0, TITLEBAR_ALLOWANCE / 3))

## Common 16:9 sizes that fit the current screen (always at least one entry).
func available_sizes() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if DisplayServer.get_name() != "headless":
		var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
		for s in SIZES:
			if s.x <= usable.x and s.y + TITLEBAR_ALLOWANCE <= usable.y:
				out.append(s)
	if out.is_empty():
		out.append(DEFAULT_SIZE)
	return out
