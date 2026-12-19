class_name EnemyDef
extends Resource
## Data for one enemy type. Elite variants are derived from the *_mult fields.

enum MeshKind { CAPSULE, SPHERE, BOX, CYLINDER, CONE }
## Per-type behaviour, dispatched in EnemyManager.
## CENTIPEDE: a head (the def with `body_def` set) trailing a chain of segments, each its own enemy; GOBLIN: the treasure goblin (flees).
enum Behavior { CHASE, CASTER, CHARGER, SPITTER, HEXER, WARDEN, BURROWER, TOTEM, BOSS, CENTIPEDE, GOBLIN }
## What a kill leaves behind (phase 4). EXPLODE: a pulsing circle that detonates (hurts players AND enemies); SPLIT: smaller enemies.
enum OnDeath { NONE, EXPLODE, SPLIT }
## DIRECT aims at the player; INTERCEPT aims at the player's predicted position.
enum Steer { DIRECT, INTERCEPT }

@export var display_name := "Enemy"
@export var max_hp := 20.0
@export var speed := 3.0
@export var radius := 0.4            # collision radius on the ground plane
@export var contact_damage := 5.0
@export var xp_value := 1
@export var color := Color.WHITE
@export var scale := 1.0             # visual scale
@export var mesh_kind: MeshKind = MeshKind.CAPSULE
@export var behavior: Behavior = Behavior.CHASE
## Model / walk-animation name (models/<name>.mesh.res). Empty = display_name lowercased with underscores.
@export var model := ""
@export var model_scale := 1.0       # extra scale of the model (normal layer)
@export var tint := Color.WHITE        # instance colour multiplier (white = the model's own colours)
@export var unkillable := false        # damage never lowers its hp (final-pressure hunters)
@export var final_boss := false        # killing it wins the run
@export var group_limit := 99          # at most this many spawn together in one wave group
## Share of every knockback this type ignores (0 = pushed like a ghoul, 0.6 = heavy). See EnemyManager.push and WaveConfig.knock_*.
@export_range(0.0, 1.0) var knock_resist := 0.0

@export_group("Steering")
@export var steer: Steer = Steer.DIRECT
@export var intercept_ratio := 1.0     # share of this type's spawns that intercept (if steer = INTERCEPT)
@export var turn_rate := 360.0         # degrees/s the heading can turn; forward speed drops while misaligned
@export var intercept_lead_max := 1.2  # max seconds of lead; also clamped to distance / speed

@export_group("Wave mix")
@export var mix_from := 0.0            # run time (s) this type starts blending into the mix
@export var mix_fade := 60.0           # seconds to fade in to its full weight
@export var in_ring := true            # may appear in encircle rings
@export var can_be_elite := true       # may be drawn for elite spawns
@export var trickle := true             # may be added by the over-quota trickle (one group of every unlocked type per tick); off for the big specials

@export_group("Caster")
@export var band_min := 8.0            # preferred distance band to the player
@export var band_max := 11.0
@export var strafe_mult := 0.6         # strafe speed as a fraction of speed
@export var attack_cooldown := 3.2
@export var fire_range := 14.0         # won't fire from further away than this
@export var proj_speed := 6.0
@export var proj_damage := 8.0
@export var proj_radius := 0.3
@export var proj_life := 4.0

@export_group("Charger")
@export var charge_trigger_range := 8.5  # starts the telegraph inside this distance
@export var telegraph_time := 0.6
@export var charge_speed := 14.0
@export var charge_time := 0.7
@export var recover_time := 0.9

@export_group("Elite")
@export var elite_hp_mult := 5.0
@export var elite_damage_mult := 1.5
@export var elite_scale_mult := 1.6
@export var elite_gem_count := 5
@export var boss_scale_mult := 1.5      # extra scale on top of elite when spawned as the boss
@export var elite_tint := Color(1.0, 0.8, 0.2)

@export_group("On death")
@export var on_death: OnDeath = OnDeath.NONE
@export var death_radius := 2.2        # EXPLODE: blast radius
@export var death_delay := 0.8         # EXPLODE: seconds of pulsing before it goes off
@export var death_damage := 22.0       # EXPLODE: damage to players
@export var death_enemy_damage := 70.0 # EXPLODE: damage to enemies
@export var split_into: EnemyDef       # SPLIT: what it breaks into
@export var split_count := 3

@export_group("Spitter")
@export var glob_count := 3
@export var glob_radius := 1.6
@export var glob_delay := 1.4          # flight time = telegraph time
@export var glob_damage := 10.0
@export var puddle_time := 4.0
@export var puddle_dps := 8.0

@export_group("Hexer")
@export var beam_length := 16.0
@export var beam_half_width := 0.55
@export var beam_delay := 1.0
@export var beam_damage := 14.0
@export var beam_track_rate := 1.1     # rad/s the line follows the player before it locks

@export_group("Warden")
@export var aura_radius := 5.5
@export var aura_reduction := 0.6      # shielded enemies take this much less damage

@export_group("Burrower")
@export var burrow_trigger := 11.0     # dives when the player is within this range
@export var burrow_speed := 4.5
@export var burrow_time := 2.2
@export var erupt_radius := 2.0
@export var erupt_delay := 1.1
@export var erupt_damage := 18.0

@export_group("Totem")
@export var ring_count := 12
@export var ring_speed := 2.6

@export_group("Boss")
@export var slam_radius := 3.2
@export var slam_damage := 26.0
@export var slam_delay := 1.8
@export var boss_charge_len := 22.0
@export var boss_charge_half_width := 1.3
@export var boss_charge_delay := 1.5
@export var boss_charge_speed := 17.85
@export var meteor_radius := 1.8
@export var meteor_damage := 16.0
@export var meteor_delay := 1.5
@export var rock_life := 5.0
## Which boss script runs (EnemyManager._boss_desire): 0 = Brute King (slams, charges, meteors), 1 = Hollow Sexton
## (open graves, spade fan, bell toll, raise dead, dirge spiral; see docs/ENEMY_DESIGN.md).
@export var boss_kind := 0
@export var add_def: EnemyDef          # kind 1: what "Raise Dead" lifts out of the graves (a normal enemy type in WaveConfig)
@export var grave_radius := 2.2        # kind 1: open-grave circle radius
@export var toll_radius := 5.5         # kind 1: the bell's inner circle (around the boss)
@export var spade_length := 16.0       # kind 1: spade-sweep line length
@export var spade_half_width := 1.3

@export_group("Centipede")
@export var body_def: EnemyDef         # head def only: what the middle segments are (a CENTIPEDE def without body_def is a segment)
@export var tail_def: EnemyDef         # head def only: the last segment
@export var segments_min := 8          # head def only: total length at spawn (head + body + tail), picked from the uid
@export var segments_max := 12
@export var seg_spacing := 0.95        # distance between segment centres
@export var weave_amp := 0.9           # radians the head's heading swings either side of "straight at the player"
@export var weave_hz := 0.42
@export var shrink_speed := 0.6        # speed gain at length 1: x(1 + this * (1 - alive / spawned))
@export var snap_speed := 10.0         # how fast a gap left by a dead segment closes (u/s)
@export var finish_gems := 6           # bonus gems when the last segment dies

@export_group("Treasure goblin")
@export var escape_time := 35.0        # seconds before it leaves through its portal
@export var sprint_mult := 1.35        # speed multiplier of its panic sprint (a wizard got close)
@export var coin_value := 2            # gold per coin it sheds when hit (plus a point per 5 minutes)

func model_name() -> String:
	return model if model != "" else display_name.to_lower().replace(" ", "_")
