# Enemy Mechanics — "things you have to dodge" (design doc)

Status: **implemented in phase 4** (2026-12-16; design 2026-12-15). Tunable numbers live in `content/enemies/*.tres` and the constants at the top of `core/enemy_manager.gd`. Inspired by **Diablo** and **Path of Exile**: we take the *mechanics* (telegraphs, ground effects, elite modifiers, death effects), not their designs or names.

## Principles
- **Everything dangerous is telegraphed.** A ground marker, a wind-up pose or a sound comes first, and the damage follows 0.4–1.2 s later. If you die, it should feel like your fault.
- **The horde is the pressure and the specials are the puzzle.** Most enemies just walk at you; about 10–20% do something you have to read and react to.
- **Read at a glance:** hostile effects are always warm (orange/red/magenta), and player spells are always cool (see `art/concepts/vfx/08_spell_palette_overview.png`).
- **Sim-side and network-ready:** every attack is a sim entity (a hazard with position, radius, timer and damage) that the host owns, and clients just draw it from events.

## Telegraph language (shared across all enemies)
| Marker | Meaning |
|---|---|
| Red circle filling up on the ground | Something lands here when it's full (slam, meteor, eruption). |
| Red line or arrow | A charge or beam is coming along this line. |
| Red cone | A frontal swipe or breath. |
| Pulsing outline on the enemy | It's about to explode or do something on death. |
| Purple swirl on the ground | A persistent zone (poison, curse) appears here. |

## Claimed ground (2026-12-17, playtest pass)
Standing still is punished by the map itself, not by an enemy: a wizard who stays inside a 2.2 m circle for 6 s (shortening to 4.5 s late) gets a telegraphed strike on the spot (1.9 m radius, at least the walk-out time of warning, orange DANGER circle) that leaves a short puddle. Any movement resets it, so it can never hit a walker. Numbers: `WaveConfig.claim_*`, code `Sim._tick_claims`.

## Hazard types (building blocks, reusable by many enemies)
1. **Ground slam:** a circle telegraph, then burst damage. *(Brute)*
2. **Line charge:** a straight dash that's already in the game. *(Charger)*
3. **Projectiles:** slow orbs already in the game, plus fan, spiral and ring patterns that are bullet-hell lite. *(Caster)*
4. **Beam:** a thin line tracks you slowly, locks, then fires. Step out of the line.
5. **Persistent ground zones:** poison or fire puddles that block an area for a few seconds. This changes where you can kite.
6. **On-death effects:** the enemy explodes after a short delay, leaves a puddle, or splits into smaller ones. This makes killing a choice of *where*.
7. **Walls / barriers:** an enemy summons a short wall line that cuts off your escape route.
8. **Pull / push:** an enemy yanks you toward it or knocks you back. Use sparingly.
9. **Mortar:** a lobbed shot with a circle telegraph where it'll land, fired from range.
10. **Auras:** an enemy buffs nearby enemies (speed, shield, regen), so kill it first.

## New enemy roster (proposals)
| Enemy | Role | Mechanic you have to handle |
|---|---|---|
| **Bloater** | Horde | Walks at you slowly. On death it pulses for 0.8 s, then explodes in a circle. Kill it away from you, or let it chain into the horde. |
| **Spitter** | Ranged | A mortar that lobs 3 globs with landing circles, leaving short poison puddles. |
| **Splitter** | Horde | Splits into 3 small fast ones on death (once). |
| **Warden** | Support | An aura that shields nearby enemies (a visible bubble). Kill it first. |
| **Hexer** | Caster | Draws a red line, then fires a beam along it 1 s later. Sidestep. |
| **Burrower** | Ambush | Goes underground (a dirt-trail telegraph), then erupts under you in a circle. |
| **Wallweaver** | Control | Summons a 6-unit wall of thorns or stone that lasts 4 s, cutting off kiting lanes. |
| **Totem** | Static | Spawned by elites. Pulses rings of projectiles until it's destroyed. |
| **Broodmother** *(built 2026-12-18)* | Horde / mid-game | A big pink brood of four lobes. Dies into 2 brood spawn (medium), each of which dies into 2 brood mites (small, quick). Every stage pops outward with a crack-apart burst, so the split is readable. Kill the mites with area spells. |
| **Centipede** *(built 2026-12-18)* | Mid / late | 8 to 12 segments behind a weaving head. Each segment has its own HP. Kill a tail or body segment and the rest snap together into one shorter centipede; kill the head and the next segment becomes the head. It speeds up as it shrinks. Gems for each segment, a bonus when the last one dies. |

## Elite modifiers (Diablo/PoE-style "affixes")
Any enemy can roll 1 modifier, or 2 late in a run or on events, with the modifier name shown above it:
| Modifier | Effect |
|---|---|
| **Volatile** | Leaves an exploding orb on death. |
| **Molten** | Leaves a fire trail behind it. |
| **Frozen** | Periodically drops ice bombs around itself that burst after a delay. |
| **Arcane** | A slow rotating beam spins around it. |
| **Vampiric** | Heals from hits and nearby kills. |
| **Shielded** | Takes reduced damage until a shield pops. |
| **Hasted** | +40% speed. |
| **Summoner** | Spawns small adds every few seconds. |
| **Teleporter** | Blinks next to you after a telegraph flash. |
| **Mirror** | Splits into decoys when hurt. |

## Bosses (multi-phase, telegraph-heavy)
- **Pattern:** 2–3 phases. Each phase adds a hazard type, phases change at HP thresholds, and the arena changes too (puddles, walls, adds).
- **Example, the Brute King (19:00 boss):**
  - P1: slams with circle telegraphs.
  - P2: charges across the map, leaving rock walls behind.
  - P3: enraged meteor rain with lots of landing circles, while the horde keeps coming.

## The Hollow Sexton (Graveyard boss, 19:00)
Status: **implemented** (content pass, 2026-12-17). Data: `content/enemies/hollow_sexton.tres` (`boss_kind = 1`), the map points at it with `MapDef.boss` (graveyard only; the park keeps the Brute King; `WaveDirector.boss_override`). Script: `EnemyManager._sexton_desire` and friends. Model: `tools/build_models_p6.gd` (`models/build.sh` runs it) -> `models/hollow_sexton.mesh.res`, 822 tris, drawn at scale 1 like the King.

**Theme.** The dead groundskeeper of the cemetery: a tall hooded wraith, near-black robe, an empty face with two green eyes, bone ribs through the chest, an iron **spade** planted in his right hand and a bronze **bell-lantern** on a hook staff in his left. Three souls circle him. Ghost green + bone + bronze on a dark robe, so he is the one cold-green, bright-bronze thing against the teal ground and the plum horde.

**Shell (same as the King).** 700 base HP (the same boss multipliers), phases at 66% / 33% (a short ROAR pause on each change, `boss_phase` event, +20% speed per phase), killing him wins the run, still alive at 20:00 means Shades. He drifts toward you slowly and **stands still while any telegraph is filling**.

**Telegraph language (unchanged).** Red = damage lands here. Purple filled circle with no red edge = a grave mark: harmless itself. A purple swirl that stays = a mist zone.

| Attack | What you see | Safe spot | From |
|---|---|---|---|
| **Open Graves** | one red circle under you (led a little) plus 3 more (4 in P2, 5 in P3) ringed around it, filling one after another. Each burst leaves a purple mist zone (7 dps, 3.5 s) | outside every circle; the zones are the lasting cost, so move off them | P1 |
| **Spade Fan** | three red lines from him: the middle one swings after you, then locks 0.7 s before it fires; the two others stay at +-35 deg and fire 0.5 s later | between the lines, or step sideways out of the locked one | P1 |
| **Bell Toll** | a big red circle around him (r 5.5), and 8 smaller red circles on a ring around it (r about 10) | first leave the inner circle, then stand in the **band between the inner circle and the ring** (or in a gap between ring circles) | P1 |
| **Raise Dead** | 5 purple grave marks around you (no damage); when they fill, 2 ghouls climb out of each | kill or kite the ghouls; you are never hit by the marks | P2 |
| **Dirge** | he stops and tolls: two arms of red circles wind outward from him in a spiral, one every 0.24 s (15 steps, r 3.5 to 15) | the gaps between the arms; because the circles appear in order, moving along the spiral keeps you clear | P3 |

Attack order (repeats): **P1** graves, spade, toll. **P2** graves, raise dead, spade, toll. **P3** dirge, graves, spade, raise dead, toll. The pause between attacks shrinks by 0.5 s per phase.

**Fairness.** Every circle uses `HazardManager.fair_delay` (never shorter than the walk out of it plus a margin), every line is at least its half width / player speed + 0.2 s, and kit_test checks all of them while the boss fights. Damage: circles 20 to 24, lines 26, dirge circles 15 (the player has 130 HP).

**Co-op.** Everything is a sim hazard or a deferred spawn, so it is host-owned and rides the existing `hazard_fired`, `boss_phase` and enemy snapshots. The aim point is the nearest player.

## Centipede rules (built 2026-12-18)
- One `Chain` per centipede in the enemy manager (uids head first). Each segment is an ordinary SoA enemy (own HP, own hit circle, `cyc` = chain id, `aux` = rank), so every spell, chain, nova and mod already works on it. Only the head steers; the followers are pulled to within `seg_spacing` of the one ahead (a rope), so a gap closes at `snap_speed` u/s (a visible snap, not a teleport) and there can never be two centipedes.
- Types by position: rank 0 uses the head type, the last the tail type, the rest the body type; killing a segment re-types the new ends.
- Status: a chill slows by the chain average; the head holds still when it or at least half the segments are rooted or stunned (a rooted tail alone does not stop it, so it cannot be locked down by one hit).
- Knockback on a body segment moves the head at 35 percent, once per chain per blast, so area knockback cannot tear it apart or fling the whole line.
- Speed: x(1 + 0.6 * fraction lost). Reward: the segment's own gem, plus `finish_gems` (6) when the last dies.
- Net: segments are plain enemies in the snapshot; no chain state is sent. A client draws what it is sent.

## Map events (built 2026-12-18)
Two short twists, host-decided (`MapEventManager`) and replicated through `map_event_started` / `map_event_ended`, announced with the RunBanner. Roughly 4 per run (first at 2:20 to 3:20, then every 3.5 to 5 minutes, none after 17:00, none while an objective or a boss is up, none with waves disabled).
- **Gold rush** (20 s): 65 percent of kills drop a coin (normally 10 percent) and elites drop twice the coin. A golden edge glow and glints show it.
- **Treasure goblin**: a tough goblin (HP 240 x minute growth x the elite co-op row) appears 7 to 9.5 units from a wizard, runs from all wizards (nearer ones weigh more, so two wizards on opposite sides can pin it), weaves round props, sprints for 0.9 s when someone gets within 3.4 units, and deals no damage. Each hit sheds a coin. After 35 s it steps into a portal and is gone (a taunt banner). Killed: a big golden chest (3 items) and 14 coins. A gold arrow at the screen edge shows where it is and how many seconds it has left.

## Events tie-in (map events)
Events can spawn special enemy packs: a guarded chest gets an elite with 2 modifiers, a cursed totem gets Totems plus a Warden, and a boss ring gets a mini-boss with phases.

## Build order (suggestion)
1. A generic **hazard system** in the sim: telegraph, then a delayed hit, plus persistent zones, synced as events. Everything above is built on it.
2. Bloater, Spitter and Hexer, which cover on-death effects, mortar and beam.
3. An elite modifier framework with 4 modifiers: Volatile, Molten, Hasted, Shielded.
4. Boss phases for the Brute King.
5. The rest as content.

## Difficulty pass (2026-12-18)
- Knockback is limited per enemy (`WaveConfig` `knock_cooldown` 0.6 s, `knock_max` 4 u/s, `EnemyDef.knock_resist`: brute 0.5, warden 0.7, broodmother 0.5, bloater 0.3, charger 0.2).
- Chasers (CHASE and CHARGER behaviours) get extra HP from 6:00 and a crowd controller from 9:00 so the crowd reaches the wizards; ranged types keep the old HP curve.
- Elites stomp (a telegraphed circle at the nearest wizard within 5 u, every 7 s; champions do not) and enrage under 50 % HP (x1.3 speed, x1.25 contact damage). Their HP follows the team's damage (about 18 s for an elite, 22 s for a champion).
- The bosses have four phases and both arrive at 17:00 now (the table's boss row moved up from 19:00). See `DECISIONS.md` "Difficulty and boss pass".
