class_name PlayerState
extends RefCounted
## Plain sim data for one player. No nodes.

const CONFIG := preload("res://content/player_config.tres")
const RADIUS := 0.5
const MAGNET_RADIUS := 3.0
const HURT_FLASH_TIME := 0.3

var id: int = 0
var wizard_id: String = "orbit"      # WizardDef id (comes from the join data)
var passive_id: String = ""          # WizardDef.passive_id, applied in Sim.add_player
var bonus_projectiles: int = 0       # passive "extra_projectile": +N bolts per volley
var echo_every: int = 0              # passive "arcane_echo": every Nth cast repeats once for free (0 = off)
var cast_count: int = 0              # casts so far (echo counting; echoes themselves don't count)
var aug_echoes: Array = []           # pending Echo-augment recasts: [SpellInstance, seconds until it fires]
var shrines_used := 0                # charge shrines this player filled
var curse_stacks := 0                # curse shrines taken (each adds the Curse tome's amount to `curse`)
var echoes: Array = []               # pending echo casts: [SpellInstance, seconds until it fires]
var quickstep: bool = false          # passive "quickstep" (Volt): one cast hitting 3 distinct enemies gives +15% move speed for 2 s
var quickstep_left: float = 0.0      # seconds of the Quickstep buff left (the +0.15 sits inside speed_mult while > 0)
var second_orbit_every: int = 0      # passive "second_orbit" (Dusk): every Nth cast of the glaive returns a second time (0 = off)
var second_orbit_count: int = 0      # casts of that spell so far
var chill_mult: float = 1.0          # passive "chill_lasts_longer": multiplies the duration of slows this player applies
var regen_per_sec: float = 0.0       # passive "hp_regen": fraction of max HP regenerated per second
var pos: Vector2 = Vector2.ZERO      # ground-plane position (x, z)
var prev_pos: Vector2 = Vector2.ZERO # position at previous tick, for render interpolation
var facing: float = 0.0              # yaw radians, 0 = facing -Z
## Dash capability (removed from the base game 2026-12-17; kept in the sim so an upgrade can grant it later). Off by default.
var can_dash: bool = false
## Run-start drop (Sim): seconds until this wizard lands. > 0 = still in the air: no input, not targetable, not hurtable,
## not drawn. Not networked: clients get `player_drop` once and keep their own clock.
var drop_left: float = 0.0
var drop_sent: bool = false
var dash_time_left: float = 0.0
var dash_cd_left: float = 0.0
var dash_dir: Vector2 = Vector2.ZERO
var moving: bool = false
var claim_anchor: Vector2 = Vector2.INF   # Sim._tick_claims (host only): where this wizard has been standing
var claim_t: float = 0.0                  # ... and for how long
var vel: Vector2 = Vector2.ZERO      # actual velocity of the last tick (dashes included)
var move_avg: Vector2 = Vector2.ZERO # smoothed recent move input; the wave director spawns ahead of it
var max_hp: float = CONFIG.base_max_hp
var hp: float = CONFIG.base_max_hp
var speed_mult: float = 1.0
var magnet_radius: float = MAGNET_RADIUS
var cooldown_mult: float = 1.0
var spells: Array[SpellInstance] = []
# ---- Tome stats (Sim.apply_card). Every spell reads these through SpellSystem / EnemyManager.
var area_mult: float = 1.0           # tome "area": blast / beam / shard sizes
var damage_mult: float = 1.0         # tome "damage": applied to every hit in EnemyManager.damage_enemy
var duration_mult: float = 1.0       # tome "duration": pools, statuses, beam time, shot lifetime
var proj_speed_mult: float = 1.0     # tome "projectiles" (non-step levels): shot / glaive speed
var crit_chance: float = 0.0         # tome "crit"
var crit_mult: float = 1.5           # damage multiplier of a crit (grows with the crit tome)
var luck: float = 0.0                # tome "luck": shifts the rarity roll (ProgressionConfig.roll_rarity)
var curse: float = 0.0               # tome "curse": enemies get +HP / +speed, spawn more; XP and gold go up
var xp_mult: float = 1.0             # tome "xp"
var armor: float = 0.0               # tome "armor": flat damage reduction per hit (a hit always deals >= 1)
# ---- Level-up charges (ProgressionConfig build layer)
var rerolls_left := 0
var skips_left := 0
var banishes_left := 0
var banished: Dictionary = {}        # card id -> true: removed from this player's pool for the run
var stat_levels: Dictionary = {}   # stat card id -> times taken
var alive: bool = true
## Co-op: down but not out (alive is false meanwhile). A teammate revives them within Sim.DOWN_BLEED seconds.
var downed: bool = false
var bleed_left: float = 0.0        # seconds until a downed player bleeds out
var revive_progress: float = 0.0   # seconds a teammate has stood next to them (Sim.REVIVE_TIME revives)
var hurt_flash: float = 0.0        # seconds of red feedback left
var stats := PlayerStats.new()
var second_wind_left: int = 1      # revive cores left (one free per run + the meta Revive extras; see Sim._second_wind)
var meta_revives: int = 0          # extra cores from the meta Revive upgrade (host-side only; they are used after the free one)
var meta_revive_hp: float = 0.0    # share of max HP those extra cores restore
var wind_invuln: float = 0.0       # seconds of second-wind invulnerability left (the model flickers)
var hurt_cd: float = 0.0            # contact-damage invulnerability window
var invulnerable: bool = false     # dev flag (stress tests)

func is_dashing() -> bool:
	return dash_time_left > 0.0

func find_spell(spell_id: String) -> SpellInstance:
	for s in spells:
		if s.def.id == spell_id:
			return s
	return null

## Tomes (passives) owned: card ids in pick order. Slot usage = this size.
func tome_ids() -> Array:
	var out: Array = []
	for k in stat_levels:
		if stat_levels[k] > 0:
			out.append(k)
	return out
