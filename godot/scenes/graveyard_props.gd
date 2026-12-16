class_name GraveyardProps
extends RefCounted
## Procedural flat-shaded low-poly meshes for the Graveyard (presentation only), built on ParkProps.MeshB.
## Palette from ENVIRONMENT_GUIDE.md (Graveyard) and art/concepts/environment/graveyard_v1.png. Vertex colours are
## sRGB hexes: use a material with vertex_color_is_srgb. Origin of every prop is its ground contact point; props that
## face somewhere (crypt door, gate) face local +Z. Emissive lantern panes and the crypt crescent are separate
## "glow" meshes so one emissive material can drive them.

const GRASS := Color("#386561")
const GRASS_LIGHT := Color("#4a7a70")
const DIRT := Color("#65536A")
const BARK := Color("#6a4d62")
const BARK_DARK := Color("#4d3a56")
const STONE_LIT := Color("#9891B5")
const STONE_MID := Color("#7c74a0")
const STONE_SHADE := Color("#53496F")
const IRON := Color("#26273F")
const MOSS := Color("#568579")
const FOG := Color("#B9B0D8")
const GLOW := Color("#FFE296")
const BRAMBLE := Color("#2c4b4e")

const MeshB := ParkProps.MeshB

# --- builders ------------------------------------------------------------------------------------

## Box with an arbitrary orientation.
static func _bx(m: MeshB, c: Vector3, size: Vector3, basis: Basis, col: Color) -> void:
	var h := size * 0.5
	var p: Array[Vector3] = []
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				p.append(c + basis * Vector3(sx * h.x, sy * h.y, sz * h.z))
	var faces := [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
	for f in faces:
		m.quad_out(p[f[0]], p[f[1]], p[f[2]], p[f[3]], col, c)

static func _yaw(a: float) -> Basis:
	return Basis(Vector3.UP, a)

## Convex 2D profile (x, y) extruded along z in [z0, z1], then transformed by xf.
static func _prism(m: MeshB, prof: PackedVector2Array, z0: float, z1: float, col: Color, xf := Transform3D.IDENTITY) -> void:
	var n := prof.size()
	var c2 := Vector2.ZERO
	for p in prof:
		c2 += p
	c2 /= n
	var ref := xf * Vector3(c2.x, c2.y, (z0 + z1) * 0.5)
	var cf := xf * Vector3(c2.x, c2.y, z1)
	var cb := xf * Vector3(c2.x, c2.y, z0)
	for i in n:
		var p0 := prof[i]
		var p1 := prof[(i + 1) % n]
		var a0 := xf * Vector3(p0.x, p0.y, z0)
		var a1 := xf * Vector3(p1.x, p1.y, z0)
		var b0 := xf * Vector3(p0.x, p0.y, z1)
		var b1 := xf * Vector3(p1.x, p1.y, z1)
		m.tri_out(cf, b0, b1, col, ref)
		m.tri_out(cb, a0, a1, col, ref)
		m.quad_out(a0, a1, b1, b0, col, ref)

static func _arch_profile(w: float, h_side: float, segs: int, bottom := 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(Vector2(-w * 0.5, bottom))
	pts.append(Vector2(w * 0.5, bottom))
	for i in segs + 1:
		var a := PI * i / segs
		pts.append(Vector2(cos(a) * w * 0.5, h_side + sin(a) * w * 0.5))
	return pts

## Tapered prism between two points.
static func _limb(m: MeshB, a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: Color) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP)
	if u.length() < 0.05:
		u = d.cross(Vector3.RIGHT)
	u = u.normalized()
	var v := d.cross(u).normalized()
	var ref := (a + b) * 0.5
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		m.quad_out(a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1, col, ref)
		if r1 > 0.0:
			m.tri_out(b, b + d0 * r1, b + d1 * r1, col, ref)

static func _hash(i: float) -> float:
	return fposmod(sin(i * 91.7 + 13.1) * 43758.5453, 1.0)

# --- tombstones ----------------------------------------------------------------------------------

## Small rounded marker, ~1.0 tall.
static func stone_s() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	_bx(m, Vector3(0, 0.07, 0), Vector3(0.75, 0.14, 0.5), Basis.IDENTITY, MOSS.darkened(0.15))
	_prism(m, _arch_profile(0.56, 0.5, 4, 0.1), -0.11, 0.11, STONE_LIT)
	return m.build()

## Medium arched slab with an engraved panel, ~1.45 tall.
static func stone_m() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	_bx(m, Vector3(0, 0.08, 0), Vector3(1.0, 0.16, 0.55), Basis.IDENTITY, STONE_MID)
	_prism(m, _arch_profile(0.8, 0.75, 5, 0.12), -0.14, 0.14, STONE_LIT)
	_prism(m, _arch_profile(0.5, 0.75, 4, 0.5), 0.14, 0.17, STONE_MID)
	_bx(m, Vector3(0, 0.98, 0.17), Vector3(0.07, 0.3, 0.03), Basis.IDENTITY, STONE_SHADE)
	_bx(m, Vector3(0, 1.02, 0.17), Vector3(0.24, 0.07, 0.03), Basis.IDENTITY, STONE_SHADE)
	return m.build()

## Large ringed cross, ~2.1 tall.
static func stone_l() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	_bx(m, Vector3(0, 0.1, 0), Vector3(1.1, 0.2, 0.8), Basis.IDENTITY, STONE_MID)
	_bx(m, Vector3(0, 0.42, 0), Vector3(0.7, 0.45, 0.5), Basis.IDENTITY, STONE_LIT)
	_bx(m, Vector3(0, 1.1, 0), Vector3(0.28, 1.25, 0.24), Basis.IDENTITY, STONE_LIT)
	_bx(m, Vector3(0, 1.5, 0), Vector3(1.0, 0.26, 0.24), Basis.IDENTITY, STONE_LIT)
	for i in 8:
		var a := TAU * i / 8.0 + PI / 8.0
		var cen := Vector3(cos(a) * 0.4, 1.5 + sin(a) * 0.4, 0)
		_bx(m, cen, Vector3(0.34, 0.1, 0.2), Basis(Vector3.BACK, a + PI / 2.0), STONE_MID)
	return m.build()

# --- crypt / chapel / ruins ----------------------------------------------------------------------

## Crypt, 5.5 x 4 footprint (x width, z depth), door on +Z, ~3.4 tall with the pediment.
static func crypt() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	_bx(m, Vector3(0, 0.15, 0), Vector3(5.5, 0.3, 4.0), Basis.IDENTITY, STONE_SHADE)
	_bx(m, Vector3(0, 1.55, -0.35), Vector3(4.8, 2.5, 3.1), Basis.IDENTITY, STONE_LIT)
	# moss streak and side blocks
	_bx(m, Vector3(-2.0, 2.85, -0.35), Vector3(0.9, 0.2, 3.2), Basis.IDENTITY, MOSS)
	_bx(m, Vector3(-2.55, 0.65, 0.4), Vector3(0.5, 0.7, 1.2), Basis.IDENTITY, STONE_MID)
	_bx(m, Vector3(2.55, 0.5, -1.0), Vector3(0.55, 0.5, 0.9), Basis.IDENTITY, STONE_MID)
	# corner pilasters
	for sx in [-2.35, 2.35]:
		_bx(m, Vector3(sx, 1.55, 1.2), Vector3(0.45, 2.5, 0.35), Basis.IDENTITY, STONE_MID)
	# pediment (triangle) over the front, slightly proud
	var tri := PackedVector2Array([Vector2(-2.6, 2.8), Vector2(2.6, 2.8), Vector2(0, 3.7)])
	_prism(m, tri, -1.9, 1.45, STONE_MID)
	_bx(m, Vector3(0, 2.84, 0.0), Vector3(5.2, 0.12, 3.5), Basis.IDENTITY, STONE_SHADE)
	# door recess + lintel + steps
	_bx(m, Vector3(0, 0.95, 1.22), Vector3(1.4, 1.65, 0.1), Basis.IDENTITY, IRON)
	_bx(m, Vector3(0, 1.9, 1.28), Vector3(1.8, 0.22, 0.28), Basis.IDENTITY, STONE_MID)
	for k in 3:
		_bx(m, Vector3(0, 0.12 + k * 0.1 - 0.0, 1.75 - k * 0.0 + 0.0), Vector3(2.6 - k * 0.0, 0.22 + k * 0.0, 0.7 - k * 0.2), Basis.IDENTITY, STONE_LIT if k % 2 == 0 else STONE_MID)
	return m.build()

## Emissive crescent for the crypt pediment.
static func crypt_glow() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.0
	var z := 1.49
	var cen := Vector3(0, 3.18, z)
	var segs := 10
	var a0 := deg_to_rad(70.0)
	var a1 := deg_to_rad(290.0)
	for i in segs:
		var ta := lerpf(a0, a1, float(i) / segs)
		var tb := lerpf(a0, a1, float(i + 1) / segs)
		var th_a := 0.17 * cos((ta - PI) / (a1 - a0) * PI)
		var th_b := 0.17 * cos((tb - PI) / (a1 - a0) * PI)
		var pa := cen + Vector3(cos(ta), sin(ta), 0) * 0.4
		var pb := cen + Vector3(cos(tb), sin(tb), 0) * 0.4
		var qa := cen + Vector3(cos(ta), sin(ta), 0) * (0.4 - th_a)
		var qb := cen + Vector3(cos(tb), sin(tb), 0) * (0.4 - th_b)
		m.quad_out(pa, pb, qb, qa, GLOW, cen - Vector3(0, 0, 1))
	return m.build()

## A run of masonry along the x axis from -len/2 to +len/2 (courses of blocks, ragged top). `hfun` maps t in 0..1 to height.
static func wall_run(m: MeshB, a: Vector3, b: Vector3, thick: float, hfun: Callable, seed_i: int, col_a := STONE_LIT, col_b := STONE_MID) -> void:
	var dir := b - a
	var len := dir.length()
	var yaw := atan2(-dir.z, dir.x)
	var basis := _yaw(yaw)
	var cols := maxi(1, roundi(len / 1.1))
	var cw := len / cols
	for i in cols:
		var t := (i + 0.5) / cols
		var h: float = hfun.call(t)
		h *= 0.75 + 0.25 * _hash(seed_i * 7.0 + i)
		var courses := maxi(1, roundi(h / 0.62))
		var ch := h / courses
		var centre := a + dir * t
		for k in courses:
			var off := (_hash(seed_i * 3.0 + i * 5.0 + k) - 0.5) * 0.14
			var col := col_a if (i + k) % 3 != 0 else col_b
			if k == courses - 1 and _hash(i + seed_i * 1.3) > 0.7:
				col = MOSS.lerp(STONE_MID, 0.4)
			_bx(m, centre + Vector3(0, ch * (k + 0.5), 0) + basis * Vector3(off, 0, 0), Vector3(cw * 0.96, ch * 0.97, thick * (0.94 + 0.08 * _hash(k + i * 3.0))), basis, col)

## Broken wall section 4 long x 0.9 thick, ~1.6 tall at the high end, with fallen blocks (instanced as decor).
static func broken_wall() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	wall_run(m, Vector3(-2, 0, 0), Vector3(2, 0, 0), 0.9, func(t: float) -> float: return lerpf(1.7, 0.5, t * t), 3)
	_bx(m, Vector3(2.4, 0.2, 0.7), Vector3(0.7, 0.4, 0.5), _yaw(0.4), STONE_MID)
	_bx(m, Vector3(1.6, 0.15, -0.8), Vector3(0.5, 0.3, 0.4), _yaw(-0.5), STONE_LIT)
	return m.build()

## Ruin arch: two piers with a wedge-block arch; opening between pier centres is 4.0 (along local x), road runs along z.
static func arch() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	for s in [-1.0, 1.0]:
		_bx(m, Vector3(2.0 * s, 1.35, 0), Vector3(1.1, 2.7, 1.1), Basis.IDENTITY, STONE_LIT)
		_bx(m, Vector3(2.0 * s, 0.2, 0), Vector3(1.5, 0.4, 1.5), Basis.IDENTITY, STONE_SHADE)
	var r_in := 1.45
	var r_out := 2.2
	var n := 9
	for i in n:
		if i == 7 or i == 8:
			continue # the east shoulder has fallen
		var a0 := PI * i / n
		var a1 := PI * (i + 1) / n
		var prof := PackedVector2Array([
			Vector2(cos(a0) * r_in, sin(a0) * r_in), Vector2(cos(a0) * r_out, sin(a0) * r_out),
			Vector2(cos(a1) * r_out, sin(a1) * r_out), Vector2(cos(a1) * r_in, sin(a1) * r_in)])
		_prism(m, prof, -0.5, 0.5, STONE_LIT if i % 2 == 0 else STONE_MID, Transform3D(Basis.IDENTITY, Vector3(0, 2.7, 0)))
	_bx(m, Vector3(-1.7, 0.2, 1.3), Vector3(0.7, 0.4, 0.5), _yaw(0.5), STONE_MID)
	_bx(m, Vector3(1.9, 0.18, -1.4), Vector3(0.6, 0.35, 0.45), _yaw(-0.3), STONE_LIT)
	_bx(m, Vector3(1.0, 0.25, 1.1), Vector3(0.9, 0.5, 0.6), _yaw(0.9), STONE_MID)
	return m.build()

# --- the chapel ----------------------------------------------------------------------------------

## The ruined chapel as one mesh in world coordinates (map-local metres, y up). `walls` = [[x0, z0, x1, z1]] in world
## units, `thick` the wall thickness. Gable with a round window faces +Z (toward the spawn / camera).
static func chapel(walls: Array, thick: float, tower: Vector3, rect: Rect2) -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.045
	var cx := rect.get_center().x
	var cz := rect.get_center().y
	# floor: a dark bed with irregular flagstones (sizes, rotations and gaps vary), a few missing, some mossy
	var fx := rect.size.x - 2.2
	var fz := rect.size.y - 2.2
	_bx(m, Vector3(cx, 0.015, cz), Vector3(fx, 0.03, fz), Basis.IDENTITY, STONE_SHADE.darkened(0.35))
	for i in 46:
		var px := cx + (_hash(i * 3.1 + 0.5) - 0.5) * (fx - 1.4)
		var pz := cz + (_hash(i * 5.7 + 2.0) - 0.5) * (fz - 1.4)
		var w := 0.9 + 1.0 * _hash(i * 1.9 + 7.0)
		var d := 0.8 + 0.9 * _hash(i * 2.3 + 11.0)
		var tint := STONE_MID.lerp(STONE_SHADE, 0.15 + 0.6 * _hash(i * 3.3 + 1.0))
		if _hash(i * 9.1 + 4.0) > 0.82:
			tint = tint.lerp(MOSS, 0.45)
		_bx(m, Vector3(px, 0.035, pz), Vector3(w, 0.05, d), _yaw((_hash(i * 4.4 + 3.0) - 0.5) * 0.7), tint)
	var ci := 0
	var gable_c := Vector3.ZERO
	for w in walls:
		var a := Vector3(w[0], 0, w[1])
		var b := Vector3(w[2], 0, w[3])
		var is_south := absf(a.z - rect.end.y) < 0.1 and absf(b.z - rect.end.y) < 0.1
		var west_part := is_south and minf(a.x, b.x) < cx - 0.5
		var hf: Callable
		if west_part:
			# the gable (faces +Z, the camera): a tall pointed front with a ragged break on each shoulder
			var lo := minf(a.x, b.x)
			var hi := maxf(a.x, b.x)
			gable_c = Vector3((lo + hi) * 0.5, 0, a.z)
			hf = func(t: float) -> float:
				var u := absf(t - 0.5) * 2.0       # 0 at the peak, 1 at the ends
				var sh := 2.7 + 5.2 * (1.0 - u)                # straight roof pitch, apex ~7.9 m
				return sh - 0.12 * sin(t * 31.0 + ci) - 0.9 * smoothstep(0.62, 0.95, u) * maxf(0.0, sin(t * 13.0 + 1.0))
		elif is_south:
			hf = func(t: float) -> float: return lerpf(2.8, 1.3, t) + 0.25 * sin(t * 14.0)
		elif absf(a.z - rect.position.y) < 0.1 and absf(b.z - rect.position.y) < 0.1:
			hf = func(t: float) -> float: return 3.0 + 0.7 * sin(t * 6.0 + ci) + 0.25 * sin(t * 21.0)
		else:
			hf = func(t: float) -> float: return 2.6 + 0.7 * sin(t * 5.0 + ci * 2.0) + 0.25 * sin(t * 19.0)
		_slab(m, a, b, thick * 0.9, hf, 40 + ci)
		ci += 1
	# windows on the gable face: a round tracery window under the peak, two arched openings below it
	var face_z := rect.end.y + thick * 0.45 + 0.03
	var wc := Vector3(gable_c.x, 5.0, face_z)
	var circ := PackedVector2Array()
	for i in 16:
		circ.append(Vector2(cos(TAU * i / 16), sin(TAU * i / 16)) * 0.95)
	_prism(m, circ, 0.0, 0.05, IRON, Transform3D(Basis.IDENTITY, wc))
	for i in 12:
		var ang := TAU * i / 12.0
		_bx(m, wc + Vector3(cos(ang) * 1.07, sin(ang) * 1.07, 0.05), Vector3(0.4, 0.24, 0.16), Basis(Vector3.BACK, ang + PI / 2.0), STONE_LIT)
	_bx(m, wc + Vector3(0, 0, 0.07), Vector3(0.13, 1.9, 0.08), Basis.IDENTITY, STONE_MID)
	_bx(m, wc + Vector3(0, 0, 0.07), Vector3(1.9, 0.13, 0.08), Basis.IDENTITY, STONE_MID)
	for sx in [-2.6, 2.6]:
		var oc := Vector3(gable_c.x + sx, 0.0, face_z)
		_prism(m, _arch_profile(1.15, 1.2, 6, 0.9), 0.0, 0.06, STONE_LIT, Transform3D(Basis.IDENTITY, oc + Vector3(0, 0, 0.0)))
		_prism(m, _arch_profile(0.8, 1.2, 6, 0.9), 0.0, 0.09, IRON, Transform3D(Basis.IDENTITY, oc + Vector3(0, 0, 0.02)))
	# door arch (south door gap): two piers + a wedge arch
	var dc := Vector3(rect.position.x + 13.0, 0, rect.end.y)
	for s in [-1.0, 1.0]:
		_bx(m, dc + Vector3(2.1 * s, 1.7, 0), Vector3(0.9, 3.4, thick * 0.98), Basis.IDENTITY, STONE_LIT)
	for i in 6:
		var a0 := PI * i / 6.0
		var a1 := PI * (i + 1) / 6.0
		var prof := PackedVector2Array([
			Vector2(cos(a0) * 1.65, sin(a0) * 1.65), Vector2(cos(a0) * 2.3, sin(a0) * 2.3),
			Vector2(cos(a1) * 2.3, sin(a1) * 2.3), Vector2(cos(a1) * 1.65, sin(a1) * 1.65)])
		_prism(m, prof, -thick * 0.45, thick * 0.45, STONE_LIT if i % 2 == 0 else STONE_MID, Transform3D(Basis.IDENTITY, dc + Vector3(0, 3.4, 0)))
	# tower stump: one ragged round shell (outer + inner face, broken rim)
	var tc := Vector3(tower.x, 0, tower.y)
	var segs := 14
	var rad := tower.z
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var h0 := 3.0 + 2.6 * _hash(i * 1.7 + 0.3)
		var h1 := 3.0 + 2.6 * _hash((i + 1) % segs * 1.7 + 0.3)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var ref := tc + (d0 + d1) * 0.5 * (rad - 0.45) + Vector3(0, 1.0, 0)
		var col := STONE_LIT if i % 3 != 0 else STONE_MID
		m.quad_out(tc + d0 * rad, tc + d1 * rad, tc + d1 * rad + Vector3(0, h1, 0), tc + d0 * rad + Vector3(0, h0, 0), col, ref)
		m.quad_out(tc + d0 * (rad - 0.9), tc + d1 * (rad - 0.9), tc + d1 * (rad - 0.9) + Vector3(0, h1, 0), tc + d0 * (rad - 0.9) + Vector3(0, h0, 0), STONE_MID, ref)
		m.quad_out(tc + d0 * rad + Vector3(0, h0, 0), tc + d1 * rad + Vector3(0, h1, 0), tc + d1 * (rad - 0.9) + Vector3(0, h1, 0), tc + d0 * (rad - 0.9) + Vector3(0, h0, 0), STONE_LIT, ref)
	# rubble and a toppled slab inside
	for i in 9:
		var rx := rect.position.x + 3.0 + _hash(i * 2.3) * (rect.size.x - 6.0)
		var rz := rect.position.y + 3.0 + _hash(i * 4.1 + 1.0) * (rect.size.y - 6.0)
		var s := 0.35 + 0.3 * _hash(i * 6.7)
		_bx(m, Vector3(rx, s * 0.4, rz), Vector3(s * 1.4, s * 0.8, s), _yaw(_hash(i) * TAU), STONE_MID if i % 2 == 0 else STONE_LIT)
	_bx(m, Vector3(cx + 1.0, 0.18, cz - 1.0), Vector3(2.6, 0.3, 1.2), _yaw(0.5), STONE_LIT)
	return m.build()

## A solid wall slab from a to b with a ragged top line (height `hfun(t)`, t along the run), built as stone courses
## (horizontal bands of alternating tone, a mossy cap here and there) rather than a stack of separate blocks.
static func _slab(m: MeshB, a: Vector3, b: Vector3, thick: float, hfun: Callable, seed_i: int) -> void:
	var dir := b - a
	var length := dir.length()
	var basis := _yaw(atan2(-dir.z, dir.x))
	var n := maxi(3, roundi(length / 0.8))
	var hs: Array[float] = []
	for i in n + 1:
		hs.append(maxf(0.5, float(hfun.call(float(i) / n))) * (0.93 + 0.14 * _hash(seed_i * 5.0 + i)))
	hs[0] = hs[0] * 0.92
	var half := thick * 0.5
	var mid := a + dir * 0.5 + Vector3(0, 1.0, 0)
	var course := 0.62
	var kmax := 0
	for h in hs:
		kmax = maxi(kmax, int(ceil(h / course)))
	for i in n:
		var x0 := length * i / n
		var x1 := length * (i + 1) / n
		for k in kmax:
			var y0 := k * course
			var y1 := (k + 1) * course
			var t0 := minf(y1, hs[i])
			var t1 := minf(y1, hs[i + 1])
			if hs[i] <= y0 and hs[i + 1] <= y0:
				continue
			t0 = maxf(t0, y0)
			t1 = maxf(t1, y0)
			var col := STONE_LIT.lerp(STONE_MID, 0.22 * float(k % 2) + 0.12 * _hash(seed_i * 2.3 + i * 0.37))
			if _hash(seed_i * 1.7 + i * 3.0 + k) > 0.93:
				col = STONE_MID.lerp(MOSS, 0.45)
			if k == 0:
				col = col.lerp(STONE_SHADE, 0.25)
			for zs in [-half, half]:
				var pa := a + basis * Vector3(x0, y0, zs)
				var pb := a + basis * Vector3(x1, y0, zs)
				var pc := a + basis * Vector3(x1, t1, zs)
				var pd := a + basis * Vector3(x0, t0, zs)
				m.quad_out(pa, pb, pc, pd, col, mid)
		# ragged top face
		var top_col := STONE_LIT.lerp(STONE_MID, _hash(seed_i + i * 2.0)) 
		m.quad_out(a + basis * Vector3(x0, hs[i], -half), a + basis * Vector3(x1, hs[i + 1], -half),
			a + basis * Vector3(x1, hs[i + 1], half), a + basis * Vector3(x0, hs[i], half), top_col, mid - Vector3(0, 5, 0))
	for e in [0, 1]:
		var x := 0.0 if e == 0 else length
		var h: float = hs[0] if e == 0 else hs[n]
		m.quad_out(a + basis * Vector3(x, 0, -half), a + basis * Vector3(x, 0, half), a + basis * Vector3(x, h, half),
			a + basis * Vector3(x, h, -half), STONE_MID, mid)

# --- fences, gate, lanterns ----------------------------------------------------------------------

## Iron fence panel 2.0 long along x, ~1.4 tall.
static func fence() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.03
	_bx(m, Vector3(0, 0.1, 0), Vector3(2.0, 0.2, 0.3), Basis.IDENTITY, STONE_SHADE)
	for y in [0.45, 1.05]:
		_bx(m, Vector3(0, y, 0), Vector3(2.0, 0.07, 0.07), Basis.IDENTITY, IRON)
	for i in 7:
		var x := -0.9 + i * 0.3
		_bx(m, Vector3(x, 0.72, 0), Vector3(0.065, 1.05, 0.065), Basis.IDENTITY, IRON)
		m.cone(Vector3(x, 1.24, 0), 0.06, 0.0, 0.22, 4, IRON)
	return m.build()

## Stone pier with a cap, 2.4 tall.
static func pier() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	_bx(m, Vector3(0, 0.2, 0), Vector3(0.9, 0.4, 0.9), Basis.IDENTITY, STONE_SHADE)
	_bx(m, Vector3(0, 1.3, 0), Vector3(0.7, 1.8, 0.7), Basis.IDENTITY, STONE_LIT)
	_bx(m, Vector3(0, 2.25, 0), Vector3(0.95, 0.16, 0.95), Basis.IDENTITY, STONE_MID)
	m.cone(Vector3(0, 2.33, 0), 0.62, 0.0, 0.5, 4, STONE_LIT, PI / 4.0)
	return m.build()

## Double gate: opening 4.4 wide between two piers (x = +-2.6), gate leaves open to ~half. Faces +Z. ~3.6 tall.
static func gate() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.04
	for s in [-1.0, 1.0]:
		_bx(m, Vector3(2.6 * s, 0.25, 0), Vector3(1.4, 0.5, 1.4), Basis.IDENTITY, STONE_SHADE)
		_bx(m, Vector3(2.6 * s, 1.6, 0), Vector3(1.0, 2.2, 1.0), Basis.IDENTITY, STONE_LIT)
		_bx(m, Vector3(2.6 * s, 2.8, 0), Vector3(1.3, 0.2, 1.3), Basis.IDENTITY, STONE_MID)
		m.cone(Vector3(2.6 * s, 2.9, 0), 0.9, 0.0, 0.7, 4, STONE_LIT, PI / 4.0)
		# lantern frame on the pier (glow in gate_glow)
		_bx(m, Vector3(2.6 * s, 2.15, 0.62), Vector3(0.5, 0.1, 0.3), Basis.IDENTITY, IRON)
	# leaves (arched pickets), each 1.7 wide, hinged near the piers, swung open a little
	for s in [-1.0, 1.0]:
		var hinge := Vector3(1.95 * s, 0, 0.0)
		var basis := _yaw(s * -0.5)
		for i in 7:
			var u := i / 6.0
			var x: float = u * 1.6 * -s
			var hgt := 2.2 + 0.5 * sin(u * PI) + 0.25 * (1.0 - u)
			_bx(m, hinge + basis * Vector3(x, hgt * 0.5, 0), Vector3(0.07, hgt, 0.07), basis, IRON)
			m.cone(hinge + basis * Vector3(x, hgt, 0), 0.07, 0.0, 0.25, 4, IRON)
		for y in [0.4, 1.2, 2.0]:
			_bx(m, hinge + basis * Vector3(-s * 0.8, y, 0), Vector3(1.7, 0.08, 0.08), basis, IRON)
	return m.build()

static func gate_glow() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.0
	for s in [-1.0, 1.0]:
		_bx(m, Vector3(2.6 * s, 2.48, 0.62), Vector3(0.38, 0.5, 0.26), Basis.IDENTITY, GLOW)
	return m.build()

## Tall lantern post, ~2.9 tall (pane in lantern_glow).
static func lantern() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.04
	_bx(m, Vector3(0, 0.2, 0), Vector3(0.75, 0.4, 0.75), Basis.IDENTITY, STONE_SHADE)
	_bx(m, Vector3(0, 1.2, 0), Vector3(0.4, 1.6, 0.4), Basis.IDENTITY, STONE_LIT)
	_bx(m, Vector3(0, 2.05, 0), Vector3(0.62, 0.12, 0.62), Basis.IDENTITY, STONE_MID)
	for sx in [-0.24, 0.24]:
		for sz in [-0.24, 0.24]:
			_bx(m, Vector3(sx, 2.4, sz), Vector3(0.06, 0.6, 0.06), Basis.IDENTITY, IRON)
	_bx(m, Vector3(0, 2.74, 0), Vector3(0.64, 0.08, 0.64), Basis.IDENTITY, IRON)
	m.cone(Vector3(0, 2.78, 0), 0.5, 0.0, 0.34, 4, STONE_MID, PI / 4.0)
	return m.build()

static func lantern_glow() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.0
	_bx(m, Vector3(0, 2.4, 0), Vector3(0.38, 0.52, 0.38), Basis.IDENTITY, GLOW)
	return m.build()

## Short lantern (beside crypt doors), ~1.2 tall.
static func lantern_short() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.04
	_bx(m, Vector3(0, 0.15, 0), Vector3(0.6, 0.3, 0.6), Basis.IDENTITY, STONE_SHADE)
	_bx(m, Vector3(0, 0.4, 0), Vector3(0.5, 0.2, 0.5), Basis.IDENTITY, STONE_LIT)
	for sx in [-0.2, 0.2]:
		for sz in [-0.2, 0.2]:
			_bx(m, Vector3(sx, 0.78, sz), Vector3(0.05, 0.5, 0.05), Basis.IDENTITY, IRON)
	_bx(m, Vector3(0, 1.06, 0), Vector3(0.5, 0.07, 0.5), Basis.IDENTITY, IRON)
	m.cone(Vector3(0, 1.1, 0), 0.4, 0.0, 0.25, 4, STONE_MID, PI / 4.0)
	return m.build()

static func lantern_short_glow() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.0
	_bx(m, Vector3(0, 0.78, 0), Vector3(0.32, 0.46, 0.32), Basis.IDENTITY, GLOW)
	return m.build()

# --- trees, graves, ground clutter ---------------------------------------------------------------

static func _branch(m: MeshB, p: Vector3, d: Vector3, len: float, r: float, depth: int, k: int) -> void:
	var e := p + d * len
	_limb(m, p, e, r, r * 0.62, 5, BARK if depth % 2 == 0 else BARK_DARK)
	if depth == 0:
		return
	var side := d.cross(Vector3.UP)
	if side.length() < 0.1:
		side = Vector3.RIGHT
	side = side.normalized()
	var up2 := d.cross(side).normalized()
	var n := 3 if depth >= 3 and k == 0 else 2
	for i in n:
		var az := TAU * (i / float(n)) + _hash(k * 3.0 + i) * 2.4
		var spread := 0.75 + 0.35 * _hash(k * 5.0 + i * 2.0)
		var nd := (d + (side * cos(az) + up2 * sin(az)) * spread + Vector3.UP * 0.35).normalized()
		_branch(m, e - d * len * 0.08, nd, len * (0.72 + 0.1 * _hash(k + i)), r * 0.62, depth - 1, k * 3 + i + 1)

## Large forked dead tree, ~5.5 tall.
static func tree_l() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.07
	m.cone(Vector3.ZERO, 0.95, 0.5, 0.5, 7, BARK_DARK)
	_branch(m, Vector3(0, 0.3, 0), Vector3(0.05, 1, 0.02).normalized(), 1.7, 0.46, 3, 0)
	_branch(m, Vector3(0, 0.3, 0), Vector3(-0.5, 0.9, 0.3).normalized(), 1.5, 0.3, 2, 7)
	return m.build()

## Medium dead tree, ~3.6 tall (also the cheap rim tree).
static func tree_m() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.07
	m.cone(Vector3.ZERO, 0.6, 0.32, 0.35, 6, BARK_DARK)
	_branch(m, Vector3(0, 0.2, 0), Vector3(-0.08, 1, 0.05).normalized(), 1.25, 0.3, 2, 11)
	return m.build()

## Thorny dark bramble thicket for the rim, ~1.1 tall.
static func bramble() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.09
	m.blob(Vector3(0, 0.45, 0), Vector3(1.1, 0.6, 1.0), BRAMBLE, 0.2, 31, 0)
	m.blob(Vector3(0.7, 0.3, 0.3), Vector3(0.6, 0.4, 0.6), BRAMBLE.lightened(0.08), 0.2, 32, 0)
	for i in 4:
		var a := i * 1.9 + 0.5
		_limb(m, Vector3(cos(a) * 0.3, 0.5, sin(a) * 0.3), Vector3(cos(a) * 1.0, 1.35, sin(a) * 1.0), 0.05, 0.0, 4, BARK_DARK)
	return m.build()

## Open grave 3.6 x 1.6 (x, z): dark pit with a low stone lip and a dirt mound at +x. Sits on the mud.
static func grave() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.05
	_bx(m, Vector3(0, 0.06, 0), Vector3(3.6, 0.04, 1.6), Basis.IDENTITY, Color("#1a1a2e"))
	_bx(m, Vector3(0, 0.07, 0.84), Vector3(3.8, 0.12, 0.14), Basis.IDENTITY, STONE_MID)
	_bx(m, Vector3(0, 0.07, -0.84), Vector3(3.8, 0.12, 0.14), Basis.IDENTITY, STONE_MID)
	m.blob(Vector3(2.5, 0.2, -0.2), Vector3(1.0, 0.55, 0.8), DIRT.lightened(0.08), 0.18, 41, 1)
	return m.build()

## Teal grass tuft: crossed blades (double-sided material).
static func tuft() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.1
	var cols := [MOSS, GRASS_LIGHT, GRASS.lightened(0.1)]
	for k in 3:
		var a := k * 2.1 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var hgt := 0.45 + 0.14 * k
		var lean := d * (0.12 + 0.05 * k)
		var base := d * 0.07
		m.tri_out(base - side * 0.1, base + side * 0.1, base + lean + Vector3(0, hgt, 0), cols[k], base + Vector3(0, 0.2, 0) + side * 5.0)
		m.tri_out(base - side * 0.1, base + side * 0.1, base + lean + Vector3(0, hgt, 0), cols[k], base + Vector3(0, 0.2, 0) - side * 5.0)
	return m.build()

## Flat flush cobble stone (path scatter).
static func cobble() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.06
	m.cone(Vector3.ZERO, 0.5, 0.42, 0.07, 7, STONE_LIT, 0.3)
	return m.build()

## Mossy block cluster (decor rubble).
static func rubble() -> ArrayMesh:
	var m := MeshB.new()
	m.facet = 0.07
	_bx(m, Vector3(0, 0.25, 0), Vector3(0.9, 0.5, 0.7), _yaw(0.3), STONE_MID)
	_bx(m, Vector3(0.7, 0.17, 0.3), Vector3(0.55, 0.34, 0.45), _yaw(-0.4), STONE_LIT)
	_bx(m, Vector3(-0.1, 0.55, 0.05), Vector3(0.6, 0.12, 0.5), _yaw(0.3), MOSS)
	return m.build()

## Flat quad on the ground (1 x 1, UV 0..1) used for fog wisps and lantern pools.
static func flat_quad() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
