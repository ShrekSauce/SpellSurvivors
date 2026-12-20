class_name SpellFx
extends Node3D
## Visuals of the 2026-12-18 base spells: Tentacle Slap, Garlic, Trail, Delayed Blasts, Mega Bomb, Traps (and Rune Minefield /
## Cinder Mines), Ricochet's hops and Time Bomb. Presentation only: it listens to Sim.fx_event (the same event a co-op client
## receives from the host) and, for the Garlic ward, reads the wizards' spell lists like SpellRenderer does for the orbit ring.
##
## Ground markings (trail patches, marks, target circles, trap sigils, the ward, shockwaves) are ONE MultiMesh with the
## spell_ground shader. Solid props are low-poly meshes built here: tentacles (a chain of tapered segments posed every
## frame), garlic cloves and the charm bulb, bombs, trap plates, time bombs with a blinking lamp and a countdown label.

const SH := "res://vfx/shaders/spell_ground.gdshader"
const GROUND_Y := 0.05
const STRIDE := 20          # 12 transform + 4 colour + 4 custom floats per MultiMesh instance
const BUSY := 150           # live pooled library effects above which the cosmetic extras are skipped
const SEGS := 9             # segments per tentacle
const TENT_POOL := 14
const BOMB_POOL := 4
const TBOMB_POOL := 14
const TRAP_CAP := 64
const STREAK_POOL := 16
const CLOVE_CAP := 64
const TRAP_ARM := 0.6       # = SpellSystem arm time of every Traps def (pool_time); the plate looks dim until then

enum K { TRAIL, TRAP, MARK, BOMB_AIM, WARD, SHOCK, BLOB, SCORCH }

var _clock := 0.0
var _decals: Array = []     # one-shot / timed ground markings: {k, pos, r, t0, life, col, seed}
var _gmm: MultiMeshInstance3D
var _gbuf := PackedFloat32Array()
var _gcap := 256
var _gn := 0

var _tents: Array = []      # pool: {root, segs[], active, ...}
var _bombs: Array = []      # pool of flying mega bombs
var _traps: Array = []      # live traps: {pos, r, t0, life, col, seed}
var _trap_mm: MultiMeshInstance3D
var _clove_mm: MultiMeshInstance3D
var _bulb_mm: MultiMeshInstance3D
var _tbombs: Array = []     # live time bombs: {uid, pos, t0, fuse, r, col, node}
var _tb_pool: Array = []
var _streaks: Array = []    # pool of straight light streaks (Ricochet hops): {mi, mat, t0, life}
var _streak_cursor := 0
var _pulse := {}            # player id -> clock time of the last garlic tick
var _colors := {}
var _juice: Juice

var _seg_mesh: ArrayMesh
var _tip_mesh: ArrayMesh
var _mat_body: StandardMaterial3D

func _ready() -> void:
	_build_ground()
	_build_props()
	_build_streaks()
	Sim.fx_event.connect(_on_fx)
	Sim.run_restarted.connect(_reset)

func _reset() -> void:
	_decals.clear()
	_traps.clear()
	for tb in _tbombs:
		(tb.node as Node3D).visible = false
	_tbombs.clear()
	for t in _tents:
		t.active = false
		t.root.visible = false
	for b in _bombs:
		b.active = false
		b.root.visible = false

# ------------------------------------------------------------------------------------------ build

func _build_ground() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	mm.mesh = plane
	mm.instance_count = _gcap
	mm.visible_instance_count = 0
	var mat := ShaderMaterial.new()
	mat.shader = load(SH)
	_gmm = MultiMeshInstance3D.new()
	_gmm.multimesh = mm
	_gmm.material_override = mat
	_gmm.custom_aabb = AABB(Vector3(-400, -2, -400), Vector3(800, 8, 800))
	_gmm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_gmm)
	_gbuf.resize(_gcap * STRIDE)

## Appends a flat-shaded surface of revolution to `st`. `profile` is a list of Vector2(radius, height) from top to bottom;
## sides alternate between colours `a` and `b`; `rib` pulls every odd vertex ring in (a ribbed bulb); `at` offsets it.
static func _add_revolve(st: SurfaceTool, profile: Array, sides: int, a: Color, b: Color, rib := 0.0, at := Vector3.ZERO, scale := 1.0, cols: Array = []) -> void:
	for i in profile.size() - 1:
		var p0: Vector2 = profile[i]
		var p1: Vector2 = profile[i + 1]
		for k in sides:
			var f0 := 1.0 - (rib if k % 2 == 1 else 0.0)
			var f1 := 1.0 - (rib if (k + 1) % 2 == 1 else 0.0)
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var v00 := at + Vector3(cos(a0) * p0.x * f0, p0.y, sin(a0) * p0.x * f0) * scale
			var v01 := at + Vector3(cos(a1) * p0.x * f1, p0.y, sin(a1) * p0.x * f1) * scale
			var v10 := at + Vector3(cos(a0) * p1.x * f0, p1.y, sin(a0) * p1.x * f0) * scale
			var v11 := at + Vector3(cos(a1) * p1.x * f1, p1.y, sin(a1) * p1.x * f1) * scale
			var c: Color = (cols[k % cols.size()] if not cols.is_empty() else (a if k % 2 == 0 else b))
			for v in [v00, v10, v11, v00, v11, v01]:
				st.set_color(c)
				st.add_vertex(v)

static func _revolve(profile: Array, sides: int, a: Color, b: Color, rib := 0.0, cols: Array = []) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_revolve(st, profile, sides, a, b, rib, Vector3.ZERO, 1.0, cols)
	st.generate_normals()
	return st.commit()

func _lit(emission := Color(0, 0, 0), energy := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true   # the colours below are picked as ordinary sRGB hex values
	m.roughness = 0.75
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	return m

func _mm_of(mesh: Mesh, mat: Material, cap: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-400, -4, -400), Vector3(800, 12, 800))
	add_child(mi)
	return mi

func _build_streaks() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(1, 1, 1)
	for i in STREAK_POOL:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = m
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_streaks.append({"mi": mi, "mat": m, "t0": -10.0, "life": 0.2, "w": 0.16})

func _streak(from: Vector2, to: Vector2, col: Color, life: float, width := 0.16) -> void:
	var d := to - from
	var len := d.length()
	if len < 0.05:
		return
	var st: Dictionary = _streaks[_streak_cursor]
	_streak_cursor = (_streak_cursor + 1) % STREAK_POOL
	var mi: MeshInstance3D = st.mi
	var mid := (from + to) * 0.5
	mi.position = Vector3(mid.x, 1.0, mid.y)
	mi.rotation = Vector3(0, atan2(-d.x, -d.y), 0)
	mi.scale = Vector3(0.12, 0.12, len)
	st.t0 = _clock
	st.life = life
	st.col = col
	st.w = width
	mi.visible = true

func _tick_streaks() -> void:
	for st in _streaks:
		var mi: MeshInstance3D = st.mi
		if not mi.visible:
			continue
		var u: float = (_clock - st.t0) / st.life
		if u >= 1.0:
			mi.visible = false
			continue
		var c: Color = st.col
		var a := 1.0 - u
		st.mat.albedo_color = Color(lerpf(c.r, 1.0, 0.55), lerpf(c.g, 1.0, 0.55), lerpf(c.b, 1.0, 0.55), a * a)
		var w: float = st.w * (1.0 - u * 0.7)
		mi.scale = Vector3(w, w, mi.scale.z)

func _build_props() -> void:
	# --- tentacle: tapered six-sided segments, teal with a paler underside; the tip is a cone
	# purple body with a pink stripe (the icon's colours); the side facing +Z is up when the tentacle lies flat
	var teal := Color("8a5cf0")
	var stripe: Array = [Color("ff6fa0"), Color("a678ff"), Color("b58cff"), Color("8a5cf0"), Color("6a45c8"), Color("7a52dc")]
	_seg_mesh = _revolve([Vector2(0.88, 1.0), Vector2(1.0, 0.0)], 6, teal, teal, 0.0, stripe)
	_tip_mesh = _revolve([Vector2(0.0, 1.0), Vector2(0.5, 0.93), Vector2(0.85, 0.62), Vector2(1.0, 0.0)], 6, teal, teal, 0.0, stripe)
	_mat_body = _lit(Color("5a34b0"), 0.25)
	for i in TENT_POOL:
		var root := Node3D.new()
		root.visible = false
		add_child(root)
		var segs: Array[MeshInstance3D] = []
		for j in SEGS:
			var mi := MeshInstance3D.new()
			mi.mesh = _tip_mesh if j == SEGS - 1 else _seg_mesh
			mi.material_override = _mat_body
			root.add_child(mi)
			segs.append(mi)
		_tents.append({"root": root, "segs": segs, "active": false, "base": Vector2.ZERO, "aim": 0.0, "half": 0.5, "reach": 3.0,
			"t0": 0.0, "hit": 0.2, "struck": false, "col": teal})
	# --- garlic: a faceted bulb (the charm by the wizard) and a single clove (the floating ring)
	var iv := Color("f6f0d2")
	var iv2 := Color("e4dbb0")
	var bulb := _revolve([Vector2(0.0, 0.42), Vector2(0.06, 0.34), Vector2(0.17, 0.2), Vector2(0.3, 0.0), Vector2(0.27, -0.16), Vector2(0.0, -0.25)], 8, iv, iv2, 0.12)
	var clove := _revolve([Vector2(0.0, 0.3), Vector2(0.07, 0.21), Vector2(0.15, 0.02), Vector2(0.11, -0.14), Vector2(0.0, -0.21)], 6, iv, iv2, 0.1)
	var gmat := _lit(Color("fff4c8"), 0.45)
	_bulb_mm = _mm_of(bulb, gmat, 8)
	_clove_mm = _mm_of(clove, gmat, CLOVE_CAP)
	# --- trap plate: a low octagonal stone with a glowing rim and three small spikes
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_revolve(st, [Vector2(0.0, 0.1), Vector2(0.38, 0.1), Vector2(0.44, 0.05), Vector2(0.44, 0.0), Vector2(0.0, 0.0)], 8,
		Color("5c6a3a"), Color("4a5630"))
	for k in 3:
		_add_revolve(st, [Vector2(0.0, 0.34), Vector2(0.07, 0.1)], 4, Color("d8ff6a"), Color("b8e02a"), 0.0,
			Vector3(cos(k * TAU / 3.0) * 0.2, 0.08, sin(k * TAU / 3.0) * 0.2))
	st.generate_normals()
	_trap_mm = _mm_of(st.commit(), _lit(Color("b8e02a"), 0.5), TRAP_CAP)
	# --- the mega bomb: a dark faceted ball with a lit fuse
	for i in BOMB_POOL:
		var root := Node3D.new()
		root.visible = false
		add_child(root)
		var body := MeshInstance3D.new()
		var prof: Array = []
		for s in 7:
			var an := PI * s / 6.0
			prof.append(Vector2(0.5 * sin(an), 0.5 * cos(an)))
		body.mesh = _revolve(prof, 9, Color("2a2040"), Color("3a2c58"))
		body.material_override = _lit(Color("ff9a2a"), 0.18)
		root.add_child(body)
		var band := MeshInstance3D.new()
		band.mesh = _revolve([Vector2(0.51, 0.1), Vector2(0.51, -0.1)], 9, Color("ff9a2a"), Color("ffcf5a"))
		band.material_override = _lit(Color("ff9a2a"), 1.2)
		root.add_child(band)
		var fuse := MeshInstance3D.new()
		fuse.mesh = _revolve([Vector2(0.05, 0.25), Vector2(0.05, 0.0)], 5, Color("6b4a2a"), Color("6b4a2a"))
		fuse.material_override = _lit()
		fuse.position = Vector3(0, 0.55, 0)
		root.add_child(fuse)
		var spark := MeshInstance3D.new()
		spark.mesh = _revolve([Vector2(0.0, 0.1), Vector2(0.1, 0.0), Vector2(0.0, -0.1)], 5, Color("ffe08a"), Color("ff9a2a"))
		spark.material_override = _lit(Color("ffb02a"), 3.0)
		spark.position = Vector3(0, 0.84, 0)
		spark.name = "Spark"
		root.add_child(spark)
		_bombs.append({"root": root, "active": false, "from": Vector2.ZERO, "to": Vector2.ZERO, "t0": 0.0, "flight": 1.0, "r": 4.0})
	# --- time bombs: a small crimson ball, a blinking lamp and a countdown number
	for i in TBOMB_POOL:
		var root := Node3D.new()
		root.visible = false
		add_child(root)
		var body := MeshInstance3D.new()
		var prof: Array = []
		for s in 6:
			var an := PI * s / 5.0
			prof.append(Vector2(0.3 * sin(an), 0.3 * cos(an)))
		body.mesh = _revolve(prof, 8, Color("44121f"), Color("5a1a2a"))
		body.material_override = _lit(Color("ff3b5c"), 0.25)
		root.add_child(body)
		var lamp := MeshInstance3D.new()
		lamp.mesh = _revolve([Vector2(0.0, 0.12), Vector2(0.13, 0.0), Vector2(0.0, -0.12)], 5, Color("ff6a7a"), Color("ff3b5c"))
		lamp.material_override = _lit(Color("ff3b5c"), 3.5)
		lamp.position = Vector3(0, 0.34, 0)
		lamp.name = "Lamp"
		root.add_child(lamp)
		var lb := Label3D.new()
		lb.name = "Count"
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.fixed_size = false
		lb.pixel_size = 0.011
		lb.font_size = 110
		lb.outline_size = 22
		lb.outline_modulate = Color(0.1, 0.02, 0.05)
		lb.modulate = Color(1, 0.9, 0.9)
		lb.position = Vector3(0, 0.95, 0)
		root.add_child(lb)
		_tb_pool.append(root)

# ------------------------------------------------------------------------------------------ events

func _color(spell_id: String) -> Color:
	if not _colors.has(spell_id):
		var d := Sim.spell_def(spell_id)
		_colors[spell_id] = d.color if d else Color.WHITE
	return _colors[spell_id]

func _shake(a: float) -> void:
	if _juice == null:
		for c in get_parent().get_children():
			if c is Juice:
				_juice = c
	if _juice != null:
		_juice.shake(a)

func _decal(k: int, pos: Vector2, r: float, life: float, col: Color, seed := -1.0) -> void:
	_decals.append({"k": k, "pos": pos, "r": r, "t0": _clock, "life": maxf(life, 0.05), "col": col,
		"seed": seed if seed >= 0.0 else randf()})

func _busy() -> bool:
	return Vfx.active_count() > BUSY

func _on_fx(fx: String, pos: Vector2, dir: Vector2, size: float, time: float, spell_id: String, _level: int) -> void:
	var col := _color(spell_id)
	match fx:
		"trail_seg":
			_decal(K.TRAIL, pos, size * 1.3, time, col)
		"mark":
			_decal(K.MARK, pos, size, time, col)
		"mark_pop":
			_decal(K.SHOCK, pos, size * 1.15, 0.45, col)
			_decal(K.SCORCH, pos, size * 0.9, 2.5, col)
			if not _busy():
				Vfx.play("bolt_hit", pos, {"color": col, "level": 2, "height": 0.6, "size": size * 0.9})
				Vfx.play("hit_tick", pos, {"color": Color.WHITE, "height": 0.8})
		"bomb_throw":
			_start_bomb(pos, pos + dir, time, size)
		"bomb_blast":
			_decal(K.SHOCK, pos, size * 1.25, 0.8, col)
			_decal(K.SCORCH, pos, size * 0.95, 5.0, col)
			Vfx.play("fire_blast", pos, {"color": col, "radius": size * 0.55, "level": 3, "intensity": 1.1})
			Vfx.play("nova_cast", pos, {"radius": size * 0.9, "color": col.lightened(0.2), "level": 2})
			_shake(0.55)
		"trap_set":
			_traps.append({"pos": pos, "r": size, "t0": _clock, "life": time, "col": col, "seed": randf()})
		"trap_gone":
			_drop_trap(pos)
		"trap_burst":
			_drop_trap(pos)
			_decal(K.SHOCK, pos, size * 1.1, 0.4, col)
			if not _busy():
				Vfx.play("bolt_hit", pos, {"color": col, "level": 2, "height": 0.5, "size": size * 0.8})
				Vfx.play("thorn_spike", pos, {"color": col, "size": size / 0.75 * 0.8})
		"tentacle":
			_start_tentacle(pos, dir, size, time, col)
		"garlic_tick":
			var best := -1
			var bd := 4.0
			for id in Sim.players:
				var d: float = (Sim.players[id] as PlayerState).pos.distance_to(pos)
				if d < bd:
					bd = d
					best = id
			if best >= 0:
				_pulse[best] = _clock
		"timebomb_stick":
			_start_time_bomb(pos, size, time, col)
		"timebomb_pop":
			_pop_time_bomb(pos)
			_decal(K.SHOCK, pos, size * 1.2, 0.5, col)
			Vfx.play("fire_blast", pos, {"color": col, "radius": size * 0.55, "level": 2, "intensity": 1.0})
			_shake(0.2)
		"bounce":
			if not _busy():
				_streak(pos, pos + dir, col, 0.28)
				Vfx.play("hit_tick", pos + dir, {"color": col.lightened(0.4), "height": 0.9})
		"kit_ray":   # a composed fusion's lingering straight ray: wider and longer than a hop streak
			_streak(pos, pos + dir, col, maxf(time, 0.15), clampf(size * 1.4, 0.16, 0.9))
			if not _busy():
				Vfx.play("hit_tick", pos + dir, {"color": col.lightened(0.4), "height": 1.0})

func _drop_trap(pos: Vector2) -> void:
	var best := -1
	var bd := 0.6
	for i in _traps.size():
		var d: float = (_traps[i].pos as Vector2).distance_to(pos)
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		_traps.remove_at(best)

# ------------------------------------------------------------------------------------------ tentacles

func _start_tentacle(base: Vector2, dir: Vector2, reach: float, hit_time: float, col: Color) -> void:
	var t: Dictionary = {}
	for c in _tents:
		if not c.active:
			t = c
			break
	if t.is_empty():
		t = _tents[0]   # all busy: reuse the oldest-started one
		for c in _tents:
			if c.t0 < t.t0:
				t = c
	t.active = true
	t.base = base
	t.aim = dir.angle()
	t.half = clampf(dir.length(), 0.2, 1.5)
	t.reach = reach
	t.t0 = _clock
	t.hit = maxf(hit_time, 0.12)
	t.struck = false
	t.col = col
	t.root.visible = true

func _pose_tentacle(t: Dictionary) -> void:
	var age: float = _clock - t.t0
	var th: float = t.hit
	if age > th + 0.8:
		t.active = false
		t.root.visible = false
		return
	var rise := clampf(age / (th * 0.85), 0.0, 1.0)
	rise = 1.0 - (1.0 - rise) * (1.0 - rise)
	var sl := clampf((age - th * 0.85) / (th * 0.15 + 0.1), 0.0, 1.0)
	sl = sl * sl * (3.0 - 2.0 * sl)
	var out := clampf((age - (th + 0.3)) / 0.45, 0.0, 1.0)
	var ext := lerpf(0.14, 1.0, sl) * (1.0 - out * 0.5)
	var lift := rise * lerpf(1.9, 0.05, sl)
	var psi := lerpf(t.half * 1.15, -t.half, sl)
	var emerge := -1.2 * (1.0 - clampf(age / (th * 0.55), 0.0, 1.0)) - out * 1.3
	var lag := 0.6 * sin(PI * sl)
	var pts: Array[Vector3] = []
	var base: Vector2 = t.base
	for j in SEGS + 1:
		var s := float(j) / SEGS
		var th_j: float = t.aim + psi + lag * s * s
		var d: float = t.reach * ext * s
		var h := emerge + lift * s + 0.4 * sin(PI * s) * ext
		pts.append(Vector3(base.x + cos(th_j) * d, h, base.y + sin(th_j) * d))
	var r0 := 0.34
	for j in SEGS:
		var a: Vector3 = pts[j]
		var b: Vector3 = pts[j + 1]
		var v := b - a
		var len := v.length()
		var mi: MeshInstance3D = t.segs[j]
		if len < 0.001:
			mi.visible = false
			continue
		mi.visible = true
		var y := v / len
		var x := y.cross(Vector3.UP)
		if x.length() < 0.01:
			x = Vector3.RIGHT
		x = x.normalized()
		var z := x.cross(y)
		var rr := r0 * pow(0.88, j)
		mi.transform = Transform3D(Basis(x * rr, y * len, z * rr), a)
	if not t.struck and age >= th:
		t.struck = true
		if not _busy():
			var tip := Vector2(pts[SEGS].x, pts[SEGS].z)
			var mid := Vector2(pts[SEGS - 3].x, pts[SEGS - 3].z)
			Vfx.play("bolt_hit", tip, {"color": t.col.lightened(0.3), "level": 2, "height": 0.4, "size": 0.9})
			Vfx.play("hit_tick", mid, {"color": Color.WHITE, "height": 0.5})

# ------------------------------------------------------------------------------------------ bombs

func _start_bomb(from: Vector2, to: Vector2, flight: float, r: float) -> void:
	var b: Dictionary = {}
	for c in _bombs:
		if not c.active:
			b = c
			break
	if b.is_empty():
		b = _bombs[0]
	b.active = true
	b.from = from
	b.to = to
	b.t0 = _clock
	b.flight = maxf(flight, 0.2)
	b.r = r
	b.root.visible = true
	_decal(K.BOMB_AIM, to, r, flight, Color("ff9a2a"))

func _start_time_bomb(pos: Vector2, r: float, fuse: float, col: Color) -> void:
	var uid := -1
	var bd := 2.2
	var em := Sim.enemies
	for i in em.count:
		var d := em.pos[i].distance_to(pos)
		if d < bd and em.hp[i] > 0.0:
			bd = d
			uid = em.uid[i]
	var node: Node3D = null
	for n in _tb_pool:
		var used := false
		for tb in _tbombs:
			if tb.node == n:
				used = true
				break
		if not used:
			node = n
			break
	if node == null:
		return
	node.visible = true
	_tbombs.append({"uid": uid, "pos": pos, "t0": _clock, "fuse": fuse, "r": r, "col": col, "node": node})

func _pop_time_bomb(pos: Vector2) -> void:
	var best := -1
	var bd := 2.5
	for i in _tbombs.size():
		var d: float = (_tbombs[i].pos as Vector2).distance_to(pos)
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		(_tbombs[best].node as Node3D).visible = false
		_tbombs.remove_at(best)

# ------------------------------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	if not Sim.paused:
		_clock += delta
	var f := Sim.interp_fraction()
	_gn = 0
	# timed decals
	var i := _decals.size() - 1
	while i >= 0:
		var d: Dictionary = _decals[i]
		var u: float = (_clock - d.t0) / d.life
		if u >= 1.0:
			_decals.remove_at(i)
		else:
			_put(d.k, d.pos, d.r, u, d.col, d.seed, 0.0, GROUND_Y + 0.004 * d.k)
		i -= 1
	_tick_streaks()
	_draw_wards(f)
	_draw_traps()
	_draw_bombs()
	_draw_time_bombs()
	for t in _tents:
		if t.active:
			_pose_tentacle(t)
	_flush()

func _put(k: int, pos: Vector2, r: float, u: float, col: Color, z: float, w: float, y: float) -> void:
	if _gn >= _gcap:
		_gcap *= 2
		_gmm.multimesh.instance_count = _gcap
		_gbuf.resize(_gcap * STRIDE)
	var o := _gn * STRIDE
	_gn += 1
	_gbuf[o] = r;  _gbuf[o + 1] = 0.0; _gbuf[o + 2] = 0.0; _gbuf[o + 3] = pos.x
	_gbuf[o + 4] = 0.0; _gbuf[o + 5] = 1.0; _gbuf[o + 6] = 0.0; _gbuf[o + 7] = y
	_gbuf[o + 8] = 0.0; _gbuf[o + 9] = 0.0; _gbuf[o + 10] = r; _gbuf[o + 11] = pos.y
	_gbuf[o + 12] = col.r; _gbuf[o + 13] = col.g; _gbuf[o + 14] = col.b; _gbuf[o + 15] = 1.0
	_gbuf[o + 16] = u; _gbuf[o + 17] = float(k); _gbuf[o + 18] = z; _gbuf[o + 19] = w

func _flush() -> void:
	_gmm.multimesh.buffer = _gbuf
	_gmm.multimesh.visible_instance_count = _gn

## Garlic wards: the rune ring on the ground, the floating cloves circling inside it and the charm bulb by the wizard.
func _draw_wards(f: float) -> void:
	var nc := 0
	var nb := 0
	var tm := Time.get_ticks_msec() * 0.001
	for id in Sim.players:
		var pl: PlayerState = Sim.players[id]
		if not pl.alive:
			continue
		for sp in pl.spells:
			if sp.def.kind != SpellDef.Kind.GARLIC:
				continue
			var c := pl.prev_pos.lerp(pl.pos, f)
			var r := SpellSystem.radius_for(sp, pl)
			var pulse := clampf(1.0 - (_clock - float(_pulse.get(id, -9.0))) / 0.35, 0.0, 1.0)
			_put(K.WARD, c, r, 0.0, sp.def.color, _clock, pulse, GROUND_Y)
			var n := SpellSystem.count_for(sp, pl)
			for k in n:
				if nc >= CLOVE_CAP:
					break
				var a := _clock * 0.55 + k * TAU / n
				var rr := r * 0.84
				var bob := 0.5 + 0.14 * sin(_clock * 2.2 + k * 1.7)
				var xf := Transform3D(Basis(Vector3.UP, _clock * 1.3 + k).rotated(Vector3.RIGHT, 0.35 * sin(_clock + k)), Vector3(c.x + cos(a) * rr, bob, c.y + sin(a) * rr))
				xf = xf.scaled_local(Vector3.ONE * (1.0 + 0.0 * pulse))
				_clove_mm.multimesh.set_instance_transform(nc, xf)
				_clove_mm.multimesh.set_instance_color(nc, Color(1, 1, 1, 1).lerp(Color(1.3, 1.3, 1.1), pulse))
				nc += 1
			if nb < 8:
				var bob2 := 1.55 + 0.12 * sin(tm * 2.0 + id)
				var bxf := Transform3D(Basis(Vector3.UP, _clock * 0.9).scaled(Vector3.ONE * 0.62), Vector3(c.x + 0.85, bob2, c.y + 0.2))
				_bulb_mm.multimesh.set_instance_transform(nb, bxf)
				_bulb_mm.multimesh.set_instance_color(nb, Color.WHITE)
				nb += 1
	_clove_mm.multimesh.visible_instance_count = nc
	_bulb_mm.multimesh.visible_instance_count = nb

func _draw_traps() -> void:
	var n := 0
	var i := _traps.size() - 1
	while i >= 0:
		var t: Dictionary = _traps[i]
		var age: float = _clock - t.t0
		if age > t.life:
			_traps.remove_at(i)
		else:
			var arm := clampf(age / TRAP_ARM, 0.0, 1.0)
			_put(K.TRAP, t.pos, t.r, age / t.life, t.col, t.seed, 1.0 if arm >= 1.0 else arm, GROUND_Y + 0.006)
			if n < TRAP_CAP:
				var sy := 0.25 + 0.75 * clampf(arm, 0.0, 1.0)
				var xf := Transform3D(Basis.from_scale(Vector3(1.0, sy, 1.0)), Vector3(t.pos.x, 0.0, t.pos.y))
				_trap_mm.multimesh.set_instance_transform(n, xf)
				_trap_mm.multimesh.set_instance_color(n, Color.WHITE.lerp(Color(1.2, 1.25, 0.8), 0.5 + 0.5 * sin(_clock * 6.0 + t.seed * 6.0) if arm >= 1.0 else 0.0))
				n += 1
		i -= 1
	_trap_mm.multimesh.visible_instance_count = n

func _draw_bombs() -> void:
	for b in _bombs:
		if not b.active:
			continue
		var u: float = (_clock - b.t0) / b.flight
		if u >= 1.0:
			b.active = false
			b.root.visible = false
			continue
		var p: Vector2 = (b.from as Vector2).lerp(b.to, u)
		var h := 0.9 + sin(u * PI) * 7.0 * clampf(b.from.distance_to(b.to) / 8.0, 0.55, 1.0)
		var root: Node3D = b.root
		root.position = Vector3(p.x, h, p.y)
		root.rotation = Vector3(0.0, _clock * 2.0, sin(_clock * 3.0) * 0.25)
		root.scale = Vector3.ONE * 1.05
		var spark := root.get_node("Spark") as Node3D
		spark.scale = Vector3.ONE * (0.8 + 0.5 * absf(sin(_clock * 17.0)))
		_put(K.BLOB, p, 1.1 + 0.5 * (1.0 - sin(u * PI)), u, Color.BLACK, 0.0, 0.0, GROUND_Y - 0.01)

func _draw_time_bombs() -> void:
	var em := Sim.enemies
	var i := _tbombs.size() - 1
	while i >= 0:
		var tb: Dictionary = _tbombs[i]
		var age: float = _clock - tb.t0
		if age > tb.fuse + 0.4:
			(tb.node as Node3D).visible = false
			_tbombs.remove_at(i)
			i -= 1
			continue
		if tb.uid >= 0:
			var idx := em.uid.find(tb.uid)
			if idx >= 0 and idx < em.count and em.hp[idx] > 0.0:
				tb.pos = em.pos[idx]
		var p: Vector2 = tb.pos
		var node: Node3D = tb.node
		var left := maxf(tb.fuse - age, 0.0)
		var u := clampf(age / tb.fuse, 0.0, 1.0)
		node.position = Vector3(p.x, 2.0 + 0.08 * sin(_clock * 5.0), p.y)
		node.rotation.y = _clock * 1.5
		var rate := 2.0 + 9.0 * u * u
		var on := fmod(age * rate, 1.0) < 0.55
		(node.get_node("Lamp") as Node3D).visible = on
		var lb := node.get_node("Count") as Label3D
		lb.text = str(ceili(left)) if left > 0.0 else ""
		lb.modulate = Color(1, 0.9, 0.9).lerp(Color(1, 0.35, 0.4), u)
		_put(K.MARK, p, tb.r, u, tb.col, 0.0, 0.0, GROUND_Y + 0.02)
		i -= 1
