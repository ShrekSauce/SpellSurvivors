class_name LootReel
extends Control
## One slot-machine reel of the chest reveal (presentation only, the loot is already decided by the sim).
## A vertical strip of item cells scrolls down through a framed window, decelerates, overshoots a little and settles on
## the prize cell. The strip is built by ChestPanel: filler cells come from the real loot pool, the last cell is the
## sim's result. The reel never rolls anything from the sim's RNG streams.

signal landed(reel: LootReel)
## A cell crossed the payline (hook for sound / ticks); `speed` is 0..1.
signal ticked(reel: LootReel, speed: float)

enum S { IDLE, WAIT, SPIN, SETTLE, SKIP, DONE }

const NAVY := Color("#202340")
const TIER_COLORS: Array[Color] = [Color("#d5dbea"), Color("#3aa0ff"), Color("#b05cff"), Color("#ffb300")]   # = RarityDeco.COLORS
const PAD := 10.0
const WIN_ASPECT := 1.72     # window height in cells
const OVERSHOOT := 0.16      # cells the strip runs past the prize before it settles back
const SETTLE_T := 0.26
const SKIP_T := 0.2
const BLUR_SPEED := 14.0     # cells / s that count as full blur

var tier := 0
var anticipate := false      # last reel of a rare+ chest: slow crawl, pulsing frame
var spin_time := 1.4
var ease_pow := 2.3
var start_delay := 0.0
var item: Dictionary = {}    # the prize (sim card dict)
var pitch := 160.0           # cell height

var _state := S.IDLE
var _t := 0.0
var _pos := 0.0
var _dist := 0.0
var _y_start := 0.0
var _last_idx := -1
var _blur := 0.0
var _flash := 0.0
var _kick := 0.0
var _pulse_t := 0.0
var _skip_from := 0.0
var _frame_style: StyleBoxFlat
var _prize_style: StyleBoxFlat
var _strip: Control
var _clip: Control
var _over: Control
var _cells_n := 0

func is_done() -> bool:
	return _state == S.DONE

## Window size for a reel of width `w`.
static func window_size(w: float) -> Vector2:
	var cell := w - 2.0 * PAD
	return Vector2(w, cell * WIN_ASPECT + 2.0 * PAD)

## `specs`: cells in visit order, the last one is the prize; `above` is the cell sitting above the prize.
## Each spec: {card, visual, gold}.
func setup(w: float, p_item: Dictionary, p_tier: int, specs: Array, above: Dictionary) -> LootReel:
	item = p_item
	tier = p_tier
	size = window_size(w)
	custom_minimum_size = size
	pivot_offset = size / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pitch = w - 2.0 * PAD

	var frame := Panel.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = Color("#12142a")
	_frame_style.set_corner_radius_all(24)
	_frame_style.set_border_width_all(5)
	_frame_style.border_color = Color("#4b5190")
	_frame_style.shadow_color = Color(0, 0, 0, 0.4)
	_frame_style.shadow_size = 10
	_frame_style.shadow_offset = Vector2(0, 8)
	frame.add_theme_stylebox_override("panel", _frame_style)
	add_child(frame)

	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.position = Vector2(PAD, PAD)
	_clip.size = size - Vector2(2.0 * PAD, 2.0 * PAD)
	add_child(_clip)
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_strip)

	# cell rows, top to bottom: above | prize | specs[K-1] | ... | specs[0]
	var k := specs.size() - 1
	_cells_n = k + 2
	var cw := _clip.size.x
	_strip.size = Vector2(cw, pitch * _cells_n)
	_add_cell(above, 0, cw)
	for j in specs.size():
		var cell := _add_cell(specs[j], k - j + 1, cw)
		if j == k:
			_prize_style = cell.get_meta("style", null)
	_dist = k * pitch
	var center := _clip.size.y / 2.0
	_y_start = center - (k + 1.5) * pitch
	_strip.position.y = _y_start

	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	add_child(_over)
	set_process(false)
	return self

func _add_cell(spec: Dictionary, row: int, cw: float) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.position = Vector2(0, row * pitch)
	c.size = Vector2(cw, pitch)
	_strip.add_child(c)
	var inset := 6.0
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = Vector2(inset, inset)
	panel.size = Vector2(cw - 2.0 * inset, pitch - 2.0 * inset)
	var card: Dictionary = spec["card"]
	var visual: Dictionary = spec["visual"]
	var gold: bool = spec.get("gold", false)
	var el: Dictionary = CardPalette.element(card, visual) if not gold else \
		{"c1": Color("#ffe58a"), "c2": Color("#8a5a10"), "edge": Color("#ffd23f")}
	var sb := StyleBoxFlat.new()
	sb.bg_color = (el["c2"] as Color).darkened(0.55)
	sb.set_corner_radius_all(20)
	sb.set_border_width_all(3)
	sb.border_color = (el["edge"] as Color).darkened(0.25)
	panel.add_theme_stylebox_override("panel", sb)
	c.add_child(panel)
	c.set_meta("style", sb)
	var isz := pitch * 0.58
	var ctr := Vector2(cw / 2.0, pitch / 2.0)
	if gold:
		var coin := Control.new()
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.size = Vector2(isz, isz)
		coin.position = ctr - coin.size / 2.0
		coin.draw.connect(func():
			var m := coin.size / 2.0
			var r := coin.size.x * 0.5
			coin.draw_circle(m, r, Color("#c98f1a"))
			coin.draw_circle(m, r * 0.86, Color("#ffd23f"))
			coin.draw_circle(m, r * 0.62, Color("#ffe58a"))
			coin.draw_arc(m, r * 0.62, 0.0, TAU, 32, Color("#c98f1a"), 3.0))
		c.add_child(coin)
	else:
		var icon := IconView.new()
		icon.shape = visual["shape"]
		icon.color = (visual["color"] as Color).lerp(Color.WHITE, 0.45)
		icon.texture = visual["texture"]
		icon.size = Vector2(isz, isz)
		icon.position = ctr - icon.size / 2.0
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(icon)
	return c

## Starts spinning after `delay` seconds.
func start(delay: float) -> void:
	start_delay = delay
	_t = 0.0
	_state = S.WAIT
	set_process(true)

## Skip: slide quickly to the prize (staggered by `delay`), then land with the normal settle.
func skip(delay := 0.0) -> void:
	if _state == S.DONE or _state == S.SKIP:
		return
	if _state == S.SETTLE:
		return
	_skip_from = _pos
	_t = -delay
	_state = S.SKIP
	set_process(true)

func _process(delta: float) -> void:
	var prev := _pos
	var over := OVERSHOOT * pitch
	match _state:
		S.WAIT:
			_t += delta
			if _t >= start_delay:
				_t = 0.0
				_state = S.SPIN
		S.SPIN:
			_t += delta
			var u := clampf(_t / spin_time, 0.0, 1.0)
			_pos = (_dist + over) * (1.0 - pow(1.0 - u, ease_pow))
			if u >= 1.0:
				_t = 0.0
				_state = S.SETTLE
		S.SETTLE:
			_t += delta
			var v := clampf(_t / SETTLE_T, 0.0, 1.0)
			_pos = _dist + over * (1.0 - smoothstep(0.0, 1.0, v))
			if v >= 1.0:
				_land()
		S.SKIP:
			_t += delta
			var w := clampf(_t / SKIP_T, 0.0, 1.0)
			_pos = lerpf(_skip_from, _dist, 1.0 - pow(1.0 - w, 3.0))
			if w >= 1.0:
				_pos = _dist
				_land()
	var speed := absf(_pos - prev) / maxf(delta, 0.0001) / pitch
	_blur = lerpf(_blur, clampf(speed / BLUR_SPEED, 0.0, 1.0), 0.5)
	_strip.position.y = _y_start + _pos
	_strip.modulate.a = lerpf(1.0, 0.6, _blur)
	var idx := int(floor((_pos + pitch * 0.5) / pitch))
	if idx != _last_idx:
		if _last_idx >= 0 and _state != S.DONE:
			_kick = 1.0
			ticked.emit(self, clampf(speed / BLUR_SPEED, 0.0, 1.0))
		_last_idx = idx
	_kick = maxf(0.0, _kick - delta * 7.0)
	_flash = maxf(0.0, _flash - delta * 2.6)
	_pulse_t += delta
	if anticipate and _state != S.DONE and _state != S.IDLE:
		var pu := 0.5 + 0.5 * sin(_pulse_t * 11.0)
		_frame_style.border_color = Color("#4b5190").lerp(TIER_COLORS[tier], 0.35 + 0.65 * pu)
		_frame_style.shadow_color = Color(TIER_COLORS[tier], 0.25 + 0.4 * pu)
		_frame_style.shadow_size = 12 + int(10.0 * pu)
		scale = Vector2.ONE * (1.0 + 0.012 * pu)
	_over.queue_redraw()
	if _state == S.DONE and _flash <= 0.0 and _kick <= 0.0:
		set_process(false)

func _land() -> void:
	_state = S.DONE
	_pos = _dist
	_flash = 1.0
	var col := TIER_COLORS[tier]
	_frame_style.border_color = col
	_frame_style.shadow_color = Color(col, 0.55)
	_frame_style.shadow_size = 22
	if _prize_style != null:
		_prize_style.border_color = col
		_prize_style.set_border_width_all(6)
	_strip.modulate.a = 1.0
	pivot_offset = size / 2.0
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE * 1.1, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	landed.emit(self)

func _draw_over() -> void:
	var s := _over.size
	var inner := Rect2(PAD, PAD, s.x - 2.0 * PAD, s.y - 2.0 * PAD)
	# cylinder shading: dark at the top and bottom edges
	var band := inner.size.y * 0.3
	var dark := Color(0.04, 0.05, 0.12, 0.85)
	var clear := Color(0.04, 0.05, 0.12, 0.0)
	_over.draw_polygon(PackedVector2Array([inner.position, inner.position + Vector2(inner.size.x, 0),
		inner.position + Vector2(inner.size.x, band), inner.position + Vector2(0, band)]),
		PackedColorArray([dark, dark, clear, clear]))
	var by := inner.end.y - band
	_over.draw_polygon(PackedVector2Array([Vector2(inner.position.x, by), Vector2(inner.end.x, by),
		inner.end, Vector2(inner.position.x, inner.end.y)]), PackedColorArray([clear, clear, dark, dark]))
	# speed streaks
	if _blur > 0.08:
		for i in 9:
			var x := inner.position.x + inner.size.x * (0.08 + 0.105 * i)
			var len := inner.size.y * (0.25 + 0.2 * fmod(i * 0.37, 1.0))
			var y := fposmod(_pos * (1.2 + 0.11 * i) + i * 91.0, inner.size.y + len) - len
			var a := _blur * 0.3
			_over.draw_line(Vector2(x, inner.position.y + y), Vector2(x, inner.position.y + y + len), Color(1, 1, 1, a), 3.0)
	# payline pointers (they kick on every tick)
	var cy := s.y / 2.0
	var k := _kick * 6.0
	var pc := Color("#ffd23f")
	var pr := 13.0
	_over.draw_colored_polygon(PackedVector2Array([Vector2(2.0 + k, cy - pr), Vector2(2.0 + k, cy + pr), Vector2(2.0 + pr + k, cy)]), pc)
	_over.draw_colored_polygon(PackedVector2Array([Vector2(s.x - 2.0 - k, cy - pr), Vector2(s.x - 2.0 - k, cy + pr), Vector2(s.x - 2.0 - pr - k, cy)]), pc)
	# landing flash
	if _flash > 0.0:
		var col := TIER_COLORS[tier]
		_over.draw_rect(inner, Color(col.lerp(Color.WHITE, 0.5), _flash * 0.55))
