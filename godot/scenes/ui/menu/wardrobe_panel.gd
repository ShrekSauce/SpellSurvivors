class_name WardrobePanel
extends CanvasLayer
## The Wardrobe ("WIZARD SKINS"), mockup art/ui_mockups/skins_B.html: a big live 3D preview of the picked skin on the
## left (with its name, look, the achievement that unlocks it and a progress bar), and on the right a grid with one
## column per wizard and four rows (the default skin, then its three skins). Locked skins are silhouettes with a "%"
## badge. State and rules: core/meta_progress.gd (Meta: owned skins, equipped skin per wizard, achievement progress),
## data: content/skin_defs.gd. Portraits come from SkinThumbs (rendered once per session).
##
## Controls: keys / pad move the focus over the grid (W A S D / arrows, wrapping sideways; up from the top row goes to
## BACK), Space / Enter / A equips the focused skin, Q / E turn the model, Esc / B closes. Mouse and touch: click or tap
## a tile to look at it (double click equips), EQUIP button, the two arrows step through a wizard's skins, drag the
## preview to turn it. Emits `closed`.

signal closed

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const PANEL := Color("#1a1d3a")
const TILE := Color("#2b3150")
const EDGE := Color("#3a3f66")
const GOLD := Color("#ffd23f")
const CYAN := Color("#53ecff")
const GREEN := Color("#8fd16a")
const DEEP := Color("#171a35")
const SIL := Color(0.03, 0.035, 0.075)
const COLS := 6
const ROWS := 4
const TILE_H := 122.0
const PREVIEW_W := 432
const PREVIEW_H := 322

var _root: Control
var _back: LiftButton
var _count_label: Label
var _tiles: Array = []          # [col][row] -> SkinTile
var _col_heads: Array = []      # PanelContainer per wizard
var _col := 0
var _row := 0
var _thumbs: SkinThumbs

# stage (left)
var _stage_style: StyleBoxFlat
var _tag: Label
var _badge: Control
var _name: Label
var _kind: Label
var _look: Label
var _ach_box: PanelContainer
var _ach_style: StyleBoxFlat
var _ach_pill: PanelContainer
var _ach_pill_style: StyleBoxFlat
var _ach_pill_text: Label
var _ach_text: Label
var _ach_bar: ProgressBar
var _ach_val_row: HBoxContainer
var _ach_val: Label
var _equip: LiftButton
var _equip_state := ""
var _view_container: SubViewportContainer
var _vp: SubViewport
var _spin: Node3D
var _model: Node3D
var _anim: WizardAnim
var _sun: DirectionalLight3D
var _rim: DirectionalLight3D
var _env: Environment
var _shown_key := ""
var _yaw := PI + 0.5
var _dragging := false
var _hint_row: HBoxContainer
var _pad_hint: HintLine

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var shade := ColorRect.new()    # dims the park backdrop; also swallows the mouse
	shade.color = Color(14 / 255.0, 16 / 255.0, 40 / 255.0, 0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)

	var safe := Control.new()
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(safe)
	TouchMode.apply_safe(safe)

	_thumbs = SkinThumbs.new()
	add_child(_thumbs)
	_thumbs.rendered.connect(_on_thumb)

	_build_header(safe)
	_build_stage(safe)
	_build_grid(safe)
	_build_footer(safe)
	_wire_focus()
	Meta.changed.connect(_refresh)

func _exit_tree() -> void:
	if Meta.changed.is_connected(_refresh):
		Meta.changed.disconnect(_refresh)

# ---------------------------------------------------------------- building

func _build_header(safe: Control) -> void:
	_back = LiftButton.new().setup("◀ BACK", "ChunkyButton", Vector2(170, 64), 22)
	_back.position = Vector2(28, 16)
	_back.pressed.connect(close)
	safe.add_child(_back)
	var ttl := Label.new()
	ttl.text = "WARDROBE"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	ttl.offset_top = 8
	ttl.offset_bottom = 66
	ttl.add_theme_font_size_override("font_size", 44)
	ttl.add_theme_color_override("font_color", Color.WHITE)
	ttl.add_theme_color_override("font_outline_color", NAVY)
	ttl.add_theme_constant_override("outline_size", 14)
	ttl.add_theme_color_override("font_shadow_color", NAVY)
	ttl.add_theme_constant_override("shadow_offset_y", 5)
	ttl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(ttl)
	var sub := Label.new()
	sub.text = "WIZARD SKINS"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	sub.offset_top = 66
	sub.offset_bottom = 88
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", GOLD)
	sub.add_theme_color_override("font_shadow_color", NAVY)
	sub.add_theme_constant_override("shadow_offset_y", 2)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(sub)

	var chip := PanelContainer.new()
	var cs := StyleBoxFlat.new()
	cs.bg_color = NAVY
	cs.set_corner_radius_all(18)
	cs.set_border_width_all(3)
	cs.border_color = CYAN
	cs.shadow_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.45)
	cs.shadow_size = 12
	cs.content_margin_left = 22
	cs.content_margin_right = 22
	chip.add_theme_stylebox_override("panel", cs)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	chip.offset_left = -28 - 214
	chip.offset_right = -28
	chip.offset_top = 16
	chip.offset_bottom = 80
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(hb)
	var cap := _label("UNLOCKED", 12, CYAN)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(cap)
	_count_label = _label("", 30, Color.WHITE)
	hb.add_child(_count_label)
	safe.add_child(chip)

func _build_stage(safe: Control) -> void:
	var stage := Panel.new()
	stage.position = Vector2(28, 100)
	stage.size = Vector2(440, 592)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_style = StyleBoxFlat.new()
	_stage_style.bg_color = PANEL
	_stage_style.set_corner_radius_all(20)
	_stage_style.set_border_width_all(4)
	_stage_style.shadow_size = 14
	stage.add_theme_stylebox_override("panel", _stage_style)
	safe.add_child(stage)

	# live preview: a lighter well with the model's own world on top
	var well := ColorRect.new()
	well.color = TILE
	well.position = Vector2(4, 4)
	well.size = Vector2(PREVIEW_W, PREVIEW_H)
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(well)
	_view_container = SubViewportContainer.new()
	_view_container.stretch = true
	_view_container.position = well.position
	_view_container.size = well.size
	_view_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_view_container.gui_input.connect(_on_view_input)
	stage.add_child(_view_container)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view_container.add_child(_vp)
	_build_preview_world()

	_tag = _pill_label(stage, Vector2(16, 16), CYAN)
	_badge = WizardSelect.LockBadge.new()
	_badge.size = Vector2(42, 42)
	_badge.position = Vector2(440 - 42 - 18, 14)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_badge)
	var prev := _arrow(false)
	prev.position = Vector2(14, 140)
	prev.pressed.connect(_step.bind(-1))
	stage.add_child(prev)
	var next := _arrow(true)
	next.position = Vector2(440 - 14 - 44, 140)
	next.pressed.connect(_step.bind(1))
	stage.add_child(next)

	# info block under the preview
	var info := VBoxContainer.new()
	info.position = Vector2(18, 340)
	info.size = Vector2(404, 160)
	info.add_theme_constant_override("separation", 3)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(info)
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 8)
	nrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name = _label("", 32, Color.WHITE)
	nrow.add_child(_name)
	_kind = _label("", 12, CYAN)
	_kind.size_flags_vertical = Control.SIZE_SHRINK_END
	_kind.add_theme_constant_override("line_spacing", 0)
	nrow.add_child(_kind)
	info.add_child(nrow)
	_look = _label("", 13, Color(1, 1, 1, 0.8))
	_look.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_look.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_look.custom_minimum_size = Vector2(404, 20)
	info.add_child(_look)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(gap)

	_ach_box = PanelContainer.new()
	_ach_style = StyleBoxFlat.new()
	_ach_style.bg_color = DEEP
	_ach_style.set_corner_radius_all(12)
	_ach_style.set_border_width_all(2)
	_ach_style.content_margin_left = 12
	_ach_style.content_margin_right = 12
	_ach_style.content_margin_top = 8
	_ach_style.content_margin_bottom = 9
	_ach_box.add_theme_stylebox_override("panel", _ach_style)
	_ach_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(_ach_box)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 4)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ach_box.add_child(av)
	var prow := HBoxContainer.new()
	prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ach_pill = PanelContainer.new()
	_ach_pill_style = StyleBoxFlat.new()
	_ach_pill_style.set_corner_radius_all(99)
	_ach_pill_style.content_margin_left = 9
	_ach_pill_style.content_margin_right = 9
	_ach_pill.add_theme_stylebox_override("panel", _ach_pill_style)
	_ach_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ach_pill_text = _label("", 10, NAVY)
	_ach_pill.add_child(_ach_pill_text)
	prow.add_child(_ach_pill)
	av.add_child(prow)
	_ach_text = _label("", 16, Color.WHITE)
	_ach_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ach_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ach_text.custom_minimum_size = Vector2(378, 22)
	av.add_child(_ach_text)
	_ach_bar = ProgressBar.new()
	_ach_bar.show_percentage = false
	_ach_bar.max_value = 100.0
	_ach_bar.custom_minimum_size = Vector2(0, 14)
	_ach_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = EDGE
	bg.set_corner_radius_all(7)
	bg.set_border_width_all(2)
	bg.border_color = Color("#0f1128")
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#43d6ec")
	fill.set_corner_radius_all(5)
	_ach_bar.add_theme_stylebox_override("background", bg)
	_ach_bar.add_theme_stylebox_override("fill", fill)
	av.add_child(_ach_bar)
	_ach_val_row = HBoxContainer.new()
	_ach_val_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var best := _label("Best so far", 12, CYAN)
	best.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	best.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ach_val_row.add_child(best)
	_ach_val = _label("", 12, CYAN)
	_ach_val_row.add_child(_ach_val)
	av.add_child(_ach_val_row)

	_equip = LiftButton.new().setup("EQUIP", "ChunkyButtonGo", Vector2(404, 62), 26)
	_equip.position = Vector2(18, 592 - 16 - 62)
	_equip.pressed.connect(_on_equip)
	_equip.button.focus_mode = Control.FOCUS_NONE   # keys / pad equip from the grid itself (Space on the tile)
	stage.add_child(_equip)

func _build_preview_world() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_CLEAR_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.62, 0.66, 0.85)
	_env.ambient_light_energy = 0.75
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 0.95
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-40, -35, 0)
	_sun.light_color = Color(1.0, 0.95, 0.86)
	_sun.light_energy = 1.1
	_vp.add_child(_sun)
	_rim = DirectionalLight3D.new()
	_rim.rotation_degrees = Vector3(-20, 150, 0)
	_rim.light_color = Color(0.7, 0.85, 1.0)
	_rim.light_energy = 0.5
	_vp.add_child(_rim)
	var disc := MeshInstance3D.new()    # the little floor the wizard stands on
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.62
	cyl.bottom_radius = 0.68
	cyl.height = 0.05
	disc.mesh = cyl
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color("#232845")
	dm.roughness = 0.9
	disc.material_override = dm
	disc.position.y = -0.025
	_vp.add_child(disc)
	_spin = Node3D.new()
	_vp.add_child(_spin)
	var cam := Camera3D.new()
	cam.fov = 30.0
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.8, 3.25), Vector3(0, 0.6, 0))

func _build_grid(safe: Control) -> void:
	var gw := Control.new()
	gw.position = Vector2(490, 100)
	gw.size = Vector2(762, 56 + 10 + ROWS * TILE_H + (ROWS - 1) * 10)
	gw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(gw)
	var heads := HBoxContainer.new()
	heads.size = Vector2(762, 56)
	heads.add_theme_constant_override("separation", 10)
	heads.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gw.add_child(heads)
	var defs := WizardDef.all()
	for c in COLS:
		var head := PanelContainer.new()
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.custom_minimum_size = Vector2(0, 56)
		head.mouse_filter = Control.MOUSE_FILTER_STOP
		head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		head.gui_input.connect(_on_head_input.bind(c))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(v)
		v.add_child(_label(defs[c].display_name, 16, Color.WHITE))
		v.add_child(_label(defs[c].element, 9, defs[c].accent_color))
		heads.add_child(head)
		_col_heads.append(head)
	var grid := GridContainer.new()
	grid.columns = COLS
	grid.position = Vector2(0, 66)
	grid.size = Vector2(762, ROWS * TILE_H + (ROWS - 1) * 10)
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	gw.add_child(grid)
	for c in COLS:
		_tiles.append([])
	for r in ROWS:
		for c in COLS:
			var t := SkinTile.new()
			t.setup(defs[c], r)
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			t.focus_entered.connect(_select.bind(c, r))
			t.activated.connect(_on_equip)
			grid.add_child(t)
			_tiles[c].append(t)

func _build_footer(safe: Control) -> void:
	var foot := HBoxContainer.new()
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_left = 490
	foot.offset_right = -28
	foot.offset_top = -30
	foot.offset_bottom = -6
	foot.add_theme_constant_override("separation", 18)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(foot)
	var leg := HBoxContainer.new()
	leg.add_theme_constant_override("separation", 14)
	leg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for e in [["equipped", GOLD, true], ["% to unlock", CYAN, true], ["lock = not yet earned", GOLD, false]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if e[2]:
			var dot := Control.new()
			dot.custom_minimum_size = Vector2(11, 11)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var col: Color = e[1]
			dot.draw.connect(func(): dot.draw_circle(Vector2(5.5, 5.5), 5.5, col))
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(dot)
		else:
			var sw := ColorRect.new()
			sw.color = e[1]
			sw.custom_minimum_size = Vector2(11, 11)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(sw)
		h.add_child(_label(e[0], 12, Color("#e6ebff")))
		leg.add_child(h)
	foot.add_child(leg)
	_hint_row = HBoxContainer.new()
	_hint_row.add_theme_constant_override("separation", 6)
	_hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(_hint_row)
	if TouchMode.enabled():
		_hint_row.add_child(_label("Tap a skin to look · EQUIP to wear it · drag the model to turn it", 12, Color("#e6ebff")))
	else:
		for k in [["W A S D", "move"], ["SPACE", "equip"], ["Q / E", "turn model"]]:
			_hint_row.add_child(_key_chip(k[0]))
			var l := _label(k[1], 12, Color("#e6ebff"))
			_hint_row.add_child(l)
			var sp := Control.new()
			sp.custom_minimum_size = Vector2(8, 0)
			sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_hint_row.add_child(sp)
	_pad_hint = HintLine.new().setup("", "{DPAD} move  ·  {A} equip  ·  {LB} {RB} turn the model  ·  {B} back", "", 14)   # swapped in for the key chips while a pad is in use
	_pad_hint.align = HORIZONTAL_ALIGNMENT_LEFT
	_pad_hint.outline_size = 0
	_pad_hint.color = Color("#e6ebff")
	_pad_hint.visible = false
	foot.add_child(_pad_hint)

func _wire_focus() -> void:
	for c in COLS:
		for r in ROWS:
			var t: SkinTile = _tiles[c][r]
			t.focus_neighbor_left = _tiles[(c + COLS - 1) % COLS][r].get_path()
			t.focus_neighbor_right = _tiles[(c + 1) % COLS][r].get_path()
			t.focus_neighbor_top = _tiles[c][r - 1].get_path() if r > 0 else _back.button.get_path()
			t.focus_neighbor_bottom = _tiles[c][r + 1].get_path() if r < ROWS - 1 else t.get_path()
	_back.button.focus_neighbor_top = _back.button.get_path()
	_back.button.focus_neighbor_left = _back.button.get_path()
	_back.button.focus_neighbor_right = _back.button.get_path()
	_back.button.focus_neighbor_bottom = _tiles[0][0].get_path()

# ---------------------------------------------------------------- small widgets

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## A small filled pill with a label ("ORBIT · ARCANE"); returns the label.
func _pill_label(parent: Control, at: Vector2, fill: Color) -> Label:
	var p := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = fill
	st.set_corner_radius_all(99)
	st.content_margin_left = 9
	st.content_margin_right = 9
	p.add_theme_stylebox_override("panel", st)
	p.position = at
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label("", 10, NAVY)
	p.add_child(l)
	parent.add_child(p)
	return l

func _key_chip(text: String) -> Control:
	var p := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color.WHITE
	st.set_corner_radius_all(7)
	st.set_border_width_all(2)
	st.border_color = NAVY
	st.shadow_color = NAVY
	st.shadow_size = 1
	st.shadow_offset = Vector2(0, 2)
	st.content_margin_left = 6
	st.content_margin_right = 6
	st.content_margin_top = 1
	st.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(_label(text, 12, NAVY))
	return p

func _arrow(right: bool) -> RoundArrow:
	var a := RoundArrow.new()
	a.right = right
	a.size = Vector2(44, 44)
	a.custom_minimum_size = Vector2(44, 44)
	return a

# ---------------------------------------------------------------- open / close

## Shows the Wardrobe with `wizard_id`'s worn skin (or `skin_id`, when given) selected.
func open(wizard_id := "", skin_id := "") -> void:
	visible = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_thumbs.fill()
	var wid := wizard_id if wizard_id != "" else GameSettings.wizard
	var sid := skin_id if skin_id != "" else Meta.skin_of(wid)
	var col := 0
	for i in WizardDef.all().size():
		if WizardDef.all()[i].id == wid:
			col = i
	var row := 0
	var d := SkinDefs.by_id(sid)
	if not d.is_empty():
		row = SkinDefs.for_wizard(String(d.wizard)).find(d) + 1
		col = _col_of(String(d.wizard))
	_shown_key = ""
	_col = col
	_row = row
	_refresh()
	if not TouchMode.enabled():
		_tiles[col][row].grab_focus()

func close() -> void:
	visible = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	closed.emit()

func _col_of(wizard_id: String) -> int:
	for i in WizardDef.all().size():
		if WizardDef.all()[i].id == wizard_id:
			return i
	return 0

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _process(delta: float) -> void:
	if not visible:
		return
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_Q) or Pad.is_held(JOY_BUTTON_LEFT_SHOULDER):
		turn -= 1.0
	if Input.is_physical_key_pressed(KEY_E) or Pad.is_held(JOY_BUTTON_RIGHT_SHOULDER):
		turn += 1.0
	var rx := Pad.axis(JOY_AXIS_RIGHT_X)   # right stick turns the model too
	if absf(rx) > maxf(GameSettings.pad_deadzone, 0.2):
		turn += rx
	_hint_row.visible = not Pad.active
	_pad_hint.visible = Pad.active
	_yaw += (turn * 2.6 + (0.0 if _dragging or turn != 0.0 else 0.35)) * delta
	_spin.rotation.y = _yaw
	if _anim:
		_anim.update(delta, 0.0)

func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_view_container.accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_yaw += event.relative.x * 0.012
		_view_container.accept_event()
	elif event is InputEventScreenDrag:
		_yaw += event.relative.x * 0.012
		_view_container.accept_event()

func _on_head_input(event: InputEvent, col: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var wid: String = WizardDef.all()[col].id
		var worn := Meta.skin_of(wid)
		var row := 0 if worn == "" else SkinDefs.for_wizard(wid).find(SkinDefs.by_id(worn)) + 1
		_tiles[col][row].grab_focus()
		_select(col, row)

# ---------------------------------------------------------------- selection and state

func _select(col: int, row: int) -> void:
	if not visible:
		return
	if col != _col or row != _row:
		Audio.ui("ui_select_wizard")
	_col = col
	_row = row
	_refresh()

## Steps through the three skins and the default of the current wizard (the stage's arrows).
func _step(dir: int) -> void:
	var r := (_row + dir + ROWS) % ROWS
	_tiles[_col][r].grab_focus()
	_select(_col, r)

func _skin_at(col: int, row: int) -> String:
	if row == 0:
		return SkinDefs.DEFAULT
	return String(SkinDefs.for_wizard(WizardDef.all()[col].id)[row - 1].id)

func _on_thumb(wizard_id: String, skin_id: String) -> void:
	var c := _col_of(wizard_id)
	var r := 0 if skin_id == "" else SkinDefs.for_wizard(wizard_id).find(SkinDefs.by_id(skin_id)) + 1
	(_tiles[c][r] as SkinTile).refresh(_state_of(c, r))

## {skin, owned, equipped, locked_wizard, info} of one cell.
func _state_of(col: int, row: int) -> Dictionary:
	var wid: String = WizardDef.all()[col].id
	var sid := _skin_at(col, row)
	return {"wizard": wid, "skin": sid, "owned": Meta.owns_skin(sid), "equipped": Meta.skin_of(wid) == sid,
		"wizard_locked": not Meta.is_unlocked(wid), "info": Meta.skin_info(sid)}

func _refresh() -> void:
	if _count_label == null or _tiles.is_empty():
		return
	_count_label.text = "%d / %d" % [Meta.owned_skin_count(), SkinDefs.count()]
	for c in COLS:
		var head: PanelContainer = _col_heads[c]
		var def: WizardDef = WizardDef.all()[c]
		var cur := c == _col
		var locked := not Meta.is_unlocked(def.id)
		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(12)
		st.set_border_width_all(3)
		st.bg_color = def.accent_color if cur else NAVY
		st.border_color = EDGE if locked and not cur else def.accent_color
		head.add_theme_stylebox_override("panel", st)
		head.modulate.a = 0.55 if locked and not cur else 1.0
		var v: VBoxContainer = head.get_child(0)
		(v.get_child(0) as Label).add_theme_color_override("font_color", NAVY if cur else Color.WHITE)
		(v.get_child(1) as Label).add_theme_color_override("font_color", NAVY if cur else def.accent_color)
		for r in ROWS:
			(_tiles[c][r] as SkinTile).refresh(_state_of(c, r))
	_update_stage()

func _update_stage() -> void:
	var st := _state_of(_col, _row)
	var def: WizardDef = WizardDef.all()[_col]
	var sid: String = st.skin
	var sd := SkinDefs.by_id(sid)
	var owned: bool = st.owned
	var wl: bool = st.wizard_locked
	var can := owned and not wl
	_stage_style.border_color = def.accent_color
	_stage_style.shadow_color = Color(def.accent_color.r, def.accent_color.g, def.accent_color.b, 0.4)
	_tag.text = "%s · %s" % [def.display_name.to_upper(), def.element]
	_badge.visible = not can
	_name.text = SkinDefs.display_name(sid)
	_kind.text = "DEFAULT" if sid == "" else "SKIN"
	_kind.add_theme_color_override("font_color", def.accent_color)
	_look.text = ("The classic %s" % def.display_name) if sid == "" else String(sd.look)
	# achievement box
	if wl:
		_ach_style.border_color = GOLD
		_ach_pill_style.bg_color = GOLD
		_ach_pill_text.text = "WIZARD LOCKED"
		var wi := Meta.unlock_info(def.id)
		_ach_text.text = "Unlock %s first: %s" % [def.display_name, String(wi.get("text", ""))]
		_ach_bar.visible = false
		_ach_val_row.visible = false
	elif owned:
		_ach_style.border_color = GREEN
		_ach_pill_style.bg_color = GREEN
		_ach_pill_text.text = "UNLOCKED"
		_ach_text.text = "Always available" if sid == "" else String(sd.text)
		_ach_bar.visible = false
		_ach_val_row.visible = false
	else:
		var info: Dictionary = st.info
		_ach_style.border_color = GOLD
		_ach_pill_style.bg_color = GOLD
		_ach_pill_text.text = "TO UNLOCK"
		_ach_text.text = String(info.text)
		_ach_bar.visible = true
		_ach_bar.value = maxf(float(info.pct), 3.0)
		_ach_val_row.visible = true
		_ach_val.text = "%s / %s" % [info.have_text, info.need_text]
	# equip button
	var state := "equipped" if st.equipped else ("equip" if can else "locked")
	_equip.button.text = {"equipped": "EQUIPPED ✓", "equip": "EQUIP", "locked": "LOCKED"}[state]
	_equip.button.disabled = state == "locked"
	_style_equip(state)
	# preview
	var key := "%s/%s" % [def.id, sid]
	if key != _shown_key:
		_shown_key = key
		_show_model(def.id, sid, can and Meta.owns_skin(sid))
	_dim_preview(not can)

func _style_equip(state: String) -> void:
	var b := _equip.button
	if state == "equipped":
		for s in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(s, LiftButton._flat(GOLD, 12, 3, NAVY, true))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color", "font_focus_color"]:
			b.add_theme_color_override(c, NAVY)
	elif state == "locked":
		for s in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(s, LiftButton._flat(Color("#d9d9d9"), 12, 3, Color("#7a7a7a"), true))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color("#8a8a8a"))
	else:
		for s in ["normal", "hover", "pressed", "disabled"]:
			b.remove_theme_stylebox_override(s)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color", "font_focus_color"]:
			b.remove_theme_color_override(c)

func _show_model(wizard_id: String, skin_id: String, animate: bool) -> void:
	if _model:
		_model.queue_free()
	_model = SkinDefs.scene_for(wizard_id, skin_id).instantiate() as Node3D
	_spin.add_child(_model)
	_anim = WizardAnim.new(_model)
	SkinFx.setup(_anim, skin_id)
	if animate:
		_anim.play_showoff()

## A skin that is not yours (or a locked wizard) is shown, but dimmed, like the mockup.
func _dim_preview(on: bool) -> void:
	_sun.light_energy = 0.4 if on else 1.1
	_rim.light_energy = 0.25 if on else 0.5
	_env.ambient_light_energy = 0.3 if on else 0.75

func _on_equip() -> void:
	if not visible:
		return
	var st := _state_of(_col, _row)
	if st.wizard_locked or not st.owned:
		Audio.ui("ui_error")
		(_tiles[_col][_row] as SkinTile).shake()
		return
	if st.equipped:
		return
	if Meta.equip_skin(st.wizard, st.skin):
		Audio.ui("ui_buy")
		(_tiles[_col][_row] as SkinTile).pulse()
		if _anim:
			_anim.play_showoff()
	else:
		Audio.ui("ui_error")


## One grid cell: portrait, name, equipped check or "%" badge, padlock. Focusable (keys / pad), clickable.
class SkinTile extends Control:
	signal activated

	var _style: StyleBoxFlat
	var _panel: Panel
	var _holder: Control
	var _pic: TextureRect
	var _nm: Label
	var _pct: PanelContainer
	var _pct_label: Label
	var _eq: Control
	var _lock: Control
	var _hover := false
	var _tween: Tween
	var _wizard: WizardDef

	func setup(wiz: WizardDef, _row: int) -> void:
		_wizard = wiz
		custom_minimum_size = Vector2(0, TILE_H)
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_holder = Control.new()
		_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_holder)
		_panel = Panel.new()
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_style = StyleBoxFlat.new()
		_style.bg_color = TILE
		_style.set_corner_radius_all(14)
		_style.set_border_width_all(3)
		_style.border_color = EDGE
		_panel.add_theme_stylebox_override("panel", _style)
		_holder.add_child(_panel)
		var well := ColorRect.new()
		well.color = Color("#252a4a")
		well.mouse_filter = Control.MOUSE_FILTER_IGNORE
		well.position = Vector2(4, 4)
		well.anchor_right = 1.0
		well.offset_right = -4
		well.offset_bottom = 4 + 88
		_holder.add_child(well)
		_pic = TextureRect.new()
		_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pic.position = Vector2(4, 4)
		_pic.anchor_right = 1.0
		_pic.offset_right = -4
		_pic.offset_bottom = 4 + 88
		_holder.add_child(_pic)
		_nm = Label.new()
		_nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_nm.add_theme_font_size_override("font_size", 12)
		_nm.add_theme_color_override("font_color", Color.WHITE)
		_nm.clip_text = true
		_nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_nm.anchor_right = 1.0
		_nm.anchor_top = 1.0
		_nm.anchor_bottom = 1.0
		_nm.offset_left = 3
		_nm.offset_right = -3
		_nm.offset_top = -26
		_nm.offset_bottom = -3
		_nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_holder.add_child(_nm)
		_pct = PanelContainer.new()
		var ps := StyleBoxFlat.new()
		ps.bg_color = DEEP
		ps.set_corner_radius_all(10)
		ps.set_border_width_all(2)
		ps.border_color = CYAN
		ps.content_margin_left = 5
		ps.content_margin_right = 5
		ps.content_margin_top = 0
		ps.content_margin_bottom = 0
		_pct.add_theme_stylebox_override("panel", ps)
		_pct.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pct_label = Label.new()
		_pct_label.add_theme_font_size_override("font_size", 11)
		_pct_label.add_theme_color_override("font_color", CYAN)
		_pct_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pct.add_child(_pct_label)
		_pct.anchor_left = 1.0
		_pct.anchor_right = 1.0
		_pct.offset_left = -50
		_pct.offset_right = -6
		_pct.offset_top = 8
		_pct.offset_bottom = 28
		_holder.add_child(_pct)
		_eq = EquippedMark.new()
		_eq.anchor_left = 1.0
		_eq.anchor_right = 1.0
		_eq.offset_left = -28
		_eq.offset_right = -8
		_eq.offset_top = 8
		_eq.offset_bottom = 28
		_eq.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.add_child(_eq)
		_lock = WizardSelect.LockBadge.new()
		_lock.position = Vector2(-6, -6)
		_lock.size = Vector2(26, 26)
		_lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.add_child(_lock)
		mouse_entered.connect(func(): _hover = true; _restyle())
		mouse_exited.connect(func(): _hover = false; _restyle())
		focus_entered.connect(_restyle)
		focus_exited.connect(_restyle)

	## `st` = WardrobePanel._state_of
	func refresh(st: Dictionary) -> void:
		var owned: bool = st.owned
		var wl: bool = st.wizard_locked
		var shown := owned and not wl
		var tex := SkinThumbs.texture(st.wizard, st.skin)
		_pic.texture = tex
		_pic.modulate = Color.WHITE if shown else SIL
		_nm.text = SkinDefs.display_name(st.skin)
		_lock.visible = not shown
		_eq.visible = st.equipped and shown
		var info: Dictionary = st.info
		_pct.visible = not owned and not wl and not info.is_empty()
		if _pct.visible:
			_pct_label.text = "%d%%" % int(info.pct)
		_holder.modulate.a = 0.5 if wl else 1.0
		_restyle()

	func _restyle() -> void:
		var lit := has_focus()
		_style.border_color = Color.WHITE if lit else (CYAN.darkened(0.3) if _hover else EDGE)
		_style.shadow_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.8) if lit else Color(0, 0, 0, 0)
		_style.shadow_size = 14 if lit else 0
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(_holder, "scale", Vector2.ONE * (1.05 if lit else 1.0), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_holder.pivot_offset = size / 2.0
		z_index = 5 if lit else 0

	func shake() -> void:
		var tw := create_tween()
		for x in [6.0, -6.0, 4.0, -4.0, 0.0]:
			tw.tween_property(_holder, "position:x", x, 0.04)

	func pulse() -> void:
		_holder.pivot_offset = size / 2.0
		var tw := create_tween()
		_holder.scale = Vector2.ONE * 1.14
		tw.tween_property(_holder, "scale", Vector2.ONE * 1.05, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()              # focus_entered selects the tile
			if event.double_click:
				activated.emit()
			accept_event()
		elif event.is_action_pressed("ui_accept"):
			accept_event()
			activated.emit()


## Gold circle with a check (the equipped marker of a tile).
class EquippedMark extends Control:
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		draw_circle(c, r, NAVY)
		draw_circle(c, r - 2.0, GOLD)
		draw_polyline(PackedVector2Array([c + Vector2(-r * 0.42, 0), c + Vector2(-r * 0.1, r * 0.34), c + Vector2(r * 0.46, -r * 0.34)]),
			NAVY, 2.4, true)


## The stage's round white arrow button (previous / next skin of the wizard).
class RoundArrow extends Control:
	signal pressed
	var right := true
	var _hover := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func(): _hover = true; queue_redraw())
		mouse_exited.connect(func(): _hover = false; queue_redraw())

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			pressed.emit()

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 2.0
		draw_circle(c + Vector2(0, 3), r + 2.0, NAVY)
		draw_circle(c, r + 2.0, NAVY)
		draw_circle(c, r, Color("#fff6c0") if _hover else Color.WHITE)
		var s := 1.0 if right else -1.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(-5 * s, -8), c + Vector2(7 * s, 0), c + Vector2(-5 * s, 8)]), NAVY)
