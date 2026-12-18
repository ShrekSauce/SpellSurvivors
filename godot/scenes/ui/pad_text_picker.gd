class_name PadTextPicker
extends CanvasLayer
## On-screen character picker so a gamepad can fill a text field (the lobby join code and the co-op name). A pressed on a
## focused LineEdit opens it (core/kbd_nav.gd). D-pad / stick move over the keys (Godot focus, core/kbd_nav.gd repeats a held
## direction), A types the key, X deletes, Y adds a space (names), RB switches upper / lower case (names), Start or the DONE
## key accepts, B / Esc cancels. A keyboard still types into the field as before (and pastes): the picker is only for pads.
## DONE writes the text into the field and emits its text_submitted, so a join-code box joins and a name box commits.
## The field can name its confirm key with the meta "pad_done" ("JOIN"), its title with "pad_title", and the keys with
## "pad_kind" ("code": A-Z 0-9 - . :   "name": the same plus lower case, space and a few marks).

signal finished(accepted: bool)

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const GOLD := Color("#ffd23f")
const COLS := 10
const DIGITS := "1234567890"
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

static var _open: PadTextPicker

var _field: LineEdit
var _kind := "code"
var _max := 12
var _text := ""
var _lower := false
var _root: Control
var _display: Label
var _grid_rows: Array = []     # Array of Array[Button]
var _chars: Dictionary = {}    # Button -> the character it types
var _shift_btn: Button
var _space_btn: Button
var _done_btn: Button
var _shown_ms := 0
var _hint: HintLine

static func is_open() -> bool:
	return _open != null and is_instance_valid(_open)

static func current() -> PadTextPicker:
	return _open if is_open() else null

## Opens the picker for `field` (no-op while one is open).
static func open_for(field: LineEdit) -> PadTextPicker:
	if is_open():
		return _open
	var p := PadTextPicker.new()
	p._field = field
	p._kind = str(field.get_meta("pad_kind", "name" if field.max_length > 0 else "code"))
	p._max = field.max_length if field.max_length > 0 else 21
	p._text = field.text
	field.get_tree().root.add_child(p)
	return p

func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_open = self
	_shown_ms = Time.get_ticks_msec()
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.12, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(NAVY, Color("#53ecff"), 4, 22, 22))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)

	var title := Label.new()
	title.text = str(_field.get_meta("pad_title", "YOUR NAME" if _kind == "name" else "ROOM OR JOIN CODE"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color.WHITE)
	col.add_child(title)

	var dp := PanelContainer.new()
	dp.add_theme_stylebox_override("panel", _box(Color("#12142b"), Color(1, 1, 1, 0.35), 2, 12, 8))
	_display = Label.new()
	_display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_display.custom_minimum_size = Vector2(620, 54)
	_display.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_display.add_theme_font_size_override("font_size", 38)
	_display.add_theme_color_override("font_color", GOLD)
	dp.add_child(_display)
	col.add_child(dp)

	var rows_chars: Array[String] = [DIGITS, "ABCDEFGHIJ", "KLMNOPQRST", "UVWXYZ" + ("-_.'" if _kind == "name" else "-.:")]
	for rc in rows_chars:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 6)
		var btns: Array = []
		for i in rc.length():
			var b := _key_button(rc[i], Vector2(58, 50))
			_chars[b] = rc[i]
			b.pressed.connect(_type.bind(b))
			row.add_child(b)
			btns.append(b)
		col.add_child(row)
		_grid_rows.append(btns)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 8)
	var bb: Array = []
	if _kind == "name":
		_shift_btn = _key_button("aA", Vector2(104, 50))
		_shift_btn.pressed.connect(_toggle_case)
		bottom.add_child(_shift_btn)
		bb.append(_shift_btn)
		_space_btn = _key_button("SPACE", Vector2(150, 50))
		_space_btn.pressed.connect(_add_space)
		bottom.add_child(_space_btn)
		bb.append(_space_btn)
	var del := _key_button("DELETE", Vector2(150, 50))
	del.pressed.connect(_backspace)
	bottom.add_child(del)
	bb.append(del)
	var cancel := _key_button("CANCEL", Vector2(150, 50))
	cancel.pressed.connect(cancel_picker)
	bottom.add_child(cancel)
	bb.append(cancel)
	_done_btn = _key_button(str(_field.get_meta("pad_done", "DONE")), Vector2(150, 50), true)
	_done_btn.pressed.connect(accept)
	bottom.add_child(_done_btn)
	bb.append(_done_btn)
	col.add_child(bottom)
	_grid_rows.append(bb)
	_wire_focus()

	_hint = HintLine.new().setup("Arrows move  ·  Enter types  ·  Backspace deletes  ·  Esc cancels",
		"{DPAD} move  ·  {A} type  ·  {X} delete  ·  " + ("{Y} space  ·  {RB} case  ·  " if _kind == "name" else "") + "{START} done  ·  {B} cancel", "", 18)
	col.add_child(_hint)
	_refresh()
	# land on the first letter (the middle of the alphabet is the shortest walk to anything)
	(_grid_rows[1][0] as Button).grab_focus.call_deferred()

func _exit_tree() -> void:
	if _open == self:
		_open = null

## Explicit focus neighbours: the picker must never hand the focus to a menu behind it.
func _wire_focus() -> void:
	for r in _grid_rows.size():
		var row: Array = _grid_rows[r]
		for c in row.size():
			var b: Button = row[c]
			b.focus_neighbor_left = row[maxi(c - 1, 0)].get_path()
			b.focus_neighbor_right = row[mini(c + 1, row.size() - 1)].get_path()
			var up: Array = _grid_rows[maxi(r - 1, 0)]
			var dn: Array = _grid_rows[mini(r + 1, _grid_rows.size() - 1)]
			b.focus_neighbor_top = up[mini(roundi(float(c) * (up.size() - 1) / maxf(row.size() - 1, 1)), up.size() - 1)].get_path()
			b.focus_neighbor_bottom = dn[mini(roundi(float(c) * (dn.size() - 1) / maxf(row.size() - 1, 1)), dn.size() - 1)].get_path()
			b.focus_next = b.get_path()
			b.focus_previous = b.get_path()

func _key_button(text: String, min_size: Vector2, go := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 24 if text.length() == 1 else 19)
	var edge := Color("#7bf0a8") if go else Color(1, 1, 1, 0.55)
	b.add_theme_stylebox_override("normal", _box(Color("#2a2f63") if not go else Color("#2f6b4c"), edge, 2, 10, 4))
	b.add_theme_stylebox_override("hover", _box(Color("#3a4080"), edge, 3, 10, 4))
	b.add_theme_stylebox_override("pressed", _box(Color("#161934"), edge, 2, 10, 4))
	b.add_theme_stylebox_override("focus", _box(Color("#4a52a3"), GOLD, 4, 10, 4))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	return b

static func _box(bg: Color, edge: Color, border: int, radius: int, margin: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(border)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin + 6
	sb.content_margin_right = margin + 6
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	return sb

func _refresh() -> void:
	_display.text = _text + ("_" if _text.length() < _max else "")
	for b in _chars:
		var ch: String = _chars[b]
		b.text = ch.to_lower() if (_lower and _kind == "name" and ch >= "A" and ch <= "Z") else ch

func _type(b: Button) -> void:
	if _text.length() >= _max:
		Audio.ui("ui_error")
		return
	var ch: String = _chars[b]
	if _lower and _kind == "name" and ch >= "A" and ch <= "Z":
		ch = ch.to_lower()
	_text += ch
	Audio.ui("ui_click")
	_refresh()

func _backspace() -> void:
	if _text.length() > 0:
		_text = _text.substr(0, _text.length() - 1)
		Audio.ui("ui_click")
	_refresh()

func _add_space() -> void:
	if _kind == "name" and _text.length() < _max and _text != "" and not _text.ends_with(" "):
		_text += " "
		_refresh()

func _toggle_case() -> void:
	_lower = not _lower
	_refresh()

## Writes the text into the field and submits it (join / commit name).
func accept() -> void:
	var f := _field
	var t := _text
	_close()
	if is_instance_valid(f):
		f.text = t
		f.text_changed.emit(t)
		f.grab_focus()
		f.text_submitted.emit(t)
	finished.emit(true)

func cancel_picker() -> void:
	var f := _field
	_close()
	if is_instance_valid(f) and f.is_visible_in_tree():
		f.grab_focus()
	finished.emit(false)

func _close() -> void:
	if _open == self:
		_open = null
	visible = false
	queue_free()

## Buttons that belong to the picker, swallowed before any screen behind it sees them.
func _input(event: InputEvent) -> void:
	if Time.get_ticks_msec() - _shown_ms < 120:
		if event is InputEventJoypadButton or event is InputEventKey:
			get_viewport().set_input_as_handled()   # the press that opened it
		return
	if event is InputEventJoypadButton:
		if not event.pressed:
			if event.button_index != JOY_BUTTON_A:   # the A release is what fires the focused key
				get_viewport().set_input_as_handled()
			return
		match event.button_index:
			JOY_BUTTON_X:
				_backspace()
			JOY_BUTTON_Y:
				_add_space()
			JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER:
				_toggle_case()
			JOY_BUTTON_START:
				accept()
			JOY_BUTTON_B:
				cancel_picker()
			JOY_BUTTON_A:
				return   # the focused key takes it (ui_accept), after the ability / stats listeners ignore it
			_:
				pass
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		cancel_picker()
