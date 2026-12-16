extends SceneTree
## Phase-4 enemy models: bloater, spitter, hexer, splitter, splitter_small, warden, burrower, totem, brute_king.
## Run: godot --headless --path godot --script res://tools/build_models_p4.gd
## Same conventions as tools/build_models.gd (feet at origin, -Z forward, vertex colour, UV.x emission mask,
## one surface / one material per mesh). Reuses its MB builder; MERGES its entries into models/manifest.json
## (run build_models.gd first on a clean rebuild, because that one rewrites the manifest from scratch).

const BM := preload("res://tools/build_models.gd")
const OUT := "res://models/"

# palettes (muted, same family as the existing roster)
var BL_SKIN := BM.H("#7C8A4E"); var BL_DARK := BM.H("#4F5A38"); var BL_BELLY := BM.H("#B2B070"); var BL_GLOW := BM.H("#C8F23C")
var SP_SKIN := BM.H("#4E7F5C"); var SP_DARK := BM.H("#2F4A3E"); var SP_MOUTH := BM.H("#5A2D3C"); var SP_ACID := BM.H("#9DFF3A"); var SP_BELLY := BM.H("#B9C27A")
var HX_ROBE := BM.H("#3A2F6B"); var HX_LIGHT := BM.H("#5C4A9C"); var HX_VOID := BM.H("#15112B"); var HX_RUNE := BM.H("#C06BFF")
var SL_JELLY := BM.H("#5E8A94"); var SL_ROCK := BM.H("#6F6A78"); var SL_DARK := BM.H("#3C4A58"); var SL_CORE := BM.H("#9FE0D8")
var WD_STEEL := BM.H("#6A7A9A"); var WD_DARK := BM.H("#323B5A"); var WD_GOLD := BM.H("#D9A94A"); var WD_VISOR := BM.H("#FFC060")
var BR_DIRT := BM.H("#8C6246"); var BR_DARK := BM.H("#4F3A33"); var BR_BELLY := BM.H("#C9A27C"); var BR_METAL := BM.H("#A8A6B8"); var BR_NOSE := BM.H("#E4BFA0")
var TT_STONE := BM.H("#7C7A72"); var TT_DARK := BM.H("#46433F"); var TT_MOSS := BM.H("#5C7A3C"); var TT_EYE := BM.H("#FFB638")
var KG_ROCK := BM.H("#3A3340"); var KG_LIGHT := BM.H("#5A4F60"); var KG_LAVA := BM.H("#FF5A28"); var KG_GOLD := BM.H("#F2C14A"); var KG_DEEP := BM.H("#221C2A")

var _mat: ShaderMaterial
var _manifest := {}

func _init() -> void:
	_mat = load(OUT + "model_vc.tres")
	var mf := FileAccess.open(OUT + "manifest.json", FileAccess.READ)
	if mf:
		_manifest = JSON.parse_string(mf.get_as_text())
		mf.close()
	_save("bloater", _bloater(), 1.0)
	_save("spitter", _spitter(), 0.75)
	_save("hexer", _hexer(), 1.4)
	_save("splitter", _splitter(1.0), 0.9)
	_save("splitter_small", _splitter(0.55), 0.5)
	_save("warden", _warden(), 1.9)
	_save("burrower", _burrower(), 0.85)
	_save("totem", _totem(), 1.7)
	_save("brute_king", _brute_king(), 3.6)
	var f := FileAccess.open(OUT + "manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_manifest, "\t"))
	f.close()
	print("p4 models built")
	quit()

func _save(nm: String, b: BM.MB, target_h: float) -> void:
	var mesh := b.to_mesh(_mat)
	ResourceSaver.save(mesh, OUT + nm + ".mesh.res")
	var bb := mesh.get_aabb()
	_manifest[nm] = {"tris": b.tris(), "height": snappedf(bb.end.y, 0.001),
		"size": [snappedf(bb.size.x, 0.001), snappedf(bb.size.y, 0.001), snappedf(bb.size.z, 0.001)],
		"crown_y": snappedf(bb.end.y + 0.08, 0.001), "forward": "-Z", "target": target_h}
	print("%s: %d tris, aabb %s" % [nm, b.tris(), bb])

# ---------------------------------------------------------------- bloater
func _bloater() -> BM.MB:
	# Swollen round gas sac on tiny stubby legs, sagging pale belly, glowing green-yellow pustules.
	var b := BM.MB.new()
	for s in [-1, 1]:
		b.tube([Vector3(s * 0.2, 0.2, -0.1), Vector3(s * 0.24, 0.0, -0.16)], [0.1, 0.075], 5, BL_DARK, Vector3(0, 0, -1), 0.0, false, true)
		b.tube([Vector3(s * 0.2, 0.2, 0.16), Vector3(s * 0.24, 0.0, 0.2)], [0.1, 0.075], 5, BL_DARK, Vector3(0, 0, -1), 0.0, false, true)
	b.sphere(Vector3(0, 0.56, 0), Vector3(0.52, 0.46, 0.5), 9, 5,
		func(i, k): return BL_BELLY if i >= 3 else (BM.lt(BL_SKIN, 0.06) if (k % 2 == 0) else BL_SKIN))
	# small sunken face low on the front: two dull eyes and a slack mouth
	for s in [-1, 1]:
		b.box(Vector3(s * 0.14, 0.58, -0.47), Vector3(0.09, 0.07, 0.05), BL_DARK)
		b.box(Vector3(s * 0.14, 0.58, -0.5), Vector3(0.04, 0.04, 0.02), BM.H("#F5F0C0"), 0.4)
	b.box(Vector3(0, 0.42, -0.49), Vector3(0.26, 0.05, 0.04), BL_DARK)
	# pustules: big glowing blisters, silhouette bumps all around + on top
	var pus := [
		[Vector3(0.0, 1.0, 0.0), 0.17], [Vector3(-0.34, 0.84, -0.14), 0.13], [Vector3(0.36, 0.82, 0.1), 0.14],
		[Vector3(0.5, 0.52, -0.2), 0.12], [Vector3(-0.5, 0.58, 0.1), 0.15], [Vector3(-0.2, 0.8, 0.3), 0.11],
		[Vector3(0.18, 0.8, -0.3), 0.1], [Vector3(0.1, 0.5, 0.5), 0.13], [Vector3(-0.3, 0.38, -0.38), 0.1],
	]
	for p in pus:
		var r: float = p[1]
		b.sphere(p[0], Vector3(r, r * 0.9, r), 6, 3, BL_GLOW, 1.0)
	return b

# ---------------------------------------------------------------- spitter
func _spitter() -> BM.MB:
	# Squat toad: wide low body, huge open mouth with a dark maw, bulging eyes on top, acid gland on the back.
	var b := BM.MB.new()
	for s in [-1, 1]:
		# splayed front legs and big rear haunches
		b.tube([Vector3(s * 0.3, 0.22, -0.2), Vector3(s * 0.46, 0.1, -0.34)], [0.11, 0.09], 5, SP_DARK, Vector3(0, 0, -1), 0.0, false, true)
		b.sphere(Vector3(s * 0.42, 0.2, 0.2), Vector3(0.17, 0.2, 0.24), 6, 3, SP_DARK)
		b.box(Vector3(s * 0.46, 0.03, 0.34), Vector3(0.2, 0.06, 0.24), SP_DARK)
		# bulging eyes
		b.sphere(Vector3(s * 0.19, 0.64, -0.14), Vector3(0.12, 0.12, 0.12), 6, 3, SP_SKIN)
		b.box(Vector3(s * 0.19, 0.66, -0.26), Vector3(0.07, 0.09, 0.03), BM.H("#FFF1B0"), 0.5)
	b.sphere(Vector3(0, 0.34, 0.06), Vector3(0.48, 0.3, 0.46), 8, 4,
		func(i, k): return SP_BELLY if i >= 3 else (BM.lt(SP_SKIN, 0.05) if k % 2 == 0 else SP_SKIN))
	# head / upper jaw: flat wedge pushed forward, hinged open over a dark mouth
	b.T(Vector3(0, 0.5, -0.3), Vector3(-14, 0, 0))
	b.box(Vector3.ZERO, Vector3(0.74, 0.14, 0.5), BM.lt(SP_SKIN, 0.04), 0.0, Vector2(0.9, 0.8))
	b.reset()
	# lower jaw + maw
	b.box(Vector3(0, 0.18, -0.4), Vector3(0.7, 0.1, 0.48), SP_DARK, 0.0, Vector2(0.85, 0.85))
	b.box(Vector3(0, 0.3, -0.5), Vector3(0.58, 0.2, 0.3), SP_MOUTH, 0.0, Vector2(1.0, 1.0))
	b.box(Vector3(0, 0.25, -0.58), Vector3(0.28, 0.06, 0.16), BM.H("#E0707C"))   # tongue
	for s in [-1, 1]:
		for z in [-0.6, -0.5]:
			b.cone(Vector3(s * 0.26, 0.4, z), Vector3(s * 0.26, 0.31, z), 0.04, 3, BM.H("#F2EBC8"))
	# glowing acid gland on the back
	b.sphere(Vector3(0, 0.62, 0.22), Vector3(0.2, 0.17, 0.2), 7, 3, SP_ACID, 1.0)
	b.sphere(Vector3(0.0, 0.55, 0.05), Vector3(0.1, 0.07, 0.1), 5, 2, BM.lt(SP_ACID, 0.2), 0.8)
	return b

# ---------------------------------------------------------------- hexer
func _hexer() -> BM.MB:
	# Floating hooded cultist: tapering robe with a ragged hem, deep hood void with two violet eyes,
	# a vertical rune halo (ring of glowing glyph blocks) hung behind the head so it reads from above.
	var b := BM.MB.new()
	var robe := HX_ROBE
	b.tube([Vector3(0, 0.3, 0), Vector3(0, 0.55, 0), Vector3(0, 0.9, 0), Vector3(0, 1.1, 0)],
		[Vector2(0.14, 0.12), Vector2(0.32, 0.27), Vector2(0.36, 0.3), Vector2(0.22, 0.2)], 7, robe)
	for i in 7:
		var a := TAU * (i + 0.5) / 7.0
		b.cone(Vector3(sin(a) * 0.1, 0.52, -cos(a) * 0.09), Vector3(sin(a) * 0.17, 0.26 + 0.05 * (i % 3), -cos(a) * 0.15), 0.07, 3, BM.dk(robe, 0.9))
	# hood: tall pointed cowl
	b.tube([Vector3(0, 1.0, 0.03), Vector3(0, 1.18, 0.03), Vector3(0, 1.36, 0.0), Vector3(-0.0, 1.52, 0.08)],
		[Vector2(0.24, 0.22), Vector2(0.27, 0.24), Vector2(0.17, 0.16), 0.0], 6, HX_LIGHT)
	b.crystal(Vector3(0, 1.2, -0.14), 0.15, 0.17, 0.18, 4, HX_VOID)
	for s in [-1, 1]:
		b.T(Vector3(s * 0.065, 1.21, -0.24), Vector3(0, 0, s * -20))
		b.box(Vector3.ZERO, Vector3(0.1, 0.05, 0.02), HX_RUNE, 1.0, Vector2.ONE, false, false)
	b.reset()
	# sleeves + hands, held low and out
	for s in [-1, 1]:
		b.tube([Vector3(s * 0.2, 0.92, -0.02), Vector3(s * 0.36, 0.78, -0.12), Vector3(s * 0.4, 0.68, -0.2)], [0.08, 0.08, 0.06], 5, HX_LIGHT)
		b.box(Vector3(s * 0.4, 0.64, -0.22), Vector3(0.09, 0.09, 0.09), BM.H("#8E7AC8"))
		b.cone(Vector3(s * 0.4, 0.62, -0.22), Vector3(s * 0.4, 0.5, -0.26), 0.045, 3, HX_RUNE, 0.9)
	# rune halo: 10 glowing glyph blocks on a ring around the hood, in the XY plane behind the head
	var cy := 1.28
	var rr := 0.5
	for i in 10:
		var a := TAU * i / 10.0
		var p := Vector3(sin(a) * rr, cy + cos(a) * rr * 0.9, 0.2)
		b.T(p, Vector3(0, 0, -rad_to_deg(a)))
		var big := (i % 2 == 0)
		b.box(Vector3.ZERO, Vector3(0.14 if big else 0.1, 0.2 if big else 0.1, 0.06), HX_RUNE, 1.0)
	b.reset()
	# thin dim ring tying the glyphs together
	var path := []
	var rad := []
	for i in 11:
		var a := TAU * i / 10.0
		path.append(Vector3(sin(a) * rr, cy + cos(a) * rr * 0.9, 0.2))
		rad.append(0.03)
	b.tube(path, rad, 3, BM.dk(HX_RUNE, 0.6), Vector3(0, 0, -1), 0.5, false, false)
	return b

# ---------------------------------------------------------------- splitter
func _splitter(scl: float) -> BM.MB:
	# Rock-jelly blob: two fused lobes with a visible crease (it is about to split), stones embedded in the
	# jelly, a glowing pale core, two small eyes.
	var b := BM.MB.new()
	var jelly := func(i, k): return BM.lt(SL_JELLY, 0.08) if (i + k) % 3 == 0 else SL_JELLY
	b.rock(Vector3(-0.2, 0.34, 0.02), Vector3(0.44, 0.34, 0.42), jelly, 3, 8, 3, 0.07)
	b.rock(Vector3(0.24, 0.38, -0.02), Vector3(0.42, 0.38, 0.4), jelly, 9, 8, 3, 0.07)
	b.box(Vector3(0.02, 0.1, 0.0), Vector3(0.5, 0.12, 0.6), SL_DARK, 0.0, Vector2(0.8, 0.8), false)
	# embedded stones (the "rock" part)
	b.rock(Vector3(-0.3, 0.62, 0.08), Vector3(0.17, 0.15, 0.16), SL_ROCK, 4, 5, 2, 0.2)
	b.rock(Vector3(0.38, 0.7, -0.05), Vector3(0.15, 0.17, 0.15), BM.lt(SL_ROCK, 0.08), 6, 5, 2, 0.2)
	b.rock(Vector3(0.0, 0.52, 0.3), Vector3(0.16, 0.12, 0.14), BM.dk(SL_ROCK, 0.9), 8, 5, 2, 0.2)
	b.rock(Vector3(0.1, 0.34, -0.38), Vector3(0.13, 0.11, 0.1), SL_ROCK, 11, 4, 2, 0.2)
	# core glow and eyes
	b.crystal(Vector3(0.02, 0.5, -0.22), 0.1, 0.12, 0.14, 4, SL_CORE, 0.8)
	for s in [-1, 1]:
		b.box(Vector3(0.02 + s * 0.16, 0.36, -0.4), Vector3(0.07, 0.09, 0.03), BM.H("#E8FFF8"), 0.6)
	if scl != 1.0:
		for i in b.verts.size():
			b.verts[i] = b.verts[i] * scl
	return b

# ---------------------------------------------------------------- warden
func _warden() -> BM.MB:
	# Tall armoured sentinel: closed helm with one visor slit, wide pauldrons, and an enormous tower
	# shield held out in front (the silhouette is the shield: tall, flared, gold-rimmed with a boss).
	var b := BM.MB.new()
	for s in [-1, 1]:
		b.box(Vector3(s * 0.17, 0.3, 0.0), Vector3(0.22, 0.6, 0.24), WD_DARK, 0.0, Vector2(0.9, 0.9), false)
		b.box(Vector3(s * 0.17, 0.05, -0.05), Vector3(0.26, 0.1, 0.36), BM.dk(WD_DARK, 0.8), 0.0, Vector2.ONE, false)
		b.rock(Vector3(s * 0.42, 1.28, 0.0), Vector3(0.24, 0.17, 0.26), BM.lt(WD_STEEL, 0.06), 3 + s, 6, 3, 0.1)
	# torso
	b.tube([Vector3(0, 0.56, 0), Vector3(0, 1.0, 0), Vector3(0, 1.3, 0)],
		[Vector2(0.3, 0.2), Vector2(0.38, 0.25), Vector2(0.4, 0.26)], 6, WD_STEEL)
	b.box(Vector3(0, 0.62, 0), Vector3(0.5, 0.1, 0.34), WD_GOLD)
	# helm
	b.tube([Vector3(0, 1.3, 0), Vector3(0, 1.42, 0), Vector3(0, 1.58, 0), Vector3(0, 1.72, 0)],
		[Vector2(0.2, 0.18), Vector2(0.24, 0.22), Vector2(0.2, 0.19), 0.0], 6, BM.lt(WD_STEEL, 0.1))
	b.box(Vector3(0, 1.46, -0.2), Vector3(0.28, 0.05, 0.05), WD_VISOR, 1.0)
	b.cone(Vector3(0, 1.66, 0.0), Vector3(0, 1.98, 0.08), 0.06, 4, WD_GOLD)   # crest
	# back arm and a front arm braced behind the shield
	b.tube([Vector3(0.4, 1.15, 0.0), Vector3(0.5, 0.9, -0.12), Vector3(0.36, 0.84, -0.3)], [0.11, 0.1, 0.09], 5, WD_DARK)
	# the big front shield (tower shield, flared at the top)
	b.tube([Vector3(0, 0.12, -0.46), Vector3(0, 0.7, -0.46), Vector3(0, 1.3, -0.46), Vector3(0, 1.66, -0.46)],
		[Vector2(0.4, 0.05), Vector2(0.52, 0.06), Vector2(0.56, 0.06), Vector2(0.4, 0.05)], 4,
		func(i, k): return BM.lt(WD_STEEL, 0.12) if k == 0 else WD_DARK, Vector3(0, 0, -1))
	# gold rim bars + boss
	b.box(Vector3(0, 1.68, -0.5), Vector3(0.84, 0.08, 0.1), WD_GOLD)
	b.box(Vector3(0, 0.1, -0.5), Vector3(0.62, 0.08, 0.1), WD_GOLD)
	for s in [-1, 1]:
		b.box(Vector3(s * 0.5, 0.9, -0.52), Vector3(0.07, 1.5, 0.08), WD_GOLD, 0.0, Vector2(1.0, 1.0))
	b.box(Vector3(0, 0.9, -0.55), Vector3(0.1, 1.2, 0.07), WD_GOLD)
	b.crystal(Vector3(0, 1.0, -0.58), 0.13, 0.16, 0.16, 4, WD_VISOR, 0.7)
	return b

# ---------------------------------------------------------------- burrower
func _burrower() -> BM.MB:
	# Mole-worm: long low body pitched down toward a banded steel drill nose, two big shovel claws,
	# tiny eyes, a stumpy tail, dirt clods clinging to the back.
	var b := BM.MB.new()
	var skin := BR_DIRT
	b.T(Vector3(0, 0, 0), Vector3(-8, 0, 0))
	b.tube([Vector3(0, 0.34, 0.62), Vector3(0, 0.4, 0.2), Vector3(0, 0.42, -0.2), Vector3(0, 0.38, -0.5)],
		[Vector2(0.1, 0.09), Vector2(0.3, 0.26), Vector2(0.36, 0.3), Vector2(0.26, 0.23)], 7,
		func(i, k): return BR_BELLY if k == 3 or k == 4 else (BM.lt(skin, 0.05) if k % 2 == 0 else skin), Vector3(0, 1, 0))
	b.reset()
	# drill nose: alternating-band cone (reads as a spiral from above), emissive-free
	b.tube([Vector3(0, 0.34, -0.5), Vector3(0, 0.33, -0.7), Vector3(0, 0.32, -0.95)], [0.3, 0.24, 0.0], 6,
		func(i, k): return BR_METAL if (k + i) % 2 == 0 else BM.dk(BR_METAL, 0.62), Vector3(0, 0, -1))
	b.tube([Vector3(0, 0.34, -0.48), Vector3(0, 0.34, -0.58)], [0.28, 0.26], 6, BM.dk(BR_METAL, 0.5), Vector3(0, 0, -1), 0.0, false, false)
	# eyes
	for s in [-1, 1]:
		b.sphere(Vector3(s * 0.15, 0.58, -0.3), Vector3(0.06, 0.06, 0.06), 5, 2, BM.H("#FFF1D0"), 0.4)
		b.box(Vector3(s * 0.15, 0.58, -0.35), Vector3(0.03, 0.04, 0.02), BM.H("#201810"))
		# shovel claws: arm + wide flat paddle with 3 claw tips
		b.tube([Vector3(s * 0.28, 0.32, -0.2), Vector3(s * 0.46, 0.2, -0.3)], [0.11, 0.1], 4, BR_DARK)
		b.box(Vector3(s * 0.52, 0.14, -0.38), Vector3(0.26, 0.14, 0.22), BR_DARK, 0.0, Vector2(0.8, 0.9), false)
		for j in [-1, 0, 1]:
			b.cone(Vector3(s * 0.52 + j * 0.08, 0.12, -0.48), Vector3(s * 0.52 + j * 0.08, 0.04, -0.62), 0.045, 3, BR_BELLY)
		# rear digging feet
		b.box(Vector3(s * 0.3, 0.07, 0.4), Vector3(0.18, 0.14, 0.26), BR_DARK, 0.0, Vector2.ONE, false)
	# dirt clods on the back and a stumpy tail
	for p in [Vector3(0.1, 0.72, -0.05), Vector3(-0.15, 0.7, 0.2), Vector3(0.2, 0.6, 0.3)]:
		b.rock(p, Vector3(0.11, 0.09, 0.11), BR_DARK, int(p.x * 40), 4, 2, 0.25)
	b.cone(Vector3(0, 0.3, 0.62), Vector3(0, 0.22, 0.95), 0.08, 4, BR_BELLY)
	return b

# ---------------------------------------------------------------- totem
func _totem() -> BM.MB:
	# Static stone pole: wide base slab, a carved block with one huge glowing eye, wing slabs, a horned cap.
	var b := BM.MB.new()
	b.box(Vector3(0, 0.1, 0), Vector3(0.9, 0.2, 0.9), TT_DARK, 0.0, Vector2(0.9, 0.9), false)
	b.rock(Vector3(0.38, 0.12, 0.34), Vector3(0.18, 0.12, 0.18), TT_MOSS, 5, 4, 2, 0.2)
	b.rock(Vector3(-0.4, 0.12, -0.3), Vector3(0.16, 0.1, 0.16), TT_MOSS, 7, 4, 2, 0.2)
	b.box(Vector3(0, 0.55, 0), Vector3(0.62, 0.7, 0.58), TT_STONE, 0.0, Vector2(0.9, 0.9))
	# lower face: grim mouth bar with teeth
	b.box(Vector3(0, 0.42, -0.3), Vector3(0.44, 0.1, 0.06), TT_DARK)
	for x in [-0.14, 0.0, 0.14]:
		b.box(Vector3(x, 0.5, -0.31), Vector3(0.07, 0.1, 0.05), BM.lt(TT_STONE, 0.4))
	# middle block with the big eye
	b.box(Vector3(0, 1.1, 0), Vector3(0.7, 0.5, 0.62), BM.lt(TT_STONE, 0.05), 0.0, Vector2(1.0, 1.0))
	b.box(Vector3(0, 1.1, -0.31), Vector3(0.42, 0.3, 0.06), TT_DARK)
	b.sphere(Vector3(0, 1.1, -0.36), Vector3(0.15, 0.15, 0.08), 8, 3, TT_EYE, 1.0)
	b.box(Vector3(0, 1.1, -0.42), Vector3(0.05, 0.2, 0.02), TT_DARK)
	# wing slabs jutting out
	for s in [-1, 1]:
		b.T(Vector3(s * 0.52, 1.0, 0.0), Vector3(0, 0, s * -18))
		b.box(Vector3.ZERO, Vector3(0.38, 0.14, 0.4), BM.dk(TT_STONE, 0.9), 0.0, Vector2(0.8, 0.9))
		b.reset()
		b.cone(Vector3(s * 0.3, 1.38, 0.0), Vector3(s * 0.42, 1.78, 0.0), 0.1, 4, TT_DARK)   # horns
	# cap
	b.box(Vector3(0, 1.45, 0), Vector3(0.5, 0.2, 0.46), TT_DARK, 0.0, Vector2(0.8, 0.8))
	b.cone(Vector3(0, 1.55, 0), Vector3(0, 1.9, 0), 0.14, 4, TT_STONE)
	# glowing rune ticks on the shaft
	for y in [0.62, 0.76]:
		b.box(Vector3(0, y, -0.3), Vector3(0.22 - (y - 0.62), 0.03, 0.03), TT_EYE, 0.8)
	return b

# ---------------------------------------------------------------- brute king
func _brute_king() -> BM.MB:
	# Boss variant: obsidian-dark hulking brute, spiked crown, molten cracks across chest and limbs, one huge
	# rock club on the right shoulder. Asymmetric and taller than the boss (the boss is symmetric and grey).
	var b := BM.MB.new()
	var crack := func(pos: Vector3, rot: Vector3, size: Vector3) -> void:
		b.T(pos, rot)
		b.box(Vector3.ZERO, size, KG_LAVA, 1.0, Vector2.ONE, false, false)
		b.reset()
	for s in [-1, 1]:
		# legs
		b.box(Vector3(s * 0.4, 0.4, 0), Vector3(0.6, 0.8, 0.6), KG_ROCK, 0.0, Vector2(0.85, 0.9), false)
		b.box(Vector3(s * 0.4, 0.1, -0.08), Vector3(0.7, 0.2, 0.8), BM.lt(KG_ROCK, 0.08), 0.0, Vector2.ONE, false)
		# spiked pauldrons
		b.rock(Vector3(s * 1.05, 2.15, 0.0), Vector3(0.6, 0.45, 0.5), KG_LIGHT, 8 + s, 6, 3, 0.2)
		b.cone(Vector3(s * 1.15, 2.45, 0.0), Vector3(s * 1.3, 3.05, 0.0), 0.2, 4, KG_LIGHT)
		b.cone(Vector3(s * 0.8, 2.5, 0.1), Vector3(s * 0.85, 3.0, 0.1), 0.15, 4, BM.dk(KG_LIGHT, 0.9))
	# torso: massive tapered slab
	b.tube([Vector3(0, 0.75, 0), Vector3(0, 1.5, 0), Vector3(0, 2.25, 0)],
		[Vector2(0.55, 0.4), Vector2(0.95, 0.55), Vector2(1.05, 0.6)], 6, KG_ROCK)
	b.box(Vector3(0, 0.85, 0), Vector3(1.1, 0.3, 0.7), KG_DEEP, 0.0, Vector2.ONE, false)
	# head with crown
	b.rock(Vector3(0, 2.4, -0.3), Vector3(0.42, 0.34, 0.38), BM.lt(KG_ROCK, 0.14), 2, 6, 3, 0.1)
	for s in [-1, 1]:
		b.T(Vector3(s * 0.17, 2.43, -0.66), Vector3(0, 0, s * 18))
		b.box(Vector3.ZERO, Vector3(0.17, 0.06, 0.03), KG_LAVA, 1.0, Vector2.ONE, false, false)
		b.reset()
	b.tube([Vector3(0, 2.66, -0.3), Vector3(0, 2.8, -0.3)], [Vector2(0.43, 0.4), Vector2(0.43, 0.4)], 8, KG_GOLD, Vector3(0, 0, -1), 0.0, false, false)
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		var base := Vector3(sin(a) * 0.4, 2.76, -0.3 - cos(a) * 0.4)
		b.cone(base, base + Vector3(0, 0.45 if i != 2 else 0.6, 0), 0.1, 4, KG_GOLD, 0.15)
	# molten cracks: chest V, belly bar, legs and head
	for s in [-1, 1]:
		crack.call(Vector3(s * 0.3, 1.7, -0.58), Vector3(0, 0, s * -38), Vector3(0.7, 0.1, 0.04))
		crack.call(Vector3(s * 0.4, 1.2, -0.58), Vector3(0, 0, s * 30), Vector3(0.5, 0.08, 0.04))
		crack.call(Vector3(s * 0.4, 0.45, -0.29), Vector3(0, 0, s * 10), Vector3(0.08, 0.5, 0.04))
	crack.call(Vector3(0, 0.92, -0.37), Vector3.ZERO, Vector3(0.55, 0.07, 0.04))
	# left arm + big fist
	b.tube([Vector3(-1.0, 1.95, 0.0), Vector3(-1.3, 1.4, -0.1), Vector3(-1.38, 0.95, -0.2)], [0.32, 0.3, 0.28], 5, KG_ROCK, Vector3(0, 0, -1), 0.0, false, false)
	b.rock(Vector3(-1.4, 0.7, -0.22), Vector3(0.48, 0.46, 0.45), KG_LIGHT, 4, 5, 3, 0.2)
	crack.call(Vector3(-1.3, 1.45, -0.34), Vector3(0, 0, 14), Vector3(0.07, 0.6, 0.04))
	# right arm raised, gripping the club over the shoulder
	b.tube([Vector3(1.0, 1.95, 0.0), Vector3(1.35, 1.6, -0.2), Vector3(1.45, 1.25, -0.45)], [0.32, 0.3, 0.27], 5, KG_ROCK, Vector3(0, 0, -1), 0.0, false, false)
	b.rock(Vector3(1.5, 1.15, -0.5), Vector3(0.42, 0.4, 0.4), KG_LIGHT, 6, 5, 3, 0.2)
	# the club: thick tapered haft tilted up and back, huge rock head with glowing seams
	b.T(Vector3(1.5, 1.2, -0.5), Vector3(8, 0, -24))
	b.tube([Vector3(0, -0.5, 0), Vector3(0, 0.4, 0), Vector3(0, 1.4, 0)],
		[Vector2(0.15, 0.15), Vector2(0.2, 0.2), Vector2(0.28, 0.28)], 5, BM.H("#5E4538"), Vector3(0, 0, -1))
	b.rock(Vector3(0, 1.85, 0), Vector3(0.7, 0.62, 0.62), BM.lt(KG_LIGHT, 0.06), 15, 7, 3, 0.2)
	b.cone(Vector3(0, 2.3, 0), Vector3(0, 2.75, 0), 0.2, 4, KG_LIGHT)
	b.T(Vector3(1.5, 1.2, -0.5), Vector3(8, 0, -24))
	for s in [-1, 1]:
		b.cone(Vector3(s * 0.55, 1.9, 0), Vector3(s * 0.95, 1.9, 0), 0.14, 4, KG_LIGHT)
	b.box(Vector3(0, 1.9, -0.62), Vector3(0.5, 0.07, 0.04), KG_LAVA, 1.0, Vector2.ONE, false, false)
	b.box(Vector3(-0.1, 1.6, -0.55), Vector3(0.07, 0.4, 0.04), KG_LAVA, 1.0, Vector2.ONE, false, false)
	b.reset()
	return b
