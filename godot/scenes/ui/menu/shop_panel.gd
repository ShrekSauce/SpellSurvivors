class_name ShopPanel
extends CanvasLayer
## Meta shop ("UPGRADES"), mockup art/ui_mockups/shop_A.html (option A, gem card grid): 12 permanent upgrades as
## tiles, 6 x 2, each with a hexagonal gem, effect now -> next, rank pips and a big buy button; gold wallet top
## right, REFUND ALL (second tap confirms) bottom left. State and rules are in core/meta_progress.gd (autoload
## Meta); the table is content/meta_defs.gd. Mouse, touch (buy buttons grow to 64 px) and keys / gamepad (focus
## moves between buy buttons, Esc / B closes). Emits `closed`.

signal closed

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const TILE_SHADER := preload("res://scenes/ui/menu/shop_tile.gdshader")
const NAVY := Color("#202340")
const PIP_OFF := Color("#3a3f66")
const GOLD := Color("#ffd23f")
const CYAN := Color("#53ecff")
const GREEN := Color("#8fd16a")
const RED := Color("#c0392b")
const TILE_H := 252.0
const REFUND_ARM_SECS := 3.0

var _root: Control
var _tiles: Dictionary = {}     # upgrade id -> ShopTile
var _gold_label: Label
var _gold_chip: PanelContainer
var _refund: LiftButton
var _hint: RichTextLabel
var _buy_hint: HintLine
var _armed := false
var _arm_tween: Tween
var _first_buy: Button

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var shade := ColorRect.new()    # .dim: also swallows the mouse
	shade.color = Color(14 / 255.0, 16 / 255.0, 40 / 255.0, 0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)

	var safe := Control.new()       # everything below sits inside the notch insets
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(safe)
	TouchMode.apply_safe(safe)

	# header: BACK left, title centre, gold right
	var back := LiftButton.new().setup("◀ BACK", "ChunkyButton", Vector2(170, 64), 22)
	back.position = Vector2(28, 16)
	back.pressed.connect(close)
	safe.add_child(back)
	var ttl := Label.new()
	ttl.text = "UPGRADES"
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
	sub.text = "PERMANENT  ·  KEPT BETWEEN RUNS"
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

	_gold_chip = PanelContainer.new()
	var cs := StyleBoxFlat.new()
	cs.bg_color = NAVY
	cs.set_corner_radius_all(18)
	cs.set_border_width_all(3)
	cs.border_color = CYAN
	cs.shadow_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.45)
	cs.shadow_size = 12
	cs.content_margin_left = 22
	cs.content_margin_right = 22
	_gold_chip.add_theme_stylebox_override("panel", cs)
	_gold_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gold_chip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_gold_chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_gold_chip.offset_left = -28 - 210
	_gold_chip.offset_right = -28
	_gold_chip.offset_top = 16
	_gold_chip.offset_bottom = 80
	var gh := HBoxContainer.new()
	gh.alignment = BoxContainer.ALIGNMENT_CENTER
	gh.add_theme_constant_override("separation", 10)
	gh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gold_chip.add_child(gh)
	var coin := CoinIcon.new()
	coin.custom_minimum_size = Vector2(30, 30)
	gh.add_child(coin)
	_gold_label = Label.new()
	_gold_label.add_theme_font_size_override("font_size", 32)
	_gold_label.add_theme_color_override("font_color", Color.WHITE)
	_gold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gh.add_child(_gold_label)
	safe.add_child(_gold_chip)

	# grid: 6 x 2
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	grid.offset_left = 28
	grid.offset_right = -28
	grid.offset_top = 100
	safe.add_child(grid)
	for u in MetaDefs.UPGRADES:
		var tile := ShopTile.new()
		tile.setup(u)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.buy.pressed.connect(_on_buy.bind(String(u.id)))
		grid.add_child(tile)
		_tiles[u.id] = tile
		if _first_buy == null:
			_first_buy = tile.buy

	# footer: REFUND ALL, hint, legend
	var foot := HBoxContainer.new()
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_left = 28
	foot.offset_right = -28
	foot.offset_top = -94
	foot.offset_bottom = -22
	foot.add_theme_constant_override("separation", 18)
	safe.add_child(foot)
	_refund = LiftButton.new().setup("↺ REFUND ALL", "ChunkyButton", Vector2(250, 68), 22)
	_refund.pressed.connect(_on_refund)
	foot.add_child(_refund)
	_hint = RichTextLabel.new()
	_hint.bbcode_enabled = true
	_hint.fit_content = false
	_hint.scroll_active = false
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("normal_font_size", 16)
	_hint.add_theme_font_size_override("bold_font_size", 16)
	_hint.add_theme_color_override("default_color", Color.WHITE)
	_hint.add_theme_color_override("font_shadow_color", NAVY)
	_hint.add_theme_constant_override("shadow_offset_y", 2)
	_hint.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_hint.custom_minimum_size = Vector2(0, 24)
	var hint_col := VBoxContainer.new()
	hint_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_col.add_theme_constant_override("separation", 2)
	hint_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_col.add_child(_hint)
	_buy_hint = HintLine.new().setup("Click the price to buy the next rank.",
		"{A} buy the next rank  ·  {DPAD} move  ·  {B} back", "Tap the price to buy the next rank.", 16)
	_buy_hint.align = HORIZONTAL_ALIGNMENT_LEFT
	_buy_hint.outline_size = 4
	hint_col.add_child(_buy_hint)
	foot.add_child(hint_col)
	var leg := HBoxContainer.new()
	leg.add_theme_constant_override("separation", 14)
	leg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["body", "power", "tricks"]:
		var cat: Dictionary = MetaDefs.CATS[k]
		var sw := ColorRect.new()
		sw.color = cat.c1
		sw.custom_minimum_size = Vector2(14, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var l := Label.new()
		l.text = cat.name
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", Color.WHITE)
		l.add_theme_color_override("font_shadow_color", NAVY)
		l.add_theme_constant_override("shadow_offset_y", 2)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		h.add_child(sw)
		h.add_child(l)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		leg.add_child(h)
	foot.add_child(leg)
	Meta.changed.connect(_refresh)

func _exit_tree() -> void:
	if Meta.changed.is_connected(_refresh):
		Meta.changed.disconnect(_refresh)

func open() -> void:
	visible = true
	_disarm()
	_refresh()
	if not TouchMode.enabled() and _first_buy:   # keys / pad: start on the first tile, WASD / arrows move, Space buys
		_first_buy.grab_focus()

func close() -> void:
	visible = false
	_disarm()
	closed.emit()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _on_buy(id: String) -> void:
	var tile: ShopTile = _tiles[id]
	if Meta.buy(id):
		Audio.ui("ui_buy")
		tile.pulse()
		_pulse_gold(NAVY.lightened(0.0), true)
	else:
		Audio.ui("ui_error")
		tile.shake()
		if Meta.next_cost(id) >= 0:
			_pulse_gold(RED, false)

func _pulse_gold(_c: Color, good: bool) -> void:
	_gold_chip.pivot_offset = _gold_chip.size / 2.0
	var tw := create_tween()
	_gold_chip.scale = Vector2.ONE * (1.08 if good else 1.0)
	_gold_label.add_theme_color_override("font_color", Color.WHITE if good else Color("#ff8a7a"))
	tw.tween_property(_gold_chip, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): _gold_label.add_theme_color_override("font_color", Color.WHITE))

func _on_refund() -> void:
	if Meta.spent() <= 0:
		return
	if not _armed:
		_arm()
		return
	_disarm()
	Audio.ui("ui_refund")
	Meta.refund_all()   # emits changed -> _refresh

func _arm() -> void:
	_armed = true
	_style_refund()
	if _arm_tween:
		_arm_tween.kill()
	_arm_tween = create_tween()
	_arm_tween.tween_interval(REFUND_ARM_SECS)
	_arm_tween.tween_callback(_disarm)

func _disarm() -> void:
	if _arm_tween:
		_arm_tween.kill()
	_armed = false
	if _refund:
		_style_refund()

func _style_refund() -> void:
	var b := _refund.button
	var can := Meta.spent() > 0
	if _armed:
		b.text = "TAP AGAIN TO CONFIRM"
		b.add_theme_font_size_override("font_size", 17)
		for s in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(s, LiftButton._flat(RED, 12, 3, NAVY, true))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color.WHITE)
	else:
		b.text = "↺ REFUND ALL"
		b.add_theme_font_size_override("font_size", 22)
		for s in ["normal", "hover", "pressed"]:
			b.remove_theme_stylebox_override(s)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, RED if can else Color("#8a8a8a"))
	b.modulate = Color.WHITE if can else Color(1, 1, 1, 0.6)

func _refresh() -> void:
	if _gold_label == null:
		return
	_gold_label.text = _fmt(Meta.gold)
	for u in MetaDefs.UPGRADES:
		(_tiles[u.id] as ShopTile).update(Meta.rank_of(u.id), Meta.gold)
	var spent := Meta.spent()
	_hint.text = "Refund gives back [b][color=#ffd23f]100%%[/color][/b] of the [b][color=#ffd23f]%s[/color][/b] gold you spent (%d / %d ranks)." % [
		_fmt(spent), Meta.owned_ranks(), MetaDefs.total_ranks()]
	if spent <= 0:
		_armed = false
	_style_refund()

static func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out


## Gold coin (mockup .coin): gold disc, ink outline, faint inner ring.
class CoinIcon extends Control:
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		draw_circle(c, r, Color("#202340"))
		draw_circle(c, r * 0.8, Color("#e0a010"))
		draw_circle(c - Vector2(r, r) * 0.06, r * 0.7, Color("#ffd23f"))
		draw_circle(c - Vector2(r, r) * 0.25, r * 0.3, Color("#fff3a0"))
		draw_arc(c, r * 0.46, 0.0, TAU, 24, Color(0.125, 0.137, 0.251, 0.45), maxf(r * 0.1, 1.0))


## Hexagonal gem with the upgrade icon (texture) or a drawn glyph (plus / reroll / banish / skip).
class GemIcon extends Control:
	var c1 := Color.WHITE
	var c2 := Color.GRAY
	var icon: Texture2D
	var glyph := ""

	func _hex(inset: float) -> PackedVector2Array:
		var s := size
		var i := inset
		return PackedVector2Array([Vector2(s.x * 0.5, i), Vector2(s.x - i, s.y * 0.3), Vector2(s.x - i, s.y * 0.7),
			Vector2(s.x * 0.5, s.y - i), Vector2(i, s.y * 0.7), Vector2(i, s.y * 0.3)])

	func _draw() -> void:
		draw_colored_polygon(_hex(0.0), NAVY)
		var inner := _hex(3.0)
		draw_polygon(inner, PackedColorArray([c1, c1, c2, c2, c2, c1]))
		var s := size
		if icon:
			var k := s * 0.62
			draw_texture_rect(icon, Rect2((s - k) / 2.0, k), false)
			return
		var c := s / 2.0
		var w := 4.0
		match glyph:
			"revive":
				draw_rect(Rect2(c.x - 3.5, c.y - 12, 7, 24), NAVY)
				draw_rect(Rect2(c.x - 12, c.y - 3.5, 24, 7), NAVY)
			"reroll":
				draw_arc(c, 11.0, deg_to_rad(-60), deg_to_rad(230), 24, NAVY, w)
				var tip := c + Vector2.from_angle(deg_to_rad(-60)) * 11.0
				draw_colored_polygon(PackedVector2Array([tip + Vector2(-2, -9), tip + Vector2(10, 2), tip + Vector2(-9, 5)]), NAVY)
			"banish":
				draw_arc(c, 12.0, 0.0, TAU, 28, NAVY, w)
				draw_line(c + Vector2(-8.5, 8.5), c + Vector2(8.5, -8.5), NAVY, w)
			"skip":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-13, -10), c + Vector2(-13, 10), c + Vector2(-1, 0)]), NAVY)
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -10), c + Vector2(0, 10), c + Vector2(12, 0)]), NAVY)
				draw_rect(Rect2(c.x + 11, c.y - 10, 4, 20), NAVY)


## Row of rank pips (small kites), lit in the category colour.
class PipRow extends Control:
	var count := 3
	var lit := 0
	var color := Color.WHITE

	func _draw() -> void:
		var pw := 12.0
		var gap := 6.0
		var total := count * pw + (count - 1) * gap
		var x := (size.x - total) / 2.0
		for i in count:
			var col := color if i < lit else PIP_OFF
			var o := Vector2(x + i * (pw + gap), (size.y - 15.0) / 2.0)
			draw_colored_polygon(PackedVector2Array([o + Vector2(pw * 0.5, 0), o + Vector2(pw, 5.5),
				o + Vector2(pw * 0.5, 15), o + Vector2(0, 5.5)]), col)


## One upgrade tile (252 px high, as wide as the grid gives it).
class ShopTile extends Control:
	const PAD := 14.0
	var def: Dictionary
	var buy: Button
	var _bg: ColorRect
	var _mat: ShaderMaterial
	var _gem: GemIcon
	var _caption: Label
	var _value: RichTextLabel
	var _pips: PipRow
	var _cost_row: HBoxContainer
	var _cost: Label
	var _coin: CoinIcon
	var _cat_label: Label
	var _tween: Tween
	var _cat: Dictionary

	func setup(u: Dictionary) -> void:
		def = u
		_cat = MetaDefs.CATS[u.cat]
		custom_minimum_size = Vector2(150, TILE_H)
		pivot_offset = Vector2(96, TILE_H / 2.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mat = ShaderMaterial.new()
		_mat.shader = TILE_SHADER
		_mat.set_shader_parameter("c1", _cat.c1)
		_mat.set_shader_parameter("c2", _cat.c2)
		_mat.set_shader_parameter("edge_col", _cat.c1)
		_mat.set_shader_parameter("pad", PAD)
		_bg.material = _mat
		_bg.position = Vector2(-PAD, -PAD)
		add_child(_bg)
		resized.connect(_layout)

		_cat_label = Label.new()
		_cat_label.text = _cat.name
		_cat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cat_label.add_theme_font_size_override("font_size", 12)
		_cat_label.add_theme_color_override("font_color", _cat.c1)
		_cat_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cat_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_cat_label.offset_top = 2
		_cat_label.offset_bottom = 22
		add_child(_cat_label)

		_gem = GemIcon.new()
		_gem.c1 = _cat.c1
		_gem.c2 = _cat.c2
		_gem.custom_minimum_size = Vector2(62, 62)
		_gem.size = Vector2(62, 62)
		_gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if def.has("icon"):
			_gem.icon = load("res://assets/icons/%s.png" % def.icon) as Texture2D
		else:
			_gem.glyph = def.id
		_gem.anchor_left = 0.5
		_gem.anchor_right = 0.5
		_gem.offset_left = -31
		_gem.offset_right = 31
		_gem.offset_top = 26
		_gem.offset_bottom = 88
		add_child(_gem)

		var nm := Label.new()
		nm.text = def.name
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 20)
		nm.add_theme_color_override("font_color", Color.WHITE)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		nm.offset_top = 90
		nm.offset_bottom = 116
		add_child(nm)

		var box := PanelContainer.new()
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(1, 1, 1, 0.08)
		bs.set_corner_radius_all(8)
		bs.content_margin_left = 4
		bs.content_margin_right = 4
		bs.content_margin_top = 3
		bs.content_margin_bottom = 3
		box.add_theme_stylebox_override("panel", bs)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		box.offset_left = 8
		box.offset_right = -8
		box.offset_top = 118
		box.offset_bottom = 166
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", -2)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(vb)
		_caption = Label.new()
		_caption.text = def.label
		_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_caption.add_theme_font_size_override("font_size", 12)
		_caption.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
		_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_caption.clip_text = true
		vb.add_child(_caption)
		_value = RichTextLabel.new()
		_value.bbcode_enabled = true
		_value.fit_content = true
		_value.scroll_active = false
		_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_value.add_theme_font_size_override("normal_font_size", 16)
		_value.add_theme_font_size_override("bold_font_size", 16)
		_value.add_theme_color_override("default_color", Color.WHITE)
		_value.custom_minimum_size = Vector2(0, 24)
		vb.add_child(_value)
		add_child(box)

		_pips = PipRow.new()
		_pips.count = MetaDefs.max_rank(def.id)
		_pips.color = _cat.c1
		_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pips.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		var up := 6.0 if TouchMode.enabled() else 0.0   # the taller touch button eats into the pip row
		_pips.offset_top = 170 - up
		_pips.offset_bottom = 188 - up
		add_child(_pips)

		buy = Button.new()
		buy.focus_mode = Control.FOCUS_ALL
		buy.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var bh := 60.0 if TouchMode.enabled() else 56.0   # 60 px on the 1280 canvas is about 10 mm on a phone
		buy.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		buy.offset_left = 10
		buy.offset_right = -10
		buy.offset_bottom = -11
		buy.offset_top = -11 - bh
		add_child(buy)
		buy.focus_entered.connect(_focus_pop.bind(true))    # keyboard / pad focus: the whole tile lifts, not just the ring
		buy.focus_exited.connect(_focus_pop.bind(false))
		_cost_row = HBoxContainer.new()
		_cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_cost_row.add_theme_constant_override("separation", 8)
		_cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cost_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		buy.add_child(_cost_row)
		_coin = CoinIcon.new()
		_coin.custom_minimum_size = Vector2(24, 24)
		_coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_cost_row.add_child(_coin)
		_cost = Label.new()
		_cost.add_theme_font_size_override("font_size", 24)
		_cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cost_row.add_child(_cost)
		_layout()

	func _focus_pop(up: bool) -> void:
		if _focus_tween:
			_focus_tween.kill()
		pivot_offset = size / 2.0
		z_index = 1 if up else 0
		_focus_tween = create_tween()
		_focus_tween.tween_property(self, "scale", Vector2.ONE * (1.05 if up else 1.0), 0.12) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _layout() -> void:
		pivot_offset = size / 2.0
		_bg.size = size + Vector2(PAD, PAD) * 2.0
		_mat.set_shader_parameter("rect_size", _bg.size)

	func _btn_style(bg: Color, border: Color, shadow: float, lift := 0.0) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.set_corner_radius_all(14)
		sb.set_border_width_all(3)
		sb.border_color = border
		sb.shadow_color = border
		sb.shadow_size = 1
		sb.shadow_offset = Vector2(0, shadow)
		sb.content_margin_top = lift
		return sb

	func update(rank: int, gold: int) -> void:
		var mx := MetaDefs.max_rank(def.id)
		var maxed := rank >= mx
		var cost := MetaDefs.cost_of(def.id, rank)
		var afford := not maxed and gold >= cost
		var cur := MetaDefs.effect_text(def.id, rank)
		if maxed:
			_value.text = "[center][b]%s[/b][/center]" % cur
		else:
			_value.text = "[center][b]%s [color=#8fe38a]→ %s[/color][/b][/center]" % [cur, MetaDefs.effect_text(def.id, rank + 1)]
		_pips.lit = rank
		_pips.queue_redraw()
		_cost.text = "MAXED ✓" if maxed else ShopPanel._fmt(cost)
		_coin.visible = not maxed
		var ink := NAVY
		var bg := GREEN
		var border := NAVY
		var shadow_col := NAVY
		if maxed:
			bg = GOLD
		elif not afford:
			bg = Color("#d9d9d9")
			ink = Color("#8a8a8a")
			border = Color("#7a7a7a")
		_cost.add_theme_color_override("font_color", ink)
		var up := _btn_style(bg, border, 4.0)
		var pr := _btn_style(bg.lightened(0.08), border, 1.0)
		pr.content_margin_top = 3
		buy.add_theme_stylebox_override("normal", up)
		buy.add_theme_stylebox_override("hover", _btn_style(bg.lightened(0.1), border, 4.0))
		buy.add_theme_stylebox_override("pressed", pr)
		buy.add_theme_stylebox_override("disabled", up)
		var fs := _btn_style(Color.TRANSPARENT, Color.WHITE, 0.0)
		fs.draw_center = false
		fs.set_expand_margin_all(4)
		fs.shadow_size = 0
		buy.add_theme_stylebox_override("focus", fs)
		_mat.set_shader_parameter("sat", 1.0 if afford or maxed or rank > 0 else 0.7)
		_mat.set_shader_parameter("glow_amt", 1.0 if maxed else 0.0)
		_mat.set_shader_parameter("strip", GOLD if maxed else NAVY)
		_mat.set_shader_parameter("edge_col", GOLD if maxed else _cat.c1)
		_cat_label.add_theme_color_override("font_color", NAVY if maxed else _cat.c1)
		# a maxed tile keeps its category colours inside (gold edge + glow + gold strip, like .tile.max)
		_gem.queue_redraw()

	var _focus_tween: Tween

	func pulse() -> void:
		if _tween:
			_tween.kill()
		scale = Vector2.ONE * 1.07
		_tween = create_tween()
		_tween.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func shake() -> void:
		if _tween:
			_tween.kill()
		rotation = 0.0
		_tween = create_tween()
		for a in [0.03, -0.03, 0.02, -0.02, 0.0]:
			_tween.tween_property(self, "rotation", a, 0.045)
