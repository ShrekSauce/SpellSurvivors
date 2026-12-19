class_name MapCollision
extends RefCounted
## Sim-side collision for a MapDef: no physics bodies, just a baked mask grid (walkable / water)
## plus a coarse static grid of blocker circles and oriented boxes. Everything is read-only after
## construction, so one instance is shared (cached per MapDef).
##
## advance() is the hot path: it moves a circle by a step, slows it in water, keeps it inside the
## boundary (sliding along walls) and pushes it out of blockers. It reports the last push normal
## (hit_nx/hit_ny, zero when nothing was hit) so enemies can steer tangentially round obstacles.
## Projectiles ignore all of this on purpose: spells and enemy shots fly over water, rocks and trees.

const MASK_CELL := 0.5
const BLOCK_CELL := 4.0
const F_WALK := 1
const F_WATER := 2
const SLIDE_ANGLES := [0.5, 1.0, 1.45]
const BLINK_STEP := 0.25

static var _cache := {}

var def: MapDef
var walk_poly := PackedVector2Array()  # boundary inset by def.walk_inset
var water_slow := 0.7
var bounds := Rect2()                  # AABB of the walkable polygon
var arena_half := 60.0                 # half extent of the square the sim's spatial hash must cover

# Output of the last advance() call.
var hit := false
var hit_nx := 0.0
var hit_ny := 0.0

var _mask := PackedByteArray()
var _ox := 0.0
var _oy := 0.0
var _mw := 0
var _mh := 0
var _inv := 1.0 / MASK_CELL

# Blockers, 8 floats each: kind(0 circle, 1 box), cx, cy, a, b, cos, sin, pad. Circle: a = radius.
var _bl := PackedFloat32Array()
var _bcells: Array = []                # per block-grid cell: PackedInt32Array of blocker indices
var _bw := 0
var _bh := 0
var _bx0 := 0.0
var _by0 := 0.0
var _empty := PackedInt32Array()
# Dynamic blocker circles (x, y, r triples): short-lived rocks the Brute King leaves. Set by HazardManager, cleared per run.
var _dyn := PackedFloat32Array()
# Solid props (SolidProps: chests, altars, shrines, objective props): (x, y, r) triples plus a coarse cell index. Unlike the rock walls they stop
# enemies too. Set by Sim once per tick (and by a co-op client before it predicts), cleared per run.
const PROP_CELL := 4.0
const PROP_PAD := 2.2                  # a body this big or smaller finds the prop from the cell of its centre
var _props := PackedFloat32Array()
var _pcells := {}                      # cell key -> PackedInt32Array of prop indices
var _none := PackedInt32Array()        # always empty (`_empty` is not: _build_blockers appends to it through the cells that share it)

static func for_def(d: MapDef) -> MapCollision:
	var k := d.get_instance_id()
	if not _cache.has(k):
		_cache[k] = MapCollision.new(d)
	return _cache[k]

func _init(d: MapDef) -> void:
	def = d
	water_slow = d.water_slow
	var polys := Geometry2D.offset_polygon(d.boundary, -d.walk_inset, Geometry2D.JOIN_ROUND)
	for p in polys:
		if p.size() > walk_poly.size():
			walk_poly = p
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in d.boundary:
		lo = lo.min(p)
		hi = hi.max(p)
	var wlo := Vector2(INF, INF)
	var whi := Vector2(-INF, -INF)
	for p in walk_poly:
		wlo = wlo.min(p)
		whi = whi.max(p)
	bounds = Rect2(wlo, whi - wlo)
	arena_half = ceilf(maxf(maxf(absf(lo.x), absf(lo.y)), maxf(absf(hi.x), absf(hi.y)))) + 2.0
	_build_mask(lo - Vector2(2, 2), hi + Vector2(2, 2))
	_build_blockers(lo - Vector2(2, 2), hi + Vector2(2, 2))

# --- dynamic blockers ----------------------------------------------------------------------------

func set_dynamic(circles: PackedFloat32Array) -> void:
	_dyn = circles

func clear_dynamic() -> void:
	_dyn = PackedFloat32Array()
	clear_props()

# --- solid props ---------------------------------------------------------------------------------

func set_props(circles: PackedFloat32Array) -> void:
	_props = circles
	_pcells.clear()
	var k := 0
	var idx := 0
	while k < circles.size():
		var ext := circles[k + 2] + PROP_PAD
		for iy in range(int(floorf((circles[k + 1] - ext) / PROP_CELL)), int(floorf((circles[k + 1] + ext) / PROP_CELL)) + 1):
			for ix in range(int(floorf((circles[k] - ext) / PROP_CELL)), int(floorf((circles[k] + ext) / PROP_CELL)) + 1):
				var key := _pkey(ix, iy)
				var arr := PackedInt32Array()   # a fresh array per cell (never `_empty`: packed arrays are shared by reference)
				if _pcells.has(key):
					arr = _pcells[key]
				arr.append(idx)
				_pcells[key] = arr
		k += 3
		idx += 1

func clear_props() -> void:
	_props = PackedFloat32Array()
	_pcells.clear()

func has_props() -> bool:
	return not _props.is_empty()

func prop_count() -> int:
	return _props.size() / 3

func _pkey(ix: int, iy: int) -> int:
	return (ix + 8192) * 16384 + (iy + 8192)

## Pushes a body of radius `r` at `p` out of the solid props and returns where it ends up. Sets hit / hit_nx / hit_ny (the last push normal,
## from the prop to the body) when it moved; the caller clears `hit` first. Enemies call this directly (they have no other blocker).
func push_props(p: Vector2, r: float) -> Vector2:
	if _props.is_empty():
		return p
	var cl: PackedInt32Array = _pcells.get(_pkey(int(floorf(p.x / PROP_CELL)), int(floorf(p.y / PROP_CELL))), _none)
	if cl.is_empty():
		return p
	for pass_i in 2:
		var moved := false
		for bi in cl:
			var o := bi * 3
			var rr := _props[o + 2] + r
			var dx := p.x - _props[o]
			var dy := p.y - _props[o + 1]
			var l2 := dx * dx + dy * dy
			if l2 < rr * rr:
				var l := sqrt(l2)
				var nx := dx / l if l > 0.0001 else 1.0
				var ny := dy / l if l > 0.0001 else 0.0
				p = Vector2(_props[o] + nx * rr, _props[o + 1] + ny * rr)
				hit = true
				hit_nx = nx
				hit_ny = ny
				moved = true
		if not moved:
			break
	return p

## True when a body of radius `r` at `p` touches a solid prop.
func _in_prop(p: Vector2, r: float) -> bool:
	if _props.is_empty():
		return false
	if r > PROP_PAD:   # a wide query (a spawn clearance): the cell lists only cover bodies up to PROP_PAD, so look at every prop
		var k := 0
		while k < _props.size():
			var rw := _props[k + 2] + r
			if (p.x - _props[k]) * (p.x - _props[k]) + (p.y - _props[k + 1]) * (p.y - _props[k + 1]) < rw * rw:
				return true
			k += 3
		return false
	var cl: PackedInt32Array = _pcells.get(_pkey(int(floorf(p.x / PROP_CELL)), int(floorf(p.y / PROP_CELL))), _none)
	for bi in cl:
		var o := bi * 3
		var rr := _props[o + 2] + r
		if (p.x - _props[o]) * (p.x - _props[o]) + (p.y - _props[o + 1]) * (p.y - _props[o + 1]) < rr * rr:
			return true
	return false

## A body that ended up inside a prop (it appeared on top of it, or a chest restocked under it) is moved out to the nearest edge on walkable ground.
func eject_props(p: Vector2, r: float) -> Vector2:
	if not _in_prop(p, r):
		return p
	hit = false
	var q := push_props(p, r)
	return q if (_mask_at(q) & F_WALK) != 0 else p

## Pushes a body of radius `r` at `p` out of the dynamic circles.
func _push_dynamic(p: Vector2, r: float) -> Vector2:
	var k := 0
	while k < _dyn.size():
		var cx := _dyn[k]
		var cy := _dyn[k + 1]
		var rr := _dyn[k + 2] + r
		var dx := p.x - cx
		var dy := p.y - cy
		var l2 := dx * dx + dy * dy
		if l2 < rr * rr:
			var l := sqrt(l2)
			var nx := dx / l if l > 0.0001 else 1.0
			var ny := dy / l if l > 0.0001 else 0.0
			p = Vector2(cx + nx * rr, cy + ny * rr)
			hit = true
			hit_nx = nx
			hit_ny = ny
		k += 3
	return p

# --- queries -----------------------------------------------------------------------------------

func _mask_at(p: Vector2) -> int:
	var ix := int(floorf((p.x - _ox) * _inv))
	var iy := int(floorf((p.y - _oy) * _inv))
	if ix < 0 or iy < 0 or ix >= _mw or iy >= _mh:
		return 0
	return _mask[iy * _mw + ix]

func inside(p: Vector2) -> bool:
	return (_mask_at(p) & F_WALK) != 0

func in_water(p: Vector2) -> bool:
	return (_mask_at(p) & F_WATER) != 0

func speed_mult_at(p: Vector2) -> float:
	return water_slow if (_mask_at(p) & F_WATER) != 0 else 1.0

## True when a body of radius `r` at `p` is inside the walkable area and clear of every blocker.
func spawn_ok(p: Vector2, r: float) -> bool:
	if (_mask_at(p) & F_WALK) == 0:
		return false
	for dx in [-r, r]:
		if (_mask_at(p + Vector2(dx, 0)) & F_WALK) == 0 or (_mask_at(p + Vector2(0, dx)) & F_WALK) == 0:
			return false
	return not _overlaps_blocker(p, r)

## Blink: how far a body of radius `r` can jump from `p` along the unit `dir`, at most `max_dist`. It steps along the
## line (a spot counts when its centre is on the walkable mask, as in `advance`) and stops before the first spot that is off the map or touches a blocker (it never lands inside
## one and never crosses a wall or blocker: the jump ends in front of it). Enemies are not obstacles. Returns the landing point.
func blink_target(p: Vector2, dir: Vector2, max_dist: float, r: float) -> Vector2:
	var best := p
	var d := BLINK_STEP
	while d < max_dist + BLINK_STEP:
		var q := p + dir * minf(d, max_dist)
		if not inside(q) or _overlaps_blocker(q, r) or _push_dynamic(q, r) != q:
			break
		best = q
		if d >= max_dist:
			break
		d += BLINK_STEP
	return best

func _overlaps_blocker(p: Vector2, r: float) -> bool:
	for bi in _cell_list(p):
		var o: int = bi * 8
		var cx := _bl[o + 1]
		var cy := _bl[o + 2]
		if _bl[o] == 0.0:
			var rr := _bl[o + 3] + r
			if p.distance_squared_to(Vector2(cx, cy)) < rr * rr:
				return true
		else:
			var d := p - Vector2(cx, cy)
			var lx := d.x * _bl[o + 5] + d.y * _bl[o + 6]
			var ly := -d.x * _bl[o + 6] + d.y * _bl[o + 5]
			if absf(lx) < _bl[o + 3] + r and absf(ly) < _bl[o + 4] + r:
				return true
	return _in_prop(p, r)

func _cell_list(p: Vector2) -> PackedInt32Array:
	var ix := int((p.x - _bx0) / BLOCK_CELL)
	var iy := int((p.y - _by0) / BLOCK_CELL)
	if ix < 0 or iy < 0 or ix >= _bw or iy >= _bh:
		return _empty
	return _bcells[iy * _bw + ix]

# --- movement ----------------------------------------------------------------------------------

## Moves a circle of radius `r` from `p` by `step` (already scaled by dt and speed).
## Applies water slow (at the start position), boundary sliding and blocker push-out.
func advance(p: Vector2, step: Vector2, r: float) -> Vector2:
	hit = false
	hit_nx = 0.0
	hit_ny = 0.0
	var m0 := _mask_at(p)
	if (m0 & F_WATER) != 0:
		step *= water_slow
	var np := p + step
	if (m0 & F_WALK) == 0:
		return np # started outside (shouldn't happen): let it walk, nothing to protect
	if (_mask_at(np) & F_WALK) == 0:
		np = _slide(p, step)
	var cl := _cell_list(np)
	if not cl.is_empty():
		for pass_i in 3:
			var moved := false
			for bi in cl:
				var o: int = bi * 8
				var cx := _bl[o + 1]
				var cy := _bl[o + 2]
				if _bl[o] == 0.0:
					var rr := _bl[o + 3] + r
					var dx := np.x - cx
					var dy := np.y - cy
					var l2 := dx * dx + dy * dy
					if l2 < rr * rr:
						var l := sqrt(l2)
						var nx := 1.0
						var ny := 0.0
						if l > 0.0001:
							nx = dx / l
							ny = dy / l
						np = Vector2(cx + nx * rr, cy + ny * rr)
						hit = true
						hit_nx = nx
						hit_ny = ny
						moved = true
				else:
					var cs := _bl[o + 5]
					var sn := _bl[o + 6]
					var hx := _bl[o + 3]
					var hy := _bl[o + 4]
					var dx := np.x - cx
					var dy := np.y - cy
					var lx := dx * cs + dy * sn
					var ly := -dx * sn + dy * cs
					var qx := clampf(lx, -hx, hx)
					var qy := clampf(ly, -hy, hy)
					var ex := lx - qx
					var ey := ly - qy
					var l2 := ex * ex + ey * ey
					if l2 >= r * r and (ex != 0.0 or ey != 0.0):
						continue
					var nlx: float
					var nly: float
					if l2 < 0.000001:
						# Centre inside the box: leave through the nearest face.
						var px := hx - absf(lx)
						var py := hy - absf(ly)
						if px < py:
							nlx = signf(lx) if lx != 0.0 else 1.0
							nly = 0.0
							lx = nlx * (hx + r)
						else:
							nlx = 0.0
							nly = signf(ly) if ly != 0.0 else 1.0
							ly = nly * (hy + r)
					else:
						var l := sqrt(l2)
						nlx = ex / l
						nly = ey / l
						lx = qx + nlx * r
						ly = qy + nly * r
					np = Vector2(cx + lx * cs - ly * sn, cy + lx * sn + ly * cs)
					hit = true
					hit_nx = nlx * cs - nly * sn
					hit_ny = nlx * sn + nly * cs
					moved = true
			if not moved:
				break
		if hit and (_mask_at(np) & F_WALK) == 0:
			return p # pushed out through the boundary: stay put rather than leak
	if not _dyn.is_empty():
		var q := _push_dynamic(np, r)
		if q != np and (_mask_at(q) & F_WALK) != 0:
			np = q
	if not _props.is_empty():
		var q2 := push_props(np, r)
		if q2 != np:
			if (_mask_at(q2) & F_WALK) != 0:
				np = q2
			elif not _in_prop(p, r):
				np = p   # squeezed between a prop and the boundary: stay put rather than leak (a body already inside one may walk out)
	return np

## Boundary slide: rotate the blocked step away from the wall until a walkable spot is found.
func _slide(p: Vector2, step: Vector2) -> Vector2:
	for a in SLIDE_ANGLES:
		var k := cos(a)
		var q1 := p + step.rotated(a) * k
		if (_mask_at(q1) & F_WALK) != 0:
			return q1
		var q2 := p + step.rotated(-a) * k
		if (_mask_at(q2) & F_WALK) != 0:
			return q2
	return p

# --- build -------------------------------------------------------------------------------------

func _build_mask(lo: Vector2, hi: Vector2) -> void:
	_ox = lo.x
	_oy = lo.y
	_mw = int(ceilf((hi.x - lo.x) * _inv))
	_mh = int(ceilf((hi.y - lo.y) * _inv))
	_mask.resize(_mw * _mh)
	_mask.fill(0)
	_fill(walk_poly, F_WALK, true)
	for w in def.water:
		_fill(w, F_WATER, true)
	# Dry zones (big maps: islands, causeways, piers, stepping stones) cancel the slow bit.
	for z in def.dry_zones:
		_fill(z, F_WATER, false)
	# Bridges are dry: clear the water bit under each deck.
	for i in def.bridge_centers.size():
		var c := def.bridge_centers[i]
		var h := def.bridge_sizes[i] * 0.5
		var ang := def.bridge_angles[i]
		var ext := Vector2(absf(cos(ang)) * h.x + absf(sin(ang)) * h.y, absf(sin(ang)) * h.x + absf(cos(ang)) * h.y)
		for iy in range(maxi(0, int((c.y - ext.y - _oy) * _inv)), mini(_mh, int((c.y + ext.y - _oy) * _inv) + 1)):
			for ix in range(maxi(0, int((c.x - ext.x - _ox) * _inv)), mini(_mw, int((c.x + ext.x - _ox) * _inv) + 1)):
				var cp := Vector2(_ox + (ix + 0.5) * MASK_CELL, _oy + (iy + 0.5) * MASK_CELL)
				var l := (cp - c).rotated(-ang)
				if absf(l.x) <= h.x and absf(l.y) <= h.y:
					_mask[iy * _mw + ix] &= ~F_WATER

## Scanline fill of a polygon into the mask (even-odd).
func _fill(poly: PackedVector2Array, bit: int, set_bit: bool) -> void:
	var n := poly.size()
	if n < 3:
		return
	var ymin := INF
	var ymax := -INF
	for p in poly:
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
	var xs := PackedFloat32Array()
	for iy in range(maxi(0, int((ymin - _oy) * _inv) - 1), mini(_mh, int((ymax - _oy) * _inv) + 2)):
		var yc := _oy + (iy + 0.5) * MASK_CELL
		xs.clear()
		for i in n:
			var a := poly[i]
			var b := poly[(i + 1) % n]
			if (a.y <= yc) != (b.y <= yc):
				xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		var k := 0
		while k + 1 < xs.size():
			var x0 := int(ceilf((xs[k] - _ox) * _inv - 0.5))
			var x1 := int(floorf((xs[k + 1] - _ox) * _inv - 0.5))
			for ix in range(maxi(x0, 0), mini(x1, _mw - 1) + 1):
				if set_bit:
					_mask[iy * _mw + ix] |= bit
				else:
					_mask[iy * _mw + ix] &= ~bit
			k += 2

func _build_blockers(lo: Vector2, hi: Vector2) -> void:
	_bx0 = lo.x
	_by0 = lo.y
	_bw = int(ceilf((hi.x - lo.x) / BLOCK_CELL))
	_bh = int(ceilf((hi.y - lo.y) / BLOCK_CELL))
	_bcells.resize(_bw * _bh)
	for i in _bcells.size():
		_bcells[i] = _empty
	var count := 0
	for i in def.circle_blockers.size():
		var c := def.circle_blockers[i]
		_bl.append_array([0.0, c.x, c.y, c.z, 0.0, 1.0, 0.0, 0.0])
		_register(count, Vector2(c.x, c.y), Vector2(c.z, c.z))
		count += 1
	for i in def.box_centers.size():
		var c := def.box_centers[i]
		var h := def.box_halves[i]
		var a := def.box_angles[i]
		_bl.append_array([1.0, c.x, c.y, h.x, h.y, cos(a), sin(a), 0.0])
		_register(count, c, Vector2(absf(cos(a)) * h.x + absf(sin(a)) * h.y, absf(sin(a)) * h.x + absf(cos(a)) * h.y))
		count += 1

func _register(idx: int, c: Vector2, ext: Vector2) -> void:
	# Pad by a body radius so a query only has to look at the cell containing the body centre.
	var pad := 1.6
	var x0 := maxi(0, int((c.x - ext.x - pad - _bx0) / BLOCK_CELL))
	var x1 := mini(_bw - 1, int((c.x + ext.x + pad - _bx0) / BLOCK_CELL))
	var y0 := maxi(0, int((c.y - ext.y - pad - _by0) / BLOCK_CELL))
	var y1 := mini(_bh - 1, int((c.y + ext.y + pad - _by0) / BLOCK_CELL))
	for iy in range(y0, y1 + 1):
		for ix in range(x0, x1 + 1):
			var ci := iy * _bw + ix
			var arr: PackedInt32Array = _bcells[ci]
			arr.append(idx)
			_bcells[ci] = arr
