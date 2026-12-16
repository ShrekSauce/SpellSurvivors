class_name LootMeshes
extends RefCounted
## Procedural low-poly models for loot: chests (wooden for the map, gilded for elite drops), gold coin and the four power
## pickups (food = heart, magnet = horseshoe, bomb, freeze = ice crystal). Flat shaded, vertex coloured, built once.
## Everything stands on y = 0 and is about one unit across; the renderers scale and spin them.

const WOOD := Color("#7a4524")
const WOOD_DARK := Color("#47260f")
const IRON := Color("#5a6a94")
const GOLD := Color("#ffd23f")
const GOLD_DARK := Color("#c98f1a")
const GILD_BODY := Color("#3b3f8f")   # elite chests: indigo body with gold trim
const GILD_DARK := Color("#272a66")

# ---------------------------------------------------------------- primitives

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	for v in [a, c, b, a, d, c]:   # Godot's front faces are clockwise: emit the counter-clockwise quad reversed
		st.set_color(col.srgb_to_linear())   # vertex colours are read as linear: convert the sRGB palette
		st.set_normal(n)
		st.add_vertex(v)

## Oriented box: `xf` places it, `half` are the half extents; the top face is lightened and the bottom darkened a touch.
static func _box(st: SurfaceTool, xf: Transform3D, half: Vector3, col: Color) -> void:
	var h := half
	var p := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	for i in 8:
		p[i] = xf * p[i]
	_quad(st, p[4], p[5], p[6], p[7], col)                       # front (+z)
	_quad(st, p[1], p[0], p[3], p[2], col.darkened(0.12))        # back
	_quad(st, p[0], p[4], p[7], p[3], col.darkened(0.08))        # left
	_quad(st, p[5], p[1], p[2], p[6], col.darkened(0.08))        # right
	_quad(st, p[7], p[6], p[2], p[3], col.lightened(0.18))       # top
	_quad(st, p[0], p[1], p[5], p[4], col.darkened(0.3))         # bottom

static func _at(pos: Vector3, rot := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot), pos)

static func _finish(st: SurfaceTool) -> ArrayMesh:
	return st.commit()

static func material(emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.7
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = Color(emission, emission, emission)
		m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	return m

# ---------------------------------------------------------------- chests

## A chest ~1.1 wide, 0.8 tall. `gilded` = elite drop (indigo + gold), else wood + iron bands. `open` tips the lid back
## and shows a glowing pile of coins.
static func chest(gilded := false, open := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := GILD_BODY if gilded else WOOD
	var dark := GILD_DARK if gilded else WOOD_DARK
	var trim := GOLD if gilded else IRON
	var w := 0.55
	var d := 0.36
	# base box + inner floor
	_box(st, _at(Vector3(0, 0.22, 0)), Vector3(w, 0.22, d), body)
	_box(st, _at(Vector3(-w * 0.55, 0.22, 0)), Vector3(0.07, 0.235, d + 0.02), trim)   # two bands
	_box(st, _at(Vector3(w * 0.55, 0.22, 0)), Vector3(0.07, 0.235, d + 0.02), trim)
	_box(st, _at(Vector3(0, 0.02, 0)), Vector3(w + 0.04, 0.04, d + 0.04), dark)        # plinth
	if open:
		_box(st, _at(Vector3(0, 0.46, 0)), Vector3(w - 0.07, 0.025, d - 0.07), Color("#ffe58a"))   # coins
		_box(st, _at(Vector3(-0.2, 0.5, 0.05), Vector3(0, 0.4, 0)), Vector3(0.12, 0.05, 0.1), GOLD)
		_box(st, _at(Vector3(0.18, 0.5, -0.04), Vector3(0, -0.5, 0)), Vector3(0.14, 0.06, 0.1), GOLD)
		_box(st, _at(Vector3(0.0, 0.52, 0.08), Vector3(0, 0.1, 0)), Vector3(0.1, 0.05, 0.08), Color("#fff1b0"))
		# lid tipped back about the rear top edge
		var hinge := Vector3(0, 0.44, -d)
		var rot := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-105.0), 0, 0)), hinge)
		_box(st, rot * _at(Vector3(0, 0.07, d)), Vector3(w, 0.07, d), body)
		_box(st, rot * _at(Vector3(-w * 0.55, 0.075, d)), Vector3(0.07, 0.085, d + 0.02), trim)
		_box(st, rot * _at(Vector3(w * 0.55, 0.075, d)), Vector3(0.07, 0.085, d + 0.02), trim)
	else:
		# domed lid: a wide slab plus a narrower cap, with the bands wrapped over
		_box(st, _at(Vector3(0, 0.51, 0)), Vector3(w, 0.07, d), body.lightened(0.05))
		_box(st, _at(Vector3(0, 0.62, 0)), Vector3(w - 0.07, 0.07, d - 0.06), body.lightened(0.08))
		_box(st, _at(Vector3(0, 0.72, 0)), Vector3(w - 0.16, 0.04, d - 0.16), body.lightened(0.12))
		_box(st, _at(Vector3(-w * 0.55, 0.58, 0)), Vector3(0.07, 0.16, d + 0.02), trim)
		_box(st, _at(Vector3(w * 0.55, 0.58, 0)), Vector3(0.07, 0.16, d + 0.02), trim)
		# lock plate on the front
		_box(st, _at(Vector3(0, 0.46, d + 0.015)), Vector3(0.1, 0.1, 0.03), GOLD if not gilded else Color("#ffe58a"))
		_box(st, _at(Vector3(0, 0.44, d + 0.04)), Vector3(0.03, 0.04, 0.02), dark)
	return _finish(st)

# ---------------------------------------------------------------- pickups

## Gold coin standing on its edge (a short 10-sided disc along Z), ~0.6 across.
static func coin() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	var r := 0.3
	var t := 0.06
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0) * r, sin(a0) * r, 0)
		var p1 := Vector3(cos(a1) * r, sin(a1) * r, 0)
		var zt := Vector3(0, 0, t)
		_tri(st, Vector3(0, 0, t), p0 + zt, p1 + zt, GOLD.lightened(0.2))       # front face
		_tri(st, Vector3(0, 0, -t), p1 - zt, p0 - zt, GOLD.lightened(0.1))      # back face
		_quad(st, p0 - zt, p1 - zt, p1 + zt, p0 + zt, GOLD_DARK)                # rim
		# raised centre mark on the front
		var q0 := Vector3(cos(a0) * r * 0.5, sin(a0) * r * 0.5, t)
		var q1 := Vector3(cos(a1) * r * 0.5, sin(a1) * r * 0.5, t)
		_tri(st, Vector3(0, 0, t + 0.025), q0 + Vector3(0, 0, 0.025), q1 + Vector3(0, 0, 0.025), GOLD)
	var mesh := _finish(st)
	return mesh

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	for v in [a, c, b]:
		st.set_color(col.srgb_to_linear())
		st.set_normal(n)
		st.add_vertex(v)

## Extrudes a 2D outline (x, y; counter-clockwise) into a slab `thick` deep along Z, centred on z = 0.
static func _extrude(st: SurfaceTool, outline: PackedVector2Array, thick: float, col: Color, side_col: Color) -> void:
	var tris := Geometry2D.triangulate_polygon(outline)
	var h := thick * 0.5
	for k in range(0, tris.size(), 3):
		var a := outline[tris[k]]
		var b := outline[tris[k + 1]]
		var c := outline[tris[k + 2]]
		var front := [Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(c.x, c.y, h)]
		_tri_oriented(st, front[0], front[1], front[2], Vector3.BACK, col)
		_tri_oriented(st, Vector3(a.x, a.y, -h), Vector3(b.x, b.y, -h), Vector3(c.x, c.y, -h), Vector3.FORWARD, col.darkened(0.25))
	for i in outline.size():
		var p := outline[i]
		var q := outline[(i + 1) % outline.size()]
		var out := Vector3(q.y - p.y, p.x - q.x, 0).normalized()
		_tri_oriented(st, Vector3(p.x, p.y, -h), Vector3(q.x, q.y, -h), Vector3(q.x, q.y, h), out, side_col)
		_tri_oriented(st, Vector3(p.x, p.y, -h), Vector3(q.x, q.y, h), Vector3(p.x, p.y, h), out, side_col)

## Triangle wound so its geometric normal agrees with `want`.
static func _tri_oriented(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, want: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.dot(want) < 0.0:
		var t := b
		b = c
		c = t
	_tri(st, a, b, c, col)

## Heart (food): a red slab with a pale highlight, ~0.7 wide.
static func heart() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := PackedVector2Array()
	var n := 20
	for i in n:
		var t := TAU * i / n
		# classic heart curve, y up
		var x := 16.0 * pow(sin(t), 3.0)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		pts.append(Vector2(x, y) * 0.021)
	if Geometry2D.is_polygon_clockwise(pts):
		pts.reverse()
	_extrude(st, pts, 0.2, Color("#ff4b6b"), Color("#b52244"))
	# glossy highlight on the front lobe
	_box(st, _at(Vector3(-0.15, 0.2, 0.1), Vector3(0, 0, 0.6)), Vector3(0.07, 0.035, 0.02), Color("#ffd1da"))
	return _finish(st)

## Horseshoe magnet, opening upward so it reads from the iso camera: red arc, white pole tips.
static func magnet() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 7
	var r := 0.3
	for i in segs:
		var ang := lerpf(-PI * 0.5, PI * 0.5, (i + 0.5) / segs)   # sweeps the bottom half of a ring centred at y = 0.35
		var c := Vector3(sin(ang) * r, 0.35 - cos(ang) * r, 0)
		_box(st, Transform3D(Basis.from_euler(Vector3(0, 0, ang)), c), Vector3(0.11, 0.075, 0.1), Color("#e23a3a"))
	# two straight legs rising from the arc ends, capped with white tips
	for sx in [-1.0, 1.0]:
		_box(st, _at(Vector3(sx * r, 0.5, 0)), Vector3(0.075, 0.1, 0.1), Color("#e23a3a"))
		_box(st, _at(Vector3(sx * r, 0.7, 0)), Vector3(0.08, 0.085, 0.105), Color("#f4f6ff"))
	return _finish(st)

## Round black bomb with a fuse and a hot spark.
static func bomb() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prof := [Vector2(0, -0.28), Vector2(0.17, -0.22), Vector2(0.27, -0.08), Vector2(0.3, 0.07), Vector2(0.24, 0.2),
		Vector2(0.11, 0.28), Vector2(0, 0.3)]
	var n := 8
	for k in prof.size() - 1:
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var p0: Vector2 = prof[k]
			var p1: Vector2 = prof[k + 1]
			var v00 := Vector3(cos(a0) * p0.x, p0.y + 0.3, sin(a0) * p0.x)
			var v10 := Vector3(cos(a1) * p0.x, p0.y + 0.3, sin(a1) * p0.x)
			var v01 := Vector3(cos(a0) * p1.x, p1.y + 0.3, sin(a0) * p1.x)
			var v11 := Vector3(cos(a1) * p1.x, p1.y + 0.3, sin(a1) * p1.x)
			var col := Color("#2b2d42").lightened(0.05 * k)
			_tri_oriented(st, v00, v10, v11, (v00 + v10 + v11) / 3.0 - Vector3(0, 0.3, 0), col)
			if p1.x > 0.0001:
				_tri_oriented(st, v00, v11, v01, (v00 + v11 + v01) / 3.0 - Vector3(0, 0.3, 0), col)
	_box(st, _at(Vector3(0, 0.66, 0)), Vector3(0.05, 0.07, 0.05), Color("#6d6f86"))      # neck
	_box(st, _at(Vector3(0.05, 0.78, 0), Vector3(0, 0, -0.5)), Vector3(0.025, 0.09, 0.025), Color("#c9a66b"))  # fuse
	_box(st, _at(Vector3(0.14, 0.9, 0), Vector3(0, 0.6, 0.4)), Vector3(0.07, 0.07, 0.07), Color("#ffb13b"))     # spark
	_box(st, _at(Vector3(-0.1, 0.5, 0.26), Vector3(0.2, 0, 0)), Vector3(0.06, 0.1, 0.02), Color("#7c7f9c"))     # shine
	return _finish(st)

## Ice crystal (freeze): a tall six-sided gem with a smaller one at its side, pale cyan.
static func ice() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_gem(st, Vector3(0, 0, 0), 0.24, 0.95, Color("#bff2ff"))
	_gem(st, Vector3(-0.27, 0, 0.05), 0.14, 0.55, Color("#8fdcff"))
	_gem(st, Vector3(0.25, 0, -0.04), 0.12, 0.45, Color("#a8e8ff"))
	return _finish(st)

static func _gem(st: SurfaceTool, base: Vector3, r: float, height: float, col: Color) -> void:
	var n := 6
	var top := base + Vector3(0, height, 0)
	var shoulder := height * 0.7
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var b0 := base + Vector3(cos(a0) * r, 0.02, sin(a0) * r)
		var b1 := base + Vector3(cos(a1) * r, 0.02, sin(a1) * r)
		var s0 := base + Vector3(cos(a0) * r, shoulder, sin(a0) * r)
		var s1 := base + Vector3(cos(a1) * r, shoulder, sin(a1) * r)
		var shade := col.darkened(0.12 * (i % 3))
		var out := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		_tri_oriented(st, b0, b1, s1, out, shade)
		_tri_oriented(st, b0, s1, s0, out, shade)
		_tri_oriented(st, s0, s1, top, out + Vector3(0, 0.6, 0), shade.lightened(0.15))
		_tri_oriented(st, base + Vector3(0, 0.02, 0), b1, b0, Vector3.DOWN, shade.darkened(0.3))

# ---------------------------------------------------------------- shrines and objective crystal (phase 5)

const STONE := Color("#8a8fa8")
const STONE_DARK := Color("#5d6280")
const MOSS := Color("#6f9a63")
const OBSIDIAN := Color("#3b2166")
const OBSIDIAN_DARK := Color("#221238")
const RUNE := Color("#c58bff")

## A double-ended crystal (bipyramid with a short waist): `up` above and `down` below the centre, radius `r`.
static func _bipyramid(st: SurfaceTool, c: Vector3, r: float, up: float, down: float, col: Color, sides := 6) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := c + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := c + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var out := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		var shade := col.darkened(0.1 * (i % 3))
		_tri_oriented(st, p0, p1, c + Vector3(0, up, 0), out + Vector3(0, 0.7, 0), shade.lightened(0.15))
		_tri_oriented(st, p1, p0, c - Vector3(0, down, 0), out - Vector3(0, 0.7, 0), shade.darkened(0.2))

## The stone of a charge shrine: a stepped round-ish base, a pedestal and four standing stones around it. About 2 wide,
## 1.3 tall. The crystal floats above it as a separate mesh (shrine_crystal) so it can glow, bob and dim.
static func shrine_stone() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, _at(Vector3(0, 0.07, 0)), Vector3(1.0, 0.07, 1.0), STONE_DARK)
	_box(st, _at(Vector3(0, 0.2, 0), Vector3(0, 0.4, 0)), Vector3(0.78, 0.07, 0.78), STONE)
	_box(st, _at(Vector3(0, 0.55, 0), Vector3(0, 0.2, 0)), Vector3(0.3, 0.3, 0.3), STONE)
	_box(st, _at(Vector3(0, 0.88, 0), Vector3(0, 0.2, 0)), Vector3(0.38, 0.05, 0.38), STONE.lightened(0.1))
	_box(st, _at(Vector3(0, 0.32, 0.31), Vector3(0, 0.2, 0)), Vector3(0.16, 0.05, 0.03), MOSS)
	for k in 4:
		var a := TAU * k / 4.0 + PI / 4.0
		var c := Vector3(cos(a) * 0.82, 0, sin(a) * 0.82)
		var h := 0.42 + 0.12 * (k % 2)
		_box(st, _at(c + Vector3(0, h, 0), Vector3(0.05 * (k - 1.5), -a, 0.04)), Vector3(0.11, h, 0.11), STONE_DARK)
		_box(st, _at(c + Vector3(0, h * 2.0 + 0.05, 0), Vector3(0, -a, 0)), Vector3(0.13, 0.04, 0.13), MOSS)
	return _finish(st)

## The floating crystal above a charge shrine (centred on the origin; the renderer places it ~1.45 up).
static func shrine_crystal() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bipyramid(st, Vector3.ZERO, 0.26, 0.5, 0.36, Color("#35cdb0"))
	return _finish(st)

## A dark purple obelisk for the curse shrines: a plinth, a tapering four-sided column with a pointed tip and glowing
## rune slits. About 1.2 wide at the foot, 2.6 tall.
static func obelisk() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, _at(Vector3(0, 0.08, 0)), Vector3(0.85, 0.08, 0.85), OBSIDIAN_DARK)
	_box(st, _at(Vector3(0, 0.22, 0), Vector3(0, 0.3, 0)), Vector3(0.62, 0.07, 0.62), OBSIDIAN)
	# the column: four stacked slabs getting thinner, then a pyramid cap
	var w := 0.4
	var y := 0.3
	for k in 4:
		var hh := 0.34
		var ww := w - k * 0.045
		_box(st, _at(Vector3(0, y + hh, 0), Vector3(0, 0.15 * k, 0)), Vector3(ww, hh, ww), OBSIDIAN.lightened(0.04 * k))
		y += hh * 2.0
	var top := Vector3(0, y + 0.55, 0)
	var rr := w - 4 * 0.045
	var corners := [Vector3(-rr, y, -rr), Vector3(rr, y, -rr), Vector3(rr, y, rr), Vector3(-rr, y, rr)]
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		_tri_oriented(st, a, b, top, (a + b) * 0.5 + Vector3(0, 0.5, 0), OBSIDIAN.lightened(0.18 + 0.05 * i))
	# glowing rune slits on the front faces
	for k in 3:
		_box(st, _at(Vector3(0, 0.75 + k * 0.55, 0.43 - k * 0.04)), Vector3(0.05, 0.12, 0.02), RUNE)
		_box(st, _at(Vector3(0.43 - k * 0.04, 0.9 + k * 0.5, 0)), Vector3(0.02, 0.1, 0.05), RUNE)
	return _finish(st)

## Small shards that orbit an obelisk (purple, emissive material in the renderer).
static func obelisk_shard() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bipyramid(st, Vector3.ZERO, 0.11, 0.24, 0.16, RUNE, 4)
	return _finish(st)

## The crystal of the defend objective: a tall faceted teal gem on a small stone plinth. About 1.2 wide, 2.4 tall.
static func objective_crystal() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bipyramid(st, Vector3.ZERO, 0.62, 1.15, 0.7, Color("#2fc9ae"), 6)
	_bipyramid(st, Vector3(0.55, -0.45, 0.2), 0.18, 0.5, 0.3, Color("#5fe0c8"), 5)
	_bipyramid(st, Vector3(-0.5, -0.5, -0.25), 0.15, 0.4, 0.25, Color("#48d6bc"), 5)
	return _finish(st)

## The plinth under the objective crystal.
static func objective_plinth() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, _at(Vector3(0, 0.07, 0)), Vector3(1.05, 0.07, 1.05), STONE_DARK)
	_box(st, _at(Vector3(0, 0.2, 0), Vector3(0, 0.4, 0)), Vector3(0.8, 0.07, 0.8), STONE)
	for k in 4:
		var a := TAU * k / 4.0 + PI / 4.0
		_box(st, _at(Vector3(cos(a) * 0.95, 0.22, sin(a) * 0.95), Vector3(0, -a, 0)), Vector3(0.1, 0.22, 0.1), Color("#e9c35a"))
	return _finish(st)
