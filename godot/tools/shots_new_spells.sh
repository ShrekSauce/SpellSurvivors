#!/bin/bash
# Screenshots of the 2026-12-18 base spells for the review page: shots/spell_<id>.png (level 1) and shots/spell_<id>_max.png (level 8)
# in a real fight (70 enemies, invulnerable wizard, 1920x1080), plus shots/spell_<id>_card.png (the level-up card).
# Usage: bash tools/shots_new_spells.sh [spell id ...]   (default: all eight)
G="/c/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
cd "$(dirname "$0")/.."
shot() { # id level suffix flags...
  local id=$1 lvl=$2 suf=$3; shift 3
  timeout 180 "$G" --path . --position -10000,-10000 --audio-driver Dummy -- --loadout=$id:$lvl --stress=70 --autopick-owned --cam-dist=15 "$@" --shot=shots/spell_${id}${suf}.png 2>&1 | grep -i "error\|SHOT"
}
card() { # id
  timeout 120 "$G" --path . --position -10000,-10000 --audio-driver Dummy -- --loadout=bolt:1 --cards=$1 --force-rarity=common --nowaves --shot-on=levelup --time=0.5 --shot=shots/spell_$1_card.png 2>&1 | grep -i "error\|SHOT"
}
declare -A FLAGS=(
  [tentacle_slap]="--still --shot-on=fx --time=0.3"
  [garlic]="--still --time=3"
  [trail]="--time=6"
  [delayed_blasts]="--still --shot-on=fx --time=0.55"
  [mega_bomb]="--still --shot-on=fx --time=1.45"
  [traps]="--time=4"
  [ricochet]="--still --shot-on=fx --time=0.12"
  [time_bomb]="--still --shot-on=fx --time=1.0"
)
IDS=${@:-"tentacle_slap garlic trail delayed_blasts mega_bomb traps ricochet time_bomb"}
for id in $IDS; do
  shot $id 1 "" ${FLAGS[$id]}
  shot $id 8 "_max" ${FLAGS[$id]}
  card $id
done
echo ALLDONE
