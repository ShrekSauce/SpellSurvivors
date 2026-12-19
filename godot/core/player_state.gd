class_name PlayerState
extends RefCounted
## Plain sim data for one player. No nodes.

const CONFIG := preload("res://content/player_config.tres")
const RADIUS := 0.5
const MAGNET_RADIUS := 3.0
const HURT_FLASH_TIME := 0.3

var id: int = 0
var wizard_id: String = "orbit"      # WizardDef id (comes from the join data)
var skin_id: String = ""             # cosmetic skin (SkinDefs id, "" = default); join data, never read by the sim rules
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
## Co-op start sync: a wizard whose machine had not finished loading when the shared drop began (Sim.park_late). 1 = parked (invulnerable,
## hidden on every peer, does not hold the world), 2 = falling in with its own drop (Sim._tick_late_drops). 0 = a normal wizard.
var late_state: int = 0
var dash_time_left: float = 0.0
var dash_cd_left: float = 0.0          # cooldown left of the Space ability (Dash or Blink tome; it is a plain dash when `can_dash`)
var dash_dir: Vector2 = Vector2.ZERO
## Space ability (Dash / Blink tomes, Sim._apply_stat): only one of the two is ever held. Synced in the player detail.
var can_blink: bool = false
var ability_cd: float = 0.0            # full cooldown of the ability (s)
var dash_time: float = 0.0             # tome dash: seconds the dash lasts (0 = PlayerConfig.dash_time)
var dash_spd: float = 0.0              # tome dash: speed (0 = Sim.dash_speed)
var blink_range: float = 0.0           # tome blink: how far it jumps
## Movement tomes. `momentum` (0..1, Pinwheel) builds while moving; `burst_left` (Alarm Bell) runs after a hit.
var momentum_max: float = 0.0          # Pinwheel: speed bonus at full momentum (fraction; 0 = tome not held)
var burst_bonus: float = 0.0           # Alarm Bell: speed bonus for `burst_dur` seconds after a hit (0 = not held)
const BURST_DURATION := 2.0           # Alarm Bell: seconds of speed after a hit
var momentum: float = 0.0
var burst_left: float = 0.0
## Dodge tome (and any later source): chance to avoid a hit entirely. Always read through `dodge_chance()` (hard cap).
const DODGE_CAP := 0.35
var dodge: float = 0.0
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
var rerolls_bought := 0              # rerolls / banishes bought with gold at the level-up screen (sets the next price)
var banishes_bought := 0
var boosts: Dictionary = {}          # basic boost id -> times taken (slotless endless boosts, Sim._apply_boost)
var banished: Dictionary = {}        # card id -> true: removed from this player's pool for the run
var stat_levels: Dictionary = {}   # stat card id -> times taken
var alive: bool = true
## Co-op: down but not out (alive is false meanwhile). A teammate fills the revive circle on this spot (Sim._tick_lives).
var downed: bool = false
var bleed_left: float = 0.0        # 0 while the circle is being filled; once it is full, the seconds left until the landing
var revive_progress: float = 0.0   # the revive bar, 0..1 (filled by helpers in the circle, drains slowly when nobody is in it)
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

## Copies everything `Sim.move_player` reads (a client's prediction body is a fresh PlayerState).
func copy_move_traits_from(o: PlayerState) -> void:
	speed_mult = o.speed_mult
	can_dash = o.can_dash
	can_blink = o.can_blink
	ability_cd = o.ability_cd
	dash_time = o.dash_time
	dash_spd = o.dash_spd
	blink_range = o.blink_range
	momentum_max = o.momentum_max
	burst_bonus = o.burst_bonus

## Chance to avoid a hit, capped at DODGE_CAP from all sources together.
func dodge_chance() -> float:
	return minf(dodge, DODGE_CAP)

func has_ability() -> bool:
	return can_dash or can_blink

## Current extra move speed (fraction of the base speed) from the movement tomes.
func move_boost() -> float:
	return momentum * momentum_max + (burst_bonus if burst_left > 0.0 else 0.0)

## Walking-speed multiplier: Swift Boots / Quickstep / shrines / meta (`speed_mult`) plus the tome boosts, capped at
## `CONFIG.max_move_speed_bonus` (+60%) over the base speed. Dash and Blink are not walking speed; slows apply after this.
func move_mult() -> float:
	return minf(speed_mult + move_boost(), 1.0 + CONFIG.max_move_speed_bonus)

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

## Fields a chest item can change (Sim._apply_stat / _apply_fusion / _apply_evolution / a spell level). A chest keeps a snapshot of them from
## before its first roll, so a rerolled or discarded item can be taken back and the rest replayed (Sim.chest_reroll / chest_discard). Runtime
## state (position, hp, cooldown timers of the stats) is NOT in here: it must not roll back. kit_test checks this list against every tome.
const BUILD_FIELDS := ["speed_mult", "max_hp", "magnet_radius", "cooldown_mult", "area_mult", "damage_mult", "duration_mult",
	"proj_speed_mult", "bonus_projectiles", "crit_chance", "crit_mult", "luck", "curse", "xp_mult", "armor", "regen_per_sec", "can_dash",
	"can_blink", "ability_cd", "dash_time", "dash_spd", "blink_range", "momentum_max", "burst_bonus", "dodge", "stat_levels"]

## The build as it is now: BUILD_FIELDS, a copy of every spell, and the counters a fusion / evolution bumps.
func build_snapshot() -> Dictionary:
	var snap := {"spells": spells.map(func(s: SpellInstance): return _clone_spell(s)), "fusions": stats.fusions,
		"evolved": stats.evolved.duplicate()}
	for f in BUILD_FIELDS:
		var v = get(f)
		snap[f] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	return snap

## Puts the build back as `snap` has it (the snapshot stays usable). HP follows max HP: a Vitality tome taken back takes its heal with it.
func restore_build(snap: Dictionary) -> void:
	var was_max := max_hp
	for f in BUILD_FIELDS:
		var v = snap[f]
		set(f, v.duplicate(true) if (v is Array or v is Dictionary) else v)
	hp = clampf(hp - (was_max - max_hp), 1.0, max_hp)
	spells.clear()
	for s in snap["spells"]:
		spells.append(_clone_spell(s))
	echoes.clear()   # pending recasts point at the old spell objects; a fusion / evolution clears them anyway
	aug_echoes.clear()
	stats.fusions = snap["fusions"]
	stats.evolved = snap["evolved"].duplicate()

static func _clone_spell(s: SpellInstance) -> SpellInstance:
	var c := SpellInstance.new(s.def)
	c.level = s.level
	c.cd_left = s.cd_left
	c.angle = s.angle
	c.prev_angle = s.prev_angle
	c.aux = s.aux
	c.aux2 = s.aux2
	c.anchor = s.anchor
	c.items = s.items   # runtime objects (Trail patches): shared on purpose, a copy would lose them
	c.augments = s.augments.duplicate()
	return c
