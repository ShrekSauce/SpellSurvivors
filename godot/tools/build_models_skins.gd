extends SceneTree
## Wizard SKINS (cosmetic variants) -> models/skin_<wizard>_<slug>_<Part>.mesh.res + models/skin_<wizard>_<slug>.tscn
## Run: godot --headless --path godot --script res://tools/build_models_skins.gd
##   optional: -- --only=<substring of the skin id>  (e.g. --only=kiln_ builds just Kiln's three)
##
## Same conventions as tools/build_models.gd / build_models_p5.gd:
##  - origin at the feet, +Y up, forward -Z, vertex colours (sRGB hex), UV.x = emission mask, material model_vc.tres.
##  - A skin has EXACTLY the part names (and part pivots) of its wizard's base scene, because scenes/wizard_anim.gd
##    finds the parts by name and detects the wizard kind from them (Hat / Helmet / Hood / Beret / Helm+WingL / Crescent):
##      orbit  : Body Hat Staff HandR HandL        kiln : Body Helmet Flame ArmL ArmR
##      rime   : Body Hood Spikes Crystal          clover: Body Beret Scarf Seed
##      volt   : Body Helm WingL WingR ArmL ArmR Gem     dusk: Body Hood Crescent HandL HandR Gem
##    Skins may ADD parts (rime: Scarf, orbit: Watch). wizard_anim reparents every MeshInstance3D under its pivot and only
##    animates the names it knows, so an extra part just follows the body lean (the Watch is built around the wizard's
##    centre so a later runtime script can spin it to orbit).
##  - The base build functions in build_models*.gd are instance methods of SceneTree scripts and cannot be called from
##    here, so the base bodies are copied below (palette-parametrised) and each skin swaps / adds hat, staff and props.
## Effects that need a shader / particles are approximated with emissive static geometry (see NEEDS_FX in the report).

const BM := preload("res://tools/build_models.gd")
const OUT := "res://models/"

# base palette (same hexes as the base builders)
var PURPLE := H("#7654D8"); var BLUE_O := H("#3653AC"); var CYAN := H("#53ECFF"); var NAVY := H("#202340")
var K_BLUE := H("#294EB3"); var K_IVORY := H("#FFF1D5"); var K_ICE := H("#63DFFF")
var R_ICE := H("#75DFFF"); var R_SNOW := H("#E5FFFF"); var R_MID := H("#447ACE"); var R_DEEP := H("#203467")
var C_IVORY := H("#FFF1D5"); var C_LILAC := H("#BA96FF"); var C_DEEP := H("#18435B")
var V_TEAL := H("#006A86"); var V_YEL := H("#FFE339"); var V_CYAN := H("#91F6FF"); var V_NAVY := H("#142742")
var D_ROBE := H("#2B2F6B"); var D_HEM := H("#6F7BC8"); var D_MINT := H("#AEFFDB"); var D_VOID := H("#0F1233")
var IVORY := H("#FFF1D5"); var SKIN := H("#F2C9A5"); var WOOD := H("#6B4033")
var STEEL := H("#B9C2D6"); var BRASS := H("#C99A3E"); var GOLD := H("#FFC63A"); var INK := H("#1B1A24")

const SKINS := [
	"orbit_librarian", "orbit_stargazer", "orbit_clockmaker",
	"kiln_blacksmith", "kiln_volcano_heart", "kiln_birthday_candle",
	"rime_snowed_in", "rime_glacier_king", "rime_hot_cocoa",
	"clover_gardener", "clover_mushroom_cap", "clover_scarecrow",
	"volt_courier", "volt_thundercloud", "volt_tin_rod",
	"dusk_night_owl", "dusk_eclipse", "dusk_sleepwalker",
]

var _mat: ShaderMaterial
var _manifest := {}

static func H(s: String) -> Color:
	return BM.H(s)

static func dk(c: Color, f: float) -> Color:
	return BM.dk(c, f)

static func lt(c: Color, f: float) -> Color:
	return BM.lt(c, f)

func _init() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	_mat = load(OUT + "model_vc.tres")
	var built := PackedStringArray()
	for id in SKINS:
		if only != "" and not (only in id):
			continue
		var parts: Dictionary = call("_s_" + id)
		_save_skin(id, parts)
		built.append(id)
	# merge into the manifest AFTER building (re-read so edits made by other scripts in the meantime survive)
	var mf := FileAccess.open(OUT + "manifest.json", FileAccess.READ)
	if mf:
		var cur = JSON.parse_string(mf.get_as_text())
		mf.close()
		if cur is Dictionary:
			_manifest = cur
	for id in built:
		_manifest["skin_" + id] = _entry[id]
	var f := FileAccess.open(OUT + "manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_manifest, "\t"))
	f.close()
	print("skins built: ", built.size())
	quit()

var _entry := {}

func _save_skin(id: String, parts: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Skin_" + id
	var total := 0
	var top := 0.0
	var names := []
	for pn in parts:
		var b: BM.MB = parts[pn][0]
		var pivot: Vector3 = parts[pn][1]
		var mesh := b.to_mesh(_mat, pivot, 1.0)
		var path := OUT + "skin_%s_%s.mesh.res" % [id, pn]
		ResourceSaver.save(mesh, path)
		mesh = ResourceLoader.load(path, "ArrayMesh", ResourceLoader.CACHE_MODE_REPLACE)   # the scene must reference the file, not embed a copy
		var mi := MeshInstance3D.new()
		mi.name = pn
		mi.mesh = mesh
		mi.position = pivot
		root.add_child(mi)
		mi.owner = root
		total += b.tris()
		top = maxf(top, mesh.get_aabb().end.y + pivot.y)
		names.append(pn)
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, OUT + "skin_" + id + ".tscn")
	var wiz: String = id.split("_")[0]
	_entry[id] = {"wizard": wiz, "tris": total, "parts": names, "height": snappedf(top, 0.001), "forward": "-Z"}
	print("skin_%s: %d tris, height %.2f" % [id, total, top])
	root.free()

# ---------------------------------------------------------------- helpers
func _pal(base: Dictionary, over: Dictionary) -> Dictionary:
	return base.merged(over, true)

## Placement for pieces of a tilted hat: `origin` + tilt about X (deg, + = leans back) + a yaw of the piece itself.
func _hx(b: BM.MB, origin: Vector3, tilt: float, local := Vector3.ZERO, yaw := 0.0, roll := 0.0) -> void:
	var tb := Basis(Vector3.RIGHT, deg_to_rad(tilt))
	b.xf = Transform3D(tb * Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.BACK, deg_to_rad(roll)), origin + tb * local)

## Thin straight bar between two points (4-sided tube).
func _bar(b: BM.MB, p0: Vector3, p1: Vector3, w: float, col: Variant, emit := 0.0, sides := 4, w1 := -1.0) -> void:
	b.tube([p0, p1], [w, w if w1 < 0.0 else w1], sides, col, Vector3(0, 0, -1), emit)

## Closed ring (torus-ish tube). axis "y" lies flat, "z" faces the camera (-Z), "x" faces the side.
func _ring(b: BM.MB, c: Vector3, r: float, th: float, axis: String, col: Variant, emit := 0.0, n := 12, sides := 4, rz := -1.0) -> void:
	var path: Array = []
	var radii: Array = []
	var ref := Vector3(0, 0, -1)
	if axis == "y":
		ref = Vector3.UP
	elif axis == "x":
		ref = Vector3.RIGHT
	for i in n + 1:
		var a := TAU * float(i) / n
		var rr := r if rz < 0.0 else r
		var p := Vector3.ZERO
		if axis == "y":
			p = Vector3(cos(a) * rr, 0, sin(a) * (r if rz < 0.0 else rz))
		elif axis == "z":
			p = Vector3(cos(a) * rr, sin(a) * (r if rz < 0.0 else rz), 0)
		else:
			p = Vector3(0, sin(a) * rr, cos(a) * (r if rz < 0.0 else rz))
		path.append(c + p)
		radii.append(th)
	b.tube(path, radii, sides, col, ref, emit, false, false)

## Cog facing -Z: disc + teeth + hub.
func _gear(b: BM.MB, c: Vector3, r: float, th: float, teeth: int, col: Color, emit := 0.0) -> void:
	b.tube([c + Vector3(0, 0, th * 0.5), c - Vector3(0, 0, th * 0.5)], [r * 0.82, r * 0.82], teeth, col, Vector3(0, 1, 0), emit)
	var save := b.xf
	for k in teeth:
		var a := TAU * (float(k) + 0.5) / teeth
		b.xf = save * Transform3D(Basis(Vector3.BACK, a), c + Vector3(cos(a), sin(a), 0) * r * 0.88)
		b.box(Vector3.ZERO, Vector3(r * 0.32, r * 0.3, th), dk(col, 0.9), emit, Vector2.ONE, false, true)
	b.xf = save
	if r > 0.075:
		b.tube([c - Vector3(0, 0, th * 0.62), c + Vector3(0, 0, th * 0.62)], [r * 0.28, r * 0.28], 5, dk(col, 0.55), Vector3(0, 1, 0), 0.0)

## Hand sphere helper.
func _hand(b: BM.MB, c: Vector3, col := SKIN, r := 0.07) -> void:
	b.sphere(c, Vector3(r, r, r), 6, 3, col)

## Distance from the axis of the Orbit robe's front facet at height y (robe tube, 8 sides).
func _orbit_front(y: float) -> float:
	var ys := [0.095, 0.26, 0.42, 0.5]
	var rz := [0.29, 0.24, 0.18, 0.13]
	for i in 3:
		if y <= ys[i + 1]:
			return lerpf(rz[i], rz[i + 1], clampf((y - ys[i]) / (ys[i + 1] - ys[i]), 0.0, 1.0)) * 0.924
	return rz[3] * 0.924

# ==================================================================================================== ORBIT
## Orbit body (feet, robe, sleeves, face void, eyes) with a palette; hands are separate parts.
func _orbit(p: Dictionary) -> Dictionary:
	var q := _pal({"robe": PURPLE, "front": BLUE_O, "sleeve": lt(PURPLE, 0.04), "shoe": NAVY, "face": NAVY, "eye": K_IVORY, "hand": SKIN}, p)
	var robe: Color = q["robe"]
	var body := BM.MB.new()
	for s in [-1, 1]:
		body.box(Vector3(s * 0.1, 0.05, 0), Vector3(0.13, 0.1, 0.15), q["shoe"])
	body.tube([Vector3(0, 0.095, 0), Vector3(0, 0.26, 0), Vector3(0, 0.42, 0), Vector3(0, 0.5, 0)],
		[Vector2(0.34, 0.29), Vector2(0.28, 0.24), Vector2(0.21, 0.18), Vector2(0.15, 0.13)], 8,
		func(i, k): return q["front"] if k == 0 else (robe if i == 0 else lt(robe, 0.08)))
	for s in [-1, 1]:
		body.tube([Vector3(s * 0.17, 0.44, 0.0), Vector3(s * 0.29, 0.32, -0.04), Vector3(s * 0.33, 0.24, -0.06)],
			[Vector2(0.085, 0.085), Vector2(0.09, 0.085), Vector2(0.07, 0.07)], 6, q["sleeve"])
	body.sphere(Vector3(0, 0.49, -0.06), Vector3(0.2, 0.135, 0.19), 8, 4, q["face"])
	for s in [-1, 1]:
		body.box(Vector3(s * 0.065, 0.50, -0.232), Vector3(0.045, 0.09, 0.03), q["eye"], 0.5)
	var hr := BM.MB.new()
	_hand(hr, Vector3(0.38, 0.24, -0.1), q["hand"])
	var hl := BM.MB.new()
	_hand(hl, Vector3(-0.33, 0.24, -0.06), q["hand"])
	return {"Body": [body, Vector3.ZERO], "HandR": [hr, Vector3(0.24, 0.42, 0)], "HandL": [hl, Vector3(-0.24, 0.42, 0)]}

## Standard Orbit staff pole (x 0.40, z -0.1). Returns the Staff MB so the skin can add a head.
func _orbit_pole(col := WOOD, top := 0.56) -> BM.MB:
	var s := BM.MB.new()
	s.tube([Vector3(0.40, 0.0, -0.1), Vector3(0.40, top, -0.1)], [0.022, 0.022], 4, col)
	return s

const ORBIT_HAT := Vector3(0, 0.64, 0)

## Classic Orbit witch hat built around ORBIT_HAT with a palette (tilted 16 deg back like the base).
func _orbit_hat(cone: Color, band: Color, brim: Color, droop := 1.0) -> BM.MB:
	var hat := BM.MB.new()
	hat.T(ORBIT_HAT, Vector3(16, 0, 0))
	hat.tube([Vector3(0, -0.04, 0.02), Vector3(0, 0.03, 0.02)], [0.37, 0.18], 8, brim)
	hat.tube([Vector3(0, 0.0, 0.02), Vector3(0, 0.07, 0.02), Vector3(0, 0.19, 0.03), Vector3(-0.015, 0.31, 0.05),
		Vector3(-0.08 * droop, 0.40, 0.08), Vector3(-0.16 * droop, 0.45, 0.13), Vector3(-0.23 * droop, 0.41, 0.19)],
		[0.21, 0.185, 0.145, 0.105, 0.065, 0.034, 0.0], 8, [band, cone, cone, cone, cone, cone])
	return hat

# ---- Librarian: cardigan, stack of books for a hat, quill staff
func _s_orbit_librarian() -> Dictionary:
	var knit := H("#9B6A42"); var cream := H("#F2E6C8")
	var parts := _orbit({"robe": knit, "front": cream, "sleeve": dk(knit, 0.92), "shoe": H("#4A2F22")})
	var body: BM.MB = parts["Body"][0]
	# buttons down the cream shirt front + two elbow patches + a thick knitted shawl collar
	for y in [0.14, 0.25, 0.36]:
		body.box(Vector3(0, y, -_orbit_front(y) - 0.012), Vector3(0.045, 0.045, 0.03), H("#4A2F22"))
	for s in [-1, 1]:
		body.box(Vector3(s * 0.285, 0.33, -0.04), Vector3(0.1, 0.08, 0.1), H("#C9A06A"))
	body.tube([Vector3(0, 0.42, 0), Vector3(0, 0.5, 0)], [Vector2(0.235, 0.2), Vector2(0.19, 0.16)], 8, lt(knit, 0.15))
	# a satchel of loose pages at the hip, back-right
	body.box(Vector3(-0.2, 0.2, 0.2), Vector3(0.2, 0.16, 0.08), H("#7A4B2A"))
	# hat: four books, alternating covers, cream page blocks, slightly skewed
	var hat := BM.MB.new()
	var covers := [H("#A63D3D"), H("#2F7A62"), H("#D9A441"), H("#3A58A8")]
	var dims := [Vector3(0.52, 0.1, 0.4), Vector3(0.45, 0.095, 0.34), Vector3(0.4, 0.09, 0.3), Vector3(0.32, 0.085, 0.24)]
	var yaws := [0.0, 22.0, -16.0, 30.0]
	var ys := [0.03, 0.125, 0.215, 0.3]
	for i in 4:
		var d: Vector3 = dims[i]
		_hx(hat, ORBIT_HAT, 9.0, Vector3(0.0, ys[i], 0.02), yaws[i])
		var c: Color = covers[i]
		hat.box(Vector3.ZERO, Vector3(d.x, d.y, d.z), c)                                        # cover block
		hat.box(Vector3(0, 0, -d.z * 0.5 - 0.004), Vector3(d.x - 0.05, d.y - 0.03, 0.03), cream)   # pages peeking out the front
		hat.box(Vector3(d.x * 0.5 - 0.02, 0, 0), Vector3(0.05, d.y + 0.012, d.z + 0.012), dk(c, 0.82))   # spine
	_hx(hat, ORBIT_HAT, 9.0, Vector3(0.0, 0.36, 0.02), 30.0)
	hat.cone(Vector3(0.1, 0.01, 0), Vector3(0.1, 0.1, 0), 0.03, 4, H("#E0463C"))                 # ribbon bookmark
	hat.box(Vector3(0.0, 0.02, -0.1), Vector3(0.05, 0.13, 0.02), H("#E0463C"))
	hat.reset()
	# quill staff: wooden pole with a big feather quill
	var staff := _orbit_pole(H("#7B5236"), 0.6)
	staff.tube([Vector3(0.40, 0.55, -0.1), Vector3(0.42, 0.78, -0.1), Vector3(0.5, 1.0, -0.1), Vector3(0.6, 1.22, -0.1), Vector3(0.66, 1.3, -0.1)],
		[Vector2(0.03, 0.026), Vector2(0.03, 0.026), Vector2(0.02, 0.018), Vector2(0.012, 0.012), 0.0], 4, H("#E9DFC2"))
	staff.tube([Vector3(0.44, 0.8, -0.1), Vector3(0.52, 0.98, -0.1), Vector3(0.62, 1.2, -0.1), Vector3(0.7, 1.33, -0.1)],
		[Vector2(0.02, 0.014), Vector2(0.115, 0.012), Vector2(0.09, 0.012), 0.0], 4, [H("#F7F1E1"), H("#DCE6F5"), H("#BFD0EA")])
	staff.cone(Vector3(0.40, 0.55, -0.1), Vector3(0.38, 0.47, -0.1), 0.025, 4, INK)              # ink-dipped nib at the pole top
	parts["Hat"] = [hat, ORBIT_HAT]
	parts["Staff"] = [staff, Vector3(0.40, 0.31, -0.1)]
	return parts

# ---- Stargazer: deep blue robe with constellations, telescope staff
func _s_orbit_stargazer() -> Dictionary:
	var night := H("#1A2672"); var star := H("#FFE9A0")
	var parts := _orbit({"robe": night, "front": H("#10184A"), "sleeve": dk(night, 0.95), "shoe": H("#0B1030"), "eye": H("#FFE9A0")})
	var body: BM.MB = parts["Body"][0]
	# constellation on the front (Big Dipper-ish) and a second one on the back; stars are emissive
	var pts := [Vector2(-0.12, 0.17), Vector2(-0.05, 0.22), Vector2(0.03, 0.2), Vector2(0.1, 0.25), Vector2(0.12, 0.34), Vector2(0.03, 0.37), Vector2(0.0, 0.3)]
	var links := [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 2]]
	var pos := []
	for q in pts:
		pos.append(Vector3(q.x, q.y, -_orbit_front(q.y) - 0.012))
	for l in links:
		_bar(body, pos[l[0]], pos[l[1]], 0.007, star, 0.8)
	for i in pos.size():
		body.crystal(pos[i], 0.026 if i != 3 else 0.036, 0.034, 0.034, 4, star, 1.0)
	var bk := [Vector2(-0.14, 0.2), Vector2(-0.04, 0.3), Vector2(0.08, 0.22), Vector2(0.15, 0.34), Vector2(0.0, 0.14)]
	for q in bk:
		body.crystal(Vector3(q.x, q.y, _orbit_front(q.y) + 0.012), 0.03, 0.04, 0.04, 4, star, 1.0)
	_bar(body, Vector3(-0.14, 0.2, _orbit_front(0.2) + 0.012), Vector3(-0.04, 0.3, _orbit_front(0.3) + 0.012), 0.007, star, 0.8)
	_bar(body, Vector3(-0.04, 0.3, _orbit_front(0.3) + 0.012), Vector3(0.08, 0.22, _orbit_front(0.22) + 0.012), 0.007, star, 0.8)
	# gold trim at the hem and cuffs
	body.tube([Vector3(0, 0.09, 0), Vector3(0, 0.125, 0)], [Vector2(0.345, 0.295), Vector2(0.325, 0.275)], 8, GOLD, Vector3(0, 0, -1), 0.3)
	# hat: midnight cone with a gold band, stars and a crescent-moon charm
	var hat := _orbit_hat(H("#222F8C"), GOLD, H("#141C5E"))
	_hx(hat, ORBIT_HAT, 16.0, Vector3(0.12, 0.11, -0.185))
	hat.crystal(Vector3.ZERO, 0.032, 0.045, 0.045, 4, star, 1.0)
	_hx(hat, ORBIT_HAT, 16.0, Vector3(-0.1, 0.22, -0.13))
	hat.crystal(Vector3.ZERO, 0.026, 0.036, 0.036, 4, star, 1.0)
	_hx(hat, ORBIT_HAT, 16.0, Vector3(0.05, 0.31, -0.085))
	hat.crystal(Vector3.ZERO, 0.022, 0.03, 0.03, 4, star, 1.0)
	_hx(hat, ORBIT_HAT, 16.0, Vector3(-0.15, 0.115, 0.14))
	hat.crystal(Vector3.ZERO, 0.03, 0.04, 0.04, 4, star, 1.0)
	hat.reset()
	# telescope staff: pole with a brass spyglass clamped on top, glowing lens
	var staff := _orbit_pole(H("#3A2A20"), 0.58)
	staff.box(Vector3(0.40, 0.58, -0.1), Vector3(0.09, 0.05, 0.07), BRASS)
	var a := Vector3(0.3, 0.5, -0.1)
	var b := Vector3(0.58, 1.0, -0.1)
	staff.tube([a, a.lerp(b, 0.45), b], [Vector2(0.036, 0.036), Vector2(0.05, 0.05), Vector2(0.082, 0.082)], 8, [BRASS, lt(BRASS, 0.12)])
	for t in [0.18, 0.48, 0.78]:
		var c := a.lerp(b, t)
		_ring(staff, c, 0.04 + 0.052 * t, 0.012, "x", dk(BRASS, 0.7), 0.0, 8, 4)
	staff.tube([b, b + (b - a).normalized() * 0.025], [0.07, 0.07], 8, CYAN, Vector3(0, 0, -1), 0.9)
	staff.tube([a - (b - a).normalized() * 0.03, a], [0.025, 0.036], 8, dk(BRASS, 0.5))
	parts["Hat"] = [hat, ORBIT_HAT]
	parts["Staff"] = [staff, Vector3(0.40, 0.31, -0.1)]
	return parts

# ---- Clockmaker: brass gears, pocket watch orbiting her
func _s_orbit_clockmaker() -> Dictionary:
	var brass := H("#B98A38"); var copper := H("#8E5A2B"); var leather := H("#4D3322")
	var parts := _orbit({"robe": brass, "front": leather, "sleeve": copper, "shoe": H("#3A2618"), "eye": H("#FFF1D5")})
	var body: BM.MB = parts["Body"][0]
	# chest gear + big back gear, belt with a copper buckle
	_gear(body, Vector3(0.0, 0.3, -_orbit_front(0.3) - 0.025), 0.11, 0.04, 8, H("#E3B24F"))
	_gear(body, Vector3(-0.06, 0.26, _orbit_front(0.26) + 0.03), 0.17, 0.05, 10, H("#D6A540"))
	_gear(body, Vector3(0.11, 0.35, _orbit_front(0.35) + 0.06), 0.09, 0.04, 7, copper)
	body.tube([Vector3(0, 0.095, 0), Vector3(0, 0.135, 0)], [Vector2(0.335, 0.285), Vector2(0.305, 0.26)], 8, copper)
	var hat := _orbit_hat(leather, BRASS, H("#6B4630"))
	# a cog riveted on the front of the hat and a tiny one on the brim
	_hx(hat, ORBIT_HAT, 16.0, Vector3(0.06, 0.15, -0.2))
	_gear(hat, Vector3.ZERO, 0.1, 0.04, 8, H("#E3B24F"))
	hat.reset()
	# staff: wrench-like pole with a gear head
	var staff := _orbit_pole(H("#5A3A22"), 0.56)
	staff.xf = Transform3D.IDENTITY
	_gear(staff, Vector3(0.40, 0.68, -0.1), 0.12, 0.05, 8, H("#E3B24F"), 0.0)
	# the pocket watch floats around the wizard: built around her centre so it can be spun about Y at runtime
	var watch := BM.MB.new()
	var wc := Vector3(-0.52, 0.62, -0.05)
	watch.tube([wc + Vector3(0, 0, 0.035), wc - Vector3(0, 0, 0.035)], [0.1, 0.1], 10, H("#E3B24F"), Vector3(0, 1, 0))
	watch.tube([wc - Vector3(0, 0, 0.03), wc - Vector3(0, 0, 0.042)], [0.075, 0.075], 10, H("#FFF1D5"), Vector3(0, 1, 0))
	watch.box(wc + Vector3(0, 0.018, -0.047), Vector3(0.012, 0.05, 0.01), INK)
	watch.box(wc + Vector3(0.016, 0.0, -0.047), Vector3(0.04, 0.012, 0.01), INK)
	watch.box(wc + Vector3(0, 0.115, 0), Vector3(0.04, 0.035, 0.04), H("#E3B24F"))
	_ring(watch, wc + Vector3(0, 0.15, 0), 0.03, 0.01, "z", H("#E3B24F"), 0.0, 8, 4)
	for i in 4:
		var a := float(i) * 0.5
		watch.box(wc + Vector3(cos(a + 1.0) * (0.14 + i * 0.03), -0.05 - i * 0.03, 0.0), Vector3(0.022, 0.022, 0.022), H("#E3B24F"))
	parts["Hat"] = [hat, ORBIT_HAT]
	parts["Staff"] = [staff, Vector3(0.40, 0.31, -0.1)]
	parts["Watch"] = [watch, Vector3(0, 0.5, 0)]
	return parts

# ==================================================================================================== KILN
## Kiln base (palette-parametrised copy of build_models.gd:_wiz_kiln). coat_boxes=false lets the skin build its own coat.
func _kiln(p: Dictionary, coat_boxes := true) -> Dictionary:
	var q := _pal({"coat": K_BLUE, "legs": dk(K_BLUE, 0.5), "ceramic": dk(K_IVORY, 0.84), "flame": H("#F4694D"), "void": dk(K_BLUE, 0.26),
		"mitt": K_ICE, "badge": K_IVORY, "eye": K_IVORY, "sleeve": K_BLUE}, p)
	var coat: Color = q["coat"]
	var body := BM.MB.new()
	for s in [-1, 1]:
		body.box(Vector3(s * 0.11, 0.06, 0), Vector3(0.15, 0.12, 0.17), q["legs"])
	if coat_boxes:
		body.box(Vector3(0, 0.195, 0), Vector3(0.56, 0.15, 0.38), dk(coat, 0.92), 0.0, Vector2(0.9, 0.92))
		body.box(Vector3(0, 0.31, 0), Vector3(0.50, 0.12, 0.35), coat, 0.0, Vector2(1.0, 1.0))
		body.box(Vector3(0, 0.415, 0), Vector3(0.58, 0.11, 0.46), lt(coat, 0.08), 0.0, Vector2(0.95, 0.92))
		body.T(Vector3(0, 0.27, -0.19), Vector3(0, 0, 45))
		body.box(Vector3.ZERO, Vector3(0.065, 0.065, 0.014), q["badge"])
		body.reset()
	var helm := _kiln_helm(q, null)
	var arms := []
	for s in [-1, 1]:
		var a := BM.MB.new()
		a.T(Vector3(s * 0.295, 0.29, 0), Vector3(0, 0, s * 12))
		a.box(Vector3.ZERO, Vector3(0.17, 0.26, 0.2), q["sleeve"], 0.0, Vector2(0.82, 0.9))
		a.reset()
		a.T(Vector3(s * 0.315, 0.185, -0.02), Vector3(0, 0, s * 10))
		a.box(Vector3.ZERO, Vector3(0.2, 0.15, 0.2), q["mitt"], 0.12)
		arms.append(a)
	return {"Body": [body, Vector3.ZERO], "Helmet": [helm, Vector3(0, 0.5, 0)], "Flame": [_kiln_flame(q["flame"], 1.0), Vector3(0, 0.8, 0)],
		"ArmL": [arms[0], Vector3(-0.32, 0.4, 0)], "ArmR": [arms[1], Vector3(0.32, 0.4, 0)]}

const KILN_HELM_Y := [0.47, 0.57, 0.67, 0.745, 0.80, 0.845]
const KILN_HELM_R := [Vector2(0.25, 0.225), Vector2(0.285, 0.25), Vector2(0.2, 0.18), Vector2(0.125, 0.115), Vector2(0.13, 0.12), Vector2(0.155, 0.14)]

## Kiln chimney helmet. col: null (palette ceramic) or Callable(i, k) for the 6 facets.
func _kiln_helm(q: Dictionary, col: Variant) -> BM.MB:
	var ceramic: Color = q["ceramic"]
	var helm := BM.MB.new()
	var c: Variant = col if col != null else [dk(ceramic, 0.92), ceramic, dk(ceramic, 0.95), dk(ceramic, 0.97), lt(ceramic, 0.04)]
	var path := []
	for y in KILN_HELM_Y:
		path.append(Vector3(0, y, 0))
	helm.tube(path, KILN_HELM_R, 6, c)
	helm.tube([Vector3(0, 0.845, 0), Vector3(0, 0.80, 0)], [Vector2(0.155, 0.14), Vector2(0.09, 0.08)], 6, dk(ceramic, 0.32), Vector3(0, 0, -1), 0.0, false, true)
	_kiln_face(helm, q)
	return helm

func _kiln_face(helm: BM.MB, q: Dictionary) -> void:
	helm.box(Vector3(0, 0.54, -0.205), Vector3(0.23, 0.14, 0.07), q["void"], 0.0, Vector2(0.86, 1.0))
	for s in [-1, 1]:
		helm.box(Vector3(s * 0.06, 0.55, -0.24), Vector3(0.05, 0.085, 0.02), q["eye"], 0.5)

func _kiln_flame(col: Color, sz: float, emit := 0.1) -> BM.MB:
	var flame := BM.MB.new()
	flame.tube([Vector3(0, 0.80, 0), Vector3(0, 0.80 + 0.10 * sz, 0), Vector3(0.05 * sz, 0.80 + 0.19 * sz, 0.0), Vector3(0.0, 0.80 + 0.27 * sz, 0.02 * sz), Vector3(-0.09 * sz, 0.80 + 0.34 * sz, 0.05 * sz)],
		[0.10, 0.12 * sz, 0.105 * sz, 0.075 * sz, 0.0], 5, [col, col, dk(col, 0.95), lt(col, 0.03)], Vector3(0, 0, -1), emit)
	return flame

## Point on the Kiln helmet surface (6-sided; vertex k sits at angle (k-0.5)*60deg, front facet centred on -Z).
func _helm_pt(y: float, a_deg: float, push := 1.0) -> Vector3:
	var i := 0
	while i < KILN_HELM_Y.size() - 2 and y > KILN_HELM_Y[i + 1]:
		i += 1
	var t := clampf((y - KILN_HELM_Y[i]) / (KILN_HELM_Y[i + 1] - KILN_HELM_Y[i]), 0.0, 1.0)
	var r: Vector2 = KILN_HELM_R[i].lerp(KILN_HELM_R[i + 1], t)
	var a := deg_to_rad(a_deg)
	return Vector3(r.x * sin(a), y, -r.y * cos(a)) * Vector3(push, 1.0, push)

## Zig-zag crack (thin emissive tube) up a helmet edge.
func _crack(b: BM.MB, a_deg: float, y0: float, y1: float, steps: int, amp: float, w: float, col: Color, emit: float, seed := 0) -> void:
	var path: Array = []
	var radii: Array = []
	for i in steps + 1:
		var u := float(i) / steps
		var y := lerpf(y0, y1, u)
		var jig := (1.0 if (i + seed) % 2 == 0 else -1.0) * amp * (0.4 if i == 0 or i == steps else 1.0)
		path.append(_helm_pt(y, a_deg + jig * 220.0, 1.035))
		radii.append(w * (0.6 if i == 0 or i == steps else 1.0))
	b.tube(path, radii, 4, col, Vector3(0, 0, -1), emit)

# ---- Blacksmith: leather apron, tongs for a staff, soot marks
func _s_kiln_blacksmith() -> Dictionary:
	var leather := H("#A5642F"); var soot := H("#2C2824")
	var coat := H("#3F4660")
	var parts := _kiln({"coat": coat, "sleeve": dk(coat, 0.9), "mitt": H("#6E4A30"), "legs": H("#2B2A30"), "badge": H("#8A8E9C"),
		"ceramic": H("#B7A98F"), "flame": H("#EE6A38")})
	var body: BM.MB = parts["Body"][0]
	# apron: bib + skirt, belt, pocket and two neck straps
	body.box(Vector3(0, 0.255, -0.2), Vector3(0.42, 0.3, 0.04), leather, 0.0, Vector2(0.82, 1.0))
	body.box(Vector3(0, 0.185, -0.228), Vector3(0.3, 0.1, 0.02), dk(leather, 0.82))                 # pocket
	body.box(Vector3(0, 0.26, 0.0), Vector3(0.53, 0.045, 0.37), dk(leather, 0.55))                  # belt (wraps the coat)
	body.box(Vector3(0.0, 0.26, -0.215), Vector3(0.07, 0.055, 0.02), H("#D9B24A"))                   # buckle
	for s in [-1, 1]:
		body.tube([Vector3(s * 0.07, 0.4, -0.2), Vector3(s * 0.12, 0.43, -0.22), Vector3(s * 0.17, 0.46, -0.2)], [0.014, 0.014, 0.014], 4, dk(leather, 0.7))
	# soot smears on coat and apron
	for q in [Vector3(-0.1, 0.33, -0.19), Vector3(0.14, 0.15, -0.225), Vector3(-0.13, 0.2, -0.223)]:
		body.box(q, Vector3(0.07, 0.05, 0.012), soot)
	# sooty chimney: the neck and the right-hand facets go black
	var q: Dictionary = {"ceramic": H("#B7A98F"), "void": dk(K_BLUE, 0.26), "eye": K_IVORY}
	var cer: Color = q["ceramic"]
	parts["Helmet"] = [_kiln_helm(q, func(i, k):
		if i >= 3: return dk(soot, 1.2)
		if k == 2 and i < 3: return lerp(cer, soot, 0.65 - 0.1 * i)
		if k == 4 and i == 0: return lerp(cer, soot, 0.5)
		return dk(cer, 0.92 + 0.03 * (i % 3))), Vector3(0, 0.5, 0)]
	# tongs: long steel pincers held in the right mitt, a glowing ember gripped in the jaws (ArmR rotates about its pivot)
	var arm: BM.MB = parts["ArmR"][0]
	var steel := H("#8E96A8")
	arm.xf = Transform3D.IDENTITY
	_bar(arm, Vector3(0.30, 0.12, -0.07), Vector3(0.39, 0.98, -0.07), 0.03, steel, 0.0, 4)
	_bar(arm, Vector3(0.34, 0.12, -0.07), Vector3(0.25, 0.98, -0.07), 0.03, dk(steel, 0.85), 0.0, 4)
	_bar(arm, Vector3(0.39, 0.98, -0.07), Vector3(0.355, 1.05, -0.07), 0.03, steel, 0.0, 4)
	_bar(arm, Vector3(0.25, 0.98, -0.07), Vector3(0.285, 1.05, -0.07), 0.03, dk(steel, 0.85), 0.0, 4)
	arm.box(Vector3(0.32, 0.55, -0.07), Vector3(0.07, 0.06, 0.07), BRASS)
	arm.box(Vector3(0.32, 1.02, -0.07), Vector3(0.075, 0.075, 0.075), H("#FF7A2A"), 1.0)
	arm.box(Vector3(0.32, 0.12, -0.07), Vector3(0.09, 0.03, 0.03), dk(leather, 0.8))                  # wrapped grip
	return parts

# ---- Volcano Heart: cracked black rock robe with glowing lava seams
func _s_kiln_volcano_heart() -> Dictionary:
	var rock := H("#2A2630"); var rock2 := H("#3B3542"); var lava := H("#FF5A1F"); var lava2 := H("#FFB020")
	var parts := _kiln({"legs": H("#1E1B22"), "mitt": rock2, "sleeve": rock, "flame": lava}, false)
	var body: BM.MB = parts["Body"][0]
	# molten core visible through the gaps, then chunks of basalt around it
	body.box(Vector3(0, 0.3, 0), Vector3(0.44, 0.36, 0.32), lava, 1.0)
	for k in 6:
		var a := TAU * float(k) / 6.0 + 0.2
		body.rock(Vector3(sin(a) * 0.2, 0.15, -cos(a) * 0.17), Vector3(0.16, 0.12, 0.14), [rock, rock2], 3 + k, 6, 3, 0.2)
	for k in 5:
		var a := TAU * (float(k) + 0.5) / 5.0
		body.rock(Vector3(sin(a) * 0.17, 0.32, -cos(a) * 0.14), Vector3(0.14, 0.13, 0.12), [rock2, rock], 11 + k, 6, 3, 0.2)
	for k in 5:
		var a := TAU * float(k) / 5.0 + 0.5
		body.rock(Vector3(sin(a) * 0.2, 0.44, -cos(a) * 0.18), Vector3(0.14, 0.09, 0.13), rock, 21 + k, 6, 3, 0.2)
	for s in [-1, 1]:
		body.rock(Vector3(s * 0.34, 0.43, 0.0), Vector3(0.14, 0.1, 0.13), rock2, 31 + s, 6, 3, 0.2)     # shoulder boulders
		body.crystal(Vector3(s * 0.38, 0.52, 0.0), 0.04, 0.03, 0.12, 4, lava2, 0.9)                         # glowing shard on top
	# the heart: a molten gem in the chest
	body.crystal(Vector3(0, 0.3, -0.2), 0.075, 0.1, 0.1, 4, lava2, 1.0)
	# basalt helmet with glowing cracks
	var q: Dictionary = {"ceramic": rock, "void": H("#120D14"), "eye": lava2}
	var helm := _kiln_helm(q, func(i, k): return rock2 if (k % 2 == 1) else (rock if i % 2 == 0 else dk(rock2, 0.85)))
	_crack(helm, 90.0, 0.5, 0.8, 6, 0.012, 0.012, lava, 1.0, 0)
	_crack(helm, -90.0, 0.52, 0.78, 6, 0.012, 0.012, lava, 1.0, 1)
	_crack(helm, 150.0, 0.5, 0.82, 7, 0.012, 0.011, lava, 1.0, 0)
	_crack(helm, 30.0, 0.6, 0.8, 5, 0.01, 0.011, lava, 1.0, 1)
	_crack(helm, -30.0, 0.58, 0.8, 5, 0.01, 0.011, lava2, 1.0, 0)
	_ring(helm, Vector3(0, 0.846, 0), 0.15, 0.02, "y", lava, 1.0, 10, 4)                    # molten rim
	parts["Helmet"] = [helm, Vector3(0, 0.5, 0)]
	parts["Flame"] = [_kiln_flame(lava, 1.28, 0.9), Vector3(0, 0.8, 0)]
	# glowing knuckles
	for nm in ["ArmL", "ArmR"]:
		var a: BM.MB = parts[nm][0]
		var s := -1.0 if nm == "ArmL" else 1.0
		a.reset()
		a.box(Vector3(s * 0.318, 0.19, -0.115), Vector3(0.12, 0.05, 0.03), lava, 1.0)
	return parts

# ---- Birthday Candle: striped wax robe, lit wick on the hat
func _s_kiln_birthday_candle() -> Dictionary:
	var pink := H("#F27BA8"); var cream := H("#FFF1D5"); var wax := H("#FFE4EA")
	var parts := _kiln({"legs": H("#8A4A66"), "mitt": cream, "sleeve": pink, "void": H("#4A2238"), "eye": H("#FFF1D5")}, false)
	var body: BM.MB = parts["Body"][0]
	# vertical candy stripes
	body.tube([Vector3(0, 0.12, 0), Vector3(0, 0.27, 0), Vector3(0, 0.40, 0)], [Vector2(0.3, 0.26), Vector2(0.28, 0.245), Vector2(0.29, 0.25)], 8,
		func(i, k): return pink if k % 2 == 0 else cream)
	body.tube([Vector3(0, 0.39, 0), Vector3(0, 0.46, 0)], [Vector2(0.31, 0.265), Vector2(0.27, 0.235)], 8, wax)       # wax collar
	for k in 6:
		var a := TAU * (float(k) + 0.3) / 6.0
		body.sphere(Vector3(sin(a) * 0.3, 0.38, -cos(a) * 0.255), Vector3(0.045, 0.08, 0.045), 6, 3, lt(wax, 0.3))      # drips down the collar
	# candle helmet: banded wax cylinder, melted rim and drips
	var q: Dictionary = {"ceramic": cream, "void": H("#4A2238"), "eye": H("#FFF1D5")}
	var helm := BM.MB.new()
	helm.tube([Vector3(0, 0.47, 0), Vector3(0, 0.58, 0), Vector3(0, 0.74, 0), Vector3(0, 0.88, 0)], [Vector2(0.24, 0.22), Vector2(0.255, 0.235), Vector2(0.25, 0.23), Vector2(0.235, 0.215)], 8,
		func(i, k): return pink if (k + i) % 2 == 0 else cream)
	helm.tube([Vector3(0, 0.88, 0), Vector3(0, 0.865, 0)], [Vector2(0.235, 0.215), Vector2(0.17, 0.155)], 8, lt(wax, 0.3), Vector3(0, 0, -1), 0.0, false, true)
	for k in 5:
		var a := TAU * (float(k) + 0.6) / 5.0
		helm.sphere(Vector3(sin(a) * 0.245, 0.84, -cos(a) * 0.225), Vector3(0.05, 0.09, 0.05), 6, 3, cream)
	_kiln_face(helm, q)
	parts["Helmet"] = [helm, Vector3(0, 0.5, 0)]
	# wick + teardrop flame (needs a runtime flicker for the real thing)
	var fl := BM.MB.new()
	fl.tube([Vector3(0, 0.865, 0), Vector3(0, 0.96, 0)], [0.016, 0.012], 4, INK)
	fl.tube([Vector3(0, 0.95, 0), Vector3(0, 0.985, 0), Vector3(0.0, 1.07, 0.0), Vector3(0.0, 1.2, 0.0), Vector3(0.0, 1.3, 0.0)],
		[0.0, 0.07, 0.095, 0.06, 0.0], 6, [H("#FFB020"), H("#FFC73A"), H("#FFD966"), H("#FFF2A8")], Vector3(0, 0, -1), 0.9)
	fl.tube([Vector3(0, 0.98, -0.01), Vector3(0, 1.05, -0.012), Vector3(0, 1.12, -0.01)], [0.0, 0.045, 0.0], 5, H("#FFFFFF"), Vector3(0, 0, -1), 1.0)
	parts["Flame"] = [fl, Vector3(0, 0.8, 0)]
	return parts

# ==================================================================================================== RIME
## Rime base (copy of _wiz_rime, palette-parametrised). cape=false lets the skin build its own body shell.
func _rime(p: Dictionary, cape := true, cape_emit := 0.0) -> Dictionary:
	var q := _pal({"deep": R_DEEP, "mid": R_MID, "ice": R_ICE, "snow": R_SNOW}, p)
	var mid: Color = q["mid"]
	var ice: Color = q["ice"]
	var body := BM.MB.new()
	for s in [-1, 1]:
		body.box(Vector3(s * 0.075, 0.04, 0.0), Vector3(0.085, 0.08, 0.11), q["deep"])
	if cape:
		body.tube([Vector3(0, 0.075, 0.02), Vector3(0, 0.30, 0.0), Vector3(0, 0.64, 0)],
			[Vector2(0.42, 0.30), Vector2(0.28, 0.2), Vector2(0.11, 0.10)], 6,
			func(i, k):
				if k == 0: return q["deep"]
				if k == 1 or k == 5: return mid.lerp(ice, 0.55) if i == 0 else mid.lerp(ice, 0.45)
				if k == 3: return dk(mid, 0.9)
				return lt(mid, 0.06) if (k == 2 or k == 4) else mid, Vector3(0, 0, -1), cape_emit)
	var hood := BM.MB.new()
	var hood_col: Variant = q.get("hood_col", func(i, k): return mid.lerp(ice, 0.5) if (k == 1 or k == 5) else lt(mid, 0.08))
	hood.tube([Vector3(0, 0.60, 0), Vector3(0, 0.72, 0), Vector3(0, 0.86, 0), Vector3(0, 0.99, 0)],
		[Vector2(0.17, 0.155), Vector2(0.215, 0.195), Vector2(0.14, 0.13), 0.0], 6, hood_col)
	hood.crystal(Vector3(0, 0.74, -0.1), 0.14, 0.15, 0.15, 4, q["deep"])
	for s in [-1, 1]:
		hood.T(Vector3(s * 0.055, 0.745, -0.2), Vector3(0, 0, s * -28))
		hood.box(Vector3.ZERO, Vector3(0.075, 0.03, 0.014), q["snow"], 0.6)
	hood.reset()
	var spikes := BM.MB.new()
	spikes.tube([Vector3(0, 0.90, 0), Vector3(0, 1.0, 0), Vector3(0, 1.26, 0)], [0.04, 0.095, 0.0], 4,
		func(i, k): return ice if k % 2 == 0 else lt(ice, 0.3), Vector3(0, 0, -1), 0.3)
	for s in [-1, 1]:
		spikes.tube([Vector3(s * 0.11, 0.88, 0), Vector3(s * 0.16, 0.97, 0), Vector3(s * 0.27, 1.16, 0)], [0.03, 0.075, 0.0], 4,
			func(i, k): return ice if k % 2 == 0 else lt(ice, 0.3), Vector3(0, 0, -1), 0.3)
	var crys := BM.MB.new()
	crys.crystal(Vector3(0, 0.47, -0.2), 0.075, 0.1, 0.1, 4, q["snow"], 0.6)
	return {"Body": [body, Vector3.ZERO], "Hood": [hood, Vector3(0, 0.6, 0)], "Spikes": [spikes, Vector3(0, 0.9, 0)], "Crystal": [crys, Vector3(0, 0.47, -0.2)]}

# ---- Snowed In: huge scarf, earmuffs, icicle staff
func _s_rime_snowed_in() -> Dictionary:
	var red := H("#D9473F"); var white := H("#F6FBFF"); var pink := H("#F4A6C2")
	var parts := _rime({"mid": H("#5B86B8"), "ice": H("#9CCBEA"), "deep": H("#233A66")})
	var body: BM.MB = parts["Body"][0]
	# the scarf: three fat wraps (red / white / red) round the neck, and a long tail hanging down the back
	_ring(body, Vector3(0, 0.5, 0), 0.22, 0.07, "y", red, 0.0, 10, 6)
	_ring(body, Vector3(0, 0.565, 0), 0.215, 0.06, "y", white, 0.0, 10, 6)
	_ring(body, Vector3(0, 0.625, 0), 0.19, 0.05, "y", red, 0.0, 10, 6)
	body.box(Vector3(0.1, 0.4, -0.235), Vector3(0.1, 0.2, 0.05), red)                     # tail end over the chest
	body.box(Vector3(0.1, 0.28, -0.235), Vector3(0.1, 0.05, 0.052), white)
	body.box(Vector3(0.1, 0.2, -0.235), Vector3(0.1, 0.05, 0.052), red)
	var tails := BM.MB.new()
	for s in [1]:
		tails.tube([Vector3(0.12, 0.64, 0.16), Vector3(0.2, 0.5, 0.22), Vector3(0.28, 0.32, 0.26), Vector3(0.3, 0.15, 0.27)],
			[Vector2(0.07, 0.018), Vector2(0.075, 0.018), Vector2(0.075, 0.018), Vector2(0.05, 0.015)], 4, [red, white, red])
	# earmuffs: fluffy pads on the hood sides joined by a band
	var hood: BM.MB = parts["Hood"][0]
	for s in [-1, 1]:
		hood.sphere(Vector3(s * 0.235, 0.76, 0.0), Vector3(0.08, 0.1, 0.1), 6, 3, pink)
		hood.sphere(Vector3(s * 0.255, 0.76, 0.0), Vector3(0.05, 0.075, 0.075), 6, 3, lt(pink, 0.45))
	hood.tube([Vector3(-0.235, 0.77, 0), Vector3(-0.2, 0.86, 0.0), Vector3(-0.11, 0.935, 0.0), Vector3(0, 0.965, 0), Vector3(0.11, 0.935, 0.0), Vector3(0.2, 0.86, 0.0), Vector3(0.235, 0.77, 0)],
		[0.018, 0.018, 0.018, 0.018, 0.018, 0.018, 0.018], 4, dk(pink, 0.75))
	# pompom on the tip instead of the ice spikes
	var pom := BM.MB.new()
	pom.sphere(Vector3(0, 1.03, 0), Vector3(0.085, 0.085, 0.085), 6, 3, white)
	pom.sphere(Vector3(0, 1.03, 0), Vector3(0.09, 0.05, 0.09), 6, 3, red)
	# icicle staff (the Crystal part: spins / bobs beside her)
	var st := BM.MB.new()
	var sx := 0.44
	st.tube([Vector3(sx, 0.0, -0.05), Vector3(sx, 0.18, -0.05), Vector3(sx, 0.7, -0.05), Vector3(sx, 0.9, -0.05), Vector3(sx, 1.12, -0.05)],
		[0.0, 0.03, 0.05, 0.085, 0.0], 6, [R_ICE, lt(R_ICE, 0.3), lt(R_ICE, 0.15), lt(R_ICE, 0.4)], Vector3(0, 0, -1), 0.3)
	for k in 5:
		var a := TAU * float(k) / 5.0
		var bx := sx + cos(a) * 0.075
		var bz := -0.05 + sin(a) * 0.075
		st.cone(Vector3(bx, 0.9, bz), Vector3(sx + cos(a) * 0.1, 0.75 - (k % 2) * 0.07, -0.05 + sin(a) * 0.1), 0.03, 4, lt(R_ICE, 0.45), 0.3)
	parts["Hood"] = [hood, Vector3(0, 0.6, 0)]
	parts["Spikes"] = [pom, Vector3(0, 0.9, 0)]
	parts["Crystal"] = [st, Vector3(sx, 0.5, -0.05)]
	parts["Scarf"] = [tails, Vector3(0.12, 0.64, 0.16)]
	return parts

# ---- Glacier King: robe carved from blue ice, frozen crown
func _s_rime_glacier_king() -> Dictionary:
	var ice := H("#8FE6FF"); var deep := H("#17387A"); var royal := H("#2F7DE0")
	var parts := _rime({"mid": royal, "ice": ice, "deep": deep, "snow": H("#FFFFFF"), "hood_col": func(i, k): return lt(royal, 0.18) if k % 2 == 0 else royal}, true, 0.18)
	var body: BM.MB = parts["Body"][0]
	# jagged ice pauldrons and a spine of crystals down the back
	for s in [-1, 1]:
		body.T(Vector3(s * 0.28, 0.5, 0.02), Vector3(0, 0, -s * 38))
		body.crystal(Vector3.ZERO, 0.075, 0.05, 0.3, 5, lt(ice, 0.2), 0.3)
		body.T(Vector3(s * 0.36, 0.42, 0.0), Vector3(0, 0, -s * 62))
		body.crystal(Vector3.ZERO, 0.055, 0.04, 0.22, 5, ice, 0.3)
		body.T(Vector3(s * 0.12, 0.45, 0.2), Vector3(-30, 0, -s * 12))
		body.crystal(Vector3.ZERO, 0.06, 0.04, 0.24, 5, lt(ice, 0.35), 0.3)
	body.T(Vector3(0, 0.5, 0.22), Vector3(-34, 0, 0))
	body.crystal(Vector3.ZERO, 0.07, 0.05, 0.3, 5, lt(ice, 0.35), 0.3)
	body.reset()
	for y in [0.14, 0.26]:
		body.crystal(Vector3(0, y, -0.205 + (y - 0.14) * 0.4), 0.05, 0.07, 0.07, 4, lt(ice, 0.55), 0.35)   # frozen plates on the chest
	# crown on the hood
	var crown := BM.MB.new()
	_ring(crown, Vector3(0, 0.88, 0), 0.15, 0.03, "y", lt(ice, 0.4), 0.35, 10, 4)
	for k in 9:
		var a := TAU * float(k) / 9.0
		var tall := 0.3 if k % 2 == 0 else 0.19
		if k == 0:
			tall = 0.36
		crown.cone(Vector3(sin(a) * 0.15, 0.88, -cos(a) * 0.15), Vector3(sin(a) * 0.13, 0.88 + tall, -cos(a) * 0.13), 0.04, 4, lt(ice, 0.45) if k % 2 == 0 else lt(ice, 0.25), 0.35)
	crown.crystal(Vector3(0, 0.97, -0.17), 0.045, 0.06, 0.06, 4, H("#FFFFFF"), 1.0)
	# frozen heart + a ring of shards that spins with the Crystal part
	var cr := BM.MB.new()
	cr.crystal(Vector3(0, 0.47, -0.2), 0.1, 0.13, 0.13, 4, H("#FFFFFF"), 0.7)
	for k in 5:
		var a := TAU * float(k) / 5.0
		cr.crystal(Vector3(cos(a) * 0.19, 0.47 + sin(a * 2.0) * 0.03, -0.2 + sin(a) * 0.19), 0.035, 0.05, 0.08, 4, ice, 0.6)
	parts["Spikes"] = [crown, Vector3(0, 0.9, 0)]
	parts["Crystal"] = [cr, Vector3(0, 0.47, -0.2)]
	return parts

# ---- Hot Cocoa: cosy sweater, steaming mug staff
func _s_rime_hot_cocoa() -> Dictionary:
	var maroon := H("#9C3B3B"); var cream := H("#F4E4C8"); var wood := H("#7A5236")
	var parts := _rime({"deep": H("#3A2A2A"), "hood_col": func(i, k): return cream if i == 0 else (maroon if (k % 2 == 0 or i == 2) else lt(maroon, 0.1))}, false)
	var body: BM.MB = parts["Body"][0]
	# knitted tube with chunky stripes: radius profile of the base cape
	var ys := [0.075, 0.2, 0.3, 0.4, 0.52, 0.64]
	var rs := []
	for y in ys:
		var t := 0.0
		var r := Vector2.ZERO
		if y <= 0.30:
			t = (y - 0.075) / 0.225
			r = Vector2(0.42, 0.30).lerp(Vector2(0.28, 0.2), t)
		else:
			t = (y - 0.30) / 0.34
			r = Vector2(0.28, 0.2).lerp(Vector2(0.11, 0.10), t)
		rs.append(r)
	var pth := []
	for y in ys:
		pth.append(Vector3(0, y, 0.0))
	body.tube(pth, rs, 6, [maroon, cream, maroon, maroon, cream], Vector3(0, 0, -1))
	# nordic zig-zag: little cream diamonds on the maroon band + a snowflake on the chest
	for k in 5:
		body.crystal(Vector3((k - 2) * 0.075, 0.3 + (0.02 if k % 2 == 0 else -0.01), -0.2 + 0.015 * abs(k - 2)), 0.026, 0.03, 0.03, 4, cream)
	body.crystal(Vector3(0, 0.45, -0.16), 0.03, 0.04, 0.04, 4, cream)
	# bobble on the beanie instead of the spikes
	var pom := BM.MB.new()
	pom.sphere(Vector3(0, 1.04, 0), Vector3(0.1, 0.1, 0.1), 7, 4, cream)
	pom.sphere(Vector3(0, 1.04, 0), Vector3(0.105, 0.045, 0.105), 7, 3, lt(cream, 0.2))
	# mug staff: wooden pole, big mug with a handle, cocoa, marshmallows, steam
	var st := BM.MB.new()
	var sx := 0.44
	st.tube([Vector3(sx, 0.0, -0.05), Vector3(sx, 0.7, -0.05)], [0.024, 0.024], 4, wood)
	st.tube([Vector3(sx, 0.7, -0.05), Vector3(sx, 0.82, -0.05), Vector3(sx, 0.92, -0.05)], [Vector2(0.1, 0.1), Vector2(0.11, 0.11), Vector2(0.115, 0.115)], 8,
		[cream, cream], Vector3(0, 0, -1))
	st.tube([Vector3(sx, 0.78, -0.05), Vector3(sx, 0.83, -0.05)], [0.118, 0.118], 8, H("#D9473F"), Vector3(0, 0, -1))
	_ring(st, Vector3(sx + 0.13, 0.82, -0.05), 0.055, 0.016, "z", cream, 0.0, 8, 4)
	st.tube([Vector3(sx, 0.915, -0.05), Vector3(sx, 0.925, -0.05)], [0.1, 0.1], 8, H("#5A3320"))
	st.box(Vector3(sx - 0.03, 0.945, -0.07), Vector3(0.05, 0.05, 0.05), H("#FFF8EC"))
	st.box(Vector3(sx + 0.04, 0.945, -0.03), Vector3(0.045, 0.045, 0.045), H("#FFF8EC"))
	for i in 3:
		var x0 := sx - 0.04 + i * 0.04
		st.tube([Vector3(x0, 0.97, -0.05), Vector3(x0 + 0.03, 1.06, -0.05), Vector3(x0 - 0.02, 1.15, -0.05), Vector3(x0 + 0.03, 1.24, -0.05), Vector3(x0, 1.32, -0.05)],
			[0.016, 0.02, 0.02, 0.016, 0.0], 4, H("#F4F8FF"), Vector3(0, 0, -1), 0.4)
	parts["Spikes"] = [pom, Vector3(0, 0.9, 0)]
	parts["Crystal"] = [st, Vector3(sx, 0.5, -0.05)]
	return parts

# ==================================================================================================== CLOVER
## Clover base (copy of _wiz_clover, palette-parametrised). The skin replaces Beret / Scarf / Seed as needed.
func _clover(p: Dictionary) -> Dictionary:
	var q := _pal({"teal": H("#24B79A"), "poncho": dk(C_IVORY, 0.88), "deep": C_DEEP, "boot": C_DEEP, "eye": C_IVORY, "seed": C_LILAC, "poncho_fn": null}, p)
	var teal: Color = q["teal"]
	var poncho: Color = q["poncho"]
	var body := BM.MB.new()
	for s in [-1, 1]:
		body.box(Vector3(s * 0.075, 0.065, 0), Vector3(0.095, 0.13, 0.11), q["boot"])
	var pc: Variant = q["poncho_fn"] if q["poncho_fn"] != null else [dk(poncho, 0.94), poncho]
	body.tube([Vector3(0, 0.13, 0), Vector3(0, 0.26, 0), Vector3(0, 0.40, 0)],
		[Vector2(0.33, 0.29), Vector2(0.25, 0.22), Vector2(0.14, 0.13)], 8, pc)
	body.sphere(Vector3(0, 0.60, 0), Vector3(0.19, 0.165, 0.17), 8, 4, q["deep"])
	for s in [-1, 1]:
		body.box(Vector3(s * 0.065, 0.61, -0.155), Vector3(0.038, 0.09, 0.018), q["eye"], 0.5)
	body.tube([Vector3(0, 0.37, 0), Vector3(0, 0.46, 0)], [Vector2(0.19, 0.17), Vector2(0.15, 0.13)], 8, teal)
	var tails := BM.MB.new()
	for s in [-1, 1]:
		tails.tube([Vector3(s * 0.09, 0.41, 0.08), Vector3(s * 0.19, 0.30, 0.13), Vector3(s * 0.31, 0.17, 0.19), Vector3(s * 0.37, 0.05, 0.24)],
			[Vector2(0.06, 0.016), Vector2(0.095, 0.016), Vector2(0.11, 0.016), Vector2(0.0, 0.0)], 4, dk(teal, 0.92))
	var sd := BM.MB.new()
	sd.crystal(Vector3(0, 0.30, -0.225), 0.055, 0.08, 0.08, 4, q["seed"], 0.5)
	var beret := BM.MB.new()
	var lobes := [[Vector3(-0.21, 0.75, 0.0), 0.0], [Vector3(0.21, 0.75, 0.0), 0.08], [Vector3(0, 0.88, 0.13), 0.16]]
	for l in lobes:
		beret.T(l[0], Vector3(-12, 0, 0))
		beret.sphere(Vector3.ZERO, Vector3(0.235, 0.16, 0.21), 8, 4, lt(teal, l[1]))
	beret.reset()
	return {"Body": [body, Vector3.ZERO], "Beret": [beret, Vector3(0, 0.64, 0)], "Scarf": [tails, Vector3(0, 0.41, 0.09)], "Seed": [sd, Vector3(0, 0.3, -0.225)]}

const CL_HAT := Vector3(0, 0.72, 0)

func _clover_tails(col: Color, len := 1.0) -> BM.MB:
	var tails := BM.MB.new()
	for s in [-1, 1]:
		tails.tube([Vector3(s * 0.09, 0.41, 0.08), Vector3(s * 0.19, 0.30, 0.13), Vector3(s * 0.31, 0.17, 0.19), Vector3(s * 0.37, 0.41 - 0.36 * len, 0.24)],
			[Vector2(0.06, 0.016), Vector2(0.095, 0.016), Vector2(0.11, 0.016), Vector2(0.0, 0.0)], 4, dk(col, 0.92))
	return tails

# ---- Gardener: straw hat, watering-can staff, muddy boots
func _s_clover_gardener() -> Dictionary:
	var straw := H("#E6C56A"); var mud := H("#5B3F2A"); var boot := H("#7A5230"); var green := H("#6F9440")
	var parts := _clover({"poncho": green, "boot": boot, "teal": H("#E4B93C")})
	var body: BM.MB = parts["Body"][0]
	# big rubber boots with mud caked on, and a muddy hem
	for s in [-1, 1]:
		body.box(Vector3(s * 0.085, 0.075, -0.02), Vector3(0.13, 0.15, 0.2), boot)
		body.box(Vector3(s * 0.085, 0.14, -0.02), Vector3(0.14, 0.03, 0.2), lt(boot, 0.25))
		body.sphere(Vector3(s * 0.085, 0.03, -0.1), Vector3(0.055, 0.04, 0.045), 6, 3, mud)
	body.tube([Vector3(0, 0.12, 0), Vector3(0, 0.2, 0)], [Vector2(0.335, 0.295), Vector2(0.305, 0.27)], 8, mud)
	for q in [Vector3(-0.13, 0.27, -0.2), Vector3(0.12, 0.2, -0.24), Vector3(0.0, 0.33, -0.17)]:
		body.sphere(q, Vector3(0.04, 0.03, 0.02), 5, 3, mud)
	body.box(Vector3(0.0, 0.3, -0.19), Vector3(0.12, 0.1, 0.02), H("#4E7030"))                        # bib pocket
	# watering-can staff: pole at her right, can hanging on a ring, spout with a rose
	body.tube([Vector3(0.42, 0.0, -0.12), Vector3(0.42, 0.88, -0.12)], [0.022, 0.022], 4, H("#7B5236"))
	var can := H("#7FA7B8")
	body.tube([Vector3(0.52, 0.52, -0.12), Vector3(0.52, 0.66, -0.12)], [0.095, 0.095], 8, [can])
	body.tube([Vector3(0.52, 0.66, -0.12), Vector3(0.52, 0.672, -0.12)], [0.1, 0.1], 8, dk(can, 0.6))
	body.tube([Vector3(0.52, 0.52, -0.12), Vector3(0.52, 0.515, -0.12)], [0.1, 0.1], 8, dk(can, 0.7))
	_ring(body, Vector3(0.46, 0.7, -0.12), 0.06, 0.013, "z", dk(can, 0.7), 0.0, 8, 4)
	body.tube([Vector3(0.58, 0.55, -0.12), Vector3(0.68, 0.7, -0.12), Vector3(0.74, 0.8, -0.12)], [0.025, 0.02, 0.016], 6, can)
	body.cone(Vector3(0.74, 0.8, -0.12), Vector3(0.78, 0.88, -0.12), 0.05, 6, dk(can, 0.8))
	# straw hat: flat brim, domed crown, green ribbon (tilted back like the other hats)
	var hat := BM.MB.new()
	_hx(hat, CL_HAT, 24.0)
	hat.tube([Vector3(0, -0.02, 0), Vector3(0, 0.025, 0)], [Vector2(0.37, 0.36), Vector2(0.27, 0.26)], 10, func(i, k): return straw if k % 2 == 0 else dk(straw, 0.9))
	hat.tube([Vector3(0, 0.02, 0), Vector3(0, 0.09, 0), Vector3(0, 0.17, 0), Vector3(0, 0.21, 0)], [Vector2(0.22, 0.21), Vector2(0.2, 0.19), Vector2(0.17, 0.16), Vector2(0.1, 0.1)], 10, func(i, k): return lt(straw, 0.06) if k % 2 == 0 else straw)
	hat.tube([Vector3(0, 0.03, 0), Vector3(0, 0.075, 0)], [Vector2(0.225, 0.215), Vector2(0.21, 0.2)], 10, H("#3F8F4F"))
	hat.reset()
	# sunflower seed
	var sd := BM.MB.new()
	for k in 8:
		var a := TAU * float(k) / 8.0
		sd.xf = Transform3D(Basis(Vector3.BACK, a), Vector3(0, 0.3, -0.225) + Vector3(cos(a), sin(a), 0) * 0.075)
		sd.box(Vector3.ZERO, Vector3(0.07, 0.04, 0.02), H("#FFD23F"))
	sd.reset()
	sd.sphere(Vector3(0, 0.3, -0.23), Vector3(0.05, 0.05, 0.035), 6, 3, H("#6B4226"))
	parts["Beret"] = [hat, Vector3(0, 0.64, 0)]
	parts["Scarf"] = [_clover_tails(H("#E4B93C"), 0.8), Vector3(0, 0.41, 0.09)]
	parts["Seed"] = [sd, Vector3(0, 0.3, -0.225)]
	return parts

# ---- Mushroom Cap: giant red toadstool hat, mossy cloak
func _s_clover_mushroom_cap() -> Dictionary:
	var moss := H("#4F7D35"); var moss2 := H("#79A83F"); var red := H("#D63B3B"); var cream := H("#FFF1D5")
	var parts := _clover({"poncho": moss, "teal": H("#6E9E3F"), "poncho_fn": func(i, k): return moss2 if k % 3 == 0 else (moss if i == 1 else dk(moss, 0.9))})
	var body: BM.MB = parts["Body"][0]
	for k in 8:
		var a := TAU * (float(k) + 0.4) / 8.0
		body.sphere(Vector3(sin(a) * 0.3, 0.15, -cos(a) * 0.26), Vector3(0.075, 0.06, 0.07), 6, 3, moss2 if k % 2 == 0 else lt(moss2, 0.15))   # moss clumps on the hem
	for s in [-1, 1]:
		body.sphere(Vector3(s * 0.2, 0.37, 0.0), Vector3(0.09, 0.05, 0.09), 6, 3, lt(moss2, 0.1))
	# little mushrooms growing on the cloak
	var mush := [Vector3(-0.16, 0.24, -0.215), Vector3(0.14, 0.31, -0.19), Vector3(-0.07, 0.17, -0.265)]
	for i in 3:
		var m: Vector3 = mush[i]
		var sz := 1.0 - 0.18 * i
		body.tube([m, m + Vector3(0, 0.055 * sz, 0)], [0.018 * sz, 0.016 * sz], 5, cream)
		body.sphere(m + Vector3(0, 0.06 * sz, 0), Vector3(0.055 * sz, 0.035 * sz, 0.055 * sz), 6, 3, red if i != 1 else H("#E8A33A"))
	# the cap: wide flat toadstool dome with cream gills underneath and cream spots
	var cap := BM.MB.new()
	_hx(cap, Vector3(0, 0.98, 0), 20.0)
	cap.sphere(Vector3.ZERO, Vector3(0.5, 0.2, 0.46), 10, 5, func(i, k): return H("#F1E2BD") if i <= 1 else (red if k % 2 == 0 else dk(red, 0.93)))
	var spots := [[-0.2, 0.55], [0.3, 0.7], [0.85, 0.5], [1.5, 0.75], [2.3, 0.55], [3.1, 0.65], [3.9, 0.5], [4.7, 0.68], [5.5, 0.55], [0.0, 0.18], [2.2, 0.25]]
	for sp in spots:
		var th: float = sp[0]
		var ph: float = sp[1]
		var pos := Vector3(sin(ph) * cos(th) * 0.5, cos(ph) * 0.2, sin(ph) * sin(th) * 0.46) * 1.0
		cap.sphere(pos, Vector3(0.065, 0.035, 0.065), 6, 3, cream)
	cap.reset()
	# hanging moss strands instead of scarf tails + a glowing spore mushroom for the Seed
	var sd := BM.MB.new()
	sd.tube([Vector3(0, 0.27, -0.225), Vector3(0, 0.31, -0.225)], [0.016, 0.014], 5, H("#E8F6D8"), Vector3(0, 0, -1), 0.4)
	sd.sphere(Vector3(0, 0.325, -0.225), Vector3(0.06, 0.04, 0.06), 6, 3, H("#CFFFE0"), 0.7)
	parts["Beret"] = [cap, Vector3(0, 0.64, 0)]
	parts["Scarf"] = [_clover_tails(H("#5E8E3A"), 1.0), Vector3(0, 0.41, 0.09)]
	parts["Seed"] = [sd, Vector3(0, 0.3, -0.225)]
	return parts

# ---- Scarecrow: patchwork robe, a crow on the shoulder
func _s_clover_scarecrow() -> Dictionary:
	var straw := H("#E8C547")
	var patches := [H("#B9935A"), H("#7A5A3A"), H("#4C6FA8"), H("#B04A3A"), H("#8A9A4A"), H("#C9B08A")]
	var parts := _clover({"poncho_fn": func(i, k): return patches[(k * 2 + i * 3) % 6], "teal": H("#9A3F36"), "deep": H("#2A1F18"), "boot": H("#3A2A20"), "eye": H("#FFE9A0")})
	var body: BM.MB = parts["Body"][0]
	for k in 12:                                                                       # straw sticking out of the hem and the collar
		var a := TAU * float(k) / 12.0
		body.cone(Vector3(sin(a) * 0.29, 0.16, -cos(a) * 0.25), Vector3(sin(a) * 0.34, 0.03, -cos(a) * 0.3), 0.03, 4, straw)
	for k in 7:
		var a := TAU * (float(k) + 0.5) / 7.0
		body.cone(Vector3(sin(a) * 0.15, 0.44, -cos(a) * 0.13), Vector3(sin(a) * 0.22, 0.52, -cos(a) * 0.2), 0.022, 4, straw)
	for q in [Vector3(-0.12, 0.3, -0.2), Vector3(0.13, 0.2, -0.24)]:                    # stitched patches
		body.box(q, Vector3(0.1, 0.08, 0.014), H("#3A2A20"))
	# the crow: perched on her right shoulder, looking forward
	var ink := H("#22222E")
	body.sphere(Vector3(0.31, 0.44, 0.02), Vector3(0.1, 0.09, 0.14), 6, 3, ink)
	body.sphere(Vector3(0.31, 0.53, -0.09), Vector3(0.065, 0.065, 0.065), 6, 3, ink)
	body.cone(Vector3(0.31, 0.525, -0.14), Vector3(0.31, 0.5, -0.25), 0.036, 4, H("#E8A33A"))
	body.cone(Vector3(0.31, 0.42, 0.13), Vector3(0.31, 0.37, 0.32), 0.06, 4, lt(ink, 0.1))
	body.box(Vector3(0.305, 0.545, -0.135), Vector3(0.016, 0.018, 0.016), H("#FFFFFF"), 0.8)
	body.sphere(Vector3(0.2, 0.4, 0.0), Vector3(0.1, 0.05, 0.1), 6, 3, straw)                 # straw-stuffed shoulder the crow sits on
	# floppy straw hat: drooping brim, bent crown, a red patch, straw poking out underneath
	var hat := BM.MB.new()
	var felt := H("#8A6B3A")
	_hx(hat, CL_HAT, 22.0)
	hat.tube([Vector3(0, -0.02, 0), Vector3(0, 0.02, 0)], [Vector2(0.29, 0.28), Vector2(0.23, 0.22)], 8, [H("#A98A4E")])
	hat.tube([Vector3(0, 0.02, 0), Vector3(0, 0.12, 0), Vector3(0.03, 0.22, 0.0), Vector3(0.12, 0.27, 0.0), Vector3(0.22, 0.22, 0.0)],
		[Vector2(0.2, 0.19), Vector2(0.18, 0.17), Vector2(0.14, 0.14), Vector2(0.1, 0.1), 0.0], 8, felt)
	hat.box(Vector3(0.0, 0.11, -0.185), Vector3(0.08, 0.08, 0.02), H("#B04A3A"))
	hat.tube([Vector3(0, 0.03, 0), Vector3(0, 0.07, 0)], [Vector2(0.205, 0.195), Vector2(0.195, 0.185)], 8, H("#3A2A20"))
	for s in [-1, 1]:
		for j in 3:
			hat.cone(Vector3(s * 0.25, -0.02, -0.06 + j * 0.07), Vector3(s * (0.3 + j * 0.02), -0.14, -0.08 + j * 0.09), 0.02, 4, straw)
	hat.reset()
	# pumpkin instead of the seed
	var sd := BM.MB.new()
	sd.sphere(Vector3(0, 0.3, -0.225), Vector3(0.07, 0.06, 0.07), 7, 4, H("#F2872A"), 0.15)
	sd.box(Vector3(0, 0.365, -0.225), Vector3(0.018, 0.035, 0.018), H("#4E7030"))
	parts["Beret"] = [hat, Vector3(0, 0.64, 0)]
	parts["Scarf"] = [_clover_tails(H("#9A3F36"), 0.9), Vector3(0, 0.41, 0.09)]
	parts["Seed"] = [sd, Vector3(0, 0.3, -0.225)]
	return parts

# ==================================================================================================== VOLT
## Flat tapered wedge in the XY plane (copy of build_models_p5.gd:_seg).
func _seg(b: BM.MB, p0: Vector2, p1: Vector2, w0: float, w1: float, th: float, col: Variant, emit := 0.0) -> void:
	var k := 0.7071
	b.tube([Vector3(p0.x, p0.y, 0), Vector3(p1.x, p1.y, 0)],
		[Vector2(w0 * k, th * k * (1.0 if w0 > 0.0 else 0.3)), Vector2(w1 * k, th * k * (1.0 if w1 > 0.0 else 0.3))], 4, col, Vector3(0, 0, -1), emit)

## The Z-shaped bolt wing. k scales it about the wing pivot (side * 0.3, 0.9).
func _bolt_wing(s: int, col: Color, k := 1.0, emit := 0.15) -> BM.MB:
	var w := BM.MB.new()
	var o := Vector2(s * 0.3, 0.9)
	var f := func(x: float, y: float) -> Vector2: return o + (Vector2(s * x, y) - o) * k
	_seg(w, f.call(0.70, 1.10), f.call(0.40, 0.985), 0.0, 0.16 * k, 0.07 * k, col, emit)
	_seg(w, f.call(0.46, 1.0), f.call(0.58, 0.9), 0.16 * k, 0.16 * k, 0.07 * k, dk(col, 0.9), emit)
	_seg(w, f.call(0.56, 0.92), f.call(0.28, 0.77), 0.16 * k, 0.0, 0.07 * k, dk(col, 0.96), emit)
	return w

## Volt base without helmet/wings (copy of _wiz_volt): jacket, legs, face void, arms, gem.
func _volt(p: Dictionary) -> Dictionary:
	var q := _pal({"jk": V_YEL, "boot": V_NAVY, "leg": lt(V_NAVY, 0.06), "mitt": V_TEAL, "teal": V_TEAL, "gem": V_CYAN, "eye": IVORY, "sleeve": null}, p)
	var jk: Color = q["jk"]
	var body := BM.MB.new()
	for s in [-1, 1]:
		body.box(Vector3(s * 0.115, 0.085, -0.03), Vector3(0.21, 0.17, 0.3), q["boot"])
		body.box(Vector3(s * 0.105, 0.22, 0.0), Vector3(0.15, 0.12, 0.17), q["leg"], 0.0, Vector2(1.0, 1.0))
	body.box(Vector3(0, 0.34, 0), Vector3(0.48, 0.17, 0.34), dk(jk, 0.88), 0.0, Vector2(0.96, 0.96))
	body.box(Vector3(0, 0.46, 0), Vector3(0.48, 0.12, 0.33), dk(jk, 0.94), 0.0, Vector2(0.98, 0.98))
	body.box(Vector3(0, 0.56, 0), Vector3(0.44, 0.1, 0.34), lt(dk(jk, 0.94), 0.05), 0.0, Vector2(1.12, 1.12))
	var arms := []
	var sl: Color = q["sleeve"] if q["sleeve"] != null else dk(jk, 0.94)
	for s in [-1, 1]:
		var a := BM.MB.new()
		a.T(Vector3(s * 0.31, 0.42, 0), Vector3(0, 0, s * 16))
		a.box(Vector3.ZERO, Vector3(0.16, 0.27, 0.2), sl, 0.0, Vector2(0.85, 0.9))
		a.reset()
		a.T(Vector3(s * 0.345, 0.285, -0.015), Vector3(0, 0, s * 14))
		a.box(Vector3.ZERO, Vector3(0.2, 0.14, 0.2), q["mitt"])
		a.reset()
		arms.append(a)
	var gem := BM.MB.new()
	gem.crystal(Vector3(0, 0.45, -0.185), 0.055, 0.075, 0.075, 4, q["gem"], 0.6)
	return {"Body": [body, Vector3.ZERO], "ArmL": [arms[0], Vector3(-0.29, 0.52, 0)], "ArmR": [arms[1], Vector3(0.29, 0.52, 0)], "Gem": [gem, Vector3(0, 0.45, -0.185)]}

## Face void + eyes that every Volt headgear sits on.
func _volt_face(helm: BM.MB, eye: Color = IVORY) -> void:
	helm.sphere(Vector3(0, 0.65, -0.01), Vector3(0.215, 0.19, 0.2), 8, 4, V_NAVY)
	for s in [-1, 1]:
		helm.box(Vector3(s * 0.07, 0.70, -0.2), Vector3(0.055, 0.13, 0.03), eye, 0.5)

func _volt_wings(parts: Dictionary, wl: BM.MB, wr: BM.MB) -> void:
	parts["WingL"] = [wl, Vector3(-0.3, 0.9, 0)]
	parts["WingR"] = [wr, Vector3(0.3, 0.9, 0)]

# ---- Courier: running gear, satchel, lightning-bolt cap (winged)
func _s_volt_courier() -> Dictionary:
	var orange := H("#FF7A2E"); var cream := H("#F4F1E0"); var leather := H("#8A5A34"); var teal := H("#1B8FB5")
	var parts := _volt({"jk": orange, "boot": H("#F2F4FF"), "leg": H("#2F3B5C"), "mitt": H("#F2F4FF"), "gem": H("#FFE339")})
	var body: BM.MB = parts["Body"][0]
	# running shoes: orange soles and a toe cap
	for s in [-1, 1]:
		body.box(Vector3(s * 0.115, 0.02, -0.03), Vector3(0.22, 0.04, 0.31), orange)
		body.box(Vector3(s * 0.115, 0.1, -0.15), Vector3(0.14, 0.07, 0.04), teal)
	# reflective stripes round the jacket
	body.box(Vector3(0, 0.30, 0), Vector3(0.5, 0.022, 0.36), cream, 0.35)
	body.box(Vector3(0, 0.47, 0), Vector3(0.49, 0.022, 0.345), cream, 0.35)
	# messenger bag: strap across the chest, bag at the left hip
	body.tube([Vector3(0.2, 0.59, -0.1), Vector3(0.06, 0.45, -0.185), Vector3(-0.1, 0.35, -0.19), Vector3(-0.255, 0.26, -0.1)], [0.028, 0.028, 0.028, 0.028], 4, dk(leather, 0.8))
	body.box(Vector3(-0.29, 0.25, 0.02), Vector3(0.1, 0.2, 0.26), leather)
	body.box(Vector3(-0.29, 0.325, 0.02), Vector3(0.108, 0.07, 0.272), dk(leather, 0.78))
	body.box(Vector3(-0.343, 0.3, 0.02), Vector3(0.012, 0.03, 0.05), BRASS)
	# cap: dome, backwards visor, bolt badge on the front
	var helm := BM.MB.new()
	_volt_face(helm)
	helm.sphere(Vector3(0, 0.835, 0.0), Vector3(0.245, 0.125, 0.235), 8, 4, func(i, k): return lt(teal, 0.1) if i >= 3 else teal)
	helm.tube([Vector3(0, 0.74, 0.15), Vector3(0, 0.745, 0.33)], [Vector2(0.17, 0.016), Vector2(0.15, 0.014)], 4, dk(teal, 0.8))
	helm.tube([Vector3(0, 0.745, 0), Vector3(0, 0.755, 0.0)], [0.25, 0.245], 8, dk(teal, 0.75))
	var bolt := V_YEL
	_seg(helm, Vector2(0.03, 0.93), Vector2(-0.02, 0.87), 0.05, 0.06, 0.03, bolt, 0.4)
	helm.xf = Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.226))
	_seg(helm, Vector2(0.03, 0.93), Vector2(-0.025, 0.875), 0.05, 0.05, 0.028, bolt, 0.5)
	_seg(helm, Vector2(-0.025, 0.875), Vector2(0.025, 0.875), 0.05, 0.05, 0.028, bolt, 0.5)
	_seg(helm, Vector2(0.025, 0.875), Vector2(-0.03, 0.81), 0.05, 0.0, 0.028, bolt, 0.5)
	helm.reset()
	parts["Helm"] = [helm, Vector3(0, 0.77, 0)]
	# small winged-cap wings
	_volt_wings(parts, _bolt_wing(-1, V_YEL, 0.55), _bolt_wing(1, V_YEL, 0.55))
	return parts

# ---- Thundercloud: robe of dark cloud, rain falling off the hem (static drops)
func _s_volt_thundercloud() -> Dictionary:
	var dark := H("#4B5068"); var mid := H("#656C88"); var top := H("#8A92B0"); var under := H("#363A4E")
	var parts := _volt({"jk": dark, "boot": under, "leg": under, "mitt": H("#E6ECFA"), "sleeve": mid, "gem": H("#FFF07A")})
	var body: BM.MB = parts["Body"][0]
	body.xf = Transform3D.IDENTITY
	# billowing cloud robe over the jacket: overlapping puffs, darker underneath, lighter on top
	var puffs := [[Vector3(0, 0.3, 0), Vector3(0.3, 0.17, 0.26)], [Vector3(-0.22, 0.24, 0.04), Vector3(0.17, 0.12, 0.16)], [Vector3(0.22, 0.24, -0.02), Vector3(0.17, 0.12, 0.17)],
		[Vector3(0.0, 0.2, -0.2), Vector3(0.2, 0.11, 0.13)], [Vector3(-0.12, 0.2, 0.2), Vector3(0.18, 0.1, 0.12)], [Vector3(0.14, 0.2, 0.2), Vector3(0.15, 0.1, 0.12)],
		[Vector3(0, 0.46, 0), Vector3(0.24, 0.14, 0.21)], [Vector3(-0.2, 0.42, -0.06), Vector3(0.13, 0.1, 0.13)], [Vector3(0.2, 0.42, -0.05), Vector3(0.13, 0.1, 0.13)]]
	for pf in puffs:
		body.sphere(pf[0], pf[1], 6, 3, func(i, k): return under if i == 0 else (top if i >= 2 else mid))
	# rain: drops falling from the hem to the ground, a puddle underneath
	var drop := H("#9FDDFF")
	for k in 20:
		var a := TAU * (float(k) + (0.35 if k % 2 == 0 else 0.0)) / 20.0
		var r := 0.27 + (k % 3) * 0.05
		var h := 0.2 - (k % 4) * 0.035
		body.box(Vector3(sin(a) * r, 0.2 - h * 0.5 + (k % 2) * 0.01, -cos(a) * r), Vector3(0.022, h, 0.022), drop, 0.6)
	body.tube([Vector3(0, 0.004, 0), Vector3(0, 0.014, 0)], [Vector2(0.52, 0.5), Vector2(0.5, 0.48)], 10, H("#5DA8D6"), Vector3(0, 0, -1), 0.15)
	# cloud hat with a bolt through it
	var helm := BM.MB.new()
	_volt_face(helm)
	var hp := [[Vector3(-0.15, 0.86, 0.0), Vector3(0.2, 0.13, 0.2)], [Vector3(0.15, 0.86, 0.0), Vector3(0.2, 0.13, 0.2)], [Vector3(0, 0.95, 0.02), Vector3(0.2, 0.13, 0.19)], [Vector3(0, 0.84, 0.17), Vector3(0.2, 0.11, 0.12)], [Vector3(0, 0.86, -0.14), Vector3(0.16, 0.09, 0.1)]]
	for pf in hp:
		helm.sphere(pf[0], pf[1], 6, 3, func(i, k): return top if i >= 2 else (dark if i >= 1 else under))
	helm.xf = Transform3D(Basis.IDENTITY, Vector3(0.1, 0, -0.17))
	_seg(helm, Vector2(0.02, 1.0), Vector2(-0.03, 0.92), 0.06, 0.06, 0.03, V_YEL, 0.9)
	_seg(helm, Vector2(-0.03, 0.92), Vector2(0.03, 0.92), 0.06, 0.06, 0.03, V_YEL, 0.9)
	_seg(helm, Vector2(0.03, 0.92), Vector2(-0.03, 0.83), 0.06, 0.0, 0.03, V_YEL, 0.9)
	helm.reset()
	parts["Helm"] = [helm, Vector3(0, 0.77, 0)]
	# wings: flapping storm puffs, each with a bolt hanging underneath
	var wl := BM.MB.new()
	var wr := BM.MB.new()
	var wm := [wl, wr]
	for i in 2:
		var s := -1 if i == 0 else 1
		var w: BM.MB = wm[i]
		for pf in [[Vector3(s * 0.52, 0.97, 0), Vector3(0.14, 0.1, 0.1)], [Vector3(s * 0.4, 0.93, 0), Vector3(0.12, 0.09, 0.09)], [Vector3(s * 0.62, 1.03, 0), Vector3(0.1, 0.08, 0.08)], [Vector3(s * 0.47, 1.04, 0), Vector3(0.1, 0.08, 0.09)]]:
			w.sphere(pf[0], pf[1], 6, 3, func(j, k): return top if j >= 2 else (mid if j >= 1 else under))
		_seg(w, Vector2(s * 0.5, 0.9), Vector2(s * 0.46, 0.83), 0.07, 0.07, 0.04, V_YEL, 0.9)
		_seg(w, Vector2(s * 0.46, 0.83), Vector2(s * 0.52, 0.77), 0.07, 0.0, 0.04, V_YEL, 0.9)
	_volt_wings(parts, wl, wr)
	return parts

# ---- Tin Rod: dented armour, lightning rod on the helmet
func _s_volt_tin_rod() -> Dictionary:
	var tin := H("#AAB2C4"); var tin2 := H("#8A92A6"); var rust := H("#9A6A3E"); var copper := H("#C7773A")
	var parts := _volt({"jk": tin, "boot": tin2, "leg": H("#6B7388"), "mitt": tin2, "sleeve": lt(tin, 0.04), "gem": H("#FFE339")})
	var body: BM.MB = parts["Body"][0]
	# riveted plates, a belt, dents (dark tilted facets) and rust patches
	for y in [0.3, 0.46]:
		for s in [-1, 1]:
			body.box(Vector3(s * 0.2, y, -0.17 - (0.0 if y < 0.4 else 0.0)), Vector3(0.03, 0.03, 0.03), lt(tin, 0.3))
	body.box(Vector3(0, 0.27, 0), Vector3(0.5, 0.04, 0.35), dk(tin2, 0.7))
	body.box(Vector3(0, 0.27, -0.18), Vector3(0.07, 0.06, 0.02), BRASS)
	body.T(Vector3(-0.1, 0.4, -0.17), Vector3(20, 0, 25))
	body.box(Vector3.ZERO, Vector3(0.14, 0.1, 0.03), dk(tin, 0.65))
	body.T(Vector3(0.12, 0.33, -0.172), Vector3(-15, 10, -20))
	body.box(Vector3.ZERO, Vector3(0.1, 0.08, 0.03), dk(tin, 0.7))
	body.T(Vector3(0.2, 0.5, -0.12), Vector3(0, 0, 0))
	body.box(Vector3.ZERO, Vector3(0.09, 0.08, 0.1), rust)
	body.reset()
	body.box(Vector3(-0.22, 0.2, -0.05), Vector3(0.05, 0.06, 0.2), rust)
	for s in [-1, 1]:
		body.box(Vector3(s * 0.28, 0.58, 0.0), Vector3(0.16, 0.07, 0.24), lt(tin, 0.1))          # pauldrons
		body.box(Vector3(s * 0.115, 0.04, -0.03), Vector3(0.23, 0.04, 0.32), dk(tin2, 0.7))        # boot soles
	# bucket-style tin helmet, dented, with a long lightning rod and a spark on the tip
	var helm := BM.MB.new()
	_volt_face(helm, H("#FFE9A0"))
	helm.T(Vector3(0, 0.77, 0.0), Vector3(8, 0, 0))
	helm.tube([Vector3(0, -0.06, 0), Vector3(0, 0.0, 0), Vector3(0, 0.12, 0), Vector3(0, 0.22, 0)], [Vector2(0.34, 0.3), Vector2(0.27, 0.24), Vector2(0.25, 0.22), Vector2(0.2, 0.18)], 8,
		func(i, k): return lt(tin, 0.12) if i == 0 else (dk(tin, 0.86) if (k + i) % 3 == 0 else tin))
	helm.tube([Vector3(0, 0.22, 0), Vector3(0, 0.235, 0)], [Vector2(0.2, 0.18), Vector2(0.16, 0.15)], 8, dk(tin2, 0.7))
	helm.T(Vector3(-0.12, 0.88, -0.17), Vector3(10, 0, 30))
	helm.box(Vector3.ZERO, Vector3(0.1, 0.08, 0.03), dk(tin, 0.6))
	helm.reset()
	helm.T(Vector3(0, 0.77, 0.0), Vector3(8, 0, 0))
	helm.box(Vector3(0, 0.235, 0), Vector3(0.07, 0.04, 0.07), BRASS)
	helm.tube([Vector3(0, 0.24, 0), Vector3(0, 0.5, 0)], [0.016, 0.012], 4, H("#C9CFDC"))
	helm.sphere(Vector3(0, 0.52, 0), Vector3(0.045, 0.045, 0.045), 6, 3, H("#E8EAF4"))
	helm.crystal(Vector3(0, 0.62, 0), 0.04, 0.06, 0.07, 4, V_YEL, 1.0)
	for s in [-1, 1]:
		_seg(helm, Vector2(0, 0.34), Vector2(s * 0.08, 0.28), 0.02, 0.012, 0.02, copper)
	helm.reset()
	parts["Helm"] = [helm, Vector3(0, 0.77, 0)]
	# copper bolt wings, thinner than the original
	_volt_wings(parts, _bolt_wing(-1, copper, 0.8, 0.3), _bolt_wing(1, copper, 0.8, 0.3))
	return parts

# ==================================================================================================== DUSK
func _dusk_crescent(col: Color, k := 1.0, emit := 0.2) -> BM.MB:
	var cres := BM.MB.new()
	var c := Vector2(0.0, 0.96)
	var pts := 11
	var a0 := deg_to_rad(58.0)
	var a1 := deg_to_rad(362.0)
	var path: Array = []
	var radii: Array = []
	for i in pts:
		var u := float(i) / (pts - 1)
		var a := lerpf(a0, a1, u)
		var rm := (0.3 + 0.03 * sin(u * PI)) * k
		path.append(Vector3(c.x - cos(a) * rm, c.y + sin(a) * rm, 0.07))
		var wd := 0.14 * pow(sin(u * PI), 0.7) * k
		radii.append(Vector2(wd * 1.414, wd * 0.8 * 1.414))
	cres.tube(path, radii, 4, func(i, kk): return lt(col, 0.12) if (i + kk) % 3 == 0 else (col if (i + kk) % 3 == 1 else dk(col, 0.92)), Vector3(0, 0, -1), emit)
	return cres

## Dusk base (copy of _wiz_dusk, palette-parametrised).
func _dusk(p: Dictionary) -> Dictionary:
	var q := _pal({"robe": D_ROBE, "hem": D_HEM, "mint": D_MINT, "void": D_VOID, "eye": IVORY, "eye_h": 0.095, "hem_emit": 0.0, "hood": null,
		"hand": null, "gem": D_MINT}, p)
	var robe: Color = lt(q["robe"], 0.08)
	var hem: Color = q["hem"]
	var he: float = q["hem_emit"]
	var body := BM.MB.new()
	body.tube([Vector3(0, 0.1, 0), Vector3(0, 0.19, 0), Vector3(0, 0.3, 0), Vector3(0, 0.42, 0), Vector3(0, 0.46, 0)],
		[Vector2(0.32, 0.3), Vector2(0.31, 0.29), Vector2(0.23, 0.215), Vector2(0.14, 0.13), Vector2(0.12, 0.11)], 8,
		func(i, k):
			if i == 0: return hem if k % 2 == 0 else dk(hem, 0.9)
			return lt(robe, 0.05) if (k == 1 or k == 7) else (dk(robe, 0.9) if k == 4 else robe), Vector3(0, 0, -1), 0.0)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		body.cone(Vector3(sin(a) * 0.265, 0.11, -cos(a) * 0.265), Vector3(sin(a) * 0.27, 0.04, -cos(a) * 0.27), 0.09, 4, dk(hem, 0.96), he)
	body.tube([Vector3(0, 0.41, 0), Vector3(0, 0.47, 0), Vector3(0, 0.52, 0)],
		[Vector2(0.2, 0.18), Vector2(0.19, 0.17), Vector2(0.13, 0.12)], 8, lt(q["robe"], 0.2))
	var hood := BM.MB.new()
	var hc: Color = q["hood"] if q["hood"] != null else q["robe"]
	hood.sphere(Vector3(0, 0.7, 0.01), Vector3(0.325, 0.25, 0.3), 8, 4, func(i, k): return lt(hc, 0.05) if i == 1 else hc)
	hood.sphere(Vector3(0, 0.67, -0.16), Vector3(0.2, 0.16, 0.14), 8, 4, q["void"])
	for s in [-1, 1]:
		hood.box(Vector3(s * 0.065, 0.675, -0.3), Vector3(0.045, q["eye_h"], 0.03), q["eye"], 0.5)
	var hcol: Color = q["hand"] if q["hand"] != null else lt(q["robe"], 0.12)
	var hl := BM.MB.new()
	hl.sphere(Vector3(-0.3, 0.33, -0.04), Vector3(0.07, 0.06, 0.065), 6, 3, hcol)
	var hr := BM.MB.new()
	hr.sphere(Vector3(0.3, 0.33, -0.04), Vector3(0.07, 0.06, 0.065), 6, 3, hcol)
	var gem := BM.MB.new()
	gem.crystal(Vector3(0, 0.4, -0.17), 0.05, 0.075, 0.075, 4, q["gem"], 0.6)
	return {"Body": [body, Vector3.ZERO], "Hood": [hood, Vector3(0, 0.5, 0)], "Crescent": [_dusk_crescent(q["mint"]), Vector3(0, 0.95, 0.07)],
		"HandL": [hl, Vector3(-0.3, 0.33, -0.04)], "HandR": [hr, Vector3(0.3, 0.33, -0.04)], "Gem": [gem, Vector3(0, 0.4, -0.17)]}

# ---- Night Owl: feathered cloak, big round glasses
func _s_dusk_night_owl() -> Dictionary:
	var bro := H("#7A5A3E"); var cream := H("#EBDDBB"); var dkb := H("#4E3724"); var gold := H("#F2D27A")
	var parts := _dusk({"robe": bro, "hem": cream, "mint": gold, "void": H("#1B1418"), "eye": H("#FFF3C8"), "gem": H("#FFB020"), "hood": H("#6F5238")})
	var body: BM.MB = parts["Body"][0]
	# rows of overlapping feathers (pointed diamonds hanging down)
	var rows := [[0.2, 0.305, 10], [0.3, 0.245, 9], [0.4, 0.17, 7]]
	for ri in rows.size():
		var y: float = rows[ri][0]
		var r: float = rows[ri][1]
		var n: int = rows[ri][2]
		for k in n:
			var a := TAU * (float(k) + 0.5 * (ri % 2)) / n
			var col: Color = cream if (k + ri) % 3 == 0 else (dkb if (k + ri) % 3 == 1 else lt(bro, 0.1))
			body.T(Vector3(sin(a) * r, y, -cos(a) * r), Vector3(0, -rad_to_deg(a), 0))
			body.crystal(Vector3.ZERO, 0.075, 0.115, 0.03, 4, col)
	body.reset()
	var hood: BM.MB = parts["Hood"][0]
	# ear tufts and big round gold glasses
	for s in [-1, 1]:
		hood.cone(Vector3(s * 0.17, 0.9, -0.02), Vector3(s * 0.25, 1.06, 0.0), 0.06, 4, dkb)
		_ring(hood, Vector3(s * 0.082, 0.675, -0.32), 0.078, 0.014, "z", gold, 0.15, 10, 4)
	hood.box(Vector3(0, 0.68, -0.32), Vector3(0.05, 0.014, 0.014), gold)
	for s in [-1, 1]:
		hood.tube([Vector3(s * 0.16, 0.68, -0.31), Vector3(s * 0.23, 0.69, -0.2)], [0.01, 0.01], 4, gold)
	return parts

# ---- Eclipse: black robe with a burning gold rim, dark-sun halo
func _s_dusk_eclipse() -> Dictionary:
	var blk := H("#101018"); var gold := H("#FFB020"); var flame := H("#FF7A1F")
	var parts := _dusk({"robe": blk, "hem": gold, "hem_emit": 0.9, "mint": gold, "void": H("#05050A"), "eye": H("#FFE9A0"), "gem": gold, "hood": H("#16161F"), "hand": H("#1C1C28")})
	var body: BM.MB = parts["Body"][0]
	# gold rim on the collar and a golden seam down the front
	body.tube([Vector3(0, 0.425, 0), Vector3(0, 0.445, 0)], [Vector2(0.215, 0.195), Vector2(0.205, 0.185)], 8, gold, Vector3(0, 0, -1), 0.9)
	_bar(body, Vector3(0, 0.2, -0.275), Vector3(0, 0.4, -0.2), 0.012, gold, 0.9)
	for s in [-1, 1]:
		_bar(body, Vector3(s * 0.2, 0.12, -0.22), Vector3(s * 0.12, 0.38, -0.16), 0.008, flame, 0.9)
	var hood: BM.MB = parts["Hood"][0]
	_ring(hood, Vector3(0, 0.68, -0.25), 0.21, 0.017, "z", gold, 1.0, 14, 4, 0.18)
	# halo: a black disc ringed with a burning gold corona and short rays (replaces the crescent)
	var h := BM.MB.new()
	var c := Vector3(0, 0.96, 0.07)
	h.tube([c + Vector3(0, 0, 0.02), c - Vector3(0, 0, 0.02)], [0.29, 0.29], 12, H("#07070C"), Vector3(0, 1, 0))
	_ring(h, c + Vector3(0, 0, -0.01), 0.31, 0.04, "z", gold, 1.0, 14, 4)
	_ring(h, c + Vector3(0, 0, -0.02), 0.34, 0.015, "z", flame, 1.0, 14, 4)
	for k in 12:
		var a := TAU * float(k) / 12.0
		var rr := 0.45 if k % 2 == 0 else 0.4
		h.cone(c + Vector3(cos(a), sin(a), 0) * 0.33, c + Vector3(cos(a), sin(a), 0) * rr, 0.035, 4, gold, 1.0)
	parts["Crescent"] = [h, Vector3(0, 0.95, 0.07)]
	return parts

# ---- Sleepwalker: nightgown, nightcap, pillow under one arm
func _s_dusk_sleepwalker() -> Dictionary:
	var gown := H("#CAD8FF"); var frill := H("#FFF1D5"); var capc := H("#7C8FE8"); var pillow := H("#FFE6EC")
	var parts := _dusk({"robe": gown, "hem": frill, "mint": H("#FFE9A0"), "void": H("#171B3D"), "eye": H("#FFF1D5"), "eye_h": 0.03, "gem": H("#FFB6C8"), "hood": capc, "hand": lt(gown, 0.3)})
	var body: BM.MB = parts["Body"][0]
	# lace trim and a ribbon bow at the neck
	body.tube([Vector3(0, 0.3, 0), Vector3(0, 0.322, 0)], [Vector2(0.235, 0.218), Vector2(0.232, 0.215)], 8, frill)
	for k in 3:
		body.crystal(Vector3((k - 1) * 0.07, 0.36, -0.18), 0.03, 0.04, 0.04, 4, H("#FF9FBE") if k != 1 else H("#FFD1DE"))
	var hood: BM.MB = parts["Hood"][0]
	# nightcap: fluffy band round the hood, long floppy tip falling backwards with a pompom
	_ring(hood, Vector3(0, 0.84, 0.0), 0.255, 0.045, "y", frill, 0.0, 12, 6, 0.235)
	hood.tube([Vector3(0, 0.88, 0.0), Vector3(0.0, 0.98, 0.0), Vector3(0.1, 1.06, 0.02), Vector3(0.22, 1.04, 0.02), Vector3(0.32, 0.94, 0.02), Vector3(0.36, 0.8, 0.02)],
		[Vector2(0.19, 0.17), Vector2(0.16, 0.15), Vector2(0.13, 0.12), Vector2(0.1, 0.09), Vector2(0.075, 0.07), 0.0], 8, func(i, k): return lt(capc, 0.3) if k % 2 == 0 else dk(capc, 0.9))
	hood.sphere(Vector3(0.365, 0.76, 0.02), Vector3(0.075, 0.075, 0.075), 6, 3, frill)
	# pillow clutched under the left arm (rides with the hand part)
	var hl: BM.MB = parts["HandL"][0]
	hl.T(Vector3(-0.3, 0.27, -0.11), Vector3(8, 25, 18))
	hl.box(Vector3.ZERO, Vector3(0.3, 0.16, 0.22), pillow)
	hl.box(Vector3(0, 0.0, 0), Vector3(0.31, 0.04, 0.23), lt(pillow, 0.3))
	hl.box(Vector3(0, 0.08, 0), Vector3(0.22, 0.02, 0.16), H("#FFC9D6"))
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			hl.sphere(Vector3(sx * 0.15, 0.0, sz * 0.11), Vector3(0.035, 0.035, 0.035), 5, 3, H("#FF9FBE"))
	hl.reset()
	parts["Crescent"] = [_dusk_crescent(H("#FFE9A0"), 0.75, 0.3), Vector3(0, 0.95, 0.07)]
	return parts
