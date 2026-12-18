class_name GraveyardBigLayout
extends RefCounted
## Layout C "Fogmoor Crossing" of art/concepts/environment/big_graveyard_layouts.html (the big graveyard, hidden map
## `graveyard_big`), as sketch units (1 unit = 1 game unit). World = sketch - ORG: today's graveyard heart (layout G1)
## sits at world (0,0) in the NE corner, so everything the heart owns (ring road, chapel, tomb blocks, its 10 chests /
## 6 shrines / 3 curse shrines / 8 pads, fog pockets) is the existing graveyard.tres content. Data extracted with
## tools/extract_big_layout.py (tools/data/big_graveyard.json); shapes the sketch only suggests (hedge spirals, yard
## fence, islands) are widened here because the walk speed gives no dash: chokepoints are >= 8 u.
## Shared by tools/build_graveyard_big_map.gd (bakes content/maps/graveyard_big.tres) and scenes/graveyard_big_map.gd.

const ORG := Vector2(160, 84)

const OUTLINE := "M34.0,62.0 C42.0,52.3 55.0,41.0 68.0,34.0 C81.0,27.0 96.7,23.7 112.0,20.0 C127.3,16.3 144.7,12.0 160.0,12.0 C175.3,12.0 192.7,13.0 204.0,20.0 C215.3,27.0 223.7,40.7 228.0,54.0 C232.3,67.3 231.0,86.3 230.0,100.0 C229.0,113.7 222.3,123.3 222.0,136.0 C221.7,148.7 230.0,163.3 228.0,176.0 C226.0,188.7 219.3,203.0 210.0,212.0 C200.7,221.0 185.7,227.7 172.0,230.0 C158.3,232.3 141.7,225.3 128.0,226.0 C114.3,226.7 103.7,235.3 90.0,234.0 C76.3,232.7 57.7,226.7 46.0,218.0 C34.3,209.3 25.0,195.7 20.0,182.0 C15.0,168.3 16.0,151.0 16.0,136.0 C16.0,121.0 17.0,104.3 20.0,92.0 C23.0,79.7 26.0,71.7 34.0,62.0Z"

## Fogmoor bog polygon (slow zone, fog + mud): islands and causeways are dry zones cut out of it.
const BOG := "M24.0,156.0 C26.0,147.7 37.7,137.7 48.0,134.0 C58.3,130.3 76.3,131.0 86.0,134.0 C95.7,137.0 98.7,146.0 106.0,152.0 C113.3,158.0 122.7,164.0 130.0,170.0 C137.3,176.0 148.7,182.0 150.0,188.0 C151.3,194.0 145.7,205.3 138.0,206.0 C130.3,206.7 115.3,195.0 104.0,192.0 C92.7,189.0 81.3,189.3 70.0,188.0 C58.7,186.7 43.7,189.3 36.0,184.0 C28.3,178.7 22.0,164.3 24.0,156.0Z"

## District ground tints [name, path, colour, alpha].
const TINTS := [
	["hill", "M36.0,62.0 C43.0,53.7 56.7,39.3 68.0,34.0 C79.3,28.7 98.7,25.7 104.0,30.0 C109.3,34.3 103.3,49.7 100.0,60.0 C96.7,70.3 92.7,86.0 84.0,92.0 C75.3,98.0 57.7,97.3 48.0,96.0 C38.3,94.7 28.0,89.7 26.0,84.0 C24.0,78.3 29.0,70.3 36.0,62.0Z", "#3a4a45", 0.32],
	["overlook", "M18.0,98.0 C22.3,90.3 37.7,90.3 44.0,94.0 C50.3,97.7 56.7,111.3 56.0,120.0 C55.3,128.7 46.3,142.7 40.0,146.0 C33.7,149.3 21.7,148.0 18.0,140.0 C14.3,132.0 13.7,105.7 18.0,98.0Z", "#9891B5", 0.2],
	["yard", "M100.0,196.0 C109.0,191.7 137.7,188.3 150.0,190.0 C162.3,191.7 172.3,200.0 174.0,206.0 C175.7,212.0 168.7,222.3 160.0,226.0 C151.3,229.7 132.7,229.7 122.0,228.0 C111.3,226.3 99.7,221.3 96.0,216.0 C92.3,210.7 91.0,200.3 100.0,196.0Z", "#a89a80", 0.22],
	["rose", "M176.0,150.0 C182.7,141.7 197.3,141.7 206.0,146.0 C214.7,150.3 226.7,165.3 228.0,176.0 C229.3,186.7 221.3,202.3 214.0,210.0 C206.7,217.7 192.0,224.3 184.0,222.0 C176.0,219.7 167.3,208.0 166.0,196.0 C164.7,184.0 169.3,158.3 176.0,150.0Z", "#568579", 0.38],
]

## Bell Tower Hill contour rings: [cx, cy, rx, ry].
const CONTOURS := [[66, 60, 30, 22], [66, 60, 20, 15], [66, 60, 10, 8]]

## Roads (sketch centre lines) as [path, width, name]. Roads that run through the bog become raised causeways (width is
## replaced by CAUSEWAY_W where they do).
const ROADS := [
	["M112.0,66.0 C108.7,66.7 98.0,70.7 92.0,70.0 C86.0,69.3 78.7,63.3 76.0,62.0", 2.8, "hill road"],
	["M60.0,92.0 C57.3,94.3 48.3,102.3 44.0,106.0 C39.7,109.7 35.7,112.7 34.0,114.0", 2.8, "overlook road"],
	["M106.0,60.0 C105.0,64.0 105.0,78.0 100.0,84.0 C95.0,90.0 80.0,94.0 76.0,96.0", 2.8, "hill spur"],
	["M196.0,128.0 C196.7,131.0 200.0,138.7 200.0,146.0 C200.0,153.3 196.7,167.7 196.0,172.0", 2.8, "east road"],
	["M166.0,204.0 C169.0,203.3 181.0,200.7 184.0,200.0", 2.8, "yard-rose road"],
	["M100.0,206.0 C97.7,206.0 88.3,206.0 86.0,206.0", 2.8, "pit road"],
	["M180.0,112.0 C182.7,114.7 193.3,125.3 196.0,128.0", 2.8, "heart-east road"],
	["M150.0,200.0 C152.7,200.7 163.3,203.3 166.0,204.0", 2.8, "yard east road"],
	["M60.0,100.0 C62.7,99.3 73.3,96.7 76.0,96.0", 2.8, "hill-overlook link"],
	["M118.0,128.0 C116.0,131.0 110.7,141.0 106.0,146.0 C101.3,151.0 96.7,155.7 90.0,158.0 C83.3,160.3 73.3,162.0 66.0,160.0 C58.7,158.0 49.3,148.3 46.0,146.0", 3.4, "causeway west"],
	["M156.0,140.0 C155.0,143.3 151.3,152.7 150.0,160.0 C148.7,167.3 150.0,177.7 148.0,184.0 C146.0,190.3 139.7,195.7 138.0,198.0", 3.4, "causeway south"],
	["M90.0,158.0 C88.3,161.0 83.0,170.3 80.0,176.0 C77.0,181.7 73.3,189.3 72.0,192.0", 3.4, "island spur"],
	["M138.0,198.0 C135.0,199.3 126.3,204.7 120.0,206.0 C113.7,207.3 103.3,206.0 100.0,206.0", 2.8, "yard-pit causeway"],
]
const ROAD_W := 4.6
const CAUSEWAY_W := 7.6
const CAUSEWAY_DRY := 8.8

## Islands [cx, cy, rx, ry]: the sketch ellipses x1.35 (an island must hold a crypt, a chest and a shrine 8.5 u apart).
const ISLANDS := [
	[84, 152, 14.6, 12.2],
	[118, 176, 13.0, 10.8],
	[54, 168, 13.0, 10.8],
]

## Cliff lines (west Overlook, east flank) [path, drawn width].
const CLIFFS := [
	["M20.0,96.0 C19.5,98.7 17.7,106.7 17.0,112.0 C16.3,117.3 16.0,123.0 16.0,128.0 C16.0,133.0 16.8,139.7 17.0,142.0", 1.2],
	["M224.0,128.0 C224.3,131.7 225.3,142.0 226.0,150.0 C226.7,158.0 227.7,171.7 228.0,176.0", 1.2],
]

## Objective pads (clearings) [cx, cy, r], sketch order: hill, hill SE, overlook, island 1, island 2, yard, rose, east.
const PADS := [[52.0, 60.0, 5.0], [88.0, 76.0, 4.5], [30.0, 120.0, 4.5], [84.0, 152.0, 4.5], [118.0, 176.0, 4.5], [126.0, 208.0, 5.0], [196.0, 170.0, 5.0], [176.0, 120.0, 4.5]]

const BOSS := [66, 206, 15]   # Ossuary Pit: arena centre + radius (sketch said 14; the pit needs >= 30 u of open flagstone)

const SPAWN := [164, 98]

const CHESTS_NEW := [[56.0, 52.0], [84.0, 68.0], [98.0, 50.0], [34.0, 126.0], [86.0, 152.0], [120.0, 174.0], [52.0, 170.0], [140.0, 206.0], [112.0, 214.0], [186.0, 170.0], [210.0, 188.0], [196.0, 200.0], [68.0, 194.0], [66.0, 216.0], [170.0, 122.0]]

const SHRINES_NEW := [[46.0, 80.0], [100.0, 96.0], [74.0, 162.0], [148.0, 180.0], [180.0, 200.0], [210.0, 156.0]]

const CURSES_NEW := [[54.0, 172.0], [116.0, 182.0], [30.0, 100.0]]

## Open grave pits [x, y, rot_deg] (decor on the bog mud).
const GRAVES := [[60.0, 160.0, 12.0], [54.0, 170.0, -8.0], [120.0, 186.0, 10.0], [100.0, 168.0, -20.0], [120.0, 210.0, -10.0], [130.0, 214.0, 6.0], [116.0, 216.0, 18.0]]

const GRAVEYARD_YARD := [104, 198, 148, 222]   # Gravedigger's Yard fence rectangle x0, y0, x1, y1

## Dead orchard on the Bell Tower Hill slope: two elliptical rows around the tower [rx, ry, from_deg, to_deg, spacing]
## (sketch angle, y down); the trees are generated by orchard() with >= 9 u lanes between the rows.
const ORCHARD_C := Vector2(66, 60)
const ORCHARD_ROWS := [[25.0, 19.0, 112.0, 300.0, 5.8], [14.0, 10.0, 112.0, 262.0, 5.2]]

## Stray dead trees (Overlook, south-west of the heart) [x, y, rot].
const DEAD_TREES := [[40.0, 80.0, 6.0], [116.0, 100.0, -10.0], [110.0, 40.0, 3.0], [100.0, 100.0, 12.0]]

## Tombstones of the existing sketch: [x, y, rot].
const TOMBS := [[99.1, 105.4, -11.0], [81.1, 95.0, -10.0], [93.4, 97.7, -10.0], [92.1, 101.3, -1.0], [88.6, 98.7, -7.0], [186.9, 150.3, -5.0], [191.5, 147.4, 6.0], [195.9, 149.8, 5.0]]

## Island crypts [x, y, rot_deg]: off the island centres (the pads / chests sit there) and off the causeways.
const CRYPTS := [[80, 142, -5], [118, 167, 6], [48, 162, 5]]
const BONES := [[60.0, 200.0, -5.0], [72.0, 202.0, 6.0], [64.0, 212.0, 5.0], [74.0, 212.0, -8.0], [58.0, 208.0, -1.0]]

## Extra tombstones so each new ward carries about ten stone / crypt blockers (the 84-stone graveyard was far too hard:
## every ward stays sparse and convex). [x, y, rot_deg] per ward.
const WARD_TOMBS := {
	"hill": [[78, 44, 5], [84, 50, -4], [80, 57, 3], [50, 45, -6], [44, 53, 4], [92, 62, 2]],
	"overlook": [[35, 102, 5], [40, 107, -4], [26, 130, 3], [31, 136, -3], [37, 141, 2]],
	"yard": [[112, 212, 4], [133, 219, -5], [141, 214, 3], [119, 220, -2]],
	"bog": [[62, 150, 4], [100, 150, -5], [100, 183, 6]],
}
## Lone large / medium dead trees filling the empty margins [x, y, big].
const MARGIN_TREES := [[28, 162, 1], [24, 178, 0], [34, 198, 1], [44, 210, 0], [96, 222, 0], [150, 224, 1], [170, 214, 0],
	[214, 206, 1], [222, 146, 0], [218, 100, 1], [206, 40, 0], [90, 36, 1], [112, 36, 0], [32, 76, 0], [70, 118, 0], [136, 150, 0]]

## Rose Garden: a double spiral of curved hedges around ROSE_C. Rings are [radius, from_deg, to_deg] (sketch angle, y down);
## the inner one opens east, the outer one west, and both carry extra 6-7 u gaps ([ring, angle_deg, half_width]).
const ROSE_C := Vector2(196, 184)
const ROSE_RINGS := [[8.0, 30.0, 330.0], [20.5, 200.0, 490.0]]
const ROSE_GAPS := [[0, 165.0, 4.2], [1, 300.0, 4.4], [1, 78.0, 4.4]]
const HEDGE_HALF := 1.1

## Gravedigger's Yard fence gaps [side 0 N / 1 E / 2 S / 3 W, along-edge coordinate, half width] (each >= 10 u wide).
const YARD_GAPS := [[0, 138.0, 5.0], [0, 114.0, 4.5], [1, 201.0, 5.0], [2, 126.0, 5.5], [3, 206.0, 5.0]]
const SHED := [116, 204, 0.12]          # x, y, yaw (rad)
const CART := [141, 217, -0.5]
const YARD_GRAVES := [[124, 218, 0.1], [131, 205, -0.15], [110, 220, 0.0]]
## Lanterns on the sketch (yard corners, bell tower hill).
const LAMPS := [[60, 64], [72, 64], [106, 200], [146, 200], [106, 220], [146, 220]]
const OBELISK := [29, 114]
const BELL := [66, 52]

# --- helpers (world frame = sketch - ORG) -------------------------------------------------------------------------

static func to_world(p: Vector2) -> Vector2:
	return p - ORG

static func path(d: String, closed := false, steps := 14) -> PackedVector2Array:
	var pts := GraveyardLayout.flatten(d, steps, closed)
	for i in pts.size():
		pts[i] -= ORG
	return pts

## World-space polyline of Rose Garden ring `i` (a circular arc, 36 samples per full turn).
static func rose_arc(i: int) -> PackedVector2Array:
	var r: Array = ROSE_RINGS[i]
	var a0 := deg_to_rad(float(r[1]))
	var a1 := deg_to_rad(float(r[2]))
	var n := maxi(8, int(ceil(absf(a1 - a0) / TAU * 48.0)))
	var out := PackedVector2Array()
	for k in n + 1:
		var a := lerpf(a0, a1, float(k) / n)
		out.append(ROSE_C - ORG + Vector2.from_angle(a) * float(r[0]))
	return out

## Gap markers on the rose rings: [world position, radius to skip hedge segments within] (radius = half width + 1.2).
static func rose_gaps() -> Array:
	var out := []
	for g in ROSE_GAPS:
		var r: Array = ROSE_RINGS[int(g[0])]
		out.append([ROSE_C - ORG + Vector2.from_angle(deg_to_rad(float(g[1]))) * float(r[0]), float(g[2]) + 1.2, int(g[0])])
	return out

## Gravedigger's Yard fence as open runs (world polylines) after cutting the gaps: each side is a straight edge of the
## rectangle, gaps are [side, coordinate along the edge, half width].
static func yard_runs() -> Array:
	var r := GRAVEYARD_YARD
	var x0 := float(r[0])
	var y0 := float(r[1])
	var x1 := float(r[2])
	var y1 := float(r[3])
	var edges := [[Vector2(x0, y0), Vector2(x1, y0)], [Vector2(x1, y0), Vector2(x1, y1)], [Vector2(x1, y1), Vector2(x0, y1)], [Vector2(x0, y1), Vector2(x0, y0)]]
	var runs := []
	for side in 4:
		var a: Vector2 = edges[side][0]
		var b: Vector2 = edges[side][1]
		var len := a.distance_to(b)
		var dir := (b - a) / len
		var cuts := []
		for g in YARD_GAPS:
			if int(g[0]) != side:
				continue
			# the along-edge coordinate is x on N / S edges and y on E / W edges, measured in the sketch frame
			var c := float(g[1])
			var t := (c - a.x) / dir.x if absf(dir.x) > 0.5 else (c - a.y) / dir.y
			cuts.append([t - float(g[2]), t + float(g[2])])
		cuts.sort_custom(func(p, q): return p[0] < q[0])
		var t0 := 0.0
		for c in cuts:
			if c[0] > t0 + 0.5:
				runs.append(PackedVector2Array([a + dir * t0 - ORG, a + dir * c[0] - ORG]))
			t0 = maxf(t0, c[1])
		if t0 < len - 0.5:
			runs.append(PackedVector2Array([a + dir * t0 - ORG, b - ORG]))
	return runs

## Orchard tree positions in the sketch frame: [x, y, rot_deg] along the elliptical rows (even arc-length spacing).
static func orchard() -> Array:
	var out := []
	for row in ORCHARD_ROWS:
		var rx: float = row[0]
		var ry: float = row[1]
		var a0 := deg_to_rad(float(row[2]))
		var a1 := deg_to_rad(float(row[3]))
		var len := 0.0
		var prev := Vector2(rx * cos(a0), ry * sin(a0))
		var steps := 200
		var pts := [[0.0, a0]]
		for k in range(1, steps + 1):
			var a := lerpf(a0, a1, float(k) / steps)
			var q := Vector2(rx * cos(a), ry * sin(a))
			len += prev.distance_to(q)
			prev = q
			pts.append([len, a])
		var n := int(len / float(row[4]))
		for i in n + 1:
			var want := len * float(i) / maxi(n, 1)
			var a := a0
			for pr in pts:
				if pr[0] >= want:
					a = pr[1]
					break
			var jit := fposmod(sin(i * 12.9898 + rx) * 43758.5, 1.0)
			out.append([ORCHARD_C.x + rx * cos(a) + (jit - 0.5) * 1.2, ORCHARD_C.y + ry * sin(a) + (fposmod(jit * 7.3, 1.0) - 0.5) * 1.2, (jit - 0.5) * 20.0])
	return out
