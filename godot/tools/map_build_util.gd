class_name MapBuildUtil
extends RefCounted
## Shared helpers for the big-map bake tools (tools/build_park_map.gd, tools/build_graveyard_map.gd). Sketch geometry comes
## from tools/data/big_*.json (tools/extract_big_layout.py); `org` is the sketch position of today's heart (world 0,0).

const MIN_GAP := 8.5
const SPOT_CLEAR := 1.8

static func load_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static func flat(d: String, org: Vector2, closed := false, steps := 14) -> PackedVector2Array:
	var pts := GraveyardLayout.flatten(d, steps, closed)
	for i in pts.size():
		pts[i] -= org
	return pts

static func resample(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if line.size() < 2:
		return line
	out.append(line[0])
	var carry := 0.0
	for k in line.size() - 1:
		var a := line[k]
		var b := line[k + 1]
		var seg := a.distance_to(b)
		var t := step - carry
		while t <= seg:
			out.append(a.lerp(b, t / seg))
			t += step
		carry = seg - (t - step)
	if out[out.size() - 1].distance_to(line[line.size() - 1]) > step * 0.4:
		out.append(line[line.size() - 1])
	return out

static func length(line: PackedVector2Array) -> float:
	var l := 0.0
	for k in line.size() - 1:
		l += line[k].distance_to(line[k + 1])
	return l

## Thickens a centre line into one polygon (round joins, butt ends by default).
static func thicken(line: PackedVector2Array, half_w: float, round_end := false) -> PackedVector2Array:
	var polys := Geometry2D.offset_polyline(line, half_w, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND if round_end else Geometry2D.END_BUTT)
	var best := PackedVector2Array()
	for p in polys:
		if p.size() > best.size() and not Geometry2D.is_polygon_clockwise(p):
			best = p
	return best

static func ellipse(c: Vector2, rx: float, ry: float, n := 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return out

static func circle(c: Vector2, r: float, n := 20) -> PackedVector2Array:
	return ellipse(c, r, r, n)

## Chain of oriented-box blockers along a centre line (hedges, fences, cliffs). Appends to def.box_*.
static func box_chain(def: MapDef, line: PackedVector2Array, kind: String, half_w: float, step := 3.2, skip: Array = []) -> int:
	var pts := resample(line, step)
	var n := 0
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var mid := (a + b) * 0.5
		var skipped := false
		for s in skip:   # [centre, radius] gaps (doorways)
			if mid.distance_to(s[0]) < s[1]:
				skipped = true
		if skipped:
			continue
		def.box_centers.append(mid)
		def.box_halves.append(Vector2(a.distance_to(b) * 0.5 + 0.25, half_w))
		def.box_angles.append((b - a).angle())
		def.box_kinds.append(kind)
		n += 1
	return n

# --- spots -------------------------------------------------------------------------------------

static func spot_ok(col: MapCollision, p: Vector2, placed: Array[Vector2], gap := MIN_GAP) -> bool:
	if not col.spawn_ok(p, SPOT_CLEAR):
		return false
	for o in [Vector2.ZERO, Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2), Vector2(1.4, 1.4), Vector2(-1.4, 1.4), Vector2(1.4, -1.4), Vector2(-1.4, -1.4)]:
		if col.in_water(p + o):
			return false
	for q in placed:
		if p.distance_to(q) < gap:
			return false
	return true

static func nudge(col: MapCollision, want: Vector2, placed: Array[Vector2], gap := MIN_GAP) -> Vector2:
	for ring in range(0, 60):
		var r := ring * 0.5
		var steps := 1 if ring == 0 else 6 + ring * 2
		for k in steps:
			var p := want + Vector2.from_angle(TAU * k / steps) * r
			if spot_ok(col, p, placed, gap):
				placed.append(p)
				return Vector2(snappedf(p.x, 0.1), snappedf(p.y, 0.1))
	push_error("no valid spot near %s" % want)
	placed.append(want)
	return want

## True when every sample on a disc of radius `r` around p is walkable, dry and clear of blockers.
static func clear_disc(col: MapCollision, p: Vector2, r: float, body := 0.6) -> bool:
	if not col.spawn_ok(p, body) or col.in_water(p):
		return false
	var rings := int(ceilf(r / 2.0))
	for ri in range(1, rings + 1):
		var rr := r * ri / rings
		var n := 8 + ri * 4
		for k in n:
			var q := p + Vector2.from_angle(TAU * k / n) * rr
			if not col.spawn_ok(q, body) or col.in_water(q):
				return false
	return true

## Nearest point to `want` with a clear disc of radius `r` (the run-start drop needs flat open ground around the spawn).
static func find_clear(col: MapCollision, want: Vector2, r: float) -> Vector2:
	for ring in range(0, 80):
		var rr := ring * 0.5
		var steps := 1 if ring == 0 else 8 + ring * 2
		for k in steps:
			var p := want + Vector2.from_angle(TAU * k / steps) * rr
			if clear_disc(col, p, r):
				return Vector2(snappedf(p.x, 0.1), snappedf(p.y, 0.1))
	return want

## Drops every circle / box blocker that intrudes into a disc (keeps arenas and the spawn open).
static func clear_blockers(def: MapDef, c: Vector2, r: float, kinds_keep: Array = []) -> int:
	var removed := 0
	var i := def.circle_blockers.size() - 1
	while i >= 0:
		var b := def.circle_blockers[i]
		if Vector2(b.x, b.y).distance_to(c) < r + b.z and not (def.circle_kinds[i] in kinds_keep):
			def.circle_blockers.remove_at(i)
			def.circle_kinds.remove_at(i)
			removed += 1
		i -= 1
	i = def.box_centers.size() - 1
	while i >= 0:
		var ext := maxf(def.box_halves[i].x, def.box_halves[i].y)
		if def.box_centers[i].distance_to(c) < r + ext and not (def.box_kinds[i] in kinds_keep):
			def.box_centers.remove_at(i)
			def.box_halves.remove_at(i)
			def.box_angles.remove_at(i)
			def.box_kinds.remove_at(i)
			removed += 1
		i -= 1
	return removed
