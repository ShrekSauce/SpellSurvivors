class_name PlayerConfig
extends Resource
## Player movement tuning: a stroll (halved again after playtest: 4.5 -> 2.25; enemies, shots and gems scaled with it).

@export var move_speed := 2.3625   # +5% (playtest 2026-12-17); enemies, shots, gems scaled with it
@export var max_move_speed_bonus := 0.6   # cap on total walking speed over the base, all sources together (not dash / blink; slows apply after)
@export var dash_speed :=8.0325      # dash distance = dash_speed * dash_time (-25% vs before)
@export var dash_time := 0.32  # doubled with the halved speed: same dash distance
@export var dash_cooldown := 1.2
@export var base_max_hp := 100.0    # starting max HP (Max HP tome and shrines add to it)
## Co-op lives (2026-12-18): the team shares one pool; a wizard at 0 HP spends one and drops back in from the sky.
@export var coop_lives := 9
@export var coop_life_regen_s := 120.0      # one life comes back this often while the pool is below the max
@export var coop_respawn_delay := 4.0       # seconds from death to the landing
@export var coop_respawn_invuln := 2.5      # seconds nothing can hurt the wizard after landing
@export var hurt_cooldown := 0.5    # seconds of invulnerability (i-frames) after any hit
