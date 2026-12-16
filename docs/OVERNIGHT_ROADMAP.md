# Overnight roadmap (2026-12-16)

Goal from the user: finish the **gameplay** overnight, taking Spell Brigade as the main reference and adding the best of Megabonk and Vampire Survivors. No work on menus or settings. Every decision Claude makes goes in `docs/DECISIONS.md` (👤 user vs 🤖 Claude). The research is in `docs/RESEARCH_FEATURES.md`.

Rules Claude follows:
- **Original content only.** Mechanics are borrowed from the genre, but names, spells, characters and art are ours. It's not a recreation of any one game.
- **One gameplay agent at a time** edits the core sim (`core/`, `content/`). UI, animation and art agents run in parallel on their own folders.
- **Snapshot before each phase:** `snapshots/<time>-<label>/` is a full copy of `godot/` (no caches), so any feature can be rolled back by hand.
- Each phase ends with headless and flow tests, screenshots in `godot/shots/`, an FPS check, and an entry in DECISIONS.md.

## Phases
Status: ⏳ running · ✅ done · ⬜ queued.

| # | Phase | Status |
|---|---|---|
| 0a | Spawner v2 (wave table), rarity rolls, playtest tuning (half speed, slower XP, 1 bolt, shorter range), nova FPS fix | ✅ |
| 0e | Enemy vertex-shader walk animation (`shots/enemy_walk_strip.png`) | ✅ |
| 0b | Spell vs passive card types (UI) | ✅ |
| 0c | Wizard animations (`shots/anim_*.png`) | ✅ |
| 0d | Research survey → `docs/RESEARCH_FEATURES.md` | ✅ |
| 1 | **Wizard kits:** Fireball, Thornline, Chain Spark; the 4 wizard passives (including a new one for Orbit); simple on-hit effects per spell (burn, slow, stun, root). No element system, per the user. | ✅ |
| 2 | **Build layer:** 4 spell + 4 passive ("tome") slots; new tomes (area, damage, cooldown, duration, projectiles, crit, luck, curse, XP, armor, regen, magnet); Luck shifts rarity; Curse = harder enemies for more XP and gold; reroll, skip and banish charges; spell max level raised to 8; 2–3 more spells (beam, boomerang, familiar) | ✅ |
| 3 | **Loot, pickups, juice:** elite chests (free, Luck-scaled), gold drops, gold-cost chests on the map; pickups for food (heal), magnet (vacuum all gems), bomb (clear the screen), and freeze; damage numbers, crits, hit-stop and light screen shake | ✅ |
| 4 | **Enemy hazards:** telegraph and hazard system; Bloater, Spitter, Hexer, Splitter, Warden; elite modifiers (Volatile, Molten, Hasted, Shielded); a multi-phase boss (Brute King); a final event | ✅ |
| 5 | **Map interactables:** charge shrines (stand in a circle, pick 1 of 3 buffs), curse shrines (risk/reward), and random **team objectives** on the event clearings (hold the circle, destroy the totem, defend the crystal, a timed kill count) that reward **augments** (extra projectile, explode on expire, pierce, split…) | ✅ |
| 6 | **Fusions and evolutions (the user's core build mechanic; moved up to run right after phase 2):** 2 max-level spells → a fused spell (Kirby-style, the 15-pair table in `docs/SPELL_DESIGN.md`, at least 8 built tonight); max spell + matching tome → evolved spell (VS-style, one per base spell); a FUSION card type in the level-up picker; and a Grimoire log | ✅ |
| 7 | **Second wind:** solo gets one revive (a "revive core" burst); full co-op revive waits for networking | ✅ |
| 8 | **Balance pass** using autoplay-bot runs (target: a skilled run wins at 20:00, a careless one dies at 8–14 min), plus performance | ✅ |
| 9 | **Morning report:** `docs/MORNING_REPORT.md` | ✅ |

Out of scope tonight: networking and co-op revive over the network, menus and settings, meta-progression shops, multi-stage runs, and jump/slide movement (it doesn't suit the isometric camera; noted as an option).
