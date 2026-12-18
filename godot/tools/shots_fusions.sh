#!/bin/bash
G="/c/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
cd /c/Users/andre/Desktop/SpellSurvivors/godot
run() { # name flag level extra...
  local name=$1 flag=$2 lvl=$3; shift 3
  timeout 120 "$G" --path . --position -10000,-10000 -- $flag --spell-level=$lvl --stress=70 --autopick-owned --cam-dist=15 --still --shot=shots/$name.png "$@" 2>&1 | grep -i "error\|SHOT"
}
F() { run fuse_$1 --fuse=$2 3 "${@:3}"; }
E() { run evo_$1 --evolve=$2 2 "${@:3}"; }
if [ -n "$1" ]; then eval "$@"; exit; fi
F satellite_battery bolt+orbit --time=5
F arc_bolt bolt+chain_spark --shot-on=chain --time=0.06
F meteor_lance bolt+fireball --shot-on=cast --time=0.3
F blizzard_halo orbit+nova --time=5
F tesla_ring orbit+chain_spark --shot-on=chain --time=0.03
F steam_burst nova+fireball --shot-on=fx --time=1.2
F thunderclap nova+chain_spark --shot-on=chain --time=0.03
F wildfire_vines fireball+thornline --shot-on=thorn --time=0.8
F frost_garden nova+thornline --shot-on=fx --time=0.8
F storm_comet fireball+chain_spark --shot-on=fx --time=1.0
F prism_pulse spirit_beam+nova --shot-on=nova --time=0.25
F crescent_halo moon_glaive+orbit --shot-on=glaive --time=0.5
F ember_sprites wisp_familiar+fireball --shot-on=fireball --time=0.1
F shatter_shot bolt+nova --shot-on=fx --time=0.1
F seed_shot bolt+thornline --shot-on=fx --time=0.5
F sun_wheel orbit+fireball --time=4
F bramble_guard orbit+thornline --shot-on=fx --time=3
F living_conduit chain_spark+thornline --shot-on=chain --time=0.05
E starfall_volley bolt --shot-on=fx --time=0.05
E grand_orrery orbit --time=5
E permafrost nova --shot-on=fx --time=1.0
E cataclysm fireball --shot-on=fireball --time=0.7
E storm_lord chain_spark --shot-on=fx --time=0.05
E worldroot thornline --shot-on=thorn --time=0.4
E radiant_lance spirit_beam --shot-on=beam --time=0.3
E eclipse_glaive moon_glaive --shot-on=glaive --time=0.9
E wisp_choir wisp_familiar --shot-on=fx --time=0.05
echo ALLDONE
