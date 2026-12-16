class_name LiftButton
extends Control
## Chunky menu button with the level-up card's hover/focus lift. The root is a fixed-size
## layout slot; the Button inside is what lifts and scales, so tweens never fight containers.

signal pressed

const INK := Color("#222222")
const GOLD := Color("#ffd23f")
const GOLD_INK := Color("#3a2a00")

var button: Button
var _tween: Tween
var _lift_px := 6.0

func setup(text: String, variation: String, slot_size: Vector2, font_size: int,
		disabled := false, badge := "") -> LiftButton:
	if TouchMode.enabled():
		slot_size.y = maxf(slot_size.y, 64.0)   # finger-sized
	custom_minimum_size = slot_size
	size = slot_size
	button = Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.size = slot_size
	button.pivot_offset = slot_size / 2.0
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_constant_override("outline_size", 0)
	add_child(button)
	if disabled:
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
		var m := Vector4(36, 10, 36, 12)
		button.add_theme_stylebox_override("disabled", _flat(Color("#d9d9d9"), 12, 3, Color("#7a7a7a"), true))
		button.add_theme_color_override("font_disabled_color", Color("#8a8a8a"))
		button.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN
	else:
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(func(): pressed.emit())
		button.focus_entered.connect(func(): _lift(true))
		button.focus_exited.connect(func(): _lift(false))
		if not TouchMode.enabled():
			button.mouse_entered.connect(button.grab_focus)
	if badge != "":
		_add_badge(badge)
	return self

func _add_badge(text: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _flat(GOLD, 999, 2, INK, false, Vector4(9, 1, 9, 1)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", GOLD_INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	add_child(p)
	p.resized.connect(func():
		p.pivot_offset = p.size / 2.0
		p.position = Vector2(size.x - p.size.x + 14, -12))
	p.rotation = deg_to_rad(6.0)

func grab() -> void:
	if button and button.focus_mode != Control.FOCUS_NONE:
		button.grab_focus()

func _lift(up: bool) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(button, "scale", Vector2.ONE * (1.05 if up else 1.0), 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(button, "position:y", -_lift_px if up else 0.0, 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func _flat(bg: Color, radius: int, border: int, border_col: Color, shadow := false,
		margins := Vector4(36, 10, 36, 12)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_col
	if shadow:
		sb.shadow_color = border_col
		sb.shadow_size = 1
		sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = margins.x
	sb.content_margin_top = margins.y
	sb.content_margin_right = margins.z
	sb.content_margin_bottom = margins.w
	return sb
