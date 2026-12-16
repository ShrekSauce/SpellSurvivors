# Spell Survivors

A 3D online co-op survivors-like for 1–4 players, with low-poly isometric wizards. Spells level up, fuse and evolve into new ones.

Built with **Godot 4.8** (GDScript).

## Running
Open `godot/project.godot` in Godot 4.8 and press Play.

## Features
- 6 wizards, 9 base spells, 13 fusions and 9 evolutions, plus tomes, chests, shrines and augments
- 2 maps (Park and Graveyard) and a 3-phase boss
- Co-op over ENet with a host-run sim and snapshot interpolation (see `docs/COOP.md`)
- Android build with touch controls (see `docs/ANDROID.md`)

## Layout
- `godot/`: the game. `core/` holds the sim, `scenes/` the presentation and UI, `net/` the networking, `content/` the data-driven `.tres` files and `tests/` the bots and checks.
- `docs/`: design docs and the decision log.
- `art/`: concept art, icon sources and UI mockups.
