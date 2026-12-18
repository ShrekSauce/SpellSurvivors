class_name SpatialHash
extends RefCounted
## Uniform grid over the arena, rebuilt every tick with a counting sort.
## Holds only indices (no per-cell arrays), so rebuilding allocates nothing
## after the first call. Positions are passed in, never stored, so the owner can
## keep mutating its own arrays without triggering copy-on-write.

var _cell_size: float
var _inv: float
var _origin: Vector2
var _w: int
var _wrap := false # big maps: the grid is a torus of MAX_CELLS x MAX_CELLS cells, so the per-tick rebuild stays as cheap as on a small map
const MAX_CELLS := 64
var _starts := PackedInt32Array() # cell c holds _items[_starts[c] .. _starts[c+1])
var _items := PackedInt32Array()
var _cell_of := PackedInt32Array()

func _init(half_extent: float, cell_size: float) -> void:
	_cell_size = cell_size
	_inv = 1.0 / cell_size
	_origin = Vector2(-half_extent, -half_extent)
	_w = ceili(half_extent * 2.0 * _inv)
	if _w > MAX_CELLS:
		# Cells alias (cell x and x + MAX_CELLS share a bucket); queries filter by true distance, so aliasing only adds candidates.
		_w = MAX_CELLS
		_wrap = true
	_starts.resize(_w * _w + 1)

func _cell_x(x: float) -> int:
	if _wrap:
		return posmod(int(floorf((x - _origin.x) * _inv)), _w)
	return clampi(int((x - _origin.x) * _inv), 0, _w - 1)

func _cell_y(y: float) -> int:
	if _wrap:
		return posmod(int(floorf((y - _origin.y) * _inv)), _w)
	return clampi(int((y - _origin.y) * _inv), 0, _w - 1)

func rebuild(positions: PackedVector2Array, n: int) -> void:
	var cells := _w * _w
	if _items.size() < n:
		_items.resize(n * 2)
		_cell_of.resize(n * 2)
	_starts.fill(0)
	for i in n:
		var p := positions[i]
		var c := _cell_y(p.y) * _w + _cell_x(p.x)
		_cell_of[i] = c
		_starts[c] += 1
	# Inclusive prefix sum gives each cell's end; placing items back to front
	# leaves _starts[c] at the cell's start.
	for c in range(1, cells):
		_starts[c] += _starts[c - 1]
	_starts[cells] = n
	for i in n:
		var c := _cell_of[i]
		_starts[c] -= 1
		_items[_starts[c]] = i

## Fills `out` with indices of points within `r` of `center` (grown on demand,
## reuse it across calls). Returns the count; stops early at `max_results`.
func query_radius(center: Vector2, r: float, positions: PackedVector2Array,
		out: PackedInt32Array, max_results: int = 1 << 30) -> int:
	if _wrap:
		return _query_wrapped(center, r, positions, out, max_results)
	var x0 := _cell_x(center.x - r)
	var x1 := _cell_x(center.x + r)
	var y0 := _cell_y(center.y - r)
	var y1 := _cell_y(center.y + r)
	var r2 := r * r
	var n := 0
	for cy in range(y0, y1 + 1):
		var row := cy * _w
		for cx in range(x0, x1 + 1):
			var c := row + cx
			for k in range(_starts[c], _starts[c + 1]):
				var j := _items[k]
				if positions[j].distance_squared_to(center) <= r2:
					if n >= out.size():
						out.resize(maxi(32, n * 2))
					out[n] = j
					n += 1
					if n >= max_results:
						return n
	return n

## Torus variant: raw (unclamped) cell range, each aliased column / row visited once.
func _query_wrapped(center: Vector2, r: float, positions: PackedVector2Array,
		out: PackedInt32Array, max_results: int) -> int:
	var rx0 := int(floorf((center.x - r - _origin.x) * _inv))
	var ry0 := int(floorf((center.y - r - _origin.y) * _inv))
	var nx := mini(int(floorf((center.x + r - _origin.x) * _inv)) - rx0 + 1, _w)
	var ny := mini(int(floorf((center.y + r - _origin.y) * _inv)) - ry0 + 1, _w)
	var r2 := r * r
	var n := 0
	for iy in ny:
		var row := posmod(ry0 + iy, _w) * _w
		for ix in nx:
			var c := row + posmod(rx0 + ix, _w)
			for k in range(_starts[c], _starts[c + 1]):
				var j := _items[k]
				if positions[j].distance_squared_to(center) <= r2:
					if n >= out.size():
						out.resize(maxi(32, n * 2))
					out[n] = j
					n += 1
					if n >= max_results:
						return n
	return n
