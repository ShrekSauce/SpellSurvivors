extends SceneTree
## Bakes content/maps/park_big.tres (hidden big map, dev flag --map=park_big) from the approved layout art/concepts/environment/layout_A4.html.
## Run: godot --headless --path godot --script res://tools/build_park_map.gd
## The SVG is a 120x120 viewBox where 1 unit = 1 game unit. World = (x - 60, y - 60).
## Shapes below are copied verbatim from the SVG (paths, rects, circles, quads).

const OUT := "res://content/maps/park_big.tres"
## Big map (2026-12-17): option 2 "Valley Run" of art/concepts/environment/big_park_layouts.html (4x area). Today's park
## stays at world (0,0) as the south-west home corner; everything new is sketch units minus BIG_ORG (tools/data/big_park.json).
const BIG_JSON := "res://tools/data/big_park.json"
const BIG_ORG := Vector2(84, 166)
const ROAD_VIS := 1.5       # road ribbon = sketch stroke width x this
const PIER_W := 8.0         # the sketch's 4.6 u pier is a choke with water either side: widened
const HEDGE_HALF := 1.3

const BOUNDARY := "M14,30 C10,14 34,6 52,9 C70,4 92,8 104,20 C116,32 114,52 110,64 C118,80 108,102 90,108 C72,116 48,114 32,106 C14,100 6,82 10,66 C4,52 16,42 14,30Z"
const RIVER := "M20,16 C40,22 54,14 72,20 C92,26 100,42 94,60 C90,76 100,88 84,98 C68,106 50,96 36,100 C26,103 18,98 12,104"
const STREAM := "M93,62 C84,64 76,58 68,62 C62,65 58,62 54,60"
const POND := "M34,52 C34,42 46,40 52,46 C58,44 64,50 60,58 C64,66 56,74 46,72 C36,74 30,66 33,60 C30,57 32,54 34,52Z"
const RIVER_W := 6.0
const STREAM_W := 3.6

# Bridges: [x, y, w, h, rot_deg, pivot_x, pivot_y] (SVG rect + rotate(deg px py)).
const BRIDGES := [
	[44, 14, 8, 9, 10, 48, 18],
	[92, 44, 9, 8, 0, 96, 48],
	[52, 95, 8, 9, 0, 56, 99],
	[73, 57, 5, 7, -12, 75, 60],
]
# Tree clumps: the SVG <use #t> centres (circle r 2.6, solid footprint slightly smaller).
# Three of the pairs sat 5.1 apart (0.86 slit between the canopies: looks passable, is not). Spread to 6.4 apart = a clear walkway.
const CLUMPS := [[25.33, 36.67], [30, 32], [75.33, 77.33], [80, 82], [104, 80], [100, 86], [79.33, 38.67], [84, 34], [20, 82], [66, 44]]
const CLUMP_R := 2.4
# Rock outcrops: the SVG quads.
const OUTCROPS := [
	[[104, 28], [110, 34], [106, 42], [100, 36]],
	[[40, 80], [46, 76], [50, 84], [42, 88]],
]
const BOULDERS := [[70, 110, 2.0], [64, 30, 1.8]]
# Event clearings (the SVG dashed circles, including the translate on the 3rd).
const CLEARINGS := [[18, 58, 6], [44, 30, 5], [78, 46, 4.5], [66, 84, 5], [106, 68, 4], [92, 16, 4], [40, 108, 4], [90, 104, 4]]
# Gold-cost chest spots, world coords (x, z): eight at the clearings (pulled 45% of the radius toward the map centre) plus
# two on the routes between clearings. Checked walkable with MapCollision.spawn_ok.
const CHEST_SPOTS := [[-39.3, -1.9], [-14.9, -28.0], [16.4, -12.8], [5.5, 21.8], [44.2, 7.7], [30.9, -42.5], [-19.3, 46.3], [29.0, 42.5], [1.0, -22.0], [18.0, 34.0]]
const ISLAND_ROCKS := [[44, 58, 2.4]]
const SPAWN := [64, 74]

func _init() -> void:
	var def := MapDef.new()
	def.display_name = "Park"
	def.boundary = _w(_flatten(BOUNDARY, 14, true))
	def.walk_inset = 2.0

	var river := _offset_line(_w(_flatten(RIVER, 14, false)), RIVER_W * 0.5)
	var stream := _offset_line(_w(_flatten(STREAM, 14, false)), STREAM_W * 0.5)
	var pond := _w(_flatten(POND, 14, true))
	def.water = [river, stream, pond]
	def.water_names = PackedStringArray(["river", "stream", "pond"])
	def.water_slow = 0.7

	for b in BRIDGES:
		var c0 := Vector2(b[0] + b[2] * 0.5, b[1] + b[3] * 0.5)
		var ang := deg_to_rad(b[4])
		var c := Vector2(b[5], b[6]) + (c0 - Vector2(b[5], b[6])).rotated(ang)
		def.bridge_centers.append(c - Vector2(60, 60))
		def.bridge_sizes.append(Vector2(b[2], b[3]))
		def.bridge_angles.append(ang)

	for c in CLUMPS:
		def.circle_blockers.append(Vector3(c[0] - 60, c[1] - 60, CLUMP_R))
		def.circle_kinds.append("clump")
	for b in BOULDERS:
		def.circle_blockers.append(Vector3(b[0] - 60, b[1] - 60, b[2]))
		def.circle_kinds.append("boulder")
	for q in OUTCROPS:
		var p: Array[Vector2] = []
		for pt in q:
			p.append(Vector2(pt[0], pt[1]))
		var e0: Vector2 = p[1] - p[0]
		var e1: Vector2 = p[2] - p[1]
		var cen: Vector2 = (p[0] + p[1] + p[2] + p[3]) * 0.25
		def.box_centers.append(cen - Vector2(60, 60))
		def.box_halves.append(Vector2(e0.length(), e1.length()) * 0.5 * 0.92)
		def.box_angles.append(e0.angle())
		def.box_kinds.append("outcrop")
	for c in CLEARINGS:
		def.clearings.append(Vector3(c[0] - 60, c[1] - 60, c[2]))
	for c in CHEST_SPOTS:
		def.chest_spots.append(Vector2(c[0], c[1]))
	# Phase 5 shrines (absolute world coordinates, checked clear of water, blockers and chests).
	def.shrine_spots = PackedVector2Array([Vector2(-8, 14), Vector2(-30, -12), Vector2(12, -34), Vector2(43, -1), Vector2(-30, 30), Vector2(30, 16)])
	def.curse_spots = PackedVector2Array([Vector2(38, -28), Vector2(-16, 32), Vector2(-34, 16)])
	for r in ISLAND_ROCKS:
		def.island_rocks.append(Vector3(r[0] - 60, r[1] - 60, r[2]))
	def.spawn = Vector2(SPAWN[0] - 60, SPAWN[1] - 60)

	_add_big(def)
	_place_furniture(def)
	_finish_big(def)

	DirAccess.make_dir_recursive_absolute("res://content/maps")
	var err := ResourceSaver.save(def, OUT)
	print("PARK MAP saved err=%d boundary=%d river=%d stream=%d pond=%d bridges=%d circles=%d boxes=%d" % [
		err, def.boundary.size(), river.size(), stream.size(), pond.size(), def.bridge_centers.size(),
		def.circle_blockers.size(), def.box_centers.size()])
	quit(err)

# --- helpers ------------------------------------------------------------------------------------

func _w(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p - Vector2(60, 60))
	return out

func _offset_line(line: PackedVector2Array, half_w: float) -> PackedVector2Array:
	var polys := Geometry2D.offset_polyline(line, half_w, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
	var best := PackedVector2Array()
	for p in polys:
		if p.size() > best.size() and not Geometry2D.is_polygon_clockwise(p):
			best = p
	return best

## Minimal SVG path parser: absolute M / C / Z only (all this layout uses).
func _flatten(d: String, steps: int, closed: bool) -> PackedVector2Array:
	var toks := d.replace(",", " ").replace("M", " M ").replace("C", " C ").replace("Z", " Z ").split(" ", false)
	var pts := PackedVector2Array()
	var cur := Vector2.ZERO
	var i := 0
	while i < toks.size():
		match toks[i]:
			"M":
				cur = Vector2(float(toks[i + 1]), float(toks[i + 2]))
				pts.append(cur)
				i += 3
			"C":
				i += 1
				while i + 5 < toks.size() + 0 and toks[i] not in ["M", "C", "Z"]:
					var c1 := Vector2(float(toks[i]), float(toks[i + 1]))
					var c2 := Vector2(float(toks[i + 2]), float(toks[i + 3]))
					var e := Vector2(float(toks[i + 4]), float(toks[i + 5]))
					for s in range(1, steps + 1):
						var t := float(s) / steps
						var u := 1.0 - t
						pts.append(u * u * u * cur + 3 * u * u * t * c1 + 3 * u * t * t * c2 + t * t * t * e)
					cur = e
					i += 6
			_:
				i += 1
	if closed and pts.size() > 1 and pts[0].distance_to(pts[pts.size() - 1]) < 0.01:
		pts.remove_at(pts.size() - 1)
	return pts

func _blocked(def: MapDef, p: Vector2, margin: float) -> bool:
	for w in def.water:
		if Geometry2D.is_point_in_polygon(p, w):
			return true
	for i in def.bridge_centers.size():
		var l := (p - def.bridge_centers[i]).rotated(-def.bridge_angles[i])
		var h := def.bridge_sizes[i] * 0.5 + Vector2(margin, margin)
		if absf(l.x) < h.x and absf(l.y) < h.y:
			return true
	for c in def.clearings:
		if p.distance_to(Vector2(c.x, c.y)) < c.z + 3.0 + margin:
			return true
	for c in def.circle_blockers:
		if p.distance_to(Vector2(c.x, c.y)) < c.z + margin + 0.5:
			return true
	for i in def.box_centers.size():
		var l := (p - def.box_centers[i]).rotated(-def.box_angles[i])
		var h := def.box_halves[i] + Vector2(margin + 0.5, margin + 0.5)
		if absf(l.x) < h.x and absf(l.y) < h.y:
			return true
	return false

## Benches and lamps: tucked just inside the boundary, a few at the pond, a few at bridges.
func _place_furniture(def: MapDef) -> void:
	var walk := Geometry2D.offset_polygon(def.boundary, -def.walk_inset, Geometry2D.JOIN_ROUND)[0] as PackedVector2Array
	var n := walk.size()
	# Perimeter anchors as fractions of the vertex ring; nudged until the spot is clear.
	var benches := [0.05, 0.27, 0.52, 0.79]
	var lamps := [0.16, 0.38, 0.64, 0.9]
	for f in benches:
		_edge_item(def, walk, n, f, "bench", 1.4)
	for f in lamps:
		_edge_item(def, walk, n, f, "lamp", 1.0)
	# Pond benches: just outside the shore, facing the water.
	var pond: PackedVector2Array = def.water[2]
	for f in [0.12, 0.62]:
		for k in 40:
			var idx := (int(f * pond.size()) + k * 3) % pond.size()
			var a := pond[idx]
			var b := pond[(idx + 2) % pond.size()]
			var t := (b - a).normalized()
			var nrm := Vector2(-t.y, t.x)
			if Geometry2D.is_point_in_polygon(a + nrm * 0.5, pond):
				nrm = -nrm
			var c := a + nrm * 2.2
			if not _blocked(def, c, 1.0) and Geometry2D.is_point_in_polygon(c, walk):
				def.box_centers.append(c)
				def.box_halves.append(Vector2(1.0, 0.35))
				def.box_angles.append(t.angle())
				def.box_kinds.append("bench")
				break
	# Lamps at two bridges.
	for bi in [0, 2]:
		var bc := def.bridge_centers[bi]
		var ang := def.bridge_angles[bi]
		for side in [1.0, -1.0]:
			var c := bc + Vector2(side * (def.bridge_sizes[bi].x * 0.5 + 1.2), -def.bridge_sizes[bi].y * 0.5 - 1.0).rotated(ang)
			if not _blocked(def, c, 0.6) and Geometry2D.is_point_in_polygon(c, walk):
				def.circle_blockers.append(Vector3(c.x, c.y, 0.25))
				def.circle_kinds.append("lamp")
				break

func _edge_item(def: MapDef, walk: PackedVector2Array, n: int, f: float, kind: String, inset: float) -> void:
	var start := int(f * n)
	for k in n / 2:
		for sgn in [1, -1]:
			var idx: int = (start + sgn * k * 2 + n) % n
			var a := walk[idx]
			var b := walk[(idx + 3) % n]
			var t := (b - a).normalized()
			var nrm := Vector2(-t.y, t.x)
			if not Geometry2D.is_point_in_polygon(a + nrm * 0.5, walk):
				nrm = -nrm
			var c := a + nrm * inset
			if not Geometry2D.is_point_in_polygon(c, walk) or _blocked(def, c, 1.2):
				continue
			if kind == "bench":
				def.box_centers.append(c)
				def.box_halves.append(Vector2(1.0, 0.35))
				def.box_angles.append(t.angle())
				def.box_kinds.append("bench")
			else:
				def.circle_blockers.append(Vector3(c.x, c.y, 0.25))
				def.circle_kinds.append("lamp")
			return

# --- big map -------------------------------------------------------------------------------------------

var _L: Dictionary

func _o(x: float, y: float) -> Vector2:
	return Vector2(x, y) - BIG_ORG

func _add_big(def: MapDef) -> void:
	_L = MapBuildUtil.load_json(BIG_JSON)
	def.display_name = "Park"
	def.boundary = MapBuildUtil.flat(_L["outline"], BIG_ORG, true)
	def.decor_seed = 1234
	def.chest_growth = 0.09   # 25 chests: 25 gold -> ~200 gold at the 25th (small maps keep 25% per chest)
	# Water: Heron Lake, the spring pond, its stream, the brook and the river's tail.
	var wnames := ["lake", "pond"]
	for i in _L["water_polys"].size():
		def.water.append(MapBuildUtil.flat(_L["water_polys"][i], BIG_ORG, true))
		def.water_names.append(wnames[i] if i < wnames.size() else "pond")
	for wl in _L["water_lines"]:
		var line := MapBuildUtil.flat(wl["d"], BIG_ORG, false)
		def.water.append(_offset_line(line, float(wl["w"]) * 0.5))
		def.water_names.append("brook" if float(wl["w"]) < 5.0 else "stream")
	# Long Pier: one deck across Heron Lake (dry), drawn as a pier mesh.
	for b in _L["bridges"]:
		var c := _o(b[0] + b[2] * 0.5, b[1] + b[3] * 0.5)
		def.bridge_centers.append(c)
		def.bridge_sizes.append(Vector2(PIER_W, b[3]))
		def.bridge_angles.append(0.0)
	# Two short plank bridges where the Old Post Road fords the brook (it was drawn under the water there).
	for br in [[Vector2(54.1, -83.76), -0.41], [Vector2(84.12, -40.28), 1.715]]:
		def.bridge_centers.append(br[0])
		def.bridge_sizes.append(Vector2(8.0, 5.4))
		def.bridge_angles.append(br[1])
	# Stepping stones across the brook: tiny dry patches.
	for s in _L["stones"]:
		var c := _o(s[0], s[1])
		def.dry_zones.append(MapBuildUtil.circle(c, 1.7, 12))
		_prop(def, "stepping_stone", c, 0.0, 1.0)
	# Roads: the Old Post Road loop and its spurs (ribbons only, no speed bonus, no collision).
	for r in _L["roads"]:
		var line := MapBuildUtil.flat(r["d"], BIG_ORG, false, 10)
		def.roads.append(line)
		def.road_widths.append(float(r["w"]) * ROAD_VIS)
		def.road_kinds.append("road")
	for e in _L["rings"]:
		def.roads.append(MapBuildUtil.ellipse(_o(e[0], e[1]), e[2], e[3], 64))
		def.road_widths.append(0.5)
		def.road_kinds.append("ring")
	# District ground tints.
	var tnames := ["pines", "hilltop", "meadow", "hedge", "fair"]
	for i in _L["tints"].size():
		var t: Dictionary = _L["tints"][i]
		def.tints.append(MapBuildUtil.flat(t["d"], BIG_ORG, true))
		var col := Color(t["fill"])
		col.a = clampf(float(t["op"]) * 1.1, 0.0, 1.0)
		def.tint_colors.append(col)
		def.tint_names.append(tnames[i] if i < tnames.size() else "tint")
	# Blockers.
	for u in _L["uses"]:
		var c := _o(u["x"], u["y"])
		match u["k"]:
			"pine":
				def.circle_blockers.append(Vector3(c.x, c.y, 2.0))
				def.circle_kinds.append("pgrove")
			"oak":
				def.circle_blockers.append(Vector3(c.x, c.y, CLUMP_R))
				def.circle_kinds.append("clump")
			"rock":
				def.circle_blockers.append(Vector3(c.x, c.y, 1.5 * float(u["s"])))
				def.circle_kinds.append("boulder")
			"stoneb":
				def.circle_blockers.append(Vector3(c.x, c.y, 0.65))
				def.circle_kinds.append("standing_stone")
			"tent":
				def.circle_blockers.append(Vector3(c.x, c.y, 1.5))
				def.circle_kinds.append("stall")
			"ferris":
				def.circle_blockers.append(Vector3(c.x, c.y, 2.4))
				def.circle_kinds.append("wheel_base")
			"tower":
				def.circle_blockers.append(Vector3(c.x, c.y, 3.4))
				def.circle_kinds.append("tower_ruin")
	# Formal Hedge Garden: spiral hedges as chains of boxes (the coil gap is the lane).
	for h in _L["hedges"]:
		var line := MapBuildUtil.flat(h["d"], BIG_ORG, false, 10)
		MapBuildUtil.box_chain(def, line, "hedge", HEDGE_HALF, 3.0)
	# Pads, boss arena, districts.
	for p in _L["pads"]:
		var c := _o(p[0], p[1])
		def.clearings.append(Vector3(c.x, c.y, p[2]))
	var b: Array = _L["boss"]
	var bc := _o(b[0], b[1])
	def.boss_arena = Vector3(bc.x, bc.y, b[2])
	var names := ["Old Park", "Pine Highlands", "Hilltop Tower", "Flower Meadow", "Heron Lake", "Hedge Garden", "Fairground", "Old Post Road", "Brook Crossing"]
	var cens := [[84, 166], [56, 78], [150, 38], [206, 60], [212, 136], [152, 150], [178, 210], [124, 190], [150, 100]]
	for i in names.size():
		def.district_names.append(names[i])
		def.district_centers.append(_o(cens[i][0], cens[i][1]))
	# The arena stays open ground: no blockers inside it.
	var gone := MapBuildUtil.clear_blockers(def, bc, b[2] + 1.0)
	print("arena cleared %d blockers" % gone)

func _prop(def: MapDef, kind: String, c: Vector2, yaw: float, sc: float) -> void:
	def.prop_kinds.append(kind)
	def.prop_xf.append_array([c.x, c.y, yaw, sc])

## Spots for the new content (nudged to valid ground), the clear spawn, then a report.
func _finish_big(def: MapDef) -> void:
	var col := MapCollision.new(def)
	var placed: Array[Vector2] = [def.spawn]
	for c in def.chest_spots:
		placed.append(c)
	for c in def.shrine_spots:
		placed.append(c)
	for c in def.curse_spots:
		placed.append(c)
	for w in _L["chests_new"]:
		def.chest_spots.append(MapBuildUtil.nudge(col, _o(w[0], w[1]), placed))
	for w in _L["shrines_new"]:
		def.shrine_spots.append(MapBuildUtil.nudge(col, _o(w[0], w[1]), placed))
	for w in _L["curses_new"]:
		def.curse_spots.append(MapBuildUtil.nudge(col, _o(w[0], w[1]), placed))
	# A curse shrine in the middle of the 8 u pier would plug the only lane across Heron Lake: move it to the north bank.
	for i in def.curse_spots.size():
		var cp := def.curse_spots[i]
		if absf(cp.x - 116.0) < 6.0 and cp.y > -66.0 and cp.y < 4.0:
			var np := MapBuildUtil.nudge(col, Vector2(124.0, -72.0), placed)
			print("curse shrine %s moved off the pier -> %s" % [cp, np])
			def.curse_spots[i] = np
	# Summoning altars (tools/place_altars.gd elite=10 champ=4)
	def.altar_spots = PackedVector2Array([Vector2(117, 48), Vector2(-57, -35), Vector2(60, -16), Vector2(-53, 39), Vector2(51, 52),
		Vector2(5, -46), Vector2(74, -77), Vector2(120, -20), Vector2(-27, 0), Vector2(-13, 58)])
	def.champion_altar_spots = PackedVector2Array([Vector2(126, -137), Vector2(66, -140), Vector2(137, -78), Vector2(12, -109)])
	def.objective_search_s = 180.0   # objectives must be found: the big map gets twice the small map's search window
	var want := def.spawn
	def.spawn = MapBuildUtil.find_clear(col, want, 12.0)
	print("spawn %s -> %s (12 u clear disc)" % [want, def.spawn])
	print("chests=%d shrines=%d curses=%d pads=%d circles=%d boxes=%d arena=%s" % [def.chest_spots.size(), def.shrine_spots.size(),
		def.curse_spots.size(), def.clearings.size(), def.circle_blockers.size(), def.box_centers.size(), def.boss_arena])
	var bad := 0
	for p in def.chest_spots + def.shrine_spots + def.curse_spots:
		if not col.spawn_ok(p, 1.4) or col.in_water(p):
			bad += 1
			print("bad spot ", p)
	print("invalid spots: %d" % bad)
