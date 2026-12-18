extends SceneTree
## Phase-7 enemy models (2026-12-18): the Broodmother family (broodmother, brood_spawn, brood_mite: the three stages of the big
## splitter), the centipede (centipede_head, centipede_body, centipede_tail: one mesh per segment role) and the treasure goblin.
## Run: godot --headless --path godot --script res://tools/build_models_p7.gd
## Same conventions as tools/build_models.gd (feet at origin, -Z forward, vertex colour, UV.x emission mask, one surface /
## one material per mesh). MERGES its entries into models/manifest.json, so run it after build_models.gd (models/build.sh does).

const BM := preload("res://tools/build_models.gd")
const OUT := "res://models/"

# Broodmother family: warm salmon flesh, a dark seam where it will come apart, glowing amber nuclei.
var BR_FLESH := BM.H("#C9786A"); var BR_LIGHT := BM.H("#E49A86"); var BR_DARK := BM.H("#7A3F4A"); var BR_DEEP := BM.H("#4E2A38")
var BR_NUC := BM.H("#FFD36B"); var BR_EYE := BM.H("#FFF4D8")
# Centipede: olive shell, pale ridge, orange legs, bone mandibles, lemon eyes.
var CP_SHELL := BM.H("#5F7A3C"); var CP_LIGHT := BM.H("#92B24C"); var CP_DARK := BM.H("#34452B"); var CP_LEG := BM.H("#E08A3C")
var CP_BONE := BM.H("#E8E0C8"); var CP_EYE := BM.H("#FFF1A0")
# Treasure goblin: lime skin, gold-brown vest, teal hat, tan sack, lots of glowing gold.
var TG_SKIN := BM.H("#86B850"); var TG_DARK := BM.H("#4F7030"); var TG_VEST := BM.H("#A8682A"); var TG_HAT := BM.H("#2E8F8A")
var TG_SACK := BM.H("#B58B54"); var TG_SACK_D := BM.H("#7C5A33"); var TG_GOLD := BM.H("#FFC83A"); var TG_BOOT := BM.H("#4A3326")
var TG_EYE := BM.H("#FFF08A")

var _mat: ShaderMaterial
var _manifest := {}

func _init() -> void:
	_mat = load(OUT + "model_vc.tres")
	var mf := FileAccess.open(OUT + "manifest.json", FileAccess.READ)
	if mf:
		_manifest = JSON.parse_string(mf.get_as_text())
		mf.close()
	_save("broodmother", _broodmother(), 1.5)
	_save("brood_spawn", _brood_spawn(), 0.9)
	_save("brood_mite", _brood_mite(), 0.5)
	_save("centipede_head", _cent_head(), 0.7)
	_save("centipede_body", _cent_body(), 0.5)
	_save("centipede_tail", _cent_tail(), 0.45)
	_save("treasure_goblin", _goblin(), 1.0)
	var f := FileAccess.open(OUT + "manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_manifest, "\t"))
	f.close()
	print("p7 models built")
	quit()

func _save(nm: String, b: BM.MB, target_h: float) -> void:
	var mesh := b.to_mesh(_mat)
	ResourceSaver.save(mesh, OUT + nm + ".mesh.res")
	var bb := mesh.get_aabb()
	_manifest[nm] = {"tris": b.tris(), "height": snappedf(bb.end.y, 0.001),
		"size": [snappedf(bb.size.x, 0.001), snappedf(bb.size.y, 0.001), snappedf(bb.size.z, 0.001)],
		"crown_y": snappedf(bb.end.y + 0.08, 0.001), "forward": "-Z", "target": target_h}
	print("%s: %d tris, aabb %s" % [nm, b.tris(), bb])

# ---------------------------------------------------------------- broodmother family
## A brood-cell: a `cols` x `rows` cluster of fused bulges (2x2 for the Broodmother, 2x1 for the spawn, one for the mite) with
## dark seams where it will come apart, amber nuclei glowing through the skin and two pale eyes at the front.
func _brood(scale: float, cols: int, rows: int, nuclei: int) -> BM.MB:
	var b := BM.MB.new()
	var skin := func(i, k): return BM.lt(BR_FLESH, 0.07) if (i + k) % 3 == 0 else BR_FLESH
	var r := 0.5 * scale
	var gap := r * 1.55
	var w := (cols - 1) * gap
	var d := (rows - 1) * gap
	# stubby feet
	for s in [-1, 1]:
		for z in [-1, 1]:
			b.box(Vector3(s * (w * 0.5 + r * 0.45), 0.05 * scale, z * (d * 0.5 + r * 0.35)), Vector3(0.2, 0.1, 0.22) * scale, BR_DEEP)
	# the lobes, the back row a little taller
	var n := 0
	for rz in rows:
		for cx in cols:
			var x := (cx - (cols - 1) * 0.5) * gap
			var z := (rz - (rows - 1) * 0.5) * gap
			var up := 1.0 + 0.16 * (rz if rows > 1 else 0)
			b.rock(Vector3(x, 0.5 * scale * up, z), Vector3(r, 0.46 * scale * up, r * 0.95), skin, 3 + n * 5, 8, 3, 0.07)
			n += 1
	# seams: a dark slab with an amber crack on its front face between neighbouring lobes
	for cx in cols - 1:
		var x := (cx - (cols - 2) * 0.5) * gap
		b.box(Vector3(x, 0.5 * scale, 0.0), Vector3(0.07 * scale, 0.74 * scale, d + r * 1.5), BR_DARK, 0.0, Vector2(0.9, 0.95))
		b.box(Vector3(x, 0.58 * scale, -(d * 0.5 + r * 0.9)), Vector3(0.04 * scale, 0.46 * scale, 0.03), BR_NUC, 1.0)
	for rz in rows - 1:
		var z := (rz - (rows - 2) * 0.5) * gap
		b.box(Vector3(0.0, 0.62 * scale, z), Vector3(w + r * 1.6, 0.06 * scale, 0.07 * scale), BR_DARK)
	# nuclei: glowing amber blobs pushing up through the skin
	var top := 0.9 * scale + 0.16 * scale * (rows - 1)
	for k in nuclei:
		var x := (k - (nuclei - 1) * 0.5) * (r * 1.1)
		b.sphere(Vector3(x, top, d * 0.35), Vector3(0.15, 0.12, 0.15) * scale, 6, 3, BR_NUC, 1.0)
	# two pale eyes on the front row, either side of the middle
	var eye_s := 0.1 * scale
	var fz := -(d * 0.5 + r * 0.92)
	for s in [-1, 1]:
		b.box(Vector3(s * 0.17 * scale, 0.52 * scale, fz), Vector3(eye_s, eye_s * 1.2, 0.04), BR_EYE, 0.7)
		b.box(Vector3(s * 0.17 * scale, 0.5 * scale, fz - 0.02), Vector3(eye_s * 0.45, eye_s * 0.6, 0.03), BR_DEEP)
	return b

func _broodmother() -> BM.MB:
	return _brood(1.05, 2, 2, 3)

func _brood_spawn() -> BM.MB:
	return _brood(0.75, 2, 1, 2)

func _brood_mite() -> BM.MB:
	return _brood(0.5, 1, 1, 1)

# ---------------------------------------------------------------- centipede
## A body plate, spanning about one segment spacing (0.95 u) front to back, with a pale dorsal ridge and two legs a side.
func _plate(b: BM.MB, sx: float, sy: float, sz: float, legs: bool) -> void:
	b.sphere(Vector3(0, 0.3, 0), Vector3(0.44 * sx, 0.28 * sy, 0.5 * sz), 8, 4,
		func(i, k): return CP_DARK if i >= 3 else (CP_LIGHT if (i == 0 or i == 1) and k % 2 == 0 else CP_SHELL))
	b.box(Vector3(0, 0.56 * sy, 0), Vector3(0.14 * sx, 0.07, 0.62 * sz), CP_LIGHT)   # the ridge down the back
	if legs:
		for s in [-1, 1]:
			for z in [-0.17, 0.17]:
				b.tube([Vector3(s * 0.34 * sx, 0.26, z * sz), Vector3(s * 0.56 * sx, 0.2, z * sz * 1.15), Vector3(s * 0.7 * sx, 0.02, z * sz * 1.25)],
					[0.05, 0.04, 0.03], 4, CP_LEG)

func _cent_body() -> BM.MB:
	var b := BM.MB.new()
	_plate(b, 1.0, 1.0, 1.0, true)
	return b

func _cent_tail() -> BM.MB:
	var b := BM.MB.new()
	_plate(b, 0.85, 0.9, 0.95, true)
	# two pale prongs trailing behind (+Z)
	for s in [-1, 1]:
		b.tube([Vector3(s * 0.1, 0.24, 0.4), Vector3(s * 0.2, 0.2, 0.7), Vector3(s * 0.12, 0.14, 0.98)], [0.07, 0.05, 0.0], 4, CP_BONE)
	return b

func _cent_head() -> BM.MB:
	var b := BM.MB.new()
	# a wide flat head shield, a touch bigger and darker than a body plate
	b.sphere(Vector3(0, 0.3, 0.02), Vector3(0.52, 0.3, 0.5), 8, 4,
		func(i, k): return CP_DARK if i >= 3 else (CP_SHELL if k % 2 == 0 else BM.lt(CP_SHELL, 0.06)))
	b.box(Vector3(0, 0.58, 0.05), Vector3(0.16, 0.07, 0.5), CP_LIGHT)
	# mandibles: two curved bone hooks in front
	for s in [-1, 1]:
		b.tube([Vector3(s * 0.2, 0.2, -0.38), Vector3(s * 0.3, 0.17, -0.62), Vector3(s * 0.12, 0.12, -0.86)], [0.08, 0.06, 0.0], 4, CP_BONE)
	# eyes (they glow)
	for s in [-1, 1]:
		b.box(Vector3(s * 0.22, 0.46, -0.34), Vector3(0.11, 0.1, 0.06), CP_EYE, 1.0)
	# antennae sweeping up and forward
	for s in [-1, 1]:
		b.tube([Vector3(s * 0.15, 0.5, -0.28), Vector3(s * 0.32, 0.72, -0.5), Vector3(s * 0.52, 0.8, -0.88)], [0.04, 0.03, 0.0], 4, CP_LEG)
	# the first pair of legs
	for s in [-1, 1]:
		b.tube([Vector3(s * 0.36, 0.26, 0.05), Vector3(s * 0.6, 0.2, 0.08), Vector3(s * 0.74, 0.02, 0.12)], [0.055, 0.045, 0.03], 4, CP_LEG)
	return b

# ---------------------------------------------------------------- treasure goblin
func _goblin() -> BM.MB:
	var b := BM.MB.new()
	var k := 0.9   # overall size: the elite layer draws it 1.3x
	# boots with curled toes, thin legs
	for s in [-1, 1]:
		b.box(Vector3(s * 0.11 * k, 0.045 * k, -0.04 * k), Vector3(0.15, 0.09, 0.28) * k, TG_BOOT)
		b.cone(Vector3(s * 0.11 * k, 0.07 * k, -0.17 * k), Vector3(s * 0.11 * k, 0.17 * k, -0.34 * k), 0.06 * k, 4, TG_BOOT)
		b.tube([Vector3(s * 0.1 * k, 0.09 * k, 0.0), Vector3(s * 0.1 * k, 0.34 * k, 0.0)], [0.055 * k, 0.065 * k], 5, TG_DARK)
	# potbelly under a gold-brown vest
	b.sphere(Vector3(0, 0.46 * k, -0.02 * k), Vector3(0.27, 0.24, 0.24) * k, 8, 4,
		func(i, kk): return BM.lt(TG_VEST, 0.06) if i < 2 else TG_VEST)
	b.box(Vector3(0, 0.4 * k, -0.24 * k), Vector3(0.1, 0.1, 0.03) * k, TG_GOLD, 1.0)   # belt buckle
	# arms swung back toward the sack
	for s in [-1, 1]:
		b.tube([Vector3(s * 0.22 * k, 0.66 * k, 0.0), Vector3(s * 0.34 * k, 0.5 * k, 0.12 * k), Vector3(s * 0.3 * k, 0.42 * k, 0.3 * k)],
			[0.06 * k, 0.055 * k, 0.05 * k], 5, TG_SKIN)
	# head, big ears, long nose
	b.sphere(Vector3(0, 0.8 * k, -0.05 * k), Vector3(0.22, 0.2, 0.2) * k, 8, 4, TG_SKIN)
	for s in [-1, 1]:
		b.cone(Vector3(s * 0.18 * k, 0.82 * k, 0.0), Vector3(s * 0.5 * k, 0.9 * k, 0.08 * k), 0.08 * k, 4, TG_SKIN)
		b.box(Vector3(s * 0.09 * k, 0.85 * k, -0.2 * k), Vector3(0.07, 0.08, 0.03) * k, TG_EYE, 1.0)
	b.cone(Vector3(0, 0.79 * k, -0.22 * k), Vector3(0, 0.73 * k, -0.42 * k), 0.06 * k, 4, BM.dk(TG_SKIN, 0.9))
	b.box(Vector3(0, 0.7 * k, -0.2 * k), Vector3(0.16, 0.035, 0.03) * k, TG_DARK)   # grin
	# pointed hat with a coin badge
	b.tube([Vector3(0, 0.93 * k, -0.02 * k), Vector3(0.0, 1.05 * k, 0.0), Vector3(0.06 * k, 1.28 * k, 0.1 * k)], [0.24 * k, 0.17 * k, 0.0], 6, TG_HAT)
	b.box(Vector3(0, 0.97 * k, -0.04 * k), Vector3(0.46, 0.05, 0.4) * k, BM.dk(TG_HAT, 0.8))   # brim
	b.box(Vector3(0, 1.04 * k, -0.19 * k), Vector3(0.12, 0.12, 0.025) * k, TG_GOLD, 1.0)
	# the sack on its back: tan, tied at the top, coins spilling out of it
	b.sphere(Vector3(0, 0.52 * k, 0.4 * k), Vector3(0.36, 0.36, 0.32) * k, 8, 4,
		func(i, kk): return BM.lt(TG_SACK, 0.08) if (i + kk) % 3 == 0 else TG_SACK)
	b.cone(Vector3(0, 0.78 * k, 0.4 * k), Vector3(0.03 * k, 1.06 * k, 0.42 * k), 0.13 * k, 5, TG_SACK_D)
	b.box(Vector3(0, 0.8 * k, 0.4 * k), Vector3(0.2, 0.05, 0.2) * k, TG_GOLD, 0.8)   # the tie
	for p in [Vector3(-0.22, 0.2, 0.62), Vector3(0.24, 0.16, 0.66), Vector3(0.0, 0.14, 0.78), Vector3(-0.3, 0.42, 0.68), Vector3(0.3, 0.38, 0.7)]:
		b.box(p * k, Vector3(0.13, 0.13, 0.03) * k, TG_GOLD, 1.0)
	return b
