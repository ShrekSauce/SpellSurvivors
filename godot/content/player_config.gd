class_name PlayerConfig
extends Resource
## Player movement tuning: a stroll (halved again after playtest: 4.5 -> 2.25; enemies, shots and gems scaled with it).

@export var move_speed := 2.25
@export var dash_speed := 7.65      # dash distance = dash_speed * dash_time (-25% vs before)
@export var dash_time := 0.32  # doubled with the halved speed: same dash distance
@export var dash_cooldown := 1.2
@export var base_max_hp := 100.0    # starting max HP (Max HP tome and shrines add to it)
@export var hurt_cooldown := 0.5    # seconds of invulnerability (i-frames) after any hit
