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
var _music_slider: HSlider
var _music_pct: Label
var _sfx_slider: HSlider
var _sfx_pct: Label
var _mute_btn: Button
var _p_music := 0.0
var _p_sfx := 0.0
var _p_mute := false
var _apply: LiftButton
var _back: LiftButton
var _sizes: Array[Vector2i] = []
var _p_size := Vector2i.ZERO
var _p_full := false
var _p_vol := 0.0
var _p_low := false
var _gfx_hi: Button
var _gfx_lo: Button
var _name_edit: LineEdit
var _dz_slider: HSlider
var _tips_reset: Button
var _dz_pct: Label
var _p_dz := 0.2
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _shake_slider: HSlider
var _shake_pct: Label
var _p_shake := 0.5
var _juice := {"damage_numbers": true, "hit_stop": true, "spell_previews": true, "intro_enabled": true, "tips_enabled": true, "pad_vibration": false}   # pending values of the juice toggles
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

	# The rows scroll when the panel would not fit the window (720p, touch mode's taller rows): APPLY / BACK stay visible.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	box.add_child(_scroll)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(rows)
	_rows = rows

	_size_opt = OptionButton.new()
	_size_opt.focus_mode = Control.FOCUS_ALL
	_style_option(_size_opt)
	_size_opt.item_selected.connect(func(i): _p_size = _sizes[i])
	var size_row := _row("Window size", _size_opt)
	rows.add_child(size_row)

	var seg := HBoxContainer.new()
	seg.add_theme_constant_override("separation", 0)
	_fs_off = _seg_button("NO", true)
	_fs_on = _seg_button("YES", false)
	_fs_off.pressed.connect(func(): _set_full(false))
	_fs_on.pressed.connect(func(): _set_full(true))
	seg.add_child(_fs_off)
	seg.add_child(_fs_on)
	var full_row := _row("Fullscreen", seg)
	rows.add_child(full_row)
	if TouchMode.is_phone():   # the phone always runs fullscreen at its own size
		size_row.visible = false
		full_row.visible = false

	_name_edit = LineEdit.new()   # co-op name (also editable in the lobby); applied with APPLY like the rest
	_name_edit.max_length = PlayerName.MAX_LEN
	_name_edit.custom_minimum_size = Vector2(260, 52 if TouchMode.enabled() else 40)
	_name_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	_name_edit.set_meta("pad_kind", "name")   # gamepad: A opens the character picker
	_name_edit.add_theme_font_size_override("font_size", 22)
	_name_edit.add_theme_color_override("font_color", INK)
	_name_edit.add_theme_stylebox_override("normal", _flat(Color("#f4f4f4"), 12, 3, false, Vector4(10, 4, 10, 4)))   # the default LineEdit look is dark grey: ink on it was hard to read
	var nf := _flat(Color.WHITE, 12, 3, false, Vector4(10, 4, 10, 4))
	nf.border_color = Color("#4aa3ff")   # a white ring would vanish on the white panel
	_name_edit.add_theme_stylebox_override("focus", nf)
	_name_edit.add_theme_stylebox_override("read_only", _flat(Color("#dddddd"), 12, 3, false, Vector4(10, 4, 10, 4)))
	rows.add_child(_row("Co-op name", _name_edit))

	var vol := _vol_slider(_on_volume)
	_slider = vol[0]
	_pct = vol[1]
	_mute_btn = Button.new()   # MUTE sits in the master row (keeps the panel short)
	_mute_btn.text = "MUTE"
	_mute_btn.toggle_mode = true
	_mute_btn.focus_mode = Control.FOCUS_ALL
	_mute_btn.custom_minimum_size = Vector2(96, 56 if TouchMode.enabled() else 40)
	_mute_btn.add_theme_font_size_override("font_size", 20)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		_mute_btn.add_theme_stylebox_override(st, _flat(Color("#ffb3a6") if st.ends_with("pressed") else Color("#f4f4f4"), 20, 3, true, Vector4(12, 2, 12, 4)))
	_mute_btn.add_theme_stylebox_override("focus", _focus_ring(22))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_mute_btn.add_theme_color_override(c, INK)
	_mute_btn.toggled.connect(_on_mute)
	vol[2].add_child(_mute_btn)
	rows.add_child(_row("Master volume", vol[2]))
	var mus := _vol_slider(_on_music_volume)
	_music_slider = mus[0]
	_music_pct = mus[1]
	rows.add_child(_row("Music", mus[2]))
	var sfx := _vol_slider(_on_sfx_volume)
	_sfx_slider = sfx[0]
	_sfx_pct = sfx[1]
	rows.add_child(_row("Effects", sfx[2]))

	for spec in [["damage_numbers", "Damage numbers"], ["screen_shake", "Screen shake"], ["hit_stop", "Hit-stop"], ["spell_previews", "Spell previews"], ["intro_enabled", "Intro cutscene"], ["tips_enabled", "Tips"]]:
		if spec[0] == "screen_shake":   # a 0..100% slider (the old on / off toggle made some players queasy: lower it, or switch it off at 0)
			var shk := _vol_slider(_on_shake)
			_shake_slider = shk[0]
			_shake_pct = shk[1]
			rows.add_child(_row(spec[1], shk[2], true))
			continue
		var jseg := HBoxContainer.new()
		jseg.add_theme_constant_override("separation", 0)
		var off := _seg_button("OFF", true)
		var on := _seg_button("ON", false)
		off.pressed.connect(func(): _set_juice(spec[0], false))
		on.pressed.connect(func(): _set_juice(spec[0], true))
		jseg.add_child(off)
		jseg.add_child(on)
		_juice_btns[spec[0]] = [off, on]
		rows.add_child(_row(spec[1], jseg, true))

	var tips_reset := _seg_button("RESET", true)
	_tips_reset = tips_reset   # forget which tips were shown (takes effect at once)
	tips_reset.toggle_mode = false
	tips_reset.custom_minimum_size.x = 130
	tips_reset.pressed.connect(func():
		Tips.reset()
		tips_reset.text = "DONE")
	rows.add_child(_row("Reset tips", tips_reset, true))

	var gseg := HBoxContainer.new()
	gseg.add_theme_constant_override("separation", 0)
	_gfx_lo = _seg_button("LOW", true)
	_gfx_hi = _seg_button("HIGH", false)
	_gfx_lo.pressed.connect(func(): _set_gfx(true))
	_gfx_hi.pressed.connect(func(): _set_gfx(false))
	gseg.add_child(_gfx_lo)
	gseg.add_child(_gfx_hi)
	rows.add_child(_row("Graphics", gseg, false))

	# Controller: stick dead zone (walking and menu navigation) and rumble
	var ch := Label.new()
	ch.text = "CONTROLLER"
	ch.add_theme_font_size_override("font_size", 18)
	ch.add_theme_color_override("font_color", Color("#7a7f99"))
	rows.add_child(ch)
	var dzv := _vol_slider(_on_deadzone)
	_dz_slider = dzv[0]
	_dz_pct = dzv[1]
	_dz_slider.min_value = 5
	_dz_slider.max_value = 50
	rows.add_child(_row("Stick dead zone", dzv[2]))
	var vseg := HBoxContainer.new()
	vseg.add_theme_constant_override("separation", 0)
	var voff := _seg_button("OFF", true)
	var von := _seg_button("ON", false)
	voff.pressed.connect(func(): _set_juice("pad_vibration", false))
	von.pressed.connect(func():
		_set_juice("pad_vibration", true)
		Pad.rumble_now(0.3, 0.5, 0.18))   # a short buzz so the player can feel what it is
	vseg.add_child(voff)
	vseg.add_child(von)
	_juice_btns["pad_vibration"] = [voff, von]
	rows.add_child(_row("Vibration", vseg, false))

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

	_wire_rows()   # keyboard / pad focus stays inside the panel and walks the rows in order

## Explicit up / down / left / right neighbours row by row (the automatic ones skip rows whose control sits on the other
## side of the panel). A slider keeps left / right for itself (it changes its value), the other controls step along the row.
func _wire_rows() -> void:
	var table: Array = []
	if not TouchMode.is_phone():
		table.append([_size_opt])
		table.append([_fs_off, _fs_on])
	table.append([_name_edit])
	table.append([_slider, _mute_btn])
	table.append([_music_slider])
	table.append([_sfx_slider])
	for k in ["damage_numbers", "screen_shake", "hit_stop", "spell_previews", "intro_enabled", "tips_enabled"]:
		table.append([_shake_slider] if k == "screen_shake" else _juice_btns[k])
	table.append([_tips_reset])
	table.append([_gfx_lo, _gfx_hi])
	table.append([_dz_slider])
	table.append(_juice_btns["pad_vibration"])
	table.append([_apply.button, _back.button])
	var rows_live: Array = []
	for r in table:
		var live: Array = r.filter(func(c): return c.focus_mode != Control.FOCUS_NONE)
		if not live.is_empty():
			rows_live.append(live)
	for ri in rows_live.size():
		var row: Array = rows_live[ri]
		for ci in row.size():
			var c: Control = row[ci]
			c.focus_neighbor_left = row[maxi(ci - 1, 0)].get_path()
			c.focus_neighbor_right = row[mini(ci + 1, row.size() - 1)].get_path()
			var up: Array = rows_live[maxi(ri - 1, 0)]
			var dn: Array = rows_live[mini(ri + 1, rows_live.size() - 1)]
			c.focus_neighbor_top = up[mini(ci, up.size() - 1)].get_path()
			c.focus_neighbor_bottom = dn[mini(ci, dn.size() - 1)].get_path()

func open() -> void:
	var gs: Node = get_node("/root/GameSettings")
	_sizes = gs.available_sizes()
	_p_size = gs.window_size
	if not _sizes.has(_p_size):
		_p_size = _sizes[_sizes.size() - 1]
	_p_full = gs.fullscreen
	_p_vol = gs.volume
	_p_music = gs.music_volume
	_p_sfx = gs.sfx_volume
	_p_mute = gs.muted
	_p_low = gs.graphics_low
	_name_edit.text = gs.player_name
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
	_music_slider.set_value_no_signal(roundf(_p_music * 100.0))
	_music_pct.text = "%d%%" % roundi(_p_music * 100.0)
	_sfx_slider.set_value_no_signal(roundf(_p_sfx * 100.0))
	_sfx_pct.text = "%d%%" % roundi(_p_sfx * 100.0)
	_mute_btn.set_pressed_no_signal(_p_mute)
	_p_shake = gs.shake_strength
	_shake_slider.set_value_no_signal(roundf(_p_shake * 100.0))
	_shake_pct.text = "%d%%" % roundi(_p_shake * 100.0)
	_p_dz = gs.pad_deadzone
	_dz_slider.set_value_no_signal(roundf(_p_dz * 100.0))
	_dz_pct.text = "%d%%" % roundi(_p_dz * 100.0)
	visible = true
	_fit_scroll()
	_apply.grab()

## Rows get the height they need, capped so the header and the APPLY / BACK row stay on screen.
func _fit_scroll() -> void:
	var avail := _root.size.y - 190.0   # header + buttons + panel padding
	_scroll.custom_minimum_size.y = minf(_rows.get_combined_minimum_size().y, maxf(avail, 160.0))

func close() -> void:
	if not visible:
		return
	Audio.apply_settings() # drop any unapplied live preview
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
	gs.music_volume = _p_music
	gs.sfx_volume = _p_sfx
	gs.muted = _p_mute
	gs.graphics_low = _p_low
	gs.pad_deadzone = _p_dz
	gs.shake_strength = _p_shake
	for k in _juice:
		gs.set(k, _juice[k])
	var nm := PlayerName.clean(_name_edit.text)
	if nm != "":
		gs.player_name = nm
		Net.name_changed()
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
	_wire_rows()

func _on_volume(v: float) -> void:
	_p_vol = v / 100.0
	_pct.text = "%d%%" % roundi(v)
	_preview()

func _on_shake(v: float) -> void:
	_p_shake = v / 100.0
	_shake_pct.text = "%d%%" % roundi(v)

func _on_deadzone(v: float) -> void:
	_p_dz = v / 100.0
	_dz_pct.text = "%d%%" % roundi(v)

func _on_music_volume(v: float) -> void:
	_p_music = v / 100.0
	_music_pct.text = "%d%%" % roundi(v)
	_preview()

func _on_sfx_volume(v: float) -> void:
	_p_sfx = v / 100.0
	_sfx_pct.text = "%d%%" % roundi(v)
	_preview()

func _on_mute(on: bool) -> void:
	_p_mute = on
	_preview()

## Live preview of the pending sound settings; BACK reverts (Audio.apply_settings re-reads the saved ones).
func _preview() -> void:
	var m := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(m, _p_mute or _p_vol <= 0.001)
	AudioServer.set_bus_volume_db(m, linear_to_db(maxf(_p_vol, 0.0001)))
	Audio.set_bus_linear("Music", _p_music, Audio.MUSIC_TRIM_DB)
	Audio.set_bus_linear("SFX", _p_sfx, Audio.SFX_TRIM_DB)
	Audio.set_bus_linear("UI", _p_sfx, Audio.SFX_TRIM_DB + 1.0)

## A 0..100 slider with its percent label: returns [slider, label, row].
func _vol_slider(cb: Callable) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var sl := HSlider.new()
	sl.min_value = 0
	sl.max_value = 100
	sl.step = 5
	sl.custom_minimum_size = Vector2(260, 34)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.focus_mode = Control.FOCUS_ALL
	_style_slider(sl)
	sl.value_changed.connect(cb)
	row.add_child(sl)
	var pct := Label.new()
	pct.custom_minimum_size = Vector2(64, 0)
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct.add_theme_font_size_override("font_size", 24)
	pct.add_theme_color_override("font_color", INK)
	row.add_child(pct)
	return [sl, pct, row]

# --- widgets -------------------------------------------------------------------------

func _row(label: String, ctrl: Control, divider := true) -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 58 if TouchMode.enabled() else 46)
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
