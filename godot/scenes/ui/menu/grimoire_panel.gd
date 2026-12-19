class_name GrimoirePanel
extends CanvasLayer
## Grimoire: every fusion and evolution recipe as a tile. Discovered ones show their icon, name and ingredients;
## the rest are "???" with the parents' icons as a hint. Reachable from the pause menu. Works while paused.
## Spell previews on (Settings, art/ui_mockups/pv_B_grimoire.png): four columns of tiles to the left (the base spells first), the fixed
## preview stage to the right showing the tile under the mouse / focus: the spell's looping clip, its name and line, and for a recipe the
## ingredients. Fusions and evolutions have no clip yet and show their icon on the blank film. Off: the plain seven-column list.

signal closed

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const INK := Color("#222222")
const GOLD := Color("#e0a800")
const PRISM := Color("#7a5cff")
const TILE := Vector2(140, 112)
const TILE_W_STAGE := 150.0
const STAGE_W := 417.0
const CYAN := Color("#53ecff")
const SPELL_BLUE := Color("#4a8fc7")   # the SPELLS section: tile ring and heading (a hovered / focused tile turns cyan)

var _root: Control
var _body: VBoxContainer
var _close: LiftButton
var _scroll: ScrollContainer
var _holder: Control            # the right-hand column that carries the preview stage
var _stage: PreviewStage
var _stage_on := false          # fixed while the Grimoire is open (the setting is read in open())
var _first_tile: Control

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
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 24)
	box.add_child(mid)
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.custom_minimum_size = Vector2(1050, 540)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(scroll)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_holder = Control.new()
	_holder.custom_minimum_size = Vector2(STAGE_W, 540)
	_holder.visible = false
	mid.add_child(_holder)
	_stage = PreviewStage.new()
	_holder.add_child(_stage)
	_close = LiftButton.new().setup("BACK", "ChunkyButton", Vector2(240, 56), 26)
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_close)
	_close.pressed.connect(close)

func open() -> void:
	_stage_on = GameSettings.spell_previews
	_scroll.custom_minimum_size = Vector2(4.0 * (TILE_W_STAGE + 8.0) + 26.0, 540) if _stage_on else Vector2(1050, 540)
	_holder.visible = _stage_on
	_first_tile = null
	_rebuild()
	visible = true
	if _stage_on:
		_stage.fit(STAGE_W, true)
		_stage.position = Vector2(0, 0)
	if _first_tile != null:
		_first_tile.grab_focus()
	else:
		_close.grab()

func close() -> void:
	if not visible:
		return
	visible = false
	_stage.clear()
	closed.emit()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _rebuild() -> void:
	for c in _body.get_children():
		c.queue_free()
	var cfg := Sim.PROGRESSION
	if _stage_on:
		_section("SPELLS", cfg.spell_pool.filter(func(d): return d.enabled), SPELL_BLUE)
	_section("FUSIONS", cfg.fusion_pool, GOLD)
	_section("EVOLUTIONS", cfg.evolution_pool, PRISM)

func _section(title: String, defs: Array, accent: Color) -> void:
	var found := 0
	for d in defs:
		if Grimoire.is_discovered(d.id):
			found += 1
	var l := Label.new()
	l.text = "%s   %d / %d" % [title, found, defs.size()] if title != "SPELLS" else "%s   %d" % [title, defs.size()]
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", accent)
	_body.add_child(l)
	var grid := GridContainer.new()
	grid.columns = 4 if _stage_on else 7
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
	return out

func _tile(d: SpellDef, accent: Color) -> Control:
	var is_spell := accent == SPELL_BLUE   # the SPELLS section: base spells, always known, no recipe
	var known := is_spell or Grimoire.is_discovered(d.id)
	var p: Control
	if _stage_on:
		p = Button.new()   # focusable: the mouse, the keyboard and the pad all move the stage onto the tile
	else:
		p = PanelContainer.new()
	p.custom_minimum_size = Vector2(TILE_W_STAGE, TILE.y) if _stage_on else TILE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#fff8e0") if known else Color("#d8d4e6")
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(4)
	sb.border_color = accent if known else Color("#8a86a0")
	sb.set_content_margin_all(6)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	if _stage_on:
		var lit := sb.duplicate() as StyleBoxFlat   # hover / focus: the cyan ring of the stage
		lit.border_color = CYAN
		lit.set_border_width_all(5)
		lit.shadow_color = Color(0.33, 0.93, 1.0, 0.45)
		lit.shadow_size = 8
		for st in ["normal", "disabled"]:
			p.add_theme_stylebox_override(st, sb)
		for st in ["hover", "pressed", "focus", "hover_pressed"]:
			p.add_theme_stylebox_override(st, lit)
		(p as Button).focus_mode = Control.FOCUS_ALL
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
		p.add_child(v)
		var entry := _entry(d, known, is_spell)
		p.focus_entered.connect(func():
			_stage.show_entry(entry)
			_scroll.ensure_control_visible.call_deferred(p))
		p.mouse_entered.connect(p.grab_focus)
		if _first_tile == null:
			_first_tile = p
	else:
		p.add_theme_stylebox_override("panel", sb)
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
	var ing := [] if is_spell else _ingredient_icons(d)
	for k in ing.size():
		if k > 0:
			var plus := Label.new()
			plus.text = "+"
			plus.add_theme_font_size_override("font_size", 18)
			plus.add_theme_color_override("font_color", INK)
			hint.add_child(plus)
		hint.add_child(_icon(ing[k].icon, ing[k].icon_shape, ing[k].color, 28))
	return p

## What the stage shows for a tile: a base spell its clip and one line; a recipe its icon on the blank film (no fusion / evolution clip is
## recorded yet), the line and the two ingredients; an undiscovered recipe only the ingredients as a hint.
func _entry(d: SpellDef, known: bool, is_spell: bool) -> Dictionary:
	var vis := {"shape": d.icon_shape, "color": d.color, "texture": d.icon}
	var recipe: Array = []
	if not is_spell:
		for ig in _ingredient_icons(d):
			recipe.append({"shape": ig.icon_shape, "color": ig.color, "texture": ig.icon})
	if not known:
		return {"name": "???", "line": "Not discovered yet. The two ingredients are the hint.", "clip": "", "icon": {}, "recipe": recipe, "hint": "Not discovered yet"}
	var line := d.describe_new()
	var clip := ""
	if SpellPreview.has_clip(d.id):
		clip = d.id
		if String(SpellClipIndex.CLIPS[d.id].get("line", "")) != "":
			line = String(SpellClipIndex.CLIPS[d.id]["line"])
	return {"name": d.display_name, "line": line, "clip": clip, "icon": vis, "recipe": recipe, "hint": "" if clip != "" else "No preview yet"}
