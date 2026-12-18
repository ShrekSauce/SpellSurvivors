class_name Pad
extends RefCounted
## Gamepad state shared by the UI: which device was used last (so key hints switch between keyboard and controller text),
## the face-button style of the pad in hand (Xbox letters, PlayStation shapes, Nintendo letters), the buttons and sticks that are
## held (tracked from the events themselves, so it works for every connected pad and for synthetic test events), the stick
## dead zone and rumble. Fed by core/kbd_nav.gd (one node in the GameSettings autoload sees every event).
## `rev` goes up whenever the device or the style changes: HintLine (scenes/ui/hint_line.gd) redraws on it, live.

static var active := false          # the last input event came from a pad (false after any key, mouse or touch)
static var style := "xbox"          # "xbox" | "ps" | "switch": the glyph set (picked from the pad's name)
static var style_forced := ""       # dev / tests: --pad-style=ps
static var rev := 0
static var last_device := -1
static var _btn := {}               # device * 64 + button -> true
static var _axis := {}              # device * 16 + axis -> float

const NAV_ENGAGE := 0.6             # the stick starts to navigate above this ...
const NAV_RELEASE := 0.4            # ... and stops below this (hysteresis)

static func connected() -> bool:
	return Input.get_connected_joypads().size() > 0

## Called for every input event. Returns nothing; updates the device flag, the style and the held tables.
static func note_event(e: InputEvent) -> void:
	if e is InputEventJoypadButton:
		var k: int = e.device * 64 + e.button_index
		if e.pressed:
			_btn[k] = true
			_set_active(true, e.device)
		else:
			_btn.erase(k)
	elif e is InputEventJoypadMotion:
		_axis[e.device * 16 + e.axis] = e.axis_value
		if absf(e.axis_value) >= NAV_ENGAGE:
			_set_active(true, e.device)
	elif e is InputEventKey:
		if e.pressed:
			_set_active(false)
	elif e is InputEventMouseButton:
		if e.pressed:
			_set_active(false)
	elif e is InputEventScreenTouch:
		if e.pressed:
			_set_active(false)
	elif e is InputEventMouseMotion:
		if e.relative.length() > 3.0:
			_set_active(false)

static func _set_active(on: bool, device := -1) -> void:
	var st := style
	if on and device >= 0:
		last_device = device
		st = style_forced if style_forced != "" else style_from_name(Input.get_joy_name(device))
	if on != active or st != style:
		active = on
		style = st
		rev += 1

## A pad was unplugged: forget what it held. Falls back to the keyboard hints when it was the one in use.
static func device_removed(device: int) -> void:
	for k in _btn.keys():
		if int(k) / 64 == device:
			_btn.erase(k)
	for k in _axis.keys():
		if int(k) / 16 == device:
			_axis.erase(k)
	if not connected():
		_set_active(false)

static func style_from_name(joy_name: String) -> String:
	var n := joy_name.to_lower()
	if n.contains("playstation") or n.contains("ps4") or n.contains("ps5") or n.contains("ps3") or n.contains("dualshock") \
			or n.contains("dualsense") or n.contains("sony"):
		return "ps"
	if n.contains("nintendo") or n.contains("switch") or n.contains("joy-con") or n.contains("joycon") or n.contains("pro controller"):
		return "switch"
	return "xbox"

static func is_held(button: int) -> bool:
	for k in _btn:
		if int(k) % 64 == button:
			return true
	return false

## The strongest value of `axis` over all pads (signed).
static func axis(ax: int) -> float:
	var best := 0.0
	for k in _axis:
		if int(k) % 16 == ax and absf(_axis[k]) > absf(best):
			best = _axis[k]
	return best

## D-pad (priority) or left stick as one of the four menu directions (ZERO = neutral). `engaged` is the current state of the
## hysteresis: a stick that is already pushed stays "on" until it falls under NAV_RELEASE.
static func nav_dir(engaged := false) -> Vector2i:
	var d := Vector2i(int(is_held(JOY_BUTTON_DPAD_RIGHT)) - int(is_held(JOY_BUTTON_DPAD_LEFT)),
		int(is_held(JOY_BUTTON_DPAD_DOWN)) - int(is_held(JOY_BUTTON_DPAD_UP)))
	if d != Vector2i.ZERO:
		return Vector2i(d.x, 0) if d.x != 0 else Vector2i(0, d.y)
	var v := Vector2(axis(JOY_AXIS_LEFT_X), axis(JOY_AXIS_LEFT_Y))
	var thr := maxf(NAV_RELEASE if engaged else NAV_ENGAGE, GameSettings.pad_deadzone + (0.1 if engaged else 0.3))
	if v.length() < thr:
		return Vector2i.ZERO
	return Vector2i(signi(roundi(v.x * 1000.0)), 0) if absf(v.x) >= absf(v.y) else Vector2i(0, signi(roundi(v.y * 1000.0)))

# ------------------------------------------------------------------------------------------------ glyph names

## The caption of a face button for the pad style in hand. `slot` is the Xbox name of the position: A (bottom), B (right),
## X (left), Y (top). Nintendo pads carry the same letters on the other positions; PlayStation pads use shapes (drawn, see
## HintLine), so this returns "" for them.
static func face_label(slot: String) -> String:
	if style == "ps":
		return ""
	if style == "switch":
		return {"A": "B", "B": "A", "X": "Y", "Y": "X"}.get(slot, slot)
	return slot

## Shoulder / trigger captions: LB RB LT RT (Xbox), L1 R1 L2 R2 (PlayStation), L R ZL ZR (Nintendo).
static func shoulder_label(token: String) -> String:
	match style:
		"ps":
			return {"LB": "L1", "RB": "R1", "LT": "L2", "RT": "R2"}.get(token, token)
		"switch":
			return {"LB": "L", "RB": "R", "LT": "ZL", "RT": "ZR"}.get(token, token)
	return token

# ------------------------------------------------------------------------------------------------ settings

## The stick dead zone of the movement actions (Settings > Controller).
static func apply_deadzone() -> void:
	var dz := clampf(GameSettings.pad_deadzone, 0.05, 0.6)
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		if InputMap.has_action(a):
			InputMap.action_set_deadzone(a, dz)

## Light rumble on every pad: only when Vibration is on in the settings and a pad is the device in use.
static func rumble(weak: float, strong: float, secs: float) -> void:
	if not GameSettings.pad_vibration or not active:
		return
	rumble_now(weak, strong, secs)

static var rumble_count := 0         # how many rumbles were requested (tests; a headless run has no motor to start)

static func rumble_now(weak: float, strong: float, secs: float) -> void:
	rumble_count += 1
	if DisplayServer.get_name() == "headless":
		return
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), secs)
