class_name MapSelect
extends CanvasLayer
## "Choose your map" step, in the wizard select's card style: one navy card per map with a top-down thumbnail
## (assets/maps/<id>_thumb.png, a screenshot of the map) and its name. Mouse, left / right / 1-4, Enter starts,
## Esc / BACK steps back. It never starts the run itself: it emits `chosen(map_id)` (solo: the menu starts the run;
## co-op lobby: the host's pick goes to Net.set_map).

signal chosen(map_id: String)
signal closed

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const NAVY_EDGE := Color("#3a3f66")
const PIC_BG := Color("#2b3150")
## Order = card order. `tag` is the small coloured line above the name.
const MAPS: Array[Dictionary] = [
	{"id": "park", "name": "Sunlit Park", "tag": "OPEN GROUND", "color": Color("#8fd16a"),
		"blurb": "Meadow, pond and boulders", "thumb": "res://assets/maps/park_thumb.png"},
	{"id": "graveyard", "name": "Graveyard", "tag": "TWILIGHT", "color": Color("#aeffdb"),
		"blurb": "Ruined chapel, ring road, fog", "thumb": "res://assets/maps/graveyard_thumb.png"},
	# Extra maps (4x the area, a fixed boss arena with a beacon + screen-edge arrow): same look, small BIG tag.
	{"id": "park_big", "name": "Valley Run", "tag": "OPEN GROUND", "color": Color("#8fd16a"), "big": true,
		"blurb": "A big valley with a lake, hedge garden and fairground", "thumb": "res://assets/maps/park_big_thumb.png"},
	{"id": "graveyard_big", "name": "Fogmoor Crossing", "tag": "TWILIGHT", "color": Color("#aeffdb"), "big": true,
		"blurb": "Bell tower, fogmoor and the Ossuary Pit", "thumb": "res://assets/maps/graveyard_big_thumb.png"},
]
const ROW_WIDTH := 1200.0   # all cards plus gaps fit this (1280 px wide screens)

var selected := 0
var _cards: Array[MapCard] = []
var _back: LiftButton
var _go: LiftButton
var _root: Control

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(20 / 255.0, 20 / 255.0, 40 / 255.0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var title := Label.new()
	title.text = "CHOOSE YOUR MAP"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 30
	title.offset_bottom = 110
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_outline_color", NAVY)
	title.add_theme_constant_override("outline_size", 18)
	title.add_theme_color_override("font_shadow_color", NAVY)
	title.add_theme_constant_override("shadow_offset_y", 7)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(title)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 120
	center.offset_bottom = -120
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var row := HBoxContainer.new()
	var gap := 40.0 if MAPS.size() <= 2 else 24.0
	var card_w := minf(MapCard.WIDTH, (ROW_WIDTH - gap * (MAPS.size() - 1)) / MAPS.size())
	row.add_theme_constant_override("separation", int(gap))
	center.add_child(row)
	for i in MAPS.size():
		var c := MapCard.new()
		c.setup(MAPS[i], i, card_w)
		c.focus_entered.connect(select.bind(i))
		c.activated.connect(_on_go)
		row.add_child(c)
		_cards.append(c)
	_back = LiftButton.new().setup("BACK", "ChunkyButton", Vector2(190, 62), 28)
	_go = LiftButton.new().setup("START RUN", "ChunkyButtonGo", Vector2(320, 72), 36)
	_back.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_back.offset_left = 64
	_back.offset_top = -92
	_back.offset_right = 64 + 190
	_back.offset_bottom = -92 + 62
	_go.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_go.offset_left = -160
	_go.offset_right = 160
	_go.offset_top = -100
	_go.offset_bottom = -28
	_root.add_child(_back)
	_root.add_child(_go)
	_back.pressed.connect(close)
	_go.pressed.connect(_on_go)
	for i in _cards.size():
		var c := _cards[i]
		c.focus_neighbor_left = _cards[maxi(i - 1, 0)].get_path()
		c.focus_neighbor_right = _cards[mini(i + 1, _cards.size() - 1)].get_path()
		c.focus_neighbor_top = c.get_path()
		c.focus_neighbor_bottom = _go.button.get_path()
	_go.button.focus_neighbor_top = _cards[0].get_path()
	_go.button.focus_neighbor_left = _back.button.get_path()
	_go.button.focus_neighbor_right = _go.button.get_path()
	_go.button.focus_neighbor_bottom = _go.button.get_path()
	_back.button.focus_neighbor_top = _cards[0].get_path()
	_back.button.focus_neighbor_left = _back.button.get_path()
	_back.button.focus_neighbor_right = _go.button.get_path()
	_back.button.focus_neighbor_bottom = _back.button.get_path()

func set_go_text(text: String) -> void:
	_go.button.text = text

func open(map_id: String) -> void:
	visible = true
	var idx := 0
	for i in MAPS.size():
		if MAPS[i].id == map_id:
			idx = i
	select(idx)
	_cards[idx].grab_focus()

func close() -> void:
	visible = false
	_go.button.text = "START RUN"
	closed.emit()

func select(i: int) -> void:
	selected = clampi(i, 0, _cards.size() - 1)
	for k in _cards.size():
		_cards[k].set_selected(k == selected)

func selected_id() -> String:
	return MAPS[selected].id

func _on_go() -> void:
	if visible:
		chosen.emit(selected_id())

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.keycode - KEY_1
		if n >= 0 and n < _cards.size():
			get_viewport().set_input_as_handled()
			select(n)
			_cards[n].grab_focus()


## One map card: navy panel, thumbnail, tag, name, blurb.
class MapCard extends Control:
	signal activated

	const WIDTH := 430.0   # the widest a card gets (2 maps); more maps shrink every card to fit one row
	const LIFT := 8.0

	var info: Dictionary
	var _style: StyleBoxFlat
	var _holder: Control
	var _selected := false
	var _hover := false
	var _tween: Tween

	func setup(p_info: Dictionary, index: int, width := WIDTH) -> void:
		info = p_info
		var well_h := roundf((width - 16.0) * 222.0 / 414.0)
		var small := width < 400.0
		var height := well_h + (104.0 if small else 138.0)
		custom_minimum_size = Vector2(width, height + LIFT)
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_holder = Control.new()
		_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_holder.offset_top = LIFT
		add_child(_holder)
		var panel := Panel.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_style = StyleBoxFlat.new()
		_style.bg_color = NAVY
		_style.set_corner_radius_all(16)
		_style.set_border_width_all(3)
		panel.add_theme_stylebox_override("panel", _style)
		_holder.add_child(panel)
		var well := ColorRect.new()
		well.color = PIC_BG
		well.mouse_filter = Control.MOUSE_FILTER_IGNORE
		well.position = Vector2(8, 8)
		well.size = Vector2(width - 16, well_h)
		_holder.add_child(well)
		var pic := TextureRect.new()
		pic.texture = load(info.thumb) as Texture2D
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.position = well.position
		pic.size = well.size
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.add_child(pic)
		var num := Label.new()
		num.text = str(index + 1)
		num.position = Vector2(18, 12)
		num.add_theme_font_size_override("font_size", 22)
		num.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
		num.add_theme_color_override("font_outline_color", NAVY)
		num.add_theme_constant_override("outline_size", 8)
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.add_child(num)
		var col := VBoxContainer.new()
		col.position = Vector2(10, well_h + 16)
		col.size = Vector2(width - 20, height - well_h - 20)
		col.add_theme_constant_override("separation", 0)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.add_child(col)
		col.add_child(_label(info.tag, 15 if small else 17, info.color, 0))
		col.add_child(_label(info.name, 30 if small else 40, Color.WHITE, 0))
		if info.get("big", false):
			_add_big_tag(width)
		pass # blurb hidden (user request)  #col.add_child(_label(info.blurb, 18, Color(1, 1, 1, 0.85), 0))
		mouse_entered.connect(func(): _hover = true; _refresh())
		mouse_exited.connect(func(): _hover = false; _refresh())
		focus_entered.connect(_refresh)
		focus_exited.connect(_refresh)
		set_selected(false)

	## Small "BIG" pill in the picture's top-right corner.
	func _add_big_tag(width: float) -> void:
		var tag := Label.new()
		tag.text = "BIG"
		tag.add_theme_font_size_override("font_size", 18)
		tag.add_theme_color_override("font_color", NAVY)
		var sb := StyleBoxFlat.new()
		sb.bg_color = info.color
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 1
		sb.content_margin_bottom = 2
		tag.add_theme_stylebox_override("normal", sb)
		tag.position = Vector2(width - 16.0 - 52.0, 14)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.add_child(tag)

	func _label(text: String, size: int, color: Color, outline: int) -> Label:
		var l := Label.new()
		l.text = text
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", color)
		if outline > 0:
			l.add_theme_color_override("font_outline_color", NAVY)
			l.add_theme_constant_override("outline_size", outline)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return l

	func set_selected(on: bool) -> void:
		_selected = on
		_refresh()

	func _refresh() -> void:
		var accent: Color = info.color
		var lit := _selected
		_style.border_color = accent if lit else (accent.darkened(0.35) if _hover else NAVY_EDGE)
		_style.shadow_color = Color(accent.r, accent.g, accent.b, 0.75 if lit else 0.0)
		_style.shadow_size = 22 if lit else 0
		_style.shadow_offset = Vector2.ZERO
		var up := -LIFT if (_selected or _hover) else 0.0
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(_holder, "offset_top", LIFT + up, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()
			if event.double_click:
				activated.emit()
			accept_event()
		elif event.is_action_pressed("ui_accept"):
			accept_event()
			activated.emit()
