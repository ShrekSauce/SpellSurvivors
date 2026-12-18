class_name AltarManager
extends RefCounted
## Summoning altars (2026-12-18, "elites are opt-in"): there are no automatic elite spawns any more. Every elite fight
## starts when a player stands inside an altar's ring for CHANNEL seconds (progress fills, stepping out drains it fast),
## then a telegraphed WARN-second summon circle appears next to the altar and the elite steps out of it.
##   ELITE altar: one elite with a random modifier (two after 12:00), drops the usual elite chest.
##   CHAMPION altar (rarer, bigger): a much tougher elite with two modifiers and boss-style telegraphed attacks (this
##     class drives them through the hazard manager), drops a 5-item chest (Sim, source "champion").
## After a summon the altar is dormant for a cooldown (elite 70 s, champion 240 s), then ready again, each use a bit
## tougher (`uses`). Positions are data: MapDef.altar_spots / MapDef.champion_altar_spots.
## Host / solo only: a net client reads the state from snapshots (Sim does not tick it there).

signal summon_started(index: int, pos: Vector2, tier: int)
signal summoned(index: int, pos: Vector2, tier: int)

enum Tier { ELITE, CHAMPION }
enum State { READY, SUMMONING, DORMANT }

const RADIUS := [2.8, 3.6]
const CHANNEL := [2.5, 4.0]          # seconds of standing for one player
const COOLDOWN := [70.0, 240.0]
const WARN := 1.5                    # seconds of summon telegraph
const SPAWN_DIST := 3.4              # the summon circle's distance from the altar (elite), champion +1.0
const SUMMON_RADIUS := [1.8, 2.6]
const DRAIN := 4.0                   # fill lost per second (x1 = real time) when nobody stands in the ring: it resets
const EXTRA_PLAYER_RATE := 0.6       # each extra player in the ring adds this much to the channel speed
const USE_HP_GROWTH := 0.15          # each earlier use makes the next summon this much tougher (HP)

# Champion attacks (boss-style telegraphs through HazardManager).
const CH_FIRST := 2.0                # seconds after the summon before the first attack
const CH_EVERY := 4.2
const CH_STRIKE_R := 2.1
const CH_STRIKE_DAMAGE := 16.0
const CH_RING_R := 3.4
const CH_RING_DAMAGE := 18.0

var count := 0
var tier := PackedByteArray()
var pos := PackedVector2Array()
var state := PackedByteArray()
var fill := PackedFloat32Array()      # seconds of channel progress
var timer := PackedFloat32Array()     # SUMMONING: seconds to the spawn; DORMANT: seconds to ready
var uses := PackedInt32Array()
var near_id := PackedInt32Array()     # a player standing in the ring (-1 none), for the renderer and the claim exemption
var spawn_at := PackedVector2Array()  # where the pending summon appears
var total_summons := 0

var _champs: Dictionary = {}          # altar index -> {uid, next, step}

func _init(elite_spots: PackedVector2Array, champion_spots: PackedVector2Array) -> void:
	count = elite_spots.size() + champion_spots.size()
	tier.resize(count); pos.resize(count); state.resize(count); fill.resize(count); timer.resize(count)
	uses.resize(count); near_id.resize(count); spawn_at.resize(count)
	for i in count:
		var champ := i >= elite_spots.size()
		tier[i] = Tier.CHAMPION if champ else Tier.ELITE
		pos[i] = champion_spots[i - elite_spots.size()] if champ else elite_spots[i]
		near_id[i] = -1

func radius(i: int) -> float:
	return RADIUS[tier[i]]

func need(i: int) -> float:
	return CHANNEL[tier[i]]

## 0..1 channel progress of altar `i`.
func progress(i: int) -> float:
	return clampf(fill[i] / need(i), 0.0, 1.0)

## 0..1 of the cooldown still to go (1 = just used), 0 when ready.
func cooldown_left_frac(i: int) -> float:
	return clampf(timer[i] / COOLDOWN[tier[i]], 0.0, 1.0) if state[i] == State.DORMANT else 0.0

## Dev: makes every altar ready right now.
func reset_all() -> void:
	for i in count:
		state[i] = State.READY
		fill[i] = 0.0
		timer[i] = 0.0

func tick(dt: float, players: Dictionary, waves: WaveDirector, enemies: EnemyManager, hazards: HazardManager) -> void:
	for i in count:
		match state[i]:
			State.DORMANT:
				near_id[i] = -1
				timer[i] -= dt
				if timer[i] <= 0.0:
					state[i] = State.READY
					timer[i] = 0.0
			State.SUMMONING:
				near_id[i] = _who(i, players)[0]
				timer[i] -= dt
				if timer[i] <= 0.0:
					_summon(i, players, waves, enemies)
			_:
				var w := _who(i, players)
				near_id[i] = w[0]
				var n: int = w[1]
				if n > 0:
					fill[i] += dt * (1.0 + EXTRA_PLAYER_RATE * (n - 1))
					if fill[i] >= need(i):
						_begin_summon(i, players, hazards)
				else:
					fill[i] = maxf(0.0, fill[i] - dt * DRAIN)
	if not _champs.is_empty():
		_tick_champions(dt, players, enemies, hazards)

## [nearest living player id in the ring or -1, how many are in it].
func _who(i: int, players: Dictionary) -> Array:
	var r := radius(i)
	var bd := r * r
	var who := -1
	var n := 0
	for id in players:
		var pl: PlayerState = players[id]
		if not pl.alive or pl.downed or pl.drop_left > 0.0:
			continue
		var d := pl.pos.distance_squared_to(pos[i])
		if d <= r * r:
			n += 1
			if d <= bd:
				bd = d
				who = id
	return [who, n]

func _begin_summon(i: int, players: Dictionary, hazards: HazardManager) -> void:
	fill[i] = need(i)
	state[i] = State.SUMMONING
	timer[i] = WARN
	# The elite steps out on the side away from whoever is channelling (so it walks toward them).
	var from_dir := Vector2.from_angle(float(i) * 2.399963)
	var who: int = near_id[i]
	if who >= 0 and players.has(who):
		var d: Vector2 = pos[i] - players[who].pos
		if d.length() > 0.2:
			from_dir = d.normalized()
	spawn_at[i] = pos[i] + from_dir * (SPAWN_DIST + (1.0 if tier[i] == Tier.CHAMPION else 0.0))
	if hazards != null:
		hazards.spawn_circle(spawn_at[i], SUMMON_RADIUS[tier[i]], WARN, 0.0, HazardManager.Style.DANGER, -1, HazardManager.F_MARKER)
	summon_started.emit(i, pos[i], tier[i])

func _summon(i: int, players: Dictionary, waves: WaveDirector, enemies: EnemyManager) -> void:
	var champ: bool = tier[i] == Tier.CHAMPION
	var uid := waves.spawn_altar_enemy(spawn_at[i], champ, uses[i])
	uses[i] += 1
	total_summons += 1
	state[i] = State.DORMANT
	timer[i] = COOLDOWN[tier[i]]
	fill[i] = 0.0
	if champ and uid >= 0:
		_champs[i] = {"uid": uid, "next": CH_FIRST, "step": 0}
	summoned.emit(i, pos[i], tier[i])

func _find(enemies: EnemyManager, uid: int) -> int:
	for k in enemies.count:
		if enemies.uid[k] == uid:
			return k
	return -1

func _tick_champions(dt: float, players: Dictionary, enemies: EnemyManager, hazards: HazardManager) -> void:
	for i in _champs.keys():
		var c: Dictionary = _champs[i]
		var k := _find(enemies, c.uid)
		if k < 0 or enemies.hp[k] <= 0.0:
			_champs.erase(i)
			continue
		c.next -= dt
		if c.next > 0.0 or hazards == null:
			continue
		c.next = CH_EVERY
		var dm: float = enemies.contact_damage_mult
		var t: int = enemies.type[k]
		var me: Vector2 = enemies.pos[k]
		var target := _nearest_player(me, players)
		if target == null:
			continue
		if c.step % 2 == 0:
			# Strikes: three circles one after another, each on where the target is heading.
			var lead: Vector2 = target.vel * 0.5
			for s in 3:
				var off := Vector2.from_angle(float(c.step + s) * 2.1) * (0.0 if s == 0 else 2.6)
				hazards.spawn_circle(target.pos + lead + off, CH_STRIKE_R, 1.0 + 0.4 * s, CH_STRIKE_DAMAGE * dm,
					HazardManager.Style.DANGER, t)
		else:
			# Ring slam: a circle on the champion plus six around it. Step into the band between.
			hazards.spawn_circle(me, CH_RING_R, 1.2, CH_RING_DAMAGE * dm, HazardManager.Style.DANGER, t)
			for s in 6:
				hazards.spawn_circle(me + Vector2.from_angle(TAU * s / 6.0 + float(c.step)) * 7.5, CH_RING_R * 0.8, 1.5,
					CH_RING_DAMAGE * dm, HazardManager.Style.DANGER, t)
		c.step += 1

func _nearest_player(from: Vector2, players: Dictionary) -> PlayerState:
	var best: PlayerState = null
	var bd := INF
	for id in players:
		var pl: PlayerState = players[id]
		if not pl.alive or pl.downed:
			continue
		var d := pl.pos.distance_squared_to(from)
		if d < bd:
			bd = d
			best = pl
	return best
