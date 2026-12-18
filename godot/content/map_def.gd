class_name MapDef
extends Resource
## Static description of one map (sim side, data only). All coordinates are world units on the
## ground plane: Vector2(x, z), map centred on the origin. Built by tools/build_park_map.gd.
## Collision queries live in core/map_collision.gd; visuals in scenes/park_map.gd.

@export var display_name := "Park"
## Outer lawn outline (closed, no repeated end point). The walkable area is this polygon
## inset by `walk_inset` (the dense treeline eats the rim).
@export var boundary := PackedVector2Array()
@export var walk_inset := 2.0
## Water polygons (river, stream, pond thickened from their centre paths). Slow, but walkable.
@export var water: Array[PackedVector2Array] = []
@export var water_names := PackedStringArray()   # "river" | "stream" | "pond", parallel to `water`
@export var water_slow := 0.7                     # speed multiplier while wading
## Bridges: oriented rects that cancel the water slow. angle is a rotation (radians) of the
## rect about its centre in (x, z) coordinates; size is the full (x, z) extent before rotating.
@export var bridge_centers := PackedVector2Array()
@export var bridge_sizes := PackedVector2Array()
@export var bridge_angles := PackedFloat32Array()
## Circle blockers: (x, z, radius). kinds: "clump" (tree grove), "boulder", "lamp".
@export var circle_blockers := PackedVector3Array()
@export var circle_kinds := PackedStringArray()
## Box blockers (oriented): centre, half extents, rotation (radians). kinds: "outcrop", "bench".
@export var box_centers := PackedVector2Array()
@export var box_halves := PackedVector2Array()
@export var box_angles := PackedFloat32Array()
@export var box_kinds := PackedStringArray()
## Event clearings (x, z, radius): kept flat and open, drawn only in the F3 overlay.
@export var clearings := PackedVector3Array()
## Decoration only (no collision): small rocks standing in the water (x, z, radius).
@export var island_rocks := PackedVector3Array()
@export var spawn := Vector2.ZERO
@export var decor_seed := 1234
## Gold-cost chest spots (x, z): at the event clearings and along the routes between them.
@export var chest_spots := PackedVector2Array()
## Charge shrines (x, z): stand in the circle, pick 1 of 3 permanent buffs. Kept clear of chests, water and blockers.
@export var shrine_spots := PackedVector2Array()
## Curse shrines (x, z): dark obelisks. A short hold gives a reward and one permanent curse stack.
@export var curse_spots := PackedVector2Array()

## Damage scale on enemy projectiles, telegraphed attacks and ground zones on this map (contact damage and the claimed-ground strike
## are not scaled). Per-map balance knob: the graveyard's fog and mist make its ranged enemies harder to read.
@export var ranged_damage_mult := 1.0

## Team objectives must be found (HUD and co-op pass, 2026-12-18): this long after an objective appears, a player has to reach it
## (nothing on the screen points to it until then) or it fades. The task's own timer starts when a player arrives. About 90 s on the
## small maps; the big maps (4x the area) set 180 s in their resource / build tool.
@export var objective_search_s := 90.0

## Summoning altars (2026-12-18, core/altar_manager.gd): stand in the ring to summon an elite (altar_spots) or a champion
## mini-boss (champion_altar_spots). Open ground, clear of chests / shrines / water / blockers (tools/place_altars.gd picks
## them). Big maps just fill these two arrays; empty = no altars on that map.
@export var altar_spots := PackedVector2Array()
@export var champion_altar_spots := PackedVector2Array()

## The final boss of this map; null = whatever the wave table schedules (the park's Brute King).
@export var boss: EnemyDef

## --- Big maps (2026-12-17): extra layout data, all optional (empty on a small map) -----------------------------
## Dry zones: polygons that cancel the slow bit (stepping stones, piers, bog islands, causeways). Applied after water.
@export var dry_zones: Array[PackedVector2Array] = []
## Roads / causeways / piers as centre lines with a width and a kind ("road" | "causeway" | "pier" | "path").
@export var roads: Array[PackedVector2Array] = []
@export var road_widths := PackedFloat32Array()
@export var road_kinds := PackedStringArray()
## District ground tints (flat translucent overlays) with a name that keys the decor scatter ("pines", "meadow", ...).
@export var tints: Array[PackedVector2Array] = []
@export var tint_colors := PackedColorArray()
@export var tint_names := PackedStringArray()
## Decoration-only props: kind + 4 floats each (x, z, yaw, scale).
@export var prop_kinds := PackedStringArray()
@export var prop_xf := PackedFloat32Array()
## Fixed boss arena (x, z, radius). radius 0 = none: the boss then spawns on a ring around the players as before.
@export var boss_arena := Vector3.ZERO
## Names + centres of the districts (map labels, debug overlay, bot / shot tools).
@export var district_names := PackedStringArray()
@export var district_centers := PackedVector2Array()
## Map chest price growth per chest bought; negative = use ProgressionConfig.map_chest_growth (small maps).
@export var chest_growth := -1.0
