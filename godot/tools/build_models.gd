extends SceneTree
## Bakes the procedural low-poly character models into res://models/.
## Run: godot --headless --path godot --script res://tools/build_models.gd
##
## CONVENTIONS
##  - Origin sits at the feet (ground contact, centre of the footprint). +Y up.
##  - FORWARD is -Z (Godot's Node3D forward). Face a heading with rotation.y = atan2(-dir.x, -dir.z).
##  - Vertex colours are sRGB hexes from the model sheets; UV.x = emission mask (eyes, flame, V...).
##  - Materials: res://models/model_vc.tres (normal) and model_vc_elite.tres (pink rim).
##  - MultiMesh instance colour: white = natural, alpha = 1 - hit_flash. See model_vc.gdshader.
##  - Wizards are baked at scale 1.0 (kiln used to be 0.9). Heights: orbit ~1.1 (hat tip), kiln ~1.15 (flame),
##    rime ~1.26 (spikes), clover ~1.0. Part pivots/names are unchanged; Orbit's Hat mesh is baked tilted 16 deg
##    back around its pivot (so the face stays visible from the 50 deg game camera) - do NOT reset its rotation.
##  - Hands (Orbit HandL/HandR) rest on the sleeve stubs that are part of Body; if you animate them keep them
##    within ~0.05 of their rest position or they will look detached again.
##  - Ivory/teal/coral are baked a touch darker/greener/deeper than the sheet hex where the lit render drifts
##    (kiln helmet, clover poncho + teal, kiln flame #F4694D). Everything else is the sheet hex.
##  - Rocks (brute, boss, ghoul) use MB.rock(): hash-jittered faceted ellipsoids. Tool scripts: models/build.sh
##    rebuilds everything, models/compare.py writes shots/compare_<name>.png (sheet crop vs render).
## OUTPUT
##  enemies : imp, ghoul, brute, caster, charger, brute_boss  -> <name>.mesh.res (ONE surface, ONE material)
##  elite   : elite_crown.mesh.res (separate floating crown; the rim glow is the elite material)
##  wizards : wizard_orbit / kiln / rime / clover .tscn (separate hat, staff... nodes)
##  manifest.json : tri counts, heights, crown anchor heights

const OUT := "res://models/"
const SQ2 := 1.41421356

# ---------------------------------------------------------------- palettes (sheets)
var PURPLE := H("#7654D8"); var BLUE_O := H("#3653AC"); var CYAN := H("#53ECFF"); var NAVY := H("#202340")
var K_BLUE := H("#294EB3"); var K_IVORY := H("#FFF1D5"); var K_CORAL := H("#FF8064"); var K_ICE := H("#63DFFF")
var R_ICE := H("#75DFFF"); var R_SNOW := H("#E5FFFF"); var R_MID := H("#447ACE"); var R_DEEP := H("#203467")
var C_TEAL := H("#26B4AC"); var C_IVORY := H("#FFF1D5"); var C_LILAC := H("#BA96FF"); var C_DEEP := H("#18435B")
var I_DARK := H("#40364E"); var I_MAUVE := H("#836078"); var I_CORAL := H("#FF6551"); var I_YEL := H("#FFBE62")
var G_SKIN := H("#946F91"); var G_CLOTH := H("#52445F"); var G_DEEP := H("#302941"); var G_GLOW := H("#FF7059")
var B_DARK := H("#514960"); var B_LIGHT := H("#827487"); var B_ORANGE := H("#FF854A"); var B_DEEP := H("#302941")
var Q_ROBE := H("#532D61"); var Q_LIGHT := H("#96619A"); var Q_RED := H("#FF5235"); var Q_ORG := H("#FFA650")
var X_BODY := H("#853D59"); var X_DARK := H("#482E48"); var X_STRIPE := H("#FF6652"); var X_CREAM := H("#FFE1AF")
var E_PINK := H("#FF46AC")
var SKIN := H("#F2C9A5"); var WOOD := H("#6B4033")

static func H(s: String) -> Color:
	return Color.html(s)

static func dk(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f, 1.0)

static func lt(c: Color, f: float) -> Color:
	return c.lerp(Color.WHITE, f)

# ---------------------------------------------------------------- mesh builder
class MB:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var xf := Transform3D.IDENTITY
	var jitter := 0.045

	## Sets the transform applied to the following primitives (position, euler degrees, scale).
	func T(pos := Vector3.ZERO, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> void:
		xf = Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)) * Basis.from_scale(scl), pos)

	func reset() -> void:
		xf = Transform3D.IDENTITY

	func tris() -> int:
		return verts.size() / 3

	func _col(col: Variant, i: int, k: int) -> Color:
		if col is Callable:
			return col.call(i, k)
		if col is Array:
			return col[mini(i, col.size() - 1)]
		return col

	func _tri(a: Vector3, b: Vector3, c: Vector3, hint: Vector3, color: Color, emit: float) -> void:
		a = xf * a
		b = xf * b
		c = xf * c
		hint = xf.basis * hint
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-9:
			return
		n = n.normalized()
		if n.dot(hint) < 0.0:
			n = -n
		# Godot front faces are clockwise: flip when the winding is CCW seen from outside.
		if (b - a).cross(c - a).dot(n) > 0.0:
			var t := b
			b = c
			c = t
		if emit <= 0.0:
			var h := sin(n.dot(Vector3(12.9898, 78.233, 37.719))) * 43758.5453
			h = h - floor(h)
			var f := 1.0 + (h - 0.5) * 2.0 * jitter
			color = Color(color.r * f, color.g * f, color.b * f, 1.0)
		for p in [a, b, c]:
			verts.append(p)
			norms.append(n)
			cols.append(color)
			uvs.append(Vector2(emit, 0.0))

	## General swept ring tube. path: Array[Vector3]; radii: Array of float or Vector2(side, up).
	## col: Color | Array(per segment) | Callable(segment, side) -> Color.
	## Side 0 faces `ref` (default forward -Z); vertices sit at angle (k-0.5)*step.
	func tube(path: Array, radii: Array, sides: int, col: Variant, ref := Vector3(0, 0, -1), emit := 0.0, cap_start := true, cap_end := true) -> void:
		var n := path.size()
		var rings: Array = []
		for i in n:
			var t: Vector3 = (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
			var u: Vector3 = ref - t * ref.dot(t)
			if u.length() < 0.05:
				u = Vector3.RIGHT - t * Vector3.RIGHT.dot(t)
			u = u.normalized()
			var s: Vector3 = u.cross(t)
			var rr: Variant = radii[i]
			var r: Vector2 = rr if rr is Vector2 else Vector2(rr, rr)
			var pts: Array = []
			for k in sides:
				var a := (float(k) - 0.5) * TAU / sides
				pts.append(path[i] + s * (r.x * sin(a)) + u * (r.y * cos(a)))
			rings.append(pts)
		for i in n - 1:
			var mid: Vector3 = (path[i] + path[i + 1]) * 0.5
			for k in sides:
				var k2 := (k + 1) % sides
				var p00: Vector3 = rings[i][k]
				var p01: Vector3 = rings[i][k2]
				var p10: Vector3 = rings[i + 1][k]
				var p11: Vector3 = rings[i + 1][k2]
				var hint := (p00 + p01 + p10 + p11) * 0.25 - mid
				var c := _col(col, i, k)
				_tri(p00, p01, p11, hint, c, emit)
				_tri(p00, p11, p10, hint, c, emit)
		var r0: Vector2 = Vector2(radii[0], radii[0]) if not (radii[0] is Vector2) else radii[0]
		var r1: Vector2 = Vector2(radii[n - 1], radii[n - 1]) if not (radii[n - 1] is Vector2) else radii[n - 1]
		if cap_start and r0.x > 0.001:
			for k in sides:
				_tri(path[0], rings[0][k], rings[0][(k + 1) % sides], path[0] - path[1], _col(col, 0, 0), emit)
		if cap_end and r1.x > 0.001:
			for k in sides:
				_tri(path[n - 1], rings[n - 1][k], rings[n - 1][(k + 1) % sides], path[n - 1] - path[n - 2], _col(col, n - 2, 0), emit)

	## Box (4-sided tube). taper scales the top face (x, z).
	func box(c: Vector3, size: Vector3, col: Variant, emit := 0.0, taper := Vector2.ONE, cap_bottom := true, cap_top := true) -> void:
		var rx := size.x * 0.5 * 1.41421356
		var rz := size.z * 0.5 * 1.41421356
		tube([c - Vector3(0, size.y * 0.5, 0), c + Vector3(0, size.y * 0.5, 0)],
			[Vector2(rx, rz), Vector2(rx * taper.x, rz * taper.y)], 4, col, Vector3(0, 0, -1), emit, cap_bottom, cap_top)

	## Faceted ellipsoid.
	func sphere(c: Vector3, r: Vector3, sides: int, rings: int, col: Variant, emit := 0.0) -> void:
		var path: Array = []
		var radii: Array = []
		for j in rings + 1:
			var ph := PI * j / rings
			path.append(c + Vector3(0, -cos(ph) * r.y, 0))
			radii.append(Vector2(sin(ph) * r.x, sin(ph) * r.z))
		tube(path, radii, sides, col, Vector3(0, 0, -1), emit)

	## Bipyramid crystal around centre c, axis up.
	func crystal(c: Vector3, r: float, h_low: float, h_up: float, sides: int, col: Variant, emit := 0.0) -> void:
		tube([c - Vector3(0, h_low, 0), c, c + Vector3(0, h_up, 0)], [0.0, r, 0.0], sides, col, Vector3(0, 0, -1), emit)

	## Single-cone (pointed) tube from base to tip.
	func cone(base: Vector3, tip: Vector3, r: float, sides: int, col: Variant, emit := 0.0) -> void:
		tube([base, tip], [r, 0.0], sides, col, Vector3(0, 0, -1), emit)

	## Irregular faceted rock: an ellipsoid whose ring vertices are pushed in/out by a deterministic hash.
	## sides/rings control the facet count; `rough` is the radial jitter (0.15-0.25 reads as hewn stone).
	func rock(c: Vector3, r: Vector3, col: Variant, seed := 0, sides := 6, rings := 3, rough := 0.18, emit := 0.0) -> void:
		var rows: Array = []
		for j in rings + 1:
			var ph := PI * j / rings
			var row: Array = []
			var cnt := 1 if (j == 0 or j == rings) else sides
			for k in cnt:
				var a := TAU * k / sides + (j % 2) * 0.45
				var h := sin(float(j) * 12.9898 + float(k) * 78.233 + float(seed) * 37.719) * 43758.5453
				var n: float = (h - floor(h)) * 2.0 - 1.0
				var sc: float = 1.0 + rough * n
				var pole := 0.8 if cnt == 1 else 1.0   # flatten the poles so rocks read blocky, not spiky
				row.append(c + Vector3(sin(ph) * cos(a) * r.x, -cos(ph) * r.y * pole, sin(ph) * sin(a) * r.z) * sc)
			rows.append(row)
		for j in rings:
			var top: Array = rows[j]
			var bot: Array = rows[j + 1]
			for k in sides:
				var k2 := (k + 1) % sides
				if j == 0:
					_tri(top[0], bot[k], bot[k2], (top[0] + bot[k] + bot[k2]) / 3.0 - c, _col(col, j, k), emit)
				elif j == rings - 1:
					_tri(top[k], top[k2], bot[0], (top[k] + top[k2] + bot[0]) / 3.0 - c, _col(col, j, k), emit)
				else:
					var h2: Vector3 = (top[k] + top[k2] + bot[k] + bot[k2]) * 0.25 - c
					_tri(top[k], top[k2], bot[k2], h2, _col(col, j, k), emit)
					_tri(top[k], bot[k2], bot[k], h2, _col(col, j, k), emit)

	func to_mesh(mat: Material, pivot := Vector3.ZERO, scl := 1.0) -> ArrayMesh:
		var v := PackedVector3Array()
		for p in verts:
			v.append((p - pivot) * scl)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		m.surface_set_material(0, mat)
		return m

# ---------------------------------------------------------------- driver
var _mat: ShaderMaterial
var _manifest := {}

func _init() -> void:
	_mat = _save_material("model_vc.tres", 0.0)
	_save_material("model_vc_elite.tres", 0.6)

	_save_enemy("imp", _imp(), 0.62)
	_save_enemy("ghoul", _ghoul(), 0.9)
	_save_enemy("brute", _brute(false), 1.6)
	_save_enemy("caster", _caster(), 1.0)
	_save_enemy("charger", _charger(), 1.2)
	_save_enemy("brute_boss", _brute(true), 2.6)
	_save_enemy("elite_crown", _crown(), 0.0)

	_save_wizard("orbit", _wiz_orbit(), 1.0)
	_save_wizard("kiln", _wiz_kiln(), 1.0)
	_save_wizard("rime", _wiz_rime(), 1.0)
	_save_wizard("clover", _wiz_clover(), 1.0)

	var f := FileAccess.open(OUT + "manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_manifest, "\t"))
	f.close()
	print("models built: ", _manifest.keys())
	quit()

func _save_material(file: String, rim: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(OUT + "model_vc.gdshader")
	m.set_shader_parameter("rim_strength", rim)
	ResourceSaver.save(m, OUT + file, ResourceSaver.FLAG_CHANGE_PATH)
	return m

func _save_enemy(nm: String, b: MB, target_h: float) -> void:
	var mesh := b.to_mesh(_mat)
	ResourceSaver.save(mesh, OUT + nm + ".mesh.res")
	var bb := mesh.get_aabb()
	_manifest[nm] = {"tris": b.tris(), "height": snappedf(bb.end.y, 0.001),
		"size": [snappedf(bb.size.x, 0.001), snappedf(bb.size.y, 0.001), snappedf(bb.size.z, 0.001)],
		"crown_y": snappedf(bb.end.y + 0.08, 0.001), "forward": "-Z", "target": target_h}
	print("%s: %d tris, aabb %s" % [nm, b.tris(), bb])

func _save_wizard(nm: String, parts: Dictionary, scl: float) -> void:
	var root := Node3D.new()
	root.name = "Wizard" + nm.capitalize()
	var total := 0
	for pn in parts:
		var b: MB = parts[pn][0]
		var pivot: Vector3 = parts[pn][1]
		var mi := MeshInstance3D.new()
		mi.name = pn
		mi.mesh = b.to_mesh(_mat, pivot, scl)
		mi.position = pivot * scl
		root.add_child(mi)
		mi.owner = root
		total += b.tris()
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, OUT + "wizard_" + nm + ".tscn")
	_manifest["wizard_" + nm] = {"tris": total, "parts": parts.keys(), "forward": "-Z"}
	print("wizard_%s: %d tris" % [nm, total])
	root.free()

# ---------------------------------------------------------------- wizards
func _wiz_orbit() -> Dictionary:
	# Squat 3-head hero. Face void sits low and forward, hat is tilted back with a small brim so the
	# two eyes stay visible from the 50 deg game camera. Hands sit on sleeve stubs (no floating parts).
	var body := MB.new()
	for s in [-1, 1]:
		body.box(Vector3(s * 0.1, 0.05, 0), Vector3(0.13, 0.1, 0.15), NAVY)
	body.tube([Vector3(0, 0.095, 0), Vector3(0, 0.26, 0), Vector3(0, 0.42, 0), Vector3(0, 0.5, 0)],
		[Vector2(0.34, 0.29), Vector2(0.28, 0.24), Vector2(0.21, 0.18), Vector2(0.15, 0.13)], 8,
		func(i, k): return BLUE_O if k == 0 else (PURPLE if i == 0 else lt(PURPLE, 0.08)))
	# sleeves: from the shoulder out to the hands
	for s in [-1, 1]:
		body.tube([Vector3(s * 0.17, 0.44, 0.0), Vector3(s * 0.29, 0.32, -0.04), Vector3(s * 0.33, 0.24, -0.06)],
			[Vector2(0.085, 0.085), Vector2(0.09, 0.085), Vector2(0.07, 0.07)], 6, lt(PURPLE, 0.04))
	# face void, pushed forward of the shoulders
	body.sphere(Vector3(0, 0.49, -0.06), Vector3(0.2, 0.135, 0.19), 8, 4, NAVY)
	for s in [-1, 1]:
		body.box(Vector3(s * 0.065, 0.50, -0.232), Vector3(0.045, 0.09, 0.03), K_IVORY, 0.5)

	# hat: built around the brim centre, tilted so the front edge rides up (face stays open)
	var hat := MB.new()
	hat.T(Vector3(0, 0.64, 0.0), Vector3(16, 0, 0))
	hat.tube([Vector3(0, -0.04, 0.02), Vector3(0, 0.03, 0.02)], [0.37, 0.18], 8, BLUE_O)
	var band := [CYAN, PURPLE, PURPLE, PURPLE, PURPLE, PURPLE]
	hat.tube([Vector3(0, 0.0, 0.02), Vector3(0, 0.07, 0.02), Vector3(0, 0.19, 0.03), Vector3(-0.015, 0.31, 0.05),
		Vector3(-0.08, 0.40, 0.08), Vector3(-0.16, 0.45, 0.13), Vector3(-0.23, 0.41, 0.19)],
		[0.21, 0.185, 0.145, 0.105, 0.065, 0.034, 0.0], 8, band)

	var staff := MB.new()
	staff.tube([Vector3(0.40, 0.0, -0.1), Vector3(0.40, 0.56, -0.1)], [0.022, 0.022], 4, WOOD)
	staff.crystal(Vector3(0.40, 0.67, -0.1), 0.08, 0.1, 0.12, 4, CYAN, 0.6)

	var hr := MB.new()
	hr.sphere(Vector3(0.38, 0.24, -0.1), Vector3(0.07, 0.07, 0.07), 6, 3, SKIN)
	var hl := MB.new()
	hl.sphere(Vector3(-0.33, 0.24, -0.06), Vector3(0.07, 0.07, 0.07), 6, 3, SKIN)
	return {"Body": [body, Vector3.ZERO], "Hat": [hat, Vector3(0, 0.64, 0)],
		"Staff": [staff, Vector3(0.40, 0.31, -0.1)],
		"HandR": [hr, Vector3(0.24, 0.42, 0)], "HandL": [hl, Vector3(-0.24, 0.42, 0)]}

func _wiz_kiln() -> Dictionary:
	# Stocky 3-head kiln mage: ivory chimney helmet (hexagonal bell with an open top), wide blue collar,
	# boxy coat, icy mitts, navy legs, coral flame rising out of the chimney. Coral is ONLY the flame.
	var navy := dk(K_BLUE, 0.5)
	var ceramic := dk(K_IVORY, 0.84)   # ivory reads white once lit, so the helmet is baked a touch darker
	var flame_c := H("#F4694D")        # coral, nudged deeper so the lit flame does not drift to salmon
	var void_c := dk(K_BLUE, 0.26)
	var body := MB.new()
	for s in [-1, 1]:
		body.box(Vector3(s * 0.11, 0.06, 0), Vector3(0.15, 0.12, 0.17), navy)
	# coat: flared skirt + torso, then the big square collar ring
	body.box(Vector3(0, 0.195, 0), Vector3(0.56, 0.15, 0.38), dk(K_BLUE, 0.92), 0.0, Vector2(0.9, 0.92))
	body.box(Vector3(0, 0.31, 0), Vector3(0.50, 0.12, 0.35), K_BLUE, 0.0, Vector2(1.0, 1.0))
	body.box(Vector3(0, 0.415, 0), Vector3(0.58, 0.11, 0.46), lt(K_BLUE, 0.08), 0.0, Vector2(0.95, 0.92))
	body.T(Vector3(0, 0.27, -0.19), Vector3(0, 0, 45))
	body.box(Vector3.ZERO, Vector3(0.065, 0.065, 0.014), K_IVORY)
	body.reset()
	var helm := MB.new()
	# lantern-shaped bell: wide at the face, narrowing into a chimney neck with a flared rim
	helm.tube([Vector3(0, 0.47, 0), Vector3(0, 0.57, 0), Vector3(0, 0.67, 0), Vector3(0, 0.745, 0), Vector3(0, 0.80, 0), Vector3(0, 0.845, 0)],
		[Vector2(0.25, 0.225), Vector2(0.285, 0.25), Vector2(0.2, 0.18), Vector2(0.125, 0.115), Vector2(0.13, 0.12), Vector2(0.155, 0.14)], 6,
		[dk(ceramic, 0.92), ceramic, dk(ceramic, 0.95), dk(ceramic, 0.97), lt(ceramic, 0.04)])
	# dark chimney mouth
	helm.tube([Vector3(0, 0.845, 0), Vector3(0, 0.80, 0)], [Vector2(0.155, 0.14), Vector2(0.09, 0.08)], 6, dk(ceramic, 0.32), Vector3(0, 0, -1), 0.0, false, true)
	# face window: dark void with two square ivory eyes, bottom flush with the collar
	helm.box(Vector3(0, 0.54, -0.205), Vector3(0.23, 0.14, 0.07), void_c, 0.0, Vector2(0.86, 1.0))
	for s in [-1, 1]:
		helm.box(Vector3(s * 0.06, 0.55, -0.24), Vector3(0.05, 0.085, 0.02), K_IVORY, 0.5)
	var arms := []
	for s in [-1, 1]:
		var a := MB.new()
		# sleeve (angled out) + big square mitt
		a.T(Vector3(s * 0.295, 0.29, 0), Vector3(0, 0, s * 12))
		a.box(Vector3.ZERO, Vector3(0.17, 0.26, 0.2), K_BLUE, 0.0, Vector2(0.82, 0.9))
		a.reset()
		a.T(Vector3(s * 0.315, 0.185, -0.02), Vector3(0, 0, s * 10))
		a.box(Vector3.ZERO, Vector3(0.2, 0.15, 0.2), K_ICE, 0.12)
		arms.append(a)
	# flame: one chunky coral tongue that kinks backwards at the tip
	var flame := MB.new()
	flame.tube([Vector3(0, 0.80, 0), Vector3(0, 0.90, 0), Vector3(0.05, 0.99, 0.0), Vector3(0.0, 1.07, 0.02), Vector3(-0.09, 1.14, 0.05)],
		[0.10, 0.12, 0.105, 0.075, 0.0], 5, [flame_c, flame_c, dk(flame_c, 0.95), lt(flame_c, 0.03)], Vector3(0, 0, -1), 0.1)
	return {"Body": [body, Vector3.ZERO], "Helmet": [helm, Vector3(0, 0.5, 0)], "Flame": [flame, Vector3(0, 0.8, 0)],
		"ArmL": [arms[0], Vector3(-0.32, 0.4, 0)], "ArmR": [arms[1], Vector3(0.32, 0.4, 0)]}

func _wiz_rime() -> Dictionary:
	# 3.5-head frost sorcerer: wide triangular cape (navy inner robe down the front), pointed hood with a
	# diamond face void, three stout ice spikes, hovering white diamond.
	var body := MB.new()
	for s in [-1, 1]:
		body.box(Vector3(s * 0.075, 0.04, 0.0), Vector3(0.085, 0.08, 0.11), R_DEEP)
	body.tube([Vector3(0, 0.075, 0.02), Vector3(0, 0.30, 0.0), Vector3(0, 0.64, 0)],
		[Vector2(0.42, 0.30), Vector2(0.28, 0.2), Vector2(0.11, 0.10)], 6,
		func(i, k):
			if k == 0: return R_DEEP
			if k == 1 or k == 5: return lerp(R_MID, R_ICE, 0.55) if i == 0 else lerp(R_MID, R_ICE, 0.45)
			if k == 3: return dk(R_MID, 0.9)
			return lt(R_MID, 0.06) if (k == 2 or k == 4) else R_MID)
	var hood := MB.new()
	hood.tube([Vector3(0, 0.60, 0), Vector3(0, 0.72, 0), Vector3(0, 0.86, 0), Vector3(0, 0.99, 0)],
		[Vector2(0.17, 0.155), Vector2(0.215, 0.195), Vector2(0.14, 0.13), 0.0], 6,
		func(i, k): return lerp(R_MID, R_ICE, 0.5) if (k == 1 or k == 5) else lt(R_MID, 0.08))
	# face: tall dark diamond inset in the hood, two slanted white eyes
	hood.crystal(Vector3(0, 0.74, -0.1), 0.14, 0.15, 0.15, 4, R_DEEP)
	for s in [-1, 1]:
		hood.T(Vector3(s * 0.055, 0.745, -0.2), Vector3(0, 0, s * -28))
		hood.box(Vector3.ZERO, Vector3(0.075, 0.03, 0.014), R_SNOW, 0.6)
	hood.reset()
	var spikes := MB.new()
	spikes.tube([Vector3(0, 0.90, 0), Vector3(0, 1.0, 0), Vector3(0, 1.26, 0)], [0.04, 0.095, 0.0], 4,
		func(i, k): return R_ICE if k % 2 == 0 else lt(R_ICE, 0.3), Vector3(0, 0, -1), 0.3)
	for s in [-1, 1]:
		spikes.tube([Vector3(s * 0.11, 0.88, 0), Vector3(s * 0.16, 0.97, 0), Vector3(s * 0.27, 1.16, 0)], [0.03, 0.075, 0.0], 4,
			func(i, k): return R_ICE if k % 2 == 0 else lt(R_ICE, 0.3), Vector3(0, 0, -1), 0.3)
	var crys := MB.new()
	crys.crystal(Vector3(0, 0.47, -0.2), 0.075, 0.1, 0.1, 4, R_SNOW, 0.6)
	return {"Body": [body, Vector3.ZERO], "Hood": [hood, Vector3(0, 0.6, 0)], "Spikes": [spikes, Vector3(0, 0.9, 0)],
		"Crystal": [crys, Vector3(0, 0.47, -0.2)]}

func _wiz_clover() -> Dictionary:
	# 3-head leaf wizard: big dark head under a three-lobe clover beret, scarf ring + twin tails,
	# short ivory poncho, lilac seed on the chest.
	var teal := H("#24B79A")         # C_TEAL nudged toward green: under the sky ambient it drifts cyan
	var poncho := dk(C_IVORY, 0.88)   # ivory lights up to white, so the poncho is baked a little darker
	var body := MB.new()
	for s in [-1, 1]:
		body.box(Vector3(s * 0.075, 0.065, 0), Vector3(0.095, 0.13, 0.11), C_DEEP)
	body.tube([Vector3(0, 0.13, 0), Vector3(0, 0.26, 0), Vector3(0, 0.40, 0)],
		[Vector2(0.33, 0.29), Vector2(0.25, 0.22), Vector2(0.14, 0.13)], 8, [dk(poncho, 0.94), poncho])
	body.sphere(Vector3(0, 0.60, 0), Vector3(0.19, 0.165, 0.17), 8, 4, C_DEEP)
	for s in [-1, 1]:
		body.box(Vector3(s * 0.065, 0.61, -0.155), Vector3(0.038, 0.09, 0.018), C_IVORY, 0.5)
	body.tube([Vector3(0, 0.37, 0), Vector3(0, 0.46, 0)], [Vector2(0.19, 0.17), Vector2(0.15, 0.13)], 8, teal)
	var tails := MB.new()
	for s in [-1, 1]:
		tails.tube([Vector3(s * 0.09, 0.41, 0.08), Vector3(s * 0.19, 0.30, 0.13), Vector3(s * 0.31, 0.17, 0.19), Vector3(s * 0.37, 0.05, 0.24)],
			[Vector2(0.06, 0.016), Vector2(0.095, 0.016), Vector2(0.11, 0.016), Vector2(0.0, 0.0)], 4, dk(teal, 0.92))
	var sd := MB.new()
	sd.crystal(Vector3(0, 0.30, -0.225), 0.055, 0.08, 0.08, 4, C_LILAC, 0.5)
	var beret := MB.new()
	var lobes := [[Vector3(-0.21, 0.75, 0.0), 0.0], [Vector3(0.21, 0.75, 0.0), 0.08], [Vector3(0, 0.88, 0.13), 0.16]]
	for l in lobes:
		beret.T(l[0], Vector3(-12, 0, 0))
		beret.sphere(Vector3.ZERO, Vector3(0.235, 0.16, 0.21), 8, 4, lt(teal, l[1]))
	beret.reset()
	return {"Body": [body, Vector3.ZERO], "Beret": [beret, Vector3(0, 0.64, 0)], "Scarf": [tails, Vector3(0, 0.41, 0.09)],
		"Seed": [sd, Vector3(0, 0.3, -0.225)]}

# ---------------------------------------------------------------- enemies
func _imp() -> MB:
	# Squat coal creature: low round body, thick swept-back ears (mauve shell, yellow inner face),
	# slanted ember eyes, stubby splayed legs and a hooked tail.
	var b := MB.new()
	var eye := I_CORAL.lerp(I_YEL, 0.25)
	b.sphere(Vector3(0, 0.25, 0), Vector3(0.25, 0.19, 0.23), 8, 4, I_DARK)
	for s in [-1, 1]:
		# stubby legs: front pair and rear pair, splayed out
		b.tube([Vector3(s * 0.11, 0.12, -0.07), Vector3(s * 0.15, 0.02, -0.13)], [0.07, 0.045], 4, lt(I_DARK, 0.06))
		b.tube([Vector3(s * 0.11, 0.12, 0.1), Vector3(s * 0.15, 0.02, 0.17)], [0.07, 0.045], 4, lt(I_DARK, 0.06))
		# ear: broad wedge; side 0 (broad face toward the camera-outside) is the yellow inner face
		b.tube([Vector3(s * 0.08, 0.34, 0.0), Vector3(s * 0.2, 0.47, 0.07), Vector3(s * 0.37, 0.59, 0.2)],
			[Vector2(0.125, 0.06), Vector2(0.145, 0.065), 0.0], 4,
			func(i, k): return I_YEL if k == 0 else (I_MAUVE if k != 2 else dk(I_MAUVE, 0.85)),
			Vector3(s * 0.75, 0.0, -0.55))
		b.T(Vector3(s * 0.085, 0.30, -0.205), Vector3(0, 0, s * 30))
		b.box(Vector3.ZERO, Vector3(0.075, 0.04, 0.03), eye, 1.0)
		b.reset()
	b.tube([Vector3(0, 0.2, 0.2), Vector3(0, 0.19, 0.34), Vector3(0.03, 0.27, 0.45), Vector3(0.07, 0.41, 0.45), Vector3(0.08, 0.46, 0.35), Vector3(0.05, 0.41, 0.28)],
		[0.042, 0.04, 0.038, 0.034, 0.03, 0.0], 4, I_CORAL, Vector3(1, 0, 0), 0.25)
	return b

func _ghoul() -> MB:
	# Hunched walking arch: huge back and shoulders, big head hung forward and low with a glowing
	# zigzag mouth, long arms with block knuckle fists dragging at the ground, zigzag loincloth.
	var b := MB.new()
	var sk := Color(G_SKIN.r * 0.97, G_SKIN.g * 0.86, G_SKIN.b * 0.9)   # a touch warmer: sky ambient pulls mauve to lilac
	for s in [-1, 1]:
		# bent legs: hip -> knee (forward) -> ankle, flat foot
		b.tube([Vector3(s * 0.15, 0.40, 0.12), Vector3(s * 0.17, 0.21, 0.02), Vector3(s * 0.16, 0.06, 0.07)], [0.12, 0.10, 0.075], 5, dk(sk, 0.9))
		b.box(Vector3(s * 0.16, 0.025, -0.02), Vector3(0.15, 0.05, 0.24), dk(sk, 0.82))
		# long arm hanging from the shoulder, forearm forward of the body
		b.tube([Vector3(s * 0.35, 0.78, 0.0), Vector3(s * 0.45, 0.46, -0.07), Vector3(s * 0.45, 0.25, -0.17)], [0.15, 0.165, 0.13], 5, sk)
		# fist: big knuckle block resting on the ground with a row of fingers across the front
		b.rock(Vector3(s * 0.45, 0.13, -0.19), Vector3(0.19, 0.14, 0.17), lt(sk, 0.04), 3 + s, 4, 3, 0.12)
		b.box(Vector3(s * 0.45, 0.06, -0.33), Vector3(0.2, 0.1, 0.07), dk(sk, 0.78))
		# shoulder mass
		b.rock(Vector3(s * 0.32, 0.81, 0.0), Vector3(0.21, 0.18, 0.2), lt(sk, 0.05), 7 + s, 5, 3, 0.14)
	# hunched torso: pelvis low and back, chest high and forward over it
	b.tube([Vector3(0, 0.40, 0.13), Vector3(0, 0.60, 0.09), Vector3(0, 0.84, 0.0)],
		[Vector2(0.22, 0.19), Vector2(0.33, 0.25), Vector2(0.38, 0.27)], 6, sk)
	b.rock(Vector3(0, 0.88, 0.1), Vector3(0.3, 0.15, 0.22), lt(sk, 0.06), 11, 6, 3, 0.12)
	# head: big, forward and low, below the line of the shoulders
	b.rock(Vector3(0, 0.56, -0.27), Vector3(0.22, 0.2, 0.2), lt(sk, 0.04), 5, 6, 3, 0.05)
	b.tube([Vector3(-0.13, 0.57, -0.455), Vector3(-0.065, 0.50, -0.46), Vector3(0.0, 0.57, -0.465), Vector3(0.065, 0.50, -0.46), Vector3(0.13, 0.57, -0.455)],
		[Vector2(0.026, 0.016), Vector2(0.026, 0.016), Vector2(0.026, 0.016), Vector2(0.026, 0.016), Vector2(0.026, 0.016)], 4, G_GLOW, Vector3(0, 0, -1), 1.0, false, false)
	# loincloth: open skirt with a zigzag hem (front flap has the long centre point)
	b.tube([Vector3(0, 0.46, 0.09), Vector3(0, 0.30, 0.09)], [Vector2(0.23, 0.21), Vector2(0.29, 0.25)], 6, G_CLOTH, Vector3(0, 0, -1), 0.0, false, false)
	for x in [-0.13, 0.0, 0.13]:
		b.cone(Vector3(x, 0.31, -0.125), Vector3(x, 0.30 - (0.2 if x == 0.0 else 0.11), -0.125), 0.075, 4, G_CLOTH)
	for x in [-0.1, 0.1]:
		b.cone(Vector3(x, 0.31, 0.32), Vector3(x, 0.15, 0.32), 0.07, 4, G_CLOTH)
	for s in [-1, 1]:
		b.cone(Vector3(s * 0.27, 0.31, 0.09), Vector3(s * 0.27, 0.18, 0.09), 0.065, 4, G_CLOTH)
	return b

func _brute(boss: bool) -> MB:
	# Rock golem: enormous hewn-stone pauldrons with the small head inset between them, huge rock
	# fists, short thick legs, dark slab torso with the orange V fissure. The boss adds rock plates,
	# slab spires and a 2nd V. Squat on purpose: the sheet body is ~1.2x wider than tall.
	var b := MB.new()
	for s in [-1, 1]:
		b.box(Vector3(s * 0.25, 0.2, 0), Vector3(0.36, 0.4, 0.38), B_DARK, 0.0, Vector2(0.85, 0.9), false)
		b.box(Vector3(s * 0.25, 0.06, -0.05), Vector3(0.42, 0.12, 0.48), lt(B_DARK, 0.1), 0.0, Vector2.ONE, false)
		# upper arm (dark) + huge block fist
		b.tube([Vector3(s * 0.6, 1.0, 0), Vector3(s * 0.75, 0.8, -0.06), Vector3(s * 0.8, 0.68, -0.1)], [0.2, 0.19, 0.18], 5, B_DARK, Vector3(0, 0, -1), 0.0, false, false)
		b.rock(Vector3(s * 0.84, 0.48, -0.12), Vector3(0.33, 0.33, 0.32), lt(B_LIGHT, 0.02), 4 + s, 5, 3, 0.2)
		# pauldron: one huge hewn rock sitting high and wide, head inset between the two
		b.rock(Vector3(s * 0.56, 1.2, 0.02), Vector3(0.52, 0.38, 0.42), lt(B_LIGHT, 0.04), 8 + s, 6, 3, 0.2)
		if boss:
			# rock plates stacked on the pauldron, forearm and fist
			b.rock(Vector3(s * 0.62, 1.52, 0.06), Vector3(0.3, 0.15, 0.26), lt(B_LIGHT, 0.08), 12 + s, 5, 2, 0.18)
			b.rock(Vector3(s * 0.96, 0.8, -0.04), Vector3(0.12, 0.2, 0.2), B_LIGHT, 20 + s, 4, 2, 0.2)
			b.rock(Vector3(s * 0.84, 0.76, -0.24), Vector3(0.16, 0.12, 0.14), lt(B_LIGHT, 0.06), 24 + s, 4, 2, 0.2)
			# twin slab spires rising behind the pauldrons (flat-topped, tapered)
			b.tube([Vector3(s * 0.46, 1.4, 0.14), Vector3(s * 0.42, 2.2, 0.14)],
				[Vector2(0.24, 0.18), Vector2(0.15, 0.11)], 4, B_LIGHT)
		b.T(Vector3(s * 0.085, 1.34, -0.3), Vector3(0, 0, s * 14))
		b.box(Vector3.ZERO, Vector3(0.09, 0.03, 0.02), B_ORANGE, 1.0, Vector2.ONE, false, false)
		b.reset()
	b.box(Vector3(0, 0.5, 0), Vector3(0.56, 0.16, 0.36), B_DEEP, 0.0, Vector2.ONE, false)
	b.tube([Vector3(0, 0.56, 0), Vector3(0, 0.98, 0), Vector3(0, 1.22, 0)],
		[Vector2(0.34, 0.24), Vector2(0.54, 0.32), Vector2(0.58, 0.34)], 6, B_DARK)
	b.rock(Vector3(0, 1.27, -0.14), Vector3(0.23, 0.19, 0.2), lt(B_DARK, 0.12), 2, 5, 3, 0.1)
	var vs := [1.0] if not boss else [1.06, 0.82]
	for vy in vs:
		for s in [-1, 1]:
			b.T(Vector3(s * 0.14, vy, -0.3), Vector3(0, 0, s * -36))
			b.box(Vector3.ZERO, Vector3(0.32, 0.08, 0.03), B_ORANGE, 1.0, Vector2.ONE, false, false)
	b.reset()
	if boss:
		b.rock(Vector3(0, 1.05, 0.3), Vector3(0.42, 0.36, 0.22), B_LIGHT, 30, 6, 2, 0.15)
		# Bake the boss larger than the brute, keeping proportions.
		for i in b.verts.size():
			b.verts[i] = b.verts[i] * 1.2
	return b

func _caster() -> MB:
	# Floating wraith: faceted hood with a deep void and one ember eye, tapering robe ending in a long
	# point with a ragged hem, raised claw hands flanking the orange orb.
	var b := MB.new()
	var robe := lt(Q_ROBE, 0.1)
	b.tube([Vector3(0, 0.06, 0), Vector3(0, 0.30, 0), Vector3(0, 0.52, 0), Vector3(0, 0.68, 0)],
		[0.0, Vector2(0.15, 0.13), Vector2(0.27, 0.22), Vector2(0.2, 0.18)], 8, robe)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		var r := 0.22
		b.cone(Vector3(sin(a) * r, 0.42, -cos(a) * r), Vector3(sin(a) * r * 1.2, 0.17 + 0.06 * (i % 3), -cos(a) * r * 1.2), 0.08, 4, dk(robe, 0.92))
	b.tube([Vector3(0, 0.66, 0), Vector3(0, 0.80, 0), Vector3(0, 0.94, 0), Vector3(0, 1.05, 0)],
		[Vector2(0.25, 0.23), Vector2(0.28, 0.245), Vector2(0.155, 0.135), 0.0], 6, Q_LIGHT)
	# hood void: a dark bipyramid sunk into the front of the hood, one eye + slit pupil on it
	b.crystal(Vector3(0, 0.83, -0.12), 0.16, 0.16, 0.17, 4, dk(Q_ROBE, 0.4))
	b.crystal(Vector3(0, 0.84, -0.225), 0.06, 0.09, 0.09, 4, Q_ORG, 0.9)
	b.box(Vector3(0, 0.84, -0.245), Vector3(0.016, 0.085, 0.012), dk(Q_ROBE, 0.4), 0.0, Vector2.ONE, false, false)
	for s in [-1, 1]:
		# arm: shoulder -> elbow out and forward -> wrist raised beside the orb
		b.tube([Vector3(s * 0.2, 0.52, -0.02), Vector3(s * 0.32, 0.50, -0.1), Vector3(s * 0.35, 0.60, -0.13)], [0.07, 0.065, 0.06], 4, Q_LIGHT)
		# claw hand: palm block + two thick hooked fingers curling up and in toward the orb
		b.box(Vector3(s * 0.35, 0.645, -0.13), Vector3(0.1, 0.07, 0.15), Q_LIGHT)
		for j in [-1, 1]:
			var zb: float = -0.13 + j * 0.05
			b.tube([Vector3(s * 0.35, 0.67, zb), Vector3(s * 0.385, 0.76, zb), Vector3(s * 0.31, 0.83, zb)],
				[0.045, 0.037, 0.0], 3, Q_LIGHT, Vector3(0, 0, -1), 0.0, false, false)
	b.sphere(Vector3(0, 0.55, -0.2), Vector3(0.14, 0.14, 0.14), 8, 4,
		func(i, k): return Q_ORG.lerp(Q_RED, 0.5) if (i + k) % 3 == 0 else Q_RED, 0.7)
	return b

func _charger() -> MB:
	# Front-heavy bull: low head between huge angular wedge shoulders that taper to a lower rump,
	# a coral stripe down the spine, tall forward-swept ivory horns, short chunky legs.
	var b := MB.new()
	var up := Vector3(0, 1, 0)
	var body_c := dk(X_BODY, 0.92)
	var stripe := dk(X_STRIPE, 0.9)
	# body: hexagonal wedge (flat spine on top, widest at mid height): tall and broad at the
	# shoulders, narrower and lower at the rump
	b.tube([Vector3(0, 0.30, 0.55), Vector3(0, 0.37, 0.25), Vector3(0, 0.43, -0.08), Vector3(0, 0.34, -0.32)],
		[Vector2(0.24, 0.16), Vector2(0.38, 0.23), Vector2(0.52, 0.31), Vector2(0.40, 0.25)], 6,
		func(i, k):
			if k == 3: return X_DARK
			return lt(body_c, 0.08) if (k == 1 or k == 5) else body_c,
		up)
	# coral spine stripe, sloping with the back
	b.T(Vector3(0, 0.595, 0.26), Vector3(22, 0, 0))
	b.box(Vector3.ZERO, Vector3(0.26, 0.04, 0.76), stripe, 0.0, Vector2.ONE, false)
	b.reset()
	for s in [-1, 1]:
		# legs: heavy front pair, lighter rear pair
		b.tube([Vector3(s * 0.28, 0.22, -0.18), Vector3(s * 0.3, 0.0, -0.22)], [0.16, 0.125], 5, [X_DARK], Vector3(0, 0, -1), 0.0, false, true)
		b.tube([Vector3(s * 0.2, 0.22, 0.42), Vector3(s * 0.22, 0.0, 0.46)], [0.13, 0.105], 5, [X_DARK], Vector3(0, 0, -1), 0.0, false, true)
		# horns: thick at the base, swept forward and up above the head
		b.tube([Vector3(s * 0.13, 0.3, -0.42), Vector3(s * 0.17, 0.5, -0.6), Vector3(s * 0.21, 0.68, -0.8)],
			[0.1, 0.07, 0.0], 4, X_CREAM, up)
		b.T(Vector3(s * 0.085, 0.31, -0.625), Vector3(0, 0, s * 22))
		b.box(Vector3.ZERO, Vector3(0.075, 0.03, 0.02), X_CREAM, 0.9, Vector2.ONE, false, false)
		b.reset()
	# lowered head between the shoulders
	b.box(Vector3(0, 0.27, -0.48), Vector3(0.3, 0.24, 0.32), dk(X_BODY, 0.85), 0.0, Vector2(0.8, 0.85))
	return b

func _crown() -> MB:
	var b := MB.new()
	b.tube([Vector3(0, 0, 0), Vector3(0, 0.07, 0)], [0.15, 0.15], 6, E_PINK, Vector3(0, 0, -1), 0.8, false, false)
	for i in 3:
		var a := TAU * i / 3.0
		b.cone(Vector3(sin(a) * 0.15, 0.06, -cos(a) * 0.15), Vector3(sin(a) * 0.15, 0.2, -cos(a) * 0.15), 0.065, 4, E_PINK, 0.8)
	return b
