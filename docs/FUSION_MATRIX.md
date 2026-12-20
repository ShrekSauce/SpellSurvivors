# Fusion matrix (design, 2026-12-19)

**Status: design only.** The user decided (docs/DECISIONS.md, "Spell roster decisions (2026-12-19)") that the roster becomes
**10 base spells** and that there are **no standalone evolutions**: a spell only changes by being combined with another spell.
So the matrix is **45 pairs**. 17 of them are live today and stay as they are; the other **28 are designed here and not built**
("we're not going to make them yet"). Nothing in the game has been changed for the roster decisions yet.

The 10 spells (short names used below): Bolt `bolt`, Orbit `orbit`, Nova `nova`, Fireball `fireball`, Chain `chain_spark`,
Thorn `thornline`, Beam `spirit_beam`, Glaive `moon_glaive`, Slap `tentacle_slap`, Ward `garlic`.

* **Nova row is provisional.** Frost Nova is to be reworked because it is too close to Garlic (both an area around the wizard);
  the new design is not decided. Every Nova pair below (live ones included) may change with it. The Nova and Ward rows were
  checked against each other so no Nova fusion is a near-copy of a Ward fusion.
* **Cinder Mines** (Traps + Fireball) is live but goes with Traps when the cut is applied; it is not one of the 45.
* Fusions are offered when both parents are at level 8 and go to level 5. Passives and tomes are never part of a recipe.

## The rule: no infusions

A fusion is never "spell A, but with B's element" (a burning bolt, a freezing ward). It keeps the **delivery** of the leading
parent (how it reaches foes) and adds the second parent's **behaviour** at a moment the delivery already has: when it hits,
ends, turns or ticks. The last column of each row says what the second parent adds as a behaviour.

## All 45 pairs

Lead ← second: the first spell is the delivery (the fusion's `kind`), the second adds the behaviour.
Parts are the reusable pieces of the framework below (`hook: part`); `+name` is a part that does not exist yet.
⚑ = flagged for the user (weak, a near cousin of another row, or waiting on the Nova rework).

| # | pair | fusion | status | lead ← second | what it does | parts | why it is not "A with B's element" |
|---|---|---|---|---|---|---|---|
| 1 | Bolt + Orbit | Satellite Battery | live | | | | |
| 2 | Bolt + Nova | Shatter Shot | live ⚑ Nova | | | | |
| 3 | Bolt + Fireball | Meteor Lance | live | | | | |
| 4 | Bolt + Chain | Arc Bolt | live | | | | |
| 5 | Bolt + Thorn | Seed Shot | live | | | | |
| 6 | Bolt + Beam | Tracer Lance | design | Bolt ← Beam | each bolt leaves a lingering beam along the path it flew | end: lance (back along its flight) | the beam is a second attack tracing the bolt |
| 7 | Bolt + Glaive | Boomerang Darts | design | Bolt ← Glaive | at the end of their range the bolts turn and fly back through the crowd | end: +boomerang | the glaive's return trip, given to bolts |
| 8 | Bolt + Slap | Grasping Shot | design | Bolt ← Slap | every 3rd foe hit has a tentacle rise under it and slap the pack | hit: slap (every 3) | a second attack, not a damage type |
| 9 | Bolt + Ward | Ward Dart | design | Bolt ← Ward | a hit foe carries a small ward for 3 s that hurts the foes beside it | hit: +aura | the foe becomes a walking ward |
| 10 | Orbit + Nova | Blizzard Halo | live ⚑ Nova | | | | |
| 11 | Orbit + Fireball | Sun Wheel | live | | | | |
| 12 | Orbit + Chain | Tesla Ring | live | | | | |
| 13 | Orbit + Thorn | Bramble Guard | live | | | | |
| 14 | Orbit + Glaive | Crescent Halo | live | | | | |
| 15 | Orbit + Beam | Lighthouse | design | Orbit ← Beam | a beam sweeps out from the ring and turns with it | tick: lance (along the ring's angle) | a rotating searchlight, not a glowing shard |
| 16 | Orbit + Slap | Reef Ring | design | Orbit ← Slap | a shard that strikes a foe raises a tentacle there that slaps the pack (each shard every 1 s) | mods shard_cd; hit: slap | the ring summons arms |
| 17 | Orbit + Ward | Clove Halo | design | Orbit ← Ward | four cloves ride the ring and each pulses a small ward that shoves foes back | tick: ring (n 4, at the ring) + knock | the ward travels on the ring instead of sitting on you |
| 18 | Nova + Fireball | Steam Burst | live ⚑ Nova | | | | |
| 19 | Nova + Chain | Thunderclap | live ⚑ Nova | | | | |
| 20 | Nova + Thorn | Frost Garden | live ⚑ Nova | | | | |
| 21 | Nova + Beam | Prism Pulse | live ⚑ Nova | | | | |
| 22 | Nova + Glaive | Frost Disc | design ⚑ Nova | Glaive ← Nova | where the blade turns home, a cold pulse bursts | turn: burst (chill, nova look) | the pulse is a separate event at the turn point |
| 23 | Nova + Slap | Undertow | design ⚑ Nova | Slap ← Nova | each slap drags the foes round its target in, then a cold pulse | end: pull, burst (chill) | gather, then blast |
| 24 | Nova + Ward | Frost Censer | design ⚑ Nova | Nova ← Ward | each pulse leaves a small cold ward on the thickest crowd for 3 s | cast: zone (aim nearest) | the hardest pair (two areas); wait for the Nova rework |
| 25 | Fireball + Chain | Storm Comet | live | | | | |
| 26 | Fireball + Thorn | Wildfire Vines | live | | | | |
| 27 | Fireball + Beam | Solar Flare | design | Fireball ← Beam | each landing spits a ray that bends on through 3 foes | end: relay | the impact turns into a beam |
| 28 | Fireball + Glaive | Sunset Blade | design | Glaive ← Fireball | at its turn point the blade drops 3 fireballs on the nearest foes | turn: lob (n 3) | a bombing run, not a burning blade |
| 29 | Fireball + Slap | Magma Kraken | design | Fireball ← Slap | a tentacle rises out of each landing and slaps the nearest foe | end: slap (aim nearest) | an arm out of the crater |
| 30 | Fireball + Ward | Hearth Ring | design | Ward ← Fireball | every 2nd tick the ward throws 2 fireballs at foes just outside it | tick: lob (every 2) | the ward throws; it does not burn |
| 31 | Chain + Thorn | Living Conduit | live | | | | |
| 32 | Chain + Beam | Forked Ray | design | Beam ← Chain | the beam's first foe arcs lightning on to 3 more | hit: chain | the beam branches |
| 33 | Chain + Glaive | Leash Blade | design | Glaive ← Chain | the thrown blade stays tied to you by a live wire that hurts whatever crosses it | cast: +tether | the tether is the weapon |
| 34 | Chain + Slap | Conductor | design | Slap ← Chain | each slap's target is wired to the last one for 2 s; the wire hurts what crosses it | end: +wire | slaps build a fence, not shocking tentacles |
| 35 | Chain + Ward | Static Ward | design ⚑ | Ward ← Chain | every 2nd tick the ward zaps the 2 foes nearest its rim, arcing on | tick: chain (every 2) | ⚑ close to Tesla Ring |
| 36 | Thorn + Beam | Bloom Lance | design | Beam ← Thorn | the beam's first foe sprouts a thorn line running on along the beam | hit: spikes (line) | the spikes follow the beam |
| 37 | Thorn + Glaive | Briar Glaive | design | Glaive ← Thorn | a spike under each foe it hits, a thorn line where it turns | hit: spikes (here); turn: spikes (line) | the blade plants, it is not thorny |
| 38 | Thorn + Slap | Briar Arms | design | Slap ← Thorn | each slap leaves a line of thorns in the swing's direction | end: spikes (line) | the old proposal ("roots what it slaps") was an infusion; revised |
| 39 | Thorn + Ward | Hedge Ward | design | Ward ← Thorn | every 3rd tick spikes erupt in a ring on the ward's rim | tick: spikes (ring, every 3) | the hedge is a separate attack on the rim |
| 40 | Beam + Glaive | Prism Disc | design | Glaive ← Beam | each foe the blade hits fires a short beam out sideways | hit: lance (turn 90) | the blade throws light |
| 41 | Beam + Slap | Lantern Grasp | design | Slap ← Beam | after each slap a beam shoots on along the swing | end: lance | ⚑ the Beam row leans on `lance` |
| 42 | Beam + Ward | Watchtower | design | Ward ← Beam | every 3rd tick a beam from you to the nearest foe outside the ward | tick: lance (aim nearest, every 3) | a ward with a sniper |
| 43 | Glaive + Slap | Dragnet Blade | design | Glaive ← Slap | tentacles rise and slap where the blade turns and where you catch it | turn: slap; end: slap | — |
| 44 | Glaive + Ward | Halo Toss | design | Glaive ← Ward | a small ward rides the blade, shoving aside what it passes | cast: +escort | the ward leaves you and flies |
| 45 | Slap + Ward | Kraken Ward | design | Ward ← Slap | every 2nd tick a tentacle rises under the nearest foe at the rim and slaps | tick: slap (aim nearest, every 2) | — |

Nova vs Ward check: Frost Disc (pulse at a glaive's turn), Undertow (pull + pulse on a slap) and Frost Censer (a cold ward left by
a pulse) do not repeat any Ward row (Ward Dart, Clove Halo, Hearth Ring, Static Ward, Hedge Ward, Watchtower, Halo Toss,
Kraken Ward). The earlier "Halo Toss drops a ward at the turn point" was changed because it copied Frost Disc's moment.

Weak or doubled (for the user): Static Ward (close to Tesla Ring), Frost Censer (two areas; wait for the Nova rework),
Lantern Grasp / Tracer Lance / Prism Disc all spawn a straight beam from a different delivery.

## The framework (built, tested, no composed spell ships yet)

Code is in the tree and passes the tests; it changes nothing for a live spell (every new path runs only for a SpellDef whose
`kit` is non-empty, and no live def has one). It was proven on 15 composed fusions + 2 evolutions this session (each passed
damage, every-part-fires, status, co-op snapshot and determinism checks); those recipes were removed after the roster decision
because each involved a cut spell or was an evolution.

A composed fusion is one `.tres` in `content/fusions/` with `ability = "kit"`:

* `kind` = the delivery (the leading parent's kind, `fusion_parents[0]`): it flies, orbits, lands, turns exactly as that spell.
* `kit` = a Dictionary: **hooks** of the delivery → **payloads** (the parts), plus `mods` that tune the delivery.

Hooks (`core/spell_kit.gd` HOOKS) for the 10 spells: `cast` (every kind: each cast, a nova pulse, a thorn line ...), `hit`
(bolts, ring shards with `shard_cd`, the beam's first foe, glaive hits, each chain hop, each thorn spike), `end` (a bolt dies, a
fireball lands, a slap lands, a glaive is caught, a chain's last hop), `turn` (a glaive turns home), `tick` (ward, ring).
(`bounce`, `travel` and the trail / bomb / rune / blast / time-bomb hook sites also exist; they serve the cut spells and go
with them.)

Parts. Built in (`core/spell_kit.gd`): `burst` `status` `split` `ricochet` `lob` `mark` `chain` `spikes` `strip` `stick`
`slap` `bomb` `relay` `pull` `knock` `zone`. Shared plug-ins (`core/kit_ops/shapes.gd`): `ring` `line` `lance` `trap`.
Mods: `hops` `shard_cd` `tick_s` `replace_end` (and `grow` `speedup` `fuse` `bounces` for bouncing shots). Numbers on any payload:
`power` (× the hook's damage), `r`, `n`, `every`, `fx` (chill / burn / stun / root) + `fx_time` + `fx_power`, `delay`, `time`,
`look`, `knock`, `aim: "nearest"`. Tomes apply (Area to radii, Duration to times, Projectiles to counts, Damage through damage).

Host-side and deterministic (throttles are counters, no RNG). Every visual is an existing replicated event (`fx_event`
"kit_<look>", `chain_arc`, `thorn_spike`, `trap_set` ...) or a projectile / lob already in the co-op snapshot: a composed fusion
needs no net code and no snapshot version bump. Knockback goes through `EnemyManager.knockback` (its limits apply). New fusions
are found by `ProgressionConfig.discover()` (no registration; `--no-discovery` turns it off for A/B balance runs).

New parts plug in without touching shared files: a script in `core/kit_ops/` (format in `core/spell_kit.gd`, "PLUG-IN OPS")
and a new look in `scenes/kit_looks/` (format in `scenes/kit_looks/basic.gd`).

Tests: `tests/fusion_kit_test.gd` (run by kit_test, or `kit_test.tscn -- --fusionkitonly [--kit=id]`) checks every composed
recipe it finds plus every plug-in part.

## Balance rule

Measured in the `dps_probe` arena (15 s, 24 tough foes): `godot --headless --path godot res://tests/dps_probe.tscn -- --budget [--only=id]`.

* A, B = the parents' damage at level 8; S = the median base spell's level-8 damage (the value of one spell slot; 6218 with
  today's 16 bases, it will be re-measured on the 10).
* **A fusion's level 1 must land in [1.25 × max(A, B), A + B + S]**: clearly better than the stronger parent, never more than
  both parents plus the slot it frees.
* The probe is a stand-still crowd test and under-reads ring spells (foes rarely reach the ring); judge those by the clip.

Live fusions measured against it (hand-tuned by play, not changed): inside: Blizzard Halo, Prism Pulse, Steam Burst, Thunderclap.
Low: Arc Bolt, Crescent Halo, Frost Garden, Meteor Lance, Satellite Battery (just under), Seed Shot, Shatter Shot, Sun Wheel
(ring), Tesla Ring (ring), Bramble Guard, Living Conduit, Wildfire Vines. High: Storm Comet (18177 vs max 16254).

## How to add a fusion (handoff)

1. Copy the closest example: `content/fusions/<id>.tres` with `id`, `name`, `blurb` (the card text), `kind` (the leading
   parent's), `fusion_parents` (leader first), base numbers (damage, cooldown, count, range ...), `max_level = 5`,
   `damage_per_level = 0.3`, `ability = "kit"` and the `kit` Dictionary, e.g. Grasping Shot:
   `kit = {"hit": {"do": "slap", "every": 3, "power": 1.2}}`.
2. A `+part` that does not exist: write it in your batch's `core/kit_ops/batch_<x>.gd`; a new look in
   `scenes/kit_looks/batch_<x>.gd`. Never edit `spell_kit.gd`, `spell_system.gd` or `vfx_director.gd` for a fusion.
3. Icon: `python godot/tools/make_placeholder_icons.py <id>` (writes `art/icons/fusion_<id>.png`, marked "needs art"), then
   `godot --headless --path godot --script res://tools/import_icons.gd -- --only=<id>`, `godot --headless --path godot --import`,
   and the script once more (it hooks the icon into the .tres once the PNG is imported).
4. Test: `godot --headless --path godot res://tests/kit_test.tscn -- --fusionkitonly --kit=<id>`.
5. Budget: `godot --headless --path godot res://tests/dps_probe.tscn -- --budget --only=<id>`; tune until `ok` or write why not.
6. Clip: `python godot/tools/record_spell_clip.py <id>`; a composed fusion with no CFG line gets its base's framing with a
   denser, tougher crowd. If it still does not read, add `godot/tools/data/clip_cfg/<id>.json`
   (`{"cfg": {...}, "line": "..."}`) and re-record. Look at the frames.

## Batches for the 28 designed pairs

Four batches of 7, no shared files: each writes only `content/fusions/<id>.tres`, `art/icons/fusion_<id>.png`,
`godot/assets/icons/fusion_<id>.png(.import)`, `godot/tools/data/clip_cfg/<id>.json`, its clips
(`godot/art/previews/<id>.webp`, `art/ui_mockups/previews/<id>.webp`) and its own `core/kit_ops/batch_<x>.gd` /
`scenes/kit_looks/batch_<x>.gd`. The clip index (`tools/data/spell_clips.json`, `art/previews/clip_index.gd`) is shared but the
recorder merges under a lock and only writes its own ids. If a batch needs a new hook, it stops and asks.

| batch | fusions | new parts it owns |
|---|---|---|
| A — Bolt, Orbit | Tracer Lance, Boomerang Darts, Grasping Shot, Ward Dart, Lighthouse, Reef Ring, Clove Halo | +boomerang, +aura |
| B — Fireball, Nova | Solar Flare, Sunset Blade, Magma Kraken, Hearth Ring; Frost Disc, Undertow, Frost Censer (wait for the Nova rework) | none |
| C — Chain, Thorn | Forked Ray, Leash Blade, Conductor, Static Ward, Bloom Lance, Briar Glaive, Briar Arms | +tether, +wire |
| D — Beam, Glaive, Slap, Ward | Prism Disc, Lantern Grasp, Watchtower, Dragnet Blade, Halo Toss, Kraken Ward, Hedge Ward | +escort |

Clip size: about 0.4 to 0.6 MB per clip; 45 fusion clips + 10 base clips would be about 25 to 30 MB in the build.
