# Graveyard (map 2): wiring (APPLIED 2026-12-16: Sim.map_id / Sim.MAP_PATHS, Arena picks the node, map pick screen and co-op sync; see DECISIONS.md)

The Graveyard is fully built and previewable on its own (`godot/scenes/graveyard_preview.tscn`). Nothing in `core/`,
`scenes/main.gd`, `scenes/arena.gd` or `scenes/ui` was touched. To make it playable, apply the diffs below once the
networking work on those files has landed.

New files: `content/graveyard_layout.gd`, `content/maps/graveyard.tres`, `tools/build_graveyard_map.gd`,
`scenes/graveyard_map.gd`, `scenes/graveyard_props.gd`, `scenes/graveyard_ground.gdshader`, `scenes/fog_pocket.gdshader`,
`scenes/graveyard_preview.gd/.tscn`.

Rebuild the map after changing the layout: `godot --headless --path godot --script res://tools/build_graveyard_map.gd`.

## 1. core/sim.gd: choose the map by id

The map path is a const today. Proposed (the id must be the same on every peer, so put it in the lobby/run-start data):

```diff
-const MAP_PATH := "res://content/maps/park.tres"
+const MAP_PATHS := {
+	"park": "res://content/maps/park.tres",
+	"graveyard": "res://content/maps/graveyard.tres",
+}
+## Set by the menu / lobby before start_run(); identical on all peers in co-op.
+var map_id := "park"
```
```diff
-	map = MapCollision.for_def(load(MAP_PATH) as MapDef)
+	map = MapCollision.for_def(load(MAP_PATHS[map_id]) as MapDef)
```

Everything else in the sim already reads `map.def` (spawn, clearings, chest/shrine/curse spots, water slow), so no other
core change is needed. The fog pockets and open-grave mud are `def.water` polygons (names "fog"), so the existing 70%
slow, enemy slow and `in_water` queries work unchanged.

## 2. scenes/arena.gd: instantiate the right map node

`GraveyardMap` has the same contract as `ParkMap` (reads `Sim.map` in `_ready`, F3 / `--debug-map` overlay).

```diff
-var park: ParkMap
+var park: Node3D
```
```diff
-	park = ParkMap.new()
-	park.name = "ParkMap"
+	park = GraveyardMap.new() if Sim.map_id == "graveyard" else ParkMap.new()
+	park.name = "GraveyardMap" if Sim.map_id == "graveyard" else "ParkMap"
 	add_child(park)
```

Anything else that used `arena.park` as a `ParkMap` type needs `Node3D` (a grep found only arena.gd itself).
`scenes/ui/menu/main_menu.gd` keeps using `ParkMap` for its backdrop; a map picker there should set `Sim.map_id`.

The arena environment is already the Grounded look (`LookPresets.apply(self, "grounded")`), which is what the preview
uses, so no environment change is required. Optional: a `"graveyard"` look with a slightly cooler sun
(`color Color(0.86, 0.88, 1.0)`) would push the twilight mood; not needed for readability.

## 3. Enemy readability (checked, no change required)

Checked in `shots/graveyard_play.png` / `graveyard_fog.png`: the ground is teal (`#386561` family), the cobble is a
light grey-lilac with dark joints, and the mud under the fog is a warm dark brown, so the mauve / purple enemies keep
value contrast against all three. If playtesting on the real wave mix shows purple-on-purple loss, for example the
darker purple elites next to stone, the proposed fix is a per-map rim tint:

```gdscript
# content/map_def.gd
@export var enemy_rim := Color(0, 0, 0, 0)        # a == 0: off
@export var enemy_rim_strength := 0.0
```
and in the enemy renderer, when creating the non-elite material, `set_shader_parameter("rim_color", def.enemy_rim)` and
`rim_strength` (model_vc.gdshader already has both uniforms; elites use them for the pink rim). Suggested Graveyard
values: pale warm `Color("#FFD9A0")`, strength 0.25, so it does not clash with elite pink or spell cyan.

## 4. Known gaps for the map picker / polish

- No wading splash or wake FX in the fog (ParkMap has these for water). A low mist-puff burst on enter/exit would be the
  equivalent; not built.
- `hazard_renderer.gd` still uses `ParkProps.boulder()` for the Brute King rocks; fine on the Graveyard, or swap for a
  `GraveyardProps.rubble()`-based mesh.
- Map selection UI and the co-op sync of `map_id` are not included.
