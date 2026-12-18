#!/bin/sh
# Rebuild all models: sh godot/models/build.sh
# build_models.gd rewrites manifest.json; build_models_p4.gd then merges phase-4 enemies into it.
G="${GODOT:-C:/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe}"
cd "$(dirname "$0")/.." && "$G" --headless --path . --script res://tools/build_models.gd && "$G" --headless --path . --script res://tools/build_models_p4.gd && "$G" --headless --path . --script res://tools/build_models_p5.gd && "$G" --headless --path . --script res://tools/build_models_p6.gd
