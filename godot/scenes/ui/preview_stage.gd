class_name PreviewStage
extends Control
## The "fixed stage" of the spell previews (mockups art/ui_mockups/pv_B*.html): a navy panel with a cyan ring holding a looping clip
## (SpellPreview), the name in cyan and one short line. Used on the right of the level-up cards and in the Grimoire's detail area.
## It is always the same size for a given width, whatever is shown: an entry with no clip (a tome, a fusion for now, an unrecorded
## spell) fills the film area with the card's icon instead, so the layout around it never jumps.
##
##   stage.fit(438.0)                    # width; the height follows (see height_for)
##   stage.show_entry({"name": "Garlic", "line": "Hits nearby enemies every 0.5s.", "clip": "garlic", "icon": {shape, color, texture}})
##   stage.clear()                       # stops the clip and frees the decoded sheet
## Purely local UI (no sim access).

const NAVY := Color("#202340")
const CYAN := Color("#53ecff")
const PAD := 14.0
const CLIP_DELAY := 0.14   # seconds the focus rests on a card before its clip starts loading (a quick sweep over the hand loads nothing)

var _panel: Panel
var _film_frame: Panel      # the film area while there is no clip: a dim rounded rectangle
var _icon: IconView
var _hint: Label            # a line inside the film area of the blank state ("Tap a card ..." / "No clip yet")
var _film: SpellPreview
var _loop: PanelContainer   # the little "▶ LOOP" tag on the film
var _name: Label
var _line: Label
var _recipe: HBoxContainer
var _with_recipe := false
var _pending := ""
var _wait := 0.0
var _shown := ""            # the clip id on the film right now ("" = none)

## Height of a stage of width `w`: film 16:9, name, a two-line description, and (Grimoire) the recipe row.
static func height_for(w: float, with_recipe := false) -> float:
	var film_h := (w - 2.0 * PAD) * 9.0 / 16.0
	return PAD + film_h + 10.0 + 38.0 + 2.0 + 46.0 + (62.0 if with_recipe else 0.0) + 18.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = Panel.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = NAVY
	sb.set_border_width_all(4)
	sb.border_color = CYAN
	sb.set_corner_radius_all(20)
	sb.shadow_color = Color(0.04, 0.05, 0.12, 0.85)
	sb.shadow_size = 0
	sb.shadow_offset = Vector2(0, 6)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	_film_frame = Panel.new()
	_film_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fb := StyleBoxFlat.new()
	fb.bg_color = Color("#161934")
	fb.set_corner_radius_all(14)
	_film_frame.add_theme_stylebox_override("panel", fb)
	add_child(_film_frame)
	_icon = IconView.new()
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_film_frame.add_child(_icon)
	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.add_theme_color_override("font_color", Color("#8c92c4"))
	_film_frame.add_child(_hint)

	_film = SpellPreview.new()
	add_child(_film)

	_loop = PanelContainer.new()
	_loop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lb := StyleBoxFlat.new()
	lb.bg_color = Color(0.078, 0.094, 0.192, 0.86)
	lb.set_corner_radius_all(6)
	lb.content_margin_left = 8
	lb.content_margin_right = 8
	lb.content_margin_top = 3
	lb.content_margin_bottom = 3
	_loop.add_theme_stylebox_override("panel", lb)
	var ll := Label.new()
	ll.text = "▶  LOOP"
	ll.add_theme_font_size_override("font_size", 13)
	ll.add_theme_color_override("font_color", Color.WHITE)
	ll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loop.add_child(ll)
	_loop.visible = false
	add_child(_loop)

	_name = Label.new()
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.clip_text = true
	_name.add_theme_font_size_override("font_size", 30)
	_name.add_theme_color_override("font_color", CYAN)
	_name.add_theme_color_override("font_shadow_color", Color(0.1, 0.1, 0.2))
	_name.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_name)
	_line = Label.new()
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.add_theme_font_size_override("font_size", 17)
	_line.add_theme_color_override("font_color", Color.WHITE)
	add_child(_line)
	_recipe = HBoxContainer.new()
	_recipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recipe.alignment = BoxContainer.ALIGNMENT_CENTER
	_recipe.add_theme_constant_override("separation", 10)
	_recipe.visible = false
	add_child(_recipe)
	set_process(false)

## Sizes the stage and lays its parts out. Call again after a resize.
func fit(w: float, with_recipe := false) -> void:
	_with_recipe = with_recipe
	var h := height_for(w, with_recipe)
	size = Vector2(w, h)
	_panel.position = Vector2.ZERO
	_panel.size = size
	var fw := w - 2.0 * PAD
	var fh := fw * 9.0 / 16.0
	var fr := Rect2(PAD, PAD, fw, fh)
	_film_frame.position = fr.position
	_film_frame.size = fr.size
	_film.position = fr.position
	_film.size = fr.size
	var isz := minf(fh * 0.52, 110.0)
	_icon.size = Vector2(isz, isz)
	_icon.position = Vector2((fw - isz) / 2.0, (fh - isz) / 2.0 - 12.0)
	_hint.position = Vector2(8, fh - 40.0)
	_hint.size = Vector2(fw - 16.0, 28.0)
	_loop.position = Vector2(fr.position.x + 8.0, fr.end.y - 31.0)
	var y := fr.end.y + 10.0
	_name.position = Vector2(PAD, y)
	_name.size = Vector2(fw, 38.0)
	_line.position = Vector2(PAD + 10.0, y + 40.0)
	_line.size = Vector2(fw - 20.0, 46.0)
	_recipe.position = Vector2(PAD, y + 90.0)
	_recipe.size = Vector2(fw, 56.0)

## Shows an entry. Keys: name, line, clip (a spell id with a recording, or ""), icon {shape, color, texture}, hint (text in the blank
## film area), recipe (an Array of {shape, color, texture} visuals shown as a + b in the Grimoire).
func show_entry(e: Dictionary) -> void:
	_name.text = String(e.get("name", ""))
	_line.text = String(e.get("line", ""))
	var clip := String(e.get("clip", ""))
	var ic: Dictionary = e.get("icon", {})
	_icon.shape = String(ic.get("shape", "bolt"))
	_icon.color = ic.get("color", Color.WHITE)
	_icon.texture = ic.get("texture", null)
	_icon.visible = not ic.is_empty()
	_icon.queue_redraw()
	_hint.text = String(e.get("hint", ""))
	_fill_recipe(e.get("recipe", []))
	if clip == "" or not SpellPreview.has_clip(clip):
		_pending = ""
		_shown = ""
		_film.hide_clip()
		_loop.visible = false
		_film_frame.visible = true
		set_process(false)
		return
	if clip == _shown:
		return
	_film.hide_clip()   # the clip of the card we left must not play under the new name
	_shown = clip
	_loop.visible = false
	_film_frame.visible = true
	_pending = clip
	_wait = CLIP_DELAY
	set_process(true)

func _fill_recipe(items: Array) -> void:
	for c in _recipe.get_children():
		c.queue_free()
	_recipe.visible = _with_recipe and not items.is_empty()
	for k in items.size():
		if k > 0:
			var plus := Label.new()
			plus.text = "+"
			plus.add_theme_font_size_override("font_size", 26)
			plus.add_theme_color_override("font_color", Color.WHITE)
			plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_recipe.add_child(plus)
		var v := IconView.new()
		v.shape = String(items[k].get("shape", "bolt"))
		v.color = items[k].get("color", Color.WHITE)
		v.texture = items[k].get("texture", null)
		v.custom_minimum_size = Vector2(49, 49)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_recipe.add_child(v)

## Stops the clip, drops the decoded sheet and forgets what was on the film (the picker hides, the Grimoire closes).
func clear() -> void:
	_pending = ""
	_shown = ""
	_film.hide_clip()
	_loop.visible = false
	set_process(false)

## True while a clip is on the film and playing (tests and screenshots wait for it).
func is_playing() -> bool:
	return _film.is_playing()

## The clip id the stage is showing or about to show ("" = the blank state).
func shown_clip() -> String:
	return _shown

func _process(dt: float) -> void:
	if _pending != "":
		_wait -= dt
		if _wait <= 0.0:
			var id := _pending
			_pending = ""
			_film.show_spell(id, NAVY)
	var playing := _film.is_playing()
	_loop.visible = playing
	_film_frame.visible = not _film.visible
	if _pending == "" and (playing or _shown == ""):
		set_process(false)
