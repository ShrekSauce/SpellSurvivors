class_name RarityDeco
extends RefCounted
## What makes a card's rarity readable at a glance (loot pass, 2026-12-18). The four tiers (common, rare, epic, legendary) each get their own
## colour, frame weight, corner ornament, ribbon shape, pip count and name, so the tier can be read without the colour:
##   common     grey frame, flat ribbon, 1 pip, no glow
##   rare       blue frame, notched ribbon, 2 pips, square corner studs, soft glow
##   epic       purple double frame, pointed ribbon, 3 pips, diamond corners, glow and a light sweep over the card
##   legendary  gold triple frame, crowned ribbon, 4 pips, star corners, strong pulsing glow, sweeps and rising sparks
## Used by CardFace (spell cards), PassiveFace (tome / boost / shrine cards) and the chest reel. Fusion, evolution, new-spell and augment
## cards keep their own look (`tier_of` is -1 for them).

## Dev: draw the cards the way they looked before the loot pass (before / after screenshots: tests/loot_shots_test.gd --legacy).
static var legacy := false
const NAMES := ["COMMON", "RARE", "EPIC", "LEGENDARY"]
const COLORS: Array[Color] = [Color("#d5dbea"), Color("#3aa0ff"), Color("#b05cff"), Color("#ffb300")]
const NAVY := Color("#202340")
## Frame weight, aura strength (alpha of the outermost layer) and ribbon height per tier. Aura 0 = none.
const FRAME_W := [2.0, 5.0, 7.0, 9.0]
const AURA := [0.0, 0.12, 0.20, 0.30]
const RIBBON_H := 30.0

## Tier of an upgrade-style card (spell level, tome, boost, shrine blessing), -1 for the cards that keep their own look.
static func tier_of(card: Dictionary) -> int:
	if legacy:
		return -1
	if str(card.get("type", "")) in ["spell_level", "stat", "boost"]:
		return clampi(index_of(str(card.get("rarity", "common"))), 0, 3)
	return -1

static func index_of(id: String) -> int:
	return ["common", "rare", "epic", "legendary"].find(id.to_lower())

static func color(tier: int) -> Color:
	return COLORS[clampi(tier, 0, 3)]

static func round_poly(r: Rect2, rad: float) -> PackedVector2Array:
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
static func clip_poly(poly: PackedVector2Array, d: Vector2, center: Vector2, cut: float) -> PackedVector2Array:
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

## The halo behind the card: layers growing outwards, brighter and wider with the tier, pulsing slowly on legendary.
static func draw_aura(c: CanvasItem, r: Rect2, radius: float, tier: int, t: float) -> void:
	if tier <= 0:
		return
	var col := color(tier)
	var pulse := 1.0 if tier < 3 else 0.82 + 0.18 * sin(t * 3.2)
	var layers := 6 + 2 * tier
	for k in range(layers, 0, -1):
		var e := float(k) * 3.0
		c.draw_colored_polygon(round_poly(r.grow(e), radius + e), Color(col, AURA[tier] / float(layers) * 1.6 * pulse))

## Frame lines inside the card border: rare one heavy line, epic a second thin one, legendary a third.
static func draw_frame(c: CanvasItem, r: Rect2, radius: float, tier: int) -> void:
	var col := color(tier)
	var loop := round_poly(r.grow(-FRAME_W[tier] * 0.5), radius - FRAME_W[tier] * 0.5)
	loop.append(loop[0])
	c.draw_polyline(loop, col, FRAME_W[tier], true)
	if tier >= 2:
		_inner_line(c, r, FRAME_W[tier] + 5.0, Color(col.lightened(0.35), 0.9), 2.0)
	if tier >= 3:
		_inner_line(c, r, FRAME_W[tier] + 12.0, Color(col, 0.6), 1.5)

## An inner trim line down both sides and along the bottom; left open at the top so it never
## strikes through the card's header text.
static func _inner_line(c: CanvasItem, r: Rect2, d: float, col: Color, w: float) -> void:
	var q := r.grow(-d)
	var top := r.position.y + 40.0
	var ch := 8.0
	c.draw_polyline(PackedVector2Array([Vector2(q.position.x, top), Vector2(q.position.x, q.end.y - ch), Vector2(q.position.x + ch, q.end.y),
		Vector2(q.end.x - ch, q.end.y), Vector2(q.end.x, q.end.y - ch), Vector2(q.end.x, top)]), col, w, true)

## Corner ornaments: studs (rare), diamonds (epic), four-point stars (legendary).
static func draw_corners(c: CanvasItem, r: Rect2, tier: int) -> void:
	if tier < 1:
		return
	var col := color(tier)
	var m: float = FRAME_W[tier] + 11.0
	for p in [r.position + Vector2(m, m), Vector2(r.end.x - m, r.position.y + m), Vector2(r.position.x + m, r.end.y - m), r.end - Vector2(m, m)]:
		match tier:
			1:
				c.draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), col)
			2:
				_diamond(c, p, 8.0, col.lightened(0.25))
			3:
				_star(c, p, 11.0, col.lightened(0.4))

static func _diamond(c: CanvasItem, p: Vector2, rad: float, col: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -rad), p + Vector2(rad * 0.7, 0), p + Vector2(0, rad), p + Vector2(-rad * 0.7, 0)]), col)

static func _star(c: CanvasItem, p: Vector2, rad: float, col: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -rad), p + Vector2(rad * 0.25, -rad * 0.25), p + Vector2(rad, 0),
		p + Vector2(rad * 0.25, rad * 0.25), p + Vector2(0, rad), p + Vector2(-rad * 0.25, rad * 0.25), p + Vector2(-rad, 0),
		p + Vector2(-rad * 0.25, -rad * 0.25)]), col)

## A light band sweeping diagonally over the card (epic: every few seconds, legendary: faster and brighter).
static func draw_shimmer(c: CanvasItem, body: PackedVector2Array, size: Vector2, tier: int, t: float) -> void:
	if tier < 2:
		return
	var period := 3.6 if tier == 2 else 2.4
	var u := fposmod(t, period) / period   # 0..1 across, the rest of the period is quiet
	if u > 0.45:
		return
	var d := Vector2(0.7, 0.714).normalized()
	var length := size.x * absf(d.x) + size.y * absf(d.y)
	var centre := size / 2.0
	var pos := lerpf(-0.6, 0.6, u / 0.45) * length
	var half := length * 0.06
	var upper := clip_poly(body, d, centre, pos + half)
	if upper.size() < 3:
		return
	var band := clip_poly(upper, -d, centre, -(pos - half))
	if band.size() >= 3:
		c.draw_colored_polygon(band, Color(1, 1, 1, 0.20 if tier == 2 else 0.30))

## Sparks drifting up the card edges (legendary; epic gets a few twinkles).
static func draw_sparks(c: CanvasItem, size: Vector2, tier: int, t: float) -> void:
	if tier < 2:
		return
	var n := 7 if tier == 3 else 3
	var col := color(tier).lightened(0.5)
	for i in n:
		var seed_x := fmod(float(i) * 0.6180339, 1.0)
		var speed := 0.16 + 0.1 * fmod(float(i) * 0.37, 1.0)
		var u := fposmod(t * speed + float(i) * 0.31, 1.0)
		var x := lerpf(10.0, size.x - 10.0, seed_x) + sin(t * 2.0 + i) * 4.0
		var y := size.y - 8.0 - u * (size.y - 16.0)
		var a := sin(u * PI)
		_star(c, Vector2(x, y), 3.0 + 3.0 * a, Color(col, 0.85 * a))

## Pips: tier + 1 small diamonds (so the tier can be counted without the colour).
static func draw_pips(c: CanvasItem, left: Vector2, tier: int, pip: float, col: Color) -> void:
	for k in tier + 1:
		_diamond(c, left + Vector2(k * (pip * 1.5), 0), pip * 0.62, col)

## The ribbon across the bottom edge of the card: tier name and pips, its shape grows with the tier.
static func draw_ribbon(c: Control, w: float, y: float, tier: int) -> void:
	var font := c.get_theme_default_font()
	var fs := 22
	var text: String = NAMES[tier]
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pip := 9.0
	var pips_w := (tier + 1) * pip * 1.5
	var rw := tw + 40.0 + pips_w
	var h := RIBBON_H
	var x0 := w / 2.0 - rw / 2.0
	var x1 := w / 2.0 + rw / 2.0
	var top := y - h / 2.0
	var bot := y + h / 2.0
	var col := color(tier)
	var pts: PackedVector2Array
	match tier:
		0:
			pts = PackedVector2Array([Vector2(x0, top), Vector2(x1, top), Vector2(x1, bot), Vector2(x0, bot)])
		1:   # notched (swallow-tail) ends
			pts = PackedVector2Array([Vector2(x0 - 6, top), Vector2(x1 + 6, top), Vector2(x1 - 2, y), Vector2(x1 + 6, bot), Vector2(x0 - 6, bot), Vector2(x0 + 2, y)])
		2:   # pointed ends
			pts = PackedVector2Array([Vector2(x0 - 14, y), Vector2(x0 + 2, top), Vector2(x1 - 2, top), Vector2(x1 + 14, y), Vector2(x1 - 2, bot), Vector2(x0 + 2, bot)])
		_:   # pointed ends and a crown of three spikes
			var cx := w / 2.0
			pts = PackedVector2Array([Vector2(x0 - 18, y), Vector2(x0 + 2, top), Vector2(cx - rw * 0.3, top), Vector2(cx - rw * 0.3 + 7, top - 11),
				Vector2(cx - 7, top), Vector2(cx, top - 15), Vector2(cx + 7, top), Vector2(cx + rw * 0.3 - 7, top - 11), Vector2(cx + rw * 0.3, top),
				Vector2(x1 - 2, top), Vector2(x1 + 18, y), Vector2(x1 - 2, bot), Vector2(x0 + 2, bot)])
	var outline := Geometry2D.offset_polygon(pts, 3.0)
	if not outline.is_empty():
		c.draw_colored_polygon(outline[0], NAVY)
	c.draw_colored_polygon(pts, col)
	c.draw_line(Vector2(x0 + 4, top + 3), Vector2(x1 - 4, top + 3), Color(1, 1, 1, 0.45), 2.0)
	c.draw_string(font, Vector2(x0 + 18.0, y + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, NAVY)
	draw_pips(c, Vector2(x0 + 18.0 + tw + 14.0, y), tier, pip, NAVY)
