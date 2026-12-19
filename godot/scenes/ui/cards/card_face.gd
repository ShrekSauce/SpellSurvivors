class_name CardFace
extends Control
## Draws the faceted-gem card background: shadow, glow, navy ring, element
## border, diagonal facets, gem frame and level pips. Text/icon are child nodes.

var size_px := Vector2(320, 427)
var c1 := Color.WHITE
var c2 := Color.GRAY
var edge := Color.WHITE
var level := 1
var max_level := 5
var tier := -1    # rarity tier 0..3 of an upgrade card (RarityDeco), -1 = a card with its own look (new spell, fusion, evolution, augment)
var _t := 0.0     # animation clock of the epic / legendary sweeps and sparks
var style := ""   # "fusion" (double gold border + sparkles) or "evolution" (rainbow border)
var glow := 0.0: # 0..1, tweened by CardView
	set(v):
		glow = v
		queue_redraw()

const RADIUS := 26.0
const GEM_SIZE := 130.0
const GEM_TOP := 44.0
const BANNER_H := 34.0

func _ready() -> void:
	set_process(tier >= 2)

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

static func gem_center(w: float) -> Vector2:
	return Vector2(w / 2.0, GEM_TOP + GEM_SIZE / 2.0)

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size_px)
	var navy := CardPalette.NAVY
	# soft drop shadow
	draw_colored_polygon(_round_poly(Rect2(r.position + Vector2(0, 8), r.size), RADIUS), Color(0, 0, 0, 0.35))
	if tier >= 1:
		RarityDeco.draw_aura(self, r, RADIUS, tier, _t)
	# element glow when focused
	if glow > 0.0:
		for k in range(10, 0, -1):
			var e := float(k) * 3.2
			draw_colored_polygon(_round_poly(r.grow(e + 4.0), RADIUS + e + 4.0),
				Color(edge, 0.06 * glow))
		draw_colored_polygon(_round_poly(r.grow(5.0), RADIUS + 5.0), Color(edge, glow))
	# outer navy ring + card body
	draw_colored_polygon(_round_poly(r.grow(3.0), RADIUS + 3.0), navy)
	var body := _round_poly(r, RADIUS)
	draw_colored_polygon(body, navy)
	# facets: CSS linear-gradient(150deg, c1 0-30%, c2 30-55%, navy 55%)
	var d := Vector2(0.5, 0.866)
	var length := r.size.x * absf(d.x) + r.size.y * absf(d.y)
	var center := r.size / 2.0
	var cut1 := (0.30 - 0.5) * length
	var cut2 := (0.55 - 0.5) * length
	var upper := _clip(body, d, center, cut2)
	if upper.size() >= 3:
		draw_colored_polygon(upper, c2)
	var top := _clip(body, d, center, cut1)
	if top.size() >= 3:
		draw_colored_polygon(top, c1)
	# thin element border
	var loop := body.duplicate()
	loop.append(body[0])
	draw_polyline(loop, edge, 2.0, true)
	if style == "evolution":
		var n := loop.size() - 1
		for i in n:
			draw_line(loop[i], loop[i + 1], Color.from_hsv(float(i) / n, 0.55, 1.0), 5.0, true)
	elif style == "fusion":
		var inner_loop := _round_poly(r.grow(-7.0), RADIUS - 5.0)
		inner_loop.append(inner_loop[0])
		draw_polyline(inner_loop, Color(edge, 0.8), 2.0, true)
		for c in [Vector2(22, 60), Vector2(r.size.x - 22, 60), Vector2(26, r.size.y - 70), Vector2(r.size.x - 26, r.size.y - 70)]:
			_sparkle(c, 9.0, edge)
	# navy kind banner across the top (text is a Label child)
	var ban := _clip(body, Vector2(0, 1), center, BANNER_H - center.y)
	if ban.size() >= 3:
		draw_colored_polygon(ban, navy)
	# gem frame
	var gc := gem_center(r.size.x)
	var hr := GEM_SIZE / 2.0
	var hex := _hex(gc, hr)
	draw_colored_polygon(hex, navy)
	var inner := _hex(gc, hr - 5.0)
	var hi := gc + Vector2(-0.1, -0.15) * GEM_SIZE
	for i in 6:
		var tri := PackedVector2Array([hi, inner[i], inner[(i + 1) % 6]])
		draw_polygon(tri, PackedColorArray([c1, c2, c2]))
	# level pips (diamonds)
	var pw := 18.0
	var ph := 24.0
	var gap := 8.0
	var total := max_level * pw + (max_level - 1) * gap
	var x0 := (r.size.x - total) / 2.0
	var y0 := r.size.y - (26.0 if tier >= 0 else 18.0) - ph
	for k in max_level:
		var px := x0 + k * (pw + gap)
		var col := edge if k < level else CardPalette.PIP_OFF
		draw_colored_polygon(PackedVector2Array([
			Vector2(px + pw / 2.0, y0), Vector2(px + pw, y0 + ph * 0.35),
			Vector2(px + pw / 2.0, y0 + ph), Vector2(px, y0 + ph * 0.35)]), col)
	if tier >= 0:
		RarityDeco.draw_frame(self, r, RADIUS, tier)
		RarityDeco.draw_corners(self, r, tier)
		RarityDeco.draw_shimmer(self, body, r.size, tier, _t)
		RarityDeco.draw_sparks(self, r.size, tier, _t)
		RarityDeco.draw_ribbon(self, r.size.x, r.size.y - 6.0, tier)

func _sparkle(c: Vector2, rad: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad * 0.25, -rad * 0.25), c + Vector2(rad, 0),
		c + Vector2(rad * 0.25, rad * 0.25), c + Vector2(0, rad), c + Vector2(-rad * 0.25, rad * 0.25), c + Vector2(-rad, 0),
		c + Vector2(-rad * 0.25, -rad * 0.25)]), col)

func _hex(c: Vector2, rad: float) -> PackedVector2Array:
	# polygon(50% 0,100% 30%,100% 70%,50% 100%,0 70%,0 30%) on a square box
	return PackedVector2Array([
		c + Vector2(0, -rad), c + Vector2(rad, -rad * 0.4), c + Vector2(rad, rad * 0.4),
		c + Vector2(0, rad), c + Vector2(-rad, rad * 0.4), c + Vector2(-rad, -rad * 0.4)])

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

## Keeps the part of convex polygon `poly` where dot(p - center, d) <= cut.
func _clip(poly: PackedVector2Array, d: Vector2, center: Vector2, cut: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var da := (a - center).dot(d) - cut
		var db := (b - center).dot(d) - cut
		if da <= 0.0:
			out.append(a)
		if (da < 0.0) != (db < 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out
