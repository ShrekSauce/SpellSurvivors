class_name RunBanner
extends Control
## The one in-run text slot: a slim banner under the timer (never over the wizard). Used for the few things the player
## cannot see for themselves: a boss arriving, an objective's task and outcome, a fusion / evolution, a second wind,
## the Shades. Routine wave pressure (rings, swarms, ambushes) gets NO text: telegraphs, audio and the enemies speak.
##
## STYLE RULES (also in docs/DECISIONS.md, "Overnight QA"): one banner at a time (queued, a higher priority replaces),
## sentence case, no exclamation marks, a title (<= ~32 chars) plus an optional short second line, the game's own UI
## font, a navy tab-shaped backing with a coloured icon chip, 2.3 s on screen at most.
## Call `show_text(title, sub, accent, icon, prio, hold)`; icons: fuse evolve crown bell flag eye core curse check cross.

const NAVY := Color("#1c1e3c")
const EDGE := Color("#101226")
const SUB := Color("#c9cbe8")
const IN_T := 0.22
const OUT_T := 0.28
const MAX_QUEUE := 3

## Y of the slot's top edge; the HUD moves it below the boss bar / objective panel when one is up.
var top_y := 50.0

var _cur: Dictionary = {}
var _age := 0.0
var _queue: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func show_text(title: String, sub := "", accent := Color("#ffd23f"), icon := "", prio := 1, hold := 1.8) -> void:
	var b := {"title": title, "sub": sub, "accent": accent, "icon": icon, "prio": prio, "hold": hold}
	if not _cur.is_empty():
		if _cur.title == title and _cur.sub == sub:
			return
		if prio > int(_cur.prio):
			_queue.clear()   # the replaced one is dropped: it is older news
			_start(b)
			return
		for q in _queue:
			if q.title == title:
				return
		_queue.append(b)
		while _queue.size() > MAX_QUEUE:
			_queue.pop_front()
		return
	_start(b)

func _start(b: Dictionary) -> void:
	_cur = b
	_age = 0.0
	queue_redraw()

func clear() -> void:
	_cur = {}
	_queue.clear()
	queue_redraw()

func is_showing() -> bool:
	return not _cur.is_empty()

func current_title() -> String:
	return String(_cur.get("title", ""))

func _process(delta: float) -> void:
	if _cur.is_empty() or Sim.paused or Sim.paused_for_levelup:
		return   # waits out a pick screen / pause instead of expiring behind it
	_age += delta
	var hold: float = _cur.hold if _queue.is_empty() else minf(_cur.hold, 1.1)   # a backlog moves faster
	if _age >= IN_T + hold + OUT_T:
		_cur = {}
		if not _queue.is_empty():
			_start(_queue.pop_front())
	queue_redraw()

func _draw() -> void:
	if _cur.is_empty():
		return
	var font := get_theme_font("font", "Label")
	var title: String = _cur.title
	var sub: String = _cur.sub
	var accent: Color = _cur.accent
	var hold: float = _cur.hold if _queue.is_empty() else minf(_cur.hold, 1.1)
	# animation: slide + pop in, hold, slide up + fade out
	var a := 1.0
	var pop := 1.0
	var dy := 0.0
	if _age < IN_T:
		var k := _age / IN_T
		var e := 1.0 + 2.2 * pow(k - 1.0, 3.0) + 1.2 * pow(k - 1.0, 2.0)   # ease out back
		pop = lerpf(0.9, 1.0, e)
		dy = lerpf(-18.0, 0.0, e)
		a = clampf(k * 1.6, 0.0, 1.0)
	elif _age > IN_T + hold:
		var k := clampf((_age - IN_T - hold) / OUT_T, 0.0, 1.0)
		dy = -12.0 * k * k
		a = 1.0 - k
	var tsz := 24
	var ssz := 16
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, tsz).x
	var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssz).x if sub != "" else 0.0
	var chip_w := 62.0
	var h := 72.0 if sub != "" else 54.0
	var w := clampf(chip_w + 22.0 + maxf(tw, sw) + 26.0, 280.0, maxf(size.x - 40.0, 280.0))
	var x := (size.x - w) * 0.5
	var y := top_y + dy
	var c := Vector2(x + w * 0.5, y + h * 0.5)
	draw_set_transform(c - c * pop, 0.0, Vector2(pop, pop))
	var mod := Color(1, 1, 1, a)
	# shadow, body, inner highlight
	var sh := StyleBoxFlat.new()
	sh.bg_color = Color(0, 0, 0, 0.35 * a)
	_corners(sh, 22, 9)
	draw_style_box(sh, Rect2(x, y + 4.0, w, h))
	var body := StyleBoxFlat.new()
	body.bg_color = Color(NAVY, 0.96 * a)
	body.border_color = Color(EDGE, a)
	body.set_border_width_all(3)
	_corners(body, 22, 9)
	draw_style_box(body, Rect2(x, y, w, h))
	var rim := StyleBoxFlat.new()
	rim.draw_center = false
	rim.border_color = Color(accent, 0.35 * a)
	rim.set_border_width_all(2)
	_corners(rim, 19, 6)
	draw_style_box(rim, Rect2(x + 4.0, y + 4.0, w - 8.0, h - 8.0))
	# accent chip with a slanted right edge, and its icon
	var ac := Color(accent, a)
	draw_colored_polygon(PackedVector2Array([Vector2(x + 5.0, y + 11.0), Vector2(x + 14.0, y + 5.0), Vector2(x + chip_w, y + 5.0),
		Vector2(x + chip_w - 14.0, y + h - 5.0), Vector2(x + 14.0, y + h - 5.0), Vector2(x + 5.0, y + h - 11.0)]), ac)
	_icon(String(_cur.icon), Vector2(x + chip_w * 0.5 - 2.0, y + h * 0.5), Color(EDGE, a))
	# text
	var tx := x + chip_w + 14.0
	var ty := y + (h * 0.5 + 9.0 if sub == "" else 31.0)
	draw_string_outline(font, Vector2(tx, ty), title, HORIZONTAL_ALIGNMENT_LEFT, -1, tsz, 6, Color(EDGE, a))
	draw_string(font, Vector2(tx, ty), title, HORIZONTAL_ALIGNMENT_LEFT, -1, tsz, mod)
	if sub != "":
		draw_string(font, Vector2(tx, y + 55.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssz, Color(SUB, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func _corners(sb: StyleBoxFlat, big: int, small: int) -> void:
	sb.corner_radius_top_left = small
	sb.corner_radius_bottom_left = small
	sb.corner_radius_top_right = big
	sb.corner_radius_bottom_right = big

func _icon(kind: String, p: Vector2, col: Color) -> void:
	match kind:
		"fuse":   # two overlapping rings
			draw_arc(p + Vector2(-6, 0), 9.0, 0.0, TAU, 20, col, 3.0, true)
			draw_arc(p + Vector2(6, 0), 9.0, 0.0, TAU, 20, col, 3.0, true)
		"evolve":   # two stacked chevrons
			for k in 2:
				var o := Vector2(0, -6.0 + k * 10.0)
				draw_polyline(PackedVector2Array([p + o + Vector2(-9, 4), p + o + Vector2(0, -4), p + o + Vector2(9, 4)]), col, 3.5, true)
		"crown":
			draw_colored_polygon(PackedVector2Array([p + Vector2(-12, 9), p + Vector2(-12, -6), p + Vector2(-6, 1), p + Vector2(0, -10),
				p + Vector2(6, 1), p + Vector2(12, -6), p + Vector2(12, 9)]), col)
		"bell":
			draw_colored_polygon(PackedVector2Array([p + Vector2(-4, -11), p + Vector2(4, -11), p + Vector2(8, -2), p + Vector2(12, 7),
				p + Vector2(-12, 7), p + Vector2(-8, -2)]), col)
			draw_circle(p + Vector2(0, 11), 3.0, col)
		"flag":
			draw_line(p + Vector2(-7, 12), p + Vector2(-7, -11), col, 3.5, true)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-7, -11), p + Vector2(11, -5), p + Vector2(-7, 1)]), col)
		"eye":
			draw_arc(p + Vector2(0, 7), 13.0, deg_to_rad(215), deg_to_rad(325), 12, col, 3.0, true)
			draw_arc(p + Vector2(0, -7), 13.0, deg_to_rad(35), deg_to_rad(145), 12, col, 3.0, true)
			draw_circle(p, 4.5, col)
		"core":
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -12), p + Vector2(10, 0), p + Vector2(0, 12), p + Vector2(-10, 0)]), col)
		"curse":
			draw_circle(p, 11.0, col)
			draw_circle(p + Vector2(5, -3), 9.0, Color(_cur.accent, col.a))
		"check":
			draw_polyline(PackedVector2Array([p + Vector2(-9, 1), p + Vector2(-3, 8), p + Vector2(10, -8)]), col, 4.0, true)
		"cross":
			draw_line(p + Vector2(-8, -8), p + Vector2(8, 8), col, 4.0, true)
			draw_line(p + Vector2(8, -8), p + Vector2(-8, 8), col, 4.0, true)
		_:
			draw_circle(p, 7.0, col)
