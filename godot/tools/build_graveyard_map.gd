extends SceneTree
## Bakes content/maps/graveyard.tres from the approved layout G1 "Chapel hub"
## (art/concepts/environment/graveyard_layouts.html), via content/graveyard_layout.gd.
## Run: godot --headless --path godot --script res://tools/build_graveyard_map.gd
## Fog pockets and open-grave mud go into MapDef.water (slow 70%, same mechanism as the park's water).

const OUT := "res://content/maps/graveyard.tres"
const STONE_R := [0.6, 0.75, 0.85]       # small marker, arched slab, ringed cross
## Keep every Nth tombstone of the layout (2 = every other one, which opens an alley between the stones). With all 84
## the skilled bot died at ~12 min in 4 of 5 runs against 1 of 5 on the park: the dense stone rows left no room to
## sidestep hexer beams and mortars (see docs/DECISIONS.md, "Graveyard difficulty"). Same layout, same look, half the snags.
const STONE_KEEP_EVERY := 3
const TREE_L_R := 1.6
const TREE_M_R := 1.0
const MIN_GAP := 8.5                     # chests / shrines / curse shrines / spawn keep this far apart
const SPOT_CLEAR := 1.8                  # body clearance around a spot

# World-space (x, z) spots: chests first (8 at the clearings pulled 45% of the radius toward the chapel, 2 on routes),
# then shrines and curse shrines. Each is nudged to the nearest valid location (walkable, off blockers and slow zones,
# MIN_GAP from every earlier spot and the spawn).
const CHEST_ROUTE := [[-15.0, -22.0], [17.0, 18.0]]
const SHRINES := [[-22.0, -26.0], [20.0, -24.0], [34.0, 12.0], [14.0, 30.0], [-14.0, 32.0], [-36.0, -12.0]]
const CURSES := [[-12.0, -44.0], [44.0, -14.0], [-44.0, 14.0]]

func _init() -> void:
	var def := MapDef.new()
	def.display_name = "Graveyard"
	def.boundary = GraveyardLayout.world(GraveyardLayout.flatten(GraveyardLayout.BOUNDARY, 14, true))
	def.walk_inset = 2.0
	for f in GraveyardLayout.FOGS:
		def.water.append(GraveyardLayout.world(GraveyardLayout.flatten(f, 14, true)))
		def.water_names.append("fog")
	def.water_slow = 0.7
	for c in GraveyardLayout.CLEARINGS:
		def.clearings.append(Vector3(c[0] - 60, c[1] - 60, c[2]))
	def.spawn = Vector2(GraveyardLayout.SPAWN[0] - 60, GraveyardLayout.SPAWN[1] - 60)
	def.decor_seed = 7331

	var dropped := 0
	# Tombstones: size comes from a stable hash of the index (the layout art draws them all the same).
	for i in GraveyardLayout.STONES.size():
		var s: Array = GraveyardLayout.STONES[i]
		var size := stone_size(i)
		var c := Vector3(s[0] - 60, s[1] - 60, STONE_R[size])
		if i % STONE_KEEP_EVERY != 0:
			dropped += 1
		elif _clear_of_clearings(def, c):
			def.circle_blockers.append(c)
			def.circle_kinds.append(["stone_s", "stone_m", "stone_l"][size])
		else:
			dropped += 1
	for t in GraveyardLayout.TREES_L:
		def.circle_blockers.append(Vector3(t[0] - 60, t[1] - 60, TREE_L_R))
		def.circle_kinds.append("tree_l")
	for t in GraveyardLayout.TREES_M:
		def.circle_blockers.append(Vector3(t[0] - 60, t[1] - 60, TREE_M_R))
		def.circle_kinds.append("tree_m")
	# Chapel tower + lanterns + arch piers.
	var tw: Array = GraveyardLayout.CHAPEL_TOWER
	def.circle_blockers.append(Vector3(tw[0] - 60, tw[1] - 60, tw[2]))
	def.circle_kinds.append("tower")
	for p in GraveyardLayout.lamps():
		def.circle_blockers.append(Vector3(p.x - 60, p.y - 60, 0.3))
		def.circle_kinds.append("lamp")
	for a in GraveyardLayout.arches():
		var c: Vector2 = a[0]
		var d: Vector2 = a[1]
		for side in [-1.0, 1.0]:
			var q: Vector2 = c + Vector2(-d.y, d.x) * 2.0 * side
			def.circle_blockers.append(Vector3(q.x - 60, q.y - 60, 0.7))
			def.circle_kinds.append("pier")
	# Crypts (oriented boxes) and chapel wall runs.
	for c in GraveyardLayout.CRYPTS:
		def.box_centers.append(Vector2(c[0] - 60, c[1] - 60))
		def.box_halves.append(Vector2(2.6, 1.9))
		def.box_angles.append(deg_to_rad(c[2]))
		def.box_kinds.append("crypt")
	for w in GraveyardLayout.CHAPEL_WALLS:
		var a := Vector2(w[0], w[1])
		var b := Vector2(w[2], w[3])
		def.box_centers.append((a + b) * 0.5 - Vector2(60, 60))
		def.box_halves.append(Vector2(a.distance_to(b) * 0.5, GraveyardLayout.CHAPEL_WALL_T * 0.5))
		def.box_angles.append((b - a).angle())
		def.box_kinds.append("chapel_wall")

	_place_spots(def)

	DirAccess.make_dir_recursive_absolute("res://content/maps")
	def.boss = load("res://content/enemies/hollow_sexton.tres")   # the graveyard's own final boss
	var err := ResourceSaver.save(def, OUT)
	print("GRAVEYARD MAP saved err=%d boundary=%d fog=%d circles=%d boxes=%d clearings=%d (stones dropped near clearings: %d)" % [
		err, def.boundary.size(), def.water.size(), def.circle_blockers.size(), def.box_centers.size(),
		def.clearings.size(), dropped])
	print("chests=%d shrines=%d curses=%d spawn=%s" % [def.chest_spots.size(), def.shrine_spots.size(), def.curse_spots.size(), def.spawn])
	_report(def)
	quit(err)

static func stone_size(i: int) -> int:
	var h := fposmod(sin(i * 12.9898 + 3.7) * 43758.5453, 1.0)
	return 0 if h < 0.38 else (1 if h < 0.8 else 2)

func _clear_of_clearings(def: MapDef, c: Vector3) -> bool:
	for cl in def.clearings:
		if Vector2(c.x, c.y).distance_to(Vector2(cl.x, cl.y)) < cl.z + c.z + 0.3:
			return false
	return true

# --- spots ---------------------------------------------------------------------------------------

func _place_spots(def: MapDef) -> void:
	var col := MapCollision.new(def)
	var placed: Array[Vector2] = [def.spawn]
	var centre := Vector2(0, -8)
	for c in def.clearings:
		var cp := Vector2(c.x, c.y)
		var want := cp + (centre - cp).normalized() * c.z * 0.45
		def.chest_spots.append(_nudge(col, def, want, placed))
	for w in CHEST_ROUTE:
		def.chest_spots.append(_nudge(col, def, Vector2(w[0], w[1]), placed))
	for w in SHRINES:
		def.shrine_spots.append(_nudge(col, def, Vector2(w[0], w[1]), placed))
	for w in CURSES:
		def.curse_spots.append(_nudge(col, def, Vector2(w[0], w[1]), placed))
	# Summoning altars (tools/place_altars.gd): 5 elite altars, 2 champion altars.
	def.altar_spots = PackedVector2Array([Vector2(40, 32), Vector2(-39, 31), Vector2(-3, -25), Vector2(24, -8), Vector2(-6, 30)])
	def.champion_altar_spots = PackedVector2Array([Vector2(-37, -39), Vector2(36, -38)])

func _nudge(col: MapCollision, def: MapDef, want: Vector2, placed: Array[Vector2]) -> Vector2:
	var best := want
	for ring in range(0, 40):
		var r := ring * 0.5
		var steps := 1 if ring == 0 else 6 + ring * 2
		for k in steps:
			var p := want + Vector2.from_angle(TAU * k / steps) * r
			if _spot_ok(col, def, p, placed):
				placed.append(p)
				return Vector2(snappedf(p.x, 0.1), snappedf(p.y, 0.1))
	push_error("no valid spot near %s" % want)
	placed.append(best)
	return best

func _spot_ok(col: MapCollision, def: MapDef, p: Vector2, placed: Array[Vector2]) -> bool:
	if not col.spawn_ok(p, SPOT_CLEAR):
		return false
	for o in [Vector2.ZERO, Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2), Vector2(1.4, 1.4), Vector2(-1.4, 1.4), Vector2(1.4, -1.4), Vector2(-1.4, -1.4)]:
		if col.in_water(p + o):
			return false
	for q in placed:
		if p.distance_to(q) < MIN_GAP:
			return false
	return true

func _report(def: MapDef) -> void:
	var all: Array[Vector2] = [def.spawn]
	all.append_array(def.chest_spots)
	all.append_array(def.shrine_spots)
	all.append_array(def.curse_spots)
	var min_d := 999.0
	for i in all.size():
		for j in range(i + 1, all.size()):
			min_d = minf(min_d, all[i].distance_to(all[j]))
	print("chest_spots=", def.chest_spots)
	print("shrine_spots=", def.shrine_spots)
	print("curse_spots=", def.curse_spots)
	print("min pairwise distance (incl. spawn) = %.2f" % min_d)
	var col := MapCollision.for_def(def)
	var bad := 0
	for p in all:
		if not col.spawn_ok(p, 1.5) or col.in_water(p):
			bad += 1
	for c in def.clearings:
		var cp := Vector2(c.x, c.y)
		for k in 16:
			if not col.spawn_ok(cp + Vector2.from_angle(TAU * k / 16) * c.z * 0.9, 0.3):
				bad += 1
				print("clearing blocked near ", cp)
				break
	print("invalid spots / blocked clearings: %d" % bad)
