class_name ObjectiveMeshes
extends RefCounted
## Low-poly models for the five newer objectives (2026-12-18): rift cracks, the orb's pedestal, shards, braziers and the
## lantern spirit. Same style as LootMeshes (flat shaded, vertex coloured, built once, standing on y = 0) and built from its
## helpers. The glow parts are separate meshes so the renderer can draw them additive.

const IRON := Color("#2b2b3a")
const IRON_LIGHT := Color("#4a4a62")
const COAL := Color("#2a1810")

static func glow_material(vertex_colors := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = vertex_colors
	return m

## A soft additive column / cone (beams of light, rift shafts).
static func beam(r_top: float, r_bottom: float, h: float, sides := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	return c

## A flat jagged star lying on the ground (y = 0.02): `spikes` points, radius about `size`, fixed by `seed` so the same
## rift always looks the same. Used dark for the crack and bigger / bright for its glow.
static func star(seed_v: int, spikes: int, size: float, col: Color) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array = []
	for i in spikes * 2:
		var a := TAU * i / (spikes * 2) + rng.randf_range(-0.12, 0.12)
		var r := size * (rng.randf_range(0.8, 1.15) if i % 2 == 0 else rng.randf_range(0.38, 0.55))
		ring.append(Vector3(cos(a) * r, 0.02, sin(a) * r))
	for i in ring.size():
		LootMeshes._tri_oriented(st, Vector3(0, 0.02, 0), ring[i], ring[(i + 1) % ring.size()], Vector3.UP, col)
	return st.commit()

## A small floating chunk of broken ground (a squashed bipyramid), dark with a lighter top.
static func rock() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	LootMeshes._bipyramid(st, Vector3.ZERO, 0.28, 0.2, 0.3, Color("#4b3a66"), 5)
	return st.commit()

## A collectable shard: a tall crystal with a smaller one beside it, glowing teal-white (emissive material in the renderer).
static func shard() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	LootMeshes._bipyramid(st, Vector3(0, 0.55, 0), 0.26, 0.62, 0.5, Color("#67f0ff"), 5)
	LootMeshes._bipyramid(st, Vector3(0.3, 0.3, 0.08), 0.12, 0.3, 0.22, Color("#a8f8ff"), 4)
	return st.commit()

## The stepped round stone under the orb: an eight-sided base, a waist, a plate and four short posts. 3 wide, 1.4 tall.
static func dais() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_frustum(st, 0.0, 1.55, 0.32, 1.35, 8, LootMeshes.STONE_DARK)
	_frustum(st, 0.32, 1.15, 0.74, 0.8, 8, LootMeshes.STONE)
	_frustum(st, 0.74, 0.8, 0.86, 0.85, 8, LootMeshes.STONE.lightened(0.12))
	_cap(st, 0.86, 0.85, 8, Color("#3d4466"))
	for k in 4:
		var a := TAU * k / 4.0 + PI / 4.0
		LootMeshes._box(st, LootMeshes._at(Vector3(cos(a) * 1.25, 0.55, sin(a) * 1.25), Vector3(0, -a, 0)), Vector3(0.12, 0.55, 0.12), LootMeshes.STONE_DARK)
		LootMeshes._box(st, LootMeshes._at(Vector3(cos(a) * 1.25, 1.14, sin(a) * 1.25), Vector3(0, -a, 0)), Vector3(0.16, 0.04, 0.16), Color("#4de0c0"))
	return st.commit()

## An iron fire bowl on three splayed legs, ~1.5 tall. The flame is a separate mesh (flame()).
static func brazier() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		var foot := Vector3(cos(a) * 0.62, 0.0, sin(a) * 0.62)
		var top := Vector3(cos(a) * 0.26, 0.9, sin(a) * 0.26)
		var dir := (top - foot).normalized()
		var q := Quaternion(Vector3.UP, dir)
		LootMeshes._box(st, Transform3D(Basis(q), (foot + top) * 0.5), Vector3(0.055, foot.distance_to(top) * 0.5, 0.055), IRON_LIGHT)
	LootMeshes._box(st, LootMeshes._at(Vector3(0, 0.55, 0)), Vector3(0.3, 0.025, 0.3), IRON)   # a ring that ties the legs
	_frustum(st, 0.88, 0.27, 1.22, 0.5, 8, IRON)
	_frustum(st, 1.22, 0.5, 1.28, 0.52, 8, IRON_LIGHT)
	_cap(st, 1.2, 0.46, 8, COAL)
	return st.commit()

## The flame cone of a brazier (white-ish; the renderer tints it). Base radius 0.4, 1.5 tall, origin at the bowl.
static func flame() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 6
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var tip := Vector3(0.05 * sin(i * 2.1), 1.5, 0.05 * cos(i * 2.1))
		var p0 := Vector3(cos(a0) * 0.4, 0, sin(a0) * 0.4)
		var p1 := Vector3(cos(a1) * 0.4, 0, sin(a1) * 0.4)
		var mid0 := Vector3(cos(a0) * 0.3, 0.55, sin(a0) * 0.3)
		var mid1 := Vector3(cos(a1) * 0.3, 0.55, sin(a1) * 0.3)
		var out := Vector3(cos((a0 + a1) * 0.5), 0.3, sin((a0 + a1) * 0.5))
		LootMeshes._tri_oriented(st, p0, p1, mid1, out, Color(1, 1, 1))
		LootMeshes._tri_oriented(st, p0, mid1, mid0, out, Color(1, 1, 1))
		LootMeshes._tri_oriented(st, mid0, mid1, tip, out + Vector3(0, 0.6, 0), Color(1, 1, 1))
	return st.commit()

## The lantern the graveyard's light carries: iron base, four posts, a peaked cap and a ring handle. ~1.3 tall. The glow
## inside is lantern_core().
static func lantern() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	LootMeshes._box(st, LootMeshes._at(Vector3(0, 0.06, 0)), Vector3(0.34, 0.06, 0.34), IRON)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			LootMeshes._box(st, LootMeshes._at(Vector3(sx * 0.3, 0.5, sz * 0.3)), Vector3(0.04, 0.4, 0.04), IRON_LIGHT)
	LootMeshes._box(st, LootMeshes._at(Vector3(0, 0.94, 0)), Vector3(0.38, 0.04, 0.38), IRON)
	var apex := Vector3(0, 1.28, 0)
	var corners := [Vector3(-0.34, 0.98, -0.34), Vector3(0.34, 0.98, -0.34), Vector3(0.34, 0.98, 0.34), Vector3(-0.34, 0.98, 0.34)]
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		LootMeshes._tri_oriented(st, a, b, apex, (a + b) * 0.5 + Vector3(0, 0.6, 0), IRON_LIGHT.lightened(0.05 * i))
	LootMeshes._box(st, LootMeshes._at(Vector3(0, 1.38, 0)), Vector3(0.1, 0.1, 0.025), IRON_LIGHT)
	return st.commit()

## The light inside the lantern: a small bipyramid (additive).
static func lantern_core() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	LootMeshes._bipyramid(st, Vector3(0, 0.52, 0), 0.2, 0.3, 0.3, Color(1, 1, 1), 6)
	return st.commit()

## A small pointed mote (moonlight dust, wisps).
static func mote() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	LootMeshes._bipyramid(st, Vector3.ZERO, 0.09, 0.2, 0.2, Color(1, 1, 1), 4)
	return st.commit()

# ---------------------------------------------------------------- shapes

## A cone-frustum wall from (y0, r0) to (y1, r1), outward faces only.
static func _frustum(st: SurfaceTool, y0: float, r0: float, y1: float, r1: float, sides: int, col: Color) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var b0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var b1 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var t0 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		var t1 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		var out := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		var shade := col.darkened(0.06 * (i % 3))
		LootMeshes._tri_oriented(st, b0, b1, t1, out, shade)
		LootMeshes._tri_oriented(st, b0, t1, t0, out, shade)

## A flat lid at height y.
static func _cap(st: SurfaceTool, y: float, r: float, sides: int, col: Color) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		LootMeshes._tri_oriented(st, Vector3(0, y, 0), Vector3(cos(a0) * r, y, sin(a0) * r), Vector3(cos(a1) * r, y, sin(a1) * r), Vector3.UP, col)
