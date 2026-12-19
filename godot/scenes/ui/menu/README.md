# Main menu and settings (wired in as the main scene)

Wired: main scene, PLAY, end-screen MAIN MENU, pause menu (`scenes/ui/pause_menu.gd`). If the menu sees a
game dev flag (see `GAME_FLAGS`) it forwards straight to main.tscn.

Files: `main_menu.tscn/.gd` (menu + 3D backdrop + hero), `settings_panel.gd` (modal `SettingsPanel`),
`game_settings.gd` (autoload `GameSettings`: load/apply/save `user://settings.cfg`), `lift_button.gd`.

Run stand-alone: `godot --path godot res://scenes/ui/menu/main_menu.tscn`
Dev flags: `-- --shot=<abs path> [--settings]`, `-- --settings-set=1600x900,0,0.4` (saves and quits).
The only project.godot change so far is the `GameSettings` autoload.

## Wizard select (added)
PLAY now opens `wizard_select.gd` (`WizardSelect`, option B of art/ui_mockups/char_select.html): four cards with live SubViewport
previews, BACK / START RUN, mouse + keys (left/right, 1-4, Enter) + gamepad. START RUN emits `start_run(wizard_id)`; the menu stores it
with `GameSettings.set_wizard()` (user://settings.cfg [game] wizard) and the arena passes it to `Sim.add_player(0, wizard_id)`.
The pedestal hero is the last-picked wizard's model (`hero_scene` still overrides it). Dev flags: `--select`, `--wizard=kiln`.

## Wiring steps (once core/ and scenes/main.gd are free)

1. **Menu as main scene**: in project.godot set `run/main_scene="res://scenes/ui/menu/main_menu.tscn"`.
   (`main.tscn` stays loadable directly, so dev flags like `--stress` still work via
   `godot --path godot res://scenes/main.tscn -- --stress=500`.)
2. **PLAY loads the game**: already done in `MainMenu._on_play()`: `Sim.start_run(randi())` then
   `get_tree().change_scene_to_file("res://scenes/main.tscn")`.
3. **End screen MAIN MENU**: in `scenes/ui/end_screen.gd`, replace the TODO line
   `secondary_button.pressed.connect(_restart)` with
   `secondary_button.pressed.connect(_to_menu)` and add
   ```gdscript
   func _to_menu() -> void:
       if Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS:
           return
       Sim.start_run(randi())   # clean sim before the menu shows (no players, no enemies)
       get_tree().change_scene_to_file("res://scenes/ui/menu/main_menu.tscn")
   ```
   Do not use `Sim.restart()` here: it re-adds the players, and the menu has none.
4. **Sim / cleanup considerations**
   - `Sim` is an autoload and survives scene changes; it keeps ticking in the menu (no players, so
     nothing happens, but `tick` and the run clock advance). Always call `Sim.start_run(seed)` right
     before entering the game (the menu already does) so `arena.gd`'s `Sim.add_player(0, ...)` starts
     a fresh run at tick 0. If `start_run` is renamed or gains required args, update
     `MainMenu._on_play` and `_to_menu`.
   - Anything that connects to Sim signals in `main.gd` / HUD / pickers dies with the scene. Signals
     connected from `Sim` to freed nodes are auto-disconnected for Callables on freed objects, but
     lambdas capturing `self` of a freed node (e.g. `Sim.level_up.connect(func...)` in
     `LevelUpPicker`, `Sim.run_ended`/`run_restarted` in `EndScreen`) are not guaranteed to be:
     disconnect in `_exit_tree` or switch them to method callables. Also disconnect `_autopick` and
     `_top_up_stress` (`--autopick`/`--stress`).
   - `Engine.time_scale` (`--time-scale`) and `Sim.legacy_tuning` persist across scenes; reset in the menu if
     dev flags are ever used with the menu.
   - `Sim.paused_for_levelup` is cleared by `start_run`.
5. **In-game pause menu (later)**: `var p := SettingsPanel.new(); add_child(p); p.open()`. It uses
   `process_mode = ALWAYS`, layer 20, and emits `closed`. Make sure the pause UI hands focus back.
6. Optional: when the 3D model scene exists, set `hero_scene` on the MainMenu node (feet at origin,
   facing -Z).

## Notes
- Settings: window size only lists 16:9 sizes that fit the current screen (usable rect minus a 48 px title
  bar allowance), is disabled while fullscreen is on, and nothing is applied until APPLY. BACK or
  Esc / gamepad B discards (volume previews live and is reverted on close).
- Volume maps 0..100% to the Master bus via `linear_to_db`, with 0% muting the bus.
- With no settings file, the startup apply leaves the window untouched (volume is still applied).

## Shop and locked wizards (meta progression)
`shop_panel.gd` (`ShopPanel`, mockup art/ui_mockups/shop_A.html) is the SHOP entry of the main menu: 12 permanent upgrades, wallet,
REFUND ALL (two taps). Tile background: `shop_tile.gdshader`. Data: `content/meta_defs.gd`, state + save: `core/meta_progress.gd` (autoload `Meta`).
`wizard_select.gd` shows locked wizards as silhouettes with a "TO UNLOCK" plate and refuses START RUN for them.
Dev flags: `--shop`, `--shop-demo` (fake profile, not saved), `--unlock-all`, `--win=1280x720`, `--touch`.

## Multiplayer menu (2026-12-18)
`lobby_panel.gd` (`LobbyPanel`, design A "Party line-up" of art/ui_mockups/mp_A.html): the connect page (name, HOST ONLINE, Host LAN, JOIN) and
the lobby page (code chip, map chip, four player cards with a live 3D wizard + skin on a podium, LEAVE / WIZARD, status, START / READY,
"LAN details" in the footer). Signals `closed`, `change_wizard`, `change_map` are unchanged; it only talks to `Net`. Focus: explicit
neighbours (`_wire_connect_focus`, `_wire_lobby_focus`). Dev: `--lobbyshot=<png> [--lobby-players=N --lobby-lan --lobby-pad]`,
`--connectshot=<png> [--connect-error=text]` (see main_menu.gd), shots in `godot/shots/lobby_A/`.
