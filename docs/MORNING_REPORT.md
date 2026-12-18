# Morning report: overnight build (2026-12-16)

Good morning! Overnight I worked through the gameplay roadmap (`docs/OVERNIGHT_ROADMAP.md`). Phases 1–8 are all done, including a final balance follow-up (8b).

- **Your input vs mine:** `docs/DECISIONS.md` logs every decision as 👤 yours, 🤖 mine or 🤝 approved. Everything marked 🤖 is open for you to overrule.
- **Rollback:** before each phase I copied `godot/` to `snapshots/`. Copy a folder back over `godot/` to undo everything after that point.

| Snapshot | State it holds |
|---|---|
| `1216-0027-pre-overnight` | before anything tonight |
| `1216-0041-phase1-kits` | after the spawner, rarity and your tuning |
| `1216-0058-phase2-build` | after wizard kits |
| `1216-0122-phase6-fusion` | after the build layer |
| `1216-0220-phase3-loot` | after fusions and evolutions |
| `1216-0248-phase4-enemies` | after loot and juice |
| `1216-0354-phase5-shrines` | after enemies and the boss |
| `1216-0426-phase8-balance` | after shrines and objectives |
| `1216-0512-phase8b` | after the first balance pass |

**How to play:** use the Start Menu shortcut "Spell Survivors". The flow is PLAY → pick a wizard → run, and Esc opens pause (with the Grimoire inside).

## What's in the game now

### Your playtest notes, applied (0a)
- **Speed:** walking speed is halved (4.5 → 2.25), and everything else is scaled to match (enemies, charger dash, caster shots, gem pull). The dash keeps the same distance; it's slower but lasts longer.
- **XP:** about half as fast. In the bot run you reach level 6 at 1 min (was 11) and level 53 at 10 min (was 107).
- **Orbit:** starts with **one** bolt. When you have several bolts, each one aims at a different enemy. Bolt range is now 9 (was 14).
- **Spawner v2:** a 21-row wave table with a slow build-up: about 11 enemies at 1:00, ~115 at 5:00 and ~300 at 10:00, reaching the 600 cap at 18:00.
- **Events:**
  - Imp swarm lines run across the screen at 3:30, 7:30, 11:30 and 15:30.
  - Elite ambushes come at x:30 on odd minutes.
  - Enemy rings close in on even minutes.
  - The boss arrives at 19:00.
- **Card rarity:** Common, Rare, Epic and Legendary. Luck and run time push the odds up.

### Animations (0c, 0e)
- **Wizards:** procedural idle, walk waddle, cast, dash, hurt flinch, death (the hat flies off) and level-up, plus a fidget per wizard.
- **Enemies:** a cheap shader walk (waddle, bob, squash) with a gait per type. It holds 600 enemies at 144 fps.

### Wizard kits (phase 1)
- **New spells:**
  - Fireball: lobbed, explodes, burns and leaves a fire pool.
  - Chain Spark: jumps 2–4 times and briefly stuns.
  - Thornline: spikes along your facing that root enemies. It auto-aims when you stand still.
- **Passives:**
  - Orbit, *Arcane Echo*: every 5th cast repeats.
  - Kiln: burn spreads when a burning enemy dies.
  - Rime: chill lasts ×1.5.
  - Clover: regen.
- **Starting spells:** Kiln starts with Fireball and Clover with Thornline.

### Build layer (phase 2)
- **Slots:** 4 spell slots and 4 tome (passive) slots, shown top-left on the HUD. Spells now go up to **level 8**.
- **Tomes:** 10 new ones: area, damage, duration, projectiles, crit, luck, curse (harder enemies for more XP and gold), XP, armor and regen.
- **Reroll, skip, banish:** 2 rerolls, 1 skip and 1 banish per run (R/S/B).
- **New spells:** Spirit Beam, Moon Glaive (a boomerang) and Wisp Familiar (a pet).

### ⭐ Fusions and evolutions (phase 6): your core mechanic
- **Fusion (Kirby-style):** once two spells are both at **level 8**, a gold FUSION card can appear. It merges them into a new spell and **frees a slot**. 13 fusions are built:
  - Satellite Battery, Arc Bolt, Meteor Lance
  - Blizzard Halo, Tesla Ring, Steam Burst
  - Thunderclap, Wildfire Vines, Frost Garden
  - Storm Comet, Prism Pulse, Crescent Halo, Ember Sprites
- **Evolution (VS-style):** a level-8 spell plus its matching tome at level 5 gives a prismatic EVOLUTION card. 9 evolutions are built:
  - Starfall Volley, Grand Orrery, Permafrost
  - Cataclysm, Storm Lord, Worldroot
  - Radiant Lance, Eclipse Glaive, Wisp Choir
- **HUD hints:** a gold glow means two spells can fuse; cyan means a spell can evolve.
- **Grimoire:** in the pause menu, it remembers what you've discovered and shows the rest as "???".
- **Icons:** Astra drew all of them.
- **Not built yet:** 5 fusions from the design table (Shatter Shot, Seed Shot, Sun Wheel, Bramble Guard, Living Conduit).

![fusion card](../godot/shots/fusion_card.png)

### Loot and juice (phases 3 and 7)
- **Gold, chests and pickups:**
  - Gold drops from kills.
  - Every elite drops a free chest with 1, 3 or 5 upgrades, and it prefers a fusion or evolution when one is available.
  - 10 map chests can be bought with gold.
  - Rare pickups: food, magnet, bomb and freeze.
- **Feedback:** damage numbers (crits are big and orange), light screen shake, hit-stop on big moments and a red flash when you're hurt. Each can be turned off in Settings.
- **Second Wind:** your first death revives you at 50% HP with a knockback blast.

### Enemies and boss (phase 4)
- **Warnings:** every attack shows a red ground marker first, and it is always timed so you can walk out at your speed.
- **New enemies:**
  - Bloater: explodes on death and hurts the horde too.
  - Spitter: acid mortars.
  - Hexer: draws a line, then fires a beam down it.
  - Splitter: splits into 3 small ones.
  - Warden: shields nearby allies.
  - Burrower: erupts under you.
  - Totem: fires rings of slow shots.
- **Elite traits:** Volatile, Molten, Hasted, Shielded, Vampiric and Summoner, with the name shown above the elite.
- **Brute King (19:00):**
  - Phase 1: slams.
  - Phase 2: charges that leave rock walls behind.
  - Phase 3: meteor rain.
  - Killing him wins the run. If he's still alive at 20:00, unkillable Shades hunt you.

![boss](../godot/shots/p4_boss_p3.png)

### Map interactables (phase 5)
- **Charge shrines:** 6 on the map. Stand inside until it fills, then pick 1 of 3 permanent buffs.
- **Curse shrines:** 3 dark obelisks that give a free reward plus a permanent curse stack.
- **Team objectives:** they start at 2:30 and come every 2.5–3 min. Types: hold the circle, destroy totems, defend the crystal, or a timed hunt.
- **Augments:** clearing an objective earns one. There are 8, all mechanical (no elements): Extra Shot, Split, Detonate, Pierce, Homing, Echo, Bigger and Rapid. Each spell can hold 2, and they carry through fusion and evolution.

### Balance (phase 8)
- **Autoplay bot:** `--bot=skilled|careless` plays full real runs headless, at about 1–2 min per 20-min run.
- **After tuning:**
  - Skilled bots win 6 of 10 runs and kill the King at about 19:35. The fight usually lasts 35–70 s.
  - Careless bots still died too early, around 5 min; phase 8b improved that (see below).
- **Changes:** ranged and contact damage nerfed, boss HP ×3, the dominant fused and evolved spells trimmed, and the frost visuals toned way down.
- **Performance:** 142–144 fps in late game (the display caps at 144).

### Balance follow-up (phase 8b)
- **Survivability:** player HP is now data in `player_config`. It went from 100 to 130, invulnerability after a hit from 0.5 to 0.6 s, and pickups drop twice as often before 8:00.
- **Bot results now:** careless bots die at a median of 7:45 (was 5:15), and skilled bots still win 6 of 10.
- **Spell dominance:** Bolt, Chain Spark, Thornline and Moon Glaive get bonus damage at levels 5–8, and the strongest fusions and evolutions were trimmed again. The single biggest spell now does 39–71% of a build's damage (it was 38–90%); in 8 of 10 skilled builds it stays at 47% or below.
- **Gold sink:** every 3 min, up to 3 opened map chests come back, and they keep getting pricier.
- **Snapshot:** the final state is in `1216-0534-final-morning`.

![late game](../godot/shots/p8_lategame.png)

## Please review / decide
1. **Playtest the half-speed feel and the dash.** I scaled everything by your note, but no human has played it yet.
2. **Fusion unlock at 8+8.** Is it too late in a 20-min run? I haven't measured when the first fusion usually shows up; check during a playtest.
3. **Fused and evolved spells still dominate damage.** Should base spells stay relevant late, or is "fusions take over" the intended fantasy?
4. **Picks I made for you, each easy to change:**
   - Orbit's passive (Arcane Echo).
   - Evolution pairings (e.g. Moon Glaive + Armor).
   - Max level 8.
   - Objective cadence.
   - The "Gardener's Shades" after 20:00.
5. **Things that look rough:**
   - The burn tint reads muddy on purple enemies.
   - The Warden's shield dome is big.
   - Trees can hide the defend-crystal objective.
   - The grass tufts read dark and big; this is from before tonight.
6. **Not done:** networking/co-op, menus beyond what existed, meta progression, and the 5 remaining fusions.

## Dev flags (handy for testing)
- **Wizard and build:**
  - `--wizard=kiln`
  - `--loadout=bolt:8,orbit:8`
  - `--tomes=area:5`
  - `--fuse=bolt+orbit`
  - `--evolve=bolt`
  - `--augment=bolt:split`
  - `--allspells`
- **Enemies and events:**
  - `--king` (spawns the boss)
  - `--spawn=bloater:5`
  - `--objective=hold`
- **Bot and stress testing:** `--bot=skilled`, `--bot=stationary` / `--bot=wander` (balance probes: never moves / walks straight lines through hordes; both pick upgrades like the skilled bot), `--stress=600`, `--wavetest`.
- **Run start (2026-12-17):** `--no-drop` skips the run-start drop (old instant start); `--shot-ticks=N` runs exactly N physics ticks before `--shot` (the drop frames are at ticks 50 / 85 / 93 / 130).
- **Tests:** `tests/kit_test.tscn` (500+ checks) and `tests/flow_test.tscn` both pass.
