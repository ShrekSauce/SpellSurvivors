class_name HintLine
extends Control
## One line of key hints that follows the device in use, live: plain text for the keyboard, the same words with drawn button
## glyphs for a gamepad (core/pad.gd decides, `Pad.rev` changes when the player switches), text for touch.
## Pad text uses {TOKENS}: {A} {B} {X} {Y} (face buttons, drawn as a circle with the letter; PlayStation pads get the shapes,
## Nintendo pads their own letters), {DPAD} {DPAD_H} {DPAD_V}, {LS}, {LB} {RB} {LT} {RT}, {START} {BACK}.
## Glyphs are simple shapes in the game's navy-and-outline style; no platform artwork, only the button letters.
##   HintLine.new().setup("A/D choose  ·  Space select", "{DPAD_H} choose  ·  {A} select")

const NAVY := Color("#202340")
const ACCENT := {"A": Color("#7bf0a8"), "B": Color("#ff7a9c"), "X": Color("#53ecff"), "Y": Color("#ffd23f")}
const TOKENS := ["A", "B", "X", "Y", "DPAD", "DPAD_H", "DPAD_V", "LS", "LB", "RB", "LT", "RT", "START", "BACK"]

var kb := ""
var pad := ""
var touch := ""
var font_size := 20
var color := Color(1, 1, 1, 0.9)
var outline_color := NAVY
var outline_size := 6
var align := HORIZONTAL_ALIGNMENT_CENTER

var _segs: Array = []   # {"t": "text"|"glyph", "s": String, "w": float}
var _built_for := ""
var _built_rev := -1
var _total := 0.0

func setup(kb_text: String, pad_text := "", touch_text := "", size := 20) -> HintLine:
	kb = kb_text
	pad = pad_text
	touch = touch_text
	font_size = size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_relayout()
	return self

## Replaces the three texts (an empty pad / touch text falls back to the keyboard one).
func set_texts(kb_text: String, pad_text := "", touch_text := "") -> void:
	if kb_text == kb and pad_text == pad and touch_text == touch:
		return
	kb = kb_text
	pad = pad_text
	touch = touch_text
	_relayout()

## "kb" | "pad" | "touch": what is shown right now.
func mode() -> String:
	if Pad.active and pad != "":
		return "pad"
	if TouchMode.enabled() and touch != "":
		return "touch"
	return "kb"

func current_text() -> String:
	return {"kb": kb, "pad": pad, "touch": touch}[mode()]

func glyph_h() -> float:
	return font_size * 1.3

func _process(_delta: float) -> void:
	if _built_for != mode() or _built_rev != Pad.rev:
		_relayout()

func _relayout() -> void:
	_built_for = mode()
	_built_rev = Pad.rev
	_segs.clear()
	var txt := current_text()
	var f := _font()
	var i := 0
	var buf := ""
	while i < txt.length():
		var c := txt[i]
		if c == "{" and _built_for == "pad":
			var j := txt.find("}", i)
			var tok := txt.substr(i + 1, j - i - 1) if j > 0 else ""
			if TOKENS.has(tok):
				if buf != "":
					_segs.append({"t": "text", "s": buf, "w": f.get_string_size(buf, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x})
					buf = ""
				_segs.append({"t": "glyph", "s": tok, "w": glyph_width(tok, glyph_h())})
				i = j + 1
				continue
		buf += c
		i += 1
	if buf != "":
		_segs.append({"t": "text", "s": buf, "w": f.get_string_size(buf, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x})
	_total = 0.0
	for s in _segs:
		_total += float(s["w"])
	custom_minimum_size = Vector2(_total + 4.0, glyph_h() + 4.0)
	queue_redraw()

func _font() -> Font:
	var f := get_theme_default_font()
	return f if f != null else ThemeDB.fallback_font

func _draw() -> void:
	var f := _font()
	var h := glyph_h()
	var x := 0.0
	match align:
		HORIZONTAL_ALIGNMENT_CENTER:
			x = maxf((size.x - _total) * 0.5, 0.0)
		HORIZONTAL_ALIGNMENT_RIGHT:
			x = maxf(size.x - _total, 0.0)
	var cy := size.y * 0.5
	var base := cy + f.get_ascent(font_size) * 0.5 - f.get_descent(font_size) * 0.5
	for s in _segs:
		if s["t"] == "text":
			var pos := Vector2(x, base)
			if outline_size > 0:
				draw_string_outline(f, pos, s["s"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline_size, outline_color)
			draw_string(f, pos, s["s"], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		else:
			draw_glyph(self, s["s"], Vector2(x, cy - h * 0.5), h, f)
		x += float(s["w"])

# ------------------------------------------------------------------------------------------------ glyphs

static func glyph_width(tok: String, h: float) -> float:
	match tok:
		"A", "B", "X", "Y", "LS":
			return h * 1.15
		"DPAD", "DPAD_H", "DPAD_V":
			return h * 1.15
		"LB", "RB", "LT", "RT", "START", "BACK":
			return h * 1.85
	return h

## Draws one glyph with its top-left at `at`, `h` tall (the circle is `h` wide; pills are wider).
static func draw_glyph(ci: CanvasItem, tok: String, at: Vector2, h: float, font: Font = null) -> void:
	var f: Font = font if font != null else ThemeDB.fallback_font
	var w := glyph_width(tok, h)
	match tok:
		"A", "B", "X", "Y":
			var c := at + Vector2(w * 0.5, h * 0.5)
			var r := h * 0.5 - 1.0
			var col: Color = ACCENT[tok]
			ci.draw_circle(c, r, NAVY)
			ci.draw_arc(c, r - 1.0, 0.0, TAU, 28, col, 2.5, true)
			if Pad.style == "ps":
				_ps_shape(ci, tok, c, r * 0.46, col)
			else:
				var letter := Pad.face_label(tok)
				var fs := int(h * 0.62)
				var sz := f.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
				ci.draw_string(f, c + Vector2(-sz.x * 0.5, f.get_ascent(fs) * 0.5 - f.get_descent(fs) * 0.5 + 1.0), letter,
					HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		"DPAD", "DPAD_H", "DPAD_V":
			var c := at + Vector2(w * 0.5, h * 0.5)
			var arm := h * 0.5 - 1.0
			var th := h * 0.34
			var lit := Color("#53ecff")
			var base_col := Color("#dfe6ff")
			var horiz := tok != "DPAD_V"
			var vert := tok != "DPAD_H"
			# plus shape: navy outline first, then the fill
			ci.draw_rect(Rect2(c.x - arm - 1.5, c.y - th * 0.5 - 1.5, arm * 2.0 + 3.0, th + 3.0), NAVY)
			ci.draw_rect(Rect2(c.x - th * 0.5 - 1.5, c.y - arm - 1.5, th + 3.0, arm * 2.0 + 3.0), NAVY)
			ci.draw_rect(Rect2(c.x - arm, c.y - th * 0.5, arm * 2.0, th), lit if (horiz and not vert) else base_col)
			ci.draw_rect(Rect2(c.x - th * 0.5, c.y - arm, th, arm * 2.0), lit if (vert and not horiz) else base_col)
			ci.draw_rect(Rect2(c.x - th * 0.5, c.y - th * 0.5, th, th), NAVY.lightened(0.15))
			if tok != "DPAD":   # the lit axis gets small arrow heads
				var d := Vector2(1, 0) if horiz else Vector2(0, 1)
				var n := Vector2(-d.y, d.x)
				for sgn in [-1.0, 1.0]:
					var tip: Vector2 = c + d * sgn * (arm - 0.5)
					ci.draw_colored_polygon(PackedVector2Array([tip, tip - d * sgn * th * 0.7 + n * th * 0.45, tip - d * sgn * th * 0.7 - n * th * 0.45]), NAVY)
		"LS":
			var c := at + Vector2(w * 0.5, h * 0.5)
			var r := h * 0.5 - 1.0
			ci.draw_circle(c, r, NAVY)
			ci.draw_arc(c, r - 1.0, 0.0, TAU, 28, Color("#dfe6ff"), 2.5, true)
			ci.draw_circle(c, r * 0.42, Color("#dfe6ff"))
			var fs := int(h * 0.42)
			var sz := f.get_string_size("L", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			ci.draw_string(f, c + Vector2(-sz.x * 0.5, f.get_ascent(fs) * 0.5 - f.get_descent(fs) * 0.5 + 1.0), "L",
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, NAVY)
		"LB", "RB", "LT", "RT":
			var rect := Rect2(at + Vector2(1, h * 0.12), Vector2(w - 2.0, h * 0.76))
			_pill(ci, rect, NAVY, Color("#dfe6ff"))
			var cap := Pad.shoulder_label(tok)
			var fs := int(h * 0.5)
			var sz := f.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			ci.draw_string(f, rect.get_center() + Vector2(-sz.x * 0.5, f.get_ascent(fs) * 0.5 - f.get_descent(fs) * 0.5 + 1.0), cap,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#dfe6ff"))
		"START", "BACK":
			var rect := Rect2(at + Vector2(1, h * 0.12), Vector2(w - 2.0, h * 0.76))
			_pill(ci, rect, NAVY, Color("#dfe6ff"))
			var c := rect.get_center()
			if tok == "START":   # three lines
				for k in [-1.0, 0.0, 1.0]:
					ci.draw_line(c + Vector2(-h * 0.2, k * h * 0.14), c + Vector2(h * 0.2, k * h * 0.14), Color("#dfe6ff"), 2.0)
			else:   # two overlapping squares
				var s := h * 0.2
				ci.draw_rect(Rect2(c + Vector2(-s * 1.3, -s * 0.9), Vector2(s * 1.6, s * 1.6)), Color("#dfe6ff"), false, 1.8)
				ci.draw_rect(Rect2(c + Vector2(-s * 0.3, -s * 0.7), Vector2(s * 1.6, s * 1.6)), Color("#dfe6ff"), false, 1.8)

static func _pill(ci: CanvasItem, rect: Rect2, fill: Color, edge: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(rect.size.y * 0.5))
	ci.draw_style_box(sb, rect)

## The PlayStation face symbols: cross (bottom), circle (right), square (left), triangle (top).
static func _ps_shape(ci: CanvasItem, tok: String, c: Vector2, r: float, col: Color) -> void:
	match tok:
		"A":
			ci.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), col, 2.4)
			ci.draw_line(c + Vector2(-r, r), c + Vector2(r, -r), col, 2.4)
		"B":
			ci.draw_arc(c, r, 0.0, TAU, 20, col, 2.4, true)
		"X":
			ci.draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), col, false, 2.4)
		_:
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, -r * 1.1), c + Vector2(r * 1.05, r * 0.8), c + Vector2(-r * 1.05, r * 0.8), c + Vector2(0, -r * 1.1)]), col, 2.4)
