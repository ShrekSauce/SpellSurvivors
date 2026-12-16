class_name MainMenu
extends Node
## Main menu: arena backdrop with an idling wizard on a pedestal, logo and button column.
## Stand-alone (PLAY changes scene to main.tscn). Dev flags (after `--`):
##   --shot=<path>   save a screenshot and quit (add --settings to shoot the settings panel)
##   --settings      open the settings panel at start
##   --mapselect     open the map pick (the step after the wizard select)
##   --select        open the "Choose your wizard" screen at start (PLAY does this)
##   --wizard=ID     pretend this wizard was the last pick (orbit|kiln|rime|clover)
##   --settings-set=WxH,fs,vol   e.g. 1600x900,0,0.4: set + save settings, then quit
##   --host / --join=<code|ip>   open the co-op lobby right away (see net/net.gd for the other net flags)
##   --lobbyshot=<png>  save a screenshot of the lobby once three players are in it, then quit
## Always prints "SETTINGS loaded ..." at start.

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const GAME_SCENE := "res://scenes/main.tscn"
const INK := Color("#222222")
## World position (park) of the pedestal; the camera sits just south-west of it, looking north.
const ANCHOR := Vector3(8.0, 0.0, 4.0)
const VERSION := "v0.1 · M1"

## Override for the pedestal hero: a scene whose origin is at the feet, facing -Z. Null = the model of the
## last-picked wizard (GameSettings.wizard).
@export var hero_scene: PackedScene
const HERO_SCALE := 1.9

var _hero: Node3D
var _hero_anim: WizardAnim
var _pedestal: Node3D
var _ui_layer: CanvasLayer
var _select: WizardSelect
var _hero_t := 0.0
var _camera: Camera3D
var _play: LiftButton
var _multi: LiftButton
var _settings_btn: LiftButton
var _quit: LiftButton
var _buttons: Array[LiftButton] = []
var _panel: SettingsPanel
var _lobby: LobbyPanel
var _map_select: MapSelect
var _select_for_lobby := false
var _map_for_lobby := false
static var _net_flags_used := false

## Game dev flags (see scenes/main.gd). If any is present the menu is skipped, so
## `godot --path . -- --stress=500` still works. --shot / --settings / --settings-set stay the menu's own.
const GAME_FLAGS := ["--stress", "--time", "--uitest", "--endtest", "--pausetest", "--time-scale",
	"--skip-to", "--seed", "--kitebot", "--legacy", "--showcase", "--shot-warn", "--force-ring",
	"--god", "--autopick", "--overview", "--debug-map", "--stucktest", "--at", "--still", "--pacetest", "--pace-walk-only", "--spells", "--spell-level", "--shot-on", "--lineup", "--boss", "--cam-dist", "--fuse", "--evolve", "--fusion-odds", "--grimoire", "--loadout", "--tomes", "--spawn", "--king", "--hazard", "--nowaves", "--stress-hazards", "--armed", "--wavetest", "--vfxbench", "--map", "--bot"]

func _ready() -> void:
	var net_dev := (Net.host_flag or Net.join_target != "") and not _net_flags_used
	if _has_game_flags() and not net_dev and not Net.is_active():
		# Dev run: go straight into the game (main.gd reads the same user args).
		Sim.start_run(randi())
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		return
	Sim.map_id = "park" # the menu backdrop is the park whatever --map / the last pick says (the pick is applied at run start)
	Sim.enter_idle() # fresh sim, frozen while the menu shows; also resets Engine.time_scale
	_build_world()
	_build_ui()
	var shot := ""
	var open_settings := false
	var open_select := false
	var open_map := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a == "--settings":
			open_settings = true
		elif a == "--select":
			open_select = true
		elif a == "--mapselect":
			open_map = true
		elif a.begins_with("--settings-set="):
			_set_and_quit(a.substr(15))
			return
	print("SETTINGS loaded size=%s fullscreen=%s volume=%.2f bus_db=%.2f" % [
		GameSettings.window_size, GameSettings.fullscreen, GameSettings.volume,
		AudioServer.get_bus_volume_db(0)])
	if net_dev:
		_net_flags_used = true
		_open_lobby()
		var err := Net.host() if Net.host_flag else Net.join(Net.join_target)
		if err != "":
			_lobby.show_message(err)
	elif Net.is_active():
		_open_lobby()   # back from a co-op run (PLAY AGAIN)
	elif Net.last_message != "":
		_open_lobby()
		_lobby.show_message(Net.last_message)
		Net.last_message = ""
	elif open_settings:
		_open_settings()
	elif open_select:
		_on_play()
	elif open_map:
		_on_play()
		_on_start_run(GameSettings.wizard)
	else:
		_play.grab()
	if shot != "":
		_shot(shot)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lobbyshot="):
			_lobby_shot(a.substr(12))

static func _has_game_flags() -> bool:
	for a in OS.get_cmdline_user_args():
		if GAME_FLAGS.has(a.get_slice("=", 0)):
			return true
	return false

func _process(delta: float) -> void:
	_hero_t += delta
	if _hero:
		_hero.position.y = 0.34 + sin(_hero_t * 1.6) * 0.07
		_hero.rotation.y = PI - 0.33 + sin(_hero_t * 0.55) * 0.45 # PI - 0.33 faces the camera
		if _hero_anim:
			_hero_anim.update(delta, 0.0)

# --- 3D backdrop (lit like scenes/arena.gd; the scenery is ParkMap) -----------------------------------------------

func _build_world() -> void:
	var world := Node3D.new()
	add_child(world)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.4, 0.75)
	sky_mat.sky_horizon_color = Color(0.85, 0.75, 0.8)
	sky_mat.ground_horizon_color = Color(0.7, 0.65, 0.7)
	sky_mat.ground_bottom_color = Color(0.3, 0.3, 0.4)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.7, 0.8)
	env.fog_density = 0.008
	env.fog_sky_affect = 0.4
	env.ssao_enabled = true
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.directional_shadow_max_distance = 80.0
	world.add_child(sun)

	# The park itself is the backdrop; the hero's pedestal stands in a nice corner of it.
	world.add_child(ParkMap.new())

	var pedestal := Node3D.new()
	world.add_child(pedestal)
	_pedestal = pedestal
	pedestal.position = ANCHOR + Vector3(1.6, 0, 0)
	var stone := _mat(Color(0.79, 0.76, 0.84))
	_add_mesh(_cyl(1.55, 1.7, 0.18), _mat(Color(0.55, 0.55, 0.62)), Vector3(0, 0.09, 0), pedestal)
	_add_mesh(_cyl(1.3, 1.4, 0.2), stone, Vector3(0, 0.28, 0), pedestal)
	_hero = _make_hero()
	pedestal.add_child(_hero)

	_camera = Camera3D.new()
	_camera.fov = 33.0
	world.add_child(_camera)
	_camera.position = ANCHOR + Vector3(-1.2, 2.5, 8.2)
	_camera.look_at(ANCHOR + Vector3(-0.3, 1.5, 0.0))

func _make_hero() -> Node3D:
	var scene := hero_scene if hero_scene else WizardDef.by_id(GameSettings.wizard).model_scene
	var h := scene.instantiate() as Node3D
	h.scale = Vector3.ONE * HERO_SCALE
	h.position.y = 0.34
	_hero_anim = WizardAnim.new(h)
	_hero_anim.showoff_every = 8.0
	return h

## Swaps the pedestal hero for the model of the current pick.
func _refresh_hero() -> void:
	if _hero:
		_hero.queue_free()
	_hero = _make_hero()
	_pedestal.add_child(_hero)

func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	return c

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m

func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

# --- UI -------------------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui_layer = layer
	var root := Control.new()
	root.theme = THEME
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	TouchMode.apply_safe(root)

	# Dark fade from the left edge.
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.4, 0.72])
	grad.colors = PackedColorArray([Color(0.06, 0.07, 0.16, 0.82), Color(0.08, 0.09, 0.18, 0.55), Color(0.08, 0.09, 0.18, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	var shade := TextureRect.new()
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)

	var logo := Label.new()
	logo.text = "SPELL\nSURVIVORS"
	logo.position = Vector2(76, 50)
	logo.add_theme_font_size_override("font_size", 84)
	logo.add_theme_color_override("font_color", Color.WHITE)
	logo.add_theme_color_override("font_outline_color", INK)
	logo.add_theme_constant_override("outline_size", 22)
	logo.add_theme_color_override("font_shadow_color", INK)
	logo.add_theme_constant_override("shadow_offset_y", 9)
	logo.add_theme_constant_override("line_spacing", -14)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(logo)

	var col := VBoxContainer.new()
	col.position = Vector2(86, 330)
	col.add_theme_constant_override("separation", 18)
	root.add_child(col)
	var w := 340.0
	_play = LiftButton.new().setup("▶  PLAY", "ChunkyButtonGo", Vector2(w, 74), 40)
	_multi = LiftButton.new().setup("MULTIPLAYER", "ChunkyButton", Vector2(w, 60), 28)
	_settings_btn = LiftButton.new().setup("SETTINGS", "ChunkyButton", Vector2(w, 60), 28)
	_quit = LiftButton.new().setup("QUIT", "ChunkyButton", Vector2(w, 60), 28)
	for b in [_play, _multi, _settings_btn, _quit]:
		col.add_child(b)
	_buttons = [_play, _multi, _settings_btn, _quit]
	_play.pressed.connect(_on_play)
	_multi.pressed.connect(_open_lobby)
	_settings_btn.pressed.connect(_open_settings)
	_quit.pressed.connect(func(): get_tree().quit())
	# Keep focus on the column: no wrapping off the ends.
	_play.button.focus_neighbor_top = _play.button.get_path()
	_quit.button.focus_neighbor_bottom = _quit.button.get_path()
	for b in _buttons:
		b.button.focus_neighbor_left = b.button.get_path()
		b.button.focus_neighbor_right = b.button.get_path()

	var ver := Label.new()
	ver.text = VERSION
	ver.theme_type_variation = "DevLabel"
	ver.add_theme_font_size_override("font_size", 18)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver.offset_left = -200
	ver.offset_top = -40
	ver.offset_right = -18
	ver.offset_bottom = -12
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.modulate.a = 0.85
	root.add_child(ver)

	_panel = SettingsPanel.new()
	add_child(_panel)
	_panel.closed.connect(_on_settings_closed)
	_select = WizardSelect.new()
	add_child(_select)
	_select.start_run.connect(_on_start_run)
	_select.closed.connect(_on_select_closed)
	_map_select = MapSelect.new()
	add_child(_map_select)
	_map_select.chosen.connect(_on_map_chosen)
	_map_select.closed.connect(_on_map_closed)
	_lobby = LobbyPanel.new()
	add_child(_lobby)
	_lobby.closed.connect(_on_lobby_closed)
	_lobby.change_wizard.connect(_on_lobby_wizard)
	_lobby.change_map.connect(_on_lobby_map)

## PLAY opens the "Choose your wizard" screen (the menu column and the pedestal hero step aside).
func _on_play() -> void:
	_ui_layer.visible = false
	_hero.visible = false
	_pedestal.visible = false
	_select.open(GameSettings.wizard)

func _on_select_closed() -> void:
	if _select_for_lobby:
		_select_for_lobby = false
		_refresh_hero()
		_lobby.open()
		return
	GameSettings.set_wizard(_select.selected_id()) # BACK keeps the pick too
	_refresh_hero()
	_pedestal.visible = true
	_ui_layer.visible = true
	_play.grab()

## START RUN: the picked wizard id goes into the player's join data (Arena -> Sim.add_player).
func _on_start_run(wizard_id: String) -> void:
	if _select_for_lobby:
		Net.set_wizard(wizard_id)   # co-op: the pick goes into the lobby roster
		_select.close()
		return
	GameSettings.set_wizard(wizard_id)
	_select.visible = false   # solo: one more step, the map pick (BACK returns to the wizard select)
	_map_select.open(GameSettings.map)

func _on_map_chosen(map_id: String) -> void:
	if _map_for_lobby:
		Net.set_map(map_id)   # co-op: the host's pick goes to everyone through the lobby
		_map_select.close()
		return
	GameSettings.set_map(map_id)
	# Sim is an autoload that keeps ticking in the menu; give the game a fresh run on the picked map.
	Sim.map_id = map_id
	Sim.start_run(randi())
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_map_closed() -> void:
	if _map_for_lobby:
		_map_for_lobby = false
		_lobby.open()
		return
	_select.open(GameSettings.wizard)   # BACK from the map pick

## The lobby's MAP button (host only): the map pick, its big button confirms instead of starting a run.
func _on_lobby_map() -> void:
	_map_for_lobby = true
	_lobby.visible = false
	_map_select.set_go_text("CONFIRM")
	_map_select.open(Net.map_id)

# --- co-op lobby (M2) ----------------------------------------------------------------------

func _open_lobby() -> void:
	_ui_layer.visible = false
	for b in _buttons:
		b.button.focus_mode = Control.FOCUS_NONE
	_lobby.open()

func _on_lobby_closed() -> void:
	for b in _buttons:
		b.button.focus_mode = Control.FOCUS_ALL
	_ui_layer.visible = true
	_multi.grab()

## The lobby's WIZARD button: the normal select screen, its big button confirms instead of starting a run.
func _on_lobby_wizard() -> void:
	_select_for_lobby = true
	_lobby.visible = false
	_select.set_go_text("CONFIRM")
	_select.open(GameSettings.wizard)

func _lobby_shot(path: String) -> void:
	while Net.roster.size() < 3:
		await get_tree().process_frame
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)
	print("SHOT saved ", path)
	Net.leave(false)
	get_tree().quit()

func _open_settings() -> void:
	for b in _buttons:
		b.button.focus_mode = Control.FOCUS_NONE
	_panel.open()

func _on_settings_closed() -> void:
	for b in _buttons:
		b.button.focus_mode = Control.FOCUS_ALL
	_settings_btn.grab()

# --- dev ------------------------------------------------------------------------------------

func _set_and_quit(spec: String) -> void:
	var p := spec.split(",")
	var wh := p[0].split("x")
	GameSettings.window_size = Vector2i(int(wh[0]), int(wh[1]))
	GameSettings.fullscreen = p.size() > 1 and p[1] == "1"
	GameSettings.volume = float(p[2]) if p.size() > 2 else GameSettings.volume
	GameSettings.apply()
	print("SETTINGS saved err=%d size=%s fullscreen=%s volume=%.2f" % [GameSettings.save_settings(),
		GameSettings.window_size, GameSettings.fullscreen, GameSettings.volume])
	get_tree().quit()

func _shot(path: String) -> void:
	for i in 40:
		await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)
	print("SHOT saved ", path)
	get_tree().quit()
