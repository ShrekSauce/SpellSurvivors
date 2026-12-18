class_name PauseMenu
extends CanvasLayer
## In-game pause menu (Esc / gamepad Start; B also resumes): RESUME, GRIMOIRE, SETTINGS, MAIN MENU. Pauses through the
## sim (Sim.paused), not the scene tree. Won't open over the level-up cards or the end screen.

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const MENU_SCENE := "res://scenes/ui/menu/main_menu.tscn"

var _root: Control
var _resume: LiftButton
var _settings_btn: LiftButton
var _menu_btn: LiftButton
var _grim_btn: LiftButton
var _panel: SettingsPanel
var _grimoire: GrimoirePanel
var _buttons: Array[LiftButton] = []

func _ready() -> void:
	layer = 15 # above the level-up picker (10), below the end screen / settings (20)
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim) # swallows the mouse

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(col)

	var title := PanelContainer.new()
	title.theme_type_variation = "TitlePill"
	title.rotation = deg_to_rad(-2.0)
	title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	title.resized.connect(func(): title.pivot_offset = title.size / 2.0)
	var tl := Label.new()
	tl.text = "PAUSED"
	tl.theme_type_variation = "TitleLabel"
	title.add_child(tl)
	col.add_child(title)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	col.add_child(gap)

	_resume = LiftButton.new().setup("RESUME", "ChunkyButtonGo", Vector2(340, 74), 38)
	_grim_btn = LiftButton.new().setup("GRIMOIRE", "ChunkyButton", Vector2(340, 62), 28)
	_settings_btn = LiftButton.new().setup("SETTINGS", "ChunkyButton", Vector2(340, 62), 28)
	_menu_btn = LiftButton.new().setup("MAIN MENU", "ChunkyButton", Vector2(340, 62), 28)
	_buttons = [_resume, _grim_btn, _settings_btn, _menu_btn]
	for b in _buttons:
		col.add_child(b)
		b.button.focus_neighbor_left = b.button.get_path()
		b.button.focus_neighbor_right = b.button.get_path()
	_resume.button.focus_neighbor_top = _resume.button.get_path()
	_menu_btn.button.focus_neighbor_bottom = _menu_btn.button.get_path()
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 6)
	col.add_child(gap2)
	var hint := HintLine.new().setup("W / S choose  ·  Space select  ·  Esc resume", "{DPAD_V} choose  ·  {A} select  ·  {START} resume", " ", 20)
	col.add_child(hint)
	_resume.pressed.connect(close)
	_grim_btn.pressed.connect(_open_grimoire)
	_settings_btn.pressed.connect(_open_settings)
	_menu_btn.pressed.connect(_to_menu)

	_panel = SettingsPanel.new()
	add_child(_panel)
	_panel.closed.connect(_on_settings_closed)
	_grimoire = GrimoirePanel.new()
	add_child(_grimoire)
	_grimoire.closed.connect(_on_grimoire_closed)

func can_open() -> bool:
	return not visible and not Sim.paused and not Sim.paused_for_levelup and not Sim.victory_wait \
		and Sim.run_state == Sim.RunState.RUNNING

func open() -> void:
	if not can_open():
		return
	if not Net.is_active():   # co-op: the menu opens but the team's run goes on
		Sim.paused = true
	KbdNav.arm()
	visible = true
	_resume.grab()

func close() -> void:
	if not visible:
		return
	visible = false
	if not Net.is_active():
		Sim.paused = false

func _unhandled_input(event: InputEvent) -> void:
	# SettingsPanel eats Esc in _input while open, so this only sees the pause-level press.
	var pressed := false
	if event is InputEventKey:
		pressed = event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	elif event is InputEventJoypadButton:
		pressed = event.pressed and (event.button_index == JOY_BUTTON_START or (visible and event.button_index == JOY_BUTTON_B))
	if not pressed:
		return
	if visible:
		if not _panel.visible and not _grimoire.visible:
			get_viewport().set_input_as_handled()
			close()
	elif can_open():
		get_viewport().set_input_as_handled()
		open()

func _open_settings() -> void:
	for b in _buttons:
		b.button.focus_mode = Control.FOCUS_NONE
	_panel.open()

## Opens the Grimoire over the pause menu (also used by the --grimoire dev shot).
func _open_grimoire() -> void:
	for b in _buttons:
		b.button.focus_mode = Control.FOCUS_NONE
	_grimoire.open()

func _on_grimoire_closed() -> void:
	for b in _buttons:
		b.button.focus_mode = Control.FOCUS_ALL
	_grim_btn.grab()

func _on_settings_closed() -> void:
	for b in _buttons:
		b.button.focus_mode = Control.FOCUS_ALL
	_settings_btn.grab()

func _to_menu() -> void:
	Sim.bank_endless_win()   # an endless run keeps its banked win when you leave
	if Net.is_active():
		Net.last_message = ""
		Net.leave(false)   # co-op: leaving the run leaves the session (the host leaving ends it for everyone)
	Sim.enter_idle()
	get_tree().change_scene_to_file(MENU_SCENE)
