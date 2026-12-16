class_name GraveyardMap
extends Node3D
## Presentation for map 2, the Graveyard (layout G1 "Chapel hub"): teal ground, cobble ring road + spokes, the ruined
## chapel, tombstone blocks, crypts, dead trees, fog pockets and open-grave mud (the slow zones live in Sim.map.def.water),
## a fence-and-tree rim, lanterns and the F3 debug overlay. Reads the sim, never writes it. Same pipeline as ParkMap:
## everything static is MultiMesh per prop type, seeded by def.decor_seed.

const FOREST_FLOOR := Color("#1f3436")
const GROUND_Y := 0.0
const MUD_Y := 0.014
const ROAD_EDGE_Y := 0.012
const ROAD_Y := 0.02
const FOG_Y := 0.1
const WISP_Y := 0.32
const RIM_ROWS := 8
const RIM_STEP := 2.6
const FENCE_STEP := 2.0
const ROAD_RING_R := GraveyardLayout.RING_R

var _def: MapDef
var _col: MapCollision
var _rng := RandomNumberGenerator.new()
var _solid_mat: Material   # OcclusionFade shader material (props dither away between the camera and the local wizard)
var _decor_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _pool_mat: StandardMaterial3D
var _spokes: Array[PackedVector2Array] = []          # world-space polylines
var _inst := {}                                       # name -> {mesh, mat, xf, tint, shadow}
var _debug: Node3D
var _lawn := PackedVector2Array()
var _glow_pools: Array[Vector3] = []                  # x, z, radius

func _ready() -> void:
	_col = Sim.map
	_def = _col.def
	_rng.seed = _def.decor_seed
	_solid_mat = OcclusionFade.prop_material(false)
	_decor_mat = _make_mat(true)
	_make_glow_mats()
	_lawn = Geometry2D.offset_polygon(_def.boundary, 3.0, Geometry2D.JOIN_ROUND)[0]
	for i in GraveyardLayout.SPOKES.size():
		_spokes.append(GraveyardLayout.world(GraveyardLayout.spoke_line(i)))
	_build_floor()
	_build_ground()
	_build_roads()
	_build_mud_and_fog()
	_build_chapel()
	_build_blockers()
	_build_arches()
	_build_rim()
	_build_decor()
	_build_lights()
	_flush_instances()
	_build_debug()
	if OS.get_cmdline_user_args().has("--debug-map"):
		set_debug(true)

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

func _make_glow_mats() -> void:
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.vertex_color_use_as_albedo = true
	_glow_mat.vertex_color_is_srgb = true
	_glow_mat.emission_enabled = true
	_glow_mat.emission = GraveyardProps.GLOW
	_glow_mat.emission_energy_multiplier = 2.4
	_glow_mat.roughness = 1.0
	# Additive soft pool of warm light on the ground under each lantern (fake glow, no light node).
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	_pool_mat = StandardMaterial3D.new()
	_pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pool_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pool_mat.albedo_texture = tex
	_pool_mat.albedo_color = Color(1.0, 0.72, 0.36, 0.34)
	_pool_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_pool_mat.disable_receive_shadows = true

# --- ground ------------------------------------------------------------------------------------

func _build_floor() -> void:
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

func _build_ground() -> void:
	var sm := ShaderMaterial.new()
	sm.shader = load("res://scenes/graveyard_ground.gdshader")
	sm.set_shader_parameter("mode", 0)
	_flat_instance(_poly_mesh([_lawn], GROUND_Y), sm)

func _flat_instance(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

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

# --- roads -------------------------------------------------------------------------------------

func _annulus(c: Vector2, r0: float, r1: float, y: float) -> ArrayMesh:
	var n := 96
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var i0 := c + Vector2.from_angle(a0) * r0
		var i1 := c + Vector2.from_angle(a1) * r0
		var o0 := c + Vector2.from_angle(a0) * r1
		var o1 := c + Vector2.from_angle(a1) * r1
		for q in [i0, o0, o1, i0, o1, i1]:
			verts.append(Vector3(q.x, y, q.y))
			norms.append(Vector3.UP)
	# winding: make sure the first triangle faces up
	if -((verts[1] - verts[0]).cross(verts[2] - verts[0])).y < 0.0:
		for t in verts.size() / 3:
			var s := verts[t * 3 + 1]
			verts[t * 3 + 1] = verts[t * 3 + 2]
			verts[t * 3 + 2] = s
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _road_polys(half_w: float) -> Array:
	var out := []
	for line in _spokes:
		for p in Geometry2D.offset_polyline(line, half_w, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT):
			if not Geometry2D.is_polygon_clockwise(p):
				out.append(p)
	return out

func _build_roads() -> void:
	var c := GraveyardLayout.CENTER - Vector2(60, 60)
	var edge := StandardMaterial3D.new()
	edge.albedo_color = Color("#4b4266")
	edge.roughness = 1.0
	var road := ShaderMaterial.new()
	road.shader = load("res://scenes/graveyard_ground.gdshader")
	road.set_shader_parameter("mode", 1)
	var w := GraveyardLayout.RING_W * 0.5
	_flat_instance(_annulus(c, ROAD_RING_R - w - 0.45, ROAD_RING_R + w + 0.45, ROAD_EDGE_Y), edge)
	_flat_instance(_poly_mesh(_road_polys(GraveyardLayout.SPOKE_W * 0.5 + 0.4), ROAD_EDGE_Y), edge)
	_flat_instance(_annulus(c, ROAD_RING_R - w, ROAD_RING_R + w, ROAD_Y), road)
	# Small cobble plaza where each spoke reaches its clearing.
	for cl in _def.clearings:
		var cc := Vector2(cl.x, cl.y)
		_flat_instance(_annulus(cc, 0.0, 3.9, ROAD_EDGE_Y), edge)
		_flat_instance(_annulus(cc, 0.0, 3.4, ROAD_Y), road)
	_flat_instance(_poly_mesh(_road_polys(GraveyardLayout.SPOKE_W * 0.5), ROAD_Y), road)

## True within `pad` of the ring road or a spoke.
func _on_road(p: Vector2, pad: float) -> bool:
	var c := GraveyardLayout.CENTER - Vector2(60, 60)
	if absf(p.distance_to(c) - ROAD_RING_R) < GraveyardLayout.RING_W * 0.5 + pad:
		return true
	for line in _spokes:
		for k in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[k], line[k + 1])
			if q.distance_to(p) < GraveyardLayout.SPOKE_W * 0.5 + pad:
				return true
	return false

# --- mud + fog + open graves -------------------------------------------------------------------

func _build_mud_and_fog() -> void:
	var mud_polys: Array = []
	for d in GraveyardLayout.MUDS:
		var poly := GraveyardLayout.world(GraveyardLayout.flatten(d, 14, true))
		for clipped in Geometry2D.intersect_polygons(poly, _lawn):
			mud_polys.append(clipped)
	var mud := StandardMaterial3D.new()
	mud.albedo_color = Color("#3f3234")   # warm dark mud, not violet: purple enemies must stay readable in the slow zones
	mud.roughness = 0.7
	mud.metallic_specular = 0.5
	_flat_instance(_poly_mesh(mud_polys, MUD_Y), mud)
	# Open graves.
	for g in GraveyardLayout.GRAVES:
		var p := Vector2(g[0] - 60, g[1] - 60)
		_add("grave", Transform3D(Basis(Vector3.UP, -deg_to_rad(g[2])), Vector3(p.x, MUD_Y, p.y)), 1.0)
	# Fog patches (the slow zones) and drifting wisps.
	var fog_polys: Array = []
	for w in _def.water:
		for clipped in Geometry2D.intersect_polygons(w, _lawn):
			fog_polys.append(clipped)
	var patch := ShaderMaterial.new()
	patch.shader = load("res://scenes/fog_pocket.gdshader")
	patch.set_shader_parameter("wisp", false)
	_flat_instance(_poly_mesh(fog_polys, FOG_Y), patch)
	var wisp_xf: Array[Transform3D] = []
	var wisp_a: Array[float] = []
	for poly in fog_polys:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in poly:
			lo = lo.min(p)
			hi = hi.max(p)
		var made := 0
		var tries := 0
		while made < 8 and tries < 200:
			tries += 1
			var p := Vector2(_rng.randf_range(lo.x, hi.x), _rng.randf_range(lo.y, hi.y))
			if not Geometry2D.is_point_in_polygon(p, poly):
				continue
			made += 1
			var s := _rng.randf_range(4.5, 7.5)
			wisp_xf.append(Transform3D(_bs(_rng.randf() * TAU, Vector3(s, 1, s * _rng.randf_range(0.6, 0.8))),
				Vector3(p.x, WISP_Y + _rng.randf() * 0.12, p.y)))
			wisp_a.append(_rng.randf_range(0.35, 0.7))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = GraveyardProps.flat_quad()
	mm.instance_count = wisp_xf.size()
	for i in wisp_xf.size():
		mm.set_instance_transform(i, wisp_xf[i])
		mm.set_instance_color(i, Color(1, 1, 1, wisp_a[i]))
	var wm := ShaderMaterial.new()
	wm.shader = load("res://scenes/fog_pocket.gdshader")
	wm.set_shader_parameter("wisp", true)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "FogWisps"
	mmi.multimesh = mm
	mmi.material_override = wm
	mmi.custom_aabb = AABB(Vector3(-80, -1, -80), Vector3(160, 3, 160))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

# --- chapel ------------------------------------------------------------------------------------

func _build_chapel() -> void:
	var walls: Array = []
	for w in GraveyardLayout.CHAPEL_WALLS:
		walls.append([w[0] - 60, w[1] - 60, w[2] - 60, w[3] - 60])
	var r: Array = GraveyardLayout.CHAPEL_RECT
	var tw: Array = GraveyardLayout.CHAPEL_TOWER
	var mi := MeshInstance3D.new()
	mi.name = "Chapel"
	mi.mesh = GraveyardProps.chapel(walls, GraveyardLayout.CHAPEL_WALL_T, Vector3(tw[0] - 60, tw[1] - 60, tw[2]),
		Rect2(r[0] - 60, r[1] - 60, r[2], r[3]))
	mi.material_override = _solid_mat
	add_child(mi)

# --- blockers ----------------------------------------------------------------------------------

func _build_blockers() -> void:
	for i in _def.circle_blockers.size():
		var c := _def.circle_blockers[i]
		match _def.circle_kinds[i]:
			"stone_s", "stone_m", "stone_l":
				var kind: String = _def.circle_kinds[i]
				var s := _rng.randf_range(0.92, 1.08)
				_add(kind, Transform3D(_bs(_rng.randf_range(-0.2, 0.2), Vector3(s, s, s)), Vector3(c.x, 0, c.y)), _rng.randf_range(0.85, 1.0))
			"tree_l":
				var s := _rng.randf_range(0.95, 1.2)
				_add("tree_l", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(c.x, 0, c.y)), _rng.randf_range(0.9, 1.0))
			"tree_m":
				var s := _rng.randf_range(0.9, 1.3)
				_add("tree_m", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(c.x, 0, c.y)), _rng.randf_range(0.9, 1.0))
			"lamp":
				var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(c.x, 0, c.y))
				_add("lantern", xf, 1.0)
				_add("lantern_glow", xf, 1.0)
				_glow_pools.append(Vector3(c.x, c.y, 4.2))
	for i in _def.box_centers.size():
		if _def.box_kinds[i] != "crypt":
			continue
		var c := _def.box_centers[i]
		var xf := Transform3D(Basis(Vector3.UP, -_def.box_angles[i]), Vector3(c.x, 0, c.y))
		_add("crypt", xf, 1.0)
		_add("crypt_glow", xf, 1.0)
	# Short lanterns beside the crypt doors.
	var ll := GraveyardLayout.crypt_lanterns()
	for i in ll.size():
		var p := ll[i] - Vector2(60, 60)
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(p.x, 0, p.y))
		_add("lantern_short", xf, 1.0)
		_add("lantern_short_glow", xf, 1.0)
		_glow_pools.append(Vector3(p.x, p.y, 2.8))

func _build_arches() -> void:
	for a in GraveyardLayout.arches():
		var p: Vector2 = (a[0] as Vector2) - Vector2(60, 60)
		var d: Vector2 = a[1]
		_add("arch", Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(p.x, 0, p.y)), 1.0)

# --- rim: gate, iron fence, broken walls, dead trees and brambles -------------------------------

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

func _outward(p: Vector2, t: Vector2, poly: PackedVector2Array) -> Vector2:
	var nrm := Vector2(-t.y, t.x)
	if Geometry2D.is_point_in_polygon(p + nrm * 0.6, poly):
		nrm = -nrm
	return nrm

func _build_rim() -> void:
	var poly := _def.boundary
	# Gate: at the boundary point north of the north clearing.
	var gate_p := Vector2.ZERO
	var best := INF
	for v in poly:
		var d := absf(v.x) + (0.0 if v.y < 0.0 else 1000.0)
		if d < best:
			best = d
			gate_p = v
	var gate_t := Vector2.RIGHT
	for st in _stations(poly, 0.5):
		if (st[0] as Vector2).distance_to(gate_p) < 0.3:
			gate_t = st[1]
			break
	var gate_out := _outward(gate_p, gate_t, poly)
	var gyaw := atan2(-gate_t.y, gate_t.x)
	if Vector2(sin(gyaw), cos(gyaw)).dot(gate_out) > 0.0:
		gyaw += PI
	var gate_xf := Transform3D(Basis(Vector3.UP, gyaw), Vector3(gate_p.x, 0, gate_p.y))
	_add("gate", gate_xf, 1.0)
	_add("gate_glow", gate_xf, 1.0)
	_glow_pools.append(Vector3(gate_p.x - 2.6 * cos(gyaw), gate_p.y + 2.6 * sin(gyaw), 3.5))
	_glow_pools.append(Vector3(gate_p.x + 2.6 * cos(gyaw), gate_p.y - 2.6 * sin(gyaw), 3.5))
	# Fence run on the boundary line.
	var fi := 0
	var skip := 0
	for st in _stations(poly, FENCE_STEP):
		var p: Vector2 = st[0]
		var t: Vector2 = st[1]
		fi += 1
		if p.distance_to(gate_p) < 4.2:
			continue
		var yaw := atan2(-t.y, t.x)
		if skip > 0:
			skip -= 1
			continue
		if fi % 13 == 6:
			# broken wall section replaces two panels
			_add("rim_wall", Transform3D(_bs(yaw, Vector3.ONE), Vector3(p.x + t.x, 0, p.y + t.y)), _rng.randf_range(0.85, 1.0), false)
			skip = 1
			continue
		if fi % 8 == 0:
			_add("rim_pier", Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0, p.y)), 1.0, false)
		_add("fence", Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x + t.x, 0, p.y + t.y)), 1.0, false)
	# Trees and thickets outside the fence.
	for st in _stations(poly, RIM_STEP):
		var p: Vector2 = st[0]
		var t: Vector2 = st[1]
		var nrm := _outward(p, t, poly)
		for k in RIM_ROWS:
			var d := 1.6 + k * 2.4 + _rng.randf_range(-0.5, 0.5)
			var q := p + nrm * d + t * _rng.randf_range(-1.0, 1.0)
			if _col.inside(q) or _on_road(q, 0.0):
				continue
			var roll := _rng.randf()
			var shade := lerpf(1.0, 0.7, float(k) / RIM_ROWS)
			if k <= 1 and roll < 0.55:
				var s := _rng.randf_range(0.55, 0.95)
				_add("rim_bramble", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(q.x, 0, q.y)), shade, false)
			elif roll < 0.4 or k >= 3 and roll < 0.7:
				var s := _rng.randf_range(0.95, 1.5)
				_add("rim_tree_l", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s * _rng.randf_range(0.9, 1.2), s)), Vector3(q.x, 0, q.y)), shade, false)
			else:
				var s := _rng.randf_range(0.9, 1.5)
				_add("rim_tree_m", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(q.x, 0, q.y)), shade, false)

# --- decor scatter -----------------------------------------------------------------------------

func _decor_ok(p: Vector2, r: float) -> bool:
	if not _col.spawn_ok(p, r + 0.3):
		return false
	if _on_road(p, r + 0.1):
		return false
	for c in _def.clearings:
		if p.distance_to(Vector2(c.x, c.y)) < c.z + 1.0:
			return false
	return true

func _scatter_point() -> Vector2:
	var b := _col.bounds
	return Vector2(_rng.randf_range(b.position.x, b.end.x), _rng.randf_range(b.position.y, b.end.y))

func _build_decor() -> void:
	for k in 360:
		var c := _scatter_point()
		for j in _rng.randi_range(2, 6):
			var p := c + Vector2(_rng.randf_range(-1.6, 1.6), _rng.randf_range(-1.6, 1.6))
			if _decor_ok(p, 0.2) and not _col.in_water(p):
				var s := _rng.randf_range(0.8, 1.5)
				_add("tuft", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(p.x, 0, p.y)), _rng.randf_range(0.8, 1.0), false)
	# Mossy rubble heaps between the tombstone blocks.
	var made := 0
	var tries := 0
	while made < 34 and tries < 800:
		tries += 1
		var p := _scatter_point()
		if _decor_ok(p, 1.0):
			made += 1
			var s := _rng.randf_range(0.8, 1.4)
			_add("rubble", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(p.x, 0, p.y)), _rng.randf_range(0.85, 1.0), false)
	# Loose broken wall sections (decor only; they sit clear of lanes).
	made = 0
	tries = 0
	while made < 9 and tries < 800:
		tries += 1
		var p := _scatter_point()
		if _decor_ok(p, 2.6) and not _col.in_water(p) and p.distance_to(_def.spawn) > 14.0:
			made += 1
			_add("wall", Transform3D(_bs(_rng.randf() * TAU, Vector3.ONE), Vector3(p.x, 0, p.y)), _rng.randf_range(0.85, 1.0), true)
	# Flush cobbles straying off the road edge.
	for k in 260:
		var line := _spokes[_rng.randi() % _spokes.size()]
		var p := line[_rng.randi() % line.size()] + Vector2(_rng.randf_range(-2.4, 2.4), _rng.randf_range(-2.4, 2.4))
		if _col.spawn_ok(p, 0.3) and _on_road(p, 1.1) and not _on_road(p, -0.1):
			var s := _rng.randf_range(0.5, 1.0)
			_add("cobble", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, 1, s * _rng.randf_range(0.7, 1.0))), Vector3(p.x, 0, p.y)), _rng.randf_range(0.85, 1.0), false)

# --- lights ------------------------------------------------------------------------------------

func _build_lights() -> void:
	# A handful of warm omni lights (no shadows): the chapel forecourt and the four crypt doors.
	var spots: Array[Vector3] = [Vector3(2.0, 1.6, 0.6)]
	for i in _def.box_centers.size():
		if _def.box_kinds[i] == "crypt":
			var c := _def.box_centers[i]
			var door := c + Vector2(0, 3.2).rotated(_def.box_angles[i])
			spots.append(Vector3(door.x, 1.6, door.y))
	for s in spots:
		var l := OmniLight3D.new()
		l.position = s
		l.light_color = Color(1.0, 0.78, 0.46)
		l.light_energy = 1.1
		l.omni_range = 8.0
		l.shadow_enabled = false
		add_child(l)
	# Soft ground glow under every lantern.
	if _glow_pools.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = GraveyardProps.flat_quad()
	mm.instance_count = _glow_pools.size()
	for i in _glow_pools.size():
		var g := _glow_pools[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(g.z, 1, g.z)), Vector3(g.x, 0.045, g.y)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "LanternPools"
	mmi.multimesh = mm
	mmi.material_override = _pool_mat
	mmi.custom_aabb = AABB(Vector3(-80, -1, -80), Vector3(160, 3, 160))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

# --- instance registry -------------------------------------------------------------------------

func _mesh_for(kind: String) -> Mesh:
	match kind:
		"stone_s": return GraveyardProps.stone_s()
		"stone_m": return GraveyardProps.stone_m()
		"stone_l": return GraveyardProps.stone_l()
		"tree_l", "rim_tree_l": return GraveyardProps.tree_l()
		"tree_m", "rim_tree_m": return GraveyardProps.tree_m()
		"rim_bramble": return GraveyardProps.bramble()
		"lantern": return GraveyardProps.lantern()
		"lantern_glow": return GraveyardProps.lantern_glow()
		"lantern_short": return GraveyardProps.lantern_short()
		"lantern_short_glow": return GraveyardProps.lantern_short_glow()
		"crypt": return GraveyardProps.crypt()
		"crypt_glow": return GraveyardProps.crypt_glow()
		"arch": return GraveyardProps.arch()
		"wall", "rim_wall": return GraveyardProps.broken_wall()
		"fence": return GraveyardProps.fence()
		"rim_pier": return GraveyardProps.pier()
		"gate": return GraveyardProps.gate()
		"gate_glow": return GraveyardProps.gate_glow()
		"grave": return GraveyardProps.grave()
		"tuft": return GraveyardProps.tuft()
		"cobble": return GraveyardProps.cobble()
		"rubble": return GraveyardProps.rubble()
	return null

func _add(kind: String, xf: Transform3D, tint: float, shadow := true) -> void:
	if not _inst.has(kind):
		var decor := kind in ["tuft", "cobble", "rubble"]
		var mat: Material = _decor_mat if decor else _solid_mat
		if kind.ends_with("_glow"):
			mat = _glow_mat
		_inst[kind] = {"mesh": _mesh_for(kind), "mat": mat, "xf": [], "tint": PackedColorArray(),
			"shadow": shadow and not decor and not kind.ends_with("_glow") and not kind.begins_with("rim_") and kind != "fence"}
	var d: Dictionary = _inst[kind]
	d["xf"].append(xf)
	d["tint"].append(Color(tint, tint, tint, 1.0))

func _flush_instances() -> void:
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
		mmi.custom_aabb = AABB(Vector3(-100, -2, -100), Vector3(200, 14, 200))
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
		for k in 12:
			_line(im, Vector2(c.x, c.y) + Vector2.from_angle(TAU * k / 12) * c.z, Vector2(c.x, c.y) + Vector2.from_angle(TAU * (k + 1) / 12) * c.z, coral)
	for i in _def.box_centers.size():
		_rect(im, _def.box_centers[i], _def.box_halves[i], _def.box_angles[i], coral)
	var cyan := Color("#5CE1E6")
	var wp := _col.walk_poly
	for i in wp.size():
		_line(im, wp[i], wp[(i + 1) % wp.size()], cyan)
	var lav := Color("#B9B0D8")
	for w in _def.water:
		for i in w.size():
			_line(im, w[i], w[(i + 1) % w.size()], lav)
	var green := Color("#7CFF9A")
	for s in _def.chest_spots:
		_cross(im, s, 0.8, green)
	for s in _def.shrine_spots:
		_cross(im, s, 1.2, Color("#5CE1E6"))
	for s in _def.curse_spots:
		_cross(im, s, 1.2, Color("#FF5CD0"))
	_cross(im, _def.spawn, 1.2, yellow)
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

func _cross(im: ImmediateMesh, p: Vector2, r: float, col: Color) -> void:
	_line(im, p + Vector2(-r, 0), p + Vector2(r, 0), col)
	_line(im, p + Vector2(0, -r), p + Vector2(0, r), col)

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
