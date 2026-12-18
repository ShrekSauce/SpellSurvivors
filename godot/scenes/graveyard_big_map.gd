class_name GraveyardBigMap
extends GraveyardMap
## Presentation for the hidden big graveyard `graveyard_big` ("Fogmoor Crossing", 4x area). Extends GraveyardMap so the heart
## (chapel, ring road + spokes, tomb blocks, crypts, fog pockets, lanterns) is drawn by the same code at world (0,0), and adds:
## new road ribbons and raised causeways through the Fogmoor bog, islands, bog mud + fog + wisps + reeds, Bell Tower Hill
## (tower, dead orchard, contour rings), the cliff Overlook, Gravedigger's Yard, the Rose Garden hedges and the sunken
## Ossuary Pit. Same rules as the other maps: reads the sim, never writes it; static decor is MultiMesh per (kind, 56 u
## chunk) via MapKit.flush_chunked so far chunks are frustum / range culled. Not referenced by the small graveyard.

const L := preload("res://content/graveyard_big_layout.gd")
const DECK_Y := 0.16            # island tops, causeway decks (above the fog sheet at 0.1)
const TINT_Y := 0.006
const BOG_EDGE_Y := 0.008
const RIM_ROWS_BIG := 6
const RIM_STEP_BIG := 3.0
const DECOR_KINDS := ["tuft", "cobble", "rubble", "reeds", "bog_stump", "bollard", "cairn", "wall", "rim_bramble", "rim_tree_l",
	"rim_tree_m", "rim_wall", "rim_pier", "fence", "lantern_pool", "wisp", "yard_fence", "rail", "cliff", "g_orchard_a", "g_orchard_b"]
## Kinds that cast shadows (landmarks + trees); everything else is flat decor.
const SHADOW_KINDS := ["bell_tower", "g_obelisk", "shed", "cart", "hedge", "g_orchard_a", "g_orchard_b", "rose_fountain", "cliff", "rib_arch"]

var _pit_c := Vector2.ZERO
var _pit_r := 15.0
var _bog_polys: Array = []                 # water polygons named "bog"
var _road_hash := {}                       # Vector2i cell -> Array of [pos, half_w] (new roads, for _on_road)
var _wisp_mat: ShaderMaterial
var _decor_flat_mat: StandardMaterial3D
var _cliff_lines: Array[PackedVector2Array] = []

func _ready() -> void:
	_col = Sim.map
	_def = _col.def
	_rng.seed = _def.decor_seed
	_pit_c = Vector2(_def.boss_arena.x, _def.boss_arena.y)
	_pit_r = _def.boss_arena.z
	for i in _def.water.size():
		if _def.water_names[i] == "bog":
			_bog_polys.append(_def.water[i])
	_solid_mat = OcclusionFade.prop_material(false)
	_decor_mat = _make_mat(true)
	_make_glow_mats()
	_wisp_mat = ShaderMaterial.new()
	_wisp_mat.shader = load("res://scenes/fog_pocket.gdshader")
	_wisp_mat.set_shader_parameter("wisp", true)
	_lawn = Geometry2D.offset_polygon(_def.boundary, 3.0, Geometry2D.JOIN_ROUND)[0]
	for i in GraveyardLayout.SPOKES.size():
		_spokes.append(GraveyardLayout.world(GraveyardLayout.spoke_line(i)))
	for c in L.CLIFFS:
		_cliff_lines.append(L.path(c[0], false, 12))
	_index_roads()
	_build_floor()
	_build_ground()
	_build_tints()
	_build_roads()
	_build_big_roads()
	_build_mud_and_fog()
	_build_islands()
	_build_pit()
	_build_chapel()
	_build_blockers()
	_build_arches()
	_build_yard_and_garden()
	_build_rim()
	_build_decor()
	_build_lights()
	_flush_instances()
	_build_debug()
	if OS.get_cmdline_user_args().has("--debug-map"):
		set_debug(true)

# --- road index (for _on_road) ---------------------------------------------------------------------------------------

func _index_roads() -> void:
	for i in _def.roads.size():
		if _def.road_kinds[i] == "ring":
			continue
		var hw: float = _def.road_widths[i] * 0.5
		for p in MapKit.resample(_def.roads[i], 1.5):
			var key := Vector2i(floori(p.x / 6.0), floori(p.y / 6.0))
			if not _road_hash.has(key):
				_road_hash[key] = []
			_road_hash[key].append([p, hw])

func _on_road(p: Vector2, pad: float) -> bool:
	if super._on_road(p, pad):
		return true
	var kx := floori(p.x / 6.0)
	var ky := floori(p.y / 6.0)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var key := Vector2i(kx + dx, ky + dy)
			if _road_hash.has(key):
				for e in _road_hash[key]:
					if p.distance_to(e[0]) < float(e[1]) + pad:
						return true
	return false

func _in_bog(p: Vector2) -> bool:
	for b in _bog_polys:
		if Geometry2D.is_point_in_polygon(p, b):
			return true
	return false

func _in_island(p: Vector2) -> bool:
	for e in L.ISLANDS:
		var c := L.to_world(Vector2(e[0], e[1]))
		var d := p - c
		if (d.x * d.x) / (float(e[2]) * float(e[2])) + (d.y * d.y) / (float(e[3]) * float(e[3])) < 1.0:
			return true
	return false

func _in_pit(p: Vector2, pad: float) -> bool:
	return p.distance_to(_pit_c) < _pit_r + 5.8 + pad

func _decor_ok(p: Vector2, r: float) -> bool:
	if _in_pit(p, r) or _in_island(p):
		return false
	return super._decor_ok(p, r)

# --- registry overrides ------------------------------------------------------------------------------------------------

func _mesh_for(kind: String) -> Mesh:
	match kind:
		"g_orchard_a": return GraveyardBigProps.orchard_tree(0)
		"g_orchard_b": return GraveyardBigProps.orchard_tree(1)
		"bell_tower": return GraveyardBigProps.bell_tower()
		"bell_tower_glow": return GraveyardBigProps.bell_glow()
		"g_obelisk": return GraveyardBigProps.obelisk()
		"g_obelisk_glow": return GraveyardBigProps.obelisk_glow()
		"cairn": return GraveyardBigProps.cairn()
		"bollard": return GraveyardBigProps.bollard()
		"reeds": return GraveyardBigProps.reeds()
		"bog_stump": return GraveyardBigProps.bog_stump()
		"cliff": return GraveyardBigProps.cliff_seg()
		"rail": return GraveyardBigProps.rail_seg()
		"yard_fence": return GraveyardBigProps.yard_fence()
		"shed": return GraveyardBigProps.shed()
		"shed_glow": return GraveyardBigProps.shed_glow()
		"cart": return GraveyardBigProps.cart()
		"coffin": return GraveyardBigProps.coffin_upright()
		"dirt_mound": return GraveyardBigProps.dirt_mound()
		"hedge": return GraveyardBigProps.rose_hedge()
		"rose_bush": return GraveyardBigProps.rose_bush()
		"rose_fountain": return GraveyardBigProps.rose_fountain()
		"bone_pile": return GraveyardBigProps.bone_pile()
		"rib_arch": return GraveyardBigProps.rib_arch()
		"wisp", "lantern_pool": return GraveyardProps.flat_quad()
	return super._mesh_for(kind)

## New kinds pick their own material / shadow flag; everything else is the parent's registration.
const NEW_KINDS := ["g_orchard_a", "g_orchard_b", "bell_tower", "bell_tower_glow", "g_obelisk", "g_obelisk_glow", "cairn", "bollard",
	"reeds", "bog_stump", "cliff", "rail", "yard_fence", "shed", "shed_glow", "cart", "coffin", "dirt_mound", "hedge", "rose_bush",
	"rose_fountain", "bone_pile", "rib_arch", "wisp", "lantern_pool"]

func _add(kind: String, xf: Transform3D, tint: float, shadow := true) -> void:
	if kind in NEW_KINDS:
		if not _inst.has(kind):
			var mat: Material = _solid_mat
			if kind.ends_with("_glow"):
				mat = _glow_mat
			elif kind in ["reeds", "bog_stump", "bollard", "cairn", "rose_bush", "dirt_mound", "bone_pile"]:
				mat = _decor_mat
			elif kind == "wisp":
				mat = _wisp_mat
			elif kind == "lantern_pool":
				mat = _pool_mat
			_inst[kind] = {"mesh": _mesh_for(kind), "mat": mat, "xf": [], "tint": PackedColorArray(), "shadow": kind in SHADOW_KINDS}
		var d: Dictionary = _inst[kind]
		d["xf"].append(xf)
		d["tint"].append(Color(tint, tint, tint, 1.0))
		return
	super._add(kind, xf, tint, shadow)

func _add_c(kind: String, xf: Transform3D, col: Color) -> void:
	_add(kind, xf, 1.0)
	var d: Dictionary = _inst[kind]
	d["tint"][d["tint"].size() - 1] = col

func _flush_instances() -> void:
	MapKit.flush_chunked(self, _inst, DECOR_KINDS, ["tuft", "reeds"])

# --- ground tints, roads, causeways ----------------------------------------------------------------------------------

func _build_tints() -> void:
	for i in _def.tints.size():
		var polys := Geometry2D.intersect_polygons(_def.tints[i], _lawn)
		if polys.is_empty():
			continue
		var m := StandardMaterial3D.new()
		m.albedo_color = _def.tint_colors[i]
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flat_instance(MapKit.poly_mesh(polys, TINT_Y), m)

func _ribbon(line: PackedVector2Array, ys: PackedFloat32Array, w: float, grow := 0.0) -> ArrayMesh:
	## Strip mesh with per-point height (mitred joins), upward normals.
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var n := line.size()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n:
		var prev := line[maxi(i - 1, 0)]
		var next := line[mini(i + 1, n - 1)]
		var t := (next - prev).normalized()
		var nr := Vector2(-t.y, t.x)
		left.append(line[i] + nr * (w * 0.5 + grow))
		right.append(line[i] - nr * (w * 0.5 + grow))
	for i in n - 1:
		var j := i + 1
		var qa := [Vector3(left[i].x, ys[i], left[i].y), Vector3(right[i].x, ys[i], right[i].y), Vector3(right[j].x, ys[j], right[j].y)]
		var qb := [Vector3(left[i].x, ys[i], left[i].y), Vector3(right[j].x, ys[j], right[j].y), Vector3(left[j].x, ys[j], left[j].y)]
		for tri in [qa, qb]:
			var t0: Vector3 = tri[0]
			var t1: Vector3 = tri[1]
			var t2: Vector3 = tri[2]
			if ((t1 - t0).cross(t2 - t0)).y > 0.0:
				var sw := t1
				t1 = t2
				t2 = sw
			for v in [t0, t1, t2]:
				verts.append(v)
				norms.append(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

## Heights along a causeway: DECK_Y where the line is over the bog, 0.02 on land, eased over ~9 u so the deck ramps.
func _deck_heights(line: PackedVector2Array) -> PackedFloat32Array:
	var raw := PackedFloat32Array()
	for p in line:
		var near := 0.0
		for dd in [Vector2.ZERO, Vector2(3.5, 0), Vector2(-3.5, 0), Vector2(0, 3.5), Vector2(0, -3.5)]:
			if _in_bog(p + dd):
				near = 1.0
		raw.append(near)
	var out := PackedFloat32Array()
	for i in line.size():
		var acc := 0.0
		var cnt := 0
		for k in range(-4, 5):
			var j := clampi(i + k, 0, line.size() - 1)
			acc += raw[j]
			cnt += 1
		var s := acc / cnt
		out.append(lerpf(ROAD_Y, DECK_Y, smoothstep(0.0, 1.0, s)))
	return out

func _build_big_roads() -> void:
	var edge := StandardMaterial3D.new()
	edge.albedo_color = Color("#4b4266")
	edge.roughness = 1.0
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.vertex_color_is_srgb = true
	stone.roughness = 0.95
	var road := ShaderMaterial.new()
	road.shader = load("res://scenes/graveyard_ground.gdshader")
	road.set_shader_parameter("mode", 1)
	road.set_shader_parameter("wide", true)
	var ring := StandardMaterial3D.new()
	ring.albedo_color = Color(0.1, 0.22, 0.2, 0.5)
	ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.roughness = 1.0
	for i in _def.roads.size():
		var kind: String = _def.road_kinds[i]
		var line: PackedVector2Array = _def.roads[i]
		var w: float = _def.road_widths[i]
		if kind == "ring":
			var flat := PackedFloat32Array()
			flat.resize(line.size())
			flat.fill(BOG_EDGE_Y)
			_flat_instance(_ribbon(line, flat, w), ring)
			continue
		line = MapKit.resample(line, 2.0)
		var ys := PackedFloat32Array()
		if kind == "causeway":
			ys = _deck_heights(line)
			var top := PackedFloat32Array()
			for y in ys:
				top.append(y + 0.025 if y > DECK_Y * 0.5 else y)
			_flat_instance(_ribbon(line, top, w + 0.1), road)
			var kys := ys.duplicate()
			for k in line.size():
				if _in_island(line[k]):
					kys[k] = 0.0   # no kerb where the causeway crosses an island (the deck is flush with the island top)
			add_child(_mi(GraveyardBigProps.causeway_kerb(line, kys, w * 0.5), stone))
			# bollards on the kerb caps every ~6 u where the deck is raised
			var acc := 0.0
			for k in line.size() - 1:
				acc += line[k].distance_to(line[k + 1])
				if acc >= 6.0 and ys[k] > DECK_Y * 0.8 and not _in_island(line[k]):
					acc = 0.0
					var d := (line[k + 1] - line[k]).normalized()
					var nr := Vector2(-d.y, d.x)
					for s in [-1.0, 1.0]:
						var q: Vector2 = line[k] + nr * s * (w * 0.5 + 0.2)
						_add("bollard", Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(q.x, ys[k] + 0.2, q.y)), 1.0)
		else:
			ys.resize(line.size())
			ys.fill(ROAD_Y)
			var eys := PackedFloat32Array()
			eys.resize(line.size())
			eys.fill(ROAD_EDGE_Y)
			_flat_instance(_ribbon(line, eys, w, 0.45), edge)
			_flat_instance(_ribbon(line, ys, w), road)

func _mi(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# --- bog: mud, fog sheet, wisps, reeds ------------------------------------------------------------------------------

func _build_mud_and_fog() -> void:
	# Heart: the old mud blobs and open graves.
	var mud_polys: Array = []
	for d in GraveyardLayout.MUDS:
		var poly := GraveyardLayout.world(GraveyardLayout.flatten(d, 14, true))
		for clipped in Geometry2D.intersect_polygons(poly, _lawn):
			mud_polys.append(clipped)
	var mud := StandardMaterial3D.new()
	mud.albedo_color = Color("#3f3234")
	mud.roughness = 0.7
	mud.metallic_specular = 0.5
	_flat_instance(_poly_mesh(mud_polys, MUD_Y), mud)
	for g in GraveyardLayout.GRAVES:
		var p := Vector2(g[0] - 60, g[1] - 60)
		_add("grave", Transform3D(Basis(Vector3.UP, -deg_to_rad(g[2])), Vector3(p.x, MUD_Y, p.y)), 1.0)
	# Bog: a lighter peaty shore skirt, then the dark mud bed.
	var bog_mud := ShaderMaterial.new()
	bog_mud.shader = load("res://scenes/graveyard_ground.gdshader")
	bog_mud.set_shader_parameter("mode", 2)
	var shore := StandardMaterial3D.new()
	shore.albedo_color = Color("#4d4440")
	shore.roughness = 1.0
	for b in _bog_polys:
		var skirt := Geometry2D.offset_polygon(b, 1.4, Geometry2D.JOIN_ROUND)
		_flat_instance(_poly_mesh(skirt, BOG_EDGE_Y), shore)
		_flat_instance(_poly_mesh([b], MUD_Y), bog_mud)
	# Fog sheet over every slow zone.
	var fog_polys: Array = []
	for w in _def.water:
		for clipped in Geometry2D.intersect_polygons(w, _lawn):
			fog_polys.append(clipped)
	var patch := ShaderMaterial.new()
	patch.shader = load("res://scenes/fog_pocket.gdshader")
	patch.set_shader_parameter("wisp", false)
	patch.set_shader_parameter("strength", 0.11)
	_flat_instance(_poly_mesh(fog_polys, FOG_Y), patch)
	# Wisps: 8 per heart pocket, ~1 per 120 u^2 on the bog (kept off the dry decks so the causeways stay readable).
	for poly in fog_polys:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in poly:
			lo = lo.min(p)
			hi = hi.max(p)
		var area := (hi.x - lo.x) * (hi.y - lo.y)
		var want := 8 if area < 900.0 else int(area / 150.0)
		var made := 0
		var tries := 0
		while made < want and tries < want * 30:
			tries += 1
			var p := Vector2(_rng.randf_range(lo.x, hi.x), _rng.randf_range(lo.y, hi.y))
			if not Geometry2D.is_point_in_polygon(p, poly) or (want > 8 and _col.in_water(p) == false):
				continue
			made += 1
			var s := _rng.randf_range(4.5, 7.5)
			_add_c("wisp", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, 1, s * _rng.randf_range(0.6, 0.8))),
				Vector3(p.x, WISP_Y + _rng.randf() * 0.12, p.y)), Color(1, 1, 1, _rng.randf_range(0.35, 0.7)))
	# Reeds, stumps and logs in the bog; thicker near the shore and the deck kerbs.
	var rb := Rect2()
	if not _bog_polys.is_empty():
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for b in _bog_polys:
			for p in b:
				lo = lo.min(p)
				hi = hi.max(p)
		rb = Rect2(lo, hi - lo)
		var made := 0
		var tries := 0
		while made < 330 and tries < 6000:
			tries += 1
			var p := Vector2(_rng.randf_range(rb.position.x, rb.end.x), _rng.randf_range(rb.position.y, rb.end.y))
			if not _in_bog(p) or not _col.in_water(p) or _on_road(p, 0.8) or not _col.spawn_ok(p, 0.4):
				continue
			made += 1
			for j in _rng.randi_range(2, 4):
				var q := p + Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
				var s := _rng.randf_range(0.8, 1.5)
				_add("reeds", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s * _rng.randf_range(0.8, 1.3), s)), Vector3(q.x, MUD_Y, q.y)), _rng.randf_range(0.85, 1.0), false)
		made = 0
		tries = 0
		while made < 26 and tries < 2000:
			tries += 1
			var p := Vector2(_rng.randf_range(rb.position.x, rb.end.x), _rng.randf_range(rb.position.y, rb.end.y))
			if not _in_bog(p) or not _col.in_water(p) or _on_road(p, 1.6) or not _col.spawn_ok(p, 1.2):
				continue
			made += 1
			var s := _rng.randf_range(0.85, 1.3)
			_add("bog_stump", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(p.x, MUD_Y, p.y)), _rng.randf_range(0.85, 1.0), false)
	# Open graves on the mud (decor).
	for g in L.GRAVES:
		var p := L.to_world(Vector2(g[0], g[1]))
		_add("grave", Transform3D(Basis(Vector3.UP, -deg_to_rad(float(g[2]))), Vector3(p.x, MUD_Y + 0.004, p.y)), 1.0)

# --- islands ----------------------------------------------------------------------------------------------------------

func _build_islands() -> void:
	var road := ShaderMaterial.new()
	road.shader = load("res://scenes/graveyard_ground.gdshader")
	road.set_shader_parameter("mode", 1)
	road.set_shader_parameter("wide", true)
	var edge := StandardMaterial3D.new()
	edge.albedo_color = Color("#4b4266")
	edge.roughness = 1.0
	for i in L.ISLANDS.size():
		var e: Array = L.ISLANDS[i]
		var c := L.to_world(Vector2(e[0], e[1]))
		var mi := MeshInstance3D.new()
		mi.name = "Island%d" % i
		mi.mesh = GraveyardBigProps.island(float(e[2]), float(e[3]), DECK_Y, i + 1)
		mi.material_override = _decor_mat
		mi.position = Vector3(c.x, 0, c.y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	# Cobble plazas at the pads that sit on an island (the parent draws them at ground level, under the island).
	for cl in _def.clearings:
		var cc := Vector2(cl.x, cl.y)
		if _in_island(cc):
			_flat_instance(_annulus(cc, 0.0, 3.9, DECK_Y + 0.012), edge)
			_flat_instance(_annulus(cc, 0.0, 3.4, DECK_Y + 0.02), road)

# --- Ossuary Pit --------------------------------------------------------------------------------------------------------

func _build_pit() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "OssuaryPit"
	mi.mesh = GraveyardBigProps.ossuary_pit(_pit_r)
	mi.material_override = _solid_mat
	mi.position = Vector3(_pit_c.x, 0, _pit_c.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

# --- blockers (extra kinds) -------------------------------------------------------------------------------------------

func _build_blockers() -> void:
	super()
	for i in _def.circle_blockers.size():
		var c := _def.circle_blockers[i]
		match _def.circle_kinds[i]:
			"orchard":
				var s := _rng.randf_range(0.95, 1.25)
				_add("g_orchard_a" if _rng.randf() < 0.5 else "g_orchard_b", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s * _rng.randf_range(0.9, 1.15), s)), Vector3(c.x, 0, c.y)), _rng.randf_range(0.9, 1.0))
			"bell_tower":
				var xf := Transform3D(Basis.IDENTITY, Vector3(c.x, 0, c.y))
				_add("bell_tower", xf, 1.0)
				_add("bell_tower_glow", xf, 1.0)
			"obelisk":
				var xf := Transform3D(Basis.IDENTITY, Vector3(c.x, 0.05, c.y))
				_add("g_obelisk", xf, 1.0)
				_add("g_obelisk_glow", xf, 1.0)
			"klamp":
				var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(c.x, DECK_Y + 0.2, c.y))
				_add("lantern", xf, 1.0)
				_add("lantern_glow", xf, 1.0)
			"fountain":
				_add("rose_fountain", Transform3D(Basis.IDENTITY, Vector3(c.x, 0, c.y)), 1.0)
	# Island crypts get their short door lanterns on the island top.
	for i in _def.box_centers.size():
		if _def.box_kinds[i] != "crypt" or _def.box_centers[i].length() < 60.0:
			continue
		var cc := _def.box_centers[i]
		_set_crypt_y(cc)
		for sx in [-3.2, 3.2]:
			var p: Vector2 = cc + Vector2(sx, 2.7).rotated(_def.box_angles[i])
			var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(p.x, DECK_Y, p.y))
			_add("lantern_short", xf, 1.0)
			_add("lantern_short_glow", xf, 1.0)
			_glow_pools.append(Vector3(p.x, p.y, 2.8))
	# Rose hedges follow the box chain (curved spirals), the yard fence is drawn from its runs in _build_yard_and_garden.
	for i in _def.box_centers.size():
		if _def.box_kinds[i] != "hedge":
			continue
		var c := _def.box_centers[i]
		var len := _def.box_halves[i].x * 2.0
		_add("hedge", Transform3D(Basis(Vector3.UP, -_def.box_angles[i]) * Basis.from_scale(Vector3(len, 1.0, 1.0)), Vector3(c.x, 0, c.y)), _rng.randf_range(0.9, 1.0))

## The parent put the island crypts at ground level (y 0); lift their instances onto the island top (0.16).
func _set_crypt_y(cc: Vector2) -> void:
	for kind in ["crypt", "crypt_glow"]:
		if not _inst.has(kind):
			continue
		var xfs: Array = _inst[kind]["xf"]
		for k in xfs.size():
			var xf: Transform3D = xfs[k]
			if Vector2(xf.origin.x, xf.origin.z).distance_to(cc) < 0.05:
				xf.origin.y = DECK_Y - 0.02
				xfs[k] = xf

# --- props baked into the map, yard fence, garden --------------------------------------------------------------------

func _build_yard_and_garden() -> void:
	for i in _def.prop_kinds.size():
		var kind: String = _def.prop_kinds[i]
		var x := _def.prop_xf[i * 4]
		var z := _def.prop_xf[i * 4 + 1]
		var yaw := _def.prop_xf[i * 4 + 2]
		var sc := _def.prop_xf[i * 4 + 3]
		var xf := Transform3D(Basis(Vector3.UP, -yaw) * Basis.from_scale(Vector3(sc, sc, sc)), Vector3(x, 0, z))
		match kind:
			"shed":
				_add("shed", xf, 1.0)
				_add("shed_glow", xf, 1.0)
				_glow_pools.append(Vector3(x + 1.4 * cos(yaw), z - 1.9 * cos(yaw), 3.4))
			"overlook_deck":
				var deck := MeshInstance3D.new()
				deck.mesh = GraveyardBigProps.overlook_deck(11.0, 9.0)
				deck.material_override = _decor_mat
				deck.position = Vector3(x, 0, z)
				deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(deck)
			"grave":
				_add("grave", xf, 1.0)
			_:
				_add(kind, xf, _rng.randf_range(0.9, 1.0))
	# Yard fence panels along the runs (2 u each), a stout post at every run end.
	for run in L.yard_runs():
		var a: Vector2 = run[0]
		var b: Vector2 = run[1]
		var len := a.distance_to(b)
		var d := (b - a) / len
		var n := maxi(1, roundi(len / 2.0))
		var yaw := atan2(-d.y, d.x)
		for k in n:
			var p := a + d * (len * (k + 0.5) / n)
			_add("yard_fence", Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(len / n / 2.0, 1, 1)), Vector3(p.x, 0, p.y)), _rng.randf_range(0.9, 1.0))
	# Rose Garden roses on the lane side of the hedges happen in the hedge mesh; extra bushes are baked props.

# --- rim: fence, cliffs + railings, trees -----------------------------------------------------------------------------

func _near_cliff(p: Vector2, r: float) -> bool:
	for line in _cliff_lines:
		for k in line.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, line[k], line[k + 1]).distance_to(p) < r:
				return true
	return false

func _build_rim() -> void:
	var poly := _def.boundary
	# Cliff slabs and railings.
	for line in _cliff_lines:
		var pts := MapKit.resample(line, 3.0)
		var cen := (_col.bounds.position + _col.bounds.end) * 0.5
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var d := (b - a).normalized()
			var mid := (a + b) * 0.5
			var nr := Vector2(-d.y, d.x)
			if nr.dot(cen - mid) > 0.0:
				nr = -nr   # outward
			var yaw := atan2(-d.y, d.x)
			var sc := a.distance_to(b) + 0.1
			var cp := mid + nr * 0.7
			_add("cliff", Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sc, 1.0, 1.0)), Vector3(cp.x, 0, cp.y)), _rng.randf_range(0.88, 1.0))
			# railing 2.3 u inside the line (just off the walkable edge), panels follow the line
			var rp := mid - nr * 2.4
			_add("rail", Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sc / 2.0, 1.0, 1.0)), Vector3(rp.x, 0, rp.y)), 1.0)
	# Iron fence on the boundary (not along the cliffs), broken wall sections here and there.
	var fi := 0
	var skip := 0
	for st in _stations(poly, FENCE_STEP):
		var p: Vector2 = st[0]
		var t: Vector2 = st[1]
		fi += 1
		if _near_cliff(p, 4.0) or _on_road(p, 0.0):
			continue
		var yaw := atan2(-t.y, t.x)
		if skip > 0:
			skip -= 1
			continue
		if fi % 13 == 6:
			_add("rim_wall", Transform3D(_bs(yaw, Vector3.ONE), Vector3(p.x + t.x, 0, p.y + t.y)), _rng.randf_range(0.85, 1.0), false)
			skip = 1
			continue
		if fi % 8 == 0:
			_add("rim_pier", Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0, p.y)), 1.0, false)
		_add("fence", Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x + t.x, 0, p.y + t.y)), 1.0, false)
	# Trees and thickets outside the fence.
	for st in _stations(poly, RIM_STEP_BIG):
		var p: Vector2 = st[0]
		var t: Vector2 = st[1]
		var nrm := _outward(p, t, poly)
		for k in RIM_ROWS_BIG:
			var d := 1.6 + k * 2.6 + _rng.randf_range(-0.5, 0.5)
			var q := p + nrm * d + t * _rng.randf_range(-1.2, 1.2)
			if _col.inside(q) or _on_road(q, 0.0) or _near_cliff(q, 2.5):
				continue
			var roll := _rng.randf()
			var shade := lerpf(1.0, 0.7, float(k) / RIM_ROWS_BIG)
			if k <= 1 and roll < 0.55:
				var s := _rng.randf_range(0.55, 0.95)
				_add("rim_bramble", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(q.x, 0, q.y)), shade, false)
			elif roll < 0.4 or k >= 3 and roll < 0.7:
				var s := _rng.randf_range(0.95, 1.5)
				_add("rim_tree_l", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s * _rng.randf_range(0.9, 1.2), s)), Vector3(q.x, 0, q.y)), shade, false)
			else:
				var s := _rng.randf_range(0.9, 1.5)
				_add("rim_tree_m", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(q.x, 0, q.y)), shade, false)

# --- decor scatter -------------------------------------------------------------------------------------------------------

func _build_decor() -> void:
	var area_k := (_col.bounds.size.x * _col.bounds.size.y) / 9500.0   # today's graveyard ~9.5k u^2 got 360 tuft clusters
	for k in int(300 * area_k):
		var c := _scatter_point()
		for j in _rng.randi_range(2, 6):
			var p := c + Vector2(_rng.randf_range(-1.6, 1.6), _rng.randf_range(-1.6, 1.6))
			if _decor_ok(p, 0.2) and not _col.in_water(p):
				var s := _rng.randf_range(0.8, 1.5)
				_add("tuft", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(p.x, 0, p.y)), _rng.randf_range(0.8, 1.0), false)
	var made := 0
	var tries := 0
	while made < int(34 * area_k * 0.6) and tries < 4000:
		tries += 1
		var p := _scatter_point()
		if _decor_ok(p, 1.0) and not _col.in_water(p):
			made += 1
			var s := _rng.randf_range(0.8, 1.4)
			_add("rubble", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, s, s)), Vector3(p.x, 0, p.y)), _rng.randf_range(0.85, 1.0), false)
	made = 0
	tries = 0
	while made < int(9 * area_k * 0.6) and tries < 4000:
		tries += 1
		var p := _scatter_point()
		if _decor_ok(p, 2.6) and not _col.in_water(p) and p.distance_to(_def.spawn) > 14.0:
			made += 1
			_add("wall", Transform3D(_bs(_rng.randf() * TAU, Vector3.ONE), Vector3(p.x, 0, p.y)), _rng.randf_range(0.85, 1.0), true)
	# Flush cobbles straying off the road edges (heart spokes + the new roads).
	var all_roads: Array[PackedVector2Array] = _spokes.duplicate()
	for i in _def.roads.size():
		if _def.road_kinds[i] == "road":
			all_roads.append(_def.roads[i])
	for k in int(260 * (1.0 + area_k * 0.5)):
		var line := all_roads[_rng.randi() % all_roads.size()]
		var p := line[_rng.randi() % line.size()] + Vector2(_rng.randf_range(-3.2, 3.2), _rng.randf_range(-3.2, 3.2))
		if _col.spawn_ok(p, 0.3) and not _col.in_water(p) and _on_road(p, 1.1) and not _on_road(p, -0.1) and not _in_island(p):
			var s := _rng.randf_range(0.5, 1.0)
			_add("cobble", Transform3D(_bs(_rng.randf() * TAU, Vector3(s, 1, s * _rng.randf_range(0.7, 1.0))), Vector3(p.x, 0, p.y)), _rng.randf_range(0.85, 1.0), false)

# --- lights ---------------------------------------------------------------------------------------------------------------

func _build_lights() -> void:
	# A handful of warm omni lights (no shadows): hub forecourt, crypt doors, the shed and the tower door.
	var spots: Array[Vector3] = [Vector3(2.0, 1.6, 0.6)]
	for i in _def.box_centers.size():
		if _def.box_kinds[i] == "crypt":
			var c := _def.box_centers[i]
			var door := c + Vector2(0, 3.2).rotated(_def.box_angles[i])
			spots.append(Vector3(door.x, 1.6 + (DECK_Y if c.length() > 60.0 else 0.0), door.y))
	for i in _def.prop_kinds.size():
		if _def.prop_kinds[i] == "shed":
			spots.append(Vector3(_def.prop_xf[i * 4] + 1.2, 2.0, _def.prop_xf[i * 4 + 1] + 2.4))
	var bell := L.to_world(Vector2(L.BELL[0], L.BELL[1]))
	spots.append(Vector3(bell.x, 1.8, bell.y + 4.0))
	for s in spots:
		var l := OmniLight3D.new()
		l.position = s
		l.light_color = Color(1.0, 0.78, 0.46)
		l.light_energy = 1.1
		l.omni_range = 8.0
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 70.0
		l.distance_fade_length = 20.0
		add_child(l)
	# Soft ground glow under every lantern, as chunked decor.
	for g in _glow_pools:
		_add("lantern_pool", Transform3D(Basis.from_scale(Vector3(g.z, 1, g.z)), Vector3(g.x, 0.045, g.y)), 1.0)
