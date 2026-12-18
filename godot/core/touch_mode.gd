class_name TouchMode
extends RefCounted
## Touch-device switch plus the state the on-screen controls (scenes/ui/touch_controls.gd) hand to LocalInput.
## Touch UI is on for Android / iOS, for any machine that reports a touchscreen, and for `--touch` (dev: mouse as finger).

static var _checked := false
static var _on := false
## Joystick output in screen space (up = -y), length <= 1, dead zone already removed.
static var move := Vector2.ZERO
## Set by the on-screen ability button (Dash / Blink tome); LocalInput consumes it on the next tick.
static var ability_queued := false

static func enabled() -> bool:
	if not _checked:
		_checked = true
		_on = OS.has_feature("android") or OS.has_feature("ios") or "--touch" in OS.get_cmdline_user_args()
		if not _on and DisplayServer.get_name() != "headless":
			_on = DisplayServer.is_touchscreen_available()
	return _on

static func is_phone() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios")

## Notch / rounded-corner insets as (left, top, right, bottom) in viewport units (the 1280x720-ish canvas).
## Zero on desktop. Dev: `--safe=l,t,r,b` fakes insets in viewport units.
static func safe_insets(vp: Viewport) -> Vector4:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--safe="):
			var p := a.substr(7).split_floats(",")
			if p.size() == 4:
				return Vector4(p[0], p[1], p[2], p[3])
	if not is_phone() or DisplayServer.get_name() == "headless":
		return Vector4.ZERO
	var area := DisplayServer.get_display_safe_area()
	var screen := DisplayServer.screen_get_size()
	var win := Vector2(DisplayServer.window_get_size())
	if area.size.x <= 0 or area.size.y <= 0 or win.x <= 0 or win.y <= 0:
		return Vector4.ZERO
	var k := vp.get_visible_rect().size / win
	return Vector4(maxf(area.position.x, 0.0) * k.x, maxf(area.position.y, 0.0) * k.y,
		maxf(screen.x - area.end.x, 0.0) * k.x, maxf(screen.y - area.end.y, 0.0) * k.y)

## Moves a full-rect Control inside the safe area.
static func apply_safe(c: Control) -> void:
	var s := safe_insets(c.get_viewport())
	c.offset_left = s.x
	c.offset_top = s.y
	c.offset_right = -s.z
	c.offset_bottom = -s.w
