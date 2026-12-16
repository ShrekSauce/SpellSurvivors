# VFX library (wired as the `Vfx` autoload)

`vfx_library.gd` is the autoload `Vfx` (project.godot). The sim emits one-frame events (`Sim.bolt_cast`, `projectile_hit`,
`orbit_hit`, `nova_cast`, `enemy_died`, `xp_collected`, `player_leveled`, `player_dash` / `player_dash_end`, `enemy_proj_hit`,
`spell_gained`, `landing_slam`) and `scenes/vfx_director.gd` plays them (throttled). `spell_renderer` (bolt MultiMesh, orbit shards
and trails), `enemy_projectile_renderer` (orb MultiMesh), `pickup_renderer` (twinkles) and `player_view` (dash trail) use the
factories. Added since staging: `landing_slam` (replaces the park map's placeholder ring), a narrower mint level-up column and a
translucent blue frost ground for the nova. The sections below are the original staging notes (the "Wiring" table is now done).
Look at it standalone with:

    godot --path godot res://vfx/vfx_showcase.tscn -- [--fx=all|bolt|orbit|nova|death|levelup|dash] [--shot=shots/x.png] [--time=S] [--level=N]
    godot --path godot res://vfx/vfx_showcase.tscn -- --stress --shot=shots/vfx_stress.png     # 200 bolts, 80 orbs, 500 enemies, 20 bursts/s

Matched to `art/concepts/vfx/*.png` and `VFX_GUIDE.md` (hex values are the constants `COL_*` in `vfx_library.gd`).

## Files
- `vfx_library.gd` : the API. Do NOT give it a `class_name` (it will be the autoload `Vfx`). Add `Vfx="*res://vfx/vfx_library.gd"` to `[autoload]` when merging.
- `vfx_meshes.gd` : procedural flat-shaded meshes (crystal, wedge, spark, chunk, puff, wizard ghost, ribbon).
- `shaders/` : `bolt_mm` (player bolt, MultiMesh), `enemy_orb_mm` (hostile orb, MultiMesh), `facet` (toon facets for crystals/chunks/puffs/sparks),
  `glow_particle` (additive billboard: dot/star/flare/impact-star), `shockwave_ring`, `frost_ground`, `light_column`, `orbit_trail`, `ghost`.
- `vfx_showcase.tscn/.gd`, `run.sh` : test scene.

## API
    Vfx.play(name, pos, params)          # pooled one-shot. pos = sim Vector2 (ground) or world Vector3. Returns false if unknown name.
Params (all optional): `color`, `size`, `intensity`, `level` (1..N: +20% size, +20% brightness/particle count per level; level 5 = ~1.8x),
`dir` (sim Vector2, facing for muzzle/dash), `radius` (nova / ring radius in metres), `height`.
Pass `def.color` from the SpellDef as `color` so every spell keeps its own colour. Nova size comes only from `radius` (pass `def.radius_at(level)`).

One-shot names: `bolt_muzzle`, `bolt_hit`, `hit_tick`, `orbit_hit`, `orbit_seed`, `nova_cast`, `death_poof`, `xp_twinkle`, `xp_pickup`, `level_up`,
`dash_burst`, `dash_land`, `enemy_orb_burst`. Pools are built in `_ready` (and each warmed once off-screen); when a pool is full the oldest instance is recycled. No per-frame allocation.

Factories for things that live in a renderer:
- `Vfx.make_bolt_multimesh(cap)` / `make_enemy_orb_multimesh(cap)` -> MultiMeshInstance3D (colors + custom data enabled).
  Fill with `Vfx.write_bolt(buf, i, Vector3(x, h, y), dir2d, color, size, intensity, phase, tail_mul)` into a `PackedFloat32Array` of `count * Vfx.MM_STRIDE` (20) floats, assign `multimesh.buffer`, set `visible_instance_count`.
  `Vfx.bolt_level(level)` returns `{size, intensity, tail_mul}` for the level scaling. Orbs: size 0.5, intensity 1, color COL_ENEMY.
- `Vfx.make_orbit_shard(color, size)` -> Node3D (double-ended faceted crystal + halo). `make_orbit_trail(radius, color, arc, width, full_circle)` -> ribbon centred on the pivot; `trail.rotation.y = -angle`.
- `Vfx.make_dash_trail(color)` -> node with `set_active(bool)` / `set_dir(Vector2)`; parent it to the wizard view.

## Wiring (later)
Events the sim must emit (positions in sim space; emit on the host and replicate so clients play VFX locally. All are one-frame events, no state):

| event | args | played effect |
|---|---|---|
| `bolt_cast(pos, dir, spell_id, level)` | ProjectileManager.spawn | `bolt_muzzle` at `pos`, `dir`, color = def.color, level |
| `projectile_hit(pos, spell_id, level)` | enemy damaged by a bolt (incl. pierce) | `bolt_hit`, also `hit_tick` for non-bolt damage |
| `orbit_hit(pos, spell_id, level)` | SpellSystem._orbit damage_in_radius returns a hit | `orbit_hit` |
| `nova_cast(pos, radius, spell_id, level)` | SpellSystem._nova | `nova_cast` with `radius`, `color`, `level` |
| `enemy_died(pos, type_id, is_elite)` | already exists in Sim | `death_poof`, color = EnemyDef.color, size 1.4 if elite |
| `xp_collected(pos, amount, big)` | PickupManager | `xp_pickup` at the gem (swoosh to the player is not implemented; lerp the gem in pickup_renderer) |
| `level_up(player_id, pos)` | exists as `Sim.level_up` | `level_up` at the player (only on level gain) |
| `player_dash(player_id, pos, dir)` / `player_dash_end(player_id, pos)` | `_step_player` when `cmd.dash` starts/ends | `dash_burst` / `dash_land`; `trail.set_active` between |
| `enemy_proj_hit(pos)` | EnemyProjectileManager | `enemy_orb_burst` |
| `spell_gained(player_id, pos, spell_id)` | apply_card | `orbit_seed` at feet for orbit |

Per renderer:
- **spell_renderer.gd**: replace the sphere MultiMesh with `Vfx.make_bolt_multimesh()`; in `_draw_projectiles` call `write_bolt(...)` with `pos = (p.x, 1.0, p.y)`, `dir = vel[i]`, `color = def.color` (needs per-projectile spell id or level: add a `level` PackedInt32Array in ProjectileManager), `Vfx.bolt_level(level)`; keep `visible_instance_count`. Orbit: replace `_shard()` nodes with `Vfx.make_orbit_shard(def.color, def.radius_at(level))` and per spell one `make_orbit_trail(def.range, def.color, 1.0, 0.16)` per shard (`rotation.y = -angle`, position = player centre, y = 1) plus one `full_circle` trail. Nova: delete the torus ring pool, call `Vfx.play("nova_cast", ...)` from the `nova_cast` event instead of reading `nova_age`.
- **enemy_renderer.gd**: on `enemy_died` call `Vfx.play("death_poof", pos, {color = def.color})`; on non-lethal damage `Vfx.play("hit_tick", pos)` (throttle: at most ~30/s, e.g. skip if pos within 0.5 m of one played this frame). Frost tint is a renderer job: lerp the enemy colour toward `#B9A7C7`-ish blue-white (about 0.35) for 0.3 s after a nova hit (INSTANCE_CUSTOM or colour per instance).
- **enemy_projectile_renderer.gd**: replace both sphere MultiMeshes with `Vfx.make_enemy_orb_multimesh()` (one MM, no halo MM needed); `write_bolt(buf, i, Vector3(p.x, 0.9, p.y), vel, Vfx.COL_ENEMY, 0.5, 1.0, i * 0.37 % 1.0)`.
- **pickup_renderer.gd**: occasionally (random few per second) `Vfx.play("xp_twinkle", gem_pos)`; on collect `xp_pickup`.
- **player_view.gd**: `trail = Vfx.make_dash_trail(); add_child(trail)`, `trail.set_active(dashing)`, `trail.set_dir(move_dir)`; `level_up`/`dash_*` events.

## Performance (RTX 3090, 1280x720)
Stress (200 bolts + 80 orbs MultiMesh, 500 enemies, 20 bursts/s + a nova and level-up per second): ~410 fps average, 9.5 ms worst frame.
Culling guidance from the guide: drop `bolt_hit` chips, `hit_tick` and puffs first when many are active (`Vfx.active_count()`); lower `intensity` (< 0.6) to cut particle counts.

## Known gaps
- Pickup swoosh (gem flies to the wizard) and enemy frost tint are renderer-side, not in the library.
- Wizard/caster/enemy models are not part of this; the ghost afterimage is a generic hat+robe silhouette, not the real model (swap `Meshes.wizard_ghost()` for the final wizard mesh).
- Orb claw brackets and caster ember gather (sheet 07, frames 0-180 ms) are not separate effects; only the in-flight orb and the impact are.
- Hit "ground marks" are simple rings. Level 5 "extra facets" is approximated by more particles + size/brightness.
- Bloom is the environment glow from arena.gd; the effects assume it is on.

## Added with the wizard kits
Effects: `fire_blast` (radius = blast radius), `fire_pool` (radius, plays ~2 s), `thorn_spike`. Lightning links are not pooled slots but a
beam pool: `Vfx.play_beam(from: Vector2, to: Vector2, {color, height, dur, intensity})` (zig-zag ribbons, `arc_beam.gdshader`).
Palette: `COL_FIRE`, `COL_SHOCK`, `COL_THORN`. Sim events: `fireball_cast`, `fireball_land`, `chain_arc`, `thorn_cast`, `thorn_spike`, `echo_cast`,
`burn_spread` (all played by `scenes/vfx_director.gd`). Lobbed fireballs are drawn by `spell_renderer` on the bolt MultiMesh; enemy status tints
(burn orange, chill cyan, shock yellow, root green) come from the instance colour RGB in `enemy_renderer`.

## Added with fusions and evolutions
Effects: `zone_pool` (tinted lingering ground zone; pass `dur` and `radius`; mist, frost field, ice patches), `strike` (sky lightning column on one spot), `fused_burst` (gold column, three rings, crystals; tint with the spell colour), `evolve_burst` (prismatic version). `fire_pool.gdshader` got a `warm` uniform (0 = tint only). Sim event `fx_event(name, pos, dir, size, time, spell_id, level)` with names `zone_mist | zone_frost | zone_ice | vine_fire | strike | star | shock | storm_pop | eclipse | choir_pulse`, played by `VfxDirector._on_fx_event`; `spell_fused` / `spell_evolved` play the two bursts.


## Added with loot and juice (phase 3 / 7)
No new library effects: `scenes/vfx_director.gd` reuses `xp_pickup`, `level_up`, `nova_cast`, `fire_blast`, `fused_burst` and `evolve_burst` with colours for the new sim events `gold_collected`, `pickup_collected(kind, pos, player_id)`, `bomb_blast`, `chest_opened`, `chest_bought` and `second_wind`. Presentation-only juice (hit-stop, shake, damage numbers, vignette) lives in `scenes/juice.gd`, `scenes/damage_numbers.gd` and `scenes/ui/vignette.gd`; loot models and the radial ring shader are in `scenes/loot/`.
