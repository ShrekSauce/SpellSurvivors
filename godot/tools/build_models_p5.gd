extends SceneTree
## Wizards 5 and 6: Volt (storm) and Dusk (moon) -> models/wizard_volt.tscn, wizard_dusk.tscn.
## Run: godot --headless --path godot --script res://tools/build_models_p5.gd
## Same conventions as tools/build_models.gd (feet at origin, -Z forward, vertex colours, UV.x emission mask, named
## part nodes whose origins are the pivots for scenes/wizard_anim.gd). MERGES into models/manifest.json, so run it
## after build_models.gd (which rewrites the manifest from scratch); models/build.sh keeps that order.
##  Volt parts : Body, Helm, WingL, WingR, ArmL, ArmR, Gem
##  Dusk parts : Body, Hood, Crescent, HandL, HandR, Gem
## Dusk's robe is a deeper indigo than the sheet's purple #492578 (approved) so it does not blend with the plum enemies.

const BM := preload("res://tools/build_models.gd")
const OUT := "res://models/"

var V_TEAL := BM.H("#006A86"); var V_YEL := BM.H("#FFE339"); var V_CYAN := BM.H("#91F6FF"); var V_NAVY := BM.H("#142742")
var D_ROBE := BM.H("#2B2F6B"); var D_HEM := BM.H("#6F7BC8"); var D_MINT := BM.H("#AEFFDB"); var D_VOID := BM.H("#0F1233")
var IVORY := BM.H("#FFF1D5")

var _mat: ShaderMaterial
var _manifest := {}

func _init() -> void:
	_mat = load(OUT + "model_vc.tres")
	var mf := FileAccess.open(OUT + "manifest.json", FileAccess.READ)
	if mf:
		_manifest = JSON.parse_string(mf.get_as_text())
		mf.close()
	_save_wizard("volt", _wiz_volt())
	_save_wizard("dusk", _wiz_dusk())
	var f := FileAccess.open(OUT + "manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_manifest, "\t"))
	f.close()
	print("p5 wizards built")
	quit()

func _save_wizard(nm: String, parts: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Wizard" + nm.capitalize()
	var total := 0
	for pn in parts:
		var b: BM.MB = parts[pn][0]
		var pivot: Vector3 = parts[pn][1]
		var mi := MeshInstance3D.new()
		mi.name = pn
		mi.mesh = b.to_mesh(_mat, pivot, 1.0)
		mi.position = pivot
		root.add_child(mi)
		mi.owner = root
		total += b.tris()
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, OUT + "wizard_" + nm + ".tscn")
	_manifest["wizard_" + nm] = {"tris": total, "parts": parts.keys(), "forward": "-Z"}
	print("wizard_%s: %d tris" % [nm, total])
	root.free()

## Flat tapered wedge in the XY plane (one lightning segment / crescent piece): widths and thickness at both ends.
func _seg(b: BM.MB, p0: Vector2, p1: Vector2, w0: float, w1: float, th: float, col: Variant, emit := 0.0) -> void:
	var k := 0.7071
	b.tube([Vector3(p0.x, p0.y, 0), Vector3(p1.x, p1.y, 0)],
		[Vector2(w0 * k, th * k * (1.0 if w0 > 0.0 else 0.3)), Vector2(w1 * k, th * k * (1.0 if w1 > 0.0 else 0.3))], 4, col, Vector3(0, 0, -1), emit)

# ---------------------------------------------------------------- volt
func _wiz_volt() -> Dictionary:
	# 3-head storm mage: wide flat-topped petrol helmet over a dark face void, huge yellow zigzag bolts for
	# wings, cropped yellow jacket with a cyan gem, teal mitts, navy legs and box boots.
	var body := BM.MB.new()
	for s in [-1, 1]:
		body.box(Vector3(s * 0.115, 0.085, -0.03), Vector3(0.21, 0.17, 0.3), V_NAVY)
		body.box(Vector3(s * 0.105, 0.22, 0.0), Vector3(0.15, 0.12, 0.17), BM.lt(V_NAVY, 0.06), 0.0, Vector2(1.0, 1.0))
	var jk := BM.dk(V_YEL, 0.94)
	# cropped jacket: flared hem, chest, then a big open collar
	body.box(Vector3(0, 0.34, 0), Vector3(0.48, 0.17, 0.34), BM.dk(V_YEL, 0.88), 0.0, Vector2(0.96, 0.96))
	body.box(Vector3(0, 0.46, 0), Vector3(0.48, 0.12, 0.33), jk, 0.0, Vector2(0.98, 0.98))
	body.box(Vector3(0, 0.56, 0), Vector3(0.44, 0.1, 0.34), BM.lt(jk, 0.05), 0.0, Vector2(1.12, 1.12))
	# face void under the helmet + two ivory eyes
	var helm := BM.MB.new()
	helm.sphere(Vector3(0, 0.65, -0.01), Vector3(0.215, 0.19, 0.2), 8, 4, V_NAVY)
	for s in [-1, 1]:
		helm.box(Vector3(s * 0.07, 0.70, -0.2), Vector3(0.055, 0.13, 0.03), IVORY, 0.5)
	# helmet: wide octagonal brim, flat top, tilted back a little so the face reads from the game camera
	helm.T(Vector3(0, 0.77, 0.0), Vector3(10, 0, 0))
	helm.tube([Vector3(0, -0.06, 0.0), Vector3(0, -0.01, 0.0), Vector3(0, 0.05, 0.0), Vector3(0, 0.23, 0.0)],
		[Vector2(0.4, 0.36), Vector2(0.385, 0.35), Vector2(0.3, 0.27), Vector2(0.22, 0.2)], 8,
		func(i, k): return BM.lt(V_TEAL, 0.12) if i == 2 else (BM.dk(V_TEAL, 0.9) if i == 0 else V_TEAL))
	helm.reset()
	var arms := []
	for s in [-1, 1]:
		var a := BM.MB.new()
		a.T(Vector3(s * 0.31, 0.42, 0), Vector3(0, 0, s * 16))
		a.box(Vector3.ZERO, Vector3(0.16, 0.27, 0.2), jk, 0.0, Vector2(0.85, 0.9))
		a.reset()
		a.T(Vector3(s * 0.345, 0.285, -0.015), Vector3(0, 0, s * 14))
		a.box(Vector3.ZERO, Vector3(0.2, 0.14, 0.2), V_TEAL)
		arms.append(a)
	var wings := []
	for s in [-1, 1]:
		var w := BM.MB.new()
		# Z-shaped bolt: top arm sweeps in, middle kicks out, tail drops to a point beside the helmet
		_seg(w, Vector2(s * 0.70, 1.10), Vector2(s * 0.40, 0.985), 0.0, 0.16, 0.07, V_YEL, 0.15)
		_seg(w, Vector2(s * 0.46, 1.0), Vector2(s * 0.58, 0.9), 0.16, 0.16, 0.07, BM.dk(V_YEL, 0.9), 0.15)
		_seg(w, Vector2(s * 0.56, 0.92), Vector2(s * 0.28, 0.77), 0.16, 0.0, 0.07, BM.dk(V_YEL, 0.96), 0.15)
		wings.append(w)
	var gem := BM.MB.new()
	gem.crystal(Vector3(0, 0.45, -0.185), 0.055, 0.075, 0.075, 4, V_CYAN, 0.6)
	return {"Body": [body, Vector3.ZERO], "Helm": [helm, Vector3(0, 0.77, 0)],
		"WingL": [wings[0], Vector3(-0.3, 0.9, 0)], "WingR": [wings[1], Vector3(0.3, 0.9, 0)],
		"ArmL": [arms[0], Vector3(-0.29, 0.52, 0)], "ArmR": [arms[1], Vector3(0.29, 0.52, 0)],
		"Gem": [gem, Vector3(0, 0.45, -0.185)]}

# ---------------------------------------------------------------- dusk
func _wiz_dusk() -> Dictionary:
	# 3.4-head moon mage: floating (footless) bell robe with a pale scalloped hem, round hood with a dark face
	# void, floating fists, a chunky mint crescent behind the hood (horns open to the right).
	var robe := BM.lt(D_ROBE, 0.08)
	var body := BM.MB.new()
	body.tube([Vector3(0, 0.1, 0), Vector3(0, 0.19, 0), Vector3(0, 0.3, 0), Vector3(0, 0.42, 0), Vector3(0, 0.46, 0)],
		[Vector2(0.32, 0.3), Vector2(0.31, 0.29), Vector2(0.23, 0.215), Vector2(0.14, 0.13), Vector2(0.12, 0.11)], 8,
		func(i, k):
			if i == 0: return D_HEM if k % 2 == 0 else BM.dk(D_HEM, 0.9)
			return BM.lt(robe, 0.05) if (k == 1 or k == 7) else (BM.dk(robe, 0.9) if k == 4 else robe))
	# scalloped hem: pale points hanging below the band
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		body.cone(Vector3(sin(a) * 0.265, 0.11, -cos(a) * 0.265), Vector3(sin(a) * 0.27, 0.04, -cos(a) * 0.27), 0.09, 4, BM.dk(D_HEM, 0.96))
	# mantle collar
	body.tube([Vector3(0, 0.41, 0), Vector3(0, 0.47, 0), Vector3(0, 0.52, 0)],
		[Vector2(0.2, 0.18), Vector2(0.19, 0.17), Vector2(0.13, 0.12)], 8, BM.lt(D_ROBE, 0.2))
	var hood := BM.MB.new()
	hood.sphere(Vector3(0, 0.7, 0.01), Vector3(0.325, 0.25, 0.3), 8, 4, func(i, k): return BM.lt(D_ROBE, 0.05) if i == 1 else D_ROBE)
	# face void sunk into the front of the hood, two ivory eyes
	hood.sphere(Vector3(0, 0.67, -0.16), Vector3(0.2, 0.16, 0.14), 8, 4, D_VOID)
	for s in [-1, 1]:
		hood.box(Vector3(s * 0.065, 0.675, -0.3), Vector3(0.045, 0.095, 0.03), IVORY, 0.5)
	# crescent: thick on the left, horns at the upper right, tapered wedge segments around a circle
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
		var rm := 0.3 + 0.03 * sin(u * PI)
		path.append(Vector3(c.x - cos(a) * rm, c.y + sin(a) * rm, 0.07))   # -x: horns open toward the wizard's left, as on the sheet
		var wd := 0.14 * pow(sin(u * PI), 0.7)
		radii.append(Vector2(wd * 1.414, wd * 0.8 * 1.414))
	cres.tube(path, radii, 4, func(i, k): return BM.lt(D_MINT, 0.12) if (i + k) % 3 == 0 else (D_MINT if (i + k) % 3 == 1 else BM.dk(D_MINT, 0.92)), Vector3(0, 0, -1), 0.2)
	var hl := BM.MB.new()
	hl.sphere(Vector3(-0.3, 0.33, -0.04), Vector3(0.07, 0.06, 0.065), 6, 3, BM.lt(D_ROBE, 0.12))
	var hr := BM.MB.new()
	hr.sphere(Vector3(0.3, 0.33, -0.04), Vector3(0.07, 0.06, 0.065), 6, 3, BM.lt(D_ROBE, 0.12))
	var gem := BM.MB.new()
	gem.crystal(Vector3(0, 0.4, -0.17), 0.05, 0.075, 0.075, 4, D_MINT, 0.6)
	return {"Body": [body, Vector3.ZERO], "Hood": [hood, Vector3(0, 0.5, 0)], "Crescent": [cres, Vector3(0, 0.95, 0.07)],
		"HandL": [hl, Vector3(-0.3, 0.33, -0.04)], "HandR": [hr, Vector3(0.3, 0.33, -0.04)],
		"Gem": [gem, Vector3(0, 0.4, -0.17)]}
