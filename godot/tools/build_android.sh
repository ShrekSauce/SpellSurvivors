#!/usr/bin/env bash
# Rebuild the debug APK: bash godot/tools/build_android.sh   (run from anywhere)
set -e
GODOT="${GODOT:-C:/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe}"
PROJ="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$PROJ/../builds/android/SpellSurvivors-debug.apk"
mkdir -p "$(dirname "$OUT")"
cd "$PROJ"
"$GODOT" --headless --import
"$GODOT" --headless --export-debug "Android" "$(cd "$(dirname "$OUT")" && pwd -W 2>/dev/null || pwd)/SpellSurvivors-debug.apk"
ls -l "$OUT"
