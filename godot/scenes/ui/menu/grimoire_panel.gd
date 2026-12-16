class_name GrimoirePanel
extends CanvasLayer
## Grimoire: every fusion and evolution recipe as a tile. Discovered ones show their icon, name and ingredients;
## the rest are "???" with the parents' icons as a hint. Reachable from the pause menu. Works while paused.

signal closed

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const INK := Color("#222222")
const GOLD := Color("#e0a800")
const PRISM := Color("#7a5cff")
const TILE := Vector2(140, 112)

var _root: Control
var _body: VBoxContainer
var _close: LiftButton

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "EndPanel"
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var h := Label.new()
	h.text = "GRIMOIRE"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 40)
	h.add_theme_color_override("font_color", INK)
	box.add_child(h)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1050, 540)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_close = LiftButton.new().setup("BACK", "ChunkyButton", Vector2(240, 56), 26)
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_close)
	_close.pressed.connect(close)

func open() -> void:
	_rebuild()
	visible = true
	_close.grab()

func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _rebuild() -> void:
	for c in _body.get_children():
		c.queue_free()
	var cfg := Sim.PROGRESSION
	_section("FUSIONS", cfg.fusion_pool, GOLD)
	_section("EVOLUTIONS", cfg.evolution_pool, PRISM)

func _section(title: String, defs: Array, accent: Color) -> void:
	var found := 0
	for d in defs:
		if Grimoire.is_discovered(d.id):
			found += 1
	var l := Label.new()
	l.text = "%s   %d / %d" % [title, found, defs.size()]
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", accent)
	_body.add_child(l)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(grid)
	for d in defs:
		grid.add_child(_tile(d, accent))

func _icon(tex: Texture2D, shape: String, color: Color, side: float, dark := false) -> Control:
	var i := IconView.new()
	i.texture = tex
	i.shape = shape
	i.color = color
	i.custom_minimum_size = Vector2(side, side)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dark:
		i.modulate = Color(0.1, 0.1, 0.16, 0.85)
	return i

func _ingredient_icons(d: SpellDef) -> Array:
	var out: Array = []
	if d.is_fusion():
		for pid in d.fusion_parents:
			out.append(Sim.spell_def(pid))
	else:
		out.append(Sim.spell_def(d.evolves_from))
		out.append(Sim.stat_def(d.evolve_tome))
	return out

func _tile(d: SpellDef, accent: Color) -> Control:
	var known := Grimoire.is_discovered(d.id)
	var p := PanelContainer.new()
	p.custom_minimum_size = TILE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#fff8e0") if known else Color("#d8d4e6")
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(4)
	sb.border_color = accent if known else Color("#8a86a0")
	sb.set_content_margin_all(6)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	if known:
		row.add_child(_icon(d.icon, d.icon_shape, d.color, 58))
	else:
		var q := Label.new()
		q.text = "???"
		q.custom_minimum_size = Vector2(58, 58)
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		q.add_theme_font_size_override("font_size", 28)
		q.add_theme_color_override("font_color", Color("#6a6684"))
		row.add_child(q)
	var name_l := Label.new()
	name_l.text = d.display_name if known else "???"
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.add_theme_font_size_override("font_size", 14)
	name_l.add_theme_color_override("font_color", INK)
	v.add_child(name_l)
	# recipe: the two ingredients (always shown: the hint for unknown ones, the recipe for known ones)
	var hint := HBoxContainer.new()
	hint.alignment = BoxContainer.ALIGNMENT_CENTER
	hint.add_theme_constant_override("separation", 4)
	v.add_child(hint)
	var ing := _ingredient_icons(d)
	for k in ing.size():
		if k > 0:
			var plus := Label.new()
			plus.text = "+"
			plus.add_theme_font_size_override("font_size", 18)
			plus.add_theme_color_override("font_color", INK)
			hint.add_child(plus)
		hint.add_child(_icon(ing[k].icon, ing[k].icon_shape, ing[k].color, 28))
	return p
