# Decisions log: who decided what

Purpose: the user asked (2026-12-16, night) that every decision Claude makes while working unattended is written down, so in the morning it's clear what came from **you** and what came from **Claude**. Anything marked 🤖 is open for review: like it, change it, or cut it.

Legend:
- 👤 = the user's input
- 🤖 = Claude's decision, made autonomously
- 🤝 = Claude proposed it and the user approved

---

## Before the overnight session (from the conversation)

### Core
- 👤 3D online co-op survivors-like for 1–4 players, in a stylized low-poly isometric look. Spell Brigade is the main reference, with mechanics borrowed from Vampire Survivors and Megabonk.
- 👤 Godot 4 + GDScript, host-authoritative co-op (ENet, then Steam), and a solo slice first.
- 🤝 20-minute runs.
- 👤 Pacing: you can outwalk the first enemies (you're about 2× faster than a ghoul). Enemies come in slowly at first and build up. They turn slowly and drift, spawn in groups of 3–4, and there are already about 10 enemies when you land, plus a landing slam. Level-1 enemies die in one hit.
- 👤 Walking speed halved again ("a stroll in the park"), with everything else scaled to match.
- 👤 XP slower: fewer level-ups early.
- 👤 Orbit starts with ONE bolt, and the bolt's range is reduced.
- 👤 Anti-kiting: spawns ahead of you, flankers, encircle events, ranged and charger enemies.
- 🤝 Spawner is a per-minute wave table (the genre standard, from research).
- 🤝 Upgrade rarity tiers (common, rare, epic, legendary).

### Content and look
- 👤 Wizards and enemies designed by Astra (Codex) as model sheets; all approved. Wizards: Orbit, Kiln, Rime, Clover. Enemies: Imp, Ghoul, Brute, Caster, Charger, plus elites and the boss.
- 👤 Each wizard has its own starting spell and passive.
- 👤 Map: a park with layout A4, a winding river that feeds an off-centre pond. Water slows you down, and there are room for events.
- 👤 A grittier camera look → 🤝 "Grounded".
- 👤 Spell fusion (Kirby 64–style) and VS-style evolution are **design-only** for now; see `docs/SPELL_DESIGN.md`.
- 👤 Enemy mechanics inspired by Diablo and PoE (dodgeable telegraphs) → 🤝 `docs/ENEMY_DESIGN.md`.
- 🤝 UI: chunky cartoon style, Faceted-gem spell cards plus stone-tablet passive cards, a level-up pause, the spell-breakdown end screen, the main menu (side column plus hero) and a wizard select screen.

---

## Overnight session (2026-12-16): Claude's decisions
Entries are added as work happens. Each one says what was added, why, where it lives, and how to remove or tweak it.

### 👤 User input (overnight, 2026-12-16)
- 👤 **No Spell Brigade-style elemental infusion system.** The user prefers upgrading abilities by **combining them into a new ability**, Kirby 64 / Vampire Survivors style. So fusions (2 spells → 1 new spell) and evolutions (spell + passive → evolved spell) are the core build mechanic. Spells can still have simple effects such as burn or slow, but there's no separate element layer.

### Scope and plan
- 🤖 **Feature selection:** the research survey's top features are mapped to roadmap phases 1–8 (`docs/OVERNIGHT_ROADMAP.md`).
- 👤→🤖 **Not borrowed:** Spell Brigade's elemental infusions (you confirmed you don't like them). Fusions and evolutions are moved up to run right after the build layer.
- 🤖 **Skipped:** jump and slide (Megabonk), because they don't read well from an isometric camera. Dash stays as the movement tool.
- 🤖 **Skipped tonight:** multi-stage runs, the meta shop and co-op revive. They need menus or networking.
- 🤖 **Wizard animations** are procedural, with springy part motion (`scenes/wizard_anim.gd`). The per-wizard fidgets are Claude's: Orbit's staff twirl, Kiln's flame whoosh, Rime's crystal spin and Clover's seed toss. In the death animation the hat flies off.
- 🤖 **Enemy animations** are a cheap vertex-shader walk (waddle, bob and squash, with a different flavour per type) so 600 enemies stay smooth. No attack poses yet.
- 🤖 **Safety net:** a snapshot of `godot/` is taken before each phase in `snapshots/`.


### Phase 0a results (🤖)
- 🤖 **Wave table:** 21 rows, one per minute (`content/wave_table.tres`); each row has a quota plus a trickle, with the trickle stopping once alive passes 1.25× the quota. Alive count: about 11 at 1:00, about 114 at 5:00, about 290 at 10:00, about 430 at 15:00, and 600 (the cap) from 18:00.
- 🤖 **Event schedule:** swarm lines (25–40 fast imps that fly past) at 3:30, 7:30, 11:30 and 15:30, with a quota dip in the minute after each; elite ambushes at x:30 on odd minutes; rings on even minutes; the boss at 19:00.
- 🤖 **Speed ramp:** the 1.0→1.2 enemy speed ramp now actually applies; before, nothing set it.
- 🤖 **Rarity:** odds start at 70/22/7/1 and shift toward rare as the run goes on, to about 50/32/15/3 by 20:00. Higher rarity multiplies a stat card by ×1/1.5/2/3 and gives a spell upgrade 1/2/3/4 levels; new-spell cards are always common.
- 🤖 **Speed and dash:** everything was halved: the player (2.25), enemies, charger dash, caster shots, gem pull and the ring radius. Dash speed was halved but its duration doubled, so the dash covers the same distance.
- 🤖 **XP curve:** base 10, +9 per level, power 1.2. Level reached in the bot run went from 11→6 at 1 min and 107→53 at 10 min.
- 🤖 **Orbit and bolts:** Orbit starts with 1 bolt, and its passive is TBD. With several bolts, each one targets its own nearest enemy. Bolt range went from 14 to 9 and lifetime from 1.2 s to 0.8 s.
- 🤖 **Nova FPS dip:** it did not reproduce; nova bursts hold 142–144 fps. The 52 fps came from other Godot processes running at the same time.
- 🤖 **Orbit passive:** "Arcane Echo": every 5th spell cast repeats once for free. Kiln starts with Fireball and Clover with Thornline.

### Phase 1 results (🤖)
- 🤖 **New spells:** Fireball (lobbed shot with an explosion, burn, and a 2 s fire pool), Chain Spark (2→4 jumps, each at ×0.8 damage, with a 0.15 s stun) and Thornline (6→8 spikes along your facing, 0.6 s root). Frost Nova now chills: 40% slow for 2 s.
- 🤖 **Statuses** are simple per-enemy timers, not an element system. Elites shrug off half of root and stun, bosses three-quarters.
- 🤖 **Passives:**
  - Orbit, Arcane Echo: every 5th cast repeats.
  - Kiln, Burn spreads: when a burning enemy dies, its burn jumps to the 2 nearest within 4 m.
  - Rime: chill lasts ×1.5.
  - Clover: regen of 1% max HP per second.

### Phase 2 plan (🤖)
- 🤖 **Max level 8:** spell max level goes from 5 to 8 (VS-style), so rarity rolls that grant several levels matter. Fusion (phase 6) unlocks when two spells are at max level.
- 🤖 **New spells:** Spirit Beam, Moon Glaive (a boomerang) and Wisp Familiar (a pet). Astra is generating 13 icons for the new tomes and spells.


### Phase 2 results: the build layer (🤖)
- 🤖 **Slots:** 4 spells (the wizard's starting spell counts) + 4 tomes. With a category full, the picker offers only upgrades of owned items (`Sim.card_pool`). HUD shows two icon rows with levels (gold border = maxed).
- 🤖 **Max level 8:** every spell, pips show 8. Growth continues past 5 and each spell gets an **apex bonus at level 8** (`apex_count / apex_pierce / apex_radius` in the `.tres`): +1 bolt and pierce, wider orbit shards, a second nova pulse, +1 fireball / chain jump / thorn spike. Two spells at level 8 are the fusion ingredients for phase 6.
- 🤖 **Tomes** are the old stat cards plus ten new ones (14 total, 5 levels each, rarity multiplies the amount): area +10%, damage +10%, duration +12%, projectiles (+1 on every spell at levels 2 and 4, +10% shot speed on the other levels), crit (+5% chance and +10% crit damage per level, base crit x1.5), luck (+0.15 per level, = +3 "minutes" on the rarity roll each), curse (+10% per level), XP +10%, armor +1 flat (hits always do at least 1), regen +0.5% max HP/s.
- 🤖 **Central wiring:** damage and crit are applied in `EnemyManager.damage_enemy` (so every spell, including new ones, gets them; burn ticks get the damage tome in `SpellSystem`). Area, duration, projectile count and shot speed go through helpers in `SpellSystem` (`count_for`, `radius_for`, `reach_for`). Crit rolls use a new `combat` RNG stream and the damage event is `Sim.enemy_damaged(pos, amount, crit, spell_id, owner)` for the juice phase.
- 🤖 **Curse:** `WaveDirector.curse`: enemy HP x(1+c), enemy speed x(1+c/2), quota x(1+c); XP gain and end-of-run gold x(1+c). It is the highest curse in the party.
- 🤖 **Luck:** `ProgressionConfig.roll_rarity(u, minutes, luck)`; each luck point counts as 20 extra minutes (`luck_minutes_per_point`).
- 🤖 **Reroll / skip / banish:** 2 / 1 / 1 per player per run (`ProgressionConfig`), skip refund 0 XP. Buttons under the cards plus R / S / B. Banish removes the highlighted card's id from the player's pool for the run and draws a replacement for that slot. A reroll avoids repeating the previous hand when the pool allows.
- 🤖 **New spells:** Spirit Beam (periodic piercing beam, aims at the densest crowd, extra beams at other crowds), Moon Glaive (boomerang that hits on the way out and back), Wisp Familiar (orbiting wisps that shoot the nearest foe; count grows with level and the Projectiles tome).
- 🤖 **Dev flags:** `--loadout=bolt:8,orbit:8,...` and `--tomes=area:5,...` set the player's build for screenshots.

### Phase 6 plan (🤖)
- 🤖 **Fusion:** two spells at Lv 8 combine into a fused spell (Lv 1–5), shown as a gold FUSION card. Fusing frees a slot. At least 8 fusions from the table, plus 2–3 using Beam, Glaive or Wisp.
- 🤖 **Evolution:** a spell at Lv 8 plus its matching tome at Lv 5 evolves, shown as a prismatic EVOLUTION card. Pairings: Bolt+Projectiles, Orbit+Area, Nova+Duration, Fireball+Damage, Chain+Crit, Thorn+Regen, Beam+XP, Glaive+Duration/Armor, Wisp+Luck.
- 🤖 **Grimoire:** saved to `user://grimoire.json` and opened from the pause menu.
- 🤖 **Icons:** Astra is generating 22 icons for the fusions and evolutions.

### Phase 6 results: fusions and evolutions (🤖)
- 🤖 **Data:** fusions and evolutions are plain `SpellDef`s (`content/fusions/*.tres`, `content/evolutions/*.tres`) with `fusion_parents` or `evolves_from` + `evolve_tome`, an `ability` id and `fx_*` numbers; listed in `ProgressionConfig.fusion_pool / evolution_pool`, never in the card pool. `Sim.spell_def()` finds all three tiers, so `--loadout`, stats and the end screen work unchanged. Icons come from `art/icons` (`tools/import_icons.gd`).
- 🤖 **Rules:** FUSION = both parents at Lv 8, offered at 60% (`ProgressionConfig.fusion_odds`), max one per hand, replaces a random ordinary card; taking it removes both parents and adds the fused spell at Lv 1 in the first parent's slot (frees a slot). Fused spells go to Lv 5. EVOLUTION = base spell Lv 8 + its tome Lv 5, always offered (max one per hand), replaces the spell in place at Lv 1, the tome stays; evolved spells go to Lv 3 and have no recipes, so they can't fuse. Neither card uses a rarity roll.
- 🤖 **13 fusions** (10 from the table: Satellite Battery, Arc Bolt, Meteor Lance, Blizzard Halo, Tesla Ring, Steam Burst, Thunderclap, Wildfire Vines, Frost Garden, Storm Comet; 3 new: Prism Pulse = Beam+Nova, Crescent Halo = Glaive+Orbit, Ember Sprites = Wisp+Fireball) and **9 evolutions** (Starfall Volley, Grand Orrery, Permafrost, Cataclysm, Storm Lord, Worldroot, Radiant Lance, Eclipse Glaive, Wisp Choir). Details in `docs/SPELL_DESIGN.md`.
- 🤖 **Pairing change:** Moon Glaive evolves with **armor** (Iron Hem), not duration, because duration is Frost Nova's tome and I wanted one tome per evolution. The other eight pairings are as requested.
- 🤖 **Meteor Lance differs from the table:** the table said "piercing flame bolts with a burning trail", which would need per-projectile trails in the SoA bolt manager. It is now a line of falling meteors with burning pools (same fantasy, uses the fireball code).
- 🤖 **New behaviours need no new nodes:** zones (mist, frost, ice, vine fire, comet pools) are `SpellSystem.Pool`s with damage + status per tick; delayed blasts are `Shock`s; sky-falling meteors and stars are `Lob`s with `sky = true`; Prism Pulse beams and Crescent Halo blades reuse `Beam` and `Glaive`; Grand Orrery's outer ring comes from `SpellSystem.shard_*` helpers shared with the renderer. One generic event `Sim.fx_event(name, pos, dir, size, time, spell_id, level)` carries all the new presentation effects (plain values, so a host can replicate it).
- 🤖 **Tuning rule:** fused Lv 1 damage ~1.7x the summed damage of its two Lv 8 parents, evolved Lv 1 ~2.3x its Lv 8 base, measured by `tests/dps_probe.tscn` (15 s against a standing crowd of 24 tough enemies; run it after changing any number). The measure favours area spells, so single-target gains differ; this is a first pass for the phase 8 balance run. Several fused `damage` values look large (for example Wildfire Vines 577 per spike) because the parents' sum includes pierce and crowd hits.
- 🤖 **Recipe hints:** the HUD pulses a gold ring around two spells that can fuse now, a cyan ring around a spell and its tome that can evolve now, and a soft ring when one level is missing (`Sim.recipe_hints`).
- 🤖 **FUSED! moment:** `Sim.spell_fused / spell_evolved` events play a big gold (fused) or prismatic (evolved) burst (`fused_burst`, `evolve_burst`) and a banner on the HUD.
- 🤖 **Grimoire:** `user://grimoire.json` (`core/grimoire.gd`), written when a recipe is first taken (hooked up in `main.gd`, not in the sim), shown from the pause menu (`scenes/ui/menu/grimoire_panel.gd`): discovered tiles show icon, name and ingredients, the rest "???" plus the ingredients' icons. It scrolls a little at 1080p.
- 🤖 **Dev flags:** `--fuse=bolt+orbit`, `--evolve=bolt`, `--fusion-odds=1`, `--grimoire=<png>`, `--discover=a,b`; `--loadout` accepts fused and evolved ids. `--shot-on=fx|cast|beam|glaive` are new. `godot/tools/shots_fusions.sh` renders every `shots/fuse_*.png` and `shots/evo_*.png`.
- 🤖 **Numbers:** `--stress=600` with 2 fusions + 2 evolutions (Steam Burst, Tesla Ring, Starfall Volley, Cataclysm): 144 fps average, worst frame 7.4 ms, sim 3.0-3.2 ms (the display cap is 144). `tests/kit_test` 261 checks pass, flow_test passes.


### Phase 3+7 plan (🤖)
- 🤖 **Second wind** is merged into phase 3 because it's small.
- 🤖 **Loot:** gold drops; elite chests holding 1, 3 or 5 upgrades, with odds scaled by Luck, preferring a fusion or evolution when one is available; 6–10 map chests for gold (25 at first, +25% per chest opened); rare food, magnet, bomb and freeze pickups.
- 🤖 **Juice:** damage numbers (crits bigger and orange), hit-stop on big events only, light screen shake, a red flash when hurt.
- 🤖 **In parallel:** procedural models for the phase-4 enemies (Bloater, Spitter, Hexer, Splitter, Warden, Burrower, Totem, Brute King), so phase 4 can wire them straight in.


### Phase 3 results: loot, pickups, juice (🤖)
- 🤖 **One ground list:** `PickupManager` now holds every pickup with a `kind` (xp, gold, food, magnet, bomb, freeze, chest); `collected(kind, value, pos, player_id)`. All but chests are magnet-pulled; chests open when the nearest player is within 1.3 u. At the gem cap only xp/gold merge, power pickups and chests always spawn. A `loot` RNG stream (`Sim.rng_loot`) rolls every drop, so loot never shifts gem drops or cards. All numbers are exports in `ProgressionConfig` ("Loot" group).
- 🤖 **Gold:** a normal kill drops a coin 10% of the time (value 1, or 3 one time in four, about 0.15 gold per kill). Elites always drop a pile of 5 coins x 4 gold. Gold is a team pool (`Sim.gold`, like XP), shown in the HUD next to the revive-core icon, spent only on map chests this run (meta later). Curse multiplies each coin when it is picked up (x(1+curse), at least 1), the same factor the end-of-run payout already used. `run_summary` now also reports `gold_picked_up`.
- 🤖 **Power pickups:** 0.4% per normal kill, weighted food 40 / magnet 20 / bomb 20 / freeze 20; an elite also drops one half the time (on top of its chest). Food heals 30% of max HP (collector only). Magnet vacuums every gem, coin and pickup (chests excluded). Bomb: every normal enemy within 24 u of the collector dies, elites take 300, bosses are immune (credited as "bomb"; the end screen skips ids with no spell card). Freeze: all enemies stand still and deal no contact damage for 4 s (global timer, new spawns freeze too), tinted ice blue.
- 🤖 **Elite chests share the level-up pause.** Opening a chest queues a `{chest}` entry in the same `_pending` queue as level-ups, so `paused_for_levelup` pauses the sim and the two never overlap (a queued level-up shows after TAKE). The reward is rolled and applied at the moment of opening; the UI only shows it (`Sim.chest_opened`, `close_chest`, `current_chest`). `current_levelup`, `apply_card` and reroll/skip/banish ignore a chest entry.
- 🤖 **Chest contents:** 1 / 3 / 5 items, weights 70 / 25 / 5 at Luck 0, each weight x (1 + luck x [0, 2, 4]) (Luck 1.5 gives about 17% five-item chests). Bought map chests use better base weights 50 / 35 / 15. An available evolution, then fusion, is granted first (one slot each); the remaining slots are +1 level of an owned spell below max or an owned tome (never Curse, distinct ids first, repeats only when nothing else is left); with nothing upgradable the slot is 40 gold (x curse). Items are card-style dicts, so the UI reuses `CardView`.
- 🤖 **Map chests:** `MapDef.chest_spots`: 10 on the park (one at each of the 8 event clearings, pulled 45% of the radius toward the map centre, plus 2 on the routes between clearings; the map has no path data, so "paths" are the gaps between clearings; spots are checked walkable in the kit test). Price 25, then x1.25 per map chest opened, shared by all chests (25, 31, 39, 49, 61, 76, 95, 119, 149, 186); elite chests are free and don't raise it. Standing within 1.7 u with enough gold fills a 0.6 s hold (drains at 2x when you step off); no gold, no progress. Rendered by `scenes/loot/chest_renderer.gd`: wooden chest model, price tag (gold or red), and a radial ring (`loot_ring.gdshader`).
- 🤖 **Models:** `scenes/loot/loot_meshes.gd` builds every loot model procedurally (flat shaded, vertex coloured): wooden and gilded chests (open and closed), coin, heart, horseshoe magnet, bomb, ice crystal. One MultiMesh per kind plus a coloured glow-ring MultiMesh under the power pickups. Pickup VFX reuse the Vfx library with colours (no new effects).
- 🤖 **Damage numbers:** `scenes/damage_numbers.gd`, a pool of 60 billboard Label3Ds. Normal hits within 0.2 s and 1.2 u merge into one summed number; crits never merge, are bigger, yellow-orange and end in "!", and bump the oldest number when the pool is full (normal hits are dropped then). Hits further than 20 u from the player are ignored. Toggle in `GameSettings` (default on).
- 🤖 **Hit-stop is a clock dip:** `Engine.time_scale` goes to 0.02 for 2 to 4 rendered frames (`scenes/juice.gd`). The sim runs on fixed ticks, so slowing the clock only delays ticks and cannot change their results (determinism holds). It fires on elite kills (3 frames), player hurt (2, at most every 0.4 s), boss crits (2, every 0.6 s: a boss takes hits constantly, so only crits), bomb (3) and second wind (4), and is skipped when time is already scaled (the dev flag) or the sim is paused. Settings toggle, default on.
- 🤖 **Screen shake** (`CameraRig.add_trauma`, trauma squared, decays in about 0.6 s): player hurt, elite kill, bomb, fireballs of radius 3 or more, fusion / evolution, landing slam, second wind. Toggle, default on.
- 🤖 **`player_hurt(player_id, amount, from_dir)`** comes from `EnemyManager.hurt_player` (contact: enemy position; shots: shot position). It drives the red vignette (`scenes/ui/vignette.gd`: strength follows the hit; a faint throb under 25% HP), the hit-stop and shake, and the wizard flinch (`WizardAnim.play_hurt(blow)` tilts and rolls along the blow; the old TODO in `player_view.gd` is gone). `boss_hit` is forwarded the same way.
- 🤖 **Settings:** three toggles (damage numbers, screen shake, hit-stop) added to the settings panel and `settings.cfg`, a small exception to "no settings work" since they were asked for.
- 🤖 **Level-up burst and gem sparkle already existed** (`level_up`, `xp_pickup`, `xp_twinkle`); twinkles now also run on gold and the power pickups in their colour.
- 🤖 **Small fixes:** REROLL / SKIP / BANISH are navy pills with a coloured outline (cyan / amber / rose), a drawn glyph, the key hint and a count badge. `SpellDef.describe_upgrade` drops any line whose displayed before and after are equal. The crit tome reads "+5% crit chance, +10% dmg". Thornline aims at the densest enemy cluster within 14 u when the player is idle (facing if nobody is near; facing while moving or dashing).
- 🤖 **Dev flags:** `--gold=N`, `--open-chest=N[:map]`, `--chest-hold=S`, `--pickups`, `--die-at=S`, `--shot-on=chest|secondwind|pickup|bomb`.
- 🤖 **Numbers:** kit test (about 60 new checks) and flow test pass. `--stress=600` with 4 maxed spells, crit tome and damage numbers on: 144 fps average (display cap), worst frame 10.7 ms, sim 2.8 ms.

### Phase 7 results: second wind (🤖)
- 🤖 **Revive core:** `PlayerState.second_wind_left = 1`. `EnemyManager.hurt_player` asks `on_lethal` (set by `Sim._second_wind`) before killing. The first lethal hit instead leaves the player at 50% max HP with 2 s of invulnerability (`wind_invuln` raises `hurt_cd`, which both contact damage and shots respect), and a nova of radius 10: 250 damage, a 1.5 s stun and a velocity shove of 30 on everything around (elites get half, bosses are not shoved). Event `Sim.second_wind(player_id, pos)`: HUD banner "SECOND WIND", cyan vignette, ring burst, big shake and hit-stop, a shimmering model, and a small core icon beside the gold counter (lit while available).
- 🤖 **Co-op:** each player has their own core for now (once per player per run). A team rule (one shared core, or reviving a downed ally) waits for networking.

### Phase 4 plan (🤖)
- 🤖 **Enemy rollout:** new enemies are introduced gradually: Bloater 3:00, Splitter 4:00, Spitter 5:00, Hexer 7:00, Warden 9:00, Burrower 11:00, plus Totems with ambushes from 9:30. About 10–20% of enemies are "special" and the horde stays the pressure.
- 🤖 **Elite modifiers:** Volatile, Molten, Hasted and Shielded; elites roll 2 modifiers after 12:00.
- 🤖 **Brute King** (19:00): phase 1 slams, phase 2 charges and leaves rock walls, phase 3 calls a meteor rain. Killing it wins the run.
- 🤖 **After 20:00:** unkillable hunters ("The Gardener's Shades") spawn so stalled runs still end (VS-style).
- 🤖 **Visual note:** high-level Frost Nova covers most of the screen (seen in `shots/juice_damage_numbers.png`). Phase 8 should tone it down.

## Phase 4: enemy hazards, new enemies, elite modifiers, the Brute King
- 🤖 **Hazard system** (`core/hazard_manager.gd`, sim-side, SoA pool of 320): circle, line/beam, persistent zone, mortar (a lobbed circle that leaves a puddle). Own seeded `hazards` RNG stream. Signals `fired`, `rock_spawned`, `rock_gone` are turned into VFX by `vfx_director`; `HazardRenderer` draws warm decals with one MultiMesh and a shader. Hazards freeze with the sim pause.
- 🤖 **Fairness rule:** a circle's delay is at least `(r - clearance) / player_speed + 0.15 s`; lines lock their aim `hw / speed + 0.15 s` before firing. A kit_test checks that a walking player escapes and a standing one is hit.
- 🤖 **Enemies:** Bloater (death pulse 0.8 s then a 2.2 m blast hurting players and enemies), Splitter (3 small), Spitter (3 mortar globs and poison puddles), Hexer (red line, beam 1 s later), Warden (aura, -60% damage), Burrower (dirt trail, eruption under the player), Totem (rings of slow shots). All are data `.tres`; behaviours are `EnemyDef.Behavior`; per-type spawn caps via `group_limit`.
- 🤖 **Elite modifiers** (bitmask `mods`): Volatile, Molten, Hasted (+40%), Shielded (-70% until 30% of max hp is taken, then it pops), Vampiric, Summoner. Rolled from the waves RNG: 1 modifier, 2 after 12:00. Names are shown by 14 pooled Label3D.
- 🤖 **Brute King** (19:00, `final_boss`): P1 slams, P2 (66%) charges along a red line and leaves rock walls (5 s), P3 (33%) meteor rain. HUD boss bar with name, threshold ticks and phase pips.
- 🤖 **Win rule:** killing the King wins (`_victory_pending`, handled in `_check_run_end` so `_end_run` never runs mid-sweep). If it is alive at 20:00, unkillable fast Gardener's Shades hunt the player (`final_shade`).
- 🤖 **Rock walls** are dynamic circle blockers in `MapCollision` and block the player only. Enemies ignore all blockers (existing behaviour).
- 🤖 **Dev flags:** `--spawn=type:n[:elite][:mod+mod]`, `--king[=1..4]`, `--hazard=all`, `--nowaves`, `--stress-hazards`, `--armed`, and `--shot-on=died|hazard|boss_phase|rock|shield|victory`.
- 🤖 **Known issues:** boss HP and balance are left to phase 8; the wavetest auto-killer one-shots the King; hostile hazards do not hurt a player made invulnerable by dev flags; the Warden dome is large; hexer glow reads a little white.

## Phase 5: map interactables, team objectives, augments
- 🤖 **Charge shrines** (`core/shrine_manager.gd`, 6 on the park map): standing inside the 3 u circle fills it in 4 s, leaving decays it at half speed, a full one pauses the sim for a pick of 1 of 3 permanent buffs (rarity rolled from the `objectives` RNG stream): +8% damage, +10% area, +1 armor, +5% crit, +10% move speed, +15% magnet. Shrine buffs take no tome slot. Each shrine is used once, then goes dormant (dull crystal, no ring). All spots are at least 8 u from chests and off the bridges.
- 🤖 **Curse shrines** (3 on the map, obelisk): 1 s inside gives 50% a free 3-item chest, otherwise 150 gold (x curse), plus one permanent curse stack (+0.1 curse, which raises enemy count and drops through the existing curse stat).
- 🤖 **Team objectives** (`core/objective_manager.gd`): the first at 2:30, then every 2.5 to 3 min, none after 16:40 so the 19:00 King has a clear stage. One at a time, never within 10 s after or 22 s before any scheduled swarm, ring, ambush or the boss, and `waves.hold_events` defers swarms and ambushes while one runs. It is announced at a clearing (centre nudged 6.5 u off the clearing chest) and waits for a player; unclaimed it fades after 60 s. Hold the circle: 15 s inside a 4 u circle (60 s limit), 3 extra enemies every 2.5 s from 21 u out. Destroy 3 totems: 45 s. Defend the crystal: 30 s, 600 hp, one in three nearby grunts is lured at the start and a group of 4 every 2 s is lured, they hit it for 40% of their contact damage. Timed hunt: 60 kills in 30 s, with 36 extra enemies thrown in. Win gives an augment pick, failure gives nothing. HUD banner and an edge-of-screen gold pointer arrow with the distance; gold and teal only.
- 🤖 **Augments** (`core/augments.gd`, 8, max 2 per spell, a pick is 3 augment+spell pairs, only applicable pairs offered): Extra Shot (+1 projectile), Split (2 children, 50% damage, on first hit), Detonate (blast 0.6x damage, radius 1.8, when it ends or hits last), Pierce (+2), Homing (5 rad/s within 9 u), Echo (recast after 0.5 s at 50% damage), Bigger (+30% area, -10% speed), Rapid (-20% cooldown). Fusion and evolution keep up to 2 augments that still apply to the result. Pips on HUD spell icons and on spell cards. Echo is a half-damage clone of the spell def; the -10% speed of Bigger is not applied to lobs.
- 🤖 **Pick flow:** shrine and augment picks go through the same pending queue and sim pause as level-ups and chests (`Sim.pick_offered/pick_card`, `PickPanel`, keys 1-3, 350 ms grace). An augment pick with no valid pair gives 100 gold.
- 🤖 **Dev flags:** `--objective=hold|totems|defend|hunt` (`--objective-stand`), `--objective-reward`, `--shrine-pick`, `--augment=spell:aug,...`, `--shot-on=pick|objective|shrine`. kit_test has a `--p5only` mode.
- 🤖 **Numbers:** kit test passes (132 checks in phase 5 alone, 500+ in total), flow test passes. `--stress=600` with an active Hold objective: 144 fps average, worst frame 11.5 ms, sim 3.7 ms.
- 🤖 **Known issues:** shrine buffs and augments are not rebalanced yet (phase 8); some clearings are under tree canopy so the crystal can be hidden by the camera; hunt has no world marker, only the banner; co-op is untested (each alive player gets their own pick).

## Phase 8: balance pass with an autoplay bot
- 🤖 **Bot** (`tests/bot.gd`, run from `scenes/main.gd`): `--bot[=skilled|careless] --seed=N [--speed=N] [--bot-until=MIN] [--bot-shot=png@MM:SS] [--bot-fps=MM:SS]`. It plays the full real run through `InputCommand` and the normal pause queue (level-ups, chests, shrine and augment picks), ticking `Sim._physics_process` directly many ticks per frame, so a 20 min headless run takes 1 to 2.5 min. Seeded (its own RNG from the run seed). Skilled: scores 16 directions each 0.1 s (crowd repulsion, hazard circles/lines/zones from `hazard_manager`, enemy shots, map edge, gems, goals), dashes out of trouble, buys map chests, charges shrines, takes about half the objectives and some curse shrines, picks fusion/evolution > owned spells > damage and evolve tomes. Careless: random wander or walks into the crowd, ignores telegraphs, random picks. Prints `BOT` (result, time, level, kills, boss, boss fight seconds, HP lows, killer), `BOTBUILD`, `BOTDMG` (damage shares; bomb/bloat/second wind are excluded from the shares) and `BOTLOG` every 2 sim minutes. No class cache issue: run `godot --headless --import` once after adding `class_name` files.
- 🤖 **Baseline (before tuning, 5 seeds):** skilled 2/5 wins (19:22, 19:46; deaths 6:32, 12:27, 14:54), boss fights 23 s and 46 s; careless died at 5:21, 5:26, 5:40, 5:55, 9:18. Fusion / evolution shares were 35 to 59%.
- 🤖 **Changes:**
  - Ranged enemy damage down, because casters and spitters killed both bots at 5 to 7 min: Caster shot 8 to 6 and cooldown 3.2 to 3.6 s; Spitter glob 10 to 7; Hexer beam 14 to 10; Burrower eruption 18 to 14.
  - Contact damage down, because the careless bot walks into the crowd: Ghoul 8 to 6, Brute 18 to 15, Charger 14 to 12, Bloater blast 22 to 18 (kit_test updated).
  - Food drops: `pickup_drop_chance` 0.4% to 0.6% and food weight 40 to 55 (weights 55/20/15/15), so a long run sees more heals. Both written into `progression_config.tres`.
  - Boss: `boss_hp_mult` 8 to 24 (Brute King about 700 x 24 x time ramp). The fight was 9 to 46 s, now 15 to 97 s with a typical 35 to 70 s.
  - Wave table rows 4 to 7 (4:00 to 8:00) quotas about 12% lower (65>120 to 57>106, 120>156 to 106>137, 156>192 to 137>169, 192>228 to 169>201). Rows 0 to 3 (the early build-up) and rows 8+ (300 at 10:00, 450 at 15:00, 600 from 18:00) are untouched.
  - Damage of the five dominant fused/evolved spells: Radiant Lance 21.9 to 13.0; Starfall Volley 18.4 to 12.5 and fx_power 1.2 to 0.9; Prism Pulse 70.8 to 56; Thunderclap 82.9 to 67; Worldroot 131.8 to 100.
  - `tests/dps_probe` after the changes is not re-run for these five; before them every fusion was 1.53 to 1.78x its parents and every evolution 2.24 to 2.58x its base (inside the 1.5 to 2.5 target; Wildfire Vines 577 per spike is the summed pierce/crowd hits, 1.75x overall).
- 🤖 **Results after tuning (10 seeds, `run.sh`-style runs, skilled vs careless):**

| | skilled before (5) | skilled after (10) | careless before (5) | careless after (10) |
|---|---|---|---|---|
| wins / survives | 2/5 | 6/10 | 0/5 | 0/10 |
| death times | 6:32, 12:27, 14:54 | 16:30, 16:27 and two deaths at the boss (20:11 x2) | 5:21 to 9:18 (median 5:40) | 3:47 to 11:44 (median 5:10; 3 of 10 past 10 min) |
| win times | 19:22, 19:46 | 19:15 to 20:36 (median 19:35) | - | - |
| boss fight | 23, 46 s | 15, 18, 36, 36, 41, 97 s (+71, 72 s deaths) | - | - |

- 🤖 **Alive count:** the wavetest dip (168 to 185 at 10:00) is the test killer, not the table: the quota is 300 at 10:00 and the director spawns up to the quota each tick, so alive follows how fast the player kills. Bot runs at 10:00 showed 58 to 382 alive (a strong skilled build clears fast); 15:00 about 350 to 430; 18:00 near the 533 to 600 quota. Table left as is from row 8 on.
- 🤖 **Frost visuals:** cold zone pools (mist, frost, ice: Permafrost, Blizzard Halo, Frost Garden) draw at 22% of the old alpha (`fire_pool.gdshader`, `warm` < 1), the Frost Nova ground tint went from alpha 0.30 to 0.08 and fades sooner (`frost_ground.gdshader`), and the nova ring's trailing wash is off (`vfx_library.gd` `_b_nova`). `shots/p8_nova_after.png` is the level-8 Nova; `shots/p8_lategame.png` was taken before the last 0.13 > 0.08 / 0.3 > 0.22 / wash 0.1 > 0 step.
- 🤖 **Shrines / augments / chests:** a skilled bot ends with all six shrine buffs, 9 to 10 of 10 map chests and 2 to 4 objectives, and about 2,500 to 9,000 unspent gold; the numbers look sane (the buffs are small next to level-ups), but gold has no sink after the 10 chests, which is a meta-shop job. Not changed.
- 🤖 **Remaining concerns:**
  - Careless bots still die at about 5 min (target 8 to 14): the 4:00 to 7:00 mix (bloaters, brutes, casters, spitters) kills a build with 3 to 4 spells below level 5, and the player has a flat 100 HP (no HP progression except the Max HP tome and shrines). A base-HP or armor-per-level knob in `PlayerConfig` would be the cleanest fix (code change, not done).
  - Damage share is still lopsided: one fused or evolved spell is 40 to 90% of damage in about half the skilled builds (Radiant Lance, Starfall Volley, Prism Pulse and Thunderclap are the outliers), while plain level-8 Chain Spark, Thornline, Bolt and Moon Glaive show 0 to 3% in late crowds. The weak base spells need a buff or the fused ones another cut; next pass.
  - Skilled bots die at the boss fight in 2 of 10 runs and mid-run to casters or hexers in 2 of 10; the Brute King fight can run past 20:00 (shades then appear).
  - Gold has no sink after the map chests.

## Phase 8b: survivability, base-spell damage, gold sink
- 🤖 **Data moved:** `PlayerConfig` (`content/player_config.gd` / `.tres`) now holds `base_max_hp` and `hurt_cooldown` (i-frames after a hit; was the `EnemyManager.PLAYER_HURT_COOLDOWN` const). `PlayerState.MAX_HP` is gone; `max_hp`/`hp` start from `CONFIG.base_max_hp`. `ProgressionConfig` gained `early_pickup_mult` / `early_pickup_minutes` (drop chance multiplier while the run is under that age). kit_test's two regen checks now set `max_hp = 100` explicitly.
- 🤖 **Survivability changes:** base max HP 100 > 130, i-frames 0.5 > 0.6 s, pickup drop chance x2 until 8:00 (0.6% > 1.2%). Enemy counts, speeds and early contact damage are untouched (0 to 4 min pacing identical).
- 🤖 **Spell changes:** new `SpellDef.late_damage_per_level` (extra +fraction of base damage per level above 4, in `damage_at`). Bolt 1.5, Chain Spark 1.2, Thornline 1.2, Moon Glaive 1.0 (level 8 damage multiplier e.g. Bolt 2.75x > 7.25x of base). Trims: Radiant Lance 13 > 10 (fx_power 1.4 > 1.1), Starfall Volley 12.5 > 9.5 (fx_power 0.9 > 0.7), Prism Pulse 56 > 48, Thunderclap 67 > 58, Cataclysm 174.2 > 150, Spirit Beam 7 > 6.
- 🤖 **Gold sink:** picked the simpler option, chest respawn: every 180 s of run time up to 3 opened map chests stand again (`ChestManager.RESPAWN_EVERY/BATCH`), price keeps growing with `opened_count`; the renderer already follows `opened[]`. The bot buys them with no change (16 chests bought in one seed-7 run).

| 10 seeds | skilled before | skilled after | careless before | careless after |
|---|---|---|---|---|
| wins | 5/10 | 6/10 | 0/10 | 0/10 |
| deaths | 13:08, 16:27, 16:30, 20:11 x2 | 12:55, 19:30, 19:36, 20:11 | 3:47 to 11:44, median 5:15 | 4:32 to 11:52, median 7:45 (6:06, 6:36, 6:49, 7:34, 7:56, 9:44, 10:45, 11:23) |
| top damage share | 38 to 90% (6 of 10 above 50%) | 39 to 71% (8 of 10 at 47% or below, 2 above 50%) | - | - |

(An intermediate run at 150 HP, no outlier trim beyond the first set, gave skilled 9/10 and careless 2/10 wins at 19+ min: too strong, hence 130.)
- 🤖 **Still open:** careless median 7:45 is just under the 8 to 14 target (range 4:32 to 11:52; spitters kill most); skilled 60% is the low edge of 60 to 80%. Plain Bolt and Chain Spark are still 0 to 4% in builds where the bot keeps them at a level under 8 next to two fused spells, so base spells matter more but do not carry a build; Starfall Volley is still the top spell in 4 of 10 builds (28 to 56%). Spirit Beam, a base spell, took 28 to 37% in 3 builds.
- 🤖 **Tests:** kit_test OK, flow_test PASS. `shots/p8_lategame.png` re-shot (seed 7 skilled bot, 13:40) with the reduced frost wash.

### Post-overnight (2026-12-16 morning)
- 👤 **Next work:** co-op networking (M2) and more content.
- 👤 **Map 2:** graveyard / ruins. Astra's look sheet is `art/concepts/environment/graveyard_v1.png`; a layout pick is pending.
- 👤 **Volt** (storm wizard: Chain Spark, *Quickstep* passive) and **Dusk** (moon wizard: Moon Glaive, *Second Orbit* passive: every 4th glaive returns again for half damage) are approved. Dusk's robe moved to navy/indigo so it doesn't blend with the purple enemies.
- 🤖 **Late-game readability pass queued after networking:** the frost crystal wash, damage-number spam and level 79 by 13:40 seen in `p8_lategame.png`.
- 👤 **Graveyard layout:** G1 "Chapel hub" (ruined chapel in the centre, ring road, 8 spoke paths, fog in the bottom corners) and the look sheet are approved. Being built now; wiring into the game comes after networking.

## M2: online co-op over ENet (2026-12-16)
- 👤 **Spec:** host-authoritative, clients send InputCommands, ~20 Hz compact snapshots with ~100 ms of client interpolation, client-side prediction of your own wizard, VFX from host events, under ~150 KB/s per client at 600 enemies. Shared XP with your own cards each, the sim paused until everyone picks, a 20 s auto-pick, Choosing/Ready chips. Chests and shrines belong to whoever touches them; objectives are shared with your own augment pick; Second Wind per player. Downed: 30 s bleed-out, 3 s revive. Lobby with a join code, coloured rings and nameplates, teammate HP bars, a co-op scoreboard, and PLAY AGAIN back to the lobby.
- 🤖 **Client is a mirror, not a sim:** on a client `Sim.net_client = true` and the sim never ticks. `NetClient` writes snapshot data straight into Sim's manager arrays, so every renderer, HUD and UI works unchanged. Host events are replayed as the same Sim signals, so VFX, damage numbers and sounds need no network code.
- 🤖 **Snapshot format** (`net/net_codec.gd`): positions are int16 centimetres (±327 m), angles 8/16-bit, and enemies keyed by a 16-bit uid. Snapshots go every 3rd tick (20 Hz) as unreliable-ordered on their own channel. Events and per-player details go reliable on a second channel, inputs on a third. ENet range-coder compression is on, and it saves about 30%.
- 🤖 **High-volume events are capped per snapshot.** Damage numbers are merged per 1.2 m cell (max 40 per window), and hit sparks, deaths and pickups have caps. Pickups are replicated as add/remove events plus positions only while they fly to a player.
- 🤖 **Prediction:** client and host share `Sim.move_player`. Inputs carry a sequence number and the host acks the last one it consumed. The client replays unacked inputs, snaps past a 2 m error and otherwise smooths the error out. Clients send their last 4 inputs in every packet to survive loss. The host consumes one input per tick from a per-player queue of up to 4.
- 🤖 **Render delay:** 6 ticks (100 ms). Other players, enemies and spell objects are interpolated between snapshots, and projectiles are extrapolated.
- 🤖 **Revive numbers:** radius 2.2 m. A revive brings you back at 40% HP with 1.5 s of invulnerability. The bleed-out timer pauses while someone is reviving you. A downed wizard can't move or cast and is not targeted.
- 🤖 **Pause menu in co-op doesn't pause the game** (one player can't freeze everyone).
- 🤖 **Disconnect grace 10 s:** after that, the dropped player's pending picks are auto-answered and their wizard is removed. If the host leaves, clients go to the main menu with "The host left the game". No reconnect yet.
- 🤖 **Join code:** IPv4 + port packed into 48 bits as 10 Crockford base32 characters (`XXXXX-XXXXX`). It carries the host's LAN IP, so internet play still needs the public IP and a forwarded UDP 24680 (or a VPN LAN tool) until Steam relay.
- 🤖 **Lobby:** wizards are picked through the normal wizard select (its button reads CONFIRM). The host is always ready, and START needs everyone ready. Players are named "Player 1–4", with no name entry yet. Slot colours: yellow, cyan, pink, green.
- 🤖 **Enemy scaling with player count is unchanged:** 2–4 players face the solo wave table. Balancing that is a separate pass.
- 🤖 **Measured** (localhost, host + 2 clients, 600 enemies kept topped up):

| | value |
|---|---|
| snapshot size | avg 6.3 KB, max 6.4 KB (about 10 bytes per enemy) |
| per client, before compression | 131–164 KB/s |
| per client, on the wire (ENet, compressed, with headers) | **94–111 KB/s** (target under 150) |
| client download (measured on client) | 121–124 KB/s |
| host sim tick | 4.7–6.2 ms (encode 1.2–1.6 ms per snapshot) |
| FPS, rendered off-screen | host 131, client 142 |
| client corrections | about 1 smooth per 2 s, 0 snaps |

  At normal enemy counts (10–40) it is 4–6 KB/s per client.
- 🤖 **Known limit:** a 600-enemy snapshot (about 6.3 KB) is larger than one UDP packet, so ENet fragments it. On a lossy link a whole snapshot is lost if any fragment drops, and the client then interpolates across the gap. If that shows up in real play, the next step is splitting enemies across 2–3 snapshot parts or interest culling.

## Wizards Volt and Dusk, Graveyard map, late-game readability, occlusion (2026-12-16)
- 🤖 **Volt / Quickstep:** counted for Chain Spark (and its evolutions, kind CHAIN): a cast whose chains reach 3 distinct enemies gives +15% move speed for 2 s; a repeat refreshes the 2 s, never stacks. The bonus is added to `speed_mult` and removed on expiry (decay in `Sim._step_player`), so a co-op client's prediction (which reads `speed_mult` from the player detail) agrees with the host. Other starting spells are not counted: one "cast" has no common hit list outside the chain code. `quickstep` and `second_orbit_every` were added to the detail props.
- 🤖 **Dusk / Second Orbit (user-chosen):** the counted spell is the first glaive spell (Moon Glaive or an evolution), counting only its casts. Every 4th cast marks its glaives; when such a glaive is caught it flies out and back again on the same heading at 50% damage (pop / detonate damage too). A Dusk with no glaive counts her first spell and repeats its 4th cast through the Echo augment's half-power recast (0.5 s later).
- 🤖 **Wizard select:** 6 cards in one row on the 1280x720 canvas (190 px wide, 10 px gaps; it scales up to 1080p). Keys 1-6. The pedestal and the lobby read `WizardDef.all()`, so they need nothing else.
- 🤖 **Map pick:** a step after the wizard select (solo): `MapSelect` (`scenes/ui/menu/map_select.gd`), two cards with a top-down screenshot thumbnail (`assets/maps/*_thumb.png`, cropped to 16:9 without the HUD). BACK returns to the wizard select. The pick is remembered (`GameSettings.map`, `[game] map`). `Sim.map_id` is the map of the next `start_run()` and is not reset by it, so PLAY AGAIN and `restart()` keep the map. The menu backdrop is always the park.
- 🤖 **Co-op map:** the host picks it with a MAP button in the lobby (host only; clients see "Map: X (chosen by the host)"). `Net.map_id` goes to clients with `s_map` on every roster broadcast, and again in `s_start(seed, roster, map_id)`, which sets `Sim.map_id` before `Sim.start_run`.
- 🤖 **`--map=graveyard`** is a dev flag read by Sim and GameSettings; it is also a game flag, so the menu is skipped. `--bot` was added to the menu's game-flag list for the same reason.
- 🤖 **Graveyard polish:** the cobble is now a Voronoi flagstone layout in `graveyard_ground.gdshader` (cell size and grid rotation drift with position, per-stone gap width, sunken, mossy and missing stones, wobbly edges). The chapel mesh was rebuilt: wall slabs with stone courses instead of stacked cubes, a pointed gable about 7.9 m high with a round window and two arched windows, a rounded tower shell, and a floor of irregular flagstones.
- 🤖 **Graveyard systems:** chests (15 to 20 bought), shrines (all 6 buffs), objectives (2 to 3), swarms, rings, the boss and the bot ran with no script errors on seeds 1, 3 and 7 (`--bot=skilled --map=graveyard`: seed 1 WIN 20:19; seeds 3 and 7 died at 12:41 and 12:10 to a hexer and a burrower, so the graveyard is a little harder than the park, about 1 win in 3 against 4 of 5).
- 🤖 **Damage numbers:** pool 60 > 25. With more than 100 enemies only crits and hits of at least 60% of a typical normal enemy's max HP (`defs[0].max_hp` x wave growth, so it works on a client too) show, at most 14 new numbers per second; life 0.8 > 0.5 s and size x0.7 at 400+ enemies. A new number is jittered (x0.8, z0.5) and stacked 0.55 m upward while another one sits within 0.9 m.
- 🤖 **VFX in a crowd:** `Vfx.crowd` (0 at 100 enemies, 1 at 400) halves particle counts, cuts the nova's crystals (ice shards and the wedge crown) another 55% and takes 40% off every particle and anim-quad alpha. Player VFX within 3 m of a hostile telegraph, zone or line get 45% alpha and 60% particles (hostile bursts pass `"hostile": true` and are exempt). Orbit crystals (Grand Orrery) shrink 30% and lose their halo at crowd >= 0.5. The telegraph decal material has `render_priority` 60, so it draws after every other transparent effect.
- 🤖 **XP curve:** levels up to 25 are the old curve; above 25 each level costs `late_xp_coef * (level - 25)^2` extra (`ProgressionConfig.late_xp_*`: start 25, coef 4.0, power 2.0).

| skilled bot, park, 5 seeds | level @1 / 3 / 5 / 10 / 15 min, before | after | result (same both) | level at the end, before > after |
|---|---|---|---|---|
| seed 1 | 3 / 7 / 19 / 49 / 83 | 3 / 7 / 19 / 42 / 56 | WIN 20:18 | 112 > 66 |
| seed 2 | 3 / 7 / 17 / 46 / 71 | 3 / 7 / 17 / 40 / 51 | WIN 19:46 | 112 > 66 |
| seed 3 | 2 / 6 / 17 / 43 / 77 | 2 / 6 / 17 / 39 / 54 | WIN 19:55 | 113 > 66 |
| seed 4 | 3 / 8 / 18 / 52 / 86 | 3 / 8 / 18 / 43 / 57 | WIN 21:08 | 130 > 71 |
| seed 5 | 2 / 6 / 15 / 51 / 91 | 2 / 6 / 15 / 43 / 59 | DEAD 19:36 | 117 > 67 |

  Wins and the exact kill counts are identical before and after (4 of 5): a skilled build is complete by about level 36, so the extra levels were dead picks. Levels at 15:00 went from 71-91 to 51-59.
- 🤖 **Occlusion:** map props (`_solid_mat` of both maps: boulders, trees, chapel, crypts, lanterns, fences) use `prop_fade.gdshader`, the old vertex-colour look plus a screen-door dither: a fragment within a cylinder (full at 1.3 m, gone at 3.0 m) around the camera to local-wizard sight line, and at least 0.6 m in front of the wizard, is discarded 88% of the time. The camera and wizard positions go in as two global shader parameters (`occ_cam`, `occ_pos`, added at runtime by `OcclusionFade`, so project.godot is untouched), set every frame by `CameraRig` from the local player (co-op: your own wizard). They are reset when the rig leaves the tree (menu backdrop: off). Cost is one distance test per prop fragment. Known side effect: the shadow pass uses the same test, so a faded prop's shadow is dotted too.
- 🤖 **Tests:** kit_test got 12 checks for Volt and Dusk (starts, Quickstep trigger / refresh / expiry / needs 3 hits / other wizards, Second Orbit launches and half damage / no-glaive fallback). flow_test now picks Rime, Volt and Dusk and walks the map pick (BACK, park, graveyard, park).
- 🤖 **Android touch (2026-12-16):** touch UI turns on for Android/iOS, a reported touchscreen, or `--touch`. One `TouchControls` layer (layer 5) tracks fingers by index: floating joystick on the left half (96 px radius, 18% dead zone, output rescaled so it starts at 0), DASH bottom-right, PAUSE top-right below the HP bar. It writes `TouchMode.move` / `dash_queued`, which `LocalInput` folds into the same InputCommand as the keyboard, so sim, net and replays are untouched. Real mouse events stand in for a finger only when they are not emulated from touch (device id check), so a Windows touch laptop does not double-fire.
- 🤖 **Card taps:** in touch mode a card needs two taps (select, then pick), nothing is pre-selected, and the existing 350 ms input grace stays. BANISH on touch needs a selected card (hint text otherwise). No separate confirm button: the second tap is the confirm. Hover-grab-focus is off in touch mode (it would select on the first tap and make the second tap an instant pick).
- 🤖 **Scaling:** stretch `canvas_items` + `expand` at 1280x720 (was no aspect setting). Layouts keep their size; only touch-mode buttons and settings rows grow (min 64 px). The window-size / fullscreen rows are hidden on phones. Notch handling: HUD, co-op chips, main menu and touch layer are inset by `DisplayServer.get_display_safe_area()` converted to viewport units; other panels are centred and need no inset.
- 🤖 **Graphics preset:** LOW is the Android default, HIGH on desktop, saved in settings.cfg (`display/graphics`). LOW: 0.75 render scale (bilinear; FSR1 is Forward+ only), MSAA off, SSAO and glow off, single orthogonal shadow cascade (2048 atlas, 55 m), VFX particles x0.6, every 2nd tuft/flower (cosmetic MultiMesh filter, after the map RNG so layouts do not shift), 12 damage numbers instead of 25, 60 fps cap. The post-grade shader (LookPost) stays. SSAO is now only enabled on Forward+ in `arena.gd` and `look_presets.gd`.
- 🤖 **Sim.PROGRESSION is a `static var`, not a `const`:** the editor folds a const before the .tres script is attached and printed parse errors for sim.gd during `--import` and the export. `occlusion_fade.gd` already used a static flag instead of `global_shader_parameter_get_list()`.
- 🤖 **Icon:** 512 px `icon.png` = magic bolt on a navy rounded square with a cyan edge; 192 px launcher icon; adaptive foreground (bolt at 60% inside the safe zone) and a plain navy background. Debug APK stays arm64-v8a only.

- 🤖 2026-12-16: phone grey screen = `main.gd` failed to parse in exports because `tests/*` (holding `AutoBot`, `tests/bot.gd`) was excluded. Fix: export now excludes only test scenes/probes. Verified by running the exported pack on PC. Renderer kept on Vulkan Mobile.
