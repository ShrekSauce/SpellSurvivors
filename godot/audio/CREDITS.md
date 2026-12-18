# Audio credits

Everything here is public domain (CC0) or the project owner's own work. Nothing needs attribution; credit is given anyway.
Each source was checked: every Kenney pack ships a `License.txt` reading "Creative Commons Zero, CC0"
(http://creativecommons.org/publicdomain/zero/1.0/), and every OpenGameArt page below lists the licence as CC0.

The files in `sfx/` are edited derivatives (mono, trimmed, filtered, loudness-normalised, most layered from 2-3 sources;
the recipe is `tools/build_audio_sfx.py`). `heartbeat.ogg` is generated (two decaying 52 Hz sine thumps), no source.

## Music (`music/`)

| File | Title / author | Source | Licence |
|---|---|---|---|
| `menu_uku.ogg` | "Uku-1", the project owner's own recording (looped with a 2 s crossfade so it repeats without a gap) | owner's own work, published with permission | owner's own track |
| `run_park.ogg` | "Fairy Adventure" by MintoDog | https://opengameart.org/content/fairy-adventure | CC0 |
| `run_graveyard.ogg` | "Lanterns in the Hollowed Forest" (loop version) by Tsorthan Grove | https://opengameart.org/node/181239 | CC0 |
| `boss.ogg` | "Epic Boss Battle [Seamlessly Looping]" by Juhani Junkala (uploaded to OpenGameArt by SubspaceAudio) | https://opengameart.org/content/boss-battle-music | CC0 |
| `stinger_win.ogg`, `stinger_defeat.ogg` | sequenced from Kenney "Music Jingles" plus Digital Audio and Impact Sounds (see the table below) | https://kenney.nl/assets/music-jingles | CC0 |

## Sound effects (`sfx/`)

Packs by Kenney (https://kenney.nl), all CC0:

- Interface Sounds: https://kenney.nl/assets/interface-sounds
- Impact Sounds: https://kenney.nl/assets/impact-sounds
- RPG Audio: https://kenney.nl/assets/rpg-audio
- Digital Audio: https://kenney.nl/assets/digital-audio
- UI Audio: https://kenney.nl/assets/ui-audio
- Sci-fi Sounds: https://kenney.nl/assets/sci-fi-sounds
- Casino Audio: https://kenney.nl/assets/casino-audio
- Music Jingles: https://kenney.nl/assets/music-jingles

CC0 files from OpenGameArt (https://opengameart.org/content/<slug>):

- Swishes Sound Pack by artisticdude: https://opengameart.org/content/swishes-sound-pack
- RPG Sound Pack by artisticdude: https://opengameart.org/content/rpg-sound-pack
- Ice breaking/shattering by IgnasD: https://opengameart.org/content/ice-breakingshattering
- Freeze Spell by artisticdude: https://opengameart.org/content/freeze-spell-0
- Fireball (jm-fx-fireball-01) by Julien Matthey, submitted by diligentcircle: https://opengameart.org/content/fireball-1
- Fire Crackling by AntumDeluge: https://opengameart.org/content/fire-crackling
- Fire Staff Sound Effects by LEGIT Audio: https://opengameart.org/content/fire-staff-sound-effects

Each sound id (variants are `<id>_1.ogg`, `<id>_2.ogg`, ...) and the files it is made from (`pack/original name`;
ii = Interface Sounds, im = Impact Sounds, rpg = RPG Audio, da = Digital Audio, ui = UI Audio, sf = Sci-fi Sounds,
ca = Casino Audio, mj = Music Jingles, oga = the OpenGameArt files above, listed by original file name):

| Sound id | Source files |
|---|---|
| `banish` | ii/glitch_003 |
| `bled_out` | da/lowDown |
| `bomb` | sf/explosionCrunch_002 |
| `boss_defeated` | im/impactBell_heavy_000, mj/jingles_SAX02, mj/jingles_STEEL10, sf/explosionCrunch_000 |
| `boss_phase` | im/impactBell_heavy_001, sf/lowFrequency_explosion_001 |
| `boss_spawn` | im/impactBell_heavy_000, sf/lowFrequency_explosion_000 |
| `boss_warn` | da/lowThreeTone |
| `card_select` | ca/card-place-2, ca/card-place-3 |
| `cast_beam` | im/impactSoft_heavy_000, oga/spell, oga/swish-5 |
| `cast_bolt` | oga/magic1, oga/swish-4, oga/swish-7, oga/swish-9 |
| `cast_chain` | im/impactMetal_light_000, im/impactMetal_light_001, im/impactMetal_light_002, oga/firecrack, sf/lowFrequency_explosion_001 |
| `cast_evo` | im/impactPlate_heavy_000, sf/lowFrequency_explosion_001 |
| `cast_fireball` | oga/LEGIT_FIR_Fire_Staff 13-Audio, oga/LEGIT_FIR_Fire_Staff 4-Audio, oga/swish-3, oga/swish-9 |
| `cast_glaive` | oga/swish-1, oga/swish-2, rpg/knifeSlice, rpg/knifeSlice2 |
| `cast_nova` | im/impactPlate_heavy_000, im/impactPlate_heavy_001, oga/LedasLuzta, oga/LedasLuzta2, oga/swish-8 |
| `cast_orbit` | oga/magic1, oga/swish-3 |
| `cast_thorn` | oga/cloth, oga/cloth-heavy, oga/swish-10, oga/swish-12, rpg/creak1, rpg/creak3 |
| `cast_wisp` | oga/bubble, oga/swish-2 |
| `chest_open` | da/powerUp6, rpg/creak2, rpg/metalLatch |
| `coin_shower` | ca/chips-handle-1, ca/chips-handle-3, rpg/handleCoins, rpg/handleCoins2 |
| `curse` | sf/slime_001 |
| `downed` | da/zapThreeToneDown |
| `elite_spawn` | im/impactBell_heavy_002 |
| `enemy_die` | im/impactSoft_heavy_000, im/impactSoft_heavy_001, im/impactSoft_heavy_002, im/impactWood_light_000, im/impactWood_light_001, im/impactWood_light_002, oga/bubble3 |
| `enemy_die_elite` | im/impactMetal_light_002, im/impactPlate_heavy_002, im/impactPunch_heavy_003, im/impactWood_medium_002, oga/bubble, oga/bubble2 |
| `enemy_hit` | im/impactSoft_medium_000, im/impactSoft_medium_001, im/impactSoft_medium_002, im/impactWood_light_000, im/impactWood_light_001, im/impactWood_light_002 |
| `evolution` | da/powerUp12, im/impactBell_heavy_000, mj/jingles_SAX02, sf/lowFrequency_explosion_000 |
| `fanfare` | da/powerUp11, da/powerUp12, im/impactBell_heavy_001, mj/jingles_PIZZI10, mj/jingles_PIZZI16, mj/jingles_SAX02, mj/jingles_SAX10, mj/jingles_STEEL10, mj/jingles_STEEL15 |
| `freeze` | im/impactGlass_heavy_001, oga/freeze |
| `fusion` | da/powerUp9, mj/jingles_STEEL15, sf/forceField_000, sf/lowFrequency_explosion_001 |
| `haz_boss` | sf/explosionCrunch_003, sf/explosionCrunch_004 |
| `heal` | da/powerUp2 |
| `hit_bolt` | ii/glass_003, ii/glass_004, ii/glass_005, im/impactGlass_light_000, im/impactGlass_light_001, im/impactGlass_light_002, im/impactSoft_medium_000, im/impactSoft_medium_001, im/impactSoft_medium_002 |
| `hit_fireball` | oga/fireball, oga/firecrack, sf/lowFrequency_explosion_000 |
| `hit_glaive` | im/impactMetal_light_000, im/impactMetal_light_001, im/impactMetal_light_002, im/impactPunch_medium_000, im/impactPunch_medium_001, im/impactPunch_medium_002 |
| `hit_orbit` | im/impactSoft_heavy_000, im/impactSoft_heavy_001, im/impactSoft_heavy_002, oga/magic1 |
| `hit_thorn` | im/impactSoft_medium_000, im/impactSoft_medium_001, im/impactSoft_medium_002, im/impactWood_light_000, im/impactWood_light_001, im/impactWood_light_002, rpg/knifeSlice2 |
| `hit_wisp` | im/impactSoft_medium_000, oga/bubble2 |
| `levelup` | da/powerUp11, mj/jingles_PIZZI16, mj/jingles_STEEL15 |
| `lobby_join` | ii/maximize_004 |
| `lobby_leave` | ii/minimize_004 |
| `lobby_ready` | ii/switch_003 |
| `obj_fail` | ii/error_006 |
| `obj_start` | im/impactBell_heavy_004 |
| `obj_win` | da/powerUp7, mj/jingles_STEEL15 |
| `pickup_soft` | ii/pluck_002 |
| `player_death` | da/lowDown, sf/lowFrequency_explosion_001 |
| `player_hurt` | im/impactPunch_heavy_000, im/impactPunch_heavy_001, im/impactPunch_heavy_002 |
| `reel_thunk` | im/impactPlank_medium_001, im/impactWood_heavy_001 |
| `reel_tick` | ii/tick_001, ii/tick_004 |
| `reroll` | ca/card-shuffle |
| `revive` | da/zapThreeToneUp |
| `second_wind` | da/powerUp12 |
| `shrine` | da/powerUp6 |
| `skip` | ii/scroll_002 |
| `spell_gained` | da/pepSound2 |
| `ui_back` | ii/back_001, ii/back_003 |
| `ui_buy` | rpg/handleCoins, rpg/handleCoins2 |
| `ui_click` | ui/click2, ui/click3 |
| `ui_close` | ii/close_002 |
| `ui_confirm` | ii/confirmation_001, ii/confirmation_003 |
| `ui_error` | ii/error_002, ii/error_004 |
| `ui_open` | ii/open_001 |
| `ui_refund` | ca/chips-handle-2 |
| `ui_select_wizard` | ii/select_006 |
| `ui_toggle` | ii/toggle_001 |
| `ui_unlock` | mj/jingles_SAX10, mj/jingles_STEEL15 |
| `wave_warn` | da/threeTone2 |
| `heartbeat` | generated (no source) |

## Opening cutscene (`scenes/intro/intro_audio.gd`)

The cutscene's drone, wind, riser, eye ticks, impact and sting are synthesised in code at launch (sine / noise / filter maths, no samples), so there is nothing to attribute. Its heartbeat is the existing generated `sfx/heartbeat.ogg`; the menu music handover uses `music/menu_uku.ogg`.
