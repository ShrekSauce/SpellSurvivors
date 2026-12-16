class_name SettingsPanel
extends CanvasLayer
## Modal settings panel (window size, fullscreen, master volume). Edits are pending until
## APPLY; BACK / Esc / gamepad B closes and discards them. Reusable from any scene
## (main menu now, pause menu later): add_child(SettingsPanel.new()), then open().
## Works while the tree is paused.

signal closed

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const INK := Color("#222222")
const GREEN := Color("#8fd16a")

var _root: Control
var _size_opt: OptionButton
var _fs_off: Button
var _fs_on: Button
var _slider: HSlider
var _pct: Label
var _apply: LiftButton
var _back: LiftButton
var _sizes: Array[Vector2i] = []
var _p_size := Vector2i.ZERO
var _p_full := false
var _p_vol := 0.0
var _p_low := false
var _gfx_hi: Button
var _gfx_lo: Button
var _juice := {"damage_numbers": true, "screen_shake": true, "hit_stop": true}   # pending values of the juice toggles
var _juice_btns: Dictionary = {}   # key -> [NO button, YES button]

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim) # ColorRect stops the mouse by default: the menu behind stays inert

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "EndPanel"
	panel.custom_minimum_size = Vector2(700, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var h := Label.new()
	h.text = "SETTINGS"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 40)
	h.add_theme_color_override("font_color", INK)
	box.add_child(h)

	_size_opt = OptionButton.new()
	_size_opt.focus_mode = Control.FOCUS_ALL
	_style_option(_size_opt)
	_size_opt.item_selected.connect(func(i): _p_size = _sizes[i])
	var size_row := _row("Window size", _size_opt)
	box.add_child(size_row)

	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 0)
	_fs_off = _seg_button("NO", true)
	_fs_on = _seg_button("YES", false)
	_fs_off.pressed.connect(func(): _set_full(false))
	_fs_on.pressed.connect(func(): _set_full(true))
	seg.add_child(_fs_off)
	seg.add_child(_fs_on)
	var full_row := _row("Fullscreen", seg)
	box.add_child(full_row)
	if TouchMode.is_phone():   # the phone always runs fullscreen at its own size
		size_row.visible = false
		full_row.visible = false

	var vol := HBoxContainer.new()
	vol.add_theme_constant_override("separation", 12)
	_slider = HSlider.new()
	_slider.min_value = 0
	_slider.max_value = 100
	_slider.step = 5
	_slider.custom_minimum_size = Vector2(260, 34)
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.focus_mode = Control.FOCUS_ALL
	_style_slider(_slider)
	_slider.value_changed.connect(_on_volume)
	vol.add_child(_slider)
	_pct = Label.new()
	_pct.custom_minimum_size = Vector2(64, 0)
	_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct.add_theme_font_size_override("font_size", 24)
	_pct.add_theme_color_override("font_color", INK)
	vol.add_child(_pct)
	box.add_child(_row("Master volume", vol))

	for spec in [["damage_numbers", "Damage numbers"], ["screen_shake", "Screen shake"], ["hit_stop", "Hit-stop"]]:
		var jseg := HBoxContainer.new()
		jseg.add_theme_constant_override("separation", 0)
		var off := _seg_button("OFF", true)
		var on := _seg_button("ON", false)
		off.pressed.connect(func(): _set_juice(spec[0], false))
		on.pressed.connect(func(): _set_juice(spec[0], true))
		jseg.add_child(off)
		jseg.add_child(on)
		_juice_btns[spec[0]] = [off, on]
		box.add_child(_row(spec[1], jseg, true))

	var gseg := HBoxContainer.new()
	gseg.add_theme_constant_override("separation", 0)
	_gfx_lo = _seg_button("LOW", true)
	_gfx_hi = _seg_button("HIGH", false)
	_gfx_lo.pressed.connect(func(): _set_gfx(true))
	_gfx_hi.pressed.connect(func(): _set_gfx(false))
	gseg.add_child(_gfx_lo)
	gseg.add_child(_gfx_hi)
	box.add_child(_row("Graphics", gseg, false))

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 28)
	btns.add_theme_constant_override("separation", 28)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, 8)
	box.add_child(pad)
	_apply = LiftButton.new().setup("APPLY", "ChunkyButtonGo", Vector2(220, 56), 26)
	_back = LiftButton.new().setup("BACK", "ChunkyButton", Vector2(220, 56), 26)
	_apply.pressed.connect(_on_apply)
	_back.pressed.connect(close)
	btns.add_child(_apply)
	btns.add_child(_back)
	box.add_child(btns)

	# Keep keyboard / pad focus inside the panel.
	_size_opt.focus_neighbor_top = _size_opt.get_path()
	for b: Control in [_apply.button, _back.button]:
		b.focus_neighbor_bottom = b.get_path()
	_apply.button.focus_neighbor_left = _apply.button.get_path()
	_back.button.focus_neighbor_right = _back.button.get_path()
	_size_opt.focus_neighbor_left = _size_opt.get_path()
	_size_opt.focus_neighbor_right = _size_opt.get_path()
	_fs_off.focus_neighbor_left = _fs_off.get_path()
	_fs_on.focus_neighbor_right = _fs_on.get_path()

func open() -> void:
	var gs: Node = get_node("/root/GameSettings")
	_sizes = gs.available_sizes()
	_p_size = gs.window_size
	if not _sizes.has(_p_size):
		_p_size = _sizes[_sizes.size() - 1]
	_p_full = gs.fullscreen
	_p_vol = gs.volume
	_p_low = gs.graphics_low
	_refresh_gfx()
	for k in _juice:
		_juice[k] = gs.get(k)
		_refresh_juice(k)
	_size_opt.clear()
	for s in _sizes:
		_size_opt.add_item("%d × %d" % [s.x, s.y])
	_size_opt.select(_sizes.find(_p_size))
	_refresh_toggle()
	_slider.set_value_no_signal(roundf(_p_vol * 100.0))
	_pct.text = "%d%%" % roundi(_p_vol * 100.0)
	visible = true
	_apply.grab()

func close() -> void:
	if not visible:
		return
	GameSettings.apply_volume(GameSettings.volume) # drop any unapplied live preview
	visible = false
	closed.emit()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel") and not _size_opt.get_popup().visible:
		get_viewport().set_input_as_handled()
		close()

func _on_apply() -> void:
	var gs: Node = get_node("/root/GameSettings")
	gs.window_size = _p_size
	gs.fullscreen = _p_full
	gs.volume = _p_vol
	gs.graphics_low = _p_low
	for k in _juice:
		gs.set(k, _juice[k])
	gs.apply()
	var err: int = gs.save_settings()
	if err != OK:
		push_warning("settings: save failed (%d)" % err)

func _set_juice(key: String, on: bool) -> void:
	_juice[key] = on
	_refresh_juice(key)

func _refresh_juice(key: String) -> void:
	_juice_btns[key][0].button_pressed = not _juice[key]
	_juice_btns[key][1].button_pressed = _juice[key]

func _set_gfx(low: bool) -> void:
	_p_low = low
	_refresh_gfx()

func _refresh_gfx() -> void:
	_gfx_lo.button_pressed = _p_low
	_gfx_hi.button_pressed = not _p_low

func _set_full(on: bool) -> void:
	_p_full = on
	_refresh_toggle()

func _refresh_toggle() -> void:
	_fs_off.button_pressed = not _p_full
	_fs_on.button_pressed = _p_full
	_size_opt.disabled = _p_full
	_size_opt.modulate.a = 0.5 if _p_full else 1.0
	# Disabled controls can't hold focus, so keep it off the dropdown.
	_size_opt.focus_mode = Control.FOCUS_NONE if _p_full else Control.FOCUS_ALL
	_fs_off.focus_neighbor_top = (_fs_off if _p_full else _size_opt).get_path()
	_fs_on.focus_neighbor_top = _fs_off.focus_neighbor_top

func _on_volume(v: float) -> void:
	_p_vol = v / 100.0
	_pct.text = "%d%%" % roundi(v)
	GameSettings.apply_volume(_p_vol) # live preview; reverted on BACK

# --- widgets -------------------------------------------------------------------------

func _row(label: String, ctrl: Control, divider := true) -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 66 if TouchMode.enabled() else 58)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", INK)
	row.add_child(l)
	ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ctrl)
	wrap.add_child(row)
	if divider:
		var line := Panel.new()
		line.custom_minimum_size = Vector2(0, 2)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#e6e6e6")
		line.add_theme_stylebox_override("panel", sb)
		wrap.add_child(line)
	return wrap

static func _flat(bg: Color, radius: int, border: int, shadow := false, margins := Vector4(14, 4, 14, 4)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = INK
	if shadow:
		sb.shadow_color = INK
		sb.shadow_size = 1
		sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = margins.x
	sb.content_margin_top = margins.y
	sb.content_margin_right = margins.z
	sb.content_margin_bottom = margins.w
	return sb

func _focus_ring(r: int) -> StyleBoxFlat:
	var f := _flat(Color.TRANSPARENT, r, 3)
	f.border_color = Color.WHITE
	f.draw_center = false
	f.set_expand_margin_all(4)
	return f

func _style_option(o: OptionButton) -> void:
	o.custom_minimum_size = Vector2(240, 56 if TouchMode.enabled() else 44)
	o.add_theme_font_size_override("font_size", 22)
	for st in ["normal", "pressed"]:
		o.add_theme_stylebox_override(st, _flat(Color("#f4f4f4"), 10, 3, true, Vector4(14, 4, 14, 6)))
	o.add_theme_stylebox_override("hover", _flat(Color("#fff3c4"), 10, 3, true, Vector4(14, 4, 14, 6)))
	o.add_theme_stylebox_override("disabled", _flat(Color("#e0e0e0"), 10, 3, true, Vector4(14, 4, 14, 6)))
	o.add_theme_stylebox_override("focus", _focus_ring(14))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		o.add_theme_color_override(c, INK)
	var pop := o.get_popup()
	pop.add_theme_font_size_override("font_size", 22)
	pop.add_theme_stylebox_override("panel", _flat(Color.WHITE, 10, 3, false, Vector4(6, 6, 6, 6)))
	pop.add_theme_stylebox_override("hover", _flat(Color("#fff3c4"), 6, 0, false, Vector4(6, 2, 6, 2)))
	for c in ["font_color", "font_hover_color", "font_disabled_color"]:
		pop.add_theme_color_override(c, INK)

func _seg_button(text: String, left: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(84, 56 if TouchMode.enabled() else 44)
	b.add_theme_font_size_override("font_size", 22)
	var off := _flat(Color("#f4f4f4"), 22, 3, true, Vector4(16, 4, 16, 6))
	var on := _flat(GREEN, 22, 3, true, Vector4(16, 4, 16, 6))
	var hov := _flat(Color("#fff3c4"), 22, 3, true, Vector4(16, 4, 16, 6))
	for sb: StyleBoxFlat in [off, on, hov]:
		if left:
			sb.corner_radius_top_right = 0
			sb.corner_radius_bottom_right = 0
		else:
			sb.corner_radius_top_left = 0
			sb.corner_radius_bottom_left = 0
	b.add_theme_stylebox_override("normal", off)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.add_theme_stylebox_override("focus", _focus_ring(24))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, INK)
	return b

func _style_slider(s: HSlider) -> void:
	var track := _flat(Color("#eeeeee"), 8, 3, false, Vector4(0, 0, 0, 0))
	track.content_margin_top = 8
	track.content_margin_bottom = 8
	var fill := _flat(Color("#6ab7ff"), 8, 3, false, Vector4(0, 0, 0, 0))
	fill.content_margin_top = 8
	fill.content_margin_bottom = 8
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.add_theme_icon_override("grabber", _knob(Color.WHITE))
	s.add_theme_icon_override("grabber_highlight", _knob(Color("#fff3c4")))
	s.add_theme_icon_override("grabber_disabled", _knob(Color("#cccccc")))

static func _knob(fill: Color) -> ImageTexture:
	const N := 34
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var c := (N - 1) / 2.0
	for y in N:
		for x in N:
			var d := Vector2(x - c, y - c).length()
			var col := Color(0, 0, 0, 0)
			if d <= 16.0:
				col = INK if d > 12.5 else fill
				col.a = clampf(16.5 - d, 0.0, 1.0)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)
