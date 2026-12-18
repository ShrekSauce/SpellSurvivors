extends SceneTree
## Dev tool (not exported): lists the tight gaps between the blockers of every map (circles and oriented boxes in a MapDef).
## A gap is the free width between two blockers' surfaces. "Tight" = at least one player diameter (so it is not closed) but under
## 1.6 diameters (so it is hard to squeeze through), with the player's centre able to stand in the middle of it. "sealed_narrow" = between
## MIN_W and one diameter: closed to the player but wide enough to look like a way through (the Sunlit Park tree pairs were this).
##   godot --headless --path . -s tools/scan_gaps.gd [-- --map=park --limit=40]
## Prints one GAP line per tight gap and a GAPS summary per map.

const MAPS := {"park": "res://content/maps/park.tres", "graveyard": "res://content/maps/graveyard.tres",
	"park_big": "res://content/maps/park_big.tres", "graveyard_big": "res://content/maps/graveyard_big.tres"}
const D := PlayerState.RADIUS * 2.0
const TIGHT := 1.6
const MIN_W := 0.3   # a slit narrower than this reads as closed: not a gap

func _init() -> void:
	var only := ""
	var limit := 12
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			only = a.substr(6)
		elif a.begins_with("--limit="):
			limit = int(a.substr(8))
	for id in MAPS:
		if only != "" and id != only:
			continue
		var def: MapDef = load(MAPS[id])
		var gaps := scan(def)
		var tight := 0
		var near_closed := 0
		for g in gaps:
			if g["w"] >= D:
				tight += 1
			else:
				near_closed += 1
		print("GAPS %s tight=%d (width %.2f..%.2f) sealed_narrow=%d blockers=%d" % [id, tight, D, D * TIGHT, near_closed, def.circle_blockers.size() + def.box_centers.size()])
		var shown := 0
		for g in gaps:
			if shown < limit:
				shown += 1
				print("  GAP %s %s @ (%.1f, %.1f) w=%.2f  A=%s B=%s" % [id, g["kind"], g["mid"].x, g["mid"].y, g["w"], g["a"], g["b"]])
	quit()

## Every pair of blockers with a free width under TIGHT * D whose gap centre is a spot the player can stand on.
## Returns [{w, mid, a, b, kind}] sorted by width. Width < D means closed (kept only when close to passable, for the report).
static func scan(def: MapDef) -> Array:
	var col := MapCollision.for_def(def)
	var obs: Array = []   # {c: Vector2, r: float} or {c, h, cs, sn}
	for i in def.circle_blockers.size():
		var c := def.circle_blockers[i]
		obs.append({"box": false, "c": Vector2(c.x, c.y), "r": c.z, "tag": "%s#%d" % [def.circle_kinds[i] if i < def.circle_kinds.size() else "?", i]})
	for i in def.box_centers.size():
		var a := def.box_angles[i]
		obs.append({"box": true, "c": def.box_centers[i], "h": def.box_halves[i], "a": a, "tag": "%s#b%d" % [def.box_kinds[i] if i < def.box_kinds.size() else "?", i]})
	var cell := 8.0
	var grid := {}
	for i in obs.size():
		var o: Dictionary = obs[i]
		var ext := _extent(o)
		var x0 := int(floorf((o["c"].x - ext) / cell))
		var x1 := int(floorf((o["c"].x + ext) / cell))
		var y0 := int(floorf((o["c"].y - ext) / cell))
		var y1 := int(floorf((o["c"].y + ext) / cell))
		for gx in range(x0, x1 + 1):
			for gy in range(y0, y1 + 1):
				var k := Vector2i(gx, gy)
				if not grid.has(k):
					grid[k] = []
				grid[k].append(i)
	var seen := {}
	var out: Array = []
	for k in grid:
		var ids: Array = grid[k]
		for ai in ids.size():
			for bi in range(ai + 1, ids.size()):
				var a: int = ids[ai]
				var b: int = ids[bi]
				var key := a * 100000 + b
				if seen.has(key):
					continue
				seen[key] = true
				var res := _gap(obs[a], obs[b])
				var w: float = res["w"]
				if w >= D * TIGHT or w < MIN_W:
					continue
				var mid: Vector2 = res["mid"]
				if not col.spawn_ok(mid, PlayerState.RADIUS * 0.98) and w >= D:
					continue   # something else is in the way (a third blocker, the boundary): not a real passage
				if w < D and not col.inside(mid):
					continue
				out.append({"w": w, "mid": mid, "a": obs[a]["tag"], "b": obs[b]["tag"], "kind": "box" if obs[a]["box"] or obs[b]["box"] else "circle", "ia": a, "ib": b})
	out.sort_custom(func(x, y): return x["w"] < y["w"])
	return out

static func _extent(o: Dictionary) -> float:
	if o["box"]:
		return (o["h"] as Vector2).length() + D * TIGHT
	return float(o["r"]) + D * TIGHT

## Free width and the middle of the closest approach between two blockers.
static func _gap(a: Dictionary, b: Dictionary) -> Dictionary:
	if not a["box"] and not b["box"]:
		var d: Vector2 = b["c"] - a["c"]
		var l := d.length()
		var dir := d / l if l > 0.0001 else Vector2.RIGHT
		var pa: Vector2 = a["c"] + dir * a["r"]
		var pb: Vector2 = b["c"] - dir * b["r"]
		return {"w": l - a["r"] - b["r"], "mid": (pa + pb) * 0.5}
	if a["box"] and b["box"]:
		return _box_box(a, b)
	var box: Dictionary = a if a["box"] else b
	var circ: Dictionary = b if a["box"] else a
	var loc: Vector2 = (circ["c"] - box["c"]).rotated(-float(box["a"]))
	var h: Vector2 = box["h"]
	var q := Vector2(clampf(loc.x, -h.x, h.x), clampf(loc.y, -h.y, h.y))
	var d := loc - q
	var l := d.length()
	if l < 0.0001:
		return {"w": -float(circ["r"]), "mid": circ["c"]}
	var near_box: Vector2 = box["c"] + q.rotated(float(box["a"]))
	var near_circ: Vector2 = circ["c"] - (circ["c"] - near_box).normalized() * float(circ["r"])
	return {"w": l - float(circ["r"]), "mid": (near_box + near_circ) * 0.5}

static func _corners(o: Dictionary) -> Array:
	var h: Vector2 = o["h"]
	var out: Array = []
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		out.append(o["c"] + (s * h).rotated(float(o["a"])))
	return out

static func _seg_pt(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
	return a + ab * t

static func _box_box(a: Dictionary, b: Dictionary) -> Dictionary:
	var ca := _corners(a)
	var cb := _corners(b)
	var best := INF
	var pa := Vector2.ZERO
	var pb := Vector2.ZERO
	for pts in [[ca, cb, false], [cb, ca, true]]:
		for p: Vector2 in pts[0]:
			for i in 4:
				var q := _seg_pt(p, pts[1][i], pts[1][(i + 1) % 4])
				var d := p.distance_to(q)
				if d < best:
					best = d
					pa = p if not pts[2] else q
					pb = q if not pts[2] else p
	# overlapping boxes (an edge crossing) count as closed
	if Geometry2D.intersect_polygons(PackedVector2Array(ca), PackedVector2Array(cb)).size() > 0:
		return {"w": -1.0, "mid": (pa + pb) * 0.5}
	return {"w": best, "mid": (pa + pb) * 0.5}
