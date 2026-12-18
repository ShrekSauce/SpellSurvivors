class_name BigProps
extends RefCounted
## Procedural low-poly props for the big maps (2026-12-17), built on ParkProps.MeshB like the originals: park landmarks
## (pine grove, hedge segment, market stall, Ferris wheel, long pier, stone circle, hilltop ruin) and graveyard ones
## (bell tower, orchard tree, rose hedge, cliff slab, fence run, obelisk, ossuary pit, bone pile, causeway post).
## Origin = ground contact. Segment props (hedge / cliff / rose hedge) are 1 u long along local X, centred, and are
## scaled along X per instance. Vertex colours are sRGB hexes (prop materials use vertex_color_is_srgb).

const MeshB := ParkProps.MeshB

# Park palette additions.
const HEDGE_A := Color("#2F6A3C")
const HEDGE_B := Color("#3E8A4B")
const HEDGE_C := Color("#265733")
const CANVAS_RED := Color("#D9573F")
const CANVAS_CREAM := Color("#F4E7C8")
const PLANK := Color("#C9A77A")
const PLANK_DARK := Color("#A98557")
const GOLD_TRIM := Color("#E8BF55")
const RUIN_A := Color("#B5A99A")
const RUIN_B := Color("#9C9183")
const RUIN_DARK := Color("#6F675C")
const IVY := Color("#478C49")
# Graveyard palette additions.
const G_STONE := Color("#9891B5")
const G_STONE_MID := Color("#7c74a0")
const G_STONE_SHADE := Color("#53496F")
const G_IRON := Color("#26273F")
const G_BARK := Color("#6a4d62")
const G_BARK_DARK := Color("#4d3a56")
const G_HEDGE := Color("#2c4b4e")
const G_HEDGE_LIGHT := Color("#3d5e4f")
const ROSE := Color("#C2476F")
const ROSE_LIGHT := Color("#E48AA8")
const BONE := Color("#E8E2D0")
const BONE_SHADE := Color("#B8B09A")
const GLOW := Color("#FFE296")

static func _q(m: MeshB, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, ref: Vector3) -> void:
	m.quad_out(a, b, c, d, col, ref)

## Pine at offset `o` with scale `s` appended to a builder (the park pine, shrunk and nudged).
static func _pine_at(m: MeshB, o: Vector3, s: float) -> void:
	m.cone(o, 0.3 * s, 0.2 * s, 1.0 * s, 6, ParkProps.TRUNK_DARK)
	m.cone(o + Vector3(0, 0.7 * s, 0), 1.55 * s, 0.0, 1.7 * s, 7, ParkProps.PINE_A, 0.2)
	m.cone(o + Vector3(0, 1.7 * s, 0), 1.2 * s, 0.0, 1.6 * s, 7, ParkProps.PINE_B, 0.5)
	m.cone(o + Vector3(0, 2.7 * s, 0), 0.85 * s, 0.0, 1.5 * s, 7, ParkProps.PINE_A, 0.1)
	m.cone(o + Vector3(0, 3.6 * s, 0), 0.5 * s, 0.0, 1.2 * s, 7, ParkProps.PINE_B, 0.4)

## Pine Highlands grove: a tall pine, three smaller ones and a fern bush, ~2 u radius (matches the circle blocker).
static func pine_grove() -> ArrayMesh:
	var m := MeshB.new()
	_pine_at(m, Vector3(-0.2, 0, 0.1), 1.2)
	_pine_at(m, Vector3(1.0, 0, -0.9), 0.85)
	_pine_at(m, Vector3(-1.05, 0, -0.95), 0.8)
	_pine_at(m, Vector3(0.45, 0, 1.2), 0.75)
	m.blob(Vector3(-1.2, 0.35, 0.9), Vector3(0.7, 0.45, 0.7), ParkProps.LEAF_DEEP.lerp(ParkProps.LEAF, 0.4), 0.14, 7, 0)
	return m.build()

## Formal hedge segment: 1 u long (X), 2.6 wide (Z), 2.1 tall, chamfered top.
static func hedge_seg(col_a := HEDGE_A, col_b := HEDGE_B, dark := HEDGE_C) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.09
	var hw := 1.3
	var prof := [Vector2(-hw, 0.0), Vector2(-hw, 1.4), Vector2(-hw * 0.72, 2.1), Vector2(hw * 0.72, 2.1), Vector2(hw, 1.4), Vector2(hw, 0.0)]
	var x0 := -0.5
	var x1 := 0.5
	var ref := Vector3(0, 1.0, 0)
	for i in prof.size() - 1:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		var col := col_a if i != 1 and i != 2 else col_b
		if i == 2:
			col = col_b
		_q(m, Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, b.y, b.x), col, ref)
	for e in [x0, x1]:   # end caps
		for i in range(1, prof.size() - 1):
			var a: Vector2 = prof[0]
			var b: Vector2 = prof[i]
			var c: Vector2 = prof[i + 1]
			m.tri_out(Vector3(e, a.y, a.x), Vector3(e, b.y, b.x), Vector3(e, c.y, c.x), dark, ref)
	# Clipped-leaf bumps along the crown.
	for k in 3:
		m.blob(Vector3(-0.32 + k * 0.32, 2.05, 0.0), Vector3(0.2, 0.2, 0.7), col_b, 0.15, 30 + k, 0)
	return m.build()

## Rose hedge: the hedge in teal-green with pink roses dotted on the crown and flanks.
static func rose_hedge() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.09
	var hw := 1.2
	var prof := [Vector2(-hw, 0.0), Vector2(-hw, 1.0), Vector2(-hw * 0.7, 1.6), Vector2(hw * 0.7, 1.6), Vector2(hw, 1.0), Vector2(hw, 0.0)]
	var ref := Vector3(0, 0.8, 0)
	for i in prof.size() - 1:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		_q(m, Vector3(-0.5, a.y, a.x), Vector3(0.5, a.y, a.x), Vector3(0.5, b.y, b.x), Vector3(-0.5, b.y, b.x), G_HEDGE if i != 2 else G_HEDGE_LIGHT, ref)
	for e in [-0.5, 0.5]:
		for i in range(1, prof.size() - 1):
			var a: Vector2 = prof[0]
			var b: Vector2 = prof[i]
			var c: Vector2 = prof[i + 1]
			m.tri_out(Vector3(e, a.y, a.x), Vector3(e, b.y, b.x), Vector3(e, c.y, c.x), G_HEDGE, ref)
	var spots := [Vector3(-0.35, 1.62, 0.2), Vector3(0.0, 1.66, -0.3), Vector3(0.38, 1.6, 0.35), Vector3(-0.1, 1.2, 1.18), Vector3(0.3, 1.1, -1.18), Vector3(-0.4, 1.0, -1.15)]
	for i in spots.size():
		m.blob(spots[i], Vector3(0.13, 0.11, 0.13), ROSE if i % 2 == 0 else ROSE_LIGHT, 0.15, 40 + i, 0)
	return m.build()

## Cliff slab: 1 u long (X), 2.4 thick, jagged 3.2 tall rock wall (the overlook drop).
static func cliff_seg() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.1
	var cols := [G_STONE_MID, G_STONE, G_STONE_SHADE]
	for k in 4:
		var x := -0.375 + k * 0.25
		var h := 2.6 + 0.8 * fposmod(sin(k * 7.3) * 43758.5, 1.0)
		m.box(Vector3(x, h * 0.5, 0.0), Vector3(0.27, h, 2.2 - 0.3 * (k % 2)), cols[k % 3], 0.1 * (k - 1.5))
	m.blob(Vector3(0.0, 0.5, 0.9), Vector3(0.5, 0.5, 0.55), G_STONE_SHADE, 0.2, 55, 0)
	return m.build()

## Market stall, 2.8 x 2.0, counter on the -Z side.
static func stall() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	for sx in [-1.2, 1.2]:
		for sz in [-0.8, 0.8]:
			m.box(Vector3(sx, 1.0, sz), Vector3(0.12, 2.0, 0.12), ParkProps.TRUNK_DARK)
	m.box(Vector3(0, 0.55, -0.7), Vector3(2.5, 0.9, 0.6), PLANK)          # counter
	m.box(Vector3(0, 1.03, -0.7), Vector3(2.6, 0.07, 0.7), PLANK_DARK)
	m.box(Vector3(0, 0.3, 0.5), Vector3(2.3, 0.6, 0.5), PLANK_DARK)       # back shelf
	# striped awning: 6 sloped boards
	for k in 6:
		var x := -1.25 + (k + 0.5) * (2.5 / 6.0)
		var col := CANVAS_RED if k % 2 == 0 else CANVAS_CREAM
		var a := Vector3(x - 0.21, 2.25, -1.05)
		var b := Vector3(x + 0.21, 2.25, -1.05)
		var c := Vector3(x + 0.21, 2.6, 0.95)
		var d := Vector3(x - 0.21, 2.6, 0.95)
		_q(m, a, b, c, d, col, Vector3(x, 2.0, 0))
		_q(m, a, d, c, b, col.darkened(0.15), Vector3(x, 2.0, 0))
	m.box(Vector3(0, 2.2, -1.05), Vector3(2.6, 0.18, 0.06), CANVAS_RED)
	# goods
	m.blob(Vector3(-0.6, 1.2, -0.7), Vector3(0.22, 0.17, 0.22), Color("#D14B3A"), 0.1, 61, 0)
	m.blob(Vector3(-0.2, 1.2, -0.7), Vector3(0.22, 0.17, 0.22), Color("#E8BF55"), 0.1, 62, 0)
	m.blob(Vector3(0.3, 1.2, -0.7), Vector3(0.24, 0.18, 0.24), Color("#62AE52"), 0.1, 63, 0)
	m.box(Vector3(0.8, 1.2, -0.7), Vector3(0.35, 0.3, 0.3), Color("#8A5630"))
	return m.build()

static func crate() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	m.box(Vector3(0, 0.3, 0), Vector3(0.7, 0.6, 0.7), PLANK_DARK, 0.3)
	m.box(Vector3(0.15, 0.85, 0.1), Vector3(0.5, 0.5, 0.5), PLANK, 0.9)
	return m.build()

## Ferris wheel frame: A-frame legs and hub. The rotor (rim, spokes, gondolas) is `wheel_rotor()`, turned by the map.
static func wheel_frame() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	var hub_y := 7.4
	for sz in [-0.9, 0.9]:
		for sx in [-1.0, 1.0]:
			_beam(m, Vector3(sx * 3.4, 0.0, sz), Vector3(0, hub_y, sz), 0.22, Color("#E8D9B0"))
	m.box(Vector3(0, 0.15, 0), Vector3(8.2, 0.3, 2.6), ParkProps.STONE_SHADE)
	m.cone(Vector3(0, hub_y - 0.6, 0), 0.0, 0.0, 0.0, 3, Color("#C0392B"))
	for sx in [-1.0, 1.0]:
		m.box(Vector3(sx * 4.2, 0.9, 0.0), Vector3(0.9, 1.8, 1.4), PLANK)   # ticket hut posts
	m.box(Vector3(-4.6, 1.0, 1.6), Vector3(1.6, 2.0, 1.4), CANVAS_RED)
	m.cone(Vector3(-4.6, 2.0, 1.6), 1.3, 0.0, 0.9, 4, CANVAS_CREAM, PI / 4.0)
	return m.build()

static func wheel_rotor() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	var r := 6.3
	var n := 16
	var cream := Color("#F1E5C8")
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		_beam(m, Vector3(cos(a0) * r, sin(a0) * r, 0.7), Vector3(cos(a1) * r, sin(a1) * r, 0.7), 0.13, cream)
		_beam(m, Vector3(cos(a0) * r, sin(a0) * r, -0.7), Vector3(cos(a1) * r, sin(a1) * r, -0.7), 0.13, cream)
	for i in 8:
		var a := TAU * i / 8.0
		_beam(m, Vector3(0, 0, 0.7), Vector3(cos(a) * r, sin(a) * r, 0.7), 0.08, Color("#D8C9A4"))
		_beam(m, Vector3(0, 0, -0.7), Vector3(cos(a) * r, sin(a) * r, -0.7), 0.08, Color("#D8C9A4"))
	var cols := [Color("#D9573F"), Color("#E8BF55"), Color("#5FAE5A"), Color("#6FB3D6"), Color("#B06BD8"), Color("#F29B4B")]
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var p := Vector3(cos(a) * r, sin(a) * r, 0.0)
		m.box(p + Vector3(0, -0.55, 0), Vector3(1.0, 0.8, 1.5), cols[i % cols.size()])
		m.box(p + Vector3(0, 0.0, 0), Vector3(0.08, 0.5, 0.08), Color("#7a6a5a"))
	m.blob(Vector3.ZERO, Vector3(0.7, 0.7, 1.0), Color("#C0392B"), 0.08, 70, 0)
	return m.build()

## Beam between two points (square section).
static func _beam(m: MeshB, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var up := Vector3.UP if absf(d.normalized().dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var s := d.normalized().cross(up).normalized() * r
	var t := d.normalized().cross(s).normalized() * r
	var c := (a + b) * 0.5
	var pa: Array[Vector3] = [a + s + t, a - s + t, a - s - t, a + s - t]
	var pb: Array[Vector3] = [b + s + t, b - s + t, b - s - t, b + s - t]
	for i in 4:
		m.quad_out(pa[i], pa[(i + 1) % 4], pb[(i + 1) % 4], pb[i], col, c)
	m.quad_out(pa[0], pa[1], pa[2], pa[3], col, c)
	m.quad_out(pb[0], pb[1], pb[2], pb[3], col, c)

## Long pier deck: w x h rect (span along the longer side), planks, rails, posts and lamps.
static func pier(w: float, h: float) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	var along_x := w >= h
	var span := maxf(w, h)
	var wid := minf(w, h)
	var planks := int(span / 0.8)
	var pl := span / planks
	for k in planks:
		var s := -span * 0.5 + (k + 0.5) * pl
		var col := PLANK if k % 2 == 0 else PLANK_DARK
		var size := Vector3(pl - 0.08, 0.16, wid - 0.4) if along_x else Vector3(wid - 0.4, 0.16, pl - 0.08)
		m.box(Vector3(s, 0.2, 0) if along_x else Vector3(0, 0.2, s), size, col)
	for side: float in [-1.0, 1.0]:
		var off := side * (wid * 0.5 - 0.1)
		var rs := Vector3(span, 0.2, 0.22) if along_x else Vector3(0.22, 0.2, span)
		m.box(Vector3(0, 0.1, off) if along_x else Vector3(off, 0.1, 0), rs, ParkProps.TRUNK_DARK)
		var posts := int(span / 5.0)
		for k in posts + 1:
			var s := -span * 0.5 + k * span / posts
			var pp := Vector3(s, 0.6, off) if along_x else Vector3(off, 0.6, s)
			m.box(pp, Vector3(0.24, 1.3, 0.24), ParkProps.TRUNK_DARK)
			if k % 2 == 0:
				var lp := pp + Vector3(0, 0.85, 0)
				m.box(lp, Vector3(0.3, 0.34, 0.3), ParkProps.LAMP_GLOW)
				m.cone(lp + Vector3(0, 0.17, 0), 0.28, 0.0, 0.25, 4, ParkProps.IRON, PI / 4.0)
	# End boards and a small head.
	for e in [-1.0, 1.0]:
		var ep := Vector3(e * span * 0.5, 0.2, 0) if along_x else Vector3(0, 0.2, e * span * 0.5)
		var es := Vector3(0.6, 0.18, wid + 0.6) if along_x else Vector3(wid + 0.6, 0.18, 0.6)
		m.box(ep, es, PLANK_DARK)
	return m.build()

## Standing stone, ~2.4 tall, slightly leaning, flat-topped slab with moss.
static func standing_stone() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.1
	m.box(Vector3(0, 1.2, 0), Vector3(0.9, 2.4, 0.55), RUIN_A, 0.15)
	m.box(Vector3(0.1, 2.5, 0), Vector3(0.7, 0.25, 0.45), RUIN_B, 0.15)
	m.blob(Vector3(0, 0.15, 0.25), Vector3(0.6, 0.3, 0.4), IVY.darkened(0.2), 0.2, 80, 0)
	return m.build()

static func stepping_stone() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.08
	m.cone(Vector3(0, 0.0, 0), 1.0, 0.85, 0.16, 7, RUIN_B, 0.3)
	return m.build()

## Hilltop ruin: round tower, broken crown, arched doorway on +Z, ivy, rubble. ~9 tall, radius 3.
static func tower_ruin() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.07
	var sides := 12
	var r0 := 3.2
	var r1 := 2.7
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var h := 8.0 + 1.6 * fposmod(sin(i * 5.7 + 1.0) * 43758.5, 1.0)
		if i in [0, 1, 11]:
			h = 3.4   # the breach on +X
		var col := RUIN_A if i % 2 == 0 else RUIN_B
		var b0 := Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := Vector3(cos(a1) * r1, h, sin(a1) * r1)
		m.quad_out(b0, b1, t1, t0, col, Vector3(0, h * 0.5, 0))
		var i0 := Vector3(cos(a0) * (r1 - 0.7), h, sin(a0) * (r1 - 0.7))
		var i1 := Vector3(cos(a1) * (r1 - 0.7), h, sin(a1) * (r1 - 0.7))
		m.quad_out(t0, t1, i1, i0, RUIN_DARK, Vector3(0, h - 1.0, 0))   # wall top
		var ib0 := Vector3(cos(a0) * (r1 - 0.7), 0, sin(a0) * (r1 - 0.7))
		var ib1 := Vector3(cos(a1) * (r1 - 0.7), 0, sin(a1) * (r1 - 0.7))
		m.quad_out(i0, i1, ib1, ib0, RUIN_DARK, Vector3(0, h * 0.5, 0))
		if i % 3 == 1 and h > 6.0:
			m.blob(Vector3(cos(a0) * (r0 - 0.2), h * 0.5, sin(a0) * (r0 - 0.2)), Vector3(0.7, 1.8, 0.7), IVY, 0.2, 90 + i, 0)
	m.box(Vector3(0, 0.15, 0), Vector3(6.0, 0.3, 6.0), RUIN_DARK, PI / 4.0)
	for k in 7:
		var a := k * 0.9
		m.blob(Vector3(cos(a) * 4.0, 0.3, sin(a) * 4.0), Vector3(0.6, 0.35, 0.55), RUIN_B, 0.25, 100 + k, 0)
	# A fallen column.
	m.box(Vector3(3.9, 0.35, -1.6), Vector3(2.4, 0.7, 0.7), RUIN_A, 0.5)
	return m.build()

## Reeds: a tuft of tall blades with brown seed heads (double-sided material).
static func reeds() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.08
	for k in 7:
		var a := k * 2.4
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var hgt := 1.1 + 0.18 * (k % 3)
		var base := d * (0.08 + 0.05 * k)
		var lean := d * 0.18
		m.tri_out(base - side * 0.05, base + side * 0.05, base + lean + Vector3(0, hgt, 0), ParkProps.LEAF_MID, base + side * 5.0)
		m.tri_out(base - side * 0.05, base + side * 0.05, base + lean + Vector3(0, hgt, 0), ParkProps.LEAF_MID, base - side * 5.0)
		if k % 2 == 0:
			m.cone(base + lean + Vector3(0, hgt - 0.3, 0), 0.06, 0.05, 0.3, 5, Color("#7a5230"))
	return m.build()

## Big flower bed (meadow): a mound of leaves with three colours of blooms, ~1.2 u radius.
static func flower_bed(col_a: Color, col_b: Color) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	m.blob(Vector3(0, 0.12, 0), Vector3(1.2, 0.18, 1.2), ParkProps.LEAF_MID, 0.1, 110, 0)
	for k in 9:
		var a := k * 2.39996
		var rr := 0.9 * sqrt((k + 0.5) / 9.0)
		var p := Vector3(cos(a) * rr, 0.3, sin(a) * rr)
		m.cone(p, 0.02, 0.02, 0.25, 4, ParkProps.LEAF)
		m.cone(p + Vector3(0, 0.25, 0), 0.15, 0.12, 0.05, 6, col_a if k % 2 == 0 else col_b)
	return m.build()

# --- graveyard ---------------------------------------------------------------------------------

## Bell tower: square stone shaft, open belfry with a bell, steep dark roof. ~12 tall, 4.2 wide.
static func bell_tower() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.07
	m.box(Vector3(0, 0.25, 0), Vector3(5.4, 0.5, 5.4), G_STONE_SHADE)
	m.box(Vector3(0, 3.6, 0), Vector3(4.2, 6.2, 4.2), G_STONE)
	for k in 3:
		m.box(Vector3(0, 1.8 + k * 2.2, 0), Vector3(4.5, 0.22, 4.5), G_STONE_MID)
	# narrow window slits
	for sy in [-1.0, 1.0]:
		m.box(Vector3(0, 4.2, sy * 2.12), Vector3(0.5, 1.4, 0.1), G_IRON)
		m.box(Vector3(sy * 2.12, 4.2, 0), Vector3(0.1, 1.4, 0.5), G_IRON)
	# belfry: four piers + bell
	m.box(Vector3(0, 6.85, 0), Vector3(4.6, 0.4, 4.6), G_STONE_MID)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			m.box(Vector3(sx * 1.85, 8.3, sz * 1.85), Vector3(0.7, 2.6, 0.7), G_STONE)
	m.cone(Vector3(0, 7.2, 0), 0.9, 0.35, 1.5, 8, GLOW.darkened(0.15))
	m.cone(Vector3(0, 9.6, 0), 3.4, 0.0, 3.6, 4, G_IRON, PI / 4.0)
	m.cone(Vector3(0, 9.55, 0), 3.55, 3.55, 0.12, 4, G_STONE_SHADE, PI / 4.0)
	return m.build()

static func bell_glow() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.0
	m.cone(Vector3(0, 7.2, 0), 0.95, 0.4, 1.55, 8, GLOW)
	return m.build()

## Obelisk, ~5 tall.
static func obelisk() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.08
	m.box(Vector3(0, 0.25, 0), Vector3(2.0, 0.5, 2.0), G_STONE_SHADE)
	m.cone(Vector3(0, 0.5, 0), 0.8, 0.45, 3.8, 4, G_STONE, PI / 4.0)
	m.cone(Vector3(0, 4.3, 0), 0.45, 0.0, 0.9, 4, G_STONE_MID, PI / 4.0)
	return m.build()

## Dead orchard tree: small gnarled trunk with a few bare branches (blocker radius ~0.9).
static func orchard_tree() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.08
	m.cone(Vector3.ZERO, 0.32, 0.18, 2.4, 6, G_BARK)
	var pts := [[Vector3(0, 1.8, 0), Vector3(0.9, 3.0, 0.2)], [Vector3(0, 2.0, 0), Vector3(-0.8, 3.2, -0.3)],
		[Vector3(0, 2.3, 0), Vector3(0.2, 3.6, -0.8)], [Vector3(0, 1.5, 0), Vector3(-0.5, 2.4, 0.9)]]
	for pr in pts:
		_beam(m, pr[0], pr[1], 0.07, G_BARK_DARK)
		_beam(m, pr[1], pr[1] + (pr[1] - pr[0]) * 0.45 + Vector3(0.2, 0.3, 0), 0.04, G_BARK_DARK)
	return m.build()

## Ossuary pit (radius 17): stepped stone rim, dark paved floor, radial cracks, skull posts. Flat (the sim has no height).
static func ossuary_pit() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	var n := 48
	var floor_r := 13.0
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var col := Color("#3d3a47") if i % 2 == 0 else Color("#46424f")
		m.tri_out(Vector3(0, 0.03, 0), d0 * floor_r + Vector3(0, 0.03, 0), d1 * floor_r + Vector3(0, 0.03, 0), col, Vector3(0, -1, 0))
		# stepped rim: three rings
		for s in 3:
			var r0 := floor_r + s * 1.3
			var r1 := r0 + 1.3
			var y := 0.03 + (s + 1) * 0.05
			var cc := Color("#5a5668").lerp(Color("#7c74a0"), s / 2.0)
			if i % 2 == 1:
				cc = cc.darkened(0.06)
			m.quad_out(d0 * r0 + Vector3(0, y, 0), d1 * r0 + Vector3(0, y, 0), d1 * r1 + Vector3(0, y, 0), d0 * r1 + Vector3(0, y, 0), cc, Vector3(0, -1, 0))
	# jagged outer wall stones
	for i in 24:
		var a := TAU * (i + 0.5) / 24.0
		var p := Vector3(cos(a), 0, sin(a)) * 17.6
		m.box(p + Vector3(0, 0.45, 0), Vector3(1.4, 0.9, 0.8), G_STONE_MID if i % 2 == 0 else G_STONE_SHADE, -a)
	for i in 8:
		var a := TAU * i / 8.0 + 0.2
		var p := Vector3(cos(a), 0, sin(a)) * 15.4
		m.box(p + Vector3(0, 0.9, 0), Vector3(0.5, 1.8, 0.5), G_STONE, -a)
		m.blob(p + Vector3(0, 2.0, 0), Vector3(0.45, 0.4, 0.42), BONE, 0.12, 120 + i, 0)
	return m.build()

## Pile of bones and a skull, ~1.4 wide, flat enough to lie under the boss.
static func bone_pile() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	for k in 6:
		var a := k * 1.1
		var d := Vector3(cos(a), 0, sin(a))
		_beam(m, d * 0.1 + Vector3(0, 0.1, 0), d * 0.8 + Vector3(0, 0.2 + 0.04 * k, 0.1), 0.045, BONE if k % 2 == 0 else BONE_SHADE)
	m.blob(Vector3(0.1, 0.22, -0.1), Vector3(0.28, 0.24, 0.26), BONE, 0.1, 130, 0)
	return m.build()

## Short stone post with a lantern-less cap, for causeway edges (decor, no collision).
static func causeway_post() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.07
	m.box(Vector3(0, 0.55, 0), Vector3(0.55, 1.1, 0.55), G_STONE)
	m.box(Vector3(0, 1.15, 0), Vector3(0.75, 0.16, 0.75), G_STONE_MID)
	return m.build()

## Island rim stone (bog islands).
static func island_stone() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.09
	m.blob(Vector3(0, 0.3, 0), Vector3(0.75, 0.5, 0.6), G_STONE_MID, 0.2, 140, 0)
	return m.build()

## Boss beacon pillar: a tall, thin, additive column. Unit radius 1, height 1 (the node scales it).
static func beacon_column() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.0
	var n := 16
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		m.quad_out(d0, d1, d1 * 0.6 + Vector3(0, 1, 0), d0 * 0.6 + Vector3(0, 1, 0), Color.WHITE, Vector3(0, 0.5, 0))
	return m.build()
