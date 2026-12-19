class_name CardView
extends Control
## One level-up card ("Faceted gem" style). The root is a fixed-size layout slot;
## the visible `body` inside it is what gets lifted, so tweens never fight the
## container. Background art is drawn by CardFace; text/icon are child nodes.

signal picked(index: int)

const CARD_SIZE := Vector2(320, 427)
const PASSIVE_SIZE := Vector2(320, 320) # ~75% of the spell card height
const BANNER := {"spell_new": "★ NEW SPELL", "spell_level": "⚔ SPELL UPGRADE", "fusion": "✦ FUSION", "evolution": "✦ EVOLUTION",
	"augment": "✚ AUGMENT"}
const SPECIAL_NOTE := {"fusion": "Merges both. Frees a slot.", "evolution": "Spell evolves."}
const GREEN_HEX := "8fe38a"

var index := 0
var body: Control
var face: Control # CardFace (spell) or PassiveFace (passive); both expose `glow`
var _base_y := 0.0
var _scale := 1.0   # whole-card scale: a hand of more than three cards (fusion extras) shrinks every card to fit the width
var _tween: Tween
var _glow_tween: Tween
var _popping := false

func setup(i: int, card: Dictionary, visual: Dictionary, card_scale := 1.0) -> void:
	index = i
	_scale = card_scale
	custom_minimum_size = CARD_SIZE * _scale # the slot is always the tall size; passives sit centred in it
	focus_mode = Control.FOCUS_ALL
	var is_passive: bool = card["type"] == "stat" or card["type"] == "boost"
	var size_px := PASSIVE_SIZE if is_passive else CARD_SIZE
	_base_y = (CARD_SIZE.y * _scale - size_px.y) / 2.0   # the body is scaled about its centre, so it is centred in the (scaled) slot

	body = Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size = size_px
	body.pivot_offset = size_px / 2.0
	body.position = Vector2((CARD_SIZE.x * _scale - size_px.x) / 2.0, _base_y)
	body.scale = Vector2.ONE * _scale
	add_child(body)
	if is_passive:
		_build_passive(card, visual, size_px)
	else:
		_build_spell(card, visual, size_px)

	focus_entered.connect(func(): _lift(true))
	focus_exited.connect(func(): _lift(false))
	if not TouchMode.enabled():
		mouse_entered.connect(grab_focus)
	gui_input.connect(_on_gui_input)

func _build_spell(card: Dictionary, visual: Dictionary, size_px: Vector2) -> void:
	var el := CardPalette.element(card, visual)
	var rar := CardPalette.rarity(card)
	var f := CardFace.new()
	face = f
	f.size_px = size_px
	f.size = size_px
	f.c1 = el["c1"]
	f.c2 = el["c2"]
	f.edge = el["edge"] if str(card.get("rarity", "common")) == "common" else rar["color"] # rarer = tinted border
	f.level = card["level"]
	f.max_level = card["max_level"]
	f.tier = RarityDeco.tier_of(card)   # rarity read at a glance: frame, ribbon with the tier name and pips, glow (RarityDeco)
	var special: bool = card["type"] == "fusion" or card["type"] == "evolution"
	if special:
		f.style = card["type"]
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(f)

	# banner text in the element colour
	var banner := Label.new()
	banner.text = BANNER[card["type"]]
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.position = Vector2.ZERO
	banner.size = Vector2(size_px.x, CardFace.BANNER_H)
	banner.add_theme_font_size_override("font_size", 18)
	banner.add_theme_color_override("font_color", el["c1"])
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(banner)

	# icon inside the gem
	var gc := CardFace.gem_center(size_px.x)
	var isz := 84.0
	var icon := IconView.new()
	icon.shape = visual["shape"]
	icon.color = (visual["color"] as Color).lerp(Color.WHITE, 0.55)
	icon.texture = visual["texture"]
	icon.position = gc - Vector2(isz, isz) / 2.0
	icon.size = Vector2(isz, isz)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(icon)

	if special:
		_add_ingredients(card, gc, size_px)

	# rarity tag under the banner, right side (specials: what the card does to the build)
	var rt := _tag("FREES A SLOT" if card["type"] == "fusion" else "SAME SLOT", el["edge"], CardPalette.NAVY, 14) if special \
		else (_tag("SLOT %d / %d" % [card["level"], card["max_level"]], Color("#ffd23f"), CardPalette.NAVY, 14) if card["type"] == "augment" \
		else _tag(rar["label"], rar["color"], CardPalette.NAVY, 14))
	body.add_child(rt)
	rt.position = Vector2(size_px.x - 14.0 - rt.get_combined_minimum_size().x, CardFace.BANNER_H + 6.0)
	rt.visible = f.tier < 0   # an upgrade card names its tier on the ribbon along the bottom edge instead

	# augment slots of the spell (upgrade cards show what it holds; an augment card previews the new one)
	if card["type"] == "augment" or (card["type"] == "spell_level" and card.has("augments")):
		var pips := AugPips.new().setup(card.get("augments", []), 16.0, card["id"] if card["type"] == "augment" else "")
		pips.position = Vector2(16.0, CardFace.BANNER_H + 9.0)
		body.add_child(pips)

	# name (with level for upgrades) + stat box
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.position = Vector2(20, 184)
	col.size = Vector2(size_px.x - 40.0, 188)
	col.add_theme_constant_override("separation", 8)
	body.add_child(col)
	var name_l := Label.new()
	name_l.text = card["name"] if (card["type"] == "spell_new" or card["type"] == "augment" or special) else "%s · Lv %d" % [card["name"], card["level"]]
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.add_theme_font_size_override("font_size", 28)
	name_l.add_theme_color_override("font_color", Color.WHITE)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_l)
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.06)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	box.add_theme_stylebox_override("panel", sb)
	col.add_child(box)
	var st := RichTextLabel.new()
	st.bbcode_enabled = true
	st.fit_content = true
	st.scroll_active = false
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st.add_theme_font_size_override("normal_font_size", 17 if special else 20)
	st.add_theme_color_override("default_color", Color.WHITE)
	st.add_theme_constant_override("line_separation", 4)
	st.text = stat_bbcode(card)
	if special:
		st.text += "\n[color=#%s]%s[/color]" % [("ffd23f" if card["type"] == "fusion" else "c9d2ff"), SPECIAL_NOTE[card["type"]]]
	box.add_child(st)

## FUSION: [parent A] -> (result gem) <- [parent B]. EVOLUTION: [spell] -> (result gem).
func _add_ingredients(card: Dictionary, gc: Vector2, size_px: Vector2) -> void:
	var ing: Array = Sim.ingredient_visuals(card)
	var side := 54.0
	for k in ing.size():
		var cx := 14.0 + side / 2.0 if k == 0 else size_px.x - 14.0 - side / 2.0
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.92)
		sb.set_corner_radius_all(12)
		sb.set_border_width_all(3)
		sb.border_color = CardPalette.NAVY
		sb.set_content_margin_all(3)
		chip.add_theme_stylebox_override("panel", sb)
		chip.position = Vector2(cx - side / 2.0, gc.y - side / 2.0)
		chip.custom_minimum_size = Vector2(side, side)
		chip.size = Vector2(side, side)
		var ic := IconView.new()
		ic.shape = ing[k]["shape"]
		ic.color = ing[k]["color"]
		ic.texture = ing[k]["texture"]
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(ic)
		body.add_child(chip)
		var arrow := Label.new()
		arrow.text = "→" if k == 0 else "←"
		arrow.add_theme_font_size_override("font_size", 26)
		arrow.add_theme_color_override("font_color", Color.WHITE)
		arrow.add_theme_color_override("font_outline_color", CardPalette.NAVY)
		arrow.add_theme_constant_override("outline_size", 6)
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(arrow)
		arrow.position = Vector2(14.0 + side + 4.0 if k == 0 else size_px.x - 14.0 - side - 4.0 - 26.0, gc.y - 18.0)

func _build_passive(card: Dictionary, visual: Dictionary, size_px: Vector2) -> void:
	var rar := CardPalette.rarity(card)
	var navy := CardPalette.NAVY
	var f := PassiveFace.new()
	face = f
	f.size_px = size_px
	f.size = size_px
	f.edge = CardPalette.element(card, visual)["edge"]
	f.tier = RarityDeco.tier_of(card)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(f)

	# icon in the medallion (drawn at natural colours: the medallion is white)
	var mc := PassiveFace.medal_center(size_px.x)
	var isz := 60.0
	var icon := IconView.new()
	icon.shape = visual["shape"]
	icon.color = visual["color"]
	icon.texture = visual["texture"]
	icon.position = mc - Vector2(isz, isz) / 2.0
	icon.size = Vector2(isz, isz)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(icon)

	# "PASSIVE" tab on the top edge
	var tab := _tag("✦ SHRINE" if card.get("shrine", false) else ("✦ BASIC" if card["type"] == "boost" else "✦ TOME"), navy, PassiveFace.PARCHMENT, 18)
	body.add_child(tab)
	var tw := tab.get_combined_minimum_size()
	tab.position = Vector2((size_px.x - tw.x) / 2.0, -tw.y / 2.0 - 2.0)

	# stack count, top right
	var cnt := Label.new()
	cnt.text = "%d / %d" % [card["level"], card["max_level"]]
	cnt.add_theme_font_size_override("font_size", 18)
	cnt.add_theme_color_override("font_color", Color("#8a7d60"))
	cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cnt.visible = not card.get("shrine", false) and card["type"] != "boost"
	body.add_child(cnt)
	cnt.position = Vector2(size_px.x - 24.0 - cnt.get_combined_minimum_size().x, 20)

	var parts := passive_parts(card)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.position = Vector2(20, 134)
	col.size = Vector2(size_px.x - 40.0, 130)
	col.add_theme_constant_override("separation", 0)
	body.add_child(col)
	col.add_child(_label(card["name"], 28, navy))
	col.add_child(_label(parts["big"], 54, Color("#2f8a3a")))
	col.add_child(_label(parts["caption"], 18, navy))

	var rt := _tag(rar["label"], rar["color"], navy, 14)
	body.add_child(rt)
	rt.position = Vector2((size_px.x - rt.get_combined_minimum_size().x) / 2.0,
		size_px.y - 16.0 - rt.get_combined_minimum_size().y)
	rt.visible = f.tier < 0   # the ribbon on the bottom edge carries the tier name

func _label(text: String, fsize: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## TODO: the card has no separate stat value/caption fields; derive them from the
## description ("+10% move speed" -> "+10%" / "move speed") until core provides them.
static func passive_parts(card: Dictionary) -> Dictionary:
	var desc := String(card["desc"])
	if desc.begins_with("Space: "):   # Dash / Blink tomes: the key is the headline, not the first number in the text
		var rest := desc.substr(7)
		return {"big": "Space", "caption": rest.substr(0, 1).to_upper() + rest.substr(1)}
	var m := RegEx.create_from_string("[+\\-]?\\d+(?:\\.\\d+)?%?").search(desc)
	if m == null:
		return {"big": "", "caption": desc}
	var big := m.get_string()
	if not big.begins_with("+") and not big.begins_with("-"):
		big = "+" + big
	var caption := (desc.substr(0, m.get_start()) + desc.substr(m.get_end())).strip_edges()
	caption = RegEx.create_from_string("\\s+").sub(caption, " ", true).trim_prefix(",").strip_edges()
	return {"big": big, "caption": caption}

## Card description as BBCode: "a -> b" becomes "a → <green>b</green>"; other
## numbers are highlighted green.
static func stat_bbcode(card: Dictionary) -> String:
	var parts: PackedStringArray = [card["desc"]]
	if card["type"] == "spell_level":
		parts = String(card["desc"]).split(", ")
	var arrow := RegEx.create_from_string("^(.*?)(\\S+) -> (\\S+)$")
	var num := RegEx.create_from_string("[+\\-]?\\d+(?:\\.\\d+)?[%sm]?")
	var lines: Array[String] = []
	for p in parts:
		var m := arrow.search(p)
		if m:
			lines.append("%s%s → [color=#%s][b]%s[/b][/color]" % [m.get_string(1), m.get_string(2), GREEN_HEX, m.get_string(3)])
		else:
			lines.append(num.sub(p, "[color=#%s]$0[/color]" % GREEN_HEX, true))
	return "\n".join(lines)

func _tag(text: String, bg: Color, fg: Color, fsize := 16) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 11
	sb.content_margin_right = 11
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", fg)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p

func pop_in(delay: float) -> void:
	_popping = true
	body.modulate.a = 0.0
	body.scale = Vector2.ONE * 0.7 * _scale
	body.position.y = _base_y + 60.0 * _scale
	_kill_tween()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(body, "modulate:a", 1.0, 0.18).set_delay(delay)
	_tween.tween_property(body, "scale", Vector2.ONE * _scale, 0.35).set_delay(delay) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(body, "position:y", _base_y, 0.35).set_delay(delay) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.finished.connect(func():
		_popping = false
		_lift(has_focus()))

func _lift(up: bool) -> void:
	if _glow_tween:
		_glow_tween.kill()
	_glow_tween = create_tween()
	_glow_tween.tween_property(face, "glow", 1.0 if up else 0.0, 0.15)
	if _popping:
		return # pop_in re-applies the lift when it finishes
	_kill_tween()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(body, "scale", Vector2.ONE * _scale * (1.03 if up else 1.0), 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(body, "position:y", _base_y - 12.0 * _scale if up else _base_y, 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _kill_tween() -> void:
	if _tween:
		_tween.kill()

func _on_gui_input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed \
		and event.button_index == MOUSE_BUTTON_LEFT
	if click and TouchMode.enabled() and not has_focus():
		accept_event()   # touch: the first tap only selects (lifts) the card, a second tap on it picks it
		grab_focus()
		return
	if click or event.is_action_pressed("ui_accept"):
		accept_event()
		picked.emit(index)

func pick() -> void:
	picked.emit(index)
