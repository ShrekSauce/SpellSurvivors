class_name ParkProps
extends RefCounted
## Procedural flat-shaded low-poly meshes for the park (presentation only). Palettes come from
## art/concepts/environment sheets 03/04/05. Vertex colours are sRGB hexes: use PARK_MATERIAL
## (vertex_color_is_srgb) with them. Origin of every prop is at its ground contact point.

# Palette (sheet hexes).
const LAWN := Color("#91C957")
const LEAF := Color("#478C49")
const LEAF_LIGHT := Color("#62AE52")
const LEAF_MID := Color("#55A04E")
const LEAF_DEEP := Color("#285638")
const PINE_A := Color("#2F7042")
const PINE_B := Color("#3A8247")
const TRUNK := Color("#AD713E")
const TRUNK_DARK := Color("#8A5630")
const STONE_LIGHT := Color("#C9BFAE")
const STONE_MID := Color("#B5A99A")
const STONE_SHADE := Color("#918A80")
const WOOD := Color("#C8903E")
const WOOD_LIGHT := Color("#D4A04C")
const IRON := Color("#303B46")
const LAMP_GLOW := Color("#FFE6A0")
const PETAL := Color("#FFF1D5")
const GOLD := Color("#E8BF55")
const PAD_A := Color("#5FAE5A")
const PAD_B := Color("#74C063")

static var _ico_cache := {}

## Incremental mesh builder: flat normals, per-face brightness jitter (the faceted look).
class MeshB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var facet := 0.07

	func tri_out(a: Vector3, b: Vector3, cc: Vector3, col: Color, ref: Vector3) -> void:
		var nrm := -((b - a).cross(cc - a))
		var l := nrm.length()
		if l < 0.00001:
			return
		nrm /= l
		if nrm.dot((a + b + cc) / 3.0 - ref) < 0.0:
			var t := b
			b = cc
			cc = t
			nrm = -nrm
		var f := fposmod(sin((a.x + b.x + cc.x) * 12.9898 + (a.y + b.y + cc.y) * 78.233 + (a.z + b.z + cc.z) * 37.719) * 43758.5453, 1.0)
		var k := 1.0 + facet * (f * 2.0 - 1.0)
		var fc := Color(clampf(col.r * k, 0, 1), clampf(col.g * k, 0, 1), clampf(col.b * k, 0, 1), 1.0)
		for p in [a, b, cc]:
			v.append(p)
			n.append(nrm)
			c.append(fc)

	func quad_out(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, col: Color, ref: Vector3) -> void:
		tri_out(a, b, cc, col, ref)
		tri_out(a, cc, d, col, ref)

	func box(center: Vector3, size: Vector3, col: Color, yaw := 0.0) -> void:
		var h := size * 0.5
		var p: Array[Vector3] = []
		for sx in [-1, 1]:
			for sy in [-1, 1]:
				for sz in [-1, 1]:
					p.append(center + Vector3(sx * h.x, sy * h.y, sz * h.z).rotated(Vector3.UP, yaw))
		# index = sx*4 + sy*2 + sz (with -1 -> 0)
		var faces := [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
		for f in faces:
			quad_out(p[f[0]], p[f[1]], p[f[2]], p[f[3]], col, center)

	## Tapered prism / cone from `base` upward. r1 = 0 makes a point.
	func cone(base: Vector3, r0: float, r1: float, h: float, sides: int, col: Color, rot := 0.0, col_top := Color(0, 0, 0, 0)) -> void:
		var ref := base + Vector3(0, h * 0.5, 0)
		var top := base + Vector3(0, h, 0)
		for i in sides:
			var a0 := rot + TAU * i / sides
			var a1 := rot + TAU * (i + 1) / sides
			var b0 := base + Vector3(cos(a0), 0, sin(a0)) * r0
			var b1 := base + Vector3(cos(a1), 0, sin(a1)) * r0
			var t0 := top + Vector3(cos(a0), 0, sin(a0)) * r1
			var t1 := top + Vector3(cos(a1), 0, sin(a1)) * r1
			var sc := col if col_top.a == 0.0 else col.lerp(col_top, 0.0)
			if r1 <= 0.0001:
				tri_out(b0, b1, top, sc, ref)
			else:
				quad_out(b0, b1, t1, t0, sc, ref)
				if r1 > 0.0:
					tri_out(top, t0, t1, col, ref)
			tri_out(base, b1, b0, col, ref)

	func blob(center: Vector3, radii: Vector3, col: Color, jitter: float, seed_i: int, detail: int) -> void:
		var ico := ParkProps._ico(detail)
		var dirs: PackedVector3Array = ico[0]
		var faces: PackedInt32Array = ico[1]
		var pts := PackedVector3Array()
		for i in dirs.size():
			var d := dirs[i]
			var j := 1.0 + jitter * (fposmod(sin((i + seed_i * 7.31) * 91.7) * 43758.5453, 1.0) * 2.0 - 1.0)
			pts.append(center + Vector3(d.x * radii.x, d.y * radii.y, d.z * radii.z) * j)
		for f in faces.size() / 3:
			tri_out(pts[faces[f * 3]], pts[faces[f * 3 + 1]], pts[faces[f * 3 + 2]], col, center)

	## Flat horizontal disc (top face only, facing up) with an optional notch wedge cut out.
	func disc(center: Vector3, radius: float, sides: int, col: Color, notch_frac := 0.0, rot := 0.0) -> void:
		var skip_from := int(sides * (1.0 - notch_frac))
		for i in sides:
			if notch_frac > 0.0 and i >= skip_from:
				continue
			var a0 := rot + TAU * i / sides
			var a1 := rot + TAU * (i + 1) / sides
			var p0 := center + Vector3(cos(a0), 0, sin(a0)) * radius
			var p1 := center + Vector3(cos(a1), 0, sin(a1)) * radius
			tri_out(center, p0, p1, col, center - Vector3(0, 1, 0))

	func build() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m

static func _ico(detail: int) -> Array:
	if _ico_cache.has(detail):
		return _ico_cache[detail]
	var t := (1.0 + sqrt(5.0)) / 2.0
	var verts := PackedVector3Array([
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)])
	for i in verts.size():
		verts[i] = verts[i].normalized()
	var faces := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6,
		7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for _d in detail:
		var mid := {}
		var nf := PackedInt32Array()
		for f in faces.size() / 3:
			var a := faces[f * 3]
			var b := faces[f * 3 + 1]
			var c := faces[f * 3 + 2]
			var ab := _mid(verts, mid, a, b)
			var bc := _mid(verts, mid, b, c)
			var ca := _mid(verts, mid, c, a)
			nf.append_array([a, ab, ca, b, bc, ab, c, ca, bc, ab, bc, ca])
		faces = nf
	_ico_cache[detail] = [verts, faces]
	return _ico_cache[detail]

static func _mid(verts: PackedVector3Array, cache: Dictionary, a: int, b: int) -> int:
	var key := mini(a, b) * 100000 + maxi(a, b)
	if cache.has(key):
		return cache[key]
	verts.append(((verts[a] + verts[b]) * 0.5).normalized())
	cache[key] = verts.size() - 1
	return verts.size() - 1

# --- props ---------------------------------------------------------------------------------------

## Round leafy tree, ~3.6 tall, canopy ~3.2 wide. detail 0 = cheap forest tree, 1 = hero tree.
static func oak(detail: int) -> ArrayMesh:
	var m := MeshB.new()
	m.cone(Vector3.ZERO, 0.38, 0.24, 1.5, 6, TRUNK)
	m.cone(Vector3(0, 0.0, 0), 0.5, 0.38, 0.3, 6, TRUNK_DARK)
	m.blob(Vector3(0, 2.3, 0), Vector3(1.55, 1.15, 1.5), LEAF, 0.12, 1, detail)
	m.blob(Vector3(-0.95, 1.95, 0.35), Vector3(1.05, 0.85, 1.0), LEAF_MID, 0.12, 2, detail)
	m.blob(Vector3(0.95, 2.05, -0.3), Vector3(1.0, 0.85, 1.0), LEAF_MID, 0.12, 3, detail)
	m.blob(Vector3(0.1, 3.0, 0.05), Vector3(1.05, 0.8, 1.0), LEAF_LIGHT, 0.12, 4, detail)
	return m.build()

## Conifer, ~4.6 tall.
static func pine() -> ArrayMesh:
	var m := MeshB.new()
	m.cone(Vector3.ZERO, 0.3, 0.2, 1.0, 6, TRUNK_DARK)
	m.cone(Vector3(0, 0.7, 0), 1.55, 0.0, 1.7, 7, PINE_A, 0.2)
	m.cone(Vector3(0, 1.7, 0), 1.2, 0.0, 1.6, 7, PINE_B, 0.5)
	m.cone(Vector3(0, 2.7, 0), 0.85, 0.0, 1.5, 7, PINE_A, 0.1)
	m.cone(Vector3(0, 3.6, 0), 0.5, 0.0, 1.2, 7, PINE_B, 0.4)
	return m.build()

static func bush() -> ArrayMesh:
	var m := MeshB.new()
	m.blob(Vector3(0, 0.55, 0), Vector3(1.0, 0.7, 1.0), LEAF_DEEP.lerp(LEAF, 0.45), 0.14, 5, 0)
	m.blob(Vector3(0.6, 0.4, 0.3), Vector3(0.6, 0.5, 0.6), LEAF, 0.14, 6, 0)
	return m.build()

## Rock outcrop mass, built for a 5 x 3 footprint (instances scale it to fit their box).
static func outcrop() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.09
	m.blob(Vector3(0, 0.85, 0), Vector3(1.8, 1.25, 1.1), STONE_MID, 0.16, 11, 1)
	m.blob(Vector3(-1.6, 0.5, 0.3), Vector3(1.0, 0.75, 0.95), STONE_LIGHT, 0.16, 12, 0)
	m.blob(Vector3(1.55, 0.42, -0.25), Vector3(0.95, 0.65, 0.85), STONE_SHADE, 0.16, 13, 0)
	m.blob(Vector3(0.4, 0.32, 0.95), Vector3(0.85, 0.5, 0.6), STONE_LIGHT, 0.16, 14, 0)
	m.blob(Vector3(-0.4, 1.55, -0.1), Vector3(0.95, 0.7, 0.75), STONE_LIGHT, 0.16, 15, 0)
	return m.build()

## Round boulder, radius 0.8 (scaled by instances).
static func boulder() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.09
	m.blob(Vector3(0, 0.62, 0), Vector3(0.82, 0.7, 0.8), STONE_MID, 0.14, 21, 1)
	return m.build()

## Bench 2 x 0.7, facing -Z (seat toward -Z).
static func bench() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.03
	for k in 3:
		m.box(Vector3(0, 0.46, -0.2 + k * 0.2), Vector3(2.0, 0.07, 0.17), WOOD)
	for k in 3:
		m.box(Vector3(0, 0.66 + k * 0.17, 0.3 - k * 0.03), Vector3(2.0, 0.13, 0.05), WOOD_LIGHT)
	for sx in [-0.88, 0.88]:
		m.box(Vector3(sx, 0.23, 0.0), Vector3(0.09, 0.46, 0.62), IRON)
		m.box(Vector3(sx, 0.62, 0.3), Vector3(0.09, 0.8, 0.09), IRON)
		m.box(Vector3(sx, 0.62, -0.1), Vector3(0.09, 0.07, 0.55), IRON)
	return m.build()

static func lamp() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.02
	m.cone(Vector3.ZERO, 0.26, 0.12, 0.4, 6, IRON)
	m.cone(Vector3(0, 0.4, 0), 0.07, 0.06, 2.2, 6, IRON)
	m.box(Vector3(0, 2.85, 0), Vector3(0.42, 0.5, 0.42), LAMP_GLOW)
	m.cone(Vector3(0, 3.1, 0), 0.38, 0.0, 0.3, 4, IRON, PI / 4.0)
	m.box(Vector3(0, 2.57, 0), Vector3(0.46, 0.06, 0.46), IRON)
	return m.build()

## Three crossed grass blades (double sided material).
static func tuft() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.1
	var cols := [LEAF_MID, LEAF_LIGHT, LAWN.darkened(0.18)]
	for k in 3:
		var a := k * 2.1 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var hgt := 0.42 + 0.12 * k
		var lean := d * (0.12 + 0.05 * k)
		var base := d * 0.07
		m.tri_out(base - side * 0.1, base + side * 0.1, base + lean + Vector3(0, hgt, 0), cols[k], base + Vector3(0, 0.2, 0) + side * 5.0)
		m.tri_out(base - side * 0.1, base + side * 0.1, base + lean + Vector3(0, hgt, 0), cols[k], base + Vector3(0, 0.2, 0) - side * 5.0)
	return m.build()

## Small flower patch: leaves plus a raised petal ring. `centre` colours the middle.
static func flower(petal: Color, centre: Color) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	for k in 4:
		var a := k * TAU / 4.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		m.tri_out(d * 0.04 - side * 0.07, d * 0.04 + side * 0.07, d * 0.3 + Vector3(0, 0.16, 0), LEAF_MID, Vector3(0, 5, 0))
	m.cone(Vector3(0, 0, 0), 0.025, 0.02, 0.26, 4, LEAF)
	m.cone(Vector3(0, 0.26, 0), 0.17, 0.14, 0.03, 6, petal)
	m.cone(Vector3(0, 0.285, 0), 0.07, 0.06, 0.03, 6, centre)
	return m.build()

## Flat flush path stone.
static func stone() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	m.cone(Vector3.ZERO, 0.5, 0.42, 0.06, 7, STONE_LIGHT, 0.3)
	return m.build()

## Notched lily pad, radius 1 (instances scale it).
static func lily() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	m.disc(Vector3.ZERO, 1.0, 12, PAD_A, 0.14)
	return m.build()

## Plank bridge. `w` x `h` is the rect (x, z extents); the span runs along the longer side.
static func bridge(w: float, h: float) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	var along_x := w >= h
	var span := maxf(w, h)
	var wid := minf(w, h)
	var planks := int(span / 0.55)
	var pl := span / planks
	for k in planks:
		var s := -span * 0.5 + (k + 0.5) * pl
		var col := WOOD if k % 2 == 0 else WOOD_LIGHT
		var size := Vector3(pl - 0.07, 0.1, wid - 0.5) if along_x else Vector3(wid - 0.5, 0.1, pl - 0.07)
		m.box(Vector3(s, 0.17, 0) if along_x else Vector3(0, 0.17, s), size, col)
	for side: float in [-1.0, 1.0]:
		var off := side * (wid * 0.5 - 0.15)
		var bs := Vector3(span, 0.22, 0.28) if along_x else Vector3(0.28, 0.22, span)
		m.box(Vector3(0, 0.15, off) if along_x else Vector3(off, 0.15, 0), bs, TRUNK)
		for pk: float in [-0.5, -0.17, 0.17, 0.5]:
			var s2: float = pk * (span - 0.3)
			var pp := Vector3(s2, 0.42, off) if along_x else Vector3(off, 0.42, s2)
			m.box(pp, Vector3(0.2, 0.7, 0.2), TRUNK_DARK)
	return m.build()
