extends SceneTree
## Dev tool (not exported): for every map, the free width between each solid prop that stands on the map from the start (chests, altars, shrines, curse
## shrines: SolidProps) and the nearest tree / rock / fence / wall edge, and the other props. A prop that leaves under 1.6 wizard diameters (1.6 u) is listed:
## it narrows a passage. Under 1.0 it closes it.
##   godot --headless --path . -s tools/scan_prop_gaps.gd [-- --map=park] [--nudge]
## Prints one PROPGAP line per tight prop and a PROPGAPS summary per map (tight = 1.0..1.6 u, closed = under 1.0 u). Exit code 1 when a gap is closed.
## --nudge: also prints, per map, the spot arrays with every tight prop moved to the nearest place (within 3 u) that keeps 1.6 u free all round,
## ready to paste into the map's .tres (the build tools of the big maps cannot re-bake them).

const MAPS := {"park": "res://content/maps/park.tres", "graveyard": "res://content/maps/graveyard.tres",
	"park_big": "res://content/maps/park_big.tres", "graveyard_big": "res://content/maps/graveyard_big.tres"}

func _init() -> void:
	var only := ""
	var nudge := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			only = a.substr(6)
		elif a == "--nudge":
			nudge = true
	var total_closed := 0
	for id in MAPS:
		if only != "" and id != only:
			continue
		var def: MapDef = load(MAPS[id])
		var rows := scan(def)
		var tight := 0
		var closed := 0
		for r in rows:
			if r["w"] < SolidProps.GAP_MIN:
				closed += 1
			else:
				tight += 1
			print("  PROPGAP %s %s @ (%.1f, %.1f) r=%.2f  free width %.2f  to %s" % [id, r["tag"], r["pos"].x, r["pos"].y, r["r"], r["w"], r["to"]])
		total_closed += closed
		print("PROPGAPS %s props=%d tight(1.0..1.6)=%d closed(<1.0)=%d" % [id, props_of(def).size(), tight, closed])
		if nudge and not rows.is_empty():
			print_nudged(id, def)
	quit(1 if total_closed > 0 else 0)

static func props_of(def: MapDef) -> Array:
	var out: Array = []
	for i in def.chest_spots.size():
		out.append(["chest#%d" % i, def.chest_spots[i], SolidProps.CHEST_R])
	for i in def.altar_spots.size():
		out.append(["altar#%d" % i, def.altar_spots[i], SolidProps.ALTAR_R[AltarManager.Tier.ELITE]])
	for i in def.champion_altar_spots.size():
		out.append(["champ_altar#%d" % i, def.champion_altar_spots[i], SolidProps.ALTAR_R[AltarManager.Tier.CHAMPION]])
	for i in def.shrine_spots.size():
		out.append(["shrine#%d" % i, def.shrine_spots[i], SolidProps.SHRINE_R[ShrineManager.Kind.CHARGE]])
	for i in def.curse_spots.size():
		out.append(["curse#%d" % i, def.curse_spots[i], SolidProps.SHRINE_R[ShrineManager.Kind.CURSE]])
	return out

## Free width from each prop to the nearest obstacle (tree, rock, fence), wall edge, or other prop, for the ones under 1.6 u.
static func scan(def: MapDef) -> Array:
	var col := MapCollision.for_def(def)
	col.clear_props()
	var props := props_of(def)
	var out: Array = []
	for pr in props:
		var pos: Vector2 = pr[1]
		var r: float = pr[2]
		var w := _free_width(col, pos, r)
		var to := "obstacle"
		var edge := _edge_width(col, pos, r)
		if edge < w:
			w = edge
			to = "wall"
		for o in props:
			if o[0] == pr[0]:
				continue
			var ow: float = pos.distance_to(o[1]) - r - float(o[2])
			if ow < w:
				w = ow
				to = str(o[0])
		if w < SolidProps.GAP:
			out.append({"tag": pr[0], "pos": pos, "r": r, "w": w, "to": to})
	out.sort_custom(func(a, b): return a["w"] < b["w"])
	return out

## Bisection on the MapCollision blocker test: the largest margin w such that a circle of radius r + w at `pos` touches nothing.
static func _free_width(col: MapCollision, pos: Vector2, r: float) -> float:
	if col._overlaps_blocker(pos, r):
		return -1.0
	var lo := 0.0
	var hi := 4.0
	if not col._overlaps_blocker(pos, r + hi):
		return hi
	for i in 14:
		var mid := (lo + hi) * 0.5
		if col._overlaps_blocker(pos, r + mid):
			hi = mid
		else:
			lo = mid
	return lo

## Free width from the prop's edge to the walkable boundary (the inset boundary the wizard's centre cannot cross), less the wizard's own radius.
static func _edge_width(col: MapCollision, pos: Vector2, r: float) -> float:
	var best := INF
	var wp := col.walk_poly
	for i in wp.size():
		var a := wp[i]
		var b := wp[(i + 1) % wp.size()]
		best = minf(best, Geometry2D.get_closest_point_to_segment(pos, a, b).distance_to(pos))
	return best - r + PlayerState.RADIUS   # the wizard's body may reach half a diameter past the line its centre cannot cross

## The tight props moved one by one to the nearest spot that is free all round; prints each field that changed.
static func print_nudged(id: String, def: MapDef) -> void:
	var col := MapCollision.for_def(def)
	col.clear_props()
	var props := props_of(def)
	var moved := {}
	for pr in props:
		var pos: Vector2 = pr[1]
		var r: float = pr[2]
		if _width_at(col, pos, r, props, pr[0]) >= SolidProps.GAP:
			continue
		var best := Vector2.INF
		var bd := INF
		var step := 0.25
		for iy in range(-12, 13):
			for ix in range(-12, 13):
				var c := pos + Vector2(ix, iy) * step
				var d := c.distance_to(pos)
				if d >= bd or d > 3.0:
					continue
				if not col.spawn_ok(c, r + 0.3) or col.in_water(c) != col.in_water(pos):
					continue
				if _width_at(col, c, r, props, pr[0]) >= SolidProps.GAP:
					best = c
					bd = d
		if best != Vector2.INF:
			pr[1] = best
			moved[pr[0]] = best
			print("  MOVE %s %s (%.2f, %.2f) -> (%.2f, %.2f)  %.2f u" % [id, pr[0], pos.x, pos.y, best.x, best.y, bd])
		else:
			print("  NOFIT %s %s @ (%.1f, %.1f): no spot within 3 u keeps %.1f u free" % [id, pr[0], pos.x, pos.y, SolidProps.GAP])
	for field in [["chest", "chest_spots"], ["altar", "altar_spots"], ["champ_altar", "champion_altar_spots"], ["shrine", "shrine_spots"], ["curse", "curse_spots"]]:
		var any := false
		var vals: PackedVector2Array = def.get(field[1])
		var parts: Array = []
		for i in vals.size():
			var key := "%s#%d" % [field[0], i]
			var v: Vector2 = moved.get(key, vals[i])
			any = any or moved.has(key)
			parts.append("%s, %s" % [_f(v.x), _f(v.y)])
		if any:
			print("  NEW %s %s = PackedVector2Array(%s)" % [id, field[1], ", ".join(parts)])

static func _f(x: float) -> String:
	var s := "%.2f" % x
	while s.contains(".") and (s.ends_with("0") or s.ends_with(".")):
		s = s.substr(0, s.length() - 1)
	return s

static func _width_at(col: MapCollision, pos: Vector2, r: float, props: Array, skip_tag: String) -> float:
	var w := _free_width(col, pos, r)
	w = minf(w, _edge_width(col, pos, r))
	for o in props:
		if o[0] != skip_tag:
			w = minf(w, pos.distance_to(o[1]) - r - float(o[2]))
	return w
