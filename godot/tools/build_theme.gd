extends SceneTree
## Regenerates res://scenes/ui/chunky_theme.tres (the "Chunky cartoon" look).
## Run: godot --headless --path godot --script res://tools/build_theme.gd

const INK := Color("#222222")
const GOLD := Color("#ffd23f")
const GOLD_INK := Color("#3a2a00")

func _init() -> void:
	var t := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Trebuchet MS", "Verdana", "Arial"])
	font.font_weight = 800
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Courier New"])
	mono.font_weight = 700
	t.default_font = font
	t.default_font_size = 18

	# Card: white, 3 px ink border, hard drop shadow.
	_panel(t, "CardPanel", _flat(Color.WHITE, 18, 3, INK, Vector2(0, 6), INK))
	_panel(t, "IconBox", _flat(Color.WHITE, 14, 3, INK))
	_panel(t, "TypePill", _flat(INK, 999, 0, INK, Vector2.ZERO, INK, Vector4(12, 3, 12, 3)))
	_panel(t, "TitlePill", _flat(GOLD, 999, 3, GOLD_INK, Vector2(0, 5), GOLD_INK, Vector4(40, 6, 40, 6)))
	_panel(t, "PipOn", _flat(GOLD, 4, 2, INK))
	_panel(t, "PipOff", _flat(Color("#dddddd"), 4, 2, INK))
	_panel(t, "HudPill", _flat(Color(0, 0, 0, 0.4), 999, 0, INK, Vector2.ZERO, INK, Vector4(16, 4, 16, 4)))
	# Card top bands: rounded on top only, inset inside the border.
	for pair in [["BandNew", "#6ab7ff"], ["BandUpgrade", "#8fd16a"], ["BandStat", "#ffa24c"]]:
		var sb := _flat(Color(pair[1]), 0, 0, INK)
		sb.corner_radius_top_left = 15
		sb.corner_radius_top_right = 15
		_panel(t, pair[0], sb)

	_panel(t, "EndPanel", _flat(Color.WHITE, 18, 3, INK, Vector2(0, 6), INK, Vector4(26, 20, 26, 22)))
	_panel(t, "TitlePillLose", _flat(Color("#ff6b6b"), 999, 3, INK, Vector2(0, 5), INK, Vector4(40, 6, 40, 6)))
	_panel(t, "IconBoxSmall", _flat(Color.WHITE, 8, 2, INK))
	_button(t, "ChunkyButton", Color.WHITE, Color("#fff3c4"))
	_button(t, "ChunkyButtonGo", Color("#8fd16a"), Color("#b2e68f"))
	var track := _flat(Color("#eeeeee"), 6, 2, INK)
	t.set_type_variation("SpellBar", "ProgressBar")
	t.set_stylebox("background", "SpellBar", track)
	t.set_stylebox("fill", "SpellBar", _flat(Color("#8fd16a"), 6, 0, INK))
	_bar(t, "XpBar", _flat(Color(0, 0, 0, 0.35), 0, 0, INK), _flat(Color("#7fe3ff"), 0, 0, INK))
	_bar(t, "HpBar", _flat(Color(0, 0, 0, 0.4), 9, 0, INK), _flat(Color("#ff6b6b"), 9, 0, INK))

	_label(t, "CardName", 28, INK)
	_label(t, "CardDesc", 20, Color("#444444"))
	_label(t, "TypePillLabel", 15, Color.WHITE)
	_label(t, "TitleLabel", 40, GOLD_INK)
	_label(t, "SubtitleLabel", 20, Color.WHITE, 6)
	_label(t, "HudLabel", 22, Color.WHITE, 4)
	_label(t, "HudMono", 28, Color.WHITE, 6)
	t.set_font("font", "HudMono", mono)
	_label(t, "PanelHeading", 22, INK)
	_label(t, "StatName", 22, Color("#555555"))
	_label(t, "StatValue", 24, INK)
	_label(t, "SpellName", 20, INK)
	_label(t, "SpellValue", 20, INK)
	_label(t, "EndSubtitle", 26, Color.WHITE, 8)
	_label(t, "TitleLabelLose", 40, Color.WHITE)
	t.set_color("font_shadow_color", "TitleLabelLose", INK)
	t.set_constant("shadow_offset_y", "TitleLabelLose", 3)
	_label(t, "DevLabel", 16, Color.WHITE, 5)

	print("theme saved: ", ResourceSaver.save(t, "res://scenes/ui/chunky_theme.tres"))
	quit()

func _flat(bg: Color, radius: int, border: int, border_col: Color,
		shadow_off := Vector2.ZERO, shadow_col := Color.BLACK, margins := Vector4.ZERO) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_col
	if shadow_off != Vector2.ZERO:
		sb.shadow_color = shadow_col
		sb.shadow_size = 1
		sb.shadow_offset = shadow_off
	sb.content_margin_left = margins.x
	sb.content_margin_top = margins.y
	sb.content_margin_right = margins.z
	sb.content_margin_bottom = margins.w
	return sb

func _panel(t: Theme, name: String, sb: StyleBox) -> void:
	t.set_type_variation(name, "PanelContainer")
	t.set_stylebox("panel", name, sb)

func _bar(t: Theme, name: String, bg: StyleBox, fill: StyleBox) -> void:
	t.set_type_variation(name, "ProgressBar")
	t.set_stylebox("background", name, bg)
	t.set_stylebox("fill", name, fill)

func _label(t: Theme, name: String, size: int, col: Color, outline: int = 0) -> void:
	t.set_type_variation(name, "Label")
	t.set_font_size("font_size", name, size)
	t.set_color("font_color", name, col)
	if outline > 0:
		t.set_color("font_outline_color", name, Color.BLACK)
		t.set_constant("outline_size", name, outline)

# Chunky button: hard drop shadow, lifts to yellow-ish on hover, white focus ring.
func _button(t: Theme, name: String, bg: Color, hover_bg: Color) -> void:
	var m := Vector4(36, 10, 36, 12)
	t.set_type_variation(name, "Button")
	t.set_stylebox("normal", name, _flat(bg, 12, 3, INK, Vector2(0, 4), INK, m))
	t.set_stylebox("hover", name, _flat(hover_bg, 12, 3, INK, Vector2(0, 4), INK, m))
	t.set_stylebox("pressed", name, _flat(hover_bg, 12, 3, INK, Vector2(0, 1), INK, Vector4(36, 13, 36, 9)))
	var focus := _flat(Color.TRANSPARENT, 16, 4, Color.WHITE)
	focus.draw_center = false
	focus.set_expand_margin_all(6)
	t.set_stylebox("focus", name, focus)
	t.set_font_size("font_size", name, 30)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, name, INK)
