class_name WaveRow
extends Resource
## One minute of the wave table (row index = run minute). See WaveTable and WaveDirector.

enum Event { NONE, ENCIRCLE, SWARM_LINE, ELITE_AMBUSH }

@export_group("Spawning")
## Enemy defs that may spawn this minute (must be in WaveConfig.enemy_types) and their pick weights.
@export var types: Array[EnemyDef] = []
@export var weights := PackedFloat32Array()
## Optional, parallel to `types`: seconds into this row before that type unlocks (e.g. imps at 2:30).
@export var type_delays := PackedFloat32Array()
## Alive quota. Each interval tick that finds fewer than this alive spawns groups until it is met.
@export var minimum := 10
## If >= 0 the quota ramps linearly from `minimum` to this over the minute (smooth build-up).
@export var minimum_end := -1
@export var interval := 1.0        # seconds between spawn ticks
@export var group_min := 3
@export var group_max := 4
## Chance per interval tick that one elite also spawns (rate per minute = chance * 60 / interval).
@export var elite_chance := 0.0

@export_group("Event")
@export var event: Event = Event.NONE
@export var event_time := 0.0      # seconds into the row when the event happens
## ENCIRCLE: ring size per player. SWARM_LINE: members. ELITE_AMBUSH: elites. 0 = a default.
@export var event_count := 0
@export var event_type: EnemyDef   # SWARM_LINE member def (default: the first type in WaveConfig)
## ELITE_AMBUSH: Totems planted beside the elites (static, pulse rings of slow shots until destroyed).
@export var event_totems := 0

@export_group("Boss")
@export var boss: EnemyDef
@export var boss_time := 0.0
