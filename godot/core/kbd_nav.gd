class_name KbdNav
extends Node
## Keyboard selection (WASD / arrows + Space / Enter) for every menu and pick screen, on top of Godot's focus system.
## install() adds W/A/S/D to ui_up/left/down/right (Space is already in ui_accept) -- LineEdit keeps typing, it
## handles printable keys itself and uses the separate ui_text_* actions for caret movement.
## Held-key guard: a pick screen calls KbdNav.arm() when it opens. Keys physically held at that moment are "stale":
## their auto-repeat (echo) events are swallowed before the GUI sees them, until the key is released and pressed
## again. (Movement is polled with Input.get_vector, so a held WASD keeps walking.) Not in text fields.

const NAV_KEYS: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT,
	KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E]
const ACTIONS := {"ui_left": KEY_A, "ui_right": KEY_D, "ui_up": KEY_W, "ui_down": KEY_S}

static var _stale: Dictionary = {}   # Key -> true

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

## Call when a pick screen opens: whatever navigation / confirm key is down right now must be released first.
static func arm() -> void:
	_stale.clear()
	for k in NAV_KEYS:
		if Input.is_physical_key_pressed(k) or Input.is_key_pressed(k):
			_stale[k] = true

static func is_stale(k: Key) -> bool:
	return _stale.has(k)

static func code_of(ev: InputEventKey) -> Key:
	return ev.physical_keycode if ev.physical_keycode != KEY_NONE else ev.keycode

static func hint(touch_text: String, key_text: String) -> String:
	return touch_text if TouchMode.enabled() else key_text

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	install()

func _input(event: InputEvent) -> void:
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
