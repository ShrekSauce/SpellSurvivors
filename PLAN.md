# Spell Survivors — Plan (working title)

A 3D co-op "survivors-like" game: 1–4 wizards auto-cast spells against huge enemy waves, level up and pick upgrades, and survive the run. The camera is a stylized low-poly isometric/top-down view, like Spell Brigade, but the content is our own.

## Decisions (2026-12-15)
- **Engine:** Godot 4 (latest stable 4.x), GDScript.
- **Multiplayer:** online co-op for 1–4. One player hosts and the host is the authority. Steam (GodotSteam) later, plain ENet/join-code first.
- **Art:** free CC0 low-poly packs first (Kenney, Quaternius), with custom art later.
- **Order:** a solo vertical slice first, then add networking. The code is still written *network-ready* from day one (see Architecture) so adding multiplayer doesn't mean a rewrite.

## Core loop
1. Pick a wizard. Each wizard has a starting spell and a passive.
2. Drop into the arena. Spells cast automatically and you only move (the dash was cut 2026-12-17; the sim keeps a per-player `can_dash` flag for a future upgrade).
3. Kill enemies, and they drop XP gems. Each level-up offers a choice of 3 cards: a new spell, a spell upgrade, or a stat boost.
4. Waves grow over about 15 min, with elites every few minutes and a boss at the end.
5. Win or die, then spend meta currency on permanent unlocks.

Co-op extras for later: downed teammates can be revived, XP is shared, and spells combine when players stand near each other.

## Architecture (network-ready even while solo)
- **Simulation is separate from presentation.** Game state (players, enemies, projectiles, XP) lives in plain data managers that tick in `_physics_process` at a fixed rate. Nodes and meshes only *render* that state.
- **All input goes through an `InputCommand`** (move vector, dash). Solo play feeds local commands, and later the host receives them from clients. This is the main thing that avoids a rewrite.
- **A seeded RNG** drives waves, drops and level-up cards, so clients can predict and match the host.
- **Enemies at scale:** don't give each enemy a physics body. Store enemies in arrays, move them toward the nearest player with simple separation, use a spatial hash grid for hit checks, and render with `MultiMeshInstance3D` (one draw call per enemy type). The target is 500+ enemies at 60 fps.
- **Data-driven content:** spells, enemies, wizards and upgrades are `Resource` files (`.tres`), so new content doesn't need new code.

### When networking is added (Milestone 2)
- The host runs the simulation, and clients send `InputCommand`s.
- The host broadcasts compact snapshots about 20 times a second: player states, plus enemy positions in packed byte arrays. Clients interpolate between them.
- Each client predicts its own player's movement, and the host corrects it.
- Spell VFX play on the client from events the host sends ("spell X fired at Y"). Projectiles aren't synced individually where that can be avoided.

## Milestones
**M1: Solo vertical slice**
- Project setup, isometric camera, one arena with CC0 props
- Wizard movement and dash, with a basic character model and animations
- 3 spells: a bolt (projectile), an orbit (rotating shards) and a nova (area burst)
- 3 enemy types plus 1 elite, a wave director and the MultiMesh enemy renderer
- XP gems, levelling and the 3-card upgrade picker UI
- HP, death, a run timer and a win/lose screen
- **Done when:** a 10-minute run is fun and holds 60 fps with 500 enemies

**M2: Online co-op**
- Lobby (host/join over ENet with a join code), and up to 4 players
- Host-authoritative sync as described above, then a GodotSteam lobby and relay
- **Status (2026-12-16):** the ENet part is done. It includes the lobby with a join code, 4 players, snapshots with interpolation and prediction, shared progression with per-player picks, downed/revive, disconnect handling and a co-op end screen. At 600 enemies it uses about 100 KB/s per client. How to play: `docs/COOP.md`; test: `godot/tools/net_test.sh`. Still to do: GodotSteam lobby and relay (no port forwarding), reconnect, enemy scaling with player count.

**M3: Content and meta**
- 4 wizards, about 12 spells with upgrade paths, spell combos, 2–3 arenas and a boss
- Meta progression and unlocks
- Mockup-first art pass on the UI (menus, HUD, level-up cards)

**M4: Polish and ship**
- Juice (hit flashes, screen shake, damage numbers), audio, settings, Steam page

## Folder layout (planned)
```
SpellSurvivors/
  godot/            # Godot project
    core/           # sim managers, InputCommand, RNG, spatial hash
    content/        # .tres spells/enemies/wizards/upgrades
    scenes/         # arena, player, UI
    assets/         # CC0 models, textures, sfx (with LICENSE notes)
  PLAN.md
```

## Design docs
- [docs/SPELL_DESIGN.md](docs/SPELL_DESIGN.md): spell fusion (Kirby 64–style pairs), VS-style evolution, Megabonk-style map loot, and the attack-style library. Planned for M3.

- [docs/ENEMY_DESIGN.md](docs/ENEMY_DESIGN.md): Diablo/PoE-inspired enemy mechanics, covering telegraphs, a hazard system, new enemies, elite modifiers and boss phases.

## Map 1: Park (layout approved 2026-12-15)
- Layout **A4 "Winding river + pond"** (`art/concepts/environment/layout_A4.html`): an irregular island about 120×120. A river curves around ¾ of the map (slow) with 3 bridges and an open west land route. A stream branches from the east side of the river into an organic pond just west of centre (slow, no fountain), with a small 4th bridge over the stream. Sparse tree and rock clumps, a dense treeline edge, and about 8 event clearings.
- Props and art style come from Astra's sheets (`03_props_blockers`, `04_props_decor`, `05_ponds`). The v2 open-layout rules and event designs are in ENVIRONMENT_GUIDE.md.

## Wizards (decided 2026-12-15)
- A **"Choose your wizard" screen** opens from PLAY (mockup `art/ui_mockups/char_select.html`, option B): 4 cards with the real models, BACK / START RUN. The main-menu pedestal shows the last-picked wizard. In co-op, every player picks here.
- **Each wizard has a unique starting spell and passive** (`WizardDef` resources):
  - Orbit (arcane): Magic Bolt, +1 projectile.
  - Kiln (fire): Fireball, burn spreads.
  - Rime (frost): Frost Nova, chill lasts longer.
  - Clover (nature): Thornline, HP regen.
- Fireball and Thornline need building; Chain Spark comes later.

## Look (approved 2026-12-15)
- Camera look "Grounded" is applied in `scenes/arena.gd` through `look/look_presets.gd`.

## Open questions (decide later)
- Theme and name. Wizards are the default, but the setting is open.
- Should spells aim themselves, or auto-cast toward where you move/aim?
- ~~Run length~~ → decided 2026-12-15: **20 min** runs.

## Character art (approved 2026-12-15)
- Model sheets + style guide in `art/concepts/` (made with Codex GPT-6.3 Astra), all approved.
- Wizards: Orbit (starter, purple/cyan), Kiln (fire), Rime (frost), Clover (nature).
- Enemies: Imp, Ghoul, Brute, Caster, Charger, plus Elite (crown/glow) and Brute boss treatment.
- These are the reference for in-engine low-poly models (built from primitives or CC0 parts).

## UI decisions (2026-12-15)
- Style: "Chunky cartoon" (bold dark outlines, hard drop shadows, colour per card type).
- Level-up: 3-card picker, game always pauses until every player has picked.
- End screen: solo uses the "spell breakdown" layout (run stats + damage per spell); a co-op scoreboard with ready-up comes in M2.
