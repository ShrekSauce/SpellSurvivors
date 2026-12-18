# Spell Survivors

A 3D online co-op survivors-like for 1–4 players, with low-poly isometric wizards. Spells cast on their own; you move, pick upgrades, and fuse or evolve spells into new ones.

Built with **Godot 4.8** (GDScript). This is a playtest build: expect rough edges.

![Main menu](docs/screenshots/menu.jpg)

| | |
|---|---|
| ![Kiln in the park](docs/screenshots/park_kiln.jpg) | ![An elite altar by the brook](docs/screenshots/park_altar.jpg) |
| ![Dusk in the graveyard](docs/screenshots/graveyard_dusk.jpg) | ![Rime at the chapel ruins](docs/screenshots/graveyard_rime.jpg) |

## Play
Download `SpellSurvivors.exe` from the [latest release](../../releases/latest) (Windows, 64-bit). It is a single file with no installer. Windows may show a SmartScreen warning because the exe is not signed.

- **Move:** WASD or the left stick. Spells aim and fire on their own.
- **Menus and upgrade picks:** mouse, WASD + Space, or a gamepad (D-pad / left stick, A to confirm, B to go back, Start to pause).
- **Dash / Blink:** Space, or A / right bumper / right trigger. **Emotes:** 1-4, or the D-pad in a run.
- **Stats:** hold Tab (gamepad: hold Back).
- **Online co-op:** Multiplayer → Host gives a 5-character room code; friends enter it under Join.

## Features
- 6 wizards, each with a passive, 4 of them unlocked by playing
- 16 base spells, 18 fusions (two max-level spells merge) and 9 evolutions, plus tomes, augments, chests and shrines
- Objectives, map events (Gold Rush, the Treasure Goblin) and an endless mode after the boss
- 18 unlockable wizard skins, emotes, and full controller support
- 20-minute runs on 4 maps: Sunlit Park and Graveyard, plus two large test maps (Valley Run, Fogmoor Crossing)
- Elite altars: stand on one to summon an elite or a champion for a chest
- Two bosses: the Brute King and the Hollow Sexton
- Online co-op for up to 4 through a relay (room codes, no port forwarding) or direct LAN/IP; enemies scale with player count and the team shares a pool of lives
- A gold shop with permanent upgrades

## Running from source
Open `godot/project.godot` in Godot 4.8 and press Play.

## Layout
- `godot/`: the game. `core/` holds the sim, `scenes/` the presentation and UI, `net/` the networking, `content/` the data-driven `.tres` files and `tests/` the bots and checks.
- `relay/`: the Cloudflare Worker that relays online games (see `docs/ONLINE.md`).
- `docs/`: design docs and the decision log.
- `art/`: concept art, icon sources and UI mockups.

Sound effects and music credits are in `godot/audio/CREDITS.md`.
