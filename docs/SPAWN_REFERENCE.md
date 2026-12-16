# Spawn & early-pacing reference (user's notes from watching horde co-op gameplay, 2026-12-15)

These are observations about the *feel* to aim for. Our numbers and content stay our own.

## Run start
- **Enemies are already on screen when you drop in**, spaced out: about 10 visible, e.g. 7 coming from one side and 3 from the other, all walking toward the player.
- **Landing slam:** the player lands with a small AoE hit that's just enough to kill level-1 enemies near the landing spot. It makes a satisfying opening.

## Level-1 enemies
- The **player walks about 2× as fast** as a level-1 enemy, so you can easily outwalk them.
- They **die in one hit** from your starting spell.
- **Turning is slow and laggy.** They take time to turn around to face the player and don't beeline instantly. They seem to slow their forward movement while turning (turn first, then move). The result is that they drift and overshoot instead of homing perfectly.
- There's a constant stream: kill them and more keep coming.

## Spawn shape
- Enemies come in **clusters or groups of 3–4** that walk in together and sometimes split up, not as a uniform ring of single enemies.

## Online research: how Vampire Survivors does it (community wikis, unverified details)
- **Per-minute wave table.** Each minute is one row listing enemy types, an **enemy minimum** (a quota), and a **spawn interval**.
- **Every interval tick:** if alive < minimum, spawn until the quota is met. Otherwise spawn **one of each type** in the current row, which is a slow trickle.
- **Hard cap of about 300 alive.** Above it, periodic spawning stops; only bosses and map events still spawn.
- **Map events are separate from waves:** swarms of about 50 that sweep across in a line, and a "flower wall" ring that closes in. Bosses and treasure chests are listed per minute.
- **No per-minute HP or speed scaling on the first stage.** Difficulty comes from new enemy types per row, not from stat inflation.
- **First stage, approximately:**

| Min | Types | Minimum | Interval |
|---|---|---|---|
| 0:00 | 1 weak type | 15 | 1.0 s |
| 1:00 | 2 types | 30 | 1.0 s |
| 2:00 | 2 types | 50 | 0.5 s (+ bat swarm event) |
| 3:00 | new type | 40 | 0.25 s |
| 4:00 | 2 types | 30 | 1.0 s |

- The quota isn't monotonic: it dips after a spike, which gives breathing room.
- Large-scale engineering matches ours: enemies in packed arrays, a spatial grid, and one MultiMesh per type (Godot "Survivors Kit" forum post).

Sources: teemo.dev Vampire Survivors stages and enemies reference; the vampire-survivors.fandom.com Enemies page; the Godot forum "Survivors Kit" post; the GameDev.net "Enemy Spawn-Rate Tools" blog.

## Proposed: Spawn Director v2 (wave table)
- Use a `WaveTable` resource with one row per minute (0–20). Each row has `types[]` with weights, `minimum`, `interval`, `group_size` (min, max), `elite_chance`, `event`, `boss`.
- Every `interval`: if alive < minimum, spawn groups until the minimum is reached. Otherwise spawn one group of each type.
- Global cap: about 600 alive for us, with 500+ as the performance target.
- Events (encircle ring, swarm line, elite ambush) and bosses are scheduled from the rows, not as hard-coded timers.
- Rows can dip after spikes for breathing room, and difficulty mainly comes from new types. Keep only a light speed and HP ramp.
- This replaces the current formula-based ramp in `wave_director.gd` and `wave_config.tres`, and designers tune it in one table.

## Implementation targets (our tuning)
- Ghoul (level-1) speed is about 50% of the player's.
- Per-type `turn_rate` in degrees per second (ghoul about 90–120°/s, imp faster). Forward speed is scaled by facing alignment, e.g. `speed * max(0.25, dot(facing, desired))^1`, so enemies slow down while turning.
- The wave director spawns **groups** (`group_size` min/max, about 3–4 early) at one spot on the ring, with a small spread. Members share an initial heading and drift apart through separation.
- At run start, pre-place about 8–12 ghouls in 2–3 groups at mid-screen distance, plus a landing AoE (small radius, damage at least the ghoul's HP, with a VFX burst).
