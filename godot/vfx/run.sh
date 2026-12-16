#!/bin/sh
# usage: run.sh <fx> [time] [extra]
GODOT="/c/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
cd "$(dirname "$0")/.."
T=""; [ -n "$2" ] && T="--time=$2"
"$GODOT" --path . --position -10000,-10000 res://vfx/vfx_showcase.tscn -- --fx=$1 --shot=shots/vfx_$1.png $T $3 2>&1 | grep -v "^\[\|no debug info\|^$\|Godot Engine\|Vulkan"
