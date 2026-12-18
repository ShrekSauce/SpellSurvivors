#!/bin/sh
# Rebuild all models: sh godot/models/build.sh
# build_models.gd rewrites manifest.json; build_models_p4.gd then merges phase-4 enemies into it.
# build_models_skins.gd (last) builds the 18 wizard skins -> skin_<wizard>_<slug>*.mesh.res / .tscn and merges them into the manifest.
G="${GODOT:-C:/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe}"
cd "$(dirname "$0")/.." && "$G" --headless --path . --script res://tools/build_models.gd && "$G" --headless --path . --script res://tools/build_models_p4.gd && "$G" --headless --path . --script res://tools/build_models_p5.gd && "$G" --headless --path . --script res://tools/build_models_p6.gd && "$G" --headless --path . --script res://tools/build_models_p7.gd && "$G" --headless --path . --script res://tools/build_models_skins.gd
