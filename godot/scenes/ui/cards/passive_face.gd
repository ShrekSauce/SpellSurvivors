class_name PassiveFace
extends Control
## Draws the passive ("stone tablet") card background: hard navy drop shadow,
## parchment body with a navy border, inner dashed border and the round
## medallion. Text/icon are child nodes of CardView.

const PARCHMENT := Color("#efe6d2")
const DASH := Color("#b9ab8c")
const MEDAL_SHADE := Color("#e2d6bb")
const RADIUS := 20.0
const MEDAL_CENTER_Y := 80.0
const MEDAL_R := 44.0

var size_px := Vector2(320, 320)
var edge := Color("#ffc27a") # glow colour
var tier := -1    # rarity tier 0..3 (RarityDeco), -1 = none
var _t := 0.0
var glow := 0.0:
	set(v):
		glow = v
		queue_redraw()

func _ready() -> void:
	set_process(tier >= 2)

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

static func medal_center(w: float) -> Vector2:
	return Vector2(w / 2.0, MEDAL_CENTER_Y)

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size_px)
	var navy := CardPalette.NAVY
	if tier >= 1:
		RarityDeco.draw_aura(self, r, RADIUS, tier, _t)
	if glow > 0.0:
		for k in range(8, 0, -1):
			var e := float(k) * 3.2
			draw_colored_polygon(_round_poly(r.grow(e + 4.0), RADIUS + e + 4.0), Color(edge, 0.06 * glow))
		draw_colored_polygon(_round_poly(r.grow(6.0), RADIUS + 6.0), Color(edge, glow))
	# hard drop shadow, then navy border and parchment
	draw_colored_polygon(_round_poly(Rect2(r.position + Vector2(0, 8), r.size), RADIUS), navy)
	draw_colored_polygon(_round_poly(r, RADIUS), navy)
	draw_colored_polygon(_round_poly(r.grow(-4.0), RADIUS - 4.0), PARCHMENT)
	if tier >= 0:   # the navy border takes the tier's colour, heavier and doubled with the tier
		RarityDeco.draw_frame(self, r, RADIUS, tier)
	# inner dashed border
	var loop := _round_poly(r.grow(-13.0), RADIUS - 11.0)
	loop.append(loop[0])
	_dashed(loop, DASH, 3.0, 12.0, 9.0)
	# medallion
	var mc := medal_center(r.size.x)
	draw_circle(mc, MEDAL_R + 4.0, navy)
	draw_circle(mc, MEDAL_R, MEDAL_SHADE)
	draw_circle(mc + Vector2(0, -3), MEDAL_R - 1.0, Color.WHITE)
	if tier >= 0:
		RarityDeco.draw_corners(self, r, tier)
		RarityDeco.draw_shimmer(self, _round_poly(r, RADIUS), r.size, tier, _t)
		RarityDeco.draw_sparks(self, r.size, tier, _t)
		RarityDeco.draw_ribbon(self, r.size.x, r.size.y - 4.0, tier)

func _dashed(pts: PackedVector2Array, col: Color, width: float, dash: float, gap: float) -> void:
	var on := true
	var left := dash
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg := a.distance_to(b)
		var d := 0.0
		while d < seg:
			var step := minf(left, seg - d)
			if on:
				draw_line(a.lerp(b, d / seg), a.lerp(b, (d + step) / seg), col, width, true)
			d += step
			left -= step
			if left <= 0.001:
				on = not on
				left = dash if on else gap

func _round_poly(r: Rect2, rad: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [
		[Vector2(r.end.x - rad, r.position.y + rad), -PI / 2.0],
		[Vector2(r.end.x - rad, r.end.y - rad), 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), PI / 2.0],
		[Vector2(r.position.x + rad, r.position.y + rad), PI]]
	for c in corners:
		for s in 9:
			pts.append(c[0] + Vector2.from_angle(c[1] + s * (PI / 2.0) / 8.0) * rad)
	return pts
