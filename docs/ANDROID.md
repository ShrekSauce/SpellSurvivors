# Android build

## Toolchain (installed 2026-12-16)
- Godot 4.8.stable (6b1d9928d) + export templates 4.8.stable in `%APPDATA%\Godot\export_templates\4.8.stable\` (version.txt = 4.8.stable)
- JDK: Microsoft OpenJDK 17.0.21.1 (portable zip, winget install needed a UAC prompt) in `%LOCALAPPDATA%\Android\jdk\jdk-17.0.21.1+2`
- Android SDK in `%LOCALAPPDATA%\Android\Sdk`: cmdline-tools/latest, platform-tools 37.0.3, build-tools 36.1.0 (required by Godot 4.8; 35.0.1 and 34.0.0 also present), platforms android-35 and android-36, cmake 3.10.2.4988404. No NDK (only needed for Gradle/custom builds).
- Debug keystore: `%APPDATA%\Godot\keystores\debug.keystore` (alias androiddebugkey, pass android)
- Editor settings (`%APPDATA%\Godot\editor_settings-4.8.tres`) hold the SDK, JDK and keystore paths.
- Preset: `godot/export_presets.cfg` "Android": prebuilt template (no Gradle), arm64-v8a only, sensor landscape, immersive, INTERNET + network/wifi state permissions, package `com.spellsurvivors.game`. Icon: `godot/icon.png` (512), `icon_192.png`, adaptive `icon_fg_432.png` / `icon_bg_432.png` (magic bolt on navy), wired in the preset and as `config/icon`.
- project.godot: `rendering_method.mobile="mobile"`, ETC2/ASTC import on, `window/handheld/orientation=4`.

## Rebuild
    bash godot/tools/build_android.sh
Output: `builds/android/SpellSurvivors-debug.apk` (~33 MB, arm64-v8a).

## Sideload
Copy the APK to the phone (USB, cloud drive), open it in a file manager, allow "Install unknown apps" for that app when asked, tap Install. Debug-signed, so reinstalls over an older build work as long as the keystore is unchanged.

## Touch controls
Active when `DisplayServer.is_touchscreen_available()`, on Android/iOS, or with `--touch` on desktop (the mouse acts as one finger). Code: `core/touch_mode.gd` (switch, joystick state, safe-area insets), `scenes/ui/touch_controls.gd` (the on-screen layer), `core/local_input.gd` (merges the joystick/dash into the normal InputCommand).
- Floating joystick on the left half: appears where the thumb lands, dead zone 18%, 96 px radius. Dash button bottom-right (big, semi-transparent, dims while on cooldown). Pause button top-right under the HP bar. Fingers are tracked per touch index, so stick + dash work together.
- Level-up / shrine / augment cards: first tap selects (lifts) a card, a second tap on it picks it. Nothing is pre-selected, so a stray tap cannot take a card. BANISH needs a selected card first. REROLL / SKIP are plain taps. Chest: tap TAKE or anywhere on the dim.
- All menus use ordinary buttons (Godot turns touches into mouse clicks); button slots are at least 64 px tall in touch mode. The lobby join field is a LineEdit, so Android shows its keyboard.
- Scaling: `canvas_items` stretch, `expand` aspect, 1280x720 base (a 20:9 phone gets a wider canvas). HUD, co-op status chips, main menu and the touch layer are inset by `DisplayServer.get_display_safe_area()` (notches); dev: `--safe=l,t,r,b` fakes insets.
- Dev flags: `--touch`, `--touch-demo` (draws a held stick and pressed dash for screenshots), `--safe=...`, `--gfx=low|high`, `--uncapped`.
- Test: `godot --path . --position -10000,-10000 res://tests/touch_test.tscn` (rendered, needs real window coordinates; sends ScreenTouch/Drag events: stick moves the wizard, dash with a second finger, dead zone, pause button).

## Graphics preset (Settings > Graphics: HIGH / LOW)
LOW is the default on Android, HIGH on desktop. Code: `core/graphics_preset.gd`. LOW = 0.75 3D render scale (bilinear on the Mobile renderer; FSR1 only exists in Forward+), no MSAA, SSAO and glow off, one orthogonal shadow cascade with a 2048 atlas and 55 m range, ~60% VFX particles, every 2nd grass tuft / flower, 12 instead of 25 damage numbers, `Engine.max_fps = 60` (also on phones in HIGH). Enemy counts, spawns and damage do not change. SSAO is only enabled on Forward+ (fixes the old arena.gd warning). The `occlusion_fade.gd` editor-only call is gone (static flag).

## Co-op from a phone
Same Wi-Fi works: host on the PC (or another phone), then on the phone open MULTIPLAYER, type the host's join code (or its IP) into the field and tap JOIN. Over mobile data the host would need UDP 24680 forwarded, as in COOP.md. The Android build has the INTERNET and network-state permissions.

## Known issues
- `godot --headless --import` prints parse errors for `core/sim.gd` if `PROGRESSION` is a `const` (the editor folds it before the resource script is attached); it is now a `static var`, and the export log is clean.
- Not tested on a real device: touch feel, performance (60 fps target), thermal behaviour, the Android keyboard covering the join field, notch insets (only simulated with `--safe`), LookPost full-screen shader cost on phone GPUs, audio.
