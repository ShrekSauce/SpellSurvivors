#!/bin/sh
# usage: sh tools/run_skin_viewer.sh <wizard|all> [extra viewer args]   (renders off-screen; see skin_viewer.gd)
G="${GODOT:-C:/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe}"
W="${1:-all}"; shift
cd "$(dirname "$0")/.." && "$G" --path . --position -10000,-10000 --audio-driver Dummy --resolution 1280x720 res://tools/skin_viewer.tscn -- --wizard="$W" "$@"
