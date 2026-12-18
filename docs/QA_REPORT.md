# QA report (overnight, 2026-12-18)

All screenshots are in `godot/shots/qa/` (1280x720; 1920x1080 uses the same layout because the canvas stretches, spot-checked). Every rendered run used an isolated `APPDATA` (no user saves touched) with `--audio-driver Dummy --position -10000,-10000`.
Counts: **found 17, fixed 14, needs a decision 4** (one item is in both lists).

## Fixed

| # | Where | What | Screenshot | Status |
|---|---|---|---|---|
| 1 | Settings panel (`settings_panel.gd`) | At 720p the panel ran off the bottom (APPLY / BACK cut off); in touch mode Intro / Graphics / APPLY / BACK were off screen entirely. Rows now sit in a ScrollContainer sized to the window. | before `settings_720.png`, `settings_touch_720.png`; after `settings_fix.png`, `settings_fix--touch.png` | fixed |
| 2 | Settings, Co-op name field | Dark grey field with dark ink text, hard to read. Light style with a blue focus ring. | `settings_720.png` | fixed |
| 3 | Multiplayer panel (`lobby_panel.gd`) | Join field placeholder clipped ("... or 192.1"). Shortened. | `lobby_joinerr.png` | fixed |
| 4 | Stats overlay | Fusion names were cut off ("Bramble Guar", "Satellite Batt"). Names shrink to fit. | `fx/fuse_bramble_guard.png`, after: `stats_me_fix_crop.png` | fixed |
| 5 | In-run text (all of it) | See the next section. | `text_before_*.png`, `text_*.png` | fixed |
| 6 | HUD banner / stats pins after PLAY AGAIN | The HUD and stats overlay survive a restart; a pinned stats panel (and now the banner) would have carried over. Both reset on `run_restarted`. Regression check in `flow_test`. | - | fixed |
| 7 | Co-op fusion / evolution banner | It showed for every player's fusion; now only your own. | - | fixed |
| 8 | Level-up hint text | "W/S charges  ·  1 / 2 / 3 ..." read oddly. Now "R reroll · X skip · B banish this card" (no S=skip anywhere, no dash text left). | `uit/levelup.png` (before) | fixed |
| 9 | Chest titles / tags | "TREASURE!", "EPIC!", "FUSED!" shouts -> "TREASURE", "EPIC FIND", "Fused". | `chest5_collect.png` | fixed |
| 10 | Hurt flash (`vignette.gd`) | Repeated hits at strength 0.95 turned the whole screen, HUD included, red in the late game. Capped at 0.65. A look change, easy to revert. | `late_graveyard_22.png`, `sheet_park.png` (before) | fixed |
| 11 | `tests/touch_test.gd` ("releasing the finger zeroes the stick", "holding Tab shows the personal panel") | Could not reproduce the stick failure in 8 runs; what I did see was the Tab-hold check failing at 1920x1080 (polled in `_process`, test only waited physics frames, several ticks can run per rendered frame). `_frames()` now also waits a process frame. 1280 and 1920 pass. If the stick check fails again at some window size, the same root cause (polling vs physics frames) is the first suspect. | - | fixed |
| 12 | `flow_test` level-up picker checks ("S did not reach the charge buttons", "held Space took a card") | Not reproducible: `flow_test` passed 3 times in a row here (alone, and under load from other Godot processes). `levelup_picker.gd` and `kbd_nav.gd` have no edits except my hint-text change. Most likely a timing race in those tests (wall-clock grace timers of 350/450 ms vs headless frame speed) hit while other agents' runs loaded the machine; not a game bug I could find. Left as is, flagged. | - | not reproducible |
| 13 | Export | `tests/banner_shots.*` (new dev tool) added to the export exclude filter. Pack builds, runs from an empty dir (menu, shop, 2-minute bot run): no SCRIPT ERROR. Production code references no `tests/*_test.*`, `dps_probe` or `tools/*` (comments only). | - | fixed |
| 14 | Edge cases (`flow_test._edge_cases`) | New regression checks: level-up during a chest (waits, shows after close), two queued level-ups, pause/resume, pause over a pick, Tab held when a pick opens, death during a pick (end screen shows, pick UI gone), restart from end screen (stats pin, banner, picks, run state), banner waits out a pick. All pass; no game bug found there. | - | tested |

## In-run text clean-up (the user's "out of place / template-like" request)

Rules are in `docs/DECISIONS.md` ("Overnight QA"). One banner slot (`scenes/ui/run_banner.gd`), under the timer (moves below the boss bar / objective panel), navy tab shape with an accent icon chip, the game's UI font, 2.3 s max, queued, never two at once, waits during pick screens.

| Text | Before | After |
|---|---|---|
| Encircle | big red "SURROUNDED!" pill | **removed** (telegraph + audio + enemies speak) `text_before_surrounded.png` / `text_after_ring.png` |
| Boss phase | "ENRAGED!" / "THE KING CHARGES" | **removed** (boss bar pips, attacks) `text_before_enraged.png` |
| Shrine charged | "SHRINE CHARGED" | **removed** (the blessing pick opens at once) `text_before_shrine.png` |
| Fusion | 96 px "FUSED!" + name over the wizard | "Fused: Satellite Battery / A spell slot is free again" `text_before_fused.png` -> `text_fused.png` |
| Evolution | "EVOLVED!" | "Evolved: Starfall Volley / The tome stays with you" `text_before_evolved.png` -> `text_evolved.png` |
| Second wind | "SECOND WIND" | "Second wind / Back on your feet" `text_before_secondwind.png` -> `text_secondwind.png` |
| Boss arrival | none | "The Brute King wakes" / "The Hollow Sexton rings his bell" `text_king.png`, `text_sexton.png`, in context `text_after_king.png` |
| Final pressure | "THE SHADES COME / kill the King or run" | "The Shades are hunting you / Fell the King, or run" `text_before_shades.png` -> `text_shades.png` |
| Objective start | "OBJECTIVE / Hold the circle" | plain task + hint per kind ("Hold the circle / Stand inside it until it fills", "Smash the totems", "Guard the crystal", "Timed hunt") `text_before_objective.png` -> `text_obj_hold.png` |
| Objective done / failed | "OBJECTIVE DONE!" / "OBJECTIVE FAILED  time" | "Circle held / Claim your reward", per-kind wins; losses "Out of time", "The marker faded", "The crystal shattered"; "cancelled" shows nothing. `text_before_objective_done.png`, `text_before_objective_failed.png` -> `text_obj_won.png`, `text_obj_lost.png` |
| Curse shrine | "CURSED / chest" | "The curse takes hold / Tougher foes, richer loot. You found a chest" `text_before_cursed.png` -> `text_curse.png` |
| Boss pointer | "BOSS 45 m" | "Brute King  45 m" |
| Co-op wait | "WAITING FOR TEAMMATES" | "Waiting for teammates" |

Kept as they were (persistent status, not callouts): boss bar, objective progress panel, DOWNED / REVIVING tags, co-op Choosing / Ready chips, elite modifier names, damage numbers, chest price. The elite altars and tutorial tips from the other agents: the tip system exists (`tip_director.gd`, off in headless and in my runs), I did not screenshot its text; please check it against the rules (sentence case, one slot, no centre-screen text). The `Hud._warn` pill and `_show_toast` are deleted, so any new code calling them will fail to parse: use `Hud._banner.show_text(...)`.

## Checked and fine (screenshots opened)

Main menu, settings, shop (rarity groups, maxed, locked), wizard select (locked with unlock progress, all unlocked, touch), map select, lobby (host LAN, touch), multiplayer panel, HUD, level-up cards (rarity, reroll/skip/banish, touch hint), augment pick (touch), chest collect screen (5 items), pause, defeat screen, grimoire, all 18 fusions and 9 evolutions (visible effect, icon, name, stats panel row: `fx/*.png`, sheets `fxsheet0-2.png`), 6 wizards x 2 maps 2-minute bot runs (`run_*_*.png`, `sheet_park.png`, `sheet_graveyard.png`: models, sky-drop, gems, no magenta), late game boss fights (`late_park.png` Brute King, `late_graveyard_22.png` Hollow Sexton). Logs of all ~40 runs: no SCRIPT ERROR, no game ERROR/WARNING. Only engine exit noise (leaked NavMesh RIDs, "Unreferenced static string", Thread not joined) appears at exit; shader-cache "br != variant_size" once when 4 processes compiled at once (parallel-run race, not the game). Intro skipped at 0.1, 0.3, 3.0, 6.9 s: menu shown, time scale 1, no intro nodes or sounds left.

## Needs a decision

1. **Late-game VFX hide the wizard** (`late_park.png`): with 4 level-5+ spells the screen is covered by glaives, nova rings and crystals; the wizard is barely visible. Design question (effect opacity cap / outline on the wizard / thinner VFX late).
2. **Clover levelling** (`run_clover_park.png`, `run_clover_graveyard.png`): Lv 2 at 2:00 in both bot runs while others are Lv 5-9. Balance (bots / kit are owned by another agent).
3. **Graveyard survival**: skilled bot seed 11 died 17:57 (park seed 11 won). Matches the 4/6 vs 0/6 already in DECISIONS: balance.
4. **Title over timer**: pick-screen titles ("COLLECT YOUR LOOT", "LEVEL UP") sit on top of the HUD timer `00:00` (`chest5_collect.png`); harmless but looks crowded. Polish choice: dim or hide the timer during picks.

## Not covered (be aware)

Time ran out for: client joining with a locked wizard, host leaving mid-run over ENet (only `net_test.sh`'s revive path ran, passes), pick while downed / death during a pick in co-op, quit to menu mid-run then start again with music / meta re-check, settings changed mid-run, touch screenshots of the in-run HUD and every pick screen (only settings, select, shop, lobby, level-up, augment were shot in touch), online relay lobby (needs the relay), stats panels team view (`--bot-players=3`), the two big maps (owned by another agent), tip text.

## Tests at the end

headless `kit_test` OK; `flow_test` PASS (3 runs, now with the edge-case section); rendered `touch_test` PASS at 1280x720 and 1920x1080; `bash godot/tools/net_test.sh` NET TEST PASS; export pack builds and runs.
