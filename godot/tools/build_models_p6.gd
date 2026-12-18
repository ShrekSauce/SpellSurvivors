extends SceneTree
## Phase-6 boss model: hollow_sexton (the Graveyard's final boss).
## Run: godot --headless --path godot --script res://tools/build_models_p6.gd
## Same conventions as tools/build_models.gd / build_models_p4.gd (feet at origin, -Z forward, vertex colour, UV.x
## emission mask, one surface / one material). MERGES its entry into models/manifest.json, so run it after
## build_models.gd (models/build.sh keeps that order). Final-boss meshes are drawn at scale 1: this one is baked boss-sized.

const BM := preload("res://tools/build_models.gd")
const OUT := "res://models/"

# Palette from art/concepts/boss_hollow_sexton.png: plum coat + hood, orange stitching, cream ribs, grey mittens/spade,
# amber eyes + gold bell, mint soul-wisps.
# (second pass, 2026-12-18: plum steps lifted ~12% in value / saturation so the coat still reads purple under graveyard light)
var SX_P0 := BM.H("#3A2646"); var SX_P1 := BM.H("#703C86"); var SX_P2 := BM.H("#9549A0"); var SX_P3 := BM.H("#B060BE")
var SX_P4 := BM.H("#C890D8"); var SX_ORANGE := BM.H("#FF9A2E"); var SX_GOLD := BM.H("#FFC13A"); var SX_CREAM := BM.H("#F3E3C4")
var SX_TAN := BM.H("#C7AB9A"); var SX_MITT := BM.H("#9D8D8C"); var SX_GREY := BM.H("#787680"); var SX_DGREY := BM.H("#504E58")
var SX_BROWN := BM.H("#85563A"); var SX_MINT := BM.H("#8FF5C8"); var SX_TEAL := BM.H("#4AA585"); var SX_VOID := BM.H("#07050C")
var SX_EYE := BM.H("#FFA21F")

var _mat: ShaderMaterial
var _manifest := {}

func _init() -> void:
	_mat = load(OUT + "model_vc.tres")
	var mf := FileAccess.open(OUT + "manifest.json", FileAccess.READ)
	if mf:
		_manifest = JSON.parse_string(mf.get_as_text())
		mf.close()
	_save("hollow_sexton", _sexton(), 3.8)
	_save("hollow_sexton_wisp", _wisp_mesh(), 0.7)   # one soul-wisp: drawn 3x per Sexton by scenes/enemy_renderer.gd, orbiting him
	var f := FileAccess.open(OUT + "manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_manifest, "\t"))
	f.close()
	print("p6 models built")
	quit()

func _save(nm: String, b: BM.MB, target_h: float) -> void:
	var mesh := b.to_mesh(_mat)
	ResourceSaver.save(mesh, OUT + nm + ".mesh.res")
	var bb := mesh.get_aabb()
	_manifest[nm] = {"tris": b.tris(), "height": snappedf(bb.end.y, 0.001),
		"size": [snappedf(bb.size.x, 0.001), snappedf(bb.size.y, 0.001), snappedf(bb.size.z, 0.001)],
		"crown_y": snappedf(bb.end.y + 0.08, 0.001), "forward": "-Z", "target": target_h}
	print("%s: %d tris, aabb %s" % [nm, b.tris(), bb])

func _sexton() -> BM.MB:
	# Squat, chunky gravedigger (concept sheet art/concepts/boss_hollow_sexton.png). Feet at origin, faces -Z. His right
	# hand (+X) holds a big upright spade, his left (-X) a gold bell-lantern; three mint soul-wisps circle him.
	# Eyes, bell and wisps carry the emission mask so they read in the dark and with glow off.
	var b := BM.MB.new()
	# boots + legs
	for s in [-1, 1]:
		b.box(Vector3(s * 0.45, 0.2, -0.2), Vector3(0.62, 0.4, 0.9), SX_DGREY, 0.0, Vector2(0.85, 0.8), true, true)
		b.tube([Vector3(s * 0.45, 0.35, -0.05), Vector3(s * 0.45, 0.95, 0.0)], [Vector2(0.24, 0.24), Vector2(0.26, 0.26)], 5, SX_P0, Vector3(0, 0, -1), 0.0, false, false)
	# coat: a chunky tapering 10-sided tube; the three front facets are the dark inner lining (the ribs sit on top)
	var coat := func(i: int, k: int) -> Color:
		if k == 11 or k == 0 or k == 1:
			return SX_P0
		return SX_P2 if k % 2 == 0 else SX_P3.lerp(SX_P2, 0.5)
	b.tube([Vector3(0, 0.78, 0.0), Vector3(0, 1.4, 0.0), Vector3(0, 2.05, 0.0), Vector3(0, 2.4, 0.0)],
		[Vector2(1.1, 0.9), Vector2(0.98, 0.8), Vector2(0.9, 0.72), Vector2(0.95, 0.7)], 12, coat, Vector3(0, 0, -1), 0.0, false, true)
	# ragged hem: flat tails hanging below the coat (grey lining at the front, plum elsewhere)
	for k in 14:
		var a := TAU * k / 14.0 + 0.1
		var front := cos(a - PI) > 0.45     # a=PI faces -Z in this sin/cos layout -> front tails show the grey lining
		var r := 1.0 + 0.06 * sin(k * 2.3)
		var dir := Vector3(sin(a), 0, -cos(a))
		var base := dir * r + Vector3(0, 0.84, 0)
		var len := 0.3 + 0.24 * float((k * 5) % 4) / 3.0
		var col: Color = SX_TAN.lerp(SX_DGREY, 0.55) if front else (SX_P1 if k % 2 == 0 else SX_P0.lerp(SX_P1, 0.6))
		b.tube([base, base + dir * 0.06 + Vector3(0, -len, 0)], [Vector2(0.24, 0.06), 0.0], 4, col, dir, 0.0, true, true)
	# ribcage: 3 chunky pairs, slightly swept down, on the open front
	for i in 3:
		var y := 1.78 - i * 0.31
		for s in [-1, 1]:
			b.T(Vector3(s * 0.32, y, -0.68), Vector3(0, 0, s * -9.0))
			b.box(Vector3.ZERO, Vector3(0.58, 0.22, 0.26), SX_CREAM if i != 1 else SX_CREAM.lerp(SX_TAN, 0.25), 0.0, Vector2(0.9, 0.9), true, true)
	b.reset()
	b.box(Vector3(0, 1.45, -0.68), Vector3(0.1, 0.9, 0.14), SX_TAN.lerp(SX_DGREY, 0.3), 0.0, Vector2.ONE, false, false)   # dark spine gap
	# shoulders / hood collar
	b.box(Vector3(0, 2.28, 0.05), Vector3(2.0, 0.34, 1.35), SX_P2, 0.0, Vector2(0.8, 0.85), false, true)
	# --- hood: big, leaning back, tip curls forward
	# second pass: a big slouchy pointed hood whose upper third flops over towards the character's left (-X, image-right in the
	# front view) and ends in a hooked tip that points down: a clear hook silhouette from the front and from the game camera.
	var hp := [Vector3(0, 2.05, 0.0), Vector3(0, 2.75, 0.04), Vector3(0, 3.3, 0.16), Vector3(0, 3.75, 0.34), Vector3(-0.1, 4.05, 0.46),
		Vector3(-0.45, 4.22, 0.46), Vector3(-0.85, 4.2, 0.36), Vector3(-1.18, 4.0, 0.2), Vector3(-1.32, 3.72, 0.06), Vector3(-1.3, 3.5, -0.02)]
	var hr := [Vector2(1.14, 1.04), Vector2(1.04, 0.96), Vector2(0.86, 0.78), Vector2(0.62, 0.56), Vector2(0.46, 0.42), Vector2(0.36, 0.32),
		Vector2(0.28, 0.25), Vector2(0.2, 0.18), Vector2(0.12, 0.11), 0.0]
	var hood := func(i: int, k: int) -> Color:
		return [SX_P3, SX_P4.lerp(SX_P3, 0.45), SX_P3.lerp(SX_P2, 0.5), SX_P2, SX_P3, SX_P4.lerp(SX_P3, 0.45), SX_P3.lerp(SX_P2, 0.5), SX_P2][k % 8]
	b.tube(hp, hr, 8, hood, Vector3(0, 0, -1), 0.0, false, true)
	# hollow face and the lit brim around it
	b.sphere(Vector3(0, 2.5, -0.72), Vector3(0.7, 0.66, 0.42), 8, 4, SX_VOID)
	var arc := []
	var arr := []
	for n in 8:
		var an := deg_to_rad(-115.0 + 230.0 * n / 7.0)
		arc.append(Vector3(sin(an) * 0.8, 2.5 + cos(an) * 0.72, -0.9 + 0.12 * (1.0 - cos(an * 0.5))))
		arr.append(0.13)
	b.tube(arc, arr, 4, SX_P3, Vector3(0, 0, -1), 0.0, true, true)
	for s in [-1, 1]:
		b.sphere(Vector3(s * 0.26, 2.52, -1.1), Vector3(0.11, 0.17, 0.05), 6, 3, SX_EYE, 1.0)
	# orange stitched seam down the hood: front (over the face) and back
	_seam(b, hp, hr)
	# --- arms: wide plum sleeves with mitten hands
	# right (+X): holds the spade
	b.tube([Vector3(0.95, 2.2, 0.0), Vector3(1.4, 1.8, -0.25), Vector3(1.52, 1.5, -0.55)],
		[Vector2(0.3, 0.3), Vector2(0.38, 0.36), Vector2(0.5, 0.44)], 6, SX_P2, Vector3(0, 0, -1), 0.0, true, true)
	b.sphere(Vector3(1.52, 1.35, -0.72), Vector3(0.3, 0.28, 0.28), 6, 3, SX_MITT)
	b.sphere(Vector3(1.3, 1.45, -0.78), Vector3(0.12, 0.14, 0.12), 5, 3, SX_MITT)   # thumb
	# left (-X): holds the bell
	b.tube([Vector3(-0.95, 2.2, 0.0), Vector3(-1.4, 1.75, -0.2), Vector3(-1.52, 1.3, -0.45)],
		[Vector2(0.3, 0.3), Vector2(0.38, 0.36), Vector2(0.5, 0.44)], 6, SX_P2, Vector3(0, 0, -1), 0.0, true, true)
	b.sphere(Vector3(-1.52, 1.05, -0.5), Vector3(0.28, 0.26, 0.26), 6, 3, SX_MITT)
	# ragged cuffs
	for s in [-1, 1]:
		var cy := 1.5 if s > 0 else 1.3
		var cz := -0.55 if s > 0 else -0.45
		for n in 3:
			var an := TAU * n / 3.0 + 0.5
			var cb := Vector3(s * 1.52 + sin(an) * 0.4, cy - 0.12, cz + cos(an) * 0.36)
			b.cone(cb, cb + Vector3(0, -0.26, 0), 0.13, 3, SX_P0.lerp(SX_P1, 0.5))
	# --- spade: brown shaft, big flat-topped grey blade that narrows to a point at the shaft
	b.tube([Vector3(1.52, 0.0, -0.72), Vector3(1.52, 2.2, -0.72), Vector3(1.52, 3.3, -0.72)], [0.085, 0.085, 0.085], 5, SX_BROWN, Vector3(0, 0, -1), 0.0, true, true)
	var bl := func(i: int, k: int) -> Color:
		return SX_MITT.lerp(SX_GREY, 0.2) if (k == 1 or k == 2 or k == 5) else (SX_GREY.lerp(SX_DGREY, 0.25) if k == 3 or k == 4 else SX_GREY)
	# second pass: a real spade profile (narrow neck, shoulders, rounded cutting edge) with a lit rim, not a flat slab
	b.tube([Vector3(1.52, 3.1, -0.72), Vector3(1.52, 3.4, -0.72), Vector3(1.52, 3.82, -0.72), Vector3(1.52, 4.2, -0.72), Vector3(1.52, 4.42, -0.72), Vector3(1.52, 4.5, -0.72)],
		[Vector2(0.06, 0.06), Vector2(0.42, 0.1), Vector2(0.82, 0.11), Vector2(0.84, 0.1), Vector2(0.62, 0.08), Vector2(0.26, 0.05)], 8, bl, Vector3(0, 0, -1), 0.0, true, true)
	b.tube([Vector3(1.52, 3.28, -0.72), Vector3(1.52, 3.54, -0.72)], [Vector2(0.13, 0.17), Vector2(0.3, 0.19)], 6, SX_DGREY, Vector3(0, 0, -1), 0.0, true, true)   # socket where blade meets shaft
	b.box(Vector3(1.52, 0.0 + 2.95, -0.72), Vector3(0.2, 0.1, 0.14), SX_DGREY, 0.0, Vector2.ONE, true, true)
	# --- bell-lantern: brown ring + gold bell, emissive so it glows
	var ring := []
	var rr := []
	for n in 7:
		var an := TAU * n / 6.0
		ring.append(Vector3(-1.52 + sin(an) * 0.13, 0.74 + cos(an) * 0.17, -0.5))
		rr.append(0.035)
	b.tube(ring, rr, 4, SX_BROWN, Vector3(0, 0, -1), 0.0, false, false)
	var belc := func(i: int, k: int) -> Color:
		return SX_GOLD.lerp(Color.WHITE, 0.25 - i * 0.1) if k % 3 != 0 else SX_GOLD.lerp(SX_ORANGE, 0.35 + i * 0.1)
	b.tube([Vector3(-1.52, 0.7, -0.5), Vector3(-1.52, 0.62, -0.5), Vector3(-1.52, 0.46, -0.5), Vector3(-1.52, 0.28, -0.5), Vector3(-1.52, 0.1, -0.5)],
		[0.1, 0.2, 0.27, 0.35, 0.46], 8, belc, Vector3(0, 0, -1), 0.55, true, true)
	b.tube([Vector3(-1.52, 0.12, -0.5), Vector3(-1.52, 0.04, -0.5)], [0.47, 0.46], 8, SX_ORANGE, Vector3(0, 0, -1), 0.5, false, false)
	b.sphere(Vector3(-1.52, 0.02, -0.5), Vector3(0.1, 0.09, 0.1), 5, 2, SX_GOLD.lerp(Color.WHITE, 0.4), 1.0)
	# (the three soul-wisps are NOT baked in any more: hollow_sexton_wisp is a separate mesh that EnemyRenderer orbits around him)
	return b

## One soul-wisp, origin at its centre: a glowing head with a tail that spirals up around the vertical axis (a helix, so it
## reads from every side while it orbits). Smooth taper, 7 sides, no hard slab; fully emissive (UV mask 1): no glow needed.
func _wisp_mesh() -> BM.MB:
	var b := BM.MB.new()
	var pts := []
	var rad := []
	var n := 11
	for i in n:
		var t := float(i) / (n - 1)
		var a := t * TAU * 0.85 + 0.3
		var r := 0.02 + 0.17 * pow(t, 0.8)
		pts.append(Vector3(cos(a) * r, -0.2 + 0.56 * pow(t, 0.85), sin(a) * r))
		rad.append(0.0 if i == n - 1 else 0.14 * pow(1.0 - t, 0.75) + 0.016)
	var col := func(i: int, k: int) -> Color:
		return SX_MINT.lerp(Color.WHITE, 0.25) if i < 3 else (SX_MINT if i < 7 else SX_MINT.lerp(SX_TEAL, 0.35))
	b.tube(pts, rad, 7, col, Vector3(0, 0, -1), 1.0, true, true)
	b.sphere(Vector3(0, -0.19, 0), Vector3(0.23, 0.21, 0.23), 8, 4, SX_MINT.lerp(Color.WHITE, 0.4), 1.0)
	return b

func _seam(b: BM.MB, hp: Array, hr: Array) -> void:
	# stitched seam: orange cross-stitch bars laid along the hood's front and back ridge (oriented to the slope)
	for side in [-1.0, 1.0]:
		for i in 4:
			if side < 0.0 and i < 1:
				continue   # the front seam stops above the face
			var seg: float = (hp[i + 1] - hp[i]).length()
			var nb := maxi(1, roundi(seg / 0.34))
			for q in nb:
				var f := (q + 0.5) / nb
				if side < 0.0 and i == 1 and f < 0.6:
					continue
				var p: Vector3 = hp[i].lerp(hp[i + 1], f)
				var rr: Vector2 = (hr[i] as Vector2).lerp(hr[i + 1] if hr[i + 1] is Vector2 else Vector2.ZERO, f)
				var tg: Vector3 = (hp[i + 1] - hp[i]).normalized()
				var phi := atan2(tg.z, tg.y)
				var w := clampf(rr.x * 0.6, 0.18, 0.5)
				var u: Vector3 = (Vector3(0, 0, -1) - tg * Vector3(0, 0, -1).dot(tg)).normalized()
				b.T(p + u * (-side) * (rr.y * 0.87 + 0.03), Vector3(rad_to_deg(phi) * 1.0, 0, 0))
				b.box(Vector3.ZERO, Vector3(w, 0.1, 0.09), SX_ORANGE, 0.0, Vector2.ONE, true, true)
		b.reset()
