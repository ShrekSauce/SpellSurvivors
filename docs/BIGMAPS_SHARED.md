# Big maps: shared pieces (2026-12-17)

Hidden maps `park_big` (Valley Run, park owner) and `graveyard_big` (Fogmoor Crossing, graveyard owner). They are in
`Sim.MAP_PATHS` but NOT in the map-select list (`scenes/ui/menu/map_select.gd` MAPS) until the switch below. The small maps
`park` / `graveyard` are unchanged. Run a hidden map: `godot --path godot -- --map=park_big` (any run/shot/bot flag works).

## World frame
Today's heart stays at world (0,0) (park: sketch (84,166); graveyard: sketch (160,84)); the new area extends around it, so
world bounds are not centred. `MapCollision.arena_half` is derived from the boundary (max |coord| + 2), so the sim hash,
projectile culling, wave limits and net int16 centimetres (+-327 u) just follow. Camera clamp uses `bounds`, unchanged.

## What a big map's `.tres` (MapDef) must provide
Existing fields as before (boundary, walk_inset, water + water_names, water_slow, bridge_*, circle_blockers/kinds,
box_*/kinds, clearings (pads), chest_spots, shrine_spots, curse_spots, spawn, decor_seed, boss). New optional fields:
- `boss_arena := Vector3(x, z, r)`; r > 0 marks the map as big. r >= 15 (30 u of open ground; clear blockers inside).
  The boss then spawns there (`WaveDirector._spawn_boss`), `BossBeacon` (scenes/boss_beacon.gd, added by arena.gd) draws the
  red column + ring + screen-edge arrow. Also switches camera overview and `MapKit.is_big`.
- `dry_zones: Array[PackedVector2Array]`: polygons cancelling the slow bit (causeways, islands, piers, stepping stones).
  `MapCollision` fills water first, then clears dry zones. Fog/bog/mud = polygons in `water` (slow 70% for players AND enemies).
- `roads` (+ `road_widths`, `road_kinds`: "road"|"causeway"|"pier"|"path"|"ring"): centre lines, visual only.
- `tints` (+ `tint_colors`, `tint_names`): translucent district ground overlays; `prop_kinds` + `prop_xf` (x,z,yaw,scale x4):
  decoration-only props; `district_names`/`district_centers`.
- `chest_growth`: map chest price growth per purchase (>= 0 overrides ProgressionConfig.map_chest_growth, -1 = use it). Big maps: 0.09.
- Spawn needs a clear 12 u disc: `MapBuildUtil.find_clear(col, want, 12.0)`.
Counts per big map: 25 chests, 12 shrines, 6 curse shrines, 16 pads. Blocker density ~ today's per area; lanes >= 8 u at chokepoints
(widen the sketch's 5 u causeways); enemies have no pathfinding, keep blockers convex.

## Bake tools
- `godot/tools/extract_big_layout.py` pulls the picked panels out of the sketch HTML into `godot/tools/data/big_park.json` and
  `big_graveyard.json` (sketch units; subtract the heart's sketch position). Both JSONs are already generated.
- `godot/tools/map_build_util.gd` (`MapBuildUtil`): flat() path -> polyline (minus org), resample, thicken, ellipse/circle,
  `box_chain` (oriented-box chains for hedges/fences/cliffs), `nudge` spot placement, `find_clear`, `clear_blockers`.
- Park: `tools/build_park_big_map.gd` -> `content/maps/park_big.tres` (`godot --headless --path godot --script res://tools/build_park_big_map.gd`).
  Graveyard: write `tools/build_graveyard_big_map.gd` -> `content/maps/graveyard_big.tres` (copy build_graveyard_map.gd; keep its tombstone
  thinning for the old heart; heart blockers/chests/shrines are the old ones at world 0,0).
After adding a `class_name` file run `godot --headless --path godot --import` once.

## Presentation
- `scenes/map_kit.gd` (`MapKit`): `flush_chunked(parent, inst, decor_kinds, low_thin)` replaces `_flush_instances` for big maps:
  one MultiMeshInstance3D per (kind, 56 u chunk) with a tight AABB (frustum culled) and a visibility range for decor kinds
  (skipped with `--overview`). `inst` is the same registry the maps already use (kind -> {mesh, mat, xf, tint, shadow}).
  Also `strip_mesh(lines, widths, y)` (road/causeway ribbons, open or closed) and `poly_mesh`.
- `scenes/big_props.gd` (`BigProps`): new low-poly meshes. Park: pine_grove, hedge_seg, stall, crate, wheel_frame/rotor, pier,
  standing_stone, stepping_stone, tower_ruin, reeds, flower_bed. Graveyard (ALREADY WRITTEN, take over/adjust): bell_tower, bell_glow,
  obelisk, orchard_tree, rose_hedge, cliff_seg, ossuary_pit, bone_pile, causeway_post, island_stone. Segment props are 1 u long along local X
  (scale X per instance). Tall props use `OcclusionFade.prop_material` (dithered fade) like the originals.
- `ParkMap` is made data-driven (big branches only when the def has the new fields). `GraveyardMap` is untouched by me:
  the graveyard owner adds the same data-driven branches (roads via `strip_mesh`, bog/fog from `water`, islands/causeways from
  `dry_zones` drawn ABOVE the fog sheet, `MapKit.flush_chunked`). arena.gd already picks `GraveyardMap` for ids starting with "graveyard".
- Shared edits I made outside the park files: `core/sim.gd` (MAP_PATHS, chest growth), `core/wave_director.gd` (`_spawn_boss`),
  `core/map_collision.gd` (dry zones), `content/map_def.gd` (fields), `scenes/arena.gd`, `scenes/camera_rig.gd` (overview fits big maps).

## Map select (done 2026-12-18)
`park_big` ("Valley Run") and `graveyard_big` ("Fogmoor Crossing") are cards 3 and 4 in `scenes/ui/menu/map_select.gd` (small BIG tag, thumbnails `assets/maps/*_big_thumb.png`); the small maps stay cards 1 and 2. The menu backdrop and intro still force `"park"`. `core/audio.gd` `MAP_TRACKS` has the big ids. See DECISIONS.md "Big maps".
