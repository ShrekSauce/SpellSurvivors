class_name WaveConfig
extends Resource
## All wave tuning. Index into enemy_types is the enemy's sim type id.

@export var enemy_types: Array[EnemyDef] = []

@export var run_length := 1200.0           # target run time: the final boss should be dead by now; after it, unkillable hunters spawn

@export var table: WaveTable               # the per-minute wave table (Spawn Director v2)

@export_group("Spawning")
@export var max_alive := 600               # global cap on living enemies
## Past this multiple of the quota the "one group per type" trickle stops, so a player who isn't
## killing doesn't balloon the crowd past the intended build-up.
@export var trickle_ceiling := 1.25
@export var hp_growth_per_min := 0.12      # enemy hp +12% per minute
@export var damage_growth_per_min := 0.06  # enemy contact damage +6% per minute (flat armor and the 0.6 s i-frames made a dense crowd cost the same as a thin one)
@export var speed_ramp_seconds := 900.0    # enemy speed multiplier rises 1.0 -> speed_ramp_max over this time, then holds
@export var speed_ramp_max := 1.2
@export var group_spread := 1.8            # group members scatter within this radius of the group point

@export_group("Run start")
## Run-start crowd already on screen before the wizard drops in: (size, distance from the landing spot) pairs. The ones inside
## Sim.LANDING_RADIUS die on impact; groups at >= opening_fast_from distance are imps (they close in at once).
@export var opening_groups := PackedFloat32Array([4, 2.0, 5, 4.5, 4, 7.5, 4, 9.5, 5, 11.0])
@export var opening_fast_from := 9.0
## (the drop timing and blast radius are Sim.DROP_* / Sim.LANDING_RADIUS)

@export_group("Elites and boss")
@export var elite_min_type := 1            # elites are drawn from types >= this
@export var boss_hp_mult := 8.0            # on top of the elite hp multiplier (the boss is an oversized elite)

@export_group("Final pressure (after run_length with the boss alive)")
@export var final_shade: EnemyDef          # unkillable fast hunter ("The Gardener's Shades"); must be in enemy_types
@export var shade_interval := 4.0          # seconds between shades
@export var shade_max := 10

@export_group("Spawn ring")
@export var ring_min := 18.0               # distance from the targeted player: just off-screen
@export var ring_max := 22.0

@export_group("Spawn bias (spawn ahead of a moving player)")
@export var bias_cone_deg := 60.0          # half-angle of the cone around the player's recent move direction
@export var bias_share := 0.5              # of spawns forced into the cone (at full ramp); with the uniform rest, ~2/3 land in it
@export var bias_ramp_seconds := 90.0      # bias share ramps 0 -> bias_share over this time (gentle opening)
@export var bias_tau := 2.5                # seconds over which the "recent" move direction is averaged
@export var bias_min_speed := 0.3          # averaged move magnitude (0-1) below which spawns stay uniform

@export_group("Claimed ground (punishes standing still)")
## A player who stays inside `claim_stay_radius` for `claim_stay_time` seconds gets a telegraphed strike on the spot, which
## leaves a damaging puddle (the ground is claimed). Moving on resets the timer, so it only ever hits a stationary wizard.
@export var claim_start := 30.0            # run time (s) the rule switches on (the opening is a warm-up)
@export var claim_stay_time := 6.0         # seconds standing before the strike is called (shortens with run time)
@export var claim_stay_time_min := 4.5
@export var claim_stay_radius := 2.2       # moving less than this from the anchor counts as standing
@export var claim_radius := 1.9            # strike circle radius
@export var claim_delay := 1.3             # telegraph time (raised to the walk-out time by HazardManager.fair_delay)
@export var claim_damage := 5.0           # grows with damage_growth_per_min
@export var claim_puddle_life := 1.0
@export var claim_puddle_dps := 1.0

@export_group("Encircle event")
@export var encircle_warn := 1.5           # "SURROUNDED!" warning lead time
@export var encircle_default_count := 24   # ring size when the row's event_count is 0
@export var encircle_radius := 12.5        # just on-screen (x half-extent; the ring is an ellipse)
@export var encircle_radius_z := 9.0       # z half-extent (the camera sees less depth than width)
@export var encircle_radius_jitter := 0.8

@export_group("Swarm line event")
@export var swarm_default_count := 30
@export var swarm_speed_mult := 1.5        # x the member def's speed (fast; the player can't outrun it)
@export var swarm_spacing := 0.9           # gap between members along the line
@export var swarm_start_dist := 22.0       # line starts this far from the player, off screen, and sweeps through
@export var swarm_exit_dist := 22.0        # ... and keeps going this far past the player before despawning

@export_group("Elite ambush event")
@export var ambush_default_count := 3

## The alive quota at run time t (from the wave table).
func target_alive(t: float) -> int:
	return table.minimum_at(t)

## Enemy speed multiplier at run time t: 1.0 at 0:00 rising linearly to speed_ramp_max, then capped.
func speed_mult(t: float) -> float:
	return lerpf(1.0, speed_ramp_max, clampf(t / speed_ramp_seconds, 0.0, 1.0))

## True when some row schedules a boss that wins the run when killed. Without one the run is won at run_length.
func has_final_boss() -> bool:
	for r in table.rows:
		if r.boss != null and r.boss.final_boss:
			return true
	return false

@export_group("Endless (after the final boss falls and the team keeps going)")
## Per minute past the boss. Applied on top of the usual per-minute growth above.
@export var endless_hp_per_min := 0.18         # enemy hp +18% per endless minute
@export var endless_damage_per_min := 0.05     # contact damage +5% per endless minute
@export var endless_speed_per_min := 0.015     # enemy speed +1.5% per endless minute ...
@export var endless_speed_cap := 1.55          # ... up to this total multiplier
@export var endless_spawn_per_min := 0.10      # alive quota and refill rate +10% per endless minute ...
@export var endless_quota_cap := 560           # ... up to this many alive
@export var endless_boss_first := 150.0        # the boss returns this long after it first fell ...
@export var endless_boss_every := 180.0        # ... and then this often (a breather of at least 45 s after each falls)
@export var endless_boss_hp_step := 0.6        # each return has this much more hp than the last (x1.6, x2.2, x2.8 ...)
@export var endless_event_every := 75.0        # an encircle ring and a swarm line alternate this often
