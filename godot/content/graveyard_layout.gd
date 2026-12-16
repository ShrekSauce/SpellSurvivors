class_name GraveyardLayout
extends RefCounted
## Layout G1 "Chapel hub" copied verbatim from art/concepts/environment/graveyard_layouts.html (120x120 viewBox,
## 1 unit = 1 game unit, world = (x - 60, y - 60)). Shared by tools/build_graveyard_map.gd (bakes collision into
## content/maps/graveyard.tres) and scenes/graveyard_map.gd (visuals), so both agree on every shape.

const BOUNDARY := "M14,30 C10,14 34,6 52,9 C70,4 92,8 104,20 C116,32 114,52 110,64 C118,80 108,102 90,108 C72,116 48,114 32,106 C14,100 6,82 10,66 C4,52 16,42 14,30Z"
const CENTER := Vector2(60, 52)
const RING_R := 17.0
const RING_W := 2.6
const SPOKE_W := 2.2
## Spoke centre lines (SVG path data), ring outwards to the clearings.
const SPOKES := [
	"M60.00,35.00 C59.95,33.56 59.71,29.36 59.71,26.36 C59.71,23.36 59.95,18.56 60.00,17.00",
	"M74.01,42.37 C75.93,41.30 82.55,38.04 85.55,35.98 C88.55,33.92 90.92,31.00 92.00,30.00",
	"M76.84,54.35 C79.02,54.74 85.60,56.09 89.97,56.70 C94.33,57.31 100.83,57.78 103.00,58.00",
	"M70.26,65.56 C71.42,67.52 74.28,73.44 77.24,77.35 C80.19,81.26 86.21,87.06 88.00,89.00",
	"M60.00,69.00 C60.13,71.79 60.78,80.76 60.78,85.76 C60.78,90.76 60.13,96.79 60.00,99.00",
	"M49.74,65.56 C47.86,67.31 41.39,72.19 38.44,76.10 C35.48,80.01 33.07,86.85 32.00,89.00",
	"M43.16,54.35 C40.57,54.96 31.99,57.42 27.63,58.03 C23.27,58.64 18.77,58.01 17.00,58.00",
	"M45.99,42.37 C44.69,40.88 41.15,35.50 38.16,33.44 C35.16,31.37 29.69,30.57 28.00,30.00"]
## Dashed slow trigger outlines (fog + open-grave mud), SE then SW; MUDS are the darker ground blobs inside them.
const FOGS := [
	"M104.88,99.00 C104.74,100.49 105.09,101.96 103.96,103.25 C102.84,104.55 100.30,106.58 98.15,106.77 C96.01,106.97 93.03,105.34 91.09,104.41 C89.15,103.48 87.58,102.53 86.53,101.19 C85.48,99.86 84.12,97.78 84.77,96.40 C85.43,95.02 88.28,93.63 90.47,92.91 C92.66,92.18 95.53,91.82 97.93,92.05 C100.32,92.28 103.67,93.13 104.83,94.29 C105.99,95.44 105.03,97.51 104.88,99.00Z",
	"M35.90,99.00 C35.95,100.69 35.35,103.21 33.62,104.14 C31.90,105.07 28.00,104.50 25.55,104.58 C23.09,104.66 20.90,105.14 18.90,104.62 C16.91,104.09 14.27,102.72 13.55,101.42 C12.84,100.12 13.81,98.25 14.63,96.83 C15.45,95.41 16.64,93.49 18.47,92.90 C20.29,92.31 23.11,93.08 25.59,93.27 C28.07,93.45 31.62,93.06 33.34,94.01 C35.06,94.97 35.85,97.31 35.90,99.00Z"]
const MUDS := [
	"M105.52,99.00 C105.43,100.40 104.88,102.00 103.59,103.05 C102.29,104.11 99.90,105.02 97.75,105.32 C95.61,105.61 92.56,105.52 90.72,104.82 C88.88,104.13 87.46,102.51 86.70,101.16 C85.93,99.80 85.22,97.77 86.13,96.72 C87.05,95.66 90.31,95.39 92.21,94.83 C94.12,94.27 95.58,93.38 97.56,93.36 C99.54,93.33 102.77,93.74 104.09,94.68 C105.42,95.62 105.60,97.60 105.52,99.00Z",
	"M34.08,99.00 C34.26,100.29 33.21,102.21 31.79,103.16 C30.37,104.11 27.57,104.61 25.57,104.68 C23.58,104.75 21.27,104.27 19.83,103.59 C18.40,102.92 17.79,101.74 16.97,100.63 C16.15,99.51 14.51,98.00 14.93,96.90 C15.35,95.80 17.69,94.72 19.49,94.03 C21.29,93.34 23.87,92.52 25.73,92.75 C27.59,92.99 29.27,94.40 30.67,95.44 C32.06,96.48 33.89,97.71 34.08,99.00Z"]
## Open graves: [x, y, rot_deg] (4.4 x 2.6 pits), 3 in each pocket.
const GRAVES := [[93.4, 96.7, -18], [93, 101, -1], [93.3, 98.5, -25], [24.2, 98.1, -13], [23.7, 97.7, 9], [23.5, 98.9, 11]]
## Crypts: [x, y, rot_deg], 5.5 x 4 footprint, door on local +y.
const CRYPTS := [[40.91, 15.71, -27.75], [99.9, 42.58, 76.72], [73.05, 90.87, 161.44], [24.64, 72.76, 239.59]]
## Tombstones: [x, y, rot_deg]. Large trees (SVG #t) and forked dead trees (SVG #d): [x, y].
const STONES := [[41.8, 25.8, 5], [44.1, 24.6, 5], [46.4, 23.3, 2], [48.7, 22.1, 1], [43.4, 28.8, -3], [45.7, 27.6, -5], [48, 26.3, 0], [50.3, 25.1, -4], [71.3, 22.1, -3], [73.6, 23.3, -3], [75.9, 24.6, -5], [78.2, 25.8, -0], [69.7, 25.1, -1], [72, 26.3, 3], [74.3, 27.6, 0], [76.6, 28.8, 1], [90, 40.9, -0], [90.6, 43.5, 2], [91.2, 46, -0], [91.7, 48.5, -2], [86.6, 41.7, 5], [87.2, 44.2, 5], [87.8, 46.8, 3], [88.4, 49.3, 2], [89.3, 64.7, -2], [88, 66.9, -3], [86.7, 69.2, -2], [85.4, 71.4, -4], [86.4, 63, 3], [85.1, 65.2, -1], [83.7, 67.4, 3], [82.4, 69.7, -1], [73.8, 80.8, 5], [71.3, 81.6, 3], [68.9, 82.5, -5], [66.4, 83.3, -3], [72.7, 77.6, 4], [70.2, 78.4, -0], [67.8, 79.2, 5], [65.3, 80.1, -1], [53.6, 83.3, -4], [51.1, 82.5, 1], [48.7, 81.6, 3], [46.2, 80.8, -2], [54.7, 80.1, -4], [52.2, 79.2, -2], [49.8, 78.4, 5], [47.3, 77.6, 3], [34.6, 71.4, -4], [33.3, 69.2, -3], [32, 66.9, -4], [30.7, 64.7, -4], [37.6, 69.7, 3], [36.3, 67.4, -3], [34.9, 65.2, 1], [33.6, 63, -1], [28.3, 48.5, -3], [28.8, 46, 2], [29.4, 43.5, -4], [30, 40.9, 1], [31.6, 49.3, -4], [32.2, 46.8, -1], [32.8, 44.2, -3], [33.4, 41.7, -2], [47.5, 75.3, 9], [44.6, 78.4, 3], [42.1, 77.9, -0], [45.9, 72.9, 11], [44.6, 75.4, 2], [78.4, 72.3, -7], [80.1, 74.6, -1], [79.7, 28.7, -0], [74.9, 31.7, -7], [77.3, 31.5, -9], [72.6, 28.8, 10], [41.9, 30.5, 0], [40.3, 27.9, 0], [44.2, 30.8, 2], [47.4, 29.7, 1], [14.2, 44.6, 1], [13.9, 47.2, -11], [15.6, 42.4, 5], [107.2, 49.3, -9], [107.7, 46.6, -0], [105.4, 43.6, -3]]
const TREES_L := [[18.5, 38.5], [16.6, 33.6], [47.4, 103.7], [74.9, 12.5], [79.2, 15.9], [75.2, 17.9]]
const TREES_M := [[104.8, 38.4], [101.9, 34.5], [102.2, 29.9], [60.7, 107.8], [65.9, 106.2], [70.8, 105.7], [68.7, 100.7], [37.6, 63.3], [80.9, 63.1], [20.3, 77.4], [18.3, 73], [95, 74.2], [97.8, 78.6], [93.1, 79.8], [100.8, 74.9], [49, 17.5]]
const CLEARINGS := [[60, 17, 5], [92, 30, 5], [103, 58, 4.5], [88, 89, 5], [60, 99, 4.5], [32, 89, 5], [17, 58, 4.5], [28, 30, 5]]
const SPAWN := [60, 66.4]
## Ruined chapel: rect (49,42)-(71,58). Wall runs [x0, y0, x1, y1]; door gaps N 58-62, E 51-55, S 60-64, W 42-49.
const CHAPEL_RECT := [49, 42, 22, 16]
const CHAPEL_WALLS := [[49, 42, 58, 42], [62, 42, 71, 42], [71, 42, 71, 51], [71, 55, 71, 58], [71, 58, 64, 58], [60, 58, 49, 58], [49, 58, 49, 49]]
const CHAPEL_WALL_T := 1.8
const CHAPEL_TOWER := [71, 42, 2.6]

## Minimal SVG path parser: absolute M / C / Z only (all this layout uses).
static func flatten(d: String, steps: int, closed: bool) -> PackedVector2Array:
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

static func world(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p - Vector2(60, 60))
	return out

## Spoke i as a dense polyline in SVG coordinates (ring end first).
static func spoke_line(i: int) -> PackedVector2Array:
	return flatten(SPOKES[i], 24, false)

## Point and unit tangent at fraction t of a polyline's length: [Vector2 pos, Vector2 dir].
static func along(line: PackedVector2Array, t: float) -> Array:
	var total := 0.0
	for k in line.size() - 1:
		total += line[k].distance_to(line[k + 1])
	var want := total * t
	for k in line.size() - 1:
		var seg := line[k].distance_to(line[k + 1])
		if want <= seg or k == line.size() - 2:
			var d := (line[k + 1] - line[k]) / maxf(seg, 0.0001)
			return [line[k] + d * minf(want, seg), d]
		want -= seg
	return [line[0], Vector2.RIGHT]

## Ruin arches over the four cardinal spokes: [centre (svg), road direction (unit)].
static func arches() -> Array:
	var out := []
	for i in [0, 2, 4, 6]:
		out.append(along(spoke_line(i), 0.5))
	return out

## Tall lanterns (SVG coords): one beside each spoke mouth, alternating sides, plus the chapel's south door.
static func lamps() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 8:
		var a := along(spoke_line(i), 0.0)
		var p: Vector2 = a[0]
		var d: Vector2 = a[1]
		var side := 1.0 if i % 2 == 0 else -1.0
		out.append(p + d * 3.0 + Vector2(-d.y, d.x) * 2.5 * side)
	out.append(Vector2(58.0, 60.0))
	out.append(Vector2(66.0, 60.0))
	return out

## Short lanterns beside every crypt door (decor, no collision): world-space pairs in SVG coords.
static func crypt_lanterns() -> PackedVector2Array:
	var out := PackedVector2Array()
	for c in CRYPTS:
		var a := deg_to_rad(c[2])
		for sx in [-3.2, 3.2]:
			out.append(Vector2(c[0], c[1]) + Vector2(sx, 2.7).rotated(a))
	return out
