class_name EnemyManager
extends RefCounted
## All enemies as structure-of-arrays. No nodes, no physics bodies.
## Dead enemies are flagged (hp <= 0) and swap-removed at the start of the next
## tick, so indices stay valid for spatial-hash queries between ticks.

signal enemy_died(pos: Vector2, type_id: int, elite: bool)
## A dying burning enemy passed its burn on (Kiln's passive): presentation draws a small arc.
signal burn_spread(from: Vector2, to: Vector2)
## A player's spell hit an enemy (after the damage tome and crits): position, final damage, whether it
## crit, spell id, owner. Presentation reads `crit` for damage numbers (phase 3 juice). Burn ticks don't emit.
signal damaged(pos: Vector2, amount: float, crit: bool, spell_id: String, owner: int)

## A player took a hit: damage dealt, and the direction the blow travelled (attacker -> player, unit; ZERO if unknown).
signal player_hurt(player_id: int, amount: float, from_dir: Vector2)
signal player_dodged(player_id: int, pos: Vector2)   # Dodge tome: a hit was avoided (Sim re-emits it)
var rng_dodge: SimRng                                # set by Sim
## A boss took a hit from a player's spell (position, final damage, crit): presentation shakes / hit-stops on it.
signal boss_hit(pos: Vector2, amount: float, crit: bool)

## An elite's shield broke (position): presentation plays the pop.
signal shield_popped(pos: Vector2)
## The boss entered a new phase (0 based) at this position.
signal boss_phase(phase: int, pos: Vector2)
## A presentation burst (BURST_* kind, size = a scale hint): a splitter cracking apart, a centipede's last segment, a goblin portal.
signal burst(pos: Vector2, kind: int, size: float)
## The last segment of a centipede died: bonus gems (owner = the player credited with the kill).
signal chain_cleared(pos: Vector2, owner: int, bonus_gems: int)
## The treasure goblin was hit (rate limited): it sheds a coin here.
signal coin_shed(pos: Vector2, uid: int)
## The treasure goblin reached its portal and left (position, uid).
signal goblin_escaped(pos: Vector2, uid: int)

const SEP_RADIUS := 1.0
const NO_HEADING := 1.0e9
const MIN_TURN_SPEED := 0.25 # forward speed fraction while facing away from the desired direction
const COLLIDE_SCALE := 0.8   # enemy body radius used against walls and blockers
const SLIDE_PUSH := 0.6      # tangential speed (x enemy speed) added while pressed against a blocker
const SEP_MAX_NEIGHBORS := 6
const SEP_WEIGHT := 1.5
const ACCEL := 10.0
const HASH_CELL := 2.0
const BOSS_CATCHUP_FROM := 45.0   # big maps: beyond this distance to the nearest player the boss speeds up (x1 at 45 u, up to x3.5)
const BOSS_CATCHUP_MAX := 2.5
const FLASH_TIME := 0.1
const LEGACY_SPEEDS := [4.8, 2.8, 1.6] # pre-retune speeds for the first three types (--legacy)

# Charger / generic behaviour states (EnemyManager.state).
const ST_APPROACH := 0
const ST_TELEGRAPH := 1
const ST_DASH := 2
const ST_RECOVER := 3
## Swarm-line member: ignores steering and separation, flies along `dir` (a velocity) for `timer`
## seconds, then despawns silently (no kill, no XP, no death VFX). Set by WaveDirector.
const ST_SWARM := 4
## Phase-4 behaviour states. Burrower: BURROW (underground, fast, untargetable) -> ERUPT (waiting under the circle) ->
## RECOVER (surfaced). Boss: RAIN (meteor shower), ROAR (phase change, a short pause).
const ST_BURROW := 5
const ST_ERUPT := 6
const ST_RAIN := 7
const ST_ROAR := 8
## A freshly split offspring flying outward (timer = pop time left; drawn as a hop), and the goblin leaving through its portal
## (timer = seconds left; drawn shrinking and spinning). Both ride the snapshot's per-enemy timer byte like a telegraph does.
const ST_POP := 9
const ST_PORTAL := 10
const GOBLIN_SHED_GAP := 0.1
const POP_TIME := 0.5
const POP_SPEED := 7.5
const POP_DRAG := 3.5
const BURST_SPLIT := 0
const BURST_CHAIN_END := 1
const BURST_PORTAL := 2
const PORTAL_TIME := 1.1
const GOBLIN_RADIUS := 0.45
const CHAIN_KNOCK := 0.35    # knockback on a centipede: a segment's push is passed to the head at this share (the body is dragged along)
## Elite modifier bits (EnemyManager.mods). Rolled for elites by the wave director.
const MOD_VOLATILE := 1
const MOD_MOLTEN := 2
const MOD_HASTED := 4
const MOD_SHIELDED := 8
const MOD_VAMPIRIC := 16
const MOD_SUMMONER := 32
const MOD_NAMES := {MOD_VOLATILE: "Volatile", MOD_MOLTEN: "Molten", MOD_HASTED: "Hasted", MOD_SHIELDED: "Shielded",
	MOD_VAMPIRIC: "Vampiric", MOD_SUMMONER: "Summoner"}
const ALL_MODS := [MOD_VOLATILE, MOD_MOLTEN, MOD_HASTED, MOD_SHIELDED, MOD_VAMPIRIC, MOD_SUMMONER]
## Marker bit (never rolled): an altar champion (AltarManager). Drawn bigger, labelled, drops the big chest.
const MOD_CHAMPION := 64
const HASTED_MULT := 1.4        # Hasted: +40% speed
const SHIELD_REDUCTION := 0.7   # Shielded: -70% damage until the shield pops
const SHIELD_HP_FRAC := 0.3     # ... which happens once it has taken this share of its max hp (after the reduction)
const VOLATILE_RADIUS := 2.8
const VOLATILE_DELAY := 1.2
const VOLATILE_DAMAGE := 24.0
const MOLTEN_STEP := 0.55       # seconds between fire patches while moving
const MOLTEN_LIFE := 3.0
const MOLTEN_DPS := 9.0
const VAMPIRIC_HEAL := 0.08     # share of max hp healed per hit it lands
const SUMMON_EVERY := 6.0
const SUMMON_COUNT := 2
const SUMMON_CAP := 520         # no summons past this many alive
## Boss fights (difficulty pass 2026-12-18): BOSS_PHASES phases, each with its own hit points (`hp` / `hp_max` of the boss are the CURRENT
## phase's). Spending a phase's hit points does not kill the boss: it holds at 1 hp ("shielded", `boss_info.shield`) until the phase has
## lasted `min_secs`, then a transition beat (ST_ROAR, invulnerable) opens the next phase with fresh hit points. Only the last phase dies.
## `boss_info.frac` is the whole bar: (phases done + the current phase's hp share) / BOSS_PHASES, so the gates sit at 75 / 50 / 25 %.
const BOSS_PHASES := 4
const BOSS_CAL_BUSY := 6         # phase 0 re-measures its hit points once the team has hit the boss in this many different seconds
const BURROW_CLOSE := 2.5
# Per-spell on-hit effects (statuses). Plain per-enemy timers, ticked inside _move.
const FX_NONE := 0
const FX_BURN := 1   # damage over time: power = damage per second
const FX_SLOW := 2   # chill: power = fraction of speed removed (0.4 = moves at 60%)
const FX_STUN := 3   # shock: a short full stop
const FX_ROOT := 4   # root: no movement
const ELITE_FX_MULT := 0.5   # stun / root duration multiplier on elites
const BOSS_FX_MULT := 0.25   # ... and on bosses
const SPREAD_RADIUS := 4.0   # burn spread: how far a dying burning enemy looks
const SPREAD_TARGETS := 2
const SPREAD_MIN_TIME := 2.0
const DESPAWN_HP := -1.0e9   # hp sentinel: removed by _sweep_dead without counting as a kill

var defs: Array[EnemyDef]
var count := 0
var kills := 0
var spawned := 0   # total enemies ever spawned this run (dev stats)
var stats: Dictionary = {}   # player id -> PlayerStats, registered by Sim
var owners: Dictionary = {}  # player id -> PlayerState, registered by Sim (damage tome, crits, armor)
var rng_crit: SimRng         # crit rolls (a "combat" stream set by Sim); null = no crits
var projectiles: EnemyProjectileManager   # set by Sim; casters fire into it
var legacy := false
var freeze_t := 0.0                       # freeze pickup: while > 0 every enemy stands still and deals no contact damage
## Set by Sim: called when a hit would kill a player; returns true if something (second wind) saved them.
var on_lethal: Callable
var speed_mult := 1.0                     # global enemy speed multiplier (time ramp), set by Sim each tick
var contact_damage_mult := 1.0            # contact damage growth over the run (WaveConfig.damage_growth_per_min), set by WaveDirector
var map: MapCollision                      # set by Sim; walls, water slow and blockers
var hazards: HazardManager                 # set by Sim; telegraphed attacks, puddles and rocks
var rng_haz: SimRng                        # hazard targeting (spitter scatter, meteor spots): a seeded stream set by Sim
## Live boss summary for the HUD (updated every tick the boss lives): {} when none, else {name, frac, phase, uid}.
var boss_info: Dictionary = {}
## Balance tooling: seconds this manager has ticked, and one entry per boss that spawned: {name, t0, t1 (-1 while alive), hp, killed}.
var clock := 0.0
var boss_log: Array = []
## Knockback limits (WaveConfig.knock_*): a push is dropped while the target is still in its cooldown, and one push is capped.
var knock_cooldown := 0.6
var knock_max := 4.0
## Elite behaviour, set by Sim from WaveConfig (enrage under a share of hp, a stomp at a wizard in reach).
var elite_enrage_below := 0.5
var elite_enrage_speed := 1.3
var elite_enrage_damage := 1.25
var elite_stomp_every := 7.0
var elite_stomp_range := 5.0
var elite_stomp_radius := 2.2
var elite_stomp_damage := 14.0
## Balance tooling: every elite that died: {type, champion, ttk (first hit to death), hp}. _elite_first maps uid -> clock of its first hit.
var elite_log: Array = []
var _elite_first: Dictionary = {}
## Boss fight tuning, set by Sim from WaveConfig (see the fields of the same name there).
var boss_roar_s := 3.4
var boss_hp_floor := 6000.0
var boss_hp_cap := 2.0e6
var boss_uptime := 0.8
## Set by the wave director right before it spawns a boss: {phase_secs, min_secs, prior_dps, extra}. Empty = a plain spawn (tests, dev):
## the boss then keeps its spawn hit points, split evenly over the phases, and measures nothing.
var boss_plan: Dictionary = {}
var bf_uid := -1              # the fight in progress (uid of the boss), -1 = none
var bf_plan: Dictionary = {}
var bf_phase_t := 0.0         # seconds spent in the current phase (the transition beat does not count)
var bf_held := false          # this phase's hit points are spent; waiting for the minimum time
var bf_cal := false           # phase 0 has been re-measured
var bf_sum := 0.0             # damage the team did to the boss in this phase
var bf_busy := 0              # different seconds of this phase in which the boss was hit
var _bf_sec := -1
var _bf_sec_dmg := 0.0
var boss_dps_obs := 0.0       # the last measured damage rate on the boss (per second the boss was being hit)
var _melee_hit := false   # set while a contact hit is being applied (hurt_player files the damage as melee, else ranged)
## Modifier bits of the enemy whose death is being announced (valid inside the enemy_died handlers only).
var dead_mods := 0

var pos := PackedVector2Array()
var prev_pos := PackedVector2Array()   # position at previous tick, for interpolation
var vel := PackedVector2Array()
var hp := PackedFloat32Array()
var type := PackedInt32Array()
var elite := PackedByteArray()
var flash := PackedFloat32Array()      # hit-flash seconds left, read by the renderer
var uid := PackedInt32Array()          # stable id (indices change on swap-remove)
var last_hit_owner := PackedInt32Array() # player id that last damaged it (-1 none)
var hit_until := PackedInt32Array()    # tick before which a hit-cooldown spell can't hit again
var flank := PackedByteArray()         # 1 = steers by intercept (aims at the predicted player position)
var state := PackedByteArray()         # behaviour state (charger: ST_*)
var timer := PackedFloat32Array()      # behaviour timer (caster fire cooldown, charger phase time left)
var dir := PackedVector2Array()        # charger: locked charge direction
var heading := PackedFloat32Array()    # facing angle (rad); enemies turn toward their desired direction at turn_rate
# Statuses (seconds left; 0 = none). The renderer tints from these.
var burn_t := PackedFloat32Array()
var burn_dps := PackedFloat32Array()
var burn_owner := PackedInt32Array()   # player that lit it (kills and damage stats credit them)
var slow_t := PackedFloat32Array()
var slow_f := PackedFloat32Array()     # speed multiplier while chilled
var stun_t := PackedFloat32Array()
var root_t := PackedFloat32Array()
# Phase 4
var hp_max := PackedFloat32Array()     # hp at spawn (hp fraction for phases and the boss bar)
var mods := PackedInt32Array()         # elite modifier bits
var shield_hp := PackedFloat32Array()  # Shielded elites: damage left before the shield pops
var aura_t := PackedFloat32Array()     # > 0 while a Warden's aura covers it (damage reduced)
var phase := PackedByteArray()         # boss phase (0..2)
var aux := PackedFloat32Array()        # behaviour scratch (spit counter, mod timers, rain spacing...)
var cyc := PackedInt32Array()          # behaviour counter (boss attack index, globs left)
var mod_t := PackedFloat32Array()      # modifier timer (Molten's fire-patch spacing)
var lure := PackedByteArray()          # 1 = walks to the objective crystal (decoy) instead of the nearest player, while it is active
var knock_cd := PackedFloat32Array()   # seconds until this enemy can be shoved again (knockback limit)
var elite_t := PackedFloat32Array()    # an elite's stomp timer

## Defend-the-crystal objective: lured CHASE enemies steer to `decoy_pos` and stop at `decoy_radius` (set by ObjectiveManager).
var decoy_on := false
var decoy_pos := Vector2.ZERO
var decoy_radius := 1.2
## Players whose burning kills spread the burn (Kiln passive). player id -> true. Set by Sim.
var spread_owners: Dictionary = {}

## One live centipede: its segments' uids, head first. Positions of the followers are written by _follow_chains.
class Chain extends RefCounted:
	var uids := PackedInt32Array()
	var ids := PackedInt32Array()     # type ids: head, body, tail
	var n0 := 1                       # length at spawn (the speed-up reads alive / n0)
	var phase := 0.0
	var age := 0.0
	var spacing := 0.95
	var snap := 10.0
	var dirty := false                # a member died: retype the survivors (head / body / tail) next tick
	var owner := -1                   # last player to kill a segment (the bonus gems are credited to them)

var _chains: Dictionary = {}          # chain id -> Chain
var _next_chain := 1
var _cidx: Dictionary = {}            # uid -> index of every centipede segment (rebuilt each tick, valid until the next sweep)
var _building := false
var _arena_half: float
var _next_uid := 1
var _hash: SpatialHash
var _near := PackedInt32Array()
var _near2 := PackedInt32Array()
var _spread_q := PackedFloat32Array()  # queued burn spreads: x, y, dps, time, owner per entry
var _burn_acc: Dictionary = {}          # player id -> burn damage dealt this tick (stats)
var _targets := PackedVector2Array()
var _target_vels := PackedVector2Array()
# Per-type caches so the hot loop avoids Resource property lookups.
var _t_speed := PackedFloat32Array()
var _t_radius := PackedFloat32Array()
var _t_damage := PackedFloat32Array()
var _t_behavior := PackedInt32Array()
var _t_turn := PackedFloat32Array()    # turn rate, rad/s
var _max_radius := 0.0
var _t_unkill := PackedByteArray()
var _t_knock_resist := PackedFloat32Array()   # EnemyDef.knock_resist per type
var _t_reduction := PackedFloat32Array()   # warden aura reduction per type (aura_t > 0 uses the strongest warden's)
var _split_ids := PackedInt32Array()       # SPLIT: the sim type id of each type's offspring (-1 none)
var _spawn_q: Array = []                   # deferred spawns [type, pos, kind, hp_mult] (splits, summons): flushed after the tick
var _aura_reduction := 0.6
var _cur_tv := Vector2.ZERO               # velocity of the nearest player (set per enemy in _move)
var _boss_hurry := false             # big maps: the boss is far from every player (see BOSS_CATCHUP_FROM)
var _teleport := Vector2.INF              # set by a behaviour that wants to jump (burrower surfacing)

func _init(p_defs: Array[EnemyDef], arena_half: float, p_legacy := false, capacity: int = 1024) -> void:
	defs = p_defs
	legacy = p_legacy
	_arena_half = arena_half
	_hash = SpatialHash.new(arena_half + 1.0, HASH_CELL)
	for ti in defs.size():
		var d := defs[ti]
		_t_speed.append(LEGACY_SPEEDS[ti] if legacy and ti < LEGACY_SPEEDS.size() else d.speed)
		_t_behavior.append(d.behavior)
		_t_turn.append(deg_to_rad(d.turn_rate))
		_t_radius.append(d.radius)
		_t_damage.append(d.contact_damage)
		_max_radius = maxf(_max_radius, d.radius)
		_t_unkill.append(1 if d.unkillable else 0)
		_t_knock_resist.append(d.knock_resist)
		if d.behavior == EnemyDef.Behavior.WARDEN:
			_aura_reduction = d.aura_reduction
	for d in defs:
		_split_ids.append(defs.find(d.split_into) if d.split_into != null else -1)
	_resize(capacity)

func _resize(cap: int) -> void:
	pos.resize(cap); prev_pos.resize(cap); vel.resize(cap)
	hp.resize(cap); type.resize(cap); elite.resize(cap)
	flash.resize(cap); uid.resize(cap); hit_until.resize(cap); last_hit_owner.resize(cap)
	flank.resize(cap); state.resize(cap); timer.resize(cap); dir.resize(cap); heading.resize(cap)
	burn_t.resize(cap); burn_dps.resize(cap); burn_owner.resize(cap)
	slow_t.resize(cap); slow_f.resize(cap); stun_t.resize(cap); root_t.resize(cap)
	hp_max.resize(cap); mods.resize(cap); shield_hp.resize(cap); aura_t.resize(cap)
	phase.resize(cap); aux.resize(cap); cyc.resize(cap); mod_t.resize(cap); lure.resize(cap); knock_cd.resize(cap); elite_t.resize(cap)

## kind: 0 normal, 1 elite, 2 boss (a boss is also an elite, drawn bigger).
## p_heading: initial facing angle; NO_HEADING means "face the first desired direction".
func spawn(type_id: int, p: Vector2, kind: int = 0, hp_mult: float = 1.0, p_flank := false, p_heading := NO_HEADING) -> int:
	if count == pos.size():
		_resize(count * 2)
	var d := defs[type_id]
	var i := count
	count += 1
	spawned += 1
	p = p.clamp(Vector2(-_arena_half, -_arena_half), Vector2(_arena_half, _arena_half))
	pos[i] = p
	prev_pos[i] = p
	vel[i] = Vector2.ZERO
	hp[i] = d.max_hp * hp_mult * (d.elite_hp_mult if kind > 0 else 1.0)
	if kind == 0 and _is_pressing(d):
		hp[i] *= crowd_adapt
	type[i] = type_id
	elite[i] = kind
	last_hit_owner[i] = -1
	flash[i] = 0.0
	hit_until[i] = 0
	flank[i] = 1 if p_flank else 0
	state[i] = ST_APPROACH
	dir[i] = Vector2.ZERO
	heading[i] = p_heading
	burn_t[i] = 0.0; burn_dps[i] = 0.0; burn_owner[i] = -1
	slow_t[i] = 0.0; slow_f[i] = 1.0; stun_t[i] = 0.0; root_t[i] = 0.0
	uid[i] = _next_uid
	_next_uid += 1
	hp_max[i] = hp[i]
	mods[i] = 0; shield_hp[i] = 0.0; aura_t[i] = 0.0; phase[i] = 0; aux[i] = 0.0; cyc[i] = 0; mod_t[i] = 0.0; lure[i] = 0; knock_cd[i] = 0.0; elite_t[i] = 3.0 + float(uid[i] % 4)
	# Stagger first shots by uid so a group of casters doesn't volley in sync (no RNG needed).
	timer[i] = 0.0
	match d.behavior:
		EnemyDef.Behavior.CASTER, EnemyDef.Behavior.SPITTER, EnemyDef.Behavior.HEXER, EnemyDef.Behavior.TOTEM:
			timer[i] = d.attack_cooldown * (0.3 + 0.7 * fposmod(uid[i] * 0.618034, 1.0))
		EnemyDef.Behavior.BURROWER:
			timer[i] = d.attack_cooldown * (0.2 + 0.5 * fposmod(uid[i] * 0.618034, 1.0))
		EnemyDef.Behavior.BOSS:
			timer[i] = 2.5
			_boss_start(i)
			boss_info = {"name": d.display_name, "frac": 1.0, "phase": 0, "uid": uid[i], "phases": BOSS_PHASES, "shield": false}
			boss_log.append({"name": d.display_name, "uid": uid[i], "t0": clock, "t1": -1.0, "hp": hp[i], "killed": false})
		EnemyDef.Behavior.GOBLIN:
			timer[i] = d.escape_time
		EnemyDef.Behavior.CENTIPEDE:
			if not _building:
				_start_chain(i, type_id, d, kind, hp_mult, p, p_heading)
	return i

## A centipede head was spawned (or a lone segment, in dev lineups): give it its body, laid out straight behind it. The length
## comes from the head's uid, so it is deterministic without a stream.
func _start_chain(hi: int, type_id: int, d: EnemyDef, kind: int, hp_mult: float, p: Vector2, p_heading: float) -> void:
	var ch := Chain.new()
	var cid := _next_chain
	_next_chain += 1
	_chains[cid] = ch
	ch.phase = uid[hi] * 1.7
	ch.spacing = d.seg_spacing
	ch.snap = d.snap_speed
	var n := 1
	if d.body_def != null:
		var body_id := defs.find(d.body_def)
		var tail_id := defs.find(d.tail_def) if d.tail_def != null else body_id
		ch.ids = PackedInt32Array([type_id, body_id, tail_id])
		n = d.segments_min + int(fposmod(uid[hi] * 0.618034, 1.0) * (d.segments_max - d.segments_min + 1))
		n = clampi(n, 2, maxi(d.segments_max, 2))
	else:
		ch.ids = PackedInt32Array([type_id, type_id, type_id])
	ch.n0 = n
	ch.uids.append(uid[hi])
	cyc[hi] = cid
	aux[hi] = 0.0
	var h := p_heading if p_heading < NO_HEADING * 0.5 else uid[hi] * 2.399963
	var back := -Vector2.from_angle(h)
	_building = true
	for k in range(1, n):
		var j := spawn(ch.ids[2] if k == n - 1 else ch.ids[1], p + back * (ch.spacing * k), kind, hp_mult, false, h)
		cyc[j] = cid
		aux[j] = float(k)
		ch.uids.append(uid[j])
	_building = false

func tick(dt: float, players: Dictionary) -> void:
	clock += dt
	freeze_t = maxf(0.0, freeze_t - dt)
	if bf_uid >= 0:
		_boss_gate()
	_sweep_dead()
	if not _spawn_q.is_empty():
		_flush_spawns()
	if not _chains.is_empty():
		_rebuild_cidx()
		_fix_chains()
	_targets.clear()
	_target_vels.clear()
	for id in players:
		var pl: PlayerState = players[id]
		if pl.alive:
			_targets.append(pl.pos)
			_target_vels.append(pl.vel)
	if count == 0:
		return
	_hash.rebuild(pos, count)
	if not _spread_q.is_empty():
		_apply_spreads()
	_move(dt)
	_contact_damage(dt, players)

## Where the living totems stand (a stationary behaviour: SolidProps makes them solid for the wizards and the other enemies).
func totem_positions() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in count:
		if _t_behavior[type[i]] == EnemyDef.Behavior.TOTEM and hp[i] > 0.0:
			out.append(pos[i])
	return out

func _move(dt: float) -> void:
	var nt := _targets.size()
	var blend := 1.0 - exp(-ACCEL * dt)
	var lo := Vector2(-_arena_half, -_arena_half)
	var hi := Vector2(_arena_half, _arena_half)
	var m := map
	for i in count:
		var p := pos[i]
		prev_pos[i] = p
		if flash[i] > 0.0:
			flash[i] -= dt
		if knock_cd[i] > 0.0:
			knock_cd[i] -= dt
		# Statuses tick here, in the one existing per-enemy loop.
		var spd_fx := 1.0
		var frozen := false
		if aura_t[i] > 0.0:
			aura_t[i] -= dt
		if burn_t[i] > 0.0:
			burn_t[i] -= dt
			var bd := burn_dps[i] * dt * (1.0 - _aura_reduction if aura_t[i] > 0.0 else 1.0)
			hp[i] -= bd
			if elite[i] == 2 and uid[i] == bf_uid:
				_boss_note(bd)
			last_hit_owner[i] = burn_owner[i]
			_burn_acc[burn_owner[i]] = _burn_acc.get(burn_owner[i], 0.0) + bd
		if _t_unkill[type[i]] != 0:
			hp[i] = hp_max[i]
		if slow_t[i] > 0.0:
			slow_t[i] -= dt
			spd_fx = slow_f[i]
		if stun_t[i] > 0.0:
			stun_t[i] -= dt
			frozen = true
		if root_t[i] > 0.0:
			root_t[i] -= dt
			frozen = true
		if freeze_t > 0.0:
			vel[i] = Vector2.ZERO
			continue
		if state[i] == ST_SWARM:
			timer[i] -= dt
			if timer[i] <= 0.0:
				hp[i] = DESPAWN_HP
			vel[i] = dir[i]
			pos[i] = (p + dir[i] * dt).clamp(lo, hi)
			continue
		if state[i] == ST_POP:   # a split offspring flying outward: drag-slowed, no steering, then it chases
			timer[i] -= dt
			if timer[i] <= 0.0:
				state[i] = ST_APPROACH
			else:
				var pv := vel[i] * exp(-POP_DRAG * dt)
				vel[i] = pv
				pos[i] = (p + pv * dt).clamp(lo, hi)
				continue
		var t0 := type[i]
		var bh0 := _t_behavior[t0]
		if bh0 == EnemyDef.Behavior.GOBLIN:
			mod_t[i] -= dt   # coin-shed cooldown (ticks even while it is held)
			if _goblin_clock(i, dt):
				continue   # stepping into its portal
		elif bh0 == EnemyDef.Behavior.CENTIPEDE:
			if aux[i] > 0.0:
				continue   # a follower: _follow_chains places it
			var cfx := _chain_fx(i)   # the head moves for the whole body: held when it, or half the segments, are
			if cfx.x > 0.0:
				frozen = true
			spd_fx = minf(spd_fx, cfx.y)
		if nt == 0 or frozen:
			vel[i] = vel[i].lerp(Vector2.ZERO, blend) if nt == 0 else Vector2.ZERO
			continue
		var bk := 0
		var bd2 := p.distance_squared_to(_targets[0])
		for k in range(1, nt):
			var d2 := p.distance_squared_to(_targets[k])
			if d2 < bd2:
				bd2 = d2
				bk = k
		var best := _targets[bk]
		_cur_tv = _target_vels[bk]
		var t := type[i]
		var md := mods[i]
		var spd := _t_speed[t] * speed_mult * spd_fx * (HASTED_MULT if (md & MOD_HASTED) != 0 else 1.0)
		if elite[i] == 1 and hp[i] < hp_max[i] * elite_enrage_below:
			spd *= elite_enrage_speed
		if md != 0:
			_mod_tick(i, md, p, dt)
		if elite[i] == 1 and (md & MOD_CHAMPION) == 0 and hazards != null:
			_elite_stomp(i, t, best, sqrt(bd2), dt)
		var dist := sqrt(bd2)
		var desired := Vector2.ZERO
		var touch := _t_radius[t] + PlayerState.RADIUS
		var override_vel := false
		var bh := _t_behavior[t]
		var lured := decoy_on and lure[i] != 0 and bh == EnemyDef.Behavior.CHASE
		if lured:   # Defend the crystal: this one walks to the crystal and ignores the players
			best = decoy_pos
			bd2 = p.distance_squared_to(best)
			dist = sqrt(bd2)
			touch = _t_radius[t] + decoy_radius
		if bh == EnemyDef.Behavior.WARDEN:
			_warden_aura(i, t, p)
		_boss_hurry = false
		if bh == EnemyDef.Behavior.BOSS and dist > BOSS_CATCHUP_FROM and m != null and m.def.boss_arena.z > 0.0:
			# Big maps: the boss spawns at the fixed arena, possibly 150+ u from everyone; it hurries (no attacks) until near a player.
			spd *= 1.0 + minf((dist - BOSS_CATCHUP_FROM) / 25.0, BOSS_CATCHUP_MAX)
			_boss_hurry = true
		match bh:
			EnemyDef.Behavior.SPITTER:
				desired = _spitter_desire(i, t, p, best, dist, spd, dt)
			EnemyDef.Behavior.HEXER:
				desired = _hexer_desire(i, t, p, best, dist, spd, dt)
			EnemyDef.Behavior.BURROWER:
				desired = _burrower_desire(i, t, p, best, dist, spd, dt)
				override_vel = state[i] == ST_BURROW or state[i] == ST_ERUPT
			EnemyDef.Behavior.TOTEM:
				_totem_tick(i, t, p, dist, dt)
				vel[i] = Vector2.ZERO
				continue
			EnemyDef.Behavior.BOSS:
				desired = _boss_desire(i, t, p, best, dist, spd, dt)
				override_vel = state[i] != ST_APPROACH
			EnemyDef.Behavior.CENTIPEDE:
				desired = _centipede_desire(i, t, p, best, dist, spd, dt)
			EnemyDef.Behavior.GOBLIN:
				desired = _goblin_desire(i, t, p, spd, dt)
				override_vel = state[i] == ST_PORTAL
			_:
				pass
		match bh:
			EnemyDef.Behavior.CASTER:
				desired = _caster_desire(i, t, p, best, dist, spd, dt)
			EnemyDef.Behavior.CHARGER:
				desired = _charger_desire(i, t, p, best, dist, spd, dt)
				override_vel = state[i] == ST_DASH
			EnemyDef.Behavior.CHASE, EnemyDef.Behavior.WARDEN:
				if bd2 > touch * touch * 0.64: # stop just inside contact range
					var aim := best
					if flank[i] != 0 and not lured:
						# Intercept: aim at where the player will be. Lead is clamped by distance
						# (time to reach them) so enemies right next to the player don't overshoot.
						aim += _target_vels[bk] * minf(defs[t].intercept_lead_max, dist / spd)
					var to_aim := aim - p
					var l := to_aim.length()
					if l > 0.001:
						desired = to_aim * (spd / l)
		# Limited turn rate: rotate the heading toward the desired direction and slow down while
		# misaligned, so enemies drift and overshoot instead of homing perfectly.
		var dl2 := desired.length_squared()
		if dl2 > 0.0001 and not override_vel:
			var want := desired.angle()
			var hd := heading[i]
			if hd > 1.0e8:
				hd = want
			var step := _t_turn[t] * dt
			hd += clampf(angle_difference(hd, want), -step, step)
			heading[i] = hd
			desired = Vector2.from_angle(hd) * (sqrt(dl2) * maxf(MIN_TURN_SPEED, cos(angle_difference(hd, want))))
		# Separation from nearby enemies (capped neighbour count keeps clumps cheap).
		var n := 0 if (bh == EnemyDef.Behavior.CENTIPEDE or bh == EnemyDef.Behavior.GOBLIN) else _hash.query_radius(p, SEP_RADIUS, pos, _near, SEP_MAX_NEIGHBORS + 1)
		var push := Vector2.ZERO
		for k in n:
			var j := _near[k]
			if j == i:
				continue
			var off := p - pos[j]
			var l2 := off.length_squared()
			if l2 < 0.0001:
				push += Vector2.from_angle(i * 2.399963)
			else:
				var l := sqrt(l2)
				push += off * ((1.0 - l / SEP_RADIUS) / l)
		if override_vel:
			# A charger mid-dash keeps its locked line: no steering, no separation.
			vel[i] = desired
			pos[i] = (p + desired * dt).clamp(lo, hi)
			if m != null and m.has_props() and bh != EnemyDef.Behavior.BURROWER:   # still stopped by a chest, an altar, an objective prop
				m.hit = false
				pos[i] = m.push_props(pos[i], _t_radius[t] * COLLIDE_SCALE)
			if _teleport != Vector2.INF:
				pos[i] = _teleport
				prev_pos[i] = _teleport
				_teleport = Vector2.INF
			continue
		desired += push * (spd * SEP_WEIGHT)
		var v := vel[i].lerp(desired, blend)
		vel[i] = v
		if bh == EnemyDef.Behavior.GOBLIN and m != null:   # the goblin respects walls, props and water: it has to weave round them
			var np := m.advance(p, v * dt, GOBLIN_RADIUS).clamp(lo, hi)
			pos[i] = np
			# cornered? (a wall, a prop or the map edge swallowing the step): cyc counts the ticks, _goblin_desire turns it sideways
			cyc[i] = mini(cyc[i] + 1, 600) if np.distance_to(p) < v.length() * dt * 0.4 and state[i] != ST_PORTAL else maxi(cyc[i] - 3, 0)
		else:
			var np2 := (p + v * dt).clamp(lo, hi)
			if m != null and m.has_props():
				# Solid props (chests, altars, shrines, objective props): pushed out, and slid round them towards the target's side, so a
				# crowd flows past instead of piling up (the old COLLIDE_SCALE / SLIDE_PUSH steering). Trees and rocks still do not stop enemies.
				m.hit = false
				var q := m.push_props(np2, _t_radius[t] * COLLIDE_SCALE)
				if m.hit:
					var pn := Vector2(m.hit_nx, m.hit_ny)
					var into := v.dot(pn)
					var vs := v - pn * minf(into, 0.0)
					var tg := Vector2(-pn.y, pn.x)
					var way := tg.dot(best - p)
					if absf(way) < 0.05:
						way = 1.0 if (uid[i] & 1) == 0 else -1.0
					vel[i] = vs + (tg if way > 0.0 else -tg) * (spd * SLIDE_PUSH)
					np2 = q
			pos[i] = np2
	if not _chains.is_empty():
		_follow_chains(dt)
	if not _burn_acc.is_empty():
		for o in _burn_acc:
			var ps: PlayerStats = stats.get(o)
			if ps:
				ps.add_damage("fireball", _burn_acc[o])
		_burn_acc.clear()

## Caster: hold a distance band, strafe inside it, fire a slow shot on cooldown.
func _caster_desire(i: int, t: int, p: Vector2, best: Vector2, dist: float, spd: float, dt: float) -> Vector2:
	var d := defs[t]
	var to := (best - p) / maxf(dist, 0.001)
	var out := Vector2.ZERO
	if dist < d.band_min:
		out = -to * spd
	elif dist > d.band_max:
		out = to * spd
	else:
		var side := 1.0 if (uid[i] & 1) == 0 else -1.0
		out = to.rotated(side * PI * 0.5) * (spd * d.strafe_mult)
	timer[i] -= dt
	if timer[i] <= 0.0 and dist <= d.fire_range and projectiles != null:
		timer[i] = d.attack_cooldown
		projectiles.spawn(p + to * (_t_radius[t] + 0.2), to * d.proj_speed, d.proj_damage,
			d.proj_radius, d.proj_life, t)
	return out

## Charger: approach -> telegraph (stand still, direction locked) -> straight dash -> recover.
func _charger_desire(i: int, t: int, p: Vector2, best: Vector2, dist: float, spd: float,
		dt: float) -> Vector2:
	var d := defs[t]
	match state[i]:
		ST_TELEGRAPH:
			timer[i] -= dt
			if timer[i] <= 0.0:
				state[i] = ST_DASH
				timer[i] = d.charge_time
			return Vector2.ZERO
		ST_DASH:
			timer[i] -= dt
			if timer[i] <= 0.0:
				state[i] = ST_RECOVER
				timer[i] = d.recover_time
				return Vector2.ZERO
			return dir[i] * d.charge_speed
		ST_RECOVER:
			timer[i] -= dt
			if timer[i] <= 0.0:
				state[i] = ST_APPROACH
			return Vector2.ZERO
	if dist <= d.charge_trigger_range:
		state[i] = ST_TELEGRAPH
		timer[i] = d.telegraph_time
		dir[i] = (best - p) / maxf(dist, 0.001)
		return Vector2.ZERO
	return (best - p) * (spd / maxf(dist, 0.001))

func _contact_damage(dt: float, players: Dictionary) -> void:
	for id in players:
		var pl: PlayerState = players[id]
		pl.hurt_cd = maxf(0.0, pl.hurt_cd - dt)
		if not pl.alive or pl.invulnerable or pl.hurt_cd > 0.0 or freeze_t > 0.0:
			continue
		var n := _hash.query_radius(pl.pos, PlayerState.RADIUS + _max_radius, pos, _near)
		for k in n:
			var j := _near[k]
			if hp[j] <= 0.0:
				continue
			var t := type[j]
			if _t_damage[t] <= 0.0 or state[j] == ST_BURROW or state[j] == ST_ERUPT:
				continue
			if pl.pos.distance_to(pos[j]) > _t_radius[t] + PlayerState.RADIUS:
				continue
			var dmg := _t_damage[t] * contact_damage_mult * (defs[t].elite_damage_mult if elite[j] else 1.0)
			if elite[j] == 1 and hp[j] < hp_max[j] * elite_enrage_below:
				dmg *= elite_enrage_damage
			_melee_hit = true
			hurt_player(pl, dmg, t, pos[j])
			_melee_hit = false
			if (mods[j] & MOD_VAMPIRIC) != 0:
				hp[j] = minf(hp_max[j], hp[j] + hp_max[j] * VAMPIRIC_HEAL)
			break

## Per-map scale on ranged / hazard damage (MapDef.ranged_damage_mult); contact damage and the claimed-ground strike are unaffected.
var ranged_mult := 1.0
## Difficulty pass: WaveConfig.enemy_damage_scale x ranged_damage_scale for the ordinary ranged enemies; a boss's own attacks take boss_damage_scale instead.
var ranged_scale := 1.0
var boss_scale := 1.0
var coop_damage := 1.0   # CoopScaling.damage of the run's player count, set by WaveDirector (contact_damage_mult already carries it)
func ranged(dmg: float, src_type: int) -> float:
	if src_type < 0:
		return dmg
	var sc := boss_scale if defs[src_type].behavior == EnemyDef.Behavior.BOSS else ranged_scale
	return dmg * ranged_mult * sc * coop_damage

## `from` is where the blow came from (an enemy or shot position); it gives the player_hurt event its direction.
## `ticking` marks the damage ticks of standing in a ground hazard (zones, puddles): the Dodge tome never applies to those.
func hurt_player(pl: PlayerState, dmg: float, enemy_type: int, from := Vector2.INF, ticking := false) -> void:
	if not ticking and pl.dodge > 0.0 and rng_dodge != null and rng_dodge.randf() < pl.dodge_chance():
		pl.hurt_cd = PlayerState.CONFIG.hurt_cooldown   # an avoided hit still uses up the i-frame window (no re-roll next tick)
		player_dodged.emit(pl.id, pl.pos)
		return
	if pl.burst_bonus > 0.0:   # Alarm Bell: a hit that lands starts the speed burst
		pl.burst_left = PlayerState.BURST_DURATION
	dmg = maxf(minf(1.0, dmg), dmg - pl.armor) # armor tome: flat reduction, a hit always deals at least 1 (or all of it when it was smaller: the scaled damage ticks of a puddle)
	pl.stats.damage_taken += minf(dmg, pl.hp)
	var split: Array = pl.stats.taken_split.get(int(clock / 60.0), [0.0, 0.0])
	split[0 if _melee_hit else 1] += minf(dmg, pl.hp)
	pl.stats.taken_split[int(clock / 60.0)] = split
	if _melee_hit:
		pl.stats.taken_melee += minf(dmg, pl.hp)
	else:
		pl.stats.taken_ranged += minf(dmg, pl.hp)
	if not boss_info.is_empty():
		pl.stats.boss_hits += 1   # Wardrobe: Scarecrow (kill the boss without being hit)
	pl.stats.taken_by_type[enemy_type] = pl.stats.taken_by_type.get(enemy_type, 0.0) + minf(dmg, pl.hp)
	pl.hp -= dmg
	pl.hurt_cd = PlayerState.CONFIG.hurt_cooldown
	pl.hurt_flash = PlayerState.HURT_FLASH_TIME
	var away := pl.pos - from if from != Vector2.INF else Vector2.ZERO
	player_hurt.emit(pl.id, dmg, away.normalized() if away.length_squared() > 0.0001 else Vector2.ZERO)
	if pl.hp <= 0.0 and pl.alive:
		if on_lethal.is_valid() and on_lethal.call(pl):
			return
		pl.hp = 0.0
		pl.alive = false
		pl.stats.killed_by_type = enemy_type
		print("Player %d died" % pl.id)

## Damages one enemy by index and triggers its hit flash.
func damage_enemy(i: int, dmg: float, owner: int = -1, spell_id: String = "") -> void:
	var st := state[i]
	if st == ST_BURROW or st == ST_ERUPT or st == ST_PORTAL:
		return # a burrower underground (or a goblin stepping into its portal) can't be hit
	if _t_unkill[type[i]] != 0:
		flash[i] = FLASH_TIME
		return
	if elite[i] == 2 and st == ST_ROAR:
		flash[i] = FLASH_TIME   # a boss between phases cannot be hurt
		return
	if aura_t[i] > 0.0:
		dmg *= 1.0 - _aura_reduction   # a Warden's shield
	var crit := false
	var pl: PlayerState = owners.get(owner)
	if pl != null:
		dmg *= pl.damage_mult
		if pl.crit_chance > 0.0 and rng_crit != null and rng_crit.randf() < pl.crit_chance:
			dmg *= pl.crit_mult
			crit = true
		damaged.emit(pos[i], dmg, crit, spell_id, owner)
		if elite[i] == 2:
			boss_hit.emit(pos[i], dmg, crit)
	if shield_hp[i] > 0.0:   # Shielded elite: most of the damage is absorbed until the shield pops
		dmg *= 1.0 - SHIELD_REDUCTION
		shield_hp[i] -= dmg
		if shield_hp[i] <= 0.0:
			shield_popped.emit(pos[i])
	var dealt := minf(dmg, hp[i]) # overkill doesn't count as damage dealt
	if elite[i] == 1 and not _elite_first.has(uid[i]):
		_elite_first[uid[i]] = clock
	if elite[i] == 2 and uid[i] == bf_uid:
		_boss_note(dmg)   # the fight's damage meter counts hits on a shielded boss too (that is the team's output)
		if bf_held:
			dealt = 0.0   # a boss whose phase is spent takes nothing: not credited either
	hp[i] -= dmg
	flash[i] = FLASH_TIME
	last_hit_owner[i] = owner
	var s: PlayerStats = stats.get(owner)
	if s:
		s.add_damage(spell_id, dealt)
	if _t_behavior[type[i]] == EnemyDef.Behavior.GOBLIN and mod_t[i] <= 0.0 and hp[i] > 0.0:
		mod_t[i] = GOBLIN_SHED_GAP   # the treasure goblin sheds a coin every time it is hit (rate limited)
		coin_shed.emit(pos[i], uid[i])

## Freeze pickup: every enemy stands still (and can't hurt anyone) for `t` seconds.
func freeze(t: float) -> void:
	freeze_t = maxf(freeze_t, t)

## Bomb pickup: kills every normal enemy within `r` of `center`, deals `elite_dmg` to elites, spares bosses.
## Credited to `owner` as "bomb". Returns enemies hit.
func bomb(center: Vector2, r: float, owner: int, elite_dmg: float) -> int:
	var hits := 0
	var r2 := r * r
	var s: PlayerStats = stats.get(owner)
	for j in count:
		if hp[j] <= 0.0 or elite[j] == 2 or _t_unkill[type[j]] != 0 or center.distance_squared_to(pos[j]) > r2:
			continue
		var dmg := hp[j] if elite[j] == 0 else minf(elite_dmg, hp[j] + 1.0)
		if s:
			s.add_damage("bomb", minf(dmg, hp[j]))
		hp[j] -= dmg + (0.001 if elite[j] == 0 else 0.0)
		flash[j] = FLASH_TIME
		last_hit_owner[j] = owner
		hits += 1
	return hits

## Up to `k` rooted, living enemies within `r` of `center` (nearest first).
func rooted_near(center: Vector2, r: float, k: int) -> PackedInt32Array:
	var n := _hash.query_radius(center, r + _max_radius, pos, _near)
	var found: Array = []
	for q in n:
		var j := _near[q]
		if hp[j] > 0.0 and root_t[j] > 0.0 and center.distance_to(pos[j]) <= r:
			found.append([center.distance_squared_to(pos[j]), j])
	found.sort_custom(func(a, b): return a[0] < b[0])
	var out := PackedInt32Array()
	for e in found:
		if out.size() >= k:
			break
		out.append(e[1])
	return out

## The run-start landing: every ordinary enemy within `r` dies on the spot (credited to `owner`, so the kill, death effects and
## gems are the normal ones); elites lose `elite_frac` of their max hp and are thrown back; bosses are only pushed.
func landing_blast(center: Vector2, r: float, owner: int, elite_frac: float) -> void:
	var n := _hash.query_radius(center, r + _max_radius, pos, _near)
	for k in n:
		var j := _near[k]
		if hp[j] <= 0.0 or center.distance_to(pos[j]) > r + _t_radius[type[j]] or _t_unkill[type[j]] != 0:
			continue
		if elite[j] == 0:
			hp[j] = 0.0
			last_hit_owner[j] = owner
			flash[j] = FLASH_TIME
			continue
		if elite[j] == 1:
			hp[j] = maxf(1.0, hp[j] - hp_max[j] * elite_frac)
			flash[j] = FLASH_TIME
		var off := pos[j] - center
		var l := off.length()
		vel[j] += (off / l if l > 0.001 else Vector2.RIGHT) * 9.0

## An elite that is not a champion stomps: a telegraphed circle on the nearest wizard once one is within reach, on a timer (champions have
## their own slams in AltarManager). It punishes standing next to it, so the fight is not a damage sponge only.
func _elite_stomp(i: int, t: int, best: Vector2, dist: float, dt: float) -> void:
	elite_t[i] -= dt
	if elite_t[i] > 0.0 or dist > elite_stomp_range:
		return
	elite_t[i] = elite_stomp_every * (0.7 if hp[i] < hp_max[i] * elite_enrage_below else 1.0)
	var r := elite_stomp_radius
	hazards.spawn_circle(best + _cur_tv * 0.25, r, maxf(0.9, hazards.fair_delay(r)), elite_stomp_damage * contact_damage_mult, HazardManager.Style.DANGER, t)

## One shove on enemy j, under the knockback limits (difficulty pass 2026-12-18): heavy types resist a share of it (EnemyDef.knock_resist),
## one push is at most `knock_max` (a velocity change, u/s), and a shoved enemy cannot be shoved again for `knock_cooldown` seconds, so
## stacked wards, tentacles and several players cannot hold a crowd at arm's length.
func push(j: int, imp: Vector2) -> void:
	if knock_cd[j] > 0.0:
		return
	imp *= 1.0 - _t_knock_resist[type[j]]
	var l := imp.length()
	if l > knock_max:
		imp *= knock_max / l
	vel[j] += imp
	knock_cd[j] = knock_cooldown

## Shoves every enemy within `r` of `center` away from it (a velocity impulse, so it plays out through the normal move).
func knockback(center: Vector2, r: float, strength: float) -> void:
	var n := _hash.query_radius(center, r + _max_radius, pos, _near)
	var pushed: Dictionary = {}   # centipede chain id -> true: a body is dragged by its head once per shove
	for k in n:
		var j := _near[k]
		if hp[j] <= 0.0 or elite[j] == 2:
			continue
		var off := pos[j] - center
		var l := off.length()
		var imp := (off / l if l > 0.001 else Vector2.RIGHT) * strength * (0.5 if elite[j] == 1 else 1.0)
		if _t_behavior[type[j]] == EnemyDef.Behavior.CENTIPEDE and aux[j] > 0.0:
			# A body segment is positioned by its leader, so a shove on it goes to the head at a small share (once per chain).
			var ch: Chain = _chains.get(cyc[j])
			var hi: int = _cidx.get(ch.uids[0], -1) if ch != null else -1
			if hi >= 0 and not pushed.has(cyc[j]):
				pushed[cyc[j]] = true
				push(hi, imp * CHAIN_KNOCK)
			continue
		push(j, imp)

## Applies a status to one enemy index. Stun and root are shorter on elites and bosses.
## power: burn = damage per second, slow = fraction of speed removed (ignored for stun / root).
func apply_fx(i: int, fx: int, time: float, power: float, owner: int = -1) -> void:
	match fx:
		FX_BURN:
			if burn_t[i] <= 0.0 or power >= burn_dps[i]:
				burn_dps[i] = power
				burn_owner[i] = owner
			burn_t[i] = maxf(burn_t[i], time)
		FX_SLOW:
			var f := 1.0 - power
			slow_f[i] = minf(slow_f[i], f) if slow_t[i] > 0.0 else f
			slow_t[i] = maxf(slow_t[i], time)
		FX_STUN:
			stun_t[i] = maxf(stun_t[i], time * _fx_resist(i))
		FX_ROOT:
			root_t[i] = maxf(root_t[i], time * _fx_resist(i))

func _fx_resist(i: int) -> float:
	var e := elite[i]
	return 1.0 if e == 0 else (ELITE_FX_MULT if e == 1 else BOSS_FX_MULT)

## Damage + optional status on one enemy index (a bolt-style single hit, e.g. a chain jump).
func hit_enemy(i: int, dmg: float, owner: int, spell_id: String, fx := FX_NONE, fx_time := 0.0, fx_power := 0.0) -> void:
	damage_enemy(i, dmg, owner, spell_id)
	if fx != FX_NONE and hp[i] > 0.0:
		apply_fx(i, fx, fx_time, fx_power, owner)

## Damages every enemy overlapping the circle and applies a status to the survivors. `hit_log` (optional)
## collects the uids hit and skips uids already in it, so overlapping blasts of one cast don't double hit.
## dmg <= 0 applies only the status. Returns enemies affected.
func blast(center: Vector2, r: float, dmg: float, owner: int, spell_id: String, fx := FX_NONE,
		fx_time := 0.0, fx_power := 0.0, hit_log = null) -> int:
	var n := _hash.query_radius(center, r + _max_radius, pos, _near)
	var hits := 0
	var logging := hit_log != null
	for k in n:
		var j := _near[k]
		if hp[j] <= 0.0 or center.distance_to(pos[j]) > r + _t_radius[type[j]]:
			continue
		if logging:
			if hit_log.has(uid[j]):
				continue
			hit_log.append(uid[j])
		if dmg > 0.0:
			damage_enemy(j, dmg, owner, spell_id)
		if fx != FX_NONE and hp[j] > 0.0:
			apply_fx(j, fx, fx_time, fx_power, owner)
		hits += 1
	return hits

## The point (an enemy's position) with the most enemies within `cluster_r`, among enemies within
## `search_r` of `center`. Samples a bounded number of candidates. Points within `avoid_r` of any entry
## of `avoid` are skipped. Returns Vector2.INF when nothing qualifies.
func densest(center: Vector2, search_r: float, cluster_r: float, avoid: Array = [], avoid_r := 0.0) -> Vector2:
	var n := _hash.query_radius(center, search_r, pos, _near)
	if n == 0:
		return Vector2.INF
	var step := maxi(1, n / 24)
	var best := Vector2.INF
	var best_score := -INF
	for s in range(0, n, step):
		var j := _near[s]
		if hp[j] <= 0.0:
			continue
		var p := pos[j]
		var skip := false
		for a in avoid:
			if p.distance_to(a) < avoid_r:
				skip = true
				break
		if skip:
			continue
		var c := _hash.query_radius(p, cluster_r, pos, _near2)
		var score := float(c) - center.distance_to(p) * 0.05  # prefer closer on ties
		if score > best_score:
			best_score = score
			best = p
	return best

## Damages every enemy touching the segment from `from` along `dir` for `length`, `half_width` wide
## (a beam). Returns enemies hit.
func blast_line(from: Vector2, dir: Vector2, length: float, half_width: float, dmg: float, owner: int,
		spell_id: String) -> int:
	var mid := from + dir * (length * 0.5)
	var n := _hash.query_radius(mid, length * 0.5 + half_width + _max_radius, pos, _near)
	var hits := 0
	for k in n:
		var j := _near[k]
		if hp[j] <= 0.0:
			continue
		var rel := pos[j] - from
		var along := rel.dot(dir)
		var r := _t_radius[type[j]] + half_width
		if along < -r or along > length + r or absf(rel.cross(dir)) > r:
			continue
		damage_enemy(j, dmg, owner, spell_id)
		hits += 1
	return hits

## Damages every enemy inside a wedge (Tentacle Slap): within `reach` of `from` and within `half_angle` radians of `dir`
## (the foe's body radius widens both limits). `knock` shoves each hit foe along the line from `from` to it (halved on elites,
## bosses are not shoved). Returns enemies hit.
func blast_arc(from: Vector2, dir: Vector2, reach: float, half_angle: float, dmg: float, owner: int, spell_id: String,
		knock := 0.0) -> int:
	var n := _hash.query_radius(from, reach + _max_radius, pos, _near)
	var hits := 0
	var base_a := dir.angle()
	for k in n:
		var j := _near[k]
		if hp[j] <= 0.0:
			continue
		var off := pos[j] - from
		var dist := off.length()
		var rad := _t_radius[type[j]]
		if dist > reach + rad:
			continue
		if dist > rad:   # inside the body of a foe standing on the root counts as in the arc
			var slack := asin(minf(rad / dist, 1.0))
			if absf(angle_difference(base_a, off.angle())) > half_angle + slack:
				continue
		damage_enemy(j, dmg, owner, spell_id)
		if knock > 0.0 and hp[j] > 0.0 and elite[j] != 2:
			var dn := off / dist if dist > 0.001 else dir
			push(j, dn * knock * (0.5 if elite[j] == 1 else 1.0))
		hits += 1
	return hits

## The direction (a unit vector toward one of the enemies within `length`) whose beam of `half_width` would
## cross the most enemies; directions within `min_sep` radians of an `avoid` angle are skipped.
## Returns Vector2.ZERO when nothing qualifies.
func densest_dir(center: Vector2, length: float, half_width: float, avoid: Array = [], min_sep := 0.5) -> Vector2:
	var n := _hash.query_radius(center, length, pos, _near)
	if n == 0:
		return Vector2.ZERO
	var step := maxi(1, n / 20)
	var cand := PackedInt32Array()
	for s in range(0, n, step):
		cand.append(_near[s])
	var best := Vector2.ZERO
	var best_score := -1.0
	for j in cand:
		if hp[j] <= 0.0:
			continue
		var rel := pos[j] - center
		var dist := rel.length()
		if dist < 0.01:
			continue
		var d := rel / dist
		var skip := false
		for a in avoid:
			if absf(angle_difference(a, d.angle())) < min_sep:
				skip = true
				break
		if skip:
			continue
		var score := 0.0
		for q in cand: # count the sampled enemies near the line (sampled, so a bound on the cost)
			if hp[q] <= 0.0:
				continue
			var r2 := pos[q] - center
			var al := r2.dot(d)
			if al > 0.0 and al < length and absf(r2.cross(d)) < half_width + _t_radius[type[q]]:
				score += 1.0
		score -= dist * 0.01
		if score > best_score:
			best_score = score
			best = d
	return best

## Passes queued burns from dying enemies to the nearest enemies that aren't already burning.
func _apply_spreads() -> void:
	var q := _spread_q
	_spread_q = PackedFloat32Array()
	for k in range(0, q.size(), 5):
		var from := Vector2(q[k], q[k + 1])
		var near := nearest_k(from, SPREAD_RADIUS, SPREAD_TARGETS, true)
		for j in near:
			apply_fx(j, FX_BURN, q[k + 3], q[k + 2], int(q[k + 4]))
			burn_spread.emit(from, pos[j])

## Damages every enemy whose body overlaps the circle. Returns enemies hit.
## With cd_ticks > 0 an enemy can't be hit again until that many ticks pass
## (used by orbiting shards). Safe between ticks: kills are only flagged here
## and removed next tick.
func damage_in_radius(center: Vector2, r: float, dmg: float, cd_ticks: int = 0, now: int = 0,
		owner: int = -1, spell_id: String = "") -> int:
	var n := _hash.query_radius(center, r + _max_radius, pos, _near)
	var hits := 0
	for k in n:
		var j := _near[k]
		if hp[j] <= 0.0 or (cd_ticks > 0 and hit_until[j] > now):
			continue
		if center.distance_to(pos[j]) > r + _t_radius[type[j]]:
			continue
		damage_enemy(j, dmg, owner, spell_id)
		if cd_ticks > 0:
			hit_until[j] = now + cd_ticks
		hits += 1
	return hits

## Index of the nearest living enemy within `r` of `center`, or -1.
func nearest(center: Vector2, r: float, exclude: Array = []) -> int:
	var n := _hash.query_radius(center, r, pos, _near)
	var best := -1
	var bd := INF
	for k in n:
		var j := _near[k]
		if hp[j] <= 0.0 or (not exclude.is_empty() and exclude.has(j)):
			continue
		var d := center.distance_squared_to(pos[j])
		if d < bd:
			bd = d
			best = j
	return best

## Indices of up to `k` nearest living enemies within `r` of `center`, nearest first.
func nearest_k(center: Vector2, r: float, k: int, skip_burning := false) -> PackedInt32Array:
	var n := _hash.query_radius(center, r, pos, _near)
	var best := PackedInt32Array()
	var bd := PackedFloat32Array()
	for q in n:
		var j := _near[q]
		if hp[j] <= 0.0 or (skip_burning and burn_t[j] > 0.0):
			continue
		var d := center.distance_squared_to(pos[j])
		if best.size() == k and d >= bd[k - 1]:
			continue
		var at := best.size()
		while at > 0 and bd[at - 1] > d:
			at -= 1
		best.insert(at, j)
		bd.insert(at, d)
		if best.size() > k:
			best.resize(k)
			bd.resize(k)
	return best

## First living enemy overlapping the circle whose uid isn't `skip_a`/`skip_b`, or -1.
func find_overlap(center: Vector2, r: float, skip_a: int, skip_b: int) -> int:
	var n := _hash.query_radius(center, r + _max_radius, pos, _near)
	for k in n:
		var j := _near[k]
		if hp[j] <= 0.0 or uid[j] == skip_a or uid[j] == skip_b:
			continue
		if center.distance_to(pos[j]) <= r + _t_radius[type[j]]:
			return j
	return -1

## Defend-the-crystal: total contact damage per second dealt to the crystal by lured enemies touching it.
func lured_contact(center: Vector2, r: float) -> float:
	var n := _hash.query_radius(center, r + _max_radius, pos, _near)
	var total := 0.0
	for k in n:
		var j := _near[k]
		if hp[j] <= 0.0 or lure[j] == 0:
			continue
		if center.distance_to(pos[j]) <= r + _t_radius[type[j]]:
			total += _t_damage[type[j]]
	return total

## Marks every `every`-th living CHASE enemy within `r` of `center` as lured (they head for the crystal). Returns how many.
func lure_nearby(center: Vector2, r: float, every: int) -> int:
	var n := 0
	var c := 0
	for i in count:
		if _t_behavior[type[i]] != EnemyDef.Behavior.CHASE or elite[i] != 0 or hp[i] <= 0.0 or state[i] == ST_SWARM:
			continue
		if pos[i].distance_squared_to(center) > r * r:
			continue
		c += 1
		if c % every == 0:
			lure[i] = 1
			n += 1
	return n

## Removes every enemy (e.g. on victory).
func clear() -> void:
	count = 0
	_chains.clear()
	_cidx.clear()

## Removes the unkillable enemies (the Shades) without counting kills: endless mode starts with the King dead.
func despawn_unkillable() -> void:
	for i in count:
		if _t_unkill[type[i]] != 0:
			hp[i] = DESPAWN_HP

func _sweep_dead() -> void:
	var i := 0
	while i < count:
		if hp[i] > 0.0:
			i += 1
			continue
		if hp[i] > DESPAWN_HP * 0.5: # a real kill (despawned swarm members skip all of this)
			kills += 1
			var ks: PlayerStats = stats.get(last_hit_owner[i])
			if ks:
				ks.kills += 1
			dead_mods = mods[i]
			enemy_died.emit(pos[i], type[i], elite[i] != 0)
			dead_mods = 0
			_on_kill(i)
			if burn_t[i] > 0.0 and spread_owners.has(burn_owner[i]):
				_spread_q.append_array(PackedFloat32Array([pos[i].x, pos[i].y, burn_dps[i],
					maxf(burn_t[i], SPREAD_MIN_TIME), float(burn_owner[i])]))
		count -= 1
		var last := count
		pos[i] = pos[last]
		prev_pos[i] = prev_pos[last]
		vel[i] = vel[last]
		hp[i] = hp[last]
		type[i] = type[last]
		elite[i] = elite[last]
		flash[i] = flash[last]
		flank[i] = flank[last]
		state[i] = state[last]
		timer[i] = timer[last]
		dir[i] = dir[last]
		heading[i] = heading[last]
		uid[i] = uid[last]
		hit_until[i] = hit_until[last]
		last_hit_owner[i] = last_hit_owner[last]
		burn_t[i] = burn_t[last]; burn_dps[i] = burn_dps[last]; burn_owner[i] = burn_owner[last]
		slow_t[i] = slow_t[last]; slow_f[i] = slow_f[last]; stun_t[i] = stun_t[last]; root_t[i] = root_t[last]
		hp_max[i] = hp_max[last]; mods[i] = mods[last]; shield_hp[i] = shield_hp[last]; aura_t[i] = aura_t[last]
		phase[i] = phase[last]; aux[i] = aux[last]; cyc[i] = cyc[last]; mod_t[i] = mod_t[last]; lure[i] = lure[last]; knock_cd[i] = knock_cd[last]; elite_t[i] = elite_t[last]


# ---- Phase 4: hazard-making behaviours, elite modifiers, the Brute King --------------------------------------------

## Shared "hold a distance band, strafe inside it" movement of the ranged specials.
func _band_move(i: int, d: EnemyDef, to: Vector2, dist: float, spd: float) -> Vector2:
	if dist < d.band_min:
		return -to * spd
	if dist > d.band_max:
		return to * spd
	var side := 1.0 if (uid[i] & 1) == 0 else -1.0
	return to.rotated(side * PI * 0.5) * (spd * d.strafe_mult)

## Spitter: hold the band, then stand still and lob `glob_count` mortar globs at the player (one aimed, the rest
## scattered around), each a circle telegraph that bursts and leaves a short poison puddle.
func _spitter_desire(i: int, t: int, p: Vector2, best: Vector2, dist: float, spd: float, dt: float) -> Vector2:
	var d := defs[t]
	var to := (best - p) / maxf(dist, 0.001)
	if state[i] == ST_TELEGRAPH:
		timer[i] -= dt
		heading[i] = to.angle()
		if timer[i] <= 0.0:
			if cyc[i] > 0 and hazards != null:
				var first := cyc[i] == d.glob_count
				var tgt := best + _cur_tv * 0.4
				if not first and rng_haz != null:
					tgt = best + rng_haz.unit_circle() * rng_haz.randf_range(2.2, 4.2)
				tgt = tgt.clamp(Vector2(-_arena_half + 2.0, -_arena_half + 2.0), Vector2(_arena_half - 2.0, _arena_half - 2.0))
				hazards.spawn_mortar(p + to * 0.4, tgt, d.glob_radius, d.glob_delay, d.glob_damage, t,
					d.puddle_time, d.puddle_dps, d.glob_radius * 0.9)
				cyc[i] -= 1
				timer[i] = 0.32
			else:
				state[i] = ST_APPROACH
				timer[i] = d.attack_cooldown
		return Vector2.ZERO
	timer[i] -= dt
	if timer[i] <= 0.0 and dist <= d.fire_range:
		state[i] = ST_TELEGRAPH
		cyc[i] = d.glob_count
		timer[i] = 0.45
		return Vector2.ZERO
	return _band_move(i, d, to, dist, spd)

## Hexer: hold the band, then stand still and draw a red line that swings toward the player, locks, and fires.
func _hexer_desire(i: int, t: int, p: Vector2, best: Vector2, dist: float, spd: float, dt: float) -> Vector2:
	var d := defs[t]
	var to := (best - p) / maxf(dist, 0.001)
	if state[i] == ST_TELEGRAPH:
		timer[i] -= dt
		if timer[i] > 0.4:
			heading[i] = to.angle()   # faces the player while the line still tracks
		if timer[i] <= 0.0:
			state[i] = ST_APPROACH
			timer[i] = d.attack_cooldown
		return Vector2.ZERO
	timer[i] -= dt
	if timer[i] <= 0.0 and dist <= d.fire_range and hazards != null:
		var idx := hazards.spawn_line(p + to * 0.5, to, d.beam_length, d.beam_half_width, d.beam_delay, d.beam_damage,
			HazardManager.Style.DANGER, t, d.beam_track_rate, 0.45)
		if idx >= 0:
			state[i] = ST_TELEGRAPH
			timer[i] = hazards.delay[idx] + 0.45
			heading[i] = to.angle()
			return Vector2.ZERO
		timer[i] = 0.5
	return _band_move(i, d, to, dist, spd)

## Warden: marks every other enemy within the aura as shielded for a moment (re-marked every tick while inside).
func _warden_aura(i: int, t: int, p: Vector2) -> void:
	var n := _hash.query_radius(p, defs[t].aura_radius, pos, _near2)
	for k in n:
		var j := _near2[k]
		if j != i and type[j] != t:
			aura_t[j] = 0.25

## Burrower: walks up, dives (untargetable, fast, leaves a dirt trail), stops and marks a circle under the player,
## resurfaces in the middle of it when the circle bursts, then is exposed for a moment.
func _burrower_desire(i: int, t: int, p: Vector2, best: Vector2, dist: float, spd: float, dt: float) -> Vector2:
	var d := defs[t]
	var to := (best - p) / maxf(dist, 0.001)
	match state[i]:
		ST_BURROW:
			aux[i] -= dt
			heading[i] = to.angle()
			if (aux[i] <= 0.0 or dist <= BURROW_CLOSE) and hazards != null:
				var tgt := best + _cur_tv * 0.2
				var dly := maxf(d.erupt_delay, hazards.fair_delay(d.erupt_radius))
				hazards.spawn_circle(tgt, d.erupt_radius, dly, d.erupt_damage, HazardManager.Style.DANGER, t)
				dir[i] = tgt
				state[i] = ST_ERUPT
				timer[i] = dly
				return Vector2.ZERO
			return to * d.burrow_speed * speed_mult
		ST_ERUPT:
			timer[i] -= dt
			if timer[i] <= 0.0:
				_teleport = dir[i]
				state[i] = ST_RECOVER
				timer[i] = 1.0
			return Vector2.ZERO
		ST_RECOVER:
			timer[i] -= dt
			if timer[i] <= 0.0:
				state[i] = ST_APPROACH
				timer[i] = d.attack_cooldown
			return Vector2.ZERO
	timer[i] -= dt
	if timer[i] <= 0.0 and dist <= d.burrow_trigger and dist > BURROW_CLOSE + 1.0:
		state[i] = ST_BURROW
		aux[i] = d.burrow_time
	return to * spd

## Totem: static; pulses a ring of slow shots on a cooldown (the ring turns a little each pulse).
func _totem_tick(i: int, t: int, p: Vector2, dist: float, dt: float) -> void:
	var d := defs[t]
	timer[i] -= dt
	state[i] = ST_TELEGRAPH if timer[i] < 0.6 else ST_APPROACH
	if timer[i] <= 0.0:
		if dist > 24.0 or projectiles == null:
			timer[i] = 0.5
			return
		timer[i] = d.attack_cooldown
		var n := d.ring_count
		var off := cyc[i] * 0.31
		cyc[i] += 1
		for k in n:
			var v := Vector2.from_angle(off + TAU * k / n)
			projectiles.spawn(p + v * (d.radius + 0.2), v * d.ring_speed, d.proj_damage, d.proj_radius, d.proj_life, t)

# ---- Boss fight bookkeeping (difficulty pass 2026-12-18) -------------------------------------------------------------------

## A boss has just been spawned: open the fight record and size phase 0. With a plan from the wave director (`boss_plan`) phase 0 starts at
## the team's estimated damage rate times the target seconds per phase (it is re-measured once the team is hitting it, see _boss_adapt);
## a plain spawn keeps its hit points, split evenly over the phases.
func _boss_start(i: int) -> void:
	bf_uid = uid[i]
	bf_plan = boss_plan
	boss_plan = {}
	bf_phase_t = 0.0
	bf_held = false
	bf_cal = bf_plan.is_empty()
	bf_sum = 0.0
	bf_busy = 0
	_bf_sec = -1
	_bf_sec_dmg = 0.0
	if bf_plan.is_empty():
		hp[i] = maxf(hp[i] / BOSS_PHASES, 1.0)
	else:
		hp[i] = _boss_budget(float(bf_plan["prior_dps"]) * float(bf_plan["phase_secs"]) * float(bf_plan.get("extra", 1.0)))
	hp_max[i] = hp[i]

func _boss_budget(x: float) -> float:
	return clampf(x, boss_hp_floor * float(bf_plan.get("floor_mult", 1.0)), boss_hp_cap)

## HP multiplier the director's crowd controller puts on new ordinary chasers (melee types that press on the team); ranged types keep their
## time-based hit points, so a tougher crowd does not also mean tougher spitters and hexers.
var crowd_adapt := 1.0
func _is_pressing(d: EnemyDef) -> bool:
	return d.behavior == EnemyDef.Behavior.CHASE or d.behavior == EnemyDef.Behavior.CHARGER

## Sum of the starting hit points of every living ordinary chaser (no elites, no boss): what the director's crowd controller measures.
func ordinary_hp_total() -> float:
	var t := 0.0
	for i in count:
		if elite[i] == 0 and uid[i] != bf_uid and _is_pressing(defs[type[i]]):
			t += hp_max[i]
	return t

func boss_index() -> int:
	if bf_uid < 0:
		return -1
	for i in count:
		if uid[i] == bf_uid:
			return i
	return -1

## Start of every tick, before dead enemies are swept: a boss between phases takes nothing (whatever landed since the last tick is undone),
## and a phase whose hit points ran out holds at 1 hp instead of dying (only the last phase can be killed).
func _boss_gate() -> void:
	var i := boss_index()
	if i < 0:
		bf_uid = -1
		return
	if state[i] == ST_ROAR:
		hp[i] = hp_max[i]
	elif hp[i] <= 0.0 and phase[i] < BOSS_PHASES - 1:
		hp[i] = 1.0
		bf_held = true

## One hit on the boss, for the fight's damage meter: damage is counted per whole second, and only seconds with a hit count as "busy".
func _boss_note(x: float) -> void:
	var sec := int(clock)
	if sec != _bf_sec:
		_boss_close_sec()
		_bf_sec = sec
	_bf_sec_dmg += x

func _boss_close_sec() -> void:
	if _bf_sec_dmg > 0.0:
		bf_sum += _bf_sec_dmg
		bf_busy += 1
	_bf_sec_dmg = 0.0

## The team's measured damage rate on the boss this phase: damage per second in which the boss was being hit (0 until 3 such seconds).
func _boss_obs() -> float:
	var busy := bf_busy + (1 if _bf_sec_dmg > 0.0 else 0)
	return (bf_sum + _bf_sec_dmg) / float(busy) if busy >= 3 else 0.0

## Phase 0 only: the first estimate came from the team's damage on the crowd, which hits the boss only in part. Once the team has hit the
## boss in BOSS_CAL_BUSY different seconds (or a phase is half gone) its hit points are re-sized to what was measured; the hp share stays.
func _boss_adapt(i: int) -> void:
	if phase[i] != 0:
		return
	var busy := bf_busy + (1 if _bf_sec_dmg > 0.0 else 0)
	if busy < BOSS_CAL_BUSY and not (busy >= 3 and hp[i] < hp_max[i] * 0.5):
		return
	var obs := _boss_obs()
	if obs <= 0.0:
		return
	bf_cal = true
	var nb := _boss_budget(obs * boss_uptime * float(bf_plan["phase_secs"]) * float(bf_plan.get("extra", 1.0)))
	hp[i] *= nb / maxf(hp_max[i], 1.0)
	hp_max[i] = nb
	boss_dps_obs = obs

## The phase is spent and has lasted long enough: open the next one. Its hit points are what the team did in the phase just ended.
func _boss_next_phase(i: int, p: Vector2, d: EnemyDef) -> void:
	_boss_close_sec()
	var obs := _boss_obs()
	if obs > 0.0:
		boss_dps_obs = obs
	phase[i] += 1
	var nb := hp_max[i]
	if not bf_plan.is_empty() and obs > 0.0:
		nb = _boss_budget(obs * boss_uptime * float(bf_plan["phase_secs"]) * float(bf_plan.get("extra", 1.0)))
	hp[i] = nb
	hp_max[i] = nb
	bf_phase_t = 0.0
	bf_held = false
	bf_sum = 0.0
	bf_busy = 0
	_bf_sec = -1
	state[i] = ST_ROAR
	timer[i] = boss_roar_s
	cyc[i] = 0
	_boss_publish(i)
	boss_phase.emit(phase[i], p)
	if hazards != null:   # the beat is not free: a shockwave circle around him, telegraphed for most of it
		var r := d.toll_radius if d.boss_kind == 1 else d.slam_radius * 1.7
		hazards.spawn_circle(p, r, maxf(boss_roar_s - 0.8, hazards.fair_delay(r)), d.slam_damage * 0.8, HazardManager.Style.BOSS, type[i])

func _boss_publish(i: int) -> void:
	boss_info["name"] = defs[type[i]].display_name
	boss_info["frac"] = _boss_frac(i)
	boss_info["phase"] = phase[i]
	boss_info["uid"] = uid[i]
	boss_info["phases"] = BOSS_PHASES
	boss_info["shield"] = state[i] == ST_ROAR or bf_held

## The whole bar, 1 -> 0: a phase is a quarter of it, so the gates sit at 75 / 50 / 25 % whatever each phase's hit points are.
func _boss_frac(i: int) -> float:
	return clampf((float(BOSS_PHASES - 1 - phase[i]) + clampf(hp[i] / maxf(hp_max[i], 1.0), 0.0, 1.0)) / BOSS_PHASES, 0.0, 1.0)

## Dev / tests: the boss is in its last phase with this much of it left (a share 0..1), as if the earlier phases were done.
func boss_force_phase(i: int, ph: int, share := 1.0) -> void:
	phase[i] = clampi(ph, 0, BOSS_PHASES - 1)
	hp[i] = hp_max[i] * share
	bf_held = false
	bf_phase_t = 0.0
	if state[i] == ST_ROAR:
		state[i] = ST_APPROACH

## Dev / tests: kill the boss for real (skip to the last phase and spend it).
func boss_finish(i: int) -> void:
	phase[i] = BOSS_PHASES - 1
	if state[i] == ST_ROAR:
		state[i] = ST_APPROACH   # (a boss between phases takes nothing: the dev kill must not be undone by the gate)
	hp[i] = 0.0

# Boss attack kinds (kept in aux while winding up)
const BA_SLAM := 0.0
const BA_CHARGE := 1.0

## The Brute King, four phases (see BOSS_PHASES): P1 circle slams; P2 adds charges along a red line that leave rock walls; P3 adds a
## meteor rain; P4 is all of it, faster, with the biggest slam patterns. Wind-ups are hazards (telegraphs). A phase ends when its hit
## points are spent AND it has lasted its minimum time; the transition beat is invulnerable and telegraphed (a shockwave circle).
func _boss_desire(i: int, t: int, p: Vector2, best: Vector2, dist: float, spd: float, dt: float) -> Vector2:
	var d := defs[t]
	if bf_uid != uid[i]:
		_boss_start(i)   # a boss that did not come through spawn() (a copied lineup): adopt it
	if state[i] != ST_ROAR:
		bf_phase_t += dt
		if not bf_cal:
			_boss_adapt(i)
		if bf_held and bf_phase_t >= float(bf_plan.get("min_secs", 0.0)):
			_boss_next_phase(i, p, d)
	_boss_publish(i)
	var to := (best - p) / maxf(dist, 0.001)
	spd *= 1.0 + 0.2 * phase[i]
	if d.boss_kind == 1:
		return _sexton_desire(i, t, p, best, dist, to, spd, dt, d)
	match state[i]:
		ST_ROAR:
			timer[i] -= dt
			if timer[i] <= 0.0:
				state[i] = ST_APPROACH
				timer[i] = 1.2
			return Vector2.ZERO
		ST_TELEGRAPH:
			timer[i] -= dt
			if timer[i] > 0.0:
				return Vector2.ZERO
			if aux[i] == BA_CHARGE:
				state[i] = ST_DASH
				timer[i] = d.boss_charge_len / d.boss_charge_speed
			else:
				state[i] = ST_RECOVER
				timer[i] = 0.9 - 0.15 * phase[i]
			return Vector2.ZERO
		ST_DASH:
			timer[i] -= dt
			if timer[i] <= 0.0:
				state[i] = ST_RECOVER
				timer[i] = 1.1 - 0.2 * phase[i]
				_boss_walls(i, p, d)
				return Vector2.ZERO
			return dir[i] * d.boss_charge_speed
		ST_RAIN:
			timer[i] -= dt
			aux[i] -= dt
			if aux[i] <= 0.0:
				aux[i] += 0.26
				_boss_meteor(i, t, best, d)
			if timer[i] <= 0.0:
				state[i] = ST_RECOVER
				timer[i] = 1.0
			return Vector2.ZERO
		ST_RECOVER:
			timer[i] -= dt
			if timer[i] <= 0.0:
				state[i] = ST_APPROACH
				timer[i] = 3.0 - 0.45 * phase[i]
			return Vector2.ZERO
	timer[i] -= dt
	if timer[i] <= 0.0 and hazards != null and not _boss_hurry:
		_boss_attack(i, t, p, best, dist, to, d)
	if state[i] != ST_APPROACH:
		return Vector2.ZERO
	return to * spd if dist > 2.2 else Vector2.ZERO

func _boss_attack(i: int, t: int, p: Vector2, best: Vector2, dist: float, to: Vector2, d: EnemyDef) -> void:
	var ph: int = phase[i]
	var idx := cyc[i]
	cyc[i] += 1
	# 0 slam, 1 charge, 2 rain
	var kind := 0
	match ph:
		1:
			kind = 1 if idx % 2 == 0 else 0
		2:
			kind = [2, 0, 1][idx % 3]
		3:
			kind = [1, 2, 0, 1, 2, 0][idx % 6]
	if kind == 1 and dist < 4.5:
		kind = 0
	heading[i] = to.angle()
	match kind:
		0:
			var tgt := best + _cur_tv * 0.3
			var dly := maxf(d.slam_delay, hazards.fair_delay(d.slam_radius))
			hazards.spawn_circle(tgt, d.slam_radius, dly, d.slam_damage, HazardManager.Style.BOSS, t)
			for k in mini(ph, 2):   # P2: one extra circle, P3 and P4: two (a clear gap lies between them)
				var a := (rng_haz.randf() * TAU) if rng_haz != null else float(idx + k)
				hazards.spawn_circle(tgt + Vector2.from_angle(a) * (d.slam_radius * 2.0 + 1.5), d.slam_radius, dly + 0.4,
					d.slam_damage, HazardManager.Style.BOSS, t)
			aux[i] = BA_SLAM
			state[i] = ST_TELEGRAPH
			timer[i] = dly
		1:
			dir[i] = to
			var dly := maxf(d.boss_charge_delay, d.boss_charge_half_width / hazards.player_speed + 0.5)
			hazards.spawn_line(p, to, d.boss_charge_len, d.boss_charge_half_width, dly, 0.0, HazardManager.Style.BOSS, t, 0.0, 0.0, true)
			aux[i] = BA_CHARGE
			state[i] = ST_TELEGRAPH
			timer[i] = dly
		_:
			state[i] = ST_RAIN
			timer[i] = 4.2
			aux[i] = 0.0

## Three short rock walls across the path the King just charged along (blockers for `rock_life` seconds).
func _boss_walls(i: int, p: Vector2, d: EnemyDef) -> void:
	if hazards == null:
		return
	var fwd := dir[i]
	var side := fwd.orthogonal()
	for f in [0.2, 0.5, 0.8]:
		var c: Vector2 = p - fwd * (d.boss_charge_len * f)
		for k in [-1, 0, 1]:
			var q: Vector2 = c + side * (k * 1.7)
			if map == null or map.spawn_ok(q, 0.4):
				hazards.spawn_rock(q, 0.95, d.rock_life)

func _boss_meteor(i: int, t: int, best: Vector2, d: EnemyDef) -> void:
	if hazards == null or rng_haz == null:
		return
	var aimed := rng_haz.randf() < 0.35
	for attempt in 4:
		var tgt := best + rng_haz.unit_circle() * (rng_haz.randf_range(0.0, 1.2) if aimed else rng_haz.randf_range(2.5, 10.0))
		if map == null or map.spawn_ok(tgt, 0.5):
			hazards.spawn_circle(tgt, d.meteor_radius, d.meteor_delay, d.meteor_damage, HazardManager.Style.FIRE, t,
				HazardManager.F_SKY)
			return

# ---- Hollow Sexton (boss_kind 1): the graveyard's final boss. Same shell as the King (phases at 66% / 33%, ROAR on a
# phase change, every attack a hazard telegraph first) with its own five attacks. Cycle per phase:
#   P1: graves, spade, toll   P2: graves, raise, spade, toll   P3: dirge, graves, spade, raise, toll
const SA_GRAVES := 0.0   # open graves: red circles that leave purple mist zones
const SA_SPADE := 1.0    # spade fan: a tracking red line plus two fixed ones
const SA_TOLL := 2.0     # bell toll: a circle around him, then a ring of circles; the band between them is safe
const SA_RAISE := 3.0    # raise dead: no-damage purple grave marks; when they fill, ghouls climb out
const SA_DIRGE := 4.0    # dirge: a spiral of circles tolled outward from him (ST_RAIN)
const SEXTON_CYCLES := [[0, 1, 2], [0, 3, 1, 2], [4, 0, 1, 3, 2], [4, 1, 0, 3, 2, 4, 0]]
const SEXTON_MIST_LIFE := 3.5
const SEXTON_MIST_DPS := 7.0
const SEXTON_DIRGE_STEPS := 15
const SEXTON_DIRGE_GAP := 0.24
const SEXTON_RAISE_MARKS := 5
const SEXTON_RAISE_ADDS := 2          # ghouls per grave mark
var _sexton_marks: Array = []         # grave marks of the Raise Dead in progress (one Sexton at a time)
var _sexton_step := 0

func _sexton_desire(i: int, t: int, p: Vector2, best: Vector2, dist: float, to: Vector2, spd: float, dt: float, d: EnemyDef) -> Vector2:
	match state[i]:
		ST_ROAR:
			timer[i] -= dt
			if timer[i] <= 0.0:
				state[i] = ST_APPROACH
				timer[i] = 1.2
			return Vector2.ZERO
		ST_TELEGRAPH:
			timer[i] -= dt
			if timer[i] > 0.0:
				return Vector2.ZERO
			if aux[i] == SA_RAISE:
				_sexton_raise(d)
			state[i] = ST_RECOVER
			timer[i] = 0.9 - 0.15 * phase[i]
			return Vector2.ZERO
		ST_RAIN:   # the dirge
			timer[i] -= dt
			aux[i] -= dt
			if aux[i] <= 0.0 and _sexton_step < SEXTON_DIRGE_STEPS:
				aux[i] += SEXTON_DIRGE_GAP
				_sexton_toll_spiral(i, t, p, d)
			if timer[i] <= 0.0:
				state[i] = ST_RECOVER
				timer[i] = 1.0
			return Vector2.ZERO
		ST_RECOVER:
			timer[i] -= dt
			if timer[i] <= 0.0:
				state[i] = ST_APPROACH
				timer[i] = 3.2 - 0.5 * phase[i]
			return Vector2.ZERO
	timer[i] -= dt
	if timer[i] <= 0.0 and hazards != null and not _boss_hurry:
		_sexton_attack(i, t, p, best, dist, to, d)
	if state[i] != ST_APPROACH:
		return Vector2.ZERO
	return to * spd if dist > 3.0 else Vector2.ZERO

func _sexton_attack(i: int, t: int, p: Vector2, best: Vector2, dist: float, to: Vector2, d: EnemyDef) -> void:
	var cycle: Array = SEXTON_CYCLES[phase[i]]
	var kind: int = cycle[cyc[i] % cycle.size()]
	cyc[i] += 1
	heading[i] = to.angle()
	state[i] = ST_TELEGRAPH
	aux[i] = float(kind)
	match kind:
		0:   # open graves: one under the player's feet (led a little), the rest ringed around it
			var tgt := best + _cur_tv * 0.3
			var dly := maxf(d.slam_delay, hazards.fair_delay(d.grave_radius))
			var n := 3 + phase[i]
			var a0 := (rng_haz.randf() * TAU) if rng_haz != null else float(cyc[i])
			for k in n + 1:
				var at := tgt if k == 0 else tgt + Vector2.from_angle(a0 + TAU * (k - 1) / n) * (d.grave_radius * 2.0 + 2.0)
				if map != null and not map.spawn_ok(at, 0.4):
					continue
				var h := hazards.spawn_circle(at, d.grave_radius, dly + 0.12 * k, d.slam_damage * 0.85, HazardManager.Style.BOSS, t)
				if h >= 0:
					hazards.puddle_t[h] = SEXTON_MIST_LIFE
					hazards.puddle_r[h] = d.grave_radius * 1.1
					hazards.puddle_dps[h] = SEXTON_MIST_DPS
			timer[i] = dly + 0.12 * n
		1:   # spade fan: the middle line swings after the player until it locks, the flanking two stay where they are
			var dly := maxf(d.boss_charge_delay, d.spade_half_width / hazards.player_speed + 0.7)
			hazards.spawn_line(p, to, d.spade_length, d.spade_half_width, dly, d.slam_damage * 1.1, HazardManager.Style.BOSS, t, 0.9, 0.7)
			for s in [-1.0, 1.0]:
				hazards.spawn_line(p, to.rotated(s * 0.62), d.spade_length, d.spade_half_width, dly + 0.5, d.slam_damage * 1.1,
					HazardManager.Style.BOSS, t)
			timer[i] = dly + 0.5
		2:   # bell toll
			var dly := maxf(d.slam_delay, hazards.fair_delay(d.toll_radius)) + 0.1
			hazards.spawn_circle(p, d.toll_radius, dly, d.slam_damage, HazardManager.Style.BOSS, t)
			var ring_at := d.toll_radius + 4.8
			var n := 8
			var a0 := (rng_haz.randf() * TAU) if rng_haz != null else float(cyc[i])
			var rd := maxf(dly + 1.0, hazards.fair_delay(d.grave_radius))
			for k in n:
				var at := p + Vector2.from_angle(a0 + TAU * k / n) * ring_at
				if map == null or map.spawn_ok(at, 0.4):
					hazards.spawn_circle(at, d.grave_radius, rd, d.slam_damage * 0.85, HazardManager.Style.BOSS, t)
			timer[i] = rd
		3:   # raise dead: purple marks that deal nothing; ghouls climb out when they fill
			_sexton_marks.clear()
			var dly := maxf(2.0, hazards.fair_delay(1.2))
			var a0 := (rng_haz.randf() * TAU) if rng_haz != null else float(cyc[i])
			for k in SEXTON_RAISE_MARKS:
				var at := best + Vector2.from_angle(a0 + TAU * k / SEXTON_RAISE_MARKS) * 6.5
				if map == null or map.spawn_ok(at, 0.5):
					hazards.spawn_circle(at, 1.3, dly, 0.0, HazardManager.Style.POISON, t, HazardManager.F_MARKER)
					_sexton_marks.append(at)
			timer[i] = dly
		_:   # dirge
			_sexton_step = 0
			state[i] = ST_RAIN
			timer[i] = SEXTON_DIRGE_STEPS * SEXTON_DIRGE_GAP + 0.4
			aux[i] = 0.0

## One toll of the dirge: two circles on opposite arms of a spiral that winds outward from the Sexton.
func _sexton_toll_spiral(i: int, t: int, p: Vector2, d: EnemyDef) -> void:
	var r := 3.5 + _sexton_step * 0.85
	var a := heading[i] + _sexton_step * 0.62
	for arm in 2:
		var at := p + Vector2.from_angle(a + arm * PI) * r
		if map == null or map.spawn_ok(at, 0.4):
			hazards.spawn_circle(at, d.meteor_radius, d.meteor_delay + 0.2, d.meteor_damage, HazardManager.Style.BOSS, t)
	_sexton_step += 1

func _sexton_raise(d: EnemyDef) -> void:
	if d.add_def == null:
		return
	var tid := defs.find(d.add_def)
	if tid < 0:
		return
	for at in _sexton_marks:
		if count + _spawn_q.size() >= SUMMON_CAP:
			break
		for k in SEXTON_RAISE_ADDS:
			_spawn_q.append([tid, at + Vector2.from_angle(k * PI) * 0.6, 0, 1.0])
	_sexton_marks.clear()

## Elite modifiers that act every tick (Molten trail, Summoner adds).
func _mod_tick(i: int, md: int, p: Vector2, dt: float) -> void:
	if (md & MOD_MOLTEN) != 0 and hazards != null and vel[i].length_squared() > 0.05:
		mod_t[i] -= dt
		if mod_t[i] <= 0.0:
			mod_t[i] = MOLTEN_STEP
			if hazards.count < HazardManager.MAX - 60:
				hazards.spawn_zone(p, 1.0, MOLTEN_LIFE, MOLTEN_DPS, HazardManager.Style.FIRE, type[i])
	if (md & MOD_SUMMONER) != 0:
		aux[i] -= dt
		if aux[i] <= 0.0:
			aux[i] = SUMMON_EVERY
			if count + _spawn_q.size() < SUMMON_CAP:
				for k in SUMMON_COUNT:
					_spawn_q.append([0, p + Vector2.from_angle(uid[i] * 2.4 + k * PI) * 0.9, 0, 1.0])

func add_mod(i: int, m: int) -> void:
	mods[i] |= m
	if m == MOD_SHIELDED:
		shield_hp[i] = hp_max[i] * SHIELD_HP_FRAC

## Rolls `n` distinct modifiers for an elite from a seeded stream.
func roll_mods(i: int, rng: SimRng, n: int) -> void:
	var pool: Array = ALL_MODS.duplicate()
	for k in n:
		if pool.is_empty():
			break
		add_mod(i, pool.pop_at(rng.randi_range(0, pool.size() - 1)))

## "Volatile Shielded" etc. for the label above an elite.
func mod_text(i: int) -> String:
	var parts: Array = []
	if (mods[i] & MOD_CHAMPION) != 0:
		parts.append("Champion")
	for m in ALL_MODS:
		if (mods[i] & m) != 0:
			parts.append(MOD_NAMES[m])
	return " ".join(parts)

## Damages every enemy overlapping a circle with hazard damage (a bloater blast): no crits or tome multipliers, but the
## Warden shield and Shielded elites still apply. Credits kills to `owner`.
func hazard_blast(center: Vector2, r: float, dmg: float, owner: int) -> int:
	var n := _hash.query_radius(center, r + _max_radius, pos, _near)
	var hits := 0
	for k in n:
		var j := _near[k]
		if hp[j] <= 0.0 or center.distance_to(pos[j]) > r + _t_radius[type[j]]:
			continue
		var st := state[j]
		if st == ST_BURROW or st == ST_ERUPT or _t_unkill[type[j]] != 0:
			continue
		var amount := dmg
		if aura_t[j] > 0.0:
			amount *= 1.0 - _aura_reduction
		if shield_hp[j] > 0.0:
			amount *= 1.0 - SHIELD_REDUCTION
			shield_hp[j] -= amount
			if shield_hp[j] <= 0.0:
				shield_popped.emit(pos[j])
		var dealt := minf(amount, hp[j])
		hp[j] -= amount
		flash[j] = FLASH_TIME
		if owner >= 0:
			last_hit_owner[j] = owner
			var ps: PlayerStats = stats.get(owner)
			if ps:
				ps.add_damage("bloat", dealt)
		hits += 1
	return hits

## What a kill leaves behind: a bloater / volatile pulse that detonates, a splitter's offspring.
func _on_kill(i: int) -> void:
	var t := type[i]
	var d := defs[t]
	var p := pos[i]
	if hazards != null:
		if d.on_death == EnemyDef.OnDeath.EXPLODE:
			hazards.spawn_circle(p, d.death_radius, d.death_delay, d.death_damage, HazardManager.Style.DANGER, t,
				HazardManager.F_ORB, d.death_enemy_damage, last_hit_owner[i], 0.8)
		if (mods[i] & MOD_VOLATILE) != 0:
			hazards.spawn_circle(p, VOLATILE_RADIUS, VOLATILE_DELAY, VOLATILE_DAMAGE, HazardManager.Style.DANGER, t,
				HazardManager.F_ORB, 0.0, -1, 0.8)
	if d.on_death == EnemyDef.OnDeath.SPLIT and _split_ids[t] >= 0:
		var base := d.max_hp * (d.elite_hp_mult if elite[i] != 0 else 1.0)
		var growth := hp_max[i] / maxf(base, 0.001)
		for k in d.split_count:
			var a := uid[i] * 2.399963 + k * TAU / d.split_count
			_spawn_q.append([_split_ids[t], p + Vector2.from_angle(a) * 0.5, 0, growth, a])   # the 5th entry: it pops outward along a
		burst.emit(p, BURST_SPLIT, d.scale * (1.3 if elite[i] != 0 else 1.0))
	if d.behavior == EnemyDef.Behavior.CENTIPEDE:
		_chain_remove(i)
	if not boss_info.is_empty() and boss_info.get("uid", -1) == uid[i]:
		boss_info = {}
	if bf_uid == uid[i]:
		bf_uid = -1
	if elite[i] == 1 and _elite_first.has(uid[i]):
		elite_log.append({"type": d.display_name, "champion": (mods[i] & MOD_CHAMPION) != 0, "ttk": clock - _elite_first[uid[i]], "hp": hp_max[i], "t": clock})
		_elite_first.erase(uid[i])
	if d.behavior == EnemyDef.Behavior.BOSS:
		for e in boss_log:
			if e["uid"] == uid[i] and e["t1"] < 0.0:
				e["t1"] = clock
				e["killed"] = true

func _flush_spawns() -> void:
	var q := _spawn_q
	_spawn_q = []
	for e in q:
		var j := spawn(e[0], e[1], e[2], e[3])
		heading[j] = NO_HEADING
		if e.size() > 4:   # a split offspring: flung outward, drawn hopping for POP_TIME
			heading[j] = e[4]
			state[j] = ST_POP
			timer[j] = POP_TIME
			vel[j] = Vector2.from_angle(e[4]) * POP_SPEED
			flash[j] = FLASH_TIME * 1.5


# ---- Centipede: a head and a chain of segments, every one a normal enemy with its own hp ---------------------------------
# Rules (docs/ENEMY_DESIGN.md): killing any segment removes it and the survivors SNAP TOGETHER into one shorter centipede (a
# middle kill never makes two); killing the head promotes the next segment; it speeds up as it shrinks; every segment drops
# its own gems and the last one a bonus. Status effects: the head moves for the body, so it is held when it (or half the
# segments) are stunned / rooted, and slowed by the chain's average. Knockback is passed to the head at CHAIN_KNOCK.

func _rebuild_cidx() -> void:
	_cidx.clear()
	for i in count:
		if _t_behavior[type[i]] == EnemyDef.Behavior.CENTIPEDE:
			_cidx[uid[i]] = i

## Retypes and renumbers every chain that lost a member (head / body / tail models, the follower rank in `aux`).
func _fix_chains() -> void:
	for cid in _chains.keys():
		var ch: Chain = _chains[cid]
		if not ch.dirty:
			continue
		ch.dirty = false
		if ch.uids.is_empty():
			_chains.erase(cid)
			continue
		var n := ch.uids.size()
		for k in n:
			var j: int = _cidx.get(ch.uids[k], -1)
			if j < 0:
				continue
			aux[j] = float(k)
			type[j] = ch.ids[0 if k == 0 else (2 if k == n - 1 else 1)]

## A segment is being swept: drop it from its chain; the last one pays out the bonus gems.
func _chain_remove(i: int) -> void:
	var ch: Chain = _chains.get(cyc[i])
	if ch == null:
		return
	var at := ch.uids.find(uid[i])
	if at >= 0:
		ch.uids.remove_at(at)
	ch.dirty = true
	if last_hit_owner[i] >= 0:
		ch.owner = last_hit_owner[i]
	if ch.uids.is_empty():
		var d := defs[ch.ids[0]]
		chain_cleared.emit(pos[i], ch.owner, d.finish_gems)
		burst.emit(pos[i], BURST_CHAIN_END, 1.0)

## (frozen, slow multiplier) of the chain the head `hi` leads.
func _chain_fx(hi: int) -> Vector2:
	var ch: Chain = _chains.get(cyc[hi])
	if ch == null:
		return Vector2(0.0, 1.0)
	var n := ch.uids.size()
	var held := 0
	var slow := 0.0
	for u in ch.uids:
		var j: int = _cidx.get(u, -1)
		if j < 0:
			slow += 1.0
			continue
		if stun_t[j] > 0.0 or root_t[j] > 0.0:
			held += 1
		slow += slow_f[j] if slow_t[j] > 0.0 else 1.0
	return Vector2(1.0 if held * 2 >= n else 0.0, slow / maxf(n, 1.0))

## The head: swings its heading either side of "straight at the nearest wizard" (the weave), faster the shorter it gets, and
## keeps going when it reaches them (it coils round them rather than stopping).
func _centipede_desire(i: int, t: int, p: Vector2, best: Vector2, dist: float, spd: float, dt: float) -> Vector2:
	var d := defs[t]
	var to := (best - p) / maxf(dist, 0.001)
	var ch: Chain = _chains.get(cyc[i])
	if ch == null:
		return to * spd
	ch.age += dt
	spd *= 1.0 + d.shrink_speed * (1.0 - float(ch.uids.size()) / float(maxi(ch.n0, 1)))
	var amp := d.weave_amp * clampf(dist / 7.0, 0.3, 1.0)
	return to.rotated(sin(TAU * d.weave_hz * ch.age + ch.phase) * amp) * spd

## After everyone has moved: every follower is pulled to within `spacing` of the one ahead (a rope). A gap (a dead segment, or a
## shove on the head) closes at `snap` u/s, so the body visibly snaps together instead of teleporting.
func _follow_chains(dt: float) -> void:
	if freeze_t > 0.0:
		return
	var lo := Vector2(-_arena_half, -_arena_half)
	var hi := Vector2(_arena_half, _arena_half)
	for cid in _chains:
		var ch: Chain = _chains[cid]
		var h: int = _cidx.get(ch.uids[0], -1) if not ch.uids.is_empty() else -1
		if h < 0:
			continue
		var lead := pos[h]
		for k in range(1, ch.uids.size()):
			var j: int = _cidx.get(ch.uids[k], -1)
			if j < 0 or hp[j] <= 0.0:
				continue   # flagged dead this tick: still draws where it fell; the next sweep closes the chain
			var off := lead - pos[j]
			var l := off.length()
			if l > ch.spacing:
				var step := minf(l - ch.spacing, ch.snap * dt)
				pos[j] = (pos[j] + off * (step / l)).clamp(lo, hi)
				heading[j] = off.angle()
			elif l > 0.001:
				heading[j] = off.angle()
			vel[j] = (pos[j] - prev_pos[j]) / dt
			lead = pos[j]

## Number of live segments in the chain of the centipede at index i (1 for anything else).
func chain_length(i: int) -> int:
	var ch: Chain = _chains.get(cyc[i])
	return 1 if ch == null or _t_behavior[type[i]] != EnemyDef.Behavior.CENTIPEDE else ch.uids.size()

## Head index of every live centipede (dev / tests).
func centipede_heads() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in count:
		if _t_behavior[type[i]] == EnemyDef.Behavior.CENTIPEDE and aux[i] == 0.0 and hp[i] > 0.0:
			out.append(i)
	return out

# ---- Treasure goblin -------------------------------------------------------------------------------------------------------
# Runs from the wizards (away from all of them, nearer ones counting more, so two wizards on opposite sides pin it), steers by
# probing the map for free ground, weaves, and sprints when one gets close. A clock (`timer`) runs from its spawn; at zero it
# steps into a portal and is gone. It deals no damage. Coins shed per hit: `coin_shed`; the kill and the escape are handled by
# MapEventManager / Sim.

## The goblin's escape clock runs whatever happens to it (held, chilled, hit). Returns true while it stands in its portal.
func _goblin_clock(i: int, dt: float) -> bool:
	timer[i] -= dt
	if state[i] == ST_PORTAL:
		vel[i] = Vector2.ZERO
		if timer[i] <= 0.0:
			goblin_escaped.emit(pos[i], uid[i])
			hp[i] = DESPAWN_HP
		return true
	if timer[i] <= 0.0:
		state[i] = ST_PORTAL
		timer[i] = PORTAL_TIME
		vel[i] = Vector2.ZERO
		burst.emit(pos[i], BURST_PORTAL, 1.0)
		return true
	return false

const GOBLIN_PROBES := [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2, PI]

func _goblin_desire(i: int, t: int, p: Vector2, spd: float, dt: float) -> Vector2:
	var d := defs[t]
	spd /= maxf(speed_mult, 1.0)   # the late-run enemy speed ramp never lets it outrun a wizard
	# away from the wizards, nearer ones weighing more
	var away := Vector2.ZERO
	var nearest_d := INF
	for k in _targets.size():
		var off := p - _targets[k]
		var l2 := maxf(off.length_squared(), 0.25)
		nearest_d = minf(nearest_d, sqrt(l2))
		away += off / l2
	if away.length_squared() < 0.0001:
		away = Vector2.from_angle(uid[i] * 2.399963)
	# The rim: never run into it, slide along it (a pull toward the middle made a tug of war with "away" and it circled in place).
	var aw := away.normalized()
	for ax in 2:
		var c: float = p[ax]
		if absf(c) > 36.0 and signf(aw[ax]) == signf(c):
			aw[ax] *= 1.0 - smoothstep(36.0, 42.0, absf(c))
	if aw.length_squared() < 0.0004:
		aw = -p.normalized()   # a corner: back out toward the middle
	var base := aw.angle()
	var cornered: bool = cyc[i] > 15
	if cornered:   # pinned against something: slide along it (the side flips every 1.5 s so it cannot oscillate in a corner)
		base += (PI * 0.5 if (uid[i] + int(aux[i] / 1.5)) % 2 == 0 else -PI * 0.5)
	# panic sprint when someone gets close (dir.x = sprint seconds left, dir.y = cooldown)
	dir[i].y -= dt
	if dir[i].x > 0.0:
		dir[i].x -= dt
		spd *= d.sprint_mult
	elif nearest_d < 3.4 and dir[i].y <= 0.0:
		dir[i].x = 0.9
		dir[i].y = 5.0
	aux[i] += dt
	base += sin(aux[i] * 2.3 + uid[i]) * 0.45   # the weave
	var cur := heading[i] if heading[i] < NO_HEADING * 0.5 and not cornered else base
	var best_a := base
	var best_s := -INF
	for off in GOBLIN_PROBES:
		var a: float = base + off
		var score := cos(off) * 1.0 - absf(angle_difference(a, cur)) * 0.22
		if map != null:
			var dv := Vector2.from_angle(a)
			var clear := 0.0
			for stepd in [1.2, 2.4, 3.8]:
				if map.spawn_ok(p + dv * stepd, GOBLIN_RADIUS + 0.1):
					clear = stepd
				else:
					break
			score += clear * (1.2 if cornered else 0.45) - (1.2 if clear < 1.2 else 0.0)
		if score > best_s:
			best_s = score
			best_a = a
	return Vector2.from_angle(best_a) * spd
