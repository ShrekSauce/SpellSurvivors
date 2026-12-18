class_name VictoryPrompt
extends CanvasLayer
## The choice after the final boss falls (2026-12-18): KEEP GOING (endless) or FINISH RUN (the run ends as a win). The sim is frozen
## while it is up (Sim.victory_wait). Solo and the co-op host answer; clients see who is deciding. The win is already banked.
## Works with the mouse, touch (taps are mouse events) and the keyboard (A / D or arrows move the highlight, Space / Enter
## confirm, via the normal GUI focus; KbdNav.arm() keeps a held key from answering for you).

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const INPUT_GRACE_MS := 600

var keep_button: Button
var finish_button: Button
var _root: Control
var _title_label: Label
var _sub: Label
var _info: Label
var _best: Label
var _wait_label: Label
var _buttons: HBoxContainer
var _shown_at := 0
var _choose_hint: HintLine
var _was_up := false

func _ready() -> void:
	layer = 19   # over the HUD and the pick screens, under the end screen (20)
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.04, 0.12, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)

	var pill := PanelContainer.new()
	pill.theme_type_variation = "TitlePill"
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.rotation = deg_to_rad(-2.0)
	pill.resized.connect(func(): pill.pivot_offset = pill.size / 2.0)
	_title_label = Label.new()
	_title_label.theme_type_variation = "TitleLabel"
	pill.add_child(_title_label)
	v.add_child(pill)

	_sub = Label.new()
	_sub.theme_type_variation = "EndSubtitle"
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_sub)

	var panel := PanelContainer.new()
	panel.theme_type_variation = "EndPanel"
	panel.custom_minimum_size = Vector2(620, 0)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 10)
	panel.add_child(pv)
	_info = Label.new()
	_info.theme_type_variation = "StatName"
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(560, 0)
	pv.add_child(_info)
	_best = Label.new()
	_best.theme_type_variation = "StatName"
	_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_best.add_theme_color_override("font_color", Color("#b8860b"))
	pv.add_child(_best)
	v.add_child(panel)

	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 28)
	v.add_child(_buttons)
	_choose_hint = HintLine.new().setup("A / D choose  ·  Space confirm", "{DPAD_H} choose  ·  {A} confirm", " ", 20)
	v.add_child(_choose_hint)
	keep_button = _button("KEEP GOING", "ChunkyButtonGo")
	finish_button = _button("FINISH RUN", "ChunkyButton")
	keep_button.pressed.connect(func(): _answer(true))
	finish_button.pressed.connect(func(): _answer(false))
	keep_button.focus_neighbor_right = keep_button.get_path_to(finish_button)
	finish_button.focus_neighbor_left = finish_button.get_path_to(keep_button)
	keep_button.focus_neighbor_left = keep_button.get_path_to(finish_button)   # wrap round
	finish_button.focus_neighbor_right = finish_button.get_path_to(keep_button)

	_wait_label = Label.new()
	_wait_label.theme_type_variation = "EndSubtitle"
	_wait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_wait_label)

	Sim.run_restarted.connect(_hide)
	Sim.run_ended.connect(_on_run_ended)

func _exit_tree() -> void:
	if Sim.run_restarted.is_connected(_hide):
		Sim.run_restarted.disconnect(_hide)
	if Sim.run_ended.is_connected(_on_run_ended):
		Sim.run_ended.disconnect(_on_run_ended)

func _on_run_ended(_state: int) -> void:
	_hide()

func _button(text: String, variation: String) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(250, 72)   # a fat target for a thumb
	b.mouse_entered.connect(func(): if b.is_visible_in_tree() and not b.disabled: b.grab_focus())
	_buttons.add_child(b)
	return b

func _process(_delta: float) -> void:
	var up := Sim.victory_wait and not Sim.paused_for_levelup and Sim.run_state == Sim.RunState.RUNNING
	if up and not _was_up:
		_show()
	elif not up and _was_up:
		_hide()
	_was_up = up

func _is_host() -> bool:
	return not Net.is_active() or Net.is_host()

func _show() -> void:
	var boss := Sim.boss_name if Sim.boss_name != "" else "The boss"
	_title_label.text = "%s falls" % boss
	_sub.text = "Your win is banked"
	_info.text = "Keep going and the waves keep growing, the boss comes back stronger each time, and the run ends only when you fall."
	var best := Meta.best_endless
	_best.text = ("Best endless run: %s" % _mmss(best)) if best > 0.0 else "No endless record yet"
	var host := _is_host()
	_buttons.visible = host
	_choose_hint.visible = host
	_wait_label.visible = not host
	_wait_label.text = "The host is choosing"
	KbdNav.arm()
	visible = true
	_shown_at = Time.get_ticks_msec()
	if host:
		keep_button.grab_focus()
	Audio.ui("ui_open")

func _hide() -> void:
	visible = false
	_was_up = false

func _answer(keep: bool) -> void:
	if Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS or not Sim.victory_wait:
		return
	Audio.ui("ui_confirm")
	visible = false
	Sim.choose_endless(keep)

static func _mmss(secs: float) -> String:
	return "%d:%02d" % [int(secs) / 60, int(secs) % 60]
