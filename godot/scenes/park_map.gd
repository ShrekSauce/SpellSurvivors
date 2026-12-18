class_name ParkMap
extends Node3D
## Presentation for the park map (Sim.map.def): lawn, forest rim, water, bridges, blocker props,
## decor scatter, wading FX and the F3 debug overlay. Reads the sim, never writes it.
## Everything static is MultiMesh per prop type; the layout is seeded (def.decor_seed).

const FOREST_FLOOR := Color("#2B5C39")
const LAWN_Y := 0.0
const SHORE_Y := 0.02
const WATER_Y := 0.035
const TREE_ROWS := 9
const TREE_ROW_GAP := 2.5
const TREE_STEP := 2.3
const DECOR_KINDS := ["tuft", "flower_cream", "flower_gold", "stone", "lily", "reeds", "flower_bed_a", "flower_bed_b", "crate", "stepping_stone"]

var _def: MapDef
var _col: MapCollision
var _rng := RandomNumberGenerator.new()
var _solid_mat: Material   # OcclusionFade shader material (props dither away between the camera and the local wizard)
var _decor_mat: StandardMaterial3D
var _water_polys: Array[PackedVector2Array] = []   # water clipped to the lawn (visual + pads)
var _inst := {}                                     # name -> {mesh, mat, xf: Array[Transform3D], tint: PackedColorArray, shadow}
var _debug: Node3D
var _v_pool: WakePool
var _ring_pool: WakePool
var _splash: CPUParticles3D
var _was_in_water := false
var _stamp_t := 0.0
var _scan := 0
var _big := false                                  # big map (def.boss_arena.z > 0): chunked MultiMeshes + district content
const WHEEL_SCALE := 0.55   # Valley Run: a landmark, not a skyscraper (was 1.0: 14 u tall next to a 1.7 u wizard)
var _rotor: MeshInstance3D                          # Ferris wheel rotor (turns slowly)
var _wheel := Vector2.INF
var _stall_pending: Array[Vector2] = []

func _ready() -> void:
	_col = Sim.map
	_def = _col.def
	_rng.seed = _def.decor_seed
	_big = MapKit.is_big(_def)
	_solid_mat = OcclusionFade.prop_material(false)
	_decor_mat = _make_mat(true)
	_build_floor()
	_build_lawn()
	_build_water()
	_build_bridges()
	if _big:
		_build_big_ground()
	_build_blockers()
	_build_treeline()
	_build_decor()
	if _big:
		_build_big_decor()
	_flush_instances()
	_build_debug()
	_build_wake()
	if OS.get_cmdline_user_args().has("--debug-map"):
		set_debug(true)

## Yaw then per-axis scale in the prop's own frame (Basis.scaled would scale world axes).
func _bs(yaw: float, sc: Vector3) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis.from_scale(sc)

func _make_mat(double_sided: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	m.metallic_specular = 0.25
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

# --- ground ------------------------------------------------------------------------------------

func _build_floor() -> void:
	# The big plane under everything: forest floor, so the camera never sees a void.
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(500, 500)
	mi.mesh = plane
	var m := StandardMaterial3D.new()
	m.albedo_color = FOREST_FLOOR
	m.roughness = 1.0
	mi.material_override = m
	mi.position.y = -0.04
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _lawn_polygon() -> PackedVector2Array:
	var polys := Geometry2D.offset_polygon(_def.boundary, 3.0, Geometry2D.JOIN_ROUND)
	return polys[0]

func _build_lawn() -> void:
	var mesh := _poly_mesh([_lawn_polygon()], LAWN_Y)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var sm := ShaderMaterial.new()
	sm.shader = load("res://scenes/park_ground.gdshader")
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Triangulates polygons into one upward-facing flat mesh at height y.
func _poly_mesh(polys: Array, y: float) -> ArrayMesh:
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

# --- water -------------------------------------------------------------------------------------

func _build_water() -> void:
	var lawn := _lawn_polygon()
	var shore: Array = []
	var inner: Array = []
	for w in _def.water:
		for clipped in Geometry2D.intersect_polygons(w, lawn):
			_water_polys.append(clipped)
			shore.append(clipped)
			for ip in Geometry2D.offset_polygon(clipped, -0.45, Geometry2D.JOIN_ROUND):
				inner.append(ip)
	var shore_mi := MeshInstance3D.new()
	shore_mi.mesh = _poly_mesh(shore, SHORE_Y)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("#A4DFCC")
	sm.roughness = 0.9
	shore_mi.material_override = sm
	shore_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shore_mi)
	var water_mi := MeshInstance3D.new()
	water_mi.mesh = _poly_mesh(inner, WATER_Y)
	var wm := ShaderMaterial.new()
	wm.shader = load("res://scenes/park_water.gdshader")
	water_mi.material_override = wm
	water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_mi)
	_build_lily_pads()
	for r in _def.island_rocks:
		_add("boulder", Transform3D(_bs(0.6, Vector3(r.z * 1.25, r.z * 1.0, r.z * 0.95) / 0.8),
			Vector3(r.x, WATER_Y - 0.1, r.y)), 1.0)

func _build_lily_pads() -> void:
	var spots: Array[Vector2] = []
	for p in [Vector2(38, 50), Vector2(54, 66), Vector2(50, 48), Vector2(36, 66)]:
		spots.append(p - Vector2(60, 60))
	for poly in _water_polys:
		if poly.size() < 40:
			continue
		var inset := Geometry2D.offset_polygon(poly, -1.3, Geometry2D.JOIN_ROUND)
		for ip in inset:
			var n := ip.size()
			if n < 3:
				continue
			var count := 9 if n < 120 else 5
			for k in count:
				spots.append(ip[_rng.randi() % n])
	for s in spots:
		if not _col.in_water(s) or s.distance_to(Vector2(-16, -2)) < 3.2:
			continue
		for k in _rng.randi_range(1, 3):
			var p := s + Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * (0.0 if k == 0 else 1.0)
			if not _col.in_water(p):
				continue
			var r := _rng.randf_range(0.45, 0.85)
			var b := _bs(_rng.randf() * TAU, Vector3(r, 1, r))
			_add("lily", Transform3D(b, Vector3(p.x, WATER_Y + 0.025, p.y)), _rng.randf_range(0.85, 1.0), false)

# --- bridges -----------------------------------------------------------------------------------

func _build_bridges() -> void:
	for i in _def.bridge_centers.size():
		var c := _def.bridge_centers[i]
		var sz := _def.bridge_sizes[i]
		var mi := MeshInstance3D.new()
		mi.mesh = BigProps.pier(sz.x, sz.y) if maxf(sz.x, sz.y) > 30.0 else ParkProps.bridge(sz.x, sz.y)
		mi.material_override = _solid_mat
		mi.position = Vector3(c.x, 0.0, c.y)
		mi.rotation.y = -_def.bridge_angles[i]
		add_child(mi)

# --- blockers ----------------------------------------------------------------------------------

func _build_blockers() -> void:
	var n := _def.circle_blockers.size()
	for i in n:
		var c := _def.circle_blockers[i]
		match _def.circle_kinds[i]:
			"clump":
				_grove(Vector2(c.x, c.y), c.z)
			"boulder":
				var s := c.z / 0.8
				_add("boulder", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s * 0.9, s)), Vector3(c.x, 0, c.y)), 1.0)
			"lamp":
				_add("lamp", Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(c.x, 0, c.y)), 1.0)
			"pgrove":
				var s := c.z / 2.0 * _rng.randf_range(0.95, 1.12)
				_add("pgrove", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(c.x, 0, c.y)), _rng.randf_range(0.9, 1.0))
			"standing_stone":
				_add("standing_stone", Transform3D(_bs(_rng.randf() * TAU, Vector3.ONE * _rng.randf_range(0.9, 1.15)), Vector3(c.x, 0, c.y)), _rng.randf_range(0.9, 1.0))
			"stall":
				_stall_pending.append(Vector2(c.x, c.y))
			"wheel_base":
				_wheel = Vector2(c.x, c.y)
				_add("wheel_frame", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * WHEEL_SCALE), Vector3(c.x, 0, c.y)), 1.0)
				_rotor = MeshInstance3D.new()
				_rotor.mesh = BigProps.wheel_rotor()
				_rotor.material_override = _solid_mat
				_rotor.position = Vector3(c.x, 7.4 * WHEEL_SCALE, c.y)
				_rotor.scale = Vector3.ONE * WHEEL_SCALE
				add_child(_rotor)
			"tower_ruin":
				_add("tower_ruin", Transform3D(Basis(Vector3.UP, 0.4), Vector3(c.x, 0, c.y)), 1.0)
	for i in _def.box_centers.size():
		var c := _def.box_centers[i]
		var h := _def.box_halves[i]
		var a := _def.box_angles[i]
		match _def.box_kinds[i]:
			"outcrop":
				_outcrop(c, h, a)
			"bench":
				var face := _bench_facing(c, a)
				_add("bench", Transform3D(Basis(Vector3.UP, face), Vector3(c.x, 0, c.y)), 1.0)
			"hedge":
				_add("hedge_seg", Transform3D(_bs(-a, Vector3(h.x * 2.0, 1.0, h.y / 1.3)), Vector3(c.x, 0, c.y)), _rng.randf_range(0.92, 1.0))
	for sp in _stall_pending:   # market stalls face the wheel
		var face := 0.0
		if _wheel != Vector2.INF:
			var d := _wheel - sp
			face = atan2(-d.x, -d.y)
		_add("stall", Transform3D(Basis(Vector3.UP, face), Vector3(sp.x, 0, sp.y)), 1.0)
	_stall_pending.clear()

## Yaw for a bench whose long axis is `a`: seat toward the pond when it is near, else toward the map centre.
func _bench_facing(c: Vector2, a: float) -> float:
	var target := Vector2.ZERO
	if c.distance_to(Vector2(-14, -2)) < 20.0:
		target = Vector2(-14, -2)
	var perp := Vector2(sin(a), -cos(a)) # local -Z (the seat side) in (x, z)
	if perp.dot(target - c) < 0.0:
		perp = -perp
	# 3D yaw theta turns local -Z toward `perp`: -Z rotated by theta = (-sin t, -cos t) in (x, z).
	return atan2(-perp.x, -perp.y)

func _grove(c: Vector2, r: float) -> void:
	# Fill the solid circle with 2 oaks + 2 pines and a bush so it reads as one dense grove.
	var k := r / 2.4 * 0.9
	var layout := [
		["oak_hi", Vector2(-0.55, 0.25), 1.15], ["oak_hi", Vector2(0.95, -0.55), 0.95],
		["pine", Vector2(0.15, 1.15), 0.95], ["pine", Vector2(-1.1, -1.0), 0.88],
		["bush", Vector2(1.3, 0.95), 0.9]]
	var rot := _rng.randf() * TAU
	for e in layout:
		var off: Vector2 = (e[1] as Vector2).rotated(rot) * k
		var s: float = e[2] * k
		_add(e[0], Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(c.x + off.x, 0, c.y + off.y)),
			_rng.randf_range(0.9, 1.0))

func _outcrop(c: Vector2, h: Vector2, a: float) -> void:
	# The mesh is 5 x 3; tile it along the long side, scaled so the pieces fill the box.
	var long_is_x := h.x >= h.y
	var along := (h.x if long_is_x else h.y) * 2.0
	var across := (h.y if long_is_x else h.x) * 2.0
	var n := maxi(1, roundi(along / 4.6))
	var piece := along / n
	for k in n:
		var s := -along * 0.5 + (k + 0.5) * piece
		var local := Vector2(s, 0.0) if long_is_x else Vector2(0.0, s)
		var w := local.rotated(a) + c
		var sx := piece / 5.0 * 1.12
		var sz := across / 3.0 * 1.05
		var sy := clampf((sx + sz) * 0.5, 0.8, 2.2)
		# Mesh x runs along the box's long axis: yaw it onto the long axis direction.
		var yaw := -(a if long_is_x else a + PI / 2.0)
		_add("outcrop", Transform3D(_bs(yaw + (PI if (k + n) % 2 == 0 else 0.0), Vector3(sx, sy, sz)), Vector3(w.x, 0, w.y)), 1.0)

# --- forest rim --------------------------------------------------------------------------------

func _build_treeline() -> void:
	var poly := _def.boundary
	var stations := _stations(poly, TREE_STEP)
	for st in stations:
		var p: Vector2 = st[0]
		var t: Vector2 = st[1]
		var nrm := Vector2(-t.y, t.x)
		if Geometry2D.is_point_in_polygon(p + nrm * 0.6, poly):
			nrm = -nrm
		for k in TREE_ROWS:
			var d := -0.3 + k * TREE_ROW_GAP + _rng.randf_range(-0.5, 0.5)
			var q := p + nrm * d + t * _rng.randf_range(-0.9, 0.9)
			if _col.inside(q):
				continue
			var roll := _rng.randf()
			var kind := "oak_lo"
			if k <= 1:
				kind = "bush" if roll < 0.25 else ("pine" if roll < 0.5 else "oak_lo")
			else:
				kind = "pine" if roll < 0.5 else "oak_lo"
			var s := _rng.randf_range(0.85, 1.3) + k * 0.04
			if kind == "bush":
				s *= 0.9
			var shade := lerpf(1.0, 0.78, float(k) / TREE_ROWS)
			_add(kind, Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s * _rng.randf_range(0.95, 1.2), s)),
				Vector3(q.x, 0, q.y)), shade * _rng.randf_range(0.92, 1.0))

func _stations(poly: PackedVector2Array, step: float) -> Array:
	var out := []
	var n := poly.size()
	var carry := 0.0
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var seg := a.distance_to(b)
		if seg < 0.0001:
			continue
		var t := carry
		while t < seg:
			out.append([a.lerp(b, t / seg), (b - a) / seg])
			t += step
		carry = t - seg
	return out

# --- decor scatter -----------------------------------------------------------------------------

func _decor_ok(p: Vector2, r: float) -> bool:
	if not _col.spawn_ok(p, r + 0.3):
		return false
	if _col.in_water(p):
		return false
	for o in [Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5)]:
		if _col.in_water(p + o):
			return false
	for c in _def.clearings:
		if p.distance_to(Vector2(c.x, c.y)) < c.z + 1.5:
			return false
	if _big:   # no grass on the pier / bridge decks
		for i in _def.bridge_centers.size():
			var l := (p - _def.bridge_centers[i]).rotated(-_def.bridge_angles[i])
			var h := _def.bridge_sizes[i] * 0.5 + Vector2(0.6, 0.6)
			if absf(l.x) < h.x and absf(l.y) < h.y:
				return false
	return true

func _scatter_point() -> Vector2:
	var b := _col.bounds
	return Vector2(_rng.randf_range(b.position.x, b.end.x), _rng.randf_range(b.position.y, b.end.y))

func _build_decor() -> void:
	# Grass tufts in clusters, plus a thin even sprinkle.
	var area_k := _col.bounds.get_area() / 7400.0 if _big else 1.0   # big maps: scatter scales with the area
	for k in int(380 * area_k):
		var c := _scatter_point()
		for j in _rng.randi_range(2, 6):
			var p := c + Vector2(_rng.randf_range(-1.6, 1.6), _rng.randf_range(-1.6, 1.6))
			if _decor_ok(p, 0.2):
				var s := _rng.randf_range(0.8, 1.5)
				_add("tuft", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(p.x, 0, p.y)),
					_rng.randf_range(0.8, 1.0), false)
	# Flower patches: cream and buttercup clusters.
	for k in int(70 * area_k):
		var c := _scatter_point()
		var kind := "flower_cream" if k % 2 == 0 else "flower_gold"
		for j in _rng.randi_range(3, 6):
			var p := c + Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
			if _decor_ok(p, 0.2):
				var s := _rng.randf_range(0.8, 1.2)
				_add(kind, Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(p.x, 0, p.y)), 1.0, false)
	# Flush path stones.
	for k in int(55 * area_k):
		var c := _scatter_point()
		for j in _rng.randi_range(2, 4):
			var p := c + Vector2(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.2, 1.2))
			if _decor_ok(p, 0.3):
				var s := _rng.randf_range(0.5, 1.0)
				_add("stone", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, 1, s * _rng.randf_range(0.7, 1.0))),
					Vector3(p.x, 0.0, p.y)), _rng.randf_range(0.85, 1.0), false)
	# Pebbles along the shore.
	for poly in _water_polys:
		if poly.size() < 40:
			continue
		for k in 24:
			var v := poly[_rng.randi() % poly.size()]
			var p := v + Vector2(_rng.randf_range(-1.6, 1.6), _rng.randf_range(-1.6, 1.6))
			if _decor_ok(p, 0.3):
				var s := _rng.randf_range(0.35, 0.7)
				_add("stone", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, 1, s)), Vector3(p.x, 0.0, p.y)), 0.95, false)

# --- instance registry -------------------------------------------------------------------------

func _mesh_for(kind: String) -> Mesh:
	match kind:
		"oak_hi": return ParkProps.oak(1)
		"oak_lo": return ParkProps.oak(0)
		"pine": return ParkProps.pine()
		"bush": return ParkProps.bush()
		"outcrop": return ParkProps.outcrop()
		"boulder": return ParkProps.boulder()
		"bench": return ParkProps.bench()
		"lamp": return ParkProps.lamp()
		"tuft": return ParkProps.tuft()
		"flower_cream": return ParkProps.flower(ParkProps.PETAL, ParkProps.GOLD)
		"flower_gold": return ParkProps.flower(ParkProps.GOLD, ParkProps.PETAL)
		"stone": return ParkProps.stone()
		"lily": return ParkProps.lily()
		"pgrove": return BigProps.pine_grove()
		"hedge_seg": return BigProps.hedge_seg()
		"stall": return BigProps.stall()
		"crate": return BigProps.crate()
		"wheel_frame": return BigProps.wheel_frame()
		"standing_stone": return BigProps.standing_stone()
		"stepping_stone": return BigProps.stepping_stone()
		"tower_ruin": return BigProps.tower_ruin()
		"reeds": return BigProps.reeds()
		"flower_bed_a": return BigProps.flower_bed(Color("#FFF1D5"), Color("#E8BF55"))
		"flower_bed_b": return BigProps.flower_bed(Color("#E78BB5"), Color("#B69BE8"))
	return null

func _add(kind: String, xf: Transform3D, tint: float, shadow := true) -> void:
	if not _inst.has(kind):
		var decor := kind in DECOR_KINDS
		_inst[kind] = {"mesh": _mesh_for(kind), "mat": _decor_mat if decor else _solid_mat,
			"xf": [], "tint": PackedColorArray(), "shadow": shadow and not decor}
	var d: Dictionary = _inst[kind]
	d["xf"].append(xf)
	d["tint"].append(Color(tint, tint, tint, 1.0))

func _flush_instances() -> void:
	if _big:
		MapKit.flush_chunked(self, _inst, DECOR_KINDS, ["tuft", "flower_cream", "flower_gold", "flower_bed_a", "flower_bed_b"])
		return
	for kind in _inst:
		var d: Dictionary = _inst[kind]
		var xfs: Array = d["xf"]
		var step := GraphicsPreset.GRASS_KEEP if GraphicsPreset.low() and kind in ["tuft", "flower_cream", "flower_gold"] else 1 # LOW: thinner grass
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = d["mesh"]
		mm.instance_count = (xfs.size() + step - 1) / step
		for i in mm.instance_count:
			mm.set_instance_transform(i, xfs[i * step])
			mm.set_instance_color(i, d["tint"][i * step])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_" + kind
		mmi.multimesh = mm
		mmi.material_override = d["mat"]
		mmi.custom_aabb = AABB(Vector3(-80, -2, -80), Vector3(160, 14, 160))
		if not d["shadow"]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	_inst.clear()

# --- debug overlay (F3) ------------------------------------------------------------------------

func _build_debug() -> void:
	_debug = Node3D.new()
	_debug.visible = false
	add_child(_debug)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var yellow := Color("#FFD23F")
	for c in _def.clearings:
		var n := 48
		for i in n:
			if i % 2 == 0:
				_line(im, Vector2(c.x, c.y) + Vector2.from_angle(TAU * i / n) * c.z, Vector2(c.x, c.y) + Vector2.from_angle(TAU * (i + 1) / n) * c.z, yellow)
	var coral := Color("#FF6A5A")
	for i in _def.circle_blockers.size():
		var c := _def.circle_blockers[i]
		for k in 20:
			_line(im, Vector2(c.x, c.y) + Vector2.from_angle(TAU * k / 20) * c.z, Vector2(c.x, c.y) + Vector2.from_angle(TAU * (k + 1) / 20) * c.z, coral)
	for i in _def.box_centers.size():
		_rect(im, _def.box_centers[i], _def.box_halves[i], _def.box_angles[i], coral)
	for i in _def.bridge_centers.size():
		_rect(im, _def.bridge_centers[i], _def.bridge_sizes[i] * 0.5, _def.bridge_angles[i], Color("#FFA640"))
	var cyan := Color("#5CE1E6")
	var wp := _col.walk_poly
	for i in wp.size():
		_line(im, wp[i], wp[(i + 1) % wp.size()], cyan)
	var sp := _def.spawn
	_line(im, sp + Vector2(-1.2, 0), sp + Vector2(1.2, 0), yellow)
	_line(im, sp + Vector2(0, -1.2), sp + Vector2(0, 1.2), yellow)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = true
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_debug.add_child(mi)

func _line(im: ImmediateMesh, a: Vector2, b: Vector2, col: Color) -> void:
	im.surface_set_color(col)
	im.surface_add_vertex(Vector3(a.x, 0.3, a.y))
	im.surface_set_color(col)
	im.surface_add_vertex(Vector3(b.x, 0.3, b.y))

func _rect(im: ImmediateMesh, c: Vector2, h: Vector2, a: float, col: Color) -> void:
	var pts := [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]
	for i in 4:
		_line(im, c + (pts[i] as Vector2).rotated(a), c + (pts[(i + 1) % 4] as Vector2).rotated(a), col)

func set_debug(on: bool) -> void:
	_debug.visible = on

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		_debug.visible = not _debug.visible

# --- wading FX ---------------------------------------------------------------------------------

class WakePool:
	var mm := MultiMesh.new()
	var n := 0
	var x := PackedFloat32Array()
	var z := PackedFloat32Array()
	var yaw := PackedFloat32Array()
	var age := PackedFloat32Array()
	var life := PackedFloat32Array()
	var size := PackedFloat32Array()
	var live := PackedByteArray()
	var next := 0

	func _init(mesh: Mesh, count: int) -> void:
		n = count
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = n
		for a in [x, z, yaw, age, life, size]:
			a.resize(n)
		live.resize(n)
		for i in n:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			mm.set_instance_color(i, Color(1, 1, 1, 0))

	func stamp(px: float, pz: float, yw: float, sz: float, lf: float) -> void:
		var i := next
		next = (next + 1) % n
		x[i] = px
		z[i] = pz
		yaw[i] = yw
		age[i] = 0.0
		life[i] = lf
		size[i] = sz
		live[i] = 1

	func update(dt: float, age_mult: float) -> void:
		for i in n:
			if live[i] == 0:
				continue
			age[i] += dt * age_mult
			var k := age[i] / life[i]
			if k >= 1.0:
				live[i] = 0
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
				mm.set_instance_color(i, Color(1, 1, 1, 0))
				continue
			var s := size[i] * (0.55 + 0.9 * k)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw[i]) * Basis.from_scale(Vector3(s, 1, s)), Vector3(x[i], 0.06, z[i])))
			mm.set_instance_color(i, Color(1, 1, 1, (1.0 - k) * 0.7))

func _build_wake() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var foam := Color("#E4FAF2")
	# V wake: two tapered arms trailing behind the apex (local -Z is forward).
	var vm := ParkProps.MeshB.new()
	vm.facet = 0.0
	for sgn: float in [-1.0, 1.0]:
		var dir := Vector3(sgn * sin(0.5), 0, cos(0.5))
		var side := Vector3(dir.z, 0, -dir.x) * sgn
		var tip := dir * 1.5
		vm.tri_out(Vector3.ZERO, tip + side * 0.07, tip - side * 0.07, foam, Vector3(0, -1, 0))
		vm.tri_out(Vector3.ZERO, tip + side * 0.07, side * 0.09, foam, Vector3(0, -1, 0))
	var ring := ParkProps.MeshB.new()
	ring.facet = 0.0
	for i in 14:
		var a0 := TAU * i / 14
		var a1 := TAU * (i + 1) / 14
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		ring.quad_out(p0 * 0.45, p1 * 0.45, p1 * 0.58, p0 * 0.58, foam, Vector3(0, -1, 0))
	_v_pool = WakePool.new(vm.build(), 18)
	_ring_pool = WakePool.new(ring.build(), 36)
	for pool in [_v_pool, _ring_pool]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = pool.mm
		mmi.material_override = mat
		mmi.custom_aabb = AABB(Vector3(-260, -1, -260), Vector3(520, 3, 520))
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	_splash = CPUParticles3D.new()
	_splash.one_shot = true
	_splash.emitting = false
	_splash.amount = GraphicsPreset.vfx_amount(10)
	_splash.lifetime = 0.45
	_splash.explosiveness = 1.0
	_splash.direction = Vector3.UP
	_splash.spread = 55.0
	_splash.initial_velocity_min = 1.3
	_splash.initial_velocity_max = 2.6
	_splash.gravity = Vector3(0, -9.0, 0)
	var sph := SphereMesh.new()
	sph.radius = 0.05
	sph.height = 0.1
	sph.radial_segments = 6
	sph.rings = 3
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = foam
	sph.material = sm
	_splash.mesh = sph
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_splash)

func _process(delta: float) -> void:
	if _rotor != null:
		_rotor.rotation.z -= delta * 0.18
	if _v_pool == null:
		return
	var p: PlayerState = Sim.players.get(Sim.local_player_id)
	var in_water := false
	if p != null and not Sim.paused and not Sim.paused_for_levelup:
		var pos := p.prev_pos.lerp(p.pos, Sim.interp_fraction())
		in_water = _col.in_water(pos)
		if in_water and not _was_in_water:
			_splash.global_position = Vector3(pos.x, 0.08, pos.y)
			_splash.restart()
			_ring_pool.stamp(pos.x, pos.y, 0.0, 0.9, 0.55)
		_stamp_t -= delta
		if in_water and p.vel.length_squared() > 1.0 and _stamp_t <= 0.0:
			_stamp_t = 0.16
			var f := p.vel.normalized()
			_v_pool.stamp(pos.x + f.x * 0.25, pos.y + f.y * 0.25, atan2(-f.x, -f.y), 1.0, 0.7)
		elif in_water and _stamp_t <= 0.0:
			_stamp_t = 0.9 # standing still: a slow idle ring only
			_ring_pool.stamp(pos.x, pos.y, 0.0, 0.7, 0.9)
		_was_in_water = in_water
		# Enemies wading near the player: sparse rings from a rolling window of the horde.
		var en := Sim.enemies
		var cnt := en.count
		if cnt > 0:
			for k in mini(96, cnt):
				var j := (_scan + k) % cnt
				var ep := en.pos[j]
				if ep.distance_squared_to(pos) < 324.0 and _col.in_water(ep) and randf() < 0.1:
					_ring_pool.stamp(ep.x, ep.y, 0.0, 0.8, 0.6)
			_scan = (_scan + 96) % cnt
	# Wakes fade fast once the player is back on dry land.
	_v_pool.update(delta, 1.0 if in_water else 4.0)
	_ring_pool.update(delta, 1.0)

# --- big map (data-driven: only runs when def.boss_arena.z > 0) -----------------------------------------------

func _tint_poly(name: String) -> PackedVector2Array:
	for i in _def.tint_names.size():
		if _def.tint_names[i] == name:
			return _def.tints[i]
	return PackedVector2Array()

## District tints, road ribbons and the hilltop contour rings, drawn flat just above the lawn.
func _build_big_ground() -> void:
	for i in _def.tints.size():
		var mat := StandardMaterial3D.new()
		mat.albedo_color = _def.tint_colors[i]
		mat.roughness = 1.0
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var mi := MeshInstance3D.new()
		mi.mesh = MapKit.poly_mesh([_def.tints[i]], 0.006)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	var road_l: Array = []
	var road_w: Array = []
	var ring_l: Array = []
	var ring_w: Array = []
	for i in _def.roads.size():
		var l := MapKit.resample(_def.roads[i], 2.5)
		if _def.road_kinds[i] == "ring":
			ring_l.append(l)
			ring_w.append(_def.road_widths[i])
		else:
			road_l.append(l)
			road_w.append(_def.road_widths[i])
	var edge_w: Array = []
	for w in road_w:
		edge_w.append(w + 0.9)
	_flat(MapKit.strip_mesh(road_l, edge_w, 0.012), Color("#B78B60"))
	_flat(MapKit.strip_mesh(road_l, road_w, 0.02), Color("#E6CB96"))
	_flat(MapKit.strip_mesh(ring_l, ring_w, 0.016), Color("#7D9A62"))

func _flat(mesh: Mesh, col: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _poly_points(poly: PackedVector2Array, count: int) -> Array[Vector2]:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	var out: Array[Vector2] = []
	var tries := 0
	while out.size() < count and tries < count * 30:
		tries += 1
		var p := Vector2(_rng.randf_range(lo.x, hi.x), _rng.randf_range(lo.y, hi.y))
		if Geometry2D.is_point_in_polygon(p, poly):
			out.append(p)
	return out

## Stepping stones, reeds on the lake shore, flower beds in the meadow, undergrowth in the pines, crates at the fair.
func _build_big_decor() -> void:
	for i in _def.prop_kinds.size():
		var o := i * 4
		var sc := _def.prop_xf[o + 3]
		_add(_def.prop_kinds[i], Transform3D(_bs(_def.prop_xf[o + 2], Vector3(sc, sc, sc)), Vector3(_def.prop_xf[o], 0.0, _def.prop_xf[o + 1])), 1.0, false)
	for i in _def.water.size():   # reeds: lake and pond shores
		if _def.water_names[i] != "lake" and _def.water_names[i] != "pond":
			continue
		var poly := _def.water[i]
		for k in range(0, poly.size(), 3):
			var a := poly[k]
			var b := poly[(k + 1) % poly.size()]
			var t := (b - a).normalized()
			var nrm := Vector2(-t.y, t.x)
			if Geometry2D.is_point_in_polygon(a + nrm * 0.5, poly):
				nrm = -nrm
			var p := a + nrm * 0.8
			if _decor_ok(p, 0.4) and _rng.randf() < 0.5:
				var s := _rng.randf_range(0.8, 1.3)
				_add("reeds", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(p.x, 0, p.y)), 1.0, false)
	var meadow := _tint_poly("meadow")
	if meadow.size() > 2:
		for p in _poly_points(meadow, 70):
			if _decor_ok(p, 1.0):
				var s := _rng.randf_range(0.9, 1.4)
				_add("flower_bed_a" if _rng.randf() < 0.5 else "flower_bed_b", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(p.x, 0, p.y)), 1.0, false)
		for p in _poly_points(meadow, 60):
			for j in 5:
				var q := p + Vector2(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-1.5, 1.5))
				if _decor_ok(q, 0.2):
					var s := _rng.randf_range(0.8, 1.3)
					_add("flower_cream" if j % 2 == 0 else "flower_gold", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(q.x, 0, q.y)), 1.0, false)
	var pines := _tint_poly("pines")
	if pines.size() > 2:   # walk-through undergrowth: low bushes, not blockers
		for p in _poly_points(pines, 90):
			if _decor_ok(p, 0.6):
				var s := _rng.randf_range(0.7, 1.2)
				_add("bush", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(p.x, 0, p.y)), _rng.randf_range(0.7, 0.9), false)
	var fair := _tint_poly("fair")
	if fair.size() > 2:
		for p in _poly_points(fair, 40):
			if _decor_ok(p, 0.8) and (_wheel == Vector2.INF or p.distance_to(_wheel) > 6.0):
				_add("crate", Transform3D(_bs(_rng.randf() * TAU, Vector3.ONE * _rng.randf_range(0.8, 1.1)), Vector3(p.x, 0, p.y)), 1.0, false)
