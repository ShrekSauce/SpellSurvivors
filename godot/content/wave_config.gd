class_name WaveConfig
extends Resource
## All wave tuning. Index into enemy_types is the enemy's sim type id.

@export var enemy_types: Array[EnemyDef] = []

@export var run_length := 1260.0           # target run time: the final boss (spawned at 17:00, a ~3 min fight) should be dead by now; after it, unkillable hunters spawn

@export var table: WaveTable               # the per-minute wave table (Spawn Director v2)

@export_group("Spawning")
@export var max_alive := 600               # global cap on living enemies
## Past this multiple of the quota the "one group per type" trickle stops, so a player who isn't
## killing doesn't balloon the crowd past the intended build-up.
@export var trickle_ceiling := 1.25
@export var hp_growth_per_min := 0.08      # enemy hp +8% per minute (was 12%: the late growth below carries the chasers)
## Difficulty pass 2026-12-18: from `hp_growth_late_from` minutes on, enemy hp grows this much faster per minute (the players' damage
## output outgrew the +12 % a minute: from 12:00 nothing ever got near them). The total multiplier at minute m is
## 1 + hp_growth_per_min m (everyone) times 1 + hp_growth_late_per_min max(0, m - hp_growth_late_from) (the chasers only, so the spitters and
## hexers that hurt from range do not get tougher too: the crowd that presses on the team does).
@export var hp_growth_late_from := 6.0
@export var hp_growth_late_per_min := 0.25
## Difficulty pass 2026-12-18: one scale on every hit enemies land (contact and ranged). The crowd now reaches the wizards, so the hit that used to
## be rare is common: this is the dial that keeps the run winnable (about half the skilled-bot runs) without sending the crowd back out of reach.
## Scale on the table's alive quota (and so on the refill). 1.0 is the table as written; the pass uses it to keep the crowd that now reaches the wizards
## small enough to be survivable while the hit points still make it press.
@export var quota_scale := 0.6
@export var enemy_damage_scale := 0.55
## The same for hits from range (globs, beams, orbs, eruptions, boss attacks), on top of the map's `ranged_damage_mult`: ranged hits were nearly all the damage
## a team took, so they come down as the crowd's reach goes up.
@export var ranged_damage_scale := 0.6
## A boss's own attacks (slams, charges, meteors, beams) scale by this instead of the two above: the boss stays the threat of the run.
@export var boss_damage_scale := 0.5
## The co-op damage row (CoopScaling.DAMAGE) fades in over this many seconds: a four-player graveyard run was wiped at 5:17 by hits that cost a lone
## wizard a third of its health.
@export var coop_damage_ramp_s := 480.0
@export var damage_growth_per_min := 0.03  # enemy contact damage +3% per minute (flat armor and the 0.6 s i-frames made a dense crowd cost the same as a thin one)
@export var speed_ramp_seconds := 900.0    # enemy speed multiplier rises 1.0 -> speed_ramp_max over this time, then holds
@export var speed_ramp_max := 1.6
## Groups one spawn tick may add while it is catching up to the quota (was a constant 8). With the ring nearer and the crowd dying faster
## the refill, not the quota, set how many enemies were alive: from 6:00 on a skilled wizard had 80 enemies out against a quota of 300.
@export var fill_groups_max := 10
@export var group_spread := 1.8            # group members scatter within this radius of the group point

@export_group("Run start")
## Run-start crowd already on screen before the wizard drops in: (size, distance from the landing spot) pairs. The ones inside
## Sim.LANDING_RADIUS die on impact; groups at >= opening_fast_from distance are imps (they close in at once).
@export var opening_groups := PackedFloat32Array([4, 2.0, 5, 4.5, 4, 7.5, 4, 9.5, 5, 11.0])
@export var opening_fast_from := 9.0
## (the drop timing and blast radius are Sim.DROP_* / Sim.LANDING_RADIUS)

@export_group("Elites and boss")
@export var elite_min_type := 1            # elites are drawn from types >= this
## (the boss's hit points come from the "Boss fight" group below, not from a multiplier)

@export_group("Final pressure (after run_length with the boss alive)")
@export var final_shade: EnemyDef          # unkillable fast hunter ("The Gardener's Shades"); must be in enemy_types
@export var shade_interval := 4.0          # seconds between shades
@export var shade_max := 10

@export_group("Spawn ring")
@export var ring_min := 16.0               # distance from the targeted player: just off-screen
@export var ring_max := 19.0

@export_group("Knockback limits (difficulty pass 2026-12-18)")
## Stacked wards, tentacles and several players used to hold a crowd at arm's length: a shoved enemy can't be shoved again for this
## long, and one shove is at most this fast (u/s; an enemy then slides about a tenth of that in units). EnemyDef.knock_resist per type.
@export var knock_cooldown := 0.6
@export var knock_max := 4.0

@export_group("Elites and champions (difficulty pass 2026-12-18)")
## "The elites die in one second": an elite or champion summoned at an altar gets at least the hit points the team needs for `elite_ttk_s`
## (`champion_ttk_s`) of its own damage rate (the smoothed rate on everything x `elite_dps_share`, the part that lands on one target).
## The wave's usual elite multiplier is the floor, so an elite is never weaker than before.
## Crowd controller: from `crowd_from_min` the director scales the hit points of NEW ordinary spawns by `crowd_adapt` so that the whole living
## crowd holds about `crowd_life_s` seconds of the team's damage (Little's law: an enemy lives that long on average). Without it a
## team that kills everything within 8 u never meets a melee enemy. `crowd_adapt` moves by at most `crowd_step` per second, in [1, crowd_adapt_max].
@export var crowd_life_s := 6.0
@export var crowd_from_min := 9.0
@export var crowd_step := 0.02
@export var crowd_adapt_max := 25.0
@export var elite_ttk_s := 18.0
@export var champion_ttk_s := 22.0
@export var elite_dps_share := 0.5
@export var elite_hp_cap := 1.25            # an elite never gets more than this times the hit points its time-to-kill asks for (co-op row included)
@export var dps_ema_s := 45.0               # time constant of the smoothed team damage rate the elites and the boss are sized from
@export var elite_enrage_below := 0.5       # under this hp share an elite is enraged: faster and harder hitting
@export var elite_enrage_speed := 1.3
@export var elite_enrage_damage := 1.25
@export var elite_stomp_every := 7.0        # an elite (not a champion, which has its own slams) stomps a telegraphed circle at a wizard in reach
@export var elite_stomp_range := 5.0
@export var elite_stomp_radius := 2.2
@export var elite_stomp_damage := 14.0

@export_group("Boss fight (difficulty pass 2026-12-18)")
## The boss has 4 phases, each with its own hit points. Phase 0 starts from a guess (the team's recent damage rate on everything times
## `boss_dps_share`) and is re-measured once the team is hitting it; every later phase gets the damage rate the team showed in the one
## before, times `boss_dps_uptime` (a team is not on target every second), times `boss_phase_secs`.
@export var boss_phase_secs := 40.0        # seconds one phase's hit points are meant to last for the team that is there
@export var boss_phase_min_s := 30.0       # a phase lasts at least this long, however hard it is hit (the boss shows a shield meanwhile)
@export var boss_dps_uptime := 0.8
@export var boss_dps_share := 0.12         # first guess only: share of the team's recent damage rate that lands on one boss
@export var boss_phase_hp_floor := 6000.0  # x the co-op boss row; a phase never has fewer hit points than this
@export var boss_phase_hp_cap := 2.0e6
@export var boss_roar_s := 3.4             # the invulnerable transition beat
@export var boss_quota_mult := 0.45        # the ordinary crowd shrinks to this share of the table's quota while a boss lives
@export var boss_add_every := 15.0         # seconds between add waves during the fight (shorter in later phases) ...
@export var boss_add_faster := 2.0         # ... minus this per phase
@export var boss_add_count := 5            # enemies per wave (x the co-op spawn row); a phase change sends 1.6x that
@export var boss_add_ring_min := 12.0      # adds come from nearer than the ordinary ring: they arrive
@export var boss_add_ring_max := 15.0
@export var endless_boss_phase_secs := 17.0  # an endless boss return: shorter phases ...
@export var endless_boss_min_s := 10.0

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
@export var endless_boss_hp_step := 0.15       # each return has this much more hit points than the last (x1.15, x1.3 ...)
@export var endless_event_every := 75.0        # an encircle ring and a swarm line alternate this often
