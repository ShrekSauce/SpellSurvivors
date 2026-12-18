class_name GraveyardBigProps
extends RefCounted
## Procedural low-poly props for the big graveyard (hidden map graveyard_big, 2026-12-17), same builder and palette as
## GraveyardProps (ParkProps.MeshB, faceted flat colours, vertex colours are sRGB hexes). Origin = ground contact, +Z is
## the "front" (doors). Segment props (cliff, rail, hedge, fence) are 1 u (or `len`) long along local X and centred;
## the map scales them along X per instance. Emissive parts are separate `*_glow` meshes (unshaded-looking warm amber),
## so everything still reads without any glow post effect (low preset).

const MeshB := ParkProps.MeshB


const STONE := GraveyardProps.STONE_LIT
const STONE_MID := GraveyardProps.STONE_MID
const STONE_DARK := GraveyardProps.STONE_SHADE
const IRON := GraveyardProps.IRON
const MOSS := GraveyardProps.MOSS
const BARK := GraveyardProps.BARK
const BARK_DARK := GraveyardProps.BARK_DARK
const GLOW := GraveyardProps.GLOW
const DIRT := GraveyardProps.DIRT
const WOOD := Color("#7a5a56")          # weathered plum-brown planks (kept off pure brown so purple enemies still pop)
const WOOD_DARK := Color("#54413f")
const WOOD_LIGHT := Color("#9a7a70")
const SLATE := Color("#3a3552")
const SLATE_LIGHT := Color("#4d4768")
const BONE := Color("#E8E2D0")
const BONE_SHADE := Color("#B8B09A")
const ROSE := Color("#C2476F")
const ROSE_LIGHT := Color("#E48AA8")
const HEDGE := Color("#2c4b4e")
const HEDGE_LIGHT := Color("#3d5e4f")
const REED := Color("#6f8a52")
const REED_DARK := Color("#4a6240")
const MUDCOL := Color("#3f3234")
const MOSS_DARK := Color("#3f6a5e")
const FRUIT := Color("#6b2f45")

static func _bx(m: MeshB, c: Vector3, size: Vector3, col: Color, yaw := 0.0) -> void:
	GraveyardProps._bx(m, c, size, Basis(Vector3.UP, yaw), col)

static func _h(i: float) -> float:
	return GraveyardProps._hash(i)

# --- Bell Tower Hill --------------------------------------------------------------------------------------------

## Bell tower, ~14.5 tall, 5.6 square at the foot: stepped plinth, buttressed shaft with slits and a door (+Z), an
## open belfry (four pointed arches, bell inside) under a steep slate roof with a spire. Blocker radius ~3.
static func bell_tower() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	_bx(m, Vector3(0, 0.2, 0), Vector3(6.2, 0.4, 6.2), STONE_DARK)
	_bx(m, Vector3(0, 0.55, 0), Vector3(5.7, 0.3, 5.7), STONE_MID)
	# shaft (slightly tapering: two stacked blocks) with course lines
	_bx(m, Vector3(0, 3.1, 0), Vector3(4.6, 5.2, 4.6), STONE)
	_bx(m, Vector3(0, 6.6, 0), Vector3(4.2, 2.0, 4.2), STONE)
	for k in 4:
		_bx(m, Vector3(0, 1.4 + k * 1.55, 0), Vector3(4.75, 0.18, 4.75), STONE_MID)
	# corner buttresses (stepped)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bx(m, Vector3(sx * 2.45, 1.0, sz * 2.45), Vector3(1.0, 1.9, 1.0), STONE_MID)
			_bx(m, Vector3(sx * 2.4, 2.45, sz * 2.4), Vector3(0.75, 1.0, 0.75), STONE_MID)
	# arched door + steps on +Z
	var door := GraveyardProps._arch_profile(1.5, 1.1, 5, 0.0)
	GraveyardProps._prism(m, door, 2.28, 2.42, IRON, Transform3D(Basis.IDENTITY, Vector3(0, 0.55, 0)))
	_bx(m, Vector3(0, 0.15, 3.15), Vector3(2.6, 0.3, 0.9), STONE_MID)
	_bx(m, Vector3(0, 0.38, 2.85), Vector3(2.2, 0.16, 0.5), STONE)
	# slits on every face
	for sy in [-1.0, 1.0]:
		_bx(m, Vector3(0, 4.4, sy * 2.32), Vector3(0.4, 1.4, 0.12), IRON)
		_bx(m, Vector3(sy * 2.32, 4.4, 0), Vector3(0.12, 1.4, 0.4), IRON)
	# belfry floor + four corner piers + arched lintels
	_bx(m, Vector3(0, 7.75, 0), Vector3(5.0, 0.4, 5.0), STONE_MID)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_bx(m, Vector3(sx * 2.0, 9.15, sz * 2.0), Vector3(0.95, 2.4, 0.95), STONE)
	var arch := GraveyardProps._arch_profile(2.6, 0.5, 5, 0.0)
	for yaw in [0.0, PI * 0.5]:
		for s in [-1.0, 1.0]:
			var xf := Transform3D(Basis(Vector3.UP, yaw), Basis(Vector3.UP, yaw) * Vector3(0, 8.0, 2.0 * s))
			GraveyardProps._prism(m, PackedVector2Array([Vector2(-1.3, 0.0), Vector2(1.3, 0.0), Vector2(1.3, 1.7), Vector2(-1.3, 1.7)]), -0.2, 0.2, STONE_DARK, xf)
	# the bell (its glow ring is in bell_glow)
	_bx(m, Vector3(0, 10.2, 0), Vector3(0.18, 0.8, 0.18), IRON)
	m.cone(Vector3(0, 8.4, 0), 0.95, 0.38, 1.45, 8, Color("#7a6a3f"))
	m.cone(Vector3(0, 8.4, 0), 1.05, 0.95, 0.2, 8, Color("#9a8650"))
	# cornice + steep slate roof + spire
	_bx(m, Vector3(0, 10.55, 0), Vector3(5.4, 0.3, 5.4), STONE_DARK)
	m.cone(Vector3(0, 10.7, 0), 3.7, 0.0, 3.6, 4, SLATE, PI / 4.0)
	m.cone(Vector3(0, 10.7, 0), 3.72, 3.72, 0.12, 4, STONE_DARK, PI / 4.0)
	m.cone(Vector3(0, 14.2, 0), 0.12, 0.05, 1.3, 4, IRON, PI / 4.0)
	_bx(m, Vector3(0, 15.0, 0), Vector3(0.7, 0.1, 0.1), IRON)
	return m.build()

static func bell_glow() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.0
	# warm lantern lit in each belfry opening (read as small amber squares) + the door lamp
	for yaw in [0.0, PI * 0.5, PI, PI * 1.5]:
		var b := Basis(Vector3.UP, yaw)
		GraveyardProps._bx(m, b * Vector3(0, 8.9, 2.05), Vector3(0.4, 0.5, 0.12), b, GLOW)
	GraveyardProps._bx(m, Vector3(1.9, 1.7, 2.45), Vector3(0.3, 0.45, 0.3), Basis.IDENTITY, GLOW)
	GraveyardProps._bx(m, Vector3(-1.9, 1.7, 2.45), Vector3(0.3, 0.45, 0.3), Basis.IDENTITY, GLOW)
	return m.build()

## Dead orchard tree, ~4.6 tall: a crooked split trunk with bare drooping branches and a few withered plum fruits.
## Blocker radius ~0.9. `v` varies the silhouette.
static func orchard_tree(v := 0) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.07
	var s := float(v) * 3.7
	m.cone(Vector3.ZERO, 0.85, 0.5, 0.3, 7, BARK_DARK)
	var lean := Vector3(0.25 + 0.15 * _h(s + 1.0), 0, -0.2 * _h(s + 2.0))
	var p0 := Vector3(0, 0.25, 0)
	var p1 := p0 + Vector3(0, 1.3, 0) + lean
	var p2 := p1 + Vector3(0, 1.1, 0) - lean * 1.7
	GraveyardProps._limb(m, p0, p1, 0.42, 0.3, 6, BARK)
	GraveyardProps._limb(m, p1, p2, 0.3, 0.2, 6, BARK_DARK)
	# two main forks and drooping twigs
	var f1 := p2 + Vector3(1.05, 1.1, 0.2)
	var f2 := p2 + Vector3(-0.95, 0.9, -0.35)
	GraveyardProps._limb(m, p2, f1, 0.19, 0.08, 5, BARK)
	GraveyardProps._limb(m, p2, f2, 0.17, 0.07, 5, BARK_DARK)
	GraveyardProps._limb(m, p1, p1 + Vector3(-0.9, 0.55, 0.5), 0.15, 0.06, 5, BARK)
	GraveyardProps._limb(m, p1 - Vector3(0, 0.1, 0), p1 + Vector3(1.1, 0.25, -0.5), 0.14, 0.05, 5, BARK_DARK)
	GraveyardProps._limb(m, f1, f1 + Vector3(0.55, -0.35, 0.3), 0.07, 0.02, 4, BARK_DARK)
	GraveyardProps._limb(m, f1, f1 + Vector3(0.2, 0.6, -0.1), 0.07, 0.02, 4, BARK)
	GraveyardProps._limb(m, f2, f2 + Vector3(-0.5, -0.4, 0.1), 0.06, 0.02, 4, BARK_DARK)
	GraveyardProps._limb(m, f2, f2 + Vector3(-0.1, 0.55, 0.25), 0.06, 0.02, 4, BARK)
	for i in 3:
		var a := s + i * 2.1
		m.blob(f1 + Vector3(0.1 * cos(a), -0.35 - 0.1 * i, 0.1 * sin(a)) + Vector3(0.3, 0.0, 0.1) * i, Vector3(0.13, 0.13, 0.13), FRUIT, 0.15, v * 5 + i, 0)
	return m.build()

## Hilltop path-side marker: a low stone cairn with a leaning slab (decor, ~1 tall).
static func cairn() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.08
	m.blob(Vector3(0, 0.3, 0), Vector3(0.7, 0.35, 0.65), STONE_MID, 0.2, 201, 0)
	m.blob(Vector3(0.1, 0.65, -0.05), Vector3(0.5, 0.3, 0.45), STONE, 0.2, 202, 0)
	m.blob(Vector3(-0.05, 0.95, 0.0), Vector3(0.32, 0.22, 0.3), STONE_MID, 0.2, 203, 0)
	return m.build()

# --- Fogmoor: islands, causeways, reeds ---------------------------------------------------------------------------

## Crypt island: a faceted mossy top (rx x ry, raised `top` above the bog bed) with a stone skirt down to the mud and a
## ring of fitted rim stones. Built in world-less local coordinates around its centre.
static func island(rx: float, ry: float, top: float, seed_i: int) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.03
	var n := 40
	var ring := []
	for i in n:
		var a := TAU * i / n
		ring.append(Vector2(cos(a) * rx, sin(a) * ry))
	var up := Vector3(0, 1, 0)
	# top: centre fan in three rings so the vertex colours vary like the ground shader's faceted patches
	var rings := 3
	for r in rings:
		var k0 := float(r) / rings
		var k1 := float(r + 1) / rings
		for i in n:
			var a: Vector2 = ring[i]
			var b: Vector2 = ring[(i + 1) % n]
			var mid := (a + b) * 0.5 * (k0 + k1) * 0.5
			var nz := 0.5 + 0.5 * sin(mid.x * 0.43 + seed_i * 1.7) * cos(mid.y * 0.37 + seed_i)
			var col := MOSS_DARK.lerp(GraveyardProps.GRASS_LIGHT, nz * 0.8 + 0.2 * _h(i * 0.37 + r * 5.0 + seed_i))
			var y0 := top
			var y1 := top
			if r == 0:
				m.tri_out(Vector3(0, top, 0), Vector3(b.x * k1, y1, b.y * k1), Vector3(a.x * k1, y1, a.y * k1), col, Vector3(0, -1, 0))
			else:
				m.quad_out(Vector3(a.x * k0, y0, a.y * k0), Vector3(b.x * k0, y0, b.y * k0), Vector3(b.x * k1, y1, b.y * k1), Vector3(a.x * k1, y1, a.y * k1), col, Vector3(0, -1, 0))
	# skirt (earth + stone) to below the bog bed, flared outward
	for i in n:
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % n]
		var col := STONE_DARK.lerp(MUDCOL, 0.35 + 0.3 * _h(i * 1.7 + seed_i))
		m.quad_out(Vector3(a.x, top, a.y), Vector3(b.x, top, b.y), Vector3(b.x * 1.05, -0.06, b.y * 1.05), Vector3(a.x * 1.05, -0.06, a.y * 1.05), col, Vector3(0, top * 0.5, 0))
	# fitted rim stones on the lip
	for i in range(0, n, 2):
		var a: Vector2 = ring[i]
		var out := a.normalized() * 0.2
		m.blob(Vector3(a.x * 1.02 + out.x, top + 0.02, a.y * 1.02 + out.y), Vector3(0.62, 0.34, 0.5), STONE_MID if i % 4 == 0 else STONE, 0.22, seed_i * 31 + i, 0)
	return m.build()

## Raised causeway: kerb walls + capped kerb rails along both sides of a centre line, with per-point surface height
## `ys`. The cobble surface itself is a ribbon drawn by the map (flagstone shader). Returns the kerb / wall mesh.
static func causeway_kerb(line: PackedVector2Array, ys: PackedFloat32Array, half_w: float) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	var n := line.size()
	for i in n - 1:
		var t0 := (line[mini(i + 1, n - 1)] - line[maxi(i - 1, 0)]).normalized()
		var t1 := (line[mini(i + 2, n - 1)] - line[i]).normalized()
		var n0 := Vector2(-t0.y, t0.x)
		var n1 := Vector2(-t1.y, t1.x)
		var y0 := ys[i]
		var y1 := ys[i + 1]
		if maxf(y0, y1) < 0.05:
			continue
		var col := STONE_MID if (i / 2) % 2 == 0 else STONE
		for side in [-1.0, 1.0]:
			var a: Vector2 = line[i] + n0 * half_w * side
			var b: Vector2 = line[i + 1] + n1 * half_w * side
			var ao: Vector2 = line[i] + n0 * (half_w + 0.45) * side
			var bo: Vector2 = line[i + 1] + n1 * (half_w + 0.45) * side
			var ya := y0 + 0.2
			var yb := y1 + 0.2
			var ref := Vector3((a.x + b.x) * 0.5, -1.0, (a.y + b.y) * 0.5)
			# cap, outer wall down to the bog bed, inner lip
			m.quad_out(Vector3(a.x, ya, a.y), Vector3(ao.x, ya, ao.y), Vector3(bo.x, yb, bo.y), Vector3(b.x, yb, b.y), col, ref)
			m.quad_out(Vector3(ao.x, ya, ao.y), Vector3(ao.x, -0.05, ao.y), Vector3(bo.x, -0.05, bo.y), Vector3(bo.x, yb, bo.y), STONE_DARK.lerp(MUDCOL, 0.3), Vector3((ao.x + bo.x) * 0.5 + (ao.x - a.x), 0.0, (ao.y + bo.y) * 0.5 + (ao.y - a.y)))
			m.quad_out(Vector3(a.x, y0, a.y), Vector3(a.x, ya, a.y), Vector3(b.x, yb, b.y), Vector3(b.x, y1, b.y), STONE_DARK, Vector3((a.x + b.x) * 0.5 - (ao.x - a.x), 0.0, (a.y + b.y) * 0.5 - (ao.y - a.y)))
	return m.build()

## Short stone post (kerb bollard) with a cap, ~1.1 tall (decor, no collision).
static func bollard() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.07
	_bx(m, Vector3(0, 0.45, 0), Vector3(0.5, 0.9, 0.5), STONE)
	_bx(m, Vector3(0, 0.95, 0), Vector3(0.7, 0.14, 0.7), STONE_MID)
	m.cone(Vector3(0, 1.0, 0), 0.34, 0.0, 0.3, 4, STONE, PI / 4.0)
	return m.build()

## Bog reed clump: crossed thin blades fanning out, ~1.5 tall (double-sided material).
static func reeds() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.1
	for k in 9:
		var a := k * 2.4 + 0.3
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var hgt := 0.9 + 0.7 * _h(k * 2.3)
		var base := d * (0.08 + 0.18 * _h(k * 1.1))
		var lean := d * (0.12 + 0.22 * _h(k * 3.7))
		var col := REED if k % 2 == 0 else REED_DARK
		m.tri_out(base - side * 0.05, base + side * 0.05, base + lean + Vector3(0, hgt, 0), col, base + Vector3(0, 0.3, 0) + side * 5.0)
		m.tri_out(base - side * 0.05, base + side * 0.05, base + lean + Vector3(0, hgt, 0), col, base + Vector3(0, 0.3, 0) - side * 5.0)
	# a cattail
	m.cone(Vector3(0.15, 1.0, 0.1), 0.06, 0.05, 0.35, 5, Color("#5a4038"))
	return m.build()

## Sunken stump / bog log pair, ~0.7 tall (decor).
static func bog_stump() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.07
	m.cone(Vector3.ZERO, 0.55, 0.38, 0.7, 7, BARK_DARK)
	m.cone(Vector3(0, 0.68, 0), 0.38, 0.3, 0.05, 7, WOOD_LIGHT)
	GraveyardProps._limb(m, Vector3(0.4, 0.12, 0.2), Vector3(1.9, 0.2, 0.7), 0.2, 0.15, 6, BARK)
	m.blob(Vector3(-0.35, 0.2, 0.45), Vector3(0.3, 0.2, 0.28), MOSS, 0.2, 211, 0)
	return m.build()

# --- Overlook ---------------------------------------------------------------------------------------------------

## Cliff segment: 1 u long (X), ~2.4 deep (Z), layered strata wall with jagged top, ~3.4 tall. Scaled along X.
static func cliff_seg() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.1
	var cols := [STONE_MID, STONE_DARK, STONE]
	for k in 5:
		var x := -0.4 + k * 0.2
		var h := 2.7 + 1.1 * _h(k * 7.3 + 1.0)
		var d := 2.3 - 0.45 * (k % 2)
		_bx(m, Vector3(x, h * 0.5, 0.0), Vector3(0.23, h, d), cols[k % 3], 0.08 * (k - 2))
	for k in 3:   # strata ledges
		_bx(m, Vector3(0, 0.9 + k * 1.0, 0.55 - 0.1 * k), Vector3(1.02, 0.12, 2.0), STONE_DARK.lightened(0.06))
	m.blob(Vector3(0.0, 0.35, 1.05), Vector3(0.5, 0.45, 0.5), STONE_DARK, 0.2, 221, 0)
	m.blob(Vector3(0.28, 3.0, -0.3), Vector3(0.3, 0.28, 0.5), MOSS_DARK, 0.2, 222, 0)
	return m.build()

## Overlook railing, 2 u long (X): two posts, two rails and a diagonal brace, ~1.2 tall (decor).
static func rail_seg() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.04
	for sx in [-0.95, 0.95]:
		_bx(m, Vector3(sx, 0.55, 0), Vector3(0.14, 1.1, 0.14), IRON)
		m.cone(Vector3(sx, 1.08, 0), 0.1, 0.0, 0.18, 4, IRON, PI / 4.0)
	for y in [0.5, 0.95]:
		_bx(m, Vector3(0, y, 0), Vector3(2.0, 0.07, 0.07), IRON)
	for i in 3:
		_bx(m, Vector3(-0.5 + i * 0.5, 0.45, 0), Vector3(0.05, 0.9, 0.05), IRON.lightened(0.05))
	return m.build()

## Overlook obelisk, ~7 tall on a stepped plinth with a carved band (blocker radius ~1.1).
static func obelisk() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.07
	_bx(m, Vector3(0, 0.2, 0), Vector3(3.0, 0.4, 3.0), STONE_DARK)
	_bx(m, Vector3(0, 0.55, 0), Vector3(2.3, 0.3, 2.3), STONE_MID)
	m.cone(Vector3(0, 0.7, 0), 0.95, 0.5, 5.2, 4, STONE, PI / 4.0)
	m.cone(Vector3(0, 5.9, 0), 0.5, 0.0, 0.9, 4, STONE_MID, PI / 4.0)
	for k in 3:
		m.cone(Vector3(0, 2.0 + k * 0.9, 0), 0.74 - k * 0.08, 0.7 - k * 0.08, 0.1, 4, STONE_DARK, PI / 4.0)
	return m.build()

static func obelisk_glow() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.0
	for yaw in [0.0, PI * 0.5, PI, PI * 1.5]:
		var b := Basis(Vector3.UP, yaw)
		GraveyardProps._bx(m, b * Vector3(0, 3.35, 0.62), Vector3(0.16, 0.7, 0.06), b, GLOW)
	return m.build()

## Flagstone overlook deck, w x d (local X, Z), a few cm raised with a darker border (decor, flat).
static func overlook_deck(w: float, d: float) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.1
	var nx := maxi(2, roundi(w / 2.0))
	var nz := maxi(2, roundi(d / 2.0))
	for i in nx:
		for j in nz:
			var cx := -w * 0.5 + (i + 0.5) * w / nx
			var cz := -d * 0.5 + (j + 0.5) * d / nz
			var col := STONE_MID.lerp(STONE, _h(i * 3.0 + j * 7.0) * 0.5).darkened(0.1)
			_bx(m, Vector3(cx, 0.05, cz), Vector3(w / nx * 0.94, 0.1, d / nz * 0.94), col, 0.04 * (_h(i + j * 5.0) - 0.5))
	_bx(m, Vector3(0, 0.06, -d * 0.5), Vector3(w + 0.4, 0.14, 0.4), STONE_DARK)
	_bx(m, Vector3(0, 0.06, d * 0.5), Vector3(w + 0.4, 0.14, 0.4), STONE_DARK)
	_bx(m, Vector3(-w * 0.5, 0.06, 0), Vector3(0.4, 0.14, d), STONE_DARK)
	_bx(m, Vector3(w * 0.5, 0.06, 0), Vector3(0.4, 0.14, d), STONE_DARK)
	return m.build()

# --- Gravedigger's Yard -----------------------------------------------------------------------------------------

## Wooden yard fence panel, 2 u long (X), ~1.3 tall: leaning stakes between sagging rails (decor + thin collision box).
static func yard_fence() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	for sx in [-1.0, 0.0, 1.0]:
		_bx(m, Vector3(sx, 0.62, 0), Vector3(0.14, 1.25, 0.14), WOOD_DARK)
	for y in [0.45, 0.95]:
		_bx(m, Vector3(0, y, 0.09), Vector3(2.0, 0.08, 0.06), WOOD)
	for i in 7:
		var x := -0.88 + i * 0.29
		var hgt := 0.95 + 0.2 * _h(i * 4.1)
		var lean := (_h(i * 2.9) - 0.5) * 0.18
		_bx(m, Vector3(x, hgt * 0.5, -0.03), Vector3(0.12, hgt, 0.05), WOOD_LIGHT if i % 3 == 0 else WOOD, lean)
		m.cone(Vector3(x, hgt, -0.03), 0.07, 0.0, 0.16, 4, WOOD, PI / 4.0)
	return m.build()

## Yard gate post: a thicker post with a stone footing and a hanging lantern hook (~2.2 tall, decor).
static func yard_post() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	_bx(m, Vector3(0, 0.15, 0), Vector3(0.7, 0.3, 0.7), STONE_DARK)
	_bx(m, Vector3(0, 1.2, 0), Vector3(0.3, 2.1, 0.3), WOOD_DARK)
	_bx(m, Vector3(0.4, 2.05, 0), Vector3(0.9, 0.1, 0.1), WOOD_DARK)
	return m.build()

## Gravedigger's shed, ~4.4 x 3.2 footprint, front (door) on +Z, ~3.3 tall: plank walls, pitched shingle roof, lean-to
## with crossed shovels. Blocker: box 3.8 x 2.8.
static func shed() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	_bx(m, Vector3(0, 0.12, 0), Vector3(4.4, 0.24, 3.3), STONE_DARK)
	# planks: vertical boards on the walls
	var w := 4.0
	var d := 2.9
	for i in 13:
		var x := -w * 0.5 + (i + 0.5) * w / 13.0
		var col := WOOD if i % 2 == 0 else WOOD_DARK.lerp(WOOD, 0.5)
		_bx(m, Vector3(x, 1.4, -d * 0.5), Vector3(w / 13.0 * 0.96, 2.3, 0.14), col)
		if abs(x) > 0.75:
			_bx(m, Vector3(x, 1.35, d * 0.5), Vector3(w / 13.0 * 0.96, 2.2, 0.14), col)
	for k in 8:
		var z := -d * 0.5 + (k + 0.5) * d / 8.0
		for sx in [-1.0, 1.0]:
			_bx(m, Vector3(sx * w * 0.5, 1.35, z), Vector3(0.14, 2.2, d / 8.0 * 0.96), WOOD if k % 2 == 0 else WOOD_DARK.lerp(WOOD, 0.5))
	# door (+Z), ajar, and lintel
	_bx(m, Vector3(0, 1.0, d * 0.5 + 0.02), Vector3(1.4, 1.9, 0.1), IRON)
	_bx(m, Vector3(0.62, 1.0, d * 0.5 + 0.4), Vector3(0.1, 1.8, 0.75), WOOD_DARK, 0.5)
	_bx(m, Vector3(0, 2.05, d * 0.5 + 0.06), Vector3(1.7, 0.18, 0.2), WOOD_DARK)
	# pitched roof (two slopes, slight overhang) and ridge
	var ref := Vector3(0, 2.4, 0)
	for s in [-1.0, 1.0]:
		var a := Vector3(-2.4, 2.45, s * 1.75)
		var b := Vector3(2.4, 2.45, s * 1.75)
		var c := Vector3(2.4, 3.35, 0.0)
		var e := Vector3(-2.4, 3.35, 0.0)
		m.quad_out(a, b, c, e, SLATE_LIGHT if s > 0 else SLATE, Vector3(0, 0, 0))
		m.quad_out(a, e, c, b, SLATE.darkened(0.2), Vector3(0, 9, 0))
	for sx in [-1.0, 1.0]:
		m.tri_out(Vector3(sx * 2.0, 2.45, -1.5), Vector3(sx * 2.0, 2.45, 1.5), Vector3(sx * 2.0, 3.25, 0), WOOD_DARK, Vector3(0, 2, 0) + Vector3(sx * 3, 0, 0))
	_bx(m, Vector3(0, 3.38, 0), Vector3(4.9, 0.12, 0.2), WOOD_DARK)
	# lean-to rack on the left wall with two shovels and a pick
	_bx(m, Vector3(-2.35, 1.2, 0.2), Vector3(0.12, 0.12, 1.6), WOOD_DARK)
	for k in 2:
		var z := -0.3 + k * 0.6
		GraveyardProps._limb(m, Vector3(-2.5, 0.1, z), Vector3(-2.3, 2.0, z + 0.1), 0.04, 0.04, 4, WOOD_LIGHT)
		_bx(m, Vector3(-2.52, 0.28, z), Vector3(0.28, 0.4, 0.04), IRON.lightened(0.15))
	return m.build()

static func shed_glow() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.0
	# lit window on the front, plus a hanging lantern beside the door
	GraveyardProps._bx(m, Vector3(1.3, 1.55, 1.5), Vector3(0.55, 0.5, 0.06), Basis.IDENTITY, GLOW)
	GraveyardProps._bx(m, Vector3(-1.2, 2.0, 1.72), Vector3(0.28, 0.4, 0.28), Basis.IDENTITY, GLOW)
	return m.build()

## Handcart, ~2.6 long (X) x 1.5 wide: plank bed with a dirt load, two spoked wheels, handles; shovel stuck in the load.
static func cart() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	_bx(m, Vector3(0, 0.62, 0), Vector3(1.8, 0.1, 1.2), WOOD)
	for sz in [-0.6, 0.6]:
		_bx(m, Vector3(0, 0.84, sz), Vector3(1.8, 0.36, 0.08), WOOD_DARK)
	for sx in [-0.9, 0.9]:
		_bx(m, Vector3(sx, 0.84, 0), Vector3(0.08, 0.36, 1.2), WOOD_DARK)
	m.blob(Vector3(0, 0.95, 0), Vector3(0.85, 0.32, 0.5), DIRT.lightened(0.05), 0.2, 231, 0)
	for sz in [-0.75, 0.75]:   # wheels (octagonal discs on the Z axis) with spokes
		var c := Vector3(-0.2, 0.42, sz)
		for i in 8:
			var a0 := TAU * i / 8.0
			var a1 := TAU * (i + 1) / 8.0
			var p0 := c + Vector3(cos(a0), sin(a0), 0) * 0.42
			var p1 := c + Vector3(cos(a1), sin(a1), 0) * 0.42
			var q0 := c + Vector3(cos(a0), sin(a0), 0) * 0.32
			var q1 := c + Vector3(cos(a1), sin(a1), 0) * 0.32
			m.quad_out(p0 - Vector3(0, 0, 0.05), p1 - Vector3(0, 0, 0.05), p1 + Vector3(0, 0, 0.05), p0 + Vector3(0, 0, 0.05), WOOD_DARK, c + Vector3(0, 0, 5.0 * signf(sz)) * 0.0 + Vector3(0, 0, 0))
			m.quad_out(q0 - Vector3(0, 0, 0.05), q1 - Vector3(0, 0, 0.05), q1 + Vector3(0, 0, 0.05), q0 + Vector3(0, 0, 0.05), WOOD, c)
		for i in 4:
			var a := PI * i / 4.0
			GraveyardProps._limb(m, c - Vector3(cos(a), sin(a), 0) * 0.34, c + Vector3(cos(a), sin(a), 0) * 0.34, 0.035, 0.035, 4, WOOD_LIGHT)
	for sz in [-0.45, 0.45]:   # handles
		GraveyardProps._limb(m, Vector3(0.9, 0.7, sz), Vector3(1.7, 0.95, sz * 0.8), 0.05, 0.04, 4, WOOD_LIGHT)
	GraveyardProps._limb(m, Vector3(-0.3, 0.8, 0.1), Vector3(-0.1, 1.9, -0.15), 0.04, 0.04, 4, WOOD_LIGHT)
	_bx(m, Vector3(-0.08, 1.95, -0.16), Vector3(0.3, 0.1, 0.36), IRON.lightened(0.15), 0.4)
	return m.build()

## Coffin standing on its end against a wall / a coffin lid on the ground (decor), ~2 tall.
static func coffin_upright() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	var prof := PackedVector2Array([Vector2(-0.3, 0.0), Vector2(0.3, 0.0), Vector2(0.45, 1.0), Vector2(0.2, 1.95), Vector2(-0.2, 1.95), Vector2(-0.45, 1.0)])
	GraveyardProps._prism(m, prof, -0.18, 0.18, WOOD_DARK, Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(0, 0, 0)))
	_bx(m, Vector3(0, 1.1, 0.2), Vector3(0.12, 0.7, 0.05), STONE_DARK.lightened(0.2))
	_bx(m, Vector3(0, 1.28, 0.2), Vector3(0.5, 0.1, 0.05), STONE_DARK.lightened(0.2))
	return m.build()

## Heap of fresh dirt with a shovel stuck in it, ~1.1 tall (decor).
static func dirt_mound() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.09
	m.blob(Vector3(0, 0.3, 0), Vector3(1.1, 0.5, 0.9), DIRT.lightened(0.06), 0.2, 241, 1)
	m.blob(Vector3(0.7, 0.2, 0.3), Vector3(0.6, 0.3, 0.55), DIRT, 0.2, 242, 0)
	GraveyardProps._limb(m, Vector3(-0.2, 0.5, 0.2), Vector3(-0.05, 1.55, 0.05), 0.04, 0.04, 4, WOOD_LIGHT)
	_bx(m, Vector3(-0.22, 0.52, 0.22), Vector3(0.3, 0.38, 0.04), IRON.lightened(0.15), 0.3)
	return m.build()

# --- Rose Garden ------------------------------------------------------------------------------------------------

## Rose hedge segment: 1 u long (X), 2.3 wide, ~1.8 tall, chamfered crown, rose blooms on top and flanks. Scaled along X.
static func rose_hedge() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.1
	var hw := 1.1
	var prof := [Vector2(-hw, 0.0), Vector2(-hw, 1.1), Vector2(-hw * 0.7, 1.8), Vector2(hw * 0.7, 1.8), Vector2(hw, 1.1), Vector2(hw, 0.0)]
	var ref := Vector3(0, 0.9, 0)
	for i in prof.size() - 1:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		m.quad_out(Vector3(-0.5, a.y, a.x), Vector3(0.5, a.y, a.x), Vector3(0.5, b.y, b.x), Vector3(-0.5, b.y, b.x), HEDGE if i != 2 else HEDGE_LIGHT, ref)
	for e in [-0.5, 0.5]:
		for i in range(1, prof.size() - 1):
			var a: Vector2 = prof[0]
			var b: Vector2 = prof[i]
			var c: Vector2 = prof[i + 1]
			m.tri_out(Vector3(e, a.y, a.x), Vector3(e, b.y, b.x), Vector3(e, c.y, c.x), HEDGE, ref)
	var spots := [Vector3(-0.38, 1.82, 0.25), Vector3(0.0, 1.86, -0.35), Vector3(0.36, 1.8, 0.4), Vector3(-0.15, 1.3, 1.12), Vector3(0.3, 1.2, -1.12), Vector3(-0.42, 1.1, -1.1), Vector3(0.42, 1.25, 1.1)]
	for i in spots.size():
		m.blob(spots[i], Vector3(0.14, 0.12, 0.14), ROSE if i % 2 == 0 else ROSE_LIGHT, 0.15, 250 + i, 0)
	for k in 3:
		m.blob(Vector3(-0.33 + k * 0.33, 1.78, 0.0), Vector3(0.2, 0.18, 0.7), HEDGE_LIGHT, 0.15, 260 + k, 0)
	return m.build()

## Free-standing rose bush with a stake, ~1.1 tall, radius ~0.7 (decor).
static func rose_bush() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.1
	m.blob(Vector3(0, 0.45, 0), Vector3(0.7, 0.5, 0.65), HEDGE, 0.2, 271, 0)
	m.blob(Vector3(0.3, 0.7, 0.1), Vector3(0.45, 0.4, 0.45), HEDGE_LIGHT, 0.2, 272, 0)
	for i in 5:
		var a := i * 1.3
		m.blob(Vector3(cos(a) * 0.45, 0.75 + 0.15 * sin(a * 2.0), sin(a) * 0.4), Vector3(0.13, 0.11, 0.13), ROSE if i % 2 == 0 else ROSE_LIGHT, 0.15, 273 + i, 0)
	return m.build()

## Garden urn / well-head for the centre of the rose spiral, ~1.6 tall (blocker radius ~0.9).
static func rose_fountain() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	m.cone(Vector3.ZERO, 1.3, 1.2, 0.5, 8, STONE_DARK)
	m.cone(Vector3(0, 0.5, 0), 1.1, 1.0, 0.18, 8, STONE_MID)
	m.cone(Vector3(0, 0.68, 0), 0.9, 0.9, 0.04, 8, Color("#2c4b6e"))
	m.cone(Vector3(0, 0.5, 0), 0.25, 0.18, 1.1, 6, STONE)
	m.cone(Vector3(0, 1.55, 0), 0.5, 0.3, 0.3, 8, STONE_MID)
	for i in 5:
		var a := i * 1.256
		m.blob(Vector3(cos(a) * 0.7, 1.75, sin(a) * 0.7), Vector3(0.14, 0.12, 0.14), ROSE if i % 2 == 0 else ROSE_LIGHT, 0.15, 280 + i, 0)
	return m.build()

# --- Ossuary Pit ------------------------------------------------------------------------------------------------

## The pit as one disc mesh (local, centre origin): dark flagstone floor (radius `floor_r`) with a ring pattern, three
## stepped rim terraces (each ~1.4 wide, rising) up to `floor_r + 4.2`, a jagged outer lip and eight skull posts.
## Purely visual and flat enough for the sim (no collision); the boss arena radius is `floor_r`.
static func ossuary_pit(floor_r := 15.0) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.035
	var n := 56
	var down := Vector3(0, -1, 0)
	# dark base disc under the floor + terraces: hides the T-junction cracks between the stone rings
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var rb := floor_r + 4.3
		m.tri_out(Vector3(0, 0.012, 0), Vector3(cos(a0) * rb, 0.012, sin(a0) * rb), Vector3(cos(a1) * rb, 0.012, sin(a1) * rb), Color("#25232e"), down)
	var floor_cols := [Color("#2e2c3a"), Color("#383545"), Color("#322f40")]
	# floor: concentric flagstone rings, each ring split into stones
	var rings := [0.0, 0.3, 0.6, 0.82, 1.0]
	for r in rings.size() - 1:
		var seg := 14 + r * 14
		for i in seg:
			var a0 := TAU * i / seg + r * 0.11
			var a1 := TAU * (i + 1) / seg + r * 0.11
			var r0: float = rings[r] * floor_r
			var r1: float = rings[r + 1] * floor_r
			var col: Color = floor_cols[(i + r) % 3].lerp(Color("#3d3a4a"), _h(r * 31.0 + i) * 0.6)
			var p0 := Vector3(cos(a0) * r0, 0.03, sin(a0) * r0)
			var p1 := Vector3(cos(a1) * r0, 0.03, sin(a1) * r0)
			var q0 := Vector3(cos(a0) * r1, 0.03, sin(a0) * r1)
			var q1 := Vector3(cos(a1) * r1, 0.03, sin(a1) * r1)
			if r == 0:
				m.tri_out(Vector3(0, 0.03, 0), q1, q0, col, down)
			else:
				m.quad_out(p0, p1, q1, q0, col, down)
	# stepped rim terraces rising outward (the pit reads as sunken), plus a dark shadow band at the floor edge
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		for s in 3:
			var r0 := floor_r + s * 1.4
			var r1 := r0 + 1.4
			var y0 := 0.03 + s * 0.16
			var y1 := 0.03 + (s + 1) * 0.16
			var cc := Color("#4b4659").lerp(Color("#7c74a0"), s / 2.0)
			if i % 2 == 1:
				cc = cc.darkened(0.07)
			m.quad_out(d0 * r0 + Vector3(0, y1, 0), d1 * r0 + Vector3(0, y1, 0), d1 * r1 + Vector3(0, y1, 0), d0 * r1 + Vector3(0, y1, 0), cc, down)   # tread
			m.quad_out(d0 * r0 + Vector3(0, y0, 0), d1 * r0 + Vector3(0, y0, 0), d1 * r0 + Vector3(0, y1, 0), d0 * r0 + Vector3(0, y1, 0), cc.darkened(0.25), Vector3(0, 0.0, 0))   # riser (facing the pit centre)
	# jagged outer lip stones
	for i in 28:
		var a := TAU * (i + 0.5) / 28.0
		var p := Vector3(cos(a), 0, sin(a)) * (floor_r + 4.5)
		var sz := Vector3(1.5 + 0.6 * _h(i * 2.0), 0.6 + 0.5 * _h(i * 3.0), 0.9)
		m.box(p + Vector3(0, 0.42 + sz.y * 0.3, 0), sz, STONE_MID if i % 2 == 0 else STONE_DARK, -a)
	# skull posts: stone pillar topped by a skull, around the rim
	for i in 8:
		var a := TAU * i / 8.0 + PI / 8.0
		var p := Vector3(cos(a), 0, sin(a)) * (floor_r + 2.2)
		m.box(p + Vector3(0, 1.3, 0), Vector3(0.55, 2.0, 0.55), STONE, -a)
		m.box(p + Vector3(0, 0.55, 0), Vector3(0.85, 0.5, 0.85), STONE_DARK, -a)
		m.blob(p + Vector3(0, 2.55, 0), Vector3(0.36, 0.4, 0.34), BONE, 0.1, 120 + i, 0)
		m.box(p + Vector3(0, 2.18, 0) + Vector3(cos(a), 0, sin(a)) * 0.0, Vector3(0.6, 0.1, 0.6), STONE_MID, -a)
	return m.build()

## Heap of bones + a skull, ~1.6 wide, low enough to lie under the boss (decor): three crossed long bones, a few
## scattered fragments, a skull with a jaw and a small ribcage.
static func bone_pile() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	var longs := [[0.3, 0.9], [2.2, 0.8], [4.0, 1.0]]
	for k in longs.size():
		var a: float = longs[k][0]
		var ln: float = longs[k][1]
		var d := Vector3(cos(a), 0, sin(a))
		var c := Vector3(0.05 * k, 0.1 + 0.05 * k, -0.04 * k)
		GraveyardProps._limb(m, c - d * ln * 0.5, c + d * ln * 0.5, 0.06, 0.06, 5, BONE if k % 2 == 0 else BONE_SHADE)
		m.blob(c + d * ln * 0.5, Vector3(0.09, 0.08, 0.09), BONE, 0.1, 140 + k, 0)
		m.blob(c - d * ln * 0.5, Vector3(0.09, 0.08, 0.09), BONE, 0.1, 150 + k, 0)
	for k in 5:
		var a := 1.0 + k * 1.37
		GraveyardProps._limb(m, Vector3(cos(a) * 0.7, 0.05, sin(a) * 0.6), Vector3(cos(a) * 0.7 + 0.22 * cos(a + 1.0), 0.07, sin(a) * 0.6 + 0.22 * sin(a + 1.0)), 0.035, 0.03, 4, BONE_SHADE)
	m.blob(Vector3(0.1, 0.28, 0.0), Vector3(0.3, 0.26, 0.28), BONE, 0.08, 130, 1)
	_bx(m, Vector3(0.1, 0.1, 0.22), Vector3(0.28, 0.1, 0.16), BONE_SHADE)   # jaw
	m.blob(Vector3(0.0, 0.3, -0.2), Vector3(0.06, 0.07, 0.06), IRON, 0.1, 160, 0)
	for k in 3:   # little ribs
		GraveyardProps._limb(m, Vector3(-0.5, 0.05, 0.3 + 0.12 * k), Vector3(-0.5, 0.32, 0.3 + 0.12 * k + 0.1), 0.03, 0.03, 4, BONE)
	return m.build()

## A giant ribcage arch (4 ribs on a spine), ~3.4 tall, 4 wide, for the pit's entrance (decor).
static func rib_arch() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	for k in 4:
		var z := -1.2 + k * 0.8
		var prev := Vector3(-1.9, 0.0, z)
		for i in 1 + 7:
			var t := float(i) / 7.0
			var a := PI * t
			var p := Vector3(-cos(a) * 1.9, sin(a) * (3.0 - 0.25 * absf(z)), z)
			GraveyardProps._limb(m, prev, p, 0.11, 0.11, 4, BONE if k % 2 == 0 else BONE_SHADE)
			prev = p
	GraveyardProps._limb(m, Vector3(0, 3.0, -1.3), Vector3(0, 3.05, 1.3), 0.13, 0.13, 5, BONE)
	return m.build()

# --- Contact sheet helper -----------------------------------------------------------------------------------------

## Everything the big graveyard adds, as [name, mesh, glow_mesh_or_null, double_sided] for the contact sheet / viewer.
static func catalog() -> Array:
	return [
		["bell_tower", bell_tower(), bell_glow(), false],
		["orchard_tree_a", orchard_tree(0), null, false],
		["orchard_tree_b", orchard_tree(1), null, false],
		["cairn", cairn(), null, false],
		["island", island(8.0, 6.5, 0.16, 1), null, true],
		["bollard", bollard(), null, false],
		["reeds", reeds(), null, true],
		["bog_stump", bog_stump(), null, false],
		["cliff_seg", cliff_seg(), null, false],
		["rail_seg", rail_seg(), null, false],
		["obelisk", obelisk(), obelisk_glow(), false],
		["overlook_deck", overlook_deck(8.0, 6.0), null, false],
		["yard_fence", yard_fence(), null, false],
		["yard_post", yard_post(), null, false],
		["shed", shed(), shed_glow(), false],
		["cart", cart(), null, false],
		["coffin", coffin_upright(), null, false],
		["dirt_mound", dirt_mound(), null, false],
		["rose_hedge", rose_hedge(), null, false],
		["rose_bush", rose_bush(), null, false],
		["rose_fountain", rose_fountain(), null, false],
		["bone_pile", bone_pile(), null, false],
		["rib_arch", rib_arch(), null, false],
		["ossuary_pit", ossuary_pit(), null, false],
	]
