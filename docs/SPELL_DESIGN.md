# Spell Design — Fusion & Attack Styles (design doc, not yet scheduled)

Status: **fusions (all 18), evolutions and the Grimoire are implemented** (phase 6, 2026-12-16; the last five fusions in the content pass, 2026-12-17); the rest (Doubling, Duo fusions, map loot) is still design. See "Implemented in phase 6" at the end.

## Inspirations (what we take — mechanics only, no names/content copied)
| Game | What we borrow |
|---|---|
| Vampire Survivors | Auto-casting weapons; level a spell to max, then **evolve** it with a matching passive; elites drop chests; limited slots force choices. |
| Kirby 64 | **Mixing two powers into a hybrid** with its own identity; *every* pair is valid, so discovering combos is a reward in itself; doubling the same power makes a super version. |
| Megabonk | 3D arena loot: **chests and shrines placed on the map**; upgrade **rarity tiers** (rolls can be better than usual); global "tome" stat boosts that affect every spell. |

## Core rules
- **Slots:** 4 spell slots + 4 passive (relic) slots per wizard.
- **Levels:** each base spell goes Lv 1 → Lv 8 (raised from 5 in phase 2); fused spells go Lv 1 → 5, evolved spells Lv 1 → 3.
- **Fusion:** when two spells you own are both **Lv 8** (max), the level-up picker can offer a gold **FUSION** card. Taking it merges them into one fused spell (Lv 1 of the fusion, up to Lv 5), and **frees a slot**.
- **Doubling (Kirby-style):** a Lv 8 spell + a **Twin Rune** (rare drop) becomes its *Doubled* form, a bigger version of the same idea.
- **Ascension (VS-style):** a fused spell + its matching relic at max becomes **Ascended**, the final form with a big visual change. That's an optional third tier and can come later.
- **Discovery:** a **Grimoire** screen logs every fusion found; unknown ones show as "???" with an element hint.

## Base spells (6), one archetype each
| Spell | Element | Archetype | Status |
|---|---|---|---|
| Magic Bolt ✅ | Arcane | Auto-aimed projectile | — |
| Arcane Orbit ✅ | Arcane | Orbiting shards | — |
| Frost Nova ✅ | Frost | Burst around the player | Chill (slow) |
| Fireball ✅ | Fire | Lobbed AoE + burning pool | Burn (DoT) |
| Chain Spark ✅ | Storm | Jumps between enemies | Shock (stun tick) |
| Thornline ✅ | Nature | Line of ground spikes along move direction | Root |

✅ = already in the game.

**Status combos** (any source): Chill + Burn = *Shatter* (bonus hit); Shock + Chill = *Freeze* (brief stop); Root + Burn = *Wildfire* spread.

## Fusion table (15 pairs, all valid)
| + | Fusion | Idea |
|---|---|---|
| Bolt + Orbit | **Satellite Battery** | Orbiting shards fire bolts outward on their own. |
| Bolt + Nova | **Shatter Shot** | Bolts burst into mini frost novas on hit. |
| Bolt + Fireball | **Meteor Lance** | Piercing flame bolts that leave a burning trail. |
| Bolt + Chain | **Arc Bolt** | Each bolt chains to 3 extra enemies. |
| Bolt + Thorn | **Seed Shot** | Bolts plant thorn bushes where they land. |
| Orbit + Nova | **Blizzard Halo** | A ring of ice orbits you and slows everything inside. |
| Orbit + Fireball | **Sun Wheel** | Flaming shards spiral out and boomerang back. |
| Orbit + Chain | **Tesla Ring** | Lightning arcs between the shards and zaps anything crossing. |
| Orbit + Thorn | **Bramble Guard** | A thorn shell that knocks enemies back. |
| Nova + Fireball | **Steam Burst** | The nova leaves a scalding mist cloud (DoT + slow). |
| Nova + Chain | **Thunderclap** | The nova stuns, then arcs leap out from its edge. |
| Nova + Thorn | **Frost Garden** | The nova raises a ring of ice spikes that last a few seconds. |
| Fireball + Chain | **Storm Comet** | The fireball lands, then lightning keeps striking its pool. |
| Fireball + Thorn | **Wildfire Vines** | Burning vines creep forward across the ground. |
| Chain + Thorn | **Living Conduit** | Rooted enemies conduct lightning to their neighbours. |

Doubled forms (one line each, later): Bolt → *Barrage*, Orbit → *Twin Rings*, Nova → *Avalanche*, Fireball → *Inferno*, Chain → *Tempest*, Thornline → *Overgrowth*.

## New base spells (2026-12-18)
Eight spells added to the card pool as ordinary base spells (Lv 1-8, same upgrade structure, offered on level-up like the others). All data-driven `SpellDef` .tres in `content/spells/`, listed in `ProgressionConfig.spell_pool` (now 16). New `SpellDef.Kind` values are appended (numbers are stored in .tres files): TENTACLE 9, GARLIC 10, TRAIL 11, BLASTS 12, MEGABOMB 13, TRAPS 14, RICOCHET 15, TIMEBOMB 16. `SpellDef.enabled` (default true) takes a spell out of every hand: **Time Bomb is the "maybe" spell, set `enabled = false` in `content/spells/time_bomb.tres` to switch it off**. None of them has a fusion or evolution except Traps (below); a max-level spell with no recipe simply never shows a recipe card or glow.

| Spell | Lv 1 | Lv 8 | Best tome (sanity check only, nothing is linked) |
|---|---|---|---|
| Tentacle Slap | 1 tentacle, 22 dmg, 52 degree arc, heavy shove, cd 1.5 s | 8 tentacles (each picks its own target), 53 dmg, 107 degree arc, cd 0.97 s | Cooldown |
| Garlic | ring r 2.6, 4 dmg per 0.5 s tick inside only, slight push | r 4.8, 40 per tick; ring of runes, floating cloves (3 -> 7) | Area |
| Trail | orange fire patches left while walking (r 1.1), 36 dmg per tick, last 2.4 s | r 1.65, 175 per tick, last 7.1 s | Duration |
| Delayed Blasts | marks 3 foes, each blasts after 0.9 s (r 1.5, 28 dmg), cd 2.4 s | 6 marks, r 2.7, 116 dmg, cd 1.56 s | Area |
| Mega Bomb | one huge slow bomb at the biggest crowd every 10 s (r 4, 120 dmg) | 2 bombs, r 6, 708 dmg, cd 7 s | Damage |
| Traps | a trap behind the wizard while walking; arms after 0.6 s, bursts (r 2, 70 dmg, 0.8 s root) when a foe steps on it, cd 1.4 s | 4 traps per cast, r 2.8, 364 dmg, cd 0.91 s | - (evolves alone) |
| Ricochet | a big pink ball hits 4 foes in a row (3 bounces), 13 dmg | 2 balls, 7 hits each (6 bounces), 29 dmg | - |
| Time Bomb | 1 bomb sticks to a foe, 2 s countdown, then blasts (r 2.2, 28 dmg), cd 2.6 s | 4 bombs, r 3.3, 87 dmg, cd 1.7 s | - |

Rules and numbers as built:
- **Tentacle Slap:** `count_every 1`: one tentacle per level. Each picks one of the nearest foes (fans out around the aim with fewer foes than tentacles); half-arc is `radius_at(level)`, capped at 1.35 rad; the hit lands `SLAP_DELAY` (0.22 s) after the event, staggered 0.07 s per tentacle. `EnemyManager.blast_arc` damages a wedge and shoves (bosses not at all, elites half). Fast cooldown matters most (cd 1.5 s).
- **Garlic:** not cast on a cooldown: `SpellSystem._garlic` ticks `hit_cooldown` (0.5 s, scaled by Rapid) and hits everything inside `radius_for` (Area tome, Bigger). Dead wizard = no ward. Visual: rune ring + hexagram on the ground (`spell_ground.gdshader` kind 4), pale cloves floating round the ring and a small bulb charm by the wizard.
- **Trail:** drops a patch every `range` (0.8) units walked; none while standing still. Patches live `duration_at(level)` (2.4 s at Lv 1, 7.1 s at Lv 8, scaled by the Duration tome) and hurt every `hit_cooldown` (0.35 s) what stands in them. Capped at 90 live patches (`TRAIL_MAX`).
- **Delayed Blasts:** marks the foes nearest the wizard (not already marked), staggered 0.12 s; a ground telegraph (outer ring, converging ring, fill that brightens) for the 0.9 s fuse, then a blast.
- **Mega Bomb:** aims at the foe with most neighbours within the blast radius (cluster centre), flight 0.9-1.7 s by distance, ground target ring + hatch the whole flight, a huge shadow-casting bomb mesh that arcs high, shockwave + scorch + screen shake on impact.
- **Traps:** drop point behind the wizard (opposite its facing); standing still never stacks traps (`TRAP_REARM_GAP` 1.3; the cooldown stays ready); cap 10 per player (`TRAP_CAP`, oldest goes). A trap fades after `duration` (22 s). Chartreuse sigil plate that dims while arming.
- **Ricochet:** an ordinary projectile with the `F_BOUNCE` flag: after each hit `ProjectileManager._bounce` re-aims it at the nearest of the three nearest foes it has not just hit (`BOUNCE_RANGE` 7) and extends its life; `pierce` = number of bounces (Piercing augment adds 2), hits = pierce + 1. Straight light streak between hops (not lightning, to stay apart from Chain Spark).
- **Time Bomb:** sticks to a foe (the one with most neighbours first), a blinking lamp and a Label3D countdown ride on the enemy, then a blast around where it is when it pops (a dead carrier still pops). Cap 14 live.
- **Augments:** Echo is not offered for the always-on Garlic / Trail; Extra (+1 count) is not offered for them either; Rapid, Bigger apply to all; Ricochet takes the projectile augments (Piercing = +2 bounces).
- **Co-op:** persistent state (projectiles) is in snapshots; everything else is one of the existing `fx_event` frames (`tentacle`, `garlic_tick`, `trail_seg`, `mark`, `mark_pop`, `bomb_throw`, `bomb_blast`, `trap_set`, `trap_burst`, `trap_gone`, `bounce`, `timebomb_stick`, `timebomb_pop`), so no new codec rows were needed; `SpellFx` renders them on the client. The Garlic ring is drawn from the replicated player spell list.
- **Traps replaces Wisp Familiar.** Wisp Familiar is out of the pool and every hand (`ProgressionConfig.spell_pool`). Old saves still load: `Sim.LEGACY_SPELL_IDS` maps `wisp_familiar -> traps`, `wisp_choir -> rune_minefield`, `ember_sprites -> cinder_mines` (spell lookups, net player detail, Grimoire discoveries). The old Wisp .tres / assets stay on disk, unused.
- **Provisional remakes** (name and behaviour not decided with 👤): Rune Minefield (Traps evolution, Lv 1-3, three traps in a triangle, chain burst) and Cinder Mines (Traps + Fireball, Lv 1-5, traps burst as fireballs). Their icons `evo_rune_minefield` / `fusion_cinder_mines` are placeholders.

### DPS (tests/dps_probe.gd --bases: 15 s, 24 tough chasing foes, invulnerable wizard; per second)
| Spell | Lv 1 | Lv 8 |
|---|---|---|
| Magic Bolt / Orbit / Nova / Fireball (existing) | 18.7 / 2.0 / 20 / 68 | 1925 / 9.9 / 276 / 255 |
| Chain / Thornline / Spirit Beam / Moon Glaive (existing) | 26 / 25 / 37 / 41 | 415 / 801 / 437 / 2019 |
| Tentacle Slap | 35 | 292 |
| Garlic | 23 | 256 |
| Trail | 17 | 128 (the probe understates it: the crowd walks round the wizard's path) |
| Delayed Blasts | 39 | 279 |
| Mega Bomb | 64 | 378 |
| Traps | 19 | 194 |
| Ricochet | 42 | 548 |
| Time Bomb | 45 | 556 |

## Co-op: Duo fusions (M2/M3)
When two players stand close together and both have a "charged" spell, a **Duo cast** fires a temporary combined effect (for example one player's Nova + another's Chain = a giant Thunderclap). It rewards grouping up and creates "let's combo!" moments. It's host-authoritative and triggered as a sim event.

## Attack-style library (for future spells)
Projectile · orbit · burst/aura · lobbed AoE · chain · line/trail · beam · boomerang · mine/trap · summon/familiar · zone (persistent area) · dash-attack (triggered by dashing).

## Map loot (Megabonk-inspired, needs the park map)
- **Chests:** dropped by elites, plus some placed on the map. They give a spell or relic roll, sometimes a Twin Rune.
- **Shrines:** stand in a circle for 3 s to get a choice of a temporary or permanent buff. They're a risk–reward moment in the middle of the horde.
- **Rarity tiers on upgrade cards:** Common / Rare / Epic / Legendary. Higher tiers give bigger stat jumps, shown by the card border colour.
- **Tomes (passives):** global boosts such as +Area, +Projectiles, +Duration and −Cooldown that affect every spell, fusions included.

## Architecture notes (keep it data-driven)
- Build spells from **modules** in data: an emitter (projectile/orbit/burst/lob/chain/line), on-hit effects, a status, and level scaling.
- A fusion is a new `SpellDef` that references two parents and mostly re-combines modules, so most fusions need little or no new code.
- A `FusionTable` resource maps (spell A, spell B) to the fusion SpellDef, and the same for doubles and ascensions.
- VFX: fusions blend the two parents' colour identities. See `art/concepts/vfx/08_spell_palette_overview.png`.

## Open questions (answered in phase 6)
- Should fusion need a rune/drop, or only "both at max"? **Only both at Lv 8.** No drop. (The Twin Rune stays reserved for Doubling.)
- Does fusing free a slot immediately? **Yes, immediately:** both parents are removed and one fused spell (Lv 1) takes the first parent's slot, so you end with one free slot.
- How many fusions ship in M3? **18**: 10 table rows + 3 for the newer spells in phase 6, and the last 5 table rows (Shatter Shot, Seed Shot, Sun Wheel, Bramble Guard, Living Conduit) in the content pass.

## Implemented in phase 6
Data: `content/fusions/*.tres` and `content/evolutions/*.tres` are ordinary `SpellDef`s (`fusion_parents`, or `evolves_from` + `evolve_tome`, plus `ability` and `fx_*` numbers). They are listed in `ProgressionConfig.fusion_pool` / `evolution_pool`, not in the card pool. Code: `Sim.fusion_options / evolution_options / _insert_special_cards / _apply_fusion / _apply_evolution`, the abilities in `SpellSystem`, `Grimoire` (`user://grimoire.json`).

### Offer rules
- FUSION card: both parents owned at Lv 8 and a recipe exists. It joins a level-up with **60%** (`ProgressionConfig.fusion_odds`), at most one fusion card per hand, replacing a random ordinary card.
- EVOLUTION card: the base spell at Lv 8 **and** its tome at Lv 5: always offered (it is the VS-style reward, not a gamble). At most one per hand.
- Evolved spells can't fuse (no recipe uses them). Taking a fusion/evolution doesn't use a reroll/skip/banish; banishing the card removes that recipe for the run.
- HUD: a recipe that is ready pulses gold (fusion) or pale cyan (evolution) around the slot icons (spells, and the matching tome); one level short glows softly. Fused spells have a gold slot border, evolved ones a cyan border.

### Fusions (18; all level 1-5; the first 13 were tuned to ~1.7x the summed damage of the two Lv 8 parents at fused Lv 1, the last 5 to ~1.2x: see `tests/dps_probe.gd`)
| Fusion | Parents | What it does |
|---|---|---|
| Satellite Battery | Bolt + Orbit | 4 shards orbit and every second each fires a bolt at the nearest foe |
| Arc Bolt | Bolt + Chain Spark | 3 lightning chains start on 3 different foes at once, each with 3+ jumps |
| Meteor Lance | Bolt + Fireball | a line of 4 meteors falls across the thickest crowd, each leaving a burning pool |
| Blizzard Halo | Orbit + Nova | chilling ice shards, plus a frost pulse around you every 2 s |
| Tesla Ring | Orbit + Chain Spark | lightning arcs between neighbouring shards every 0.4 s and zaps what crosses the ring |
| Steam Burst | Nova + Fireball | the nova leaves a scalding mist (damage + slow) for 4 s |
| Thunderclap | Nova + Chain Spark | the nova stuns, then 6 lightning arcs leap out from its edge |
| Wildfire Vines | Fireball + Thornline | 8 root spikes forward, each leaving a burning patch |
| Frost Garden | Nova + Thornline | the nova raises a ring of 8 ice patches (damage + slow) for 5 s |
| Storm Comet | Fireball + Chain Spark | the fireball's pool calls lightning down on 2 foes every 0.4 s |
| Prism Pulse | Spirit Beam + Nova | a frost pulse that also fires 6 piercing beams outward (the beams rotate every cast) |
| Crescent Halo | Moon Glaive + Orbit | moon-blade shards that are also hurled (2 at a time) and curve home |
| Cinder Mines *(provisional, replaces Ember Sprites)* | Traps + Fireball | each trap bursts as a small fireball: blast, burn and a short fire pool instead of a root |
| Shatter Shot | Bolt + Nova | 2 piercing bolts; every hit bursts into a small frost nova (half the bolt's damage, chills the crowd around the foe) |
| Seed Shot | Bolt + Thornline | 2 bolts that plant a thorn bush where they end; each bush roots and cuts whatever stands in it for 3.5 s |
| Sun Wheel | Orbit + Fireball | 4 flaming shards that spiral out to 2.4x the ring and boomerang back, burning what they touch and dropping fire patches every 1.6 s |
| Bramble Guard | Orbit + Thornline | 5 thorn shards that knock foes back on every hit; every 2.5 s the shell bursts (r 4.2): damage, a 0.7 s root and a shove |
| Living Conduit | Chain Spark + Thornline | the chain roots instead of stunning, then every rooted foe near you (also ones still held from earlier casts, up to 8) arcs to its 2 nearest neighbours: damage and a new root |

Not built: pairs with the newer spells (Spirit Beam, Moon Glaive, Traps and the 2026-12-18 base spells) beyond the three above. The new five reuse the existing kinds (`ability` ids `shatter`, `seed_shot`, `sun_wheel`, `bramble_shell`, `conduit`); Shatter and Seed hook the projectile manager (`F_SHATTER` / `F_SEED` flags, `shattered` / `seeded` signals), the rest live in `SpellSystem`. Their icons are **placeholders** (the two parent icons overlapped; `tools/make_placeholder_icons.py`) until real art arrives.

### Evolutions (9; Lv 1-3, tuned to ~2.3x the Lv 8 base)
| Base | Tome | Evolution | What changes |
|---|---|---|---|
| Magic Bolt | Twin Quill (projectiles) | Starfall Volley | 3 piercing star bolts, and 4 stars crash on foes around the wizard |
| Arcane Orbit | Wide Sigil (area) | Grand Orrery | a second, counter-rotating outer ring of 8 heavy shards |
| Frost Nova | Lingering Ink (duration) | Permafrost | double pulse that freezes foes solid and leaves a deep frost field |
| Fireball | Brute Tome (damage) | Cataclysm | 2 huge fireballs, each followed by a ring of 5 aftershocks |
| Chain Spark | Keen Edge (crit) | Storm Lord | forks sideways at every hop and detonates (stun) at every target |
| Thornline | Mending Moss (regen) | Worldroot | 3 fans of giant roots, 1.2 s root |
| Spirit Beam | Scholar Lens (xp) | Radiant Lance | 3 wide beams that sweep across the field for a full second |
| Moon Glaive | Iron Hem (armor) | Eclipse Glaive | giant blades that detonate in a stunning dark burst at the turn |
| Traps *(was Wisp Familiar; no tome, evolves at max level alone)* | - | Rune Minefield *(provisional, replaces Wisp Choir)* | each cast lays three traps in a triangle around the wizard; one burst sets off its neighbours one after another |
Pairing change: Moon Glaive uses **armor**, not duration, because duration is already Frost Nova's tome and one tome per evolution keeps the 4 tome slots meaningful.

### Grimoire
`user://grimoire.json` = `{"version": 1, "discovered": ["<result id>", ...]}`. Opened from the pause menu (GRIMOIRE): a grid of every recipe; discovered ones show icon, name and ingredients, the rest "???" with the ingredients' icons as the hint.
