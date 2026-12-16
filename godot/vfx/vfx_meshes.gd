extends RefCounted
## Procedural low-poly meshes for the VFX library. Everything is flat shaded (unique verts per face).

static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, center := Vector3.ZERO) -> void:
	var n := (b - a).cross(c - a)
	if n.length() < 0.000001:
		return
	n = n.normalized()
	if n.dot((a + b + c) / 3.0 - center) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)

## Surface of revolution around Y from a profile of (radius, y) pairs, `n` sides, flat faces.
static func lathe(profile: Array, n: int, twist := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in profile.size() - 1:
		var p0: Vector2 = profile[k]
		var p1: Vector2 = profile[k + 1]
		for i in n:
			var a0 := TAU * i / n + twist * k
			var a1 := TAU * (i + 1) / n + twist * k
			var a2 := TAU * i / n + twist * (k + 1)
			var a3 := TAU * (i + 1) / n + twist * (k + 1)
			var v00 := Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var v10 := Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var v01 := Vector3(cos(a2) * p1.x, p1.y, sin(a2) * p1.x)
			var v11 := Vector3(cos(a3) * p1.x, p1.y, sin(a3) * p1.x)
			_face(st, v00, v10, v11)
			if p1.x > 0.0001:
				_face(st, v00, v11, v01)
	return st.commit()

## Elongated six-sided crystal (orbit shard / ice shard). Tip up, ~1.6 tall.
static func crystal(sides := 6, r := 0.34) -> ArrayMesh:
	return lathe([Vector2(0, 0.85), Vector2(r, 0.3), Vector2(r, -0.3), Vector2(0, -0.6)], sides)

## Thin stretched diamond for sparks: long along Y (align_y particles stretch it along velocity).
static func spark() -> ArrayMesh:
	return lathe([Vector2(0, 0.5), Vector2(0.09, 0.0), Vector2(0, -0.5)], 4)

## Rough chunk: squashed jittered low-poly rock.
static func chunk() -> ArrayMesh:
	return lathe([Vector2(0, 0.42), Vector2(0.5, 0.18), Vector2(0.42, -0.25), Vector2(0, -0.4)], 5, 0.5)

## Low-poly puff blob (icosphere-ish).
static func puff() -> ArrayMesh:
	return lathe([Vector2(0, 0.5), Vector2(0.42, 0.25), Vector2(0.5, -0.05), Vector2(0.38, -0.3), Vector2(0, -0.5)], 7, 0.45)

## Chunky low-poly wizard silhouette (hat + robe + head), ~1.8 tall, origin at feet.
static func wizard_ghost() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts := [
		[[Vector2(0.0, 1.05), Vector2(0.5, 0.0)], 6, Vector3(0, 0.0, 0)], # robe
		[[Vector2(0.0, 0.55), Vector2(0.3, 0.0), Vector2(0.18, -0.2), Vector2(0, -0.2)], 6, Vector3(0, 1.1, 0)], # head
		[[Vector2(0.0, 0.7), Vector2(0.42, 0.0)], 6, Vector3(0, 1.5, 0)], # hat
	]
	for p in parts:
		var m := lathe(p[0], p[1])
		var mdt := MeshDataTool.new()
		mdt.create_from_surface(m, 0)
		for f in mdt.get_face_count():
			var a: Vector3 = mdt.get_vertex(mdt.get_face_vertex(f, 0)) + p[2]
			var b: Vector3 = mdt.get_vertex(mdt.get_face_vertex(f, 1)) + p[2]
			var c: Vector3 = mdt.get_vertex(mdt.get_face_vertex(f, 2)) + p[2]
			_face(st, a, b, c, p[2] + Vector3(0, 0.3, 0))
	return st.commit()

## Flat ribbon on a ring of radius 1 in XZ. Covers `arc` radians going from angle 0 backwards (toward -angle).
## UV.x: 0 head -> 1 tail. UV.y across. `width` is the full width at radius 1.
static func ribbon_arc(arc: float, width: float, segs := 24) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var u0 := float(i) / segs
		var u1 := float(i + 1) / segs
		var a0 := -arc * u0
		var a1 := -arc * u1
		var i0 := Vector3(cos(a0), 0, sin(a0)) * (1.0 - width * 0.5)
		var o0 := Vector3(cos(a0), 0, sin(a0)) * (1.0 + width * 0.5)
		var i1 := Vector3(cos(a1), 0, sin(a1)) * (1.0 - width * 0.5)
		var o1 := Vector3(cos(a1), 0, sin(a1)) * (1.0 + width * 0.5)
		for v in [[i0, u0, 0.0], [o0, u0, 1.0], [o1, u1, 1.0], [i0, u0, 0.0], [o1, u1, 1.0], [i1, u1, 0.0]]:
			st.set_uv(Vector2(v[1], v[2]))
			st.add_vertex(v[0])
	return st.commit()

## Double-ended faceted crystal (orbit shard): symmetric bipyramid, ~1.7 long.
static func crystal2(sides := 6, r := 0.3) -> ArrayMesh:
	return lathe([Vector2(0, 0.85), Vector2(r, 0.25), Vector2(r, -0.25), Vector2(0, -0.85)], sides)

## Ice wedge: tall low-poly cone standing on y=0, tip up, 1 high.
static func wedge(sides := 5, r := 0.22) -> ArrayMesh:
	return lathe([Vector2(0, 1.0), Vector2(r, 0.0)], sides)
