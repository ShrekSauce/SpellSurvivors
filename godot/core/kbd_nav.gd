class_name KbdNav
extends Node
## Keyboard and gamepad selection for every menu and pick screen, on top of Godot's focus system.
## Keyboard: install() adds W/A/S/D to ui_up/left/down/right (Space is already in ui_accept) -- LineEdit keeps typing, it
## handles printable keys itself and uses the separate ui_text_* actions for caret movement.
## Gamepad: the D-pad and the left stick move the focus (ui_up/down/left/right actions injected here, with a repeat delay and
## the stick dead zone from the settings), A confirms and B cancels (Godot's own ui_accept / ui_cancel pad bindings). The
## default pad bindings of the four direction actions are removed in install(): this node is the only source of pad
## navigation, so a held direction repeats at one steady rate. It only navigates while a UI is up (a focused control, a
## pick screen, a menu, the pause menu); in a run the stick walks and the D-pad sends emotes.
## A on a text field opens the on-screen character picker (scenes/ui/pad_text_picker.gd).
## Held-key guard: a pick screen calls KbdNav.arm() when it opens. Keys physically held at that moment are "stale":
## their auto-repeat (echo) events are swallowed before the GUI sees them, until the key is released and pressed
## again. A D-pad direction or a stick push that is held at that moment is stale the same way: it does nothing until it is
## let go. (Movement is polled with Input.get_vector, so a held WASD / stick keeps walking.) Not in text fields.
## Device tracking (core/pad.gd): the last used device decides which key hints are shown.

signal pad_lost   ## the pad that was in use was unplugged (main.gd opens the pause menu)

const NAV_KEYS: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT,
	KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E]
const ACTIONS := {"ui_left": KEY_A, "ui_right": KEY_D, "ui_up": KEY_W, "ui_down": KEY_S}
const DIR_ACTION := {Vector2i(-1, 0): "ui_left", Vector2i(1, 0): "ui_right", Vector2i(0, -1): "ui_up", Vector2i(0, 1): "ui_down"}
const REPEAT_DELAY := 0.4   ## s before a held direction starts to repeat
const REPEAT_RATE := 0.13   ## s between repeats

static var inst: KbdNav
static var _stale: Dictionary = {}   # Key -> true
static var _pad_stale := false       # a direction held when a screen opened: ignored until neutral
static var nav_count := 0            # injected navigation steps (tests)

var _dir := Vector2i.ZERO
var _t := 0.0
var _focus_check := 0   # frames until "did the step land on something?" is asked

static func install() -> void:
	for a in ACTIONS:
		if not InputMap.has_action(a):
			continue
		var have := false
		for e in InputMap.action_get_events(a):
			if e is InputEventKey and e.physical_keycode == ACTIONS[a]:
				have = true
		if not have:
			var ev := InputEventKey.new()
			ev.physical_keycode = ACTIONS[a]
			InputMap.action_add_event(a, ev)
	_ensure_button("ui_accept", JOY_BUTTON_A)   # A confirms, B cancels (not in every engine build's defaults: said here, once)
	_ensure_button("ui_cancel", JOY_BUTTON_B)
	for a in DIR_ACTION.values():   # pad navigation is generated here (repeat, dead zone, held guard), not by the stock bindings
		if not InputMap.has_action(a):
			continue
		for e in InputMap.action_get_events(a):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				InputMap.action_erase_event(a, e)

static func _ensure_button(action: String, button: JoyButton) -> void:
	if not InputMap.has_action(action):
		return
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and e.button_index == button:
			return
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)

## Call when a pick screen opens: whatever navigation / confirm key (or pad direction) is down right now must be released first.
static func arm() -> void:
	_stale.clear()
	for k in NAV_KEYS:
		if Input.is_physical_key_pressed(k) or Input.is_key_pressed(k):
			_stale[k] = true
	_pad_stale = Pad.nav_dir(true) != Vector2i.ZERO

static func is_stale(k: Key) -> bool:
	return _stale.has(k)

static func code_of(ev: InputEventKey) -> Key:
	return ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode

static func hint(touch_text: String, key_text: String) -> String:
	return touch_text if TouchMode.enabled() else key_text

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	inst = self
	install()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pad-style="):
			Pad.style_forced = a.substr(12)
			Pad.style = Pad.style_forced
	if not Input.joy_connection_changed.is_connected(_on_joy_changed):
		Input.joy_connection_changed.connect(_on_joy_changed)
	get_tree().root.window_input.connect(Pad.note_event)   # before any node: a screen that swallows a press cannot hide it from the hints

func _exit_tree() -> void:
	if inst == self:
		inst = null
	if get_tree() != null and get_tree().root.window_input.is_connected(Pad.note_event):
		get_tree().root.window_input.disconnect(Pad.note_event)

func _on_joy_changed(device: int, connected: bool) -> void:
	if connected:
		return
	var was_in_use := Pad.active and (device == Pad.last_device or Input.get_connected_joypads().is_empty())
	Pad.device_removed(device)
	_dir = Vector2i.ZERO
	_pad_stale = Pad.nav_dir(true) != Vector2i.ZERO
	if was_in_use:
		pad_lost.emit()

## True while a UI owns the pad: a control has focus, or the sim is held for a menu / pick / prompt. In a run with nothing
## open the stick walks and the D-pad belongs to the emotes.
func ui_context() -> bool:
	if get_viewport().gui_get_focus_owner() != null:
		return true
	return Sim.paused or Sim.paused_for_levelup or Sim.victory_wait or Sim.run_state != Sim.RunState.RUNNING \
		or not Sim.head_for(Sim.local_player_id).is_empty()

func _process(delta: float) -> void:
	if _focus_check > 0:
		_focus_check -= 1
		if _focus_check == 0 and get_viewport().gui_get_focus_owner() == null and ui_context():
			_focus_something()   # a step with nothing focused (a menu that never grabbed one) puts the focus on its first control
	var d := Pad.nav_dir(_dir != Vector2i.ZERO)
	if d == Vector2i.ZERO:
		_dir = d
		_pad_stale = false
		return
	if not ui_context():
		_dir = d
		_pad_stale = true   # a push that was meant for the run (walking, an emote) must not start navigating when a screen pops up
		return
	if _pad_stale:
		_dir = d
		return
	if d != _dir:
		_dir = d
		_t = REPEAT_DELAY
		_navigate(d)
	else:
		_t -= delta
		if _t <= 0.0:
			_t = REPEAT_RATE
			_navigate(d)

## One navigation step: the stock ui_* action goes through the GUI like a key (so sliders, option lists and the screens that
## listen to ui_left / ui_right all work, with or without a focused control). If nothing has a focus once it has been
## delivered, the first control of the top-most screen takes it.
func _navigate(d: Vector2i) -> void:
	nav_count += 1
	var f := get_viewport().gui_get_focus_owner()
	if f == null or not f.is_visible_in_tree():
		_focus_check = 3
	var act: String = DIR_ACTION[d]
	var down := InputEventAction.new()
	down.action = act
	down.pressed = true
	down.strength = 1.0
	Input.parse_input_event(down)
	var up := InputEventAction.new()
	up.action = act
	up.pressed = false
	Input.parse_input_event(up)

## The top-most visible focusable control (highest CanvasLayer, first in tree order).
func _focus_something() -> void:
	var best: Control = null
	var best_layer := -100000
	for c in get_tree().root.find_children("*", "Control", true, false):
		var ctl := c as Control
		if ctl.focus_mode != Control.FOCUS_ALL or not ctl.is_visible_in_tree():
			continue
		if ctl is BaseButton and (ctl as BaseButton).disabled:
			continue
		var layer := 0
		var n: Node = ctl.get_parent()
		while n != null:
			if n is CanvasLayer:
				layer = (n as CanvasLayer).layer
				break
			n = n.get_parent()
		if layer > best_layer:
			best_layer = layer
			best = ctl
	if best != null:
		best.grab_focus()

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		# A on a text field: the on-screen character picker (a pad cannot type)
		if event.pressed and event.button_index == JOY_BUTTON_A:
			var f := get_viewport().gui_get_focus_owner()
			if f is LineEdit and (f as LineEdit).editable and f.is_visible_in_tree() and not PadTextPicker.is_open():
				get_viewport().set_input_as_handled()
				PadTextPicker.open_for(f)
		return
	if not (event is InputEventKey):
		return
	var k := code_of(event)
	if event.pressed and event.echo and k in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		var f0 := get_viewport().gui_get_focus_owner()
		if not (f0 is LineEdit or f0 is TextEdit):
			get_viewport().set_input_as_handled()   # a confirm key never auto-repeats a press
			return
	if not _stale.has(k):
		return
	if not event.pressed or not event.echo:
		_stale.erase(k)   # released or pressed again: live from now on
		return
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		return
	get_viewport().set_input_as_handled()
