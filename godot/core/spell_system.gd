class_name SpellSystem
extends RefCounted
## Auto-casts every player's spells. Damage always goes through EnemyManager.
## Emits one-frame presentation events (positions in sim space, plain values only) so renderers
## and, later, network clients can play the effects without reading sim state.
##
## Statuses (burn / chill / shock / root) are per-spell on-hit effects applied through EnemyManager.apply_fx;
## there is no element system. Lobbed fireballs, burning pools and thorn spikes are tiny sim objects here.

signal bolt_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int)
signal orbit_hit(pos: Vector2, spell_id: String, level: int)
signal nova_cast(pos: Vector2, radius: float, spell_id: String, level: int)
signal fireball_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int)
signal fireball_land(pos: Vector2, radius: float, pool_time: float, spell_id: String, level: int)
signal chain_arc(from: Vector2, to: Vector2, spell_id: String, level: int)
signal thorn_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int)
signal thorn_spike(pos: Vector2, radius: float, spell_id: String, level: int)
signal echo_cast(pos: Vector2)
## A spirit beam fired: origin, direction, length, half width, how long it lasts (the renderer follows `beams`).
signal beam_cast(pos: Vector2, dir: Vector2, length: float, width: float, duration: float, spell_id: String, level: int)
signal glaive_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int)
signal glaive_hit(pos: Vector2, spell_id: String, level: int)
## A Detonate augment went off (pos, radius, spell id). Projectile blasts come from ProjectileManager.blasted.
signal aug_blast(pos: Vector2, radius: float, spell_id: String)

## Generic one-frame event for fused / evolved spell effects (strikes, zones, pops): name picks the VFX, `size` is a radius,
## `time` how long a zone lasts. Plain values only, like every other presentation event.
signal fx_event(name: String, pos: Vector2, dir: Vector2, size: float, time: float, spell_id: String, level: int)

const ECHO_EVERY := 5        # Orbit's passive: every 5th cast repeats once
const SECOND_ORBIT_EVERY := 4   # Dusk's passive: every 4th Moon Glaive cast returns a second time (half damage)
const SECOND_ORBIT_POWER := 0.5
const QUICKSTEP_HITS := 3       # Volt's passive: one cast hitting this many distinct enemies ...
const QUICKSTEP_BONUS := 0.15   # ... gives this much move speed ...
const QUICKSTEP_TIME := 2.0     # ... for this long (a new trigger refreshes the time, it does not stack)
const ECHO_DELAY := 0.2      # seconds between a cast and its echo
const POOL_REFRESH := 0.3    # a burning pool re-lights what stands in it this often
const THORN_START := 1.2     # first spike this far in front of the wizard
const LOB_MIN_TIME := 0.4
const LOB_MAX_TIME := 1.3
const NOVA_PULSE_GAP := 0.35  # seconds between a nova's extra pulses (Projectiles tome / max level)
const BEAM_FAN := 0.4         # radians between beams when there is no second crowd to aim at
const GLAIVE_RETURN_MULT := 1.15
const GLAIVE_MAX_LIFE := 6.0
const GLAIVE_CATCH := 0.8     # a returning glaive is caught this close to the wizard
const WISP_RADIUS := 2.5      # base distance of the wisps from the wizard
const WISP_SPIN := 1.3        # rad/s the wisp ring drifts around
const SKY_FLIGHT := 0.45      # a meteor / star falls this long (plus a stagger per piece)
const FUSED_BOLT_SPEED := 17.0
const CRESCENT_SPEED := 13.0
const CRESCENT_REACH := 8.5
const SUN_WHEEL_RATE := 0.45     # the Sun Wheel breathes once per 2 pi / (rate x orbit speed) seconds
const SHATTER_BURST := 0.5       # a Shatter Shot burst deals this share of the bolt's damage
const CONDUIT_SOURCES := 8      # at most this many rooted foes conduct per cast
const BUSH_TICK := 0.4           # a Seed Shot bush roots and hurts this often
const SLAP_DELAY := 0.22         # seconds from a tentacle rising to its slap landing (the VFX animates to this)
const SLAP_STAGGER := 0.07       # extra delay per tentacle, so a cluster slaps one after another
const SLAP_MAX_ARC := 1.35       # radians: widest half-angle of a slap
const TRAIL_MAX := 90            # live trail patches per spell (a safety cap; duration normally ends them first)
const MARK_STAGGER := 0.12       # Delayed Blasts: each further mark pops this much later
const BOMB_MIN_FLIGHT := 0.9
const BOMB_MAX_FLIGHT := 1.7
const TRAP_CAP := 10             # traps lying around per wizard (the oldest goes first)
const TRAP_REARM_GAP := 1.3      # no new trap within this of one of your own (so standing still does not stack them)
const TRAP_CHAIN_GAP := 0.14     # Rune Minefield: seconds between neighbouring bursts
const TIME_BOMB_CAP := 14
const KitScript := preload("res://core/spell_kit.gd")   # composed fusions: hooks + reusable payloads (docs/FUSION_MATRIX.md)

## A fireball in flight (read by SpellRenderer: it lerps from -> to over `flight`, arcing up).
class Lob extends RefCounted:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var u := 0.0          # flight progress 0..1
	var prev_u := 0.0
	var flight := 1.0
	var owner := 0
	var def: SpellDef
	var level := 1
	var radius := 1.0     # blast radius (area tome applied)
	var pool_time := 1.0
	var burn_time := 1.0
	var burn_dps := 1.0
	var pl: PlayerState
	var dmg := 1.0        # blast damage (spell damage at cast time, unless an ability scales it)
	var sky := false      # falls from above (meteors, stars) instead of arcing
	var style := "fire"   # "fire" (burning pool), "star" (plain blast) or "kit" (a composed fusion's small fireball: kit_fx status, pool if pool_time > 0)
	var kit_fx := 0

class Pool extends RefCounted:
	var pos := Vector2.ZERO
	var radius := 1.0
	var left := 2.0
	var tick := 0.0
	var burn_time := 1.0   # seconds the applied status lasts
	var dps := 1.0         # burn: damage per second / slow: fraction removed (the status power)
	var owner := 0
	var src := "fireball"
	var dmg := 0.0         # direct damage per tick (mist, frost fields)
	var fx := EnemyManager.FX_BURN
	var interval := POOL_REFRESH
	var strike := 0        # lightning strikes per tick (Storm Comet)
	var strike_dmg := 0.0
	var level := 1

class Shock extends RefCounted:   # a delayed blast (Cataclysm aftershocks)
	var pos := Vector2.ZERO
	var delay := 0.0
	var radius := 1.0
	var dmg := 0.0
	var owner := 0
	var def: SpellDef
	var level := 1
	var burn_time := 1.0
	var burn_dps := 1.0

class Spike extends RefCounted:
	var pos := Vector2.ZERO
	var delay := 0.0
	var owner := 0
	var def: SpellDef
	var level := 1
	var hit_log: Array = []   # shared by every spike of one cast: an enemy is hit once per line
	var radius := 1.0
	var root_time := 0.5
	var burn_dps := 0.0     # > 0: the spike leaves a burning patch (Wildfire Vines)
	var pool_time := 0.0
	var dmg := -1.0         # >= 0: fixed damage (kit spikes) instead of the def's damage_at(level)

## A live spirit beam. The origin follows the wizard; the direction is fixed at the cast.
class Beam extends RefCounted:
	var pl: PlayerState
	var def: SpellDef
	var level := 1
	var dir := Vector2.RIGHT
	var length := 10.0
	var width := 0.5
	var time := 0.4        # total
	var left := 0.4
	var tick := 0.0
	var dmg := 1.0         # damage per pulse
	var sweep := 0.0       # rad/s the heading turns (Radiant Lance)
	var blast_r := 0.0     # Detonate augment: a small blast at the tip when it ends
	var blast_dmg := 0.0

## A thrown moon glaive (out, then home). Read by SpellRenderer.
class Glaive extends RefCounted:
	var pl: PlayerState
	var def: SpellDef
	var level := 1
	var pos := Vector2.ZERO
	var prev_pos := Vector2.ZERO
	var dir := Vector2.RIGHT
	var reach := 7.0       # outward distance before it turns
	var traveled := 0.0
	var speed := 12.0
	var radius := 0.75
	var returning := false
	var second_orbit := false   # Dusk's Second Orbit: once caught it flies out and back again at half damage
	var dir0 := Vector2.RIGHT   # the outward heading it was thrown on
	var life := 0.0
	var spin := 0.0
	var hit_log: Array = []
	var dmg := 1.0
	var pop_radius := 0.0  # > 0: detonates here when it turns (Eclipse Glaive)
	var pop_dmg := 0.0
	var blast_r := 0.0     # Detonate augment: a small blast where it turns
	var blast_dmg := 0.0
	var seen := {}         # uids this throw has hit (both legs; Wardrobe achievement "hit 30 with one throw")
	var logged := 0        # hit_log entries already copied into `seen`
	var extra := 0         # enemies hit by the turn-around blasts
	var hops := 0          # kit mod "hops": re-aims at a new foe this many more times before it turns

## A rune trap: arms after `arm` seconds, then bursts when a foe steps within `trig`.
class Trap extends RefCounted:
	var pos := Vector2.ZERO
	var left := 20.0
	var arm := 0.6
	var radius := 1.5       # burst radius
	var trig := 0.9         # trigger radius
	var dmg := 1.0
	var root := 0.8
	var burn_time := 0.0    # Cinder Mines: the burst also burns
	var burn_dps := 0.0
	var pool_time := 0.0
	var go := -1.0          # >= 0: bursts when this runs out (set off by a neighbouring Rune Minefield trap)
	var owner := 0
	var def: SpellDef
	var level := 1
	var chain := 0.0        # Rune Minefield: a burst sets off every trap within this distance

## A bomb stuck to a foe (follows it while it lives).
class TimeBomb extends RefCounted:
	var uid := -1
	var pos := Vector2.ZERO
	var left := 2.0
	var radius := 2.0
	var dmg := 1.0
	var owner := 0
	var def: SpellDef
	var level := 1

## Something that happens `t` seconds from now (Tentacle Slap hits, Delayed Blast pops, Mega Bomb landings).
class Later extends RefCounted:
	var t := 0.0
	var fn: Callable

class NovaPulse extends RefCounted:
	var sp: SpellInstance
	var pl: PlayerState
	var delay := 0.0

var bolt_speed_mult := 1.0   # dev: --legacy restores the old bolt speed
var lobs: Array[Lob] = []
var pools: Array[Pool] = []
var spikes: Array[Spike] = []
var beams: Array[Beam] = []
var glaives: Array[Glaive] = []
var shocks: Array[Shock] = []
var _pulses: Array[NovaPulse] = []

## Rune traps lying on the ground (Traps and its fused / evolved forms) and time bombs stuck to foes. Host sim only:
## clients draw both from fx_event ("trap_set" / "trap_burst" / "trap_gone", "timebomb_stick" / "timebomb_pop").
var traps: Array[Trap] = []
var time_bombs: Array[TimeBomb] = []
var _later_q: Array[Later] = []
## Composed fusions (SpellKit): payload runner + its own host-only objects (bent rays, ground strips).
var kit

var _enemies: EnemyManager
var _projectiles: ProjectileManager
var _players: Dictionary = {}   # last players passed to tick (projectile events look their owner up here)

func _init(enemies: EnemyManager, projectiles: ProjectileManager) -> void:
	_enemies = enemies
	_projectiles = projectiles
	_projectiles.shattered.connect(_on_shattered)
	_projectiles.seeded.connect(_on_seeded)
	_projectiles.bounced.connect(_on_bounced)
	kit = KitScript.new(self, enemies, projectiles)

## Spells per cast / shards / jumps / spikes for this player: the spell's own growth plus the Projectiles tome.
## One place, so every kind reads the tome the same way.
static func count_for(sp: SpellInstance, pl: PlayerState) -> int:
	return sp.def.count_at(sp.level) + pl.bonus_projectiles + (1 if sp.augments.has("extra") else 0)

## Effect size of a spell for this player: its level radius times the Area tome.
static func radius_for(sp: SpellInstance, pl: PlayerState) -> float:
	return sp.def.radius_at(sp.level) * pl.area_mult * (Augments.BIGGER_AREA if sp.augments.has("bigger") else 1.0)

## Speed factor of an augmented spell (Bigger trades a little speed for area).
static func aug_speed(sp: SpellInstance) -> float:
	return Augments.BIGGER_SPEED if sp.augments.has("bigger") else 1.0

## Cooldown factor of an augmented spell (Rapid).
static func aug_cooldown(sp: SpellInstance) -> float:
	return Augments.RAPID_COOLDOWN if sp.augments.has("rapid") else 1.0

## Distance-type reach (orbit distance, beam length, glaive reach): the Area tome counts half.
static func reach_for(base: float, pl: PlayerState) -> float:
	return base * (1.0 + (pl.area_mult - 1.0) * 0.5)

## Where wisp `k` of `n` floats: a loose, bobbing ring that drifts around `center`.
static func wisp_pos(center: Vector2, angle: float, k: int, n: int) -> Vector2:
	var a := angle + k * TAU / maxi(n, 1)
	var r := WISP_RADIUS + 0.55 * sin(angle * 2.3 + k * 2.1)
	return center + Vector2.from_angle(a) * r

## Orbit shards: the spell's own ring, plus (Grand Orrery) an outer counter-rotating ring. Sim and renderer share these.
static func shard_total(sp: SpellInstance, pl: PlayerState) -> int:
	return count_for(sp, pl) + (sp.def.fx_count if sp.def.ability == "orrery" else 0)

static func _outer(sp: SpellInstance, pl: PlayerState, k: int) -> bool:
	return sp.def.ability == "orrery" and k >= count_for(sp, pl)

## Resting distance of shard k from the wizard (the ring the trails are drawn on).
static func shard_base(sp: SpellInstance, pl: PlayerState, k: int) -> float:
	var d := reach_for(sp.def.range, pl)
	return d * sp.def.fx_radius if _outer(sp, pl, k) else d

## Where shard k is now. Sun Wheel shards spiral out to fx_radius x the ring and boomerang back, a little out of step.
static func shard_dist(sp: SpellInstance, pl: PlayerState, k: int) -> float:
	var d := shard_base(sp, pl, k)
	if sp.def.ability == "sun_wheel":
		d *= 1.0 + (sp.def.fx_radius - 1.0) * (0.5 - 0.5 * cos(sp.angle * SUN_WHEEL_RATE + k * 0.45))
	return d

static func shard_angle(sp: SpellInstance, pl: PlayerState, k: int, a: float) -> float:
	var n := count_for(sp, pl)
	if _outer(sp, pl, k):
		return -a * 0.75 + (k - n) * TAU / maxi(sp.def.fx_count, 1)
	return a + k * TAU / n

static func shard_pos(sp: SpellInstance, pl: PlayerState, center: Vector2, k: int, a: float) -> Vector2:
	return center + Vector2.from_angle(shard_angle(sp, pl, k, a)) * shard_dist(sp, pl, k)

var _clock := 0.0   # sim seconds since this SpellSystem was made (kit shard cooldowns)

func tick(dt: float, now: int, players: Dictionary) -> void:
	_players = players
	_clock += dt
	for id in players:
		var pl: PlayerState = players[id]
		if not pl.alive:
			continue
		for sp in pl.spells:
			if sp.def.kind == SpellDef.Kind.ORBIT:
				_orbit(sp, pl, dt, now)
			elif sp.def.kind == SpellDef.Kind.GARLIC:
				_garlic(sp, pl, dt)
			elif sp.def.kind == SpellDef.Kind.TRAIL:
				_trail(sp, pl, dt)
			else:
				if sp.def.kind == SpellDef.Kind.WISP:
					sp.prev_angle = sp.angle
					sp.angle += WISP_SPIN * dt
				_cast(sp, pl, dt)
		if not pl.echoes.is_empty():
			_tick_echoes(pl, dt)
		if not pl.aug_echoes.is_empty():
			_tick_aug_echoes(pl, dt)
	if not lobs.is_empty():
		_tick_lobs(dt)
	if not pools.is_empty():
		_tick_pools(dt)
	if not spikes.is_empty():
		_tick_spikes(dt)
	if not beams.is_empty():
		_tick_beams(dt)
	if not glaives.is_empty():
		_tick_glaives(dt)
	if not _pulses.is_empty():
		_tick_pulses(dt)
	if not shocks.is_empty():
		_tick_shocks(dt)
	if not traps.is_empty():
		_tick_traps(dt)
	if not time_bombs.is_empty():
		_tick_time_bombs(dt)
	if not _later_q.is_empty():
		_tick_later(dt)
	kit.tick(dt)

## Counts down a spell's cooldown and fires it when ready. A spell that needs a target and has none
## keeps its cooldown at 0 (it fires the moment something is in range).
func _cast(sp: SpellInstance, pl: PlayerState, dt: float) -> void:
	sp.cd_left = maxf(0.0, sp.cd_left - dt)
	if sp.cd_left > 0.0:
		return
	var glaives_before := glaives.size()
	if not _fire(sp, pl):
		return
	if pl.second_orbit_every > 0:
		_second_orbit(sp, pl, glaives_before)
	if not sp.def.kit.is_empty() and sp.def.kit.has("cast"):
		kit.run("cast", sp.def, sp.level, pl.id, pl.pos, {"dir": Vector2(-sin(pl.facing), -cos(pl.facing))})
	sp.cd_left = sp.def.cooldown_at(sp.level) * pl.cooldown_mult * aug_cooldown(sp)
	if sp.augments.has("echo"):
		pl.aug_echoes.append([sp, Augments.ECHO_DELAY])
	pl.cast_count += 1
	if pl.echo_every > 0 and pl.cast_count % pl.echo_every == 0:
		pl.echoes.append([sp, ECHO_DELAY])

## Dusk's Second Orbit. The counted spell is the first glaive spell (Moon Glaive or its evolutions); a Dusk with no
## glaive counts her first spell instead and repeats it at half power (the Echo augment's recast).
func _second_orbit(sp: SpellInstance, pl: PlayerState, glaives_before: int) -> void:
	var main: SpellInstance = null
	for s in pl.spells:
		if s.def.kind == SpellDef.Kind.GLAIVE:
			main = s
			break
	if main == null:
		main = pl.spells[0]
	if sp != main:
		return
	pl.second_orbit_count += 1
	if pl.second_orbit_count % pl.second_orbit_every != 0:
		return
	if sp.def.kind == SpellDef.Kind.GLAIVE:
		for i in range(glaives_before, glaives.size()):
			glaives[i].second_orbit = true
	else:
		pl.aug_echoes.append([sp, Augments.ECHO_DELAY])

func _tick_echoes(pl: PlayerState, dt: float) -> void:
	var k := pl.echoes.size() - 1
	while k >= 0:
		var e: Array = pl.echoes[k]
		e[1] -= dt
		if e[1] <= 0.0:
			pl.echoes.remove_at(k)
			echo_cast.emit(pl.pos)
			pl.stats.echoes += 1
			_fire(e[0], pl) # free repeat: no cooldown change, doesn't count toward the next echo
		k -= 1

## Echo augment: the spell fires again at half power. The recast uses a throwaway copy of the spell whose def has
## half the damage (so projectiles, spikes, beams and burns it makes all carry the reduced numbers) and no Echo itself.
func _tick_aug_echoes(pl: PlayerState, dt: float) -> void:
	var k := pl.aug_echoes.size() - 1
	while k >= 0:
		var e: Array = pl.aug_echoes[k]
		e[1] -= dt
		if e[1] <= 0.0:
			pl.aug_echoes.remove_at(k)
			if pl.spells.has(e[0]):
				echo_cast.emit(pl.pos)
				_fire(_echo_clone(e[0]), pl)
		k -= 1

var _echo_defs: Dictionary = {}   # SpellDef -> its half-power copy

func _echo_clone(sp: SpellInstance) -> SpellInstance:
	var d: SpellDef = _echo_defs.get(sp.def)
	if d == null:
		d = sp.def.duplicate() as SpellDef
		d.damage *= Augments.ECHO_POWER
		if sp.def.kind == SpellDef.Kind.FIREBALL or sp.def.ability in ["ember_lob", "vine_burn"]:
			d.status_power *= Augments.ECHO_POWER   # burn dps follows status_power for these
		_echo_defs[sp.def] = d
	var c := SpellInstance.new(d)
	c.level = sp.level
	c.angle = sp.angle
	c.aux = sp.aux
	c.aux2 = sp.aux2
	for a in sp.augments:
		if a != "echo":
			c.augments.append(a)
	return c

## Performs one cast. Returns false when there was nothing to aim at.
func _fire(sp: SpellInstance, pl: PlayerState) -> bool:
	match sp.def.kind:
		SpellDef.Kind.BOLT: return _fire_bolt(sp, pl)
		SpellDef.Kind.NOVA: return _fire_nova(sp, pl)
		SpellDef.Kind.FIREBALL: return _fire_fireball(sp, pl)
		SpellDef.Kind.CHAIN: return _fire_chain(sp, pl)
		SpellDef.Kind.THORN: return _fire_thorn(sp, pl)
		SpellDef.Kind.BEAM: return _fire_beam(sp, pl)
		SpellDef.Kind.GLAIVE: return _fire_glaive(sp, pl)
		SpellDef.Kind.WISP: return _fire_wisp(sp, pl)
		SpellDef.Kind.TENTACLE: return _fire_tentacle(sp, pl)
		SpellDef.Kind.BLASTS: return _fire_blasts(sp, pl)
		SpellDef.Kind.MEGABOMB: return _fire_megabomb(sp, pl)
		SpellDef.Kind.TRAPS: return _fire_traps(sp, pl)
		SpellDef.Kind.RICOCHET: return _fire_ricochet(sp, pl)
		SpellDef.Kind.TIMEBOMB: return _fire_time_bomb(sp, pl)
	return false

func _fire_bolt(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var n := count_for(sp, pl)
	# Each bolt aims at its own target (nearest first); with fewer targets than bolts the extras
	# share targets with a small fan so they still hit something.
	var targets := _enemies.nearest_k(pl.pos, d.range, n)
	if targets.is_empty():
		return false
	var first := (_enemies.pos[targets[0]] - pl.pos).normalized()
	for k in n:
		var dir := (_enemies.pos[targets[k % targets.size()]] - pl.pos).normalized()
		if k >= targets.size():
			dir = dir.rotated(0.12 * float(k - targets.size() + 1) * (1.0 if k % 2 == 0 else -1.0))
		_shoot(sp, pl, pl.pos, dir * d.speed * bolt_speed_mult * pl.proj_speed_mult * aug_speed(sp), d.damage_at(sp.level),
			radius_for(sp, pl), d.pierce_at(sp.level), d.duration * pl.duration_mult)
	bolt_cast.emit(pl.pos, first, d.id, sp.level)
	if d.ability == "starfall":
		_starfall(sp, pl)
	return true

## Fires one ordinary projectile with the spell's augments applied (Piercing, Splitting, Detonate, Homing).
func _shoot(sp: SpellInstance, pl: PlayerState, at: Vector2, vel: Vector2, dmg: float, r: float, pierce: int, life: float) -> void:
	var bits := 0
	var br := 0.0
	if not sp.augments.is_empty():
		if sp.augments.has("pierce"):
			pierce += Augments.PIERCE_BONUS
		if sp.augments.has("split"):
			bits |= ProjectileManager.F_SPLIT
		if sp.augments.has("homing"):
			bits |= ProjectileManager.F_HOMING
		if sp.augments.has("blast"):
			bits |= ProjectileManager.F_BLAST
			br = _blast_radius(sp, pl)
	if sp.def.kind == SpellDef.Kind.RICOCHET:
		bits |= ProjectileManager.F_BOUNCE
	if sp.def.ability == "shatter":
		bits |= ProjectileManager.F_SHATTER
	elif sp.def.ability == "seed_shot":
		bits |= ProjectileManager.F_SEED
	if not sp.def.kit.is_empty():
		bits |= KitScript.shot_bits(sp.def)
		var fz := float(KitScript.mod(sp.def, "fuse", 0.0))
		if fz > 0.0:
			life = fz * pl.duration_mult
	_projectiles.spawn(at, vel, dmg, r, pierce, life, pl.id, sp.def.id, sp.level, bits, br)
	if not sp.def.kit.is_empty() and float(KitScript.mod(sp.def, "fuse", 0.0)) > 0.0:
		_projectiles.fuse[_projectiles.count - 1] = life

func _blast_radius(sp: SpellInstance, pl: PlayerState) -> float:
	return Augments.BLAST_RADIUS * pl.area_mult * (Augments.BIGGER_AREA if sp.augments.has("bigger") else 1.0)

## Detonate on a non-projectile (chain end, glaive turn, beam tip).
func _aug_blast(sp: SpellInstance, pl: PlayerState, at: Vector2, dmg: float) -> void:
	var r := _blast_radius(sp, pl)
	_enemies.blast(at, r, dmg * Augments.BLAST_DAMAGE, pl.id, sp.def.id)
	aug_blast.emit(at, r, sp.def.id)

## Starfall Volley: stars fall on the foes nearest the wizard (each a blast of fx_radius).
func _starfall(sp: SpellInstance, pl: PlayerState) -> void:
	var d := sp.def
	var targets := _enemies.nearest_k(pl.pos, d.range * 1.4, d.fx_count + pl.bonus_projectiles)
	for k in targets.size():
		var lob := _new_lob(d, sp.level, pl, _enemies.pos[targets[k]], d.fx_radius * pl.area_mult)
		lob.style = "star"
		lob.sky = true
		lob.dmg = d.damage_at(sp.level) * d.fx_power
		lob.from = lob.to + Vector2(5.0, 5.0)
		lob.flight = SKY_FLIGHT * 0.8 + 0.07 * k
		lobs.append(lob)

func _orbit(sp: SpellInstance, pl: PlayerState, dt: float, now: int) -> void:
	var d := sp.def
	sp.prev_angle = sp.angle
	sp.angle += d.speed * dt * aug_speed(sp)
	var n := shard_total(sp, pl)
	# Duration tome: shards linger on a foe's flesh, so the same enemy is hit again sooner.
	var cd_ticks := ceili(d.hit_cooldown * aug_cooldown(sp) / dt / pl.duration_mult)   # Rapid: shards re-hit sooner
	var rad := radius_for(sp, pl)
	var chill := d.ability == "ice_halo"
	var burn := d.ability == "sun_wheel"
	var bramble := d.ability == "bramble_shell"
	for k in n:
		var c := shard_pos(sp, pl, pl.pos, k, sp.angle)
		if _enemies.damage_in_radius(c, rad, d.damage_at(sp.level), cd_ticks, now, pl.id, d.id) > 0:
			orbit_hit.emit(c, d.id, sp.level)
			if bramble:
				_enemies.knockback(c, rad * 1.3, d.status_power)
			if not d.kit.is_empty() and d.kit.has("hit"):
				_kit_shard_hit(sp, pl, k, c, rad)
		if burn:
			_enemies.blast(c, rad * 1.2, 0.0, pl.id, d.id, EnemyManager.FX_BURN, d.status_time * pl.duration_mult,
				d.burn_dps_at(sp.level) * pl.damage_mult)
		if chill:
			_enemies.blast(c, rad * 1.3, 0.0, pl.id, d.id, EnemyManager.FX_SLOW, d.status_time * pl.chill_mult * pl.duration_mult, d.status_power)
	if d.fx_interval > 0.0:
		_orbit_ability(sp, pl, dt, n)

## A ring shard of a composed fusion struck something: its "hit" payload, at most once per `shard_cd` seconds per shard.
func _kit_shard_hit(sp: SpellInstance, pl: PlayerState, k: int, c: Vector2, rad: float) -> void:
	var cd := float(KitScript.mod(sp.def, "shard_cd", 0.0))
	if cd > 0.0:
		while sp.items.size() <= k:
			sp.items.append(-1.0e9)
		var now_s := _clock
		if now_s - float(sp.items[k]) < cd * pl.cooldown_mult:
			return
		sp.items[k] = now_s
	var t := _enemies.nearest(c, rad + 0.8)
	kit.run("hit", sp.def, sp.level, pl.id, c, {"target": t, "dir": (c - pl.pos).normalized()})

## Timed extras of orbit spells: Satellite Battery bolts, Blizzard Halo pulse, Tesla Ring arcs, Crescent Halo throws.
func _orbit_ability(sp: SpellInstance, pl: PlayerState, dt: float, n: int) -> void:
	var d := sp.def
	sp.aux -= dt
	if sp.aux > 0.0:
		return
	var dmg := d.damage_at(sp.level) * d.fx_power
	match d.ability:
		"shard_fire":
			var fired := false
			for k in n:
				var c := shard_pos(sp, pl, pl.pos, k, sp.angle)
				var t := _enemies.nearest(c, d.fx_radius)
				if t < 0:
					continue
				var dir := (_enemies.pos[t] - c).normalized()
				_shoot(sp, pl, c, dir * FUSED_BOLT_SPEED * pl.proj_speed_mult * aug_speed(sp), dmg, 0.4 * pl.area_mult, 1,
					0.8 * pl.duration_mult)
				fired = true
			if not fired:
				sp.aux = 0.15
				return
		"ice_halo":
			var r := d.fx_radius * pl.area_mult
			_enemies.blast(pl.pos, r, dmg, pl.id, d.id, EnemyManager.FX_SLOW, d.status_time * pl.chill_mult * pl.duration_mult, d.status_power)
			nova_cast.emit(pl.pos, r, d.id, sp.level)
		"tesla_arcs":
			for k in n:
				var a := shard_pos(sp, pl, pl.pos, k, sp.angle)
				var b := shard_pos(sp, pl, pl.pos, (k + 1) % n, sp.angle)
				var seg := b - a
				var len := seg.length()
				if len < 0.1:
					continue
				_enemies.blast_line(a, seg / len, len, d.fx_radius * pl.area_mult, dmg, pl.id, d.id)
				chain_arc.emit(a, b, d.id, sp.level)
		"sun_wheel":
			for k in n:   # every shard leaves a burning patch where the wheel has carried it
				var c := shard_pos(sp, pl, pl.pos, k, sp.angle)
				_add_zone(pl, d, sp.level, c, d.radius * 2.0 * pl.area_mult, d.pool_time * pl.duration_mult,
					dmg, EnemyManager.FX_BURN, d.status_time * pl.duration_mult, d.burn_dps_at(sp.level) * pl.damage_mult, "fire")
		"bramble_shell":
			var r := d.fx_radius * pl.area_mult
			_enemies.blast(pl.pos, r, dmg, pl.id, d.id, EnemyManager.FX_ROOT, d.pool_time * pl.duration_mult)
			_enemies.knockback(pl.pos, r, d.status_power * 0.6)
			fx_event.emit("thorn_ring", pl.pos, Vector2.ZERO, r, 0.5, d.id, sp.level)
		"crescent_throw":
			var targets := _enemies.nearest_k(pl.pos, 11.0, d.fx_count + pl.bonus_projectiles)
			if targets.is_empty():
				sp.aux = 0.2
				return
			for t in targets:
				var dir := (_enemies.pos[t] - pl.pos).normalized()
				var cg := _spawn_glaive(pl, d, sp.level, dir, reach_for(CRESCENT_REACH, pl), CRESCENT_SPEED * pl.proj_speed_mult * aug_speed(sp),
					d.fx_radius * pl.area_mult, dmg)
				_glaive_augments(cg, sp, pl, dmg)
			glaive_cast.emit(pl.pos, (_enemies.pos[targets[0]] - pl.pos).normalized(), d.id, sp.level)
		"kit":
			kit.run("tick", d, sp.level, pl.id, pl.pos, {"dir": Vector2.from_angle(sp.angle)})
	sp.aux = d.fx_interval * pl.cooldown_mult * aug_cooldown(sp)

func _fire_nova(sp: SpellInstance, pl: PlayerState) -> bool:
	_nova_pulse(sp, pl)
	# Extra pulses (max level, Projectiles tome) follow shortly after.
	for k in count_for(sp, pl) - 1:
		var p := NovaPulse.new()
		p.sp = sp
		p.pl = pl
		p.delay = NOVA_PULSE_GAP * (k + 1)
		_pulses.append(p)
	return true

func _nova_pulse(sp: SpellInstance, pl: PlayerState) -> void:
	var d := sp.def
	var r := radius_for(sp, pl)
	var dmg := d.damage_at(sp.level)
	# Chill: slows by status_power for status_time seconds (Rime's passive lengthens it). Thunderclap stuns instead.
	if d.ability == "clap_arcs":
		_enemies.blast(pl.pos, r, dmg, pl.id, d.id, EnemyManager.FX_STUN, d.status_time * pl.duration_mult, 0.0)
	else:
		_enemies.blast(pl.pos, r, dmg, pl.id, d.id, EnemyManager.FX_SLOW,
			d.status_time * pl.chill_mult * pl.duration_mult, d.status_power)
	nova_cast.emit(pl.pos, r, d.id, sp.level)
	if d.ability != "":
		_nova_ability(sp, pl, r)

func _nova_ability(sp: SpellInstance, pl: PlayerState, r: float) -> void:
	var d := sp.def
	var lvl := sp.level
	var dps := d.damage_at(lvl) * d.fx_power
	var slow_t := d.status_time * pl.chill_mult * pl.duration_mult
	sp.aux2 += 1
	match d.ability:
		"steam_mist":
			_add_zone(pl, d, lvl, pl.pos, r * d.fx_radius, d.pool_time * pl.duration_mult, dps, EnemyManager.FX_SLOW, slow_t, d.status_power, "mist")
		"permafrost":
			_enemies.blast(pl.pos, r, 0.0, pl.id, d.id, EnemyManager.FX_STUN, d.fx_interval * pl.duration_mult)
			_add_zone(pl, d, lvl, pl.pos, r * d.fx_radius, d.pool_time * pl.duration_mult, dps, EnemyManager.FX_SLOW, slow_t, d.status_power, "frost")
		"frost_garden":
			for k in d.fx_count:
				var at := pl.pos + Vector2.from_angle(k * TAU / d.fx_count + sp.aux2 * 0.4) * r * 0.75
				_add_zone(pl, d, lvl, at, d.fx_radius * pl.area_mult, d.pool_time * pl.duration_mult, dps * 0.6,
					EnemyManager.FX_SLOW, slow_t, d.status_power, "ice")
		"clap_arcs":
			for k in d.fx_count:
				var dir := Vector2.from_angle(k * TAU / d.fx_count + sp.aux2 * 0.5)
				var reach := r * 0.85 + d.fx_radius * pl.area_mult
				_enemies.blast_line(pl.pos, dir, reach, 0.8, dps, pl.id, d.id)
				chain_arc.emit(pl.pos + dir * r * 0.6, pl.pos + dir * reach, d.id, lvl)
		"prism_rays":
			for k in d.fx_count:
				var dir := Vector2.from_angle(k * TAU / d.fx_count + sp.aux2 * 0.35)
				_add_beam(pl, d, lvl, dir, reach_for(d.fx_radius, pl), radius_for(sp, pl) * 0.25 + 0.3,
					d.damage_at(lvl) * d.fx_power, d.duration * pl.duration_mult, 0.0)

func _tick_pulses(dt: float) -> void:
	var k := _pulses.size() - 1
	while k >= 0:
		var p := _pulses[k]
		p.delay -= dt
		if p.delay <= 0.0:
			_pulses.remove_at(k)
			if p.pl.alive:
				_nova_pulse(p.sp, p.pl)
		k -= 1

# ---------------------------------------------------------------- Fireball

func _new_lob(d: SpellDef, level: int, pl: PlayerState, to: Vector2, r: float, from := Vector2.INF) -> Lob:
	var lob := Lob.new()
	lob.from = pl.pos if from == Vector2.INF else from
	lob.to = to
	lob.flight = clampf(lob.from.distance_to(to) / (d.speed * pl.proj_speed_mult), LOB_MIN_TIME, LOB_MAX_TIME)
	lob.owner = pl.id
	lob.def = d
	lob.level = level
	lob.radius = r
	lob.pool_time = d.pool_time * pl.duration_mult
	lob.burn_time = d.status_time * pl.duration_mult
	lob.burn_dps = d.burn_dps_at(level) * pl.damage_mult # burn ticks bypass damage_enemy, so apply the tome here
	lob.dmg = d.damage_at(level)
	lob.pl = pl
	return lob

func _fire_fireball(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var r := radius_for(sp, pl)
	if d.ability == "meteor_line":
		return _fire_meteors(sp, pl, r)
	var chosen: Array = []
	for k in count_for(sp, pl):
		var t := _enemies.densest(pl.pos, d.range, r, chosen, r * 1.4)
		if t == Vector2.INF:
			break
		chosen.append(t)
	if chosen.is_empty():
		return false
	for t in chosen:
		lobs.append(_new_lob(d, sp.level, pl, t, r))
	fireball_cast.emit(pl.pos, (chosen[0] - pl.pos).normalized(), d.id, sp.level)
	return true

## Meteor Lance: a line of meteors falls across the thickest crowd, each leaving a burning pool.
func _fire_meteors(sp: SpellInstance, pl: PlayerState, r: float) -> bool:
	var d := sp.def
	var c := _enemies.densest(pl.pos, d.range, r)
	if c == Vector2.INF:
		return false
	var dir := (c - pl.pos).normalized()
	var n := d.fx_count + pl.bonus_projectiles
	for k in n:
		var to := c + dir * ((k - (n - 1) * 0.5) * d.fx_radius)
		var lob := _new_lob(d, sp.level, pl, to, r)
		lob.sky = true
		lob.from = to + Vector2(6.0, 6.0)
		lob.flight = SKY_FLIGHT + 0.09 * k
		lobs.append(lob)
	fireball_cast.emit(pl.pos, dir, d.id, sp.level)
	return true

func _tick_lobs(dt: float) -> void:
	var k := lobs.size() - 1
	while k >= 0:
		var l := lobs[k]
		l.prev_u = l.u
		l.u += dt / l.flight
		if l.u >= 1.0:
			lobs.remove_at(k)
			_explode(l)
		k -= 1

func _explode(l: Lob) -> void:
	var d := l.def
	if l.style == "kit":   # a composed fusion's small fireball (SpellKit "lob"): blast + its status, a pool when it has one
		_enemies.blast(l.to, l.radius, l.dmg, l.owner, d.id, l.kit_fx, l.burn_time, l.burn_dps)
		if l.pool_time > 0.0:
			var kp := Pool.new()
			kp.pos = l.to
			kp.radius = l.radius
			kp.left = l.pool_time
			kp.burn_time = l.burn_time * 0.5
			kp.dps = l.burn_dps
			kp.fx = l.kit_fx if l.kit_fx != EnemyManager.FX_NONE else EnemyManager.FX_BURN
			kp.owner = l.owner
			kp.src = d.id
			kp.level = l.level
			pools.append(kp)
			fireball_land.emit(l.to, l.radius, l.pool_time, d.id, l.level)
		else:
			fx_event.emit("kit_ember", l.to, Vector2.ZERO, l.radius, 0.3, d.id, l.level)
		return
	if l.style == "star":
		_enemies.blast(l.to, l.radius, l.dmg, l.owner, d.id)
		fx_event.emit("star", l.to, Vector2.ZERO, l.radius, 0.3, d.id, l.level)
		return
	_enemies.blast(l.to, l.radius, l.dmg, l.owner, d.id, EnemyManager.FX_BURN, l.burn_time, l.burn_dps)
	fireball_land.emit(l.to, l.radius, l.pool_time, d.id, l.level)
	if not d.kit.is_empty() and d.kit.has("end"):
		kit.run("end", d, l.level, l.owner, l.to, {"dmg": l.dmg, "dir": (l.to - l.from).normalized()})
	var p := Pool.new()
	p.pos = l.to
	p.radius = l.radius
	p.left = l.pool_time
	p.burn_time = l.burn_time * 0.5
	p.dps = l.burn_dps
	p.owner = l.owner
	p.src = d.id
	p.level = l.level
	pools.append(p)
	match d.ability:
		"comet_storm":
			p.strike = d.fx_count
			p.strike_dmg = d.damage_at(l.level) * d.fx_power
			p.interval = d.fx_interval
		"cataclysm":
			for k in d.fx_count:
				var s := Shock.new()
				s.pos = l.to + Vector2.from_angle(k * TAU / d.fx_count + l.to.x) * l.radius * 0.95
				s.delay = 0.3 + 0.1 * k
				s.radius = l.radius * d.fx_radius
				s.dmg = d.damage_at(l.level) * d.fx_power
				s.owner = l.owner
				s.def = d
				s.level = l.level
				s.burn_time = l.burn_time
				s.burn_dps = l.burn_dps
				shocks.append(s)

func _tick_shocks(dt: float) -> void:
	var k := shocks.size() - 1
	while k >= 0:
		var s := shocks[k]
		s.delay -= dt
		if s.delay <= 0.0:
			shocks.remove_at(k)
			_enemies.blast(s.pos, s.radius, s.dmg, s.owner, s.def.id, EnemyManager.FX_BURN, s.burn_time, s.burn_dps)
			fx_event.emit("shock", s.pos, Vector2.ZERO, s.radius, 0.4, s.def.id, s.level)
		k -= 1

## A lingering zone (mist, frost field, ice spikes, burning vines): every `interval` it damages and applies a status.
func _add_zone(pl: PlayerState, d: SpellDef, level: int, at: Vector2, radius: float, time: float, dps: float,
		fx: int, fx_time: float, fx_power: float, style: String) -> Pool:
	var p := Pool.new()
	p.pos = at
	p.radius = radius
	p.left = time
	p.owner = pl.id
	p.src = d.id
	p.level = level
	p.dmg = dps * POOL_REFRESH
	p.fx = fx
	p.burn_time = fx_time
	p.dps = fx_power
	pools.append(p)
	fx_event.emit("zone_" + style, at, Vector2.ZERO, radius, time, d.id, level)
	return p

## Shatter Shot: a bolt that hit bursts into a small frost nova (damage + chill) around the foe.
func _on_shattered(at: Vector2, dmg: float, owner: int, spell_id: String, level: int) -> void:
	var pl: PlayerState = _players.get(owner)
	var sp := pl.find_spell(spell_id) if pl else null
	if sp == null:
		return
	var d := sp.def
	var r := d.fx_radius * pl.area_mult
	_enemies.blast(at, r, dmg * SHATTER_BURST, owner, spell_id, EnemyManager.FX_SLOW, d.status_time * pl.chill_mult * pl.duration_mult, d.status_power)
	fx_event.emit("shatter", at, Vector2.ZERO, r, 0.3, spell_id, level)

## Seed Shot: a bolt that ended plants a thorn bush: for a few seconds it roots and cuts whatever stands in it.
func _on_seeded(at: Vector2, owner: int, spell_id: String, level: int) -> void:
	var pl: PlayerState = _players.get(owner)
	var sp := pl.find_spell(spell_id) if pl else null
	if sp == null:
		return
	var d := sp.def
	var p := _add_zone(pl, d, level, at, d.fx_radius * pl.area_mult, d.pool_time * pl.duration_mult,
		d.damage_at(level) * d.fx_power, EnemyManager.FX_ROOT, d.status_time * pl.duration_mult, 0.0, "bush")
	p.interval = BUSH_TICK
	p.dmg = d.damage_at(level) * d.fx_power * BUSH_TICK

## A burning pool keeps re-lighting everything standing in it (no direct damage: the burn does the work).
## Zones also deal `dmg` per tick; Storm Comet pools call down lightning.
func _tick_pools(dt: float) -> void:
	var k := pools.size() - 1
	while k >= 0:
		var p := pools[k]
		p.left -= dt
		p.tick -= dt
		if p.tick <= 0.0:
			p.tick = p.interval
			_enemies.blast(p.pos, p.radius, p.dmg, p.owner, p.src, p.fx, p.burn_time, p.dps)
			if p.strike > 0:
				_pool_strikes(p)
		if p.left <= 0.0:
			pools.remove_at(k)
		k -= 1

func _pool_strikes(p: Pool) -> void:
	var picked: Array = []
	for n in p.strike:
		var t := _enemies.nearest(p.pos, p.radius + 0.5, picked)
		if t < 0:
			return
		picked.append(t)
		var at := _enemies.pos[t]
		_enemies.hit_enemy(t, p.strike_dmg, p.owner, p.src, EnemyManager.FX_STUN, 0.25)
		fx_event.emit("strike", at, Vector2.ZERO, 1.0, 0.3, p.src, p.level)

# ---------------------------------------------------------------- Chain Spark

var _chain_hits := 0   # enemies struck by the chain cast in progress (Wardrobe achievement)

func _fire_chain(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var starts := d.fx_count if d.ability == "arc_volley" else 1
	var firsts := _enemies.nearest_k(pl.pos, d.range, starts)
	if firsts.is_empty():
		return false
	var visited: Array = []
	_chain_hits = 0
	for f in firsts:
		_chain_run(sp, pl, f, visited)
	if d.ability == "conduit":
		_conduct(sp, pl)
	pl.stats.chain_best = maxi(pl.stats.chain_best, _chain_hits)
	if pl.quickstep and visited.size() >= QUICKSTEP_HITS:
		_quickstep(pl)
	return true

## Living Conduit: every rooted foe near the wizard (the ones this chain just rooted, and any still held from before)
## passes the current on: fx_count arcs to its nearest neighbours, which are damaged and rooted in turn.
func _conduct(sp: SpellInstance, pl: PlayerState) -> void:
	var d := sp.def
	var reach := reach_for(d.range, pl) * 1.3
	var sources: Array = []
	for i in _enemies.rooted_near(pl.pos, reach, CONDUIT_SOURCES):
		sources.append(i)
	var dmg := d.damage_at(sp.level) * d.fx_power
	var root := d.status_time * pl.duration_mult
	var hit: Array = []   # every enemy already struck by this conduction (sources included)
	hit.append_array(sources)
	for src in sources:
		var from: Vector2 = _enemies.pos[src]
		for a in d.fx_count + pl.bonus_projectiles:
			var t := _enemies.nearest(from, d.fx_radius * pl.area_mult, hit)
			if t < 0:
				break
			hit.append(t)
			_chain_hits += 1
			_enemies.hit_enemy(t, dmg, pl.id, d.id, EnemyManager.FX_ROOT, root)
			chain_arc.emit(from, _enemies.pos[t], d.id, sp.level)

## Volt's Quickstep: +15% move speed for 2 s, refreshed (not stacked) by the next trigger. The bonus sits in speed_mult
## so a network client's prediction (which reads speed_mult from the player detail) agrees with the host.
func _quickstep(pl: PlayerState) -> void:
	if pl.quickstep_left <= 0.0:
		pl.speed_mult += QUICKSTEP_BONUS
	pl.quickstep_left = QUICKSTEP_TIME

## One lightning chain from `first`. Arc Bolt runs several at once (sharing `visited`, so they spread);
## Storm Lord forks sideways and detonates at every hop.
func _chain_run(sp: SpellInstance, pl: PlayerState, first: int, visited: Array) -> void:
	var d := sp.def
	var cur := first
	var dmg := d.damage_at(sp.level)
	var from := pl.pos
	var jump_r := radius_for(sp, pl)
	var stun := d.status_time * pl.duration_mult
	var conduit := d.ability == "conduit"
	var hops := count_for(sp, pl) + 1 + (Augments.PIERCE_BONUS if sp.augments.has("pierce") else 0)
	var last := Vector2.INF
	var last_dmg := dmg
	for hop in hops:
		var at := _enemies.pos[cur]
		last = at
		last_dmg = dmg
		_enemies.hit_enemy(cur, dmg, pl.id, d.id, EnemyManager.FX_ROOT if conduit else EnemyManager.FX_STUN, stun)
		chain_arc.emit(from, at, d.id, sp.level)
		visited.append(cur)
		_chain_hits += 1
		if d.kind == SpellDef.Kind.CHAIN and KitScript.has(d, "hit"):
			kit.run("hit", d, sp.level, pl.id, at, {"target": cur, "dmg": dmg, "n": hop, "dir": (at - from).normalized()})
		if d.ability == "storm_lord":
			_chain_hits += _enemies.blast(at, d.fx_radius * pl.area_mult, dmg * d.fx_power, pl.id, d.id, EnemyManager.FX_STUN, stun)
			fx_event.emit("storm_pop", at, Vector2.ZERO, d.fx_radius, 0.3, d.id, sp.level)
			var side := _enemies.nearest(at, jump_r, visited)
			if side >= 0:
				_enemies.hit_enemy(side, dmg * 0.7, pl.id, d.id, EnemyManager.FX_STUN, stun)
				chain_arc.emit(at, _enemies.pos[side], d.id, sp.level)
				visited.append(side)
				_chain_hits += 1
		dmg *= d.falloff
		from = at
		cur = _enemies.nearest(at, jump_r, visited)
		if cur < 0:
			break
	if last != Vector2.INF and sp.augments.has("blast"):
		_aug_blast(sp, pl, last, last_dmg)
	if last != Vector2.INF and d.kind == SpellDef.Kind.CHAIN and KitScript.has(d, "end"):
		kit.run("end", d, sp.level, pl.id, last, {"dmg": last_dmg})

# ---------------------------------------------------------------- Thornline

const THORN_IDLE_SEARCH := 14.0   # idle aim: look this far for the densest cluster
const THORN_IDLE_CLUSTER := 3.0
const THORN_MOVE_ASSIST := 4.5    # moving: a cluster this close, outside the facing cone, becomes the aim

## A line of spikes along the wizard's facing (the last move direction) while moving; standing still it aims at the
## nearest enemy cluster. Spikes erupt one after another, outward.
func _fire_thorn(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var dir := Vector2(-sin(pl.facing), -cos(pl.facing))
	if not pl.moving and not pl.is_dashing():
		# Standing still the facing is stale: aim at the nearest enemy cluster instead (facing if nobody is near).
		var target := _enemies.densest(pl.pos, THORN_IDLE_SEARCH, THORN_IDLE_CLUSTER)
		if target != Vector2.INF and target.distance_squared_to(pl.pos) > 0.04:
			dir = (target - pl.pos).normalized()
	else:
		# Moving: the line follows the facing, but when nothing stands in that cone and a cluster is close behind or beside
		# (a wizard running away from the horde) it turns to the cluster so the spikes do not whiff (2026-12-18, Clover).
		var near := _enemies.densest(pl.pos, THORN_MOVE_ASSIST, THORN_IDLE_CLUSTER)
		if near != Vector2.INF and near.distance_squared_to(pl.pos) > 0.04:
			var nd := (near - pl.pos).normalized()
			if nd.dot(dir) < 0.34:   # more than ~70 degrees off the facing
				dir = nd
	var log: Array = []
	var rad := radius_for(sp, pl)
	var root := d.status_time * pl.duration_mult
	var dirs: Array[Vector2] = [dir]
	if d.ability == "worldroot":   # a fan of lines
		dirs.clear()
		for i in d.fx_count:
			dirs.append(dir.rotated((i - (d.fx_count - 1) * 0.5) * d.fx_power))
	for dk in dirs:
		for k in count_for(sp, pl):
			var dist := THORN_START + k * d.range
			var s := Spike.new()
			s.pos = pl.pos + dk * dist
			s.delay = dist / d.speed
			s.owner = pl.id
			s.def = d
			s.level = sp.level
			s.hit_log = log
			s.radius = rad
			s.root_time = root
			if d.ability == "vine_burn":
				s.burn_dps = d.burn_dps_at(sp.level) * pl.damage_mult
				s.pool_time = d.pool_time * pl.duration_mult
			spikes.append(s)
	thorn_cast.emit(pl.pos, dir, d.id, sp.level)
	return true

func _tick_spikes(dt: float) -> void:
	var k := spikes.size() - 1
	while k >= 0:
		var s := spikes[k]
		s.delay -= dt
		if s.delay <= 0.0:
			spikes.remove_at(k)
			var d := s.def
			_enemies.blast(s.pos, s.radius, s.dmg if s.dmg >= 0.0 else d.damage_at(s.level), s.owner, d.id,
				EnemyManager.FX_ROOT if (s.root_time > 0.0 or s.dmg < 0.0) else EnemyManager.FX_NONE, s.root_time, 0.0, s.hit_log)
			thorn_spike.emit(s.pos, s.radius, d.id, s.level)
			if d.kind == SpellDef.Kind.THORN and KitScript.has(d, "hit"):
				kit.run("hit", d, s.level, s.owner, s.pos, {"dmg": s.dmg if s.dmg >= 0.0 else d.damage_at(s.level)})
			if s.burn_dps > 0.0:
				_add_vine_fire(s)
		k -= 1

func _add_vine_fire(s: Spike) -> void:
	var p := Pool.new()
	p.pos = s.pos
	p.radius = s.radius * s.def.fx_radius
	p.left = s.pool_time
	p.burn_time = s.def.status_time * 2.0
	p.dps = s.burn_dps
	p.owner = s.owner
	p.src = s.def.id
	p.level = s.level
	pools.append(p)
	fx_event.emit("vine_fire", s.pos, Vector2.ZERO, p.radius, s.pool_time, s.def.id, s.level)

# ---------------------------------------------------------------- Spirit Beam

## Beams toward the densest crowds (one per beam, each at a different heading when there are several
## crowds). The beam lasts `duration` and pulses every `hit_cooldown`, piercing everything on its line.
func _fire_beam(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var length := reach_for(d.range, pl)
	var width := radius_for(sp, pl)
	var angles: Array = []
	for k in count_for(sp, pl):
		var dir := _enemies.densest_dir(pl.pos, length, width, angles, BEAM_FAN * 1.2)
		if dir == Vector2.ZERO:
			if angles.is_empty():
				return false # nothing in range: keep the cooldown ready
			dir = Vector2.from_angle(angles[0]).rotated(BEAM_FAN * ceili(k / 2.0) * (1.0 if k % 2 == 1 else -1.0))
		angles.append(dir.angle())
		var sweep := 0.0
		if d.ability == "radiant_sweep":
			sweep = d.fx_power * (1.0 if k % 2 == 0 else -1.0)
		var b := _add_beam(pl, d, sp.level, dir, length, width, d.damage_at(sp.level), d.duration * pl.duration_mult, sweep)
		if sp.augments.has("blast"):
			b.blast_r = _blast_radius(sp, pl)
			b.blast_dmg = d.damage_at(sp.level) * Augments.BLAST_DAMAGE
		beam_cast.emit(pl.pos, dir, length, width, b.time, d.id, sp.level)
		if not d.kit.is_empty() and d.kit.has("hit"):   # the first foe on the beam's line
			var first := _first_on_line(pl.pos, dir, length, width)
			if first >= 0:
				kit.run("hit", d, sp.level, pl.id, _enemies.pos[first], {"target": first, "dir": dir})
	return true

## The living enemy nearest `from` whose body touches the segment (from, dir, length, half width w), or -1.
func _first_on_line(from: Vector2, dir: Vector2, length: float, w: float) -> int:
	var best := -1
	var bd := INF
	for t in _enemies.nearest_k(from + dir * length * 0.5, length * 0.5 + w + 1.0, 32):
		var rel := _enemies.pos[t] - from
		var along := rel.dot(dir)
		if along < 0.0 or along > length or absf(rel.cross(dir)) > w + 0.6:
			continue
		if along < bd:
			bd = along
			best = t
	return best

func _add_beam(pl: PlayerState, d: SpellDef, level: int, dir: Vector2, length: float, width: float, dmg: float,
		time: float, sweep: float) -> Beam:
	var b := Beam.new()
	b.pl = pl
	b.def = d
	b.level = level
	b.dir = dir
	b.length = length
	b.width = width
	b.time = time
	b.left = time
	b.tick = 0.0
	b.dmg = dmg
	b.sweep = sweep
	beams.append(b)
	return b

func _tick_beams(dt: float) -> void:
	var k := beams.size() - 1
	while k >= 0:
		var b := beams[k]
		b.left -= dt
		b.tick -= dt
		if b.sweep != 0.0:
			b.dir = b.dir.rotated(b.sweep * dt)
		if b.tick <= 0.0 and b.pl.alive:
			b.tick = maxf(b.def.hit_cooldown, 0.03)
			_enemies.blast_line(b.pl.pos, b.dir, b.length, b.width, b.dmg, b.pl.id, b.def.id)
		if b.left <= 0.0 or not b.pl.alive:
			if b.blast_r > 0.0 and b.pl.alive:
				var tip := b.pl.pos + b.dir * b.length
				_enemies.blast(tip, b.blast_r, b.blast_dmg, b.pl.id, b.def.id)
				aug_blast.emit(tip, b.blast_r, b.def.id)
			beams.remove_at(k)
		k -= 1

# ---------------------------------------------------------------- Moon Glaive

func _fire_glaive(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var n := count_for(sp, pl)
	var targets := _enemies.nearest_k(pl.pos, d.range * 1.4, n)
	if targets.is_empty():
		return false
	var first := (_enemies.pos[targets[0]] - pl.pos).normalized()
	for k in n:
		var dir := first
		if k < targets.size():
			dir = (_enemies.pos[targets[k]] - pl.pos).normalized()
		else:
			dir = first.rotated(TAU * float(k - targets.size() + 1) / float(n - targets.size() + 1))
		var g := _spawn_glaive(pl, d, sp.level, dir, reach_for(d.range, pl) * sqrt(pl.duration_mult), # Duration tome: flies a bit farther
			d.speed * pl.proj_speed_mult * aug_speed(sp), radius_for(sp, pl), d.damage_at(sp.level))
		_glaive_augments(g, sp, pl, d.damage_at(sp.level))
		if d.ability == "eclipse":
			g.pop_radius = d.fx_radius * pl.area_mult
			g.pop_dmg = d.damage_at(sp.level) * d.fx_power
	glaive_cast.emit(pl.pos, first, d.id, sp.level)
	return true

func _glaive_augments(g: Glaive, sp: SpellInstance, pl: PlayerState, dmg: float) -> void:
	if sp.augments.has("blast"):
		g.blast_r = _blast_radius(sp, pl)
		g.blast_dmg = dmg * Augments.BLAST_DAMAGE

func _spawn_glaive(pl: PlayerState, d: SpellDef, level: int, dir: Vector2, reach: float, speed: float, radius: float, dmg: float) -> Glaive:
	var g := Glaive.new()
	g.pl = pl
	g.def = d
	g.level = level
	g.pos = pl.pos
	g.prev_pos = pl.pos
	g.dir = dir
	g.dir0 = dir
	g.reach = reach
	g.speed = speed
	g.radius = radius
	g.dmg = dmg
	if not d.kit.is_empty():
		g.hops = int(KitScript.mod(d, "hops", 0))
	glaives.append(g)
	return g

func _tick_glaives(dt: float) -> void:
	var k := glaives.size() - 1
	while k >= 0:
		var g := glaives[k]
		g.prev_pos = g.pos
		g.life += dt
		g.spin += dt * 14.0
		if not g.returning:
			g.pos += g.dir * g.speed * dt
			g.traveled += g.speed * dt
			if g.traveled >= g.reach:
				g.returning = true
				if not g.def.kit.is_empty() and g.def.kit.has("turn"):
					kit.run("turn", g.def, g.level, g.pl.id, g.pos, {"dmg": g.dmg, "dir": g.dir})
				g.hit_log = [] # the way home can hit everything again
				g.logged = 0
				if g.pop_radius > 0.0:
					g.extra += _enemies.blast(g.pos, g.pop_radius, g.pop_dmg, g.pl.id, g.def.id, EnemyManager.FX_STUN, 0.6)
					fx_event.emit("eclipse", g.pos, Vector2.ZERO, g.pop_radius, 0.5, g.def.id, g.level)
				if g.blast_r > 0.0:
					_enemies.blast(g.pos, g.blast_r, g.blast_dmg, g.pl.id, g.def.id)
					aug_blast.emit(g.pos, g.blast_r, g.def.id)
		else:
			var to := g.pl.pos - g.pos
			var dist := to.length()
			if dist <= GLAIVE_CATCH or not g.pl.alive:
				if g.pl.alive and not g.def.kit.is_empty() and g.def.kit.has("end"):
					kit.run("end", g.def, g.level, g.pl.id, g.pos, {"dmg": g.dmg})
				if g.second_orbit and g.pl.alive:
					var g2 := _spawn_glaive(g.pl, g.def, g.level, g.dir0, g.reach, g.speed, g.radius, g.dmg * SECOND_ORBIT_POWER)
					g2.pop_radius = g.pop_radius
					g2.pop_dmg = g.pop_dmg * SECOND_ORBIT_POWER
					g2.blast_r = g.blast_r
					g2.blast_dmg = g.blast_dmg * SECOND_ORBIT_POWER
					glaive_cast.emit(g.pl.pos, g.dir0, g.def.id, g.level)
				glaives.remove_at(k)
				k -= 1
				continue
			g.dir = to / dist
			g.pos += g.dir * minf(g.speed * GLAIVE_RETURN_MULT * dt, dist)
		var d := g.def
		if _enemies.blast(g.pos, g.radius, g.dmg, g.pl.id, d.id, EnemyManager.FX_NONE, 0.0, 0.0, g.hit_log) > 0:
			glaive_hit.emit(g.pos, d.id, g.level)
			if not d.kit.is_empty():
				_kit_glaive_hit(g)
			for h in range(g.logged, g.hit_log.size()):
				g.seen[g.hit_log[h]] = true
			g.logged = g.hit_log.size()
			g.pl.stats.glaive_best = maxi(g.pl.stats.glaive_best, g.seen.size() + g.extra)
		if g.life > GLAIVE_MAX_LIFE:
			glaives.remove_at(k)
		k -= 1

## A composed glaive struck something: its "hit" payload, and (mod "hops") on the way out it re-aims at the next foe it has not cut
## yet instead of flying on, its outward distance starting again from the hop.
func _kit_glaive_hit(g: Glaive) -> void:
	var d := g.def
	if d.kit.has("hit"):
		var t := _enemies.nearest(g.pos, g.radius + 0.6)
		kit.run("hit", d, g.level, g.pl.id, g.pos, {"target": t, "dmg": g.dmg, "dir": g.dir})
	if g.returning or g.hops <= 0:
		return
	var skip: Array = []
	for u in g.hit_log:
		var i := _enemies.uid.find(u)
		if i >= 0 and i < _enemies.count:
			skip.append(i)
	var nxt := _enemies.nearest(g.pos, 7.0, skip)
	if nxt < 0:
		return
	var v := _enemies.pos[nxt] - g.pos
	if v.length() < 0.2:
		return
	g.hops -= 1
	fx_event.emit("bounce", g.pos, v, 0.5, 0.2, d.id, g.level)
	g.dir = v.normalized()
	g.traveled = maxf(0.0, g.reach - v.length() - 1.0)

# ---------------------------------------------------------------- Wisp Familiar

## Each wisp shoots the nearest enemy to ITSELF; the shots are ordinary piercing-capable projectiles.
func _fire_wisp(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var n := count_for(sp, pl)
	var fired := 0
	for k in n:
		var wp := wisp_pos(pl.pos, sp.angle, k, n)
		var t := _enemies.nearest(wp, d.range)
		if t < 0:
			continue
		if d.ability == "ember_lob":
			lobs.append(_new_lob(d, sp.level, pl, _enemies.pos[t], radius_for(sp, pl), wp))
			if fired == 0:
				fireball_cast.emit(wp, (_enemies.pos[t] - wp).normalized(), d.id, sp.level)
			fired += 1
			continue
		var dir := (_enemies.pos[t] - wp).normalized()
		var shots := d.fx_count if d.ability == "wisp_choir" else 1
		for j in shots:
			var dj := dir.rotated((j - (shots - 1) * 0.5) * d.fx_power * 0.5)
			_shoot(sp, pl, wp, dj * d.speed * pl.proj_speed_mult * aug_speed(sp), d.damage_at(sp.level), radius_for(sp, pl),
				d.pierce_at(sp.level), d.duration * pl.duration_mult)
		if fired == 0:
			bolt_cast.emit(wp, dir, d.id, sp.level)
		fired += 1
	if d.ability == "wisp_choir" and fired > 0:
		sp.aux2 += 1
		if sp.aux2 % maxi(1, int(d.fx_interval)) == 0:   # every Nth volley the wisps burst
			for k in n:
				var wp := wisp_pos(pl.pos, sp.angle, k, n)
				_enemies.blast(wp, d.fx_radius * pl.area_mult, d.damage_at(sp.level), pl.id, d.id)
				fx_event.emit("choir_pulse", wp, Vector2.ZERO, d.fx_radius, 0.3, d.id, sp.level)
	return fired > 0

# ---------------------------------------------------------------- 2026-12-18 base spells

func _later(delay: float, fn: Callable) -> void:
	var l := Later.new()
	l.t = delay
	l.fn = fn
	_later_q.append(l)

func _tick_later(dt: float) -> void:
	var k := _later_q.size() - 1
	while k >= 0:
		if k < _later_q.size():
			var l := _later_q[k]
			l.t -= dt
			if l.t <= 0.0:
				_later_q.remove_at(k)
				l.fn.call()
		k -= 1

## Drops everything pending (tests call this between cases; a new run builds a new SpellSystem anyway).
func clear_pending() -> void:
	traps.clear()
	time_bombs.clear()
	_later_q.clear()
	kit.clear()

# ---- Tentacle Slap

## One tentacle per level, each rising beside the wizard and slapping its own target (the nearest foes, nearest first; with
## fewer foes than tentacles the extras fan out around the nearest one). The slap hits a wedge: damage + a strong shove.
func _fire_tentacle(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var n := count_for(sp, pl)
	var reach := reach_for(d.range, pl) * (Augments.BIGGER_AREA if sp.augments.has("bigger") else 1.0)
	var half := minf(d.radius_at(sp.level), SLAP_MAX_ARC)
	var targets := _enemies.nearest_k(pl.pos, reach + 0.8, n)
	if targets.is_empty():
		return false
	var dmg := d.damage_at(sp.level)
	for k in n:
		var aim := (_enemies.pos[targets[k % targets.size()]] - pl.pos).angle()
		if k >= targets.size():   # more tentacles than foes: fan out around the aim, wider with each extra one
			var extra := k - targets.size() + 1
			aim += half * 1.2 * ceili(extra / 2.0) * (1.0 if extra % 2 == 1 else -1.0)
		var side := 1.0 if k % 2 == 0 else -1.0
		var base := pl.pos + Vector2.from_angle(aim + side * 1.35) * 0.95
		var dir := Vector2.from_angle(aim)
		if k < targets.size():
			dir = (_enemies.pos[targets[k]] - base).normalized()
		var delay := SLAP_DELAY + SLAP_STAGGER * k
		var owner := pl.id
		var knock := d.status_power
		fx_event.emit("tentacle", base, dir * half, reach, delay, d.id, sp.level)
		if not d.kit.is_empty() and d.kit.has("end"):   # the slap lands on its target: the payload starts from that foe
			var tu := _enemies.uid[targets[k % targets.size()]]
			var lvl := sp.level
			_later(delay, func():
				_enemies.blast_arc(base, dir, reach, half, dmg, owner, d.id, knock)
				var ti := _enemies.uid.find(tu)
				if ti >= 0 and ti < _enemies.count and _enemies.hp[ti] > 0.0:
					kit.run("end", d, lvl, owner, _enemies.pos[ti], {"target": ti, "dmg": dmg, "dir": dir})
				else:
					kit.run("end", d, lvl, owner, base + dir * reach * 0.7, {"dmg": dmg, "dir": dir}))
			continue
		_later(delay, func(): _enemies.blast_arc(base, dir, reach, half, dmg, owner, d.id, knock))
	return true

# ---- Garlic

## The ward: every tick everything inside the ring takes damage and a slight push outward. Not cast on a cooldown.
func _garlic(sp: SpellInstance, pl: PlayerState, dt: float) -> void:
	sp.aux -= dt
	if sp.aux > 0.0:
		return
	var d := sp.def
	var interval := d.hit_cooldown * aug_cooldown(sp)
	sp.aux = interval
	var r := radius_for(sp, pl)
	var hits := _enemies.blast(pl.pos, r, d.damage_at(sp.level), pl.id, d.id)
	if hits > 0:
		if d.status_power > 0.0:
			_enemies.knockback(pl.pos, r, d.status_power)
		fx_event.emit("garlic_tick", pl.pos, Vector2.ZERO, r, interval, d.id, sp.level)
	if not d.kit.is_empty() and d.kit.has("tick"):
		kit.run("tick", d, sp.level, pl.id, pl.pos, {"dir": Vector2.from_angle(float(sp.aux2) * 2.4), "range": r})
		sp.aux2 += 1

# ---- Trail

## A patch of burning ground every `range` units walked (only while moving); every tick all patches hurt what stands on
## them, each foe once per tick however many patches overlap it.
func _trail(sp: SpellInstance, pl: PlayerState, dt: float) -> void:
	var d := sp.def
	var life := d.duration_at(sp.level) * pl.duration_mult
	var r := radius_for(sp, pl)
	if pl.moving:
		if sp.anchor == Vector2.INF:
			sp.anchor = pl.pos
		var gap := maxf(d.range, 0.2)
		var guard := 0
		while pl.pos.distance_to(sp.anchor) >= gap and guard < 4:
			sp.anchor += (pl.pos - sp.anchor).normalized() * gap
			guard += 1
			if sp.items.size() >= TRAIL_MAX:
				sp.items.pop_front()
			sp.items.append([sp.anchor, life])   # [position, seconds left]
			fx_event.emit("trail_seg", sp.anchor, Vector2.ZERO, r, life, d.id, sp.level)
			if KitScript.has(d, "travel"):
				kit.run("travel", d, sp.level, pl.id, sp.anchor, {"dir": (pl.pos - sp.anchor).normalized()})
	else:
		sp.anchor = Vector2.INF
	var k := sp.items.size() - 1
	while k >= 0:
		sp.items[k][1] -= dt
		if sp.items[k][1] <= 0.0:
			sp.items.remove_at(k)
		k -= 1
	sp.aux -= dt
	if sp.aux > 0.0 or sp.items.is_empty():
		return
	sp.aux = d.hit_cooldown * aug_cooldown(sp)
	var dmg := d.damage_at(sp.level)
	var log: Array = []
	for it in sp.items:
		_enemies.blast(it[0], r, dmg, pl.id, d.id, EnemyManager.FX_NONE, 0.0, 0.0, log)
	if KitScript.has(d, "tick"):
		var newest: Vector2 = sp.items[sp.items.size() - 1][0]
		var back: Vector2 = sp.items[maxi(0, sp.items.size() - 2)][0]
		kit.run("tick", d, sp.level, pl.id, newest, {"dmg": dmg, "n": sp.items.size(),
			"dir": (back - newest).normalized() if newest != back else Vector2.RIGHT})   # dir points back down the trail

# ---- Delayed Blasts

## Marks spots under the thickest groups of foes; after the fuse (staggered, so they pop one after another) each explodes.
func _fire_blasts(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var r := radius_for(sp, pl)
	var chosen: Array = []
	for k in count_for(sp, pl):
		var t := _enemies.densest(pl.pos, d.range, r, chosen, r * 1.6)
		if t == Vector2.INF:
			break
		chosen.append(t)
	if chosen.is_empty():
		return false
	var dmg := d.damage_at(sp.level)
	var owner := pl.id
	for k in chosen.size():
		var at: Vector2 = chosen[k]
		var delay := d.duration + MARK_STAGGER * k
		fx_event.emit("mark", at, Vector2.ZERO, r, delay, d.id, sp.level)
		_later(delay, func():
			if not (KitScript.mod(d, "replace_end", false)):
				_enemies.blast(at, r, dmg, owner, d.id)
				fx_event.emit("mark_pop", at, Vector2.ZERO, r, 0.4, d.id, sp.level)
			if not d.kit.is_empty() and d.kit.has("end"):
				kit.run("end", d, sp.level, owner, at, {"dmg": dmg}))
	return true

# ---- Mega Bomb

## One slow, huge bomb at the biggest crowd in range (the cluster with the most foes within the blast radius).
func _fire_megabomb(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var r := radius_for(sp, pl)
	var chosen: Array = []
	for k in count_for(sp, pl):
		var t := _enemies.densest(pl.pos, d.range, r * 0.8, chosen, r * 1.4)
		if t == Vector2.INF:
			break
		chosen.append(t)
	if chosen.is_empty():
		return false
	var dmg := d.damage_at(sp.level)
	var owner := pl.id
	for k in chosen.size():
		var at: Vector2 = chosen[k]
		var from := pl.pos
		var flight := clampf(from.distance_to(at) / (d.speed * pl.proj_speed_mult), BOMB_MIN_FLIGHT, BOMB_MAX_FLIGHT) + 0.25 * k
		fx_event.emit("bomb_throw", from, at - from, r, flight, d.id, sp.level)
		_later(flight, func():
			if not (KitScript.mod(d, "replace_end", false)):
				_enemies.blast(at, r, dmg, owner, d.id)
				fx_event.emit("bomb_blast", at, Vector2.ZERO, r, 0.9, d.id, sp.level)
			if not d.kit.is_empty() and d.kit.has("end"):
				kit.run("end", d, sp.level, owner, at, {"dmg": dmg}))
	return true

# ---- Traps (and Rune Minefield / Cinder Mines)

func _fire_traps(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var n := count_for(sp, pl)
	var spots: Array[Vector2] = []
	if d.ability == "minefield":   # a triangle of traps around the wizard
		for k in n:
			spots.append(pl.pos + Vector2.from_angle(pl.facing + PI * 0.5 + k * TAU / n) * 1.9)
	else:
		var back := Vector2(sin(pl.facing), cos(pl.facing))   # opposite the facing: behind the wizard
		for k in n:
			spots.append(pl.pos + back * 0.7 + Vector2.from_angle(k * 2.4) * (0.0 if n == 1 else 1.1))
	for t in traps:   # standing still: no new trap on top of an old one (the cooldown stays ready)
		if t.owner == pl.id and t.def == d and t.pos.distance_to(spots[0]) < TRAP_REARM_GAP:
			return false
	for at in spots:
		_add_trap(sp, pl, at)
	return true

func _add_trap(sp: SpellInstance, pl: PlayerState, at: Vector2) -> void:
	var d := sp.def
	var t := Trap.new()
	t.pos = at
	t.left = d.duration * pl.duration_mult
	t.arm = d.pool_time
	t.radius = radius_for(sp, pl)
	t.trig = d.range
	t.dmg = d.damage_at(sp.level)
	t.root = d.status_time * pl.duration_mult
	t.owner = pl.id
	t.def = d
	t.level = sp.level
	if d.ability == "minefield":
		t.chain = d.fx_radius * pl.area_mult
	elif d.ability == "cinder":
		t.burn_time = d.status_time * pl.duration_mult
		t.burn_dps = d.burn_dps_at(sp.level) * pl.damage_mult
		t.pool_time = 2.2 * pl.duration_mult
		t.root = 0.0
	var mine := 0
	var oldest := -1
	for k in traps.size():
		if traps[k].owner == pl.id:
			mine += 1
			if oldest < 0:
				oldest = k
	if mine >= TRAP_CAP and oldest >= 0:
		var o := traps[oldest]
		traps.remove_at(oldest)
		fx_event.emit("trap_gone", o.pos, Vector2.ZERO, o.radius, 0.0, o.def.id, o.level)
	traps.append(t)
	fx_event.emit("trap_set", at, Vector2.ZERO, t.radius, t.left, d.id, sp.level)

func _tick_traps(dt: float) -> void:
	var k := traps.size() - 1
	while k >= 0:
		var t := traps[k]
		t.left -= dt
		t.arm -= dt
		var burst := false
		if t.go >= 0.0:
			t.go -= dt
			burst = t.go <= 0.0
		elif t.arm <= 0.0 and _enemies.nearest(t.pos, t.trig) >= 0:
			burst = true
		if burst:
			traps.remove_at(k)
			_burst_trap(t)
		elif t.left <= 0.0:
			traps.remove_at(k)
			fx_event.emit("trap_gone", t.pos, Vector2.ZERO, t.radius, 0.0, t.def.id, t.level)
		k -= 1

func _burst_trap(t: Trap) -> void:
	var d := t.def
	if d.kind == SpellDef.Kind.TRAPS and KitScript.has(d, "end"):   # only a Traps-led recipe's own runes run its "end"
		var trig := _enemies.nearest(t.pos, t.trig + 0.5)
		kit.run("end", d, t.level, t.owner, t.pos, {"target": trig, "dmg": t.dmg})
		if KitScript.mod(d, "replace_end", false):
			fx_event.emit("trap_burst", t.pos, Vector2.ZERO, t.radius * 0.6, 0.5, d.id, t.level)
			return
	if t.burn_dps > 0.0:   # Cinder Mines: a fireball's blast, burn and pool
		_enemies.blast(t.pos, t.radius, t.dmg, t.owner, d.id, EnemyManager.FX_BURN, t.burn_time, t.burn_dps)
		var p := Pool.new()
		p.pos = t.pos
		p.radius = t.radius
		p.left = t.pool_time
		p.burn_time = t.burn_time * 0.5
		p.dps = t.burn_dps
		p.owner = t.owner
		p.src = d.id
		p.level = t.level
		pools.append(p)
		fireball_land.emit(t.pos, t.radius, t.pool_time, d.id, t.level)
	else:
		_enemies.blast(t.pos, t.radius, t.dmg, t.owner, d.id, EnemyManager.FX_ROOT, t.root)
	fx_event.emit("trap_burst", t.pos, Vector2.ZERO, t.radius, 0.5, d.id, t.level)
	if t.chain > 0.0:   # Rune Minefield: neighbours go off too, one after another
		var order := 0
		for o in traps:
			if o.go < 0.0 and o.owner == t.owner and o.pos.distance_to(t.pos) <= t.chain:
				order += 1
				o.go = TRAP_CHAIN_GAP * order

# ---- Ricochet

func _fire_ricochet(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var n := count_for(sp, pl)
	var targets := _enemies.nearest_k(pl.pos, d.range, n)
	if targets.is_empty():
		return false
	var first := (_enemies.pos[targets[0]] - pl.pos).normalized()
	for k in n:
		var dir := (_enemies.pos[targets[k % targets.size()]] - pl.pos).normalized()
		if k >= targets.size():
			dir = dir.rotated(0.2 * float(k - targets.size() + 1) * (1.0 if k % 2 == 0 else -1.0))
		var bounces := d.pierce_at(sp.level)
		if not d.kit.is_empty():
			bounces = int(KitScript.mod(d, "bounces", bounces))
		_shoot(sp, pl, pl.pos, dir * d.speed * bolt_speed_mult * pl.proj_speed_mult * aug_speed(sp), d.damage_at(sp.level),
			radius_for(sp, pl), bounces, d.duration * pl.duration_mult)
	bolt_cast.emit(pl.pos, first, d.id, sp.level)
	return true

func _on_bounced(from: Vector2, to: Vector2, spell_id: String, level: int) -> void:
	fx_event.emit("bounce", from, to - from, 0.5, 0.2, spell_id, level)

# ---- Time Bomb

func _fire_time_bomb(sp: SpellInstance, pl: PlayerState) -> bool:
	var d := sp.def
	var n := count_for(sp, pl)
	if time_bombs.size() >= TIME_BOMB_CAP:
		return false
	var carrying := {}
	for b in time_bombs:
		carrying[b.uid] = true
	var picked := 0
	for t in _enemies.nearest_k(pl.pos, d.range, n + time_bombs.size() + 4):
		if picked >= n:
			break
		var u := _enemies.uid[t]
		if carrying.has(u):
			continue
		picked += 1
		var b := TimeBomb.new()
		b.uid = u
		b.pos = _enemies.pos[t]
		b.left = d.duration
		b.radius = radius_for(sp, pl)
		b.dmg = d.damage_at(sp.level)
		b.owner = pl.id
		b.def = d
		b.level = sp.level
		time_bombs.append(b)
		fx_event.emit("timebomb_stick", b.pos, Vector2.ZERO, b.radius, b.left, d.id, sp.level)
	return picked > 0

func _tick_time_bombs(dt: float) -> void:
	var k := time_bombs.size() - 1
	while k >= 0:
		var b := time_bombs[k]
		var i := _enemies.uid.find(b.uid)
		if i >= 0 and i < _enemies.count and _enemies.hp[i] > 0.0:
			b.pos = _enemies.pos[i]
		b.left -= dt
		if b.left <= 0.0:
			time_bombs.remove_at(k)
			_enemies.blast(b.pos, b.radius, b.dmg, b.owner, b.def.id)
			fx_event.emit("timebomb_pop", b.pos, Vector2.ZERO, b.radius, 0.5, b.def.id, b.level)
			if b.def.kind == SpellDef.Kind.TIMEBOMB and not b.def.kit.is_empty() and b.def.kit.has("end"):
				kit.run("end", b.def, b.level, b.owner, b.pos, {"dmg": b.dmg})
		k -= 1
