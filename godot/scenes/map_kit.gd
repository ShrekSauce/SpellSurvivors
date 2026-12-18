class_name MapKit
extends RefCounted
## Shared helpers for the big maps' presentation (2026-12-17): chunked, range-culled MultiMesh flush, flat polygon and ribbon
## meshes. Small maps do not use it (their MultiMeshes are one AABB each); a map opts in when def.boss_arena.z > 0.

const CHUNK := 56.0            # MultiMesh chunk edge in world units (frustum culling works per chunk)
const DECOR_RANGE := 85.0      # decor chunks further than this from the camera are not drawn
const HEIGHT := 16.0

static func is_big(def: MapDef) -> bool:
	return def.boss_arena.z > 0.0

## Turns the registry `inst` (kind -> {mesh, mat, xf: Array[Transform3D], tint: PackedColorArray, shadow: bool}) into one
## MultiMeshInstance3D per (kind, chunk) under `parent`. Each chunk node sits at its chunk centre with a tight AABB, so the
## renderer frustum-culls it; kinds in `decor_kinds` also get a visibility range. `low_thin` keeps every Nth instance of
## those kinds on the LOW preset. Clears `inst`.
static func flush_chunked(parent: Node3D, inst: Dictionary, decor_kinds: Array, low_thin: Array = []) -> void:
	var overview := OS.get_cmdline_user_args().has("--overview")
	for kind in inst:
		var d: Dictionary = inst[kind]
		var xfs: Array = d["xf"]
		var step := GraphicsPreset.GRASS_KEEP if GraphicsPreset.low() and kind in low_thin else 1
		var groups := {}
		for i in range(0, xfs.size(), step):
			var o: Vector3 = (xfs[i] as Transform3D).origin
			var key := Vector2i(floori(o.x / CHUNK), floori(o.z / CHUNK))
			if not groups.has(key):
				groups[key] = PackedInt32Array()
			groups[key].append(i)
		for key in groups:
			var idx: PackedInt32Array = groups[key]
			var centre := Vector3((key.x + 0.5) * CHUNK, 0.0, (key.y + 0.5) * CHUNK)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = d["mesh"]
			mm.instance_count = idx.size()
			for j in idx.size():
				var xf: Transform3D = xfs[idx[j]]
				xf.origin -= centre
				mm.set_instance_transform(j, xf)
				mm.set_instance_color(j, d["tint"][idx[j]])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "MM_%s_%d_%d" % [kind, key.x, key.y]
			mmi.multimesh = mm
			mmi.material_override = d["mat"]
			mmi.position = centre
			var pad := 6.0   # prop extents beyond their origin (tall props, scaled rims)
			mmi.custom_aabb = AABB(Vector3(-CHUNK * 0.5 - pad, -2.0, -CHUNK * 0.5 - pad), Vector3(CHUNK + pad * 2.0, HEIGHT, CHUNK + pad * 2.0))
			if kind in decor_kinds and not overview:
				mmi.visibility_range_end = DECOR_RANGE + CHUNK * 0.8
				mmi.visibility_range_end_margin = 8.0
			if not d["shadow"]:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mmi)
	inst.clear()

## Flat upward-facing triangulated polygons at height y (no holes).
static func poly_mesh(polys: Array, y: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for poly in polys:
		var idx := Geometry2D.triangulate_polygon(poly)
		for t in idx.size() / 3:
			var a := Vector3(poly[idx[t * 3]].x, y, poly[idx[t * 3]].y)
			var b := Vector3(poly[idx[t * 3 + 1]].x, y, poly[idx[t * 3 + 1]].y)
			var c := Vector3(poly[idx[t * 3 + 2]].x, y, poly[idx[t * 3 + 2]].y)
			if -((b - a).cross(c - a)).y < 0.0:
				var s := b
				b = c
				c = s
			verts.append_array([a, b, c])
			for k in 3:
				norms.append(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Flat quad-strip mesh of centre lines (open or closed loops) with per-line widths, at height y. Joins are mitred
## so curves stay gap-free; lines should be resampled to <= ~3 u steps.
static func strip_mesh(lines: Array, widths: Array, y: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for li in lines.size():
		var l: PackedVector2Array = lines[li]
		var n := l.size()
		if n < 2:
			continue
		var closed := n > 2 and l[0].distance_to(l[n - 1]) < 0.05
		if closed:
			n -= 1
		var w: float = widths[li] * 0.5
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i in n:
			var prev := l[(i - 1 + n) % n] if (closed or i > 0) else l[0]
			var next := l[(i + 1) % n] if (closed or i < n - 1) else l[n - 1]
			var t := (next - prev).normalized()
			var nr := Vector2(-t.y, t.x)
			left.append(l[i] + nr * w)
			right.append(l[i] - nr * w)
		var segs := n if closed else n - 1
		for i in segs:
			var j := (i + 1) % n
			for q in [left[i], right[i], right[j], left[i], right[j], left[j]]:
				verts.append(Vector3(q.x, y, q.y))
				norms.append(Vector3.UP)
	for t in verts.size() / 3:
		var a := verts[t * 3]
		var b := verts[t * 3 + 1]
		var c := verts[t * 3 + 2]
		if -((b - a).cross(c - a)).y < 0.0:
			verts[t * 3 + 1] = c
			verts[t * 3 + 2] = b
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Polyline resampled to a fixed step (keeps strip meshes smooth on sparse bezier output).
static func resample(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if line.size() < 2:
		return line
	out.append(line[0])
	var carry := 0.0
	for k in line.size() - 1:
		var a := line[k]
		var b := line[k + 1]
		var seg := a.distance_to(b)
		var t := step - carry
		while t <= seg:
			out.append(a.lerp(b, t / seg))
			t += step
		carry = seg - (t - step)
	if out[out.size() - 1].distance_to(line[line.size() - 1]) > 0.05:
		out.append(line[line.size() - 1])
	return out
