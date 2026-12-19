class_name AutoBot
extends RefCounted
## Phase 8 autoplay bot. Drives player 0 through the normal InputCommand path and answers every pause (level-up,
## chest, shrine / augment pick) with a picker. Two skills:
##   skilled  kites away from the crowd, sidesteps hazard telegraphs and zones, stays on the map, uses the Dash / Blink
##            tome (if it has one) to break out of a crowd, grabs chests it can afford, charge shrines, now and then an objective, picks by priority.
##   careless wanders or walks into the crowd, ignores telegraphs, picks cards at random.
## Own seeded RNG, so a (seed, skill) pair replays identically. Sim-only: no nodes.

const DECIDE_EVERY := 6          # ticks between steering decisions (10 Hz)
const DIRS := 16
const NEAR := 10.0               # enemies closer than this count for kiting
const MAX_NEAR := 56

var skilled := true
## "" = by `skilled`. "stationary": never moves or uses the ability (picks upgrades like the skilled bot); "wander": walks one
## straight line at a time straight through whatever is in the way (turns only at the map edge), picks like skilled.
## Balance probes for "the waves must force movement" (docs/DECISIONS.md, Playtest pass 2026-12-17).
var mode := ""
## Movement stats (all modes): metres walked, decision ticks spent fleeing (nearest enemy < 3.5), decision ticks total.
var distance := 0.0
var stuck_prop_s := 0.0         # ... of which with a chest, altar, shrine or objective prop within a body's reach
var stuck_s := 0.0              # seconds the wizard pushed with its input and barely moved (blocked by a prop, a tree, a wall)
var flee_ticks := 0
var decide_ticks := 0
var _last_pos := Vector2.INF
var _stuck_tick := 0
## Early-game pressure probes: hp fraction at 0:30 / 1:00 / 2:00, first time hp dropped, first time an enemy got within 3.5.
var hp_at := {}
var first_hit_at := -1.0
var first_flee_at := -1.0
var player_id := 0               # the wizard it drives (co-op: --netbot drives the local player)
var _answered_sid := -1          # resolve_own: the pending entry already answered (a network answer is not instant)
## Co-op: a direction that replaces the bot's own choice this tick (walk to a downed teammate); INF = none.
var override_dir := Vector2.INF

## Co-op: the direction wizard `id` should walk to help the nearest downed teammate (ZERO once inside the revive circle), INF when
## nobody needs help or this wizard cannot (down itself, still falling in).
static func revive_dir(id: int) -> Vector2:
	var me: PlayerState = Sim.players.get(id)
	if me == null or not me.alive or me.drop_left > 0.0:
		return Vector2.INF
	var best: PlayerState = null
	for oid in Sim.players:
		var o: PlayerState = Sim.players[oid]
		if oid != id and o.downed and o.bleed_left <= 0.0 and (best == null or o.pos.distance_squared_to(me.pos) < best.pos.distance_squared_to(me.pos)):
			best = o
	if best == null:
		return Vector2.INF
	var d := best.pos - me.pos
	return d.normalized() if d.length() > PlayerState.CONFIG.coop_revive_radius * 0.4 else Vector2.ZERO
## Co-op client: decide on an own tick counter (a client's Sim.tick follows the snapshots, not one per step).
var own_clock := false
var _own_tick := 0
var rng := RandomNumberGenerator.new()
var _dir := Vector2.ZERO
var _last_dir := Vector2.RIGHT
var _wander_left := 0.0
var _goal := Vector2.INF
var _goal_kind := ""
var _goal_until := 0.0
var _stuck_ref := Vector2.INF
var _stuck_since := 0.0
var _dash_next := false
var _blacklist: Dictionary = {}   # "kind:index" -> sim time until which it is ignored
var _obj_skip: Dictionary = {}    # objective start count -> bool (skip this one)
var _obj_seen := -1
# stats
var hp_low := 1.0
var hp_low_at := 0.0
var min_hp_by_minute: Array = []
var hp_lost_by_minute: Array = []   # HP lost (sum of per-tick drops) in each run minute, player_id's wizard
var _prev_hp := -1.0
var second_wind_at := -1.0
var picks_log: Array = []
var chests_bought := 0
var shrines_taken := 0
var curse_taken := 0
var objectives_done := 0
var boss_seen_at := -1.0
var boss_dead_at := -1.0

func _init(p_skilled: bool, seed_value: int) -> void:
	skilled = p_skilled
	rng.seed = seed_value * 7919 + (1 if p_skilled else 2)

# ------------------------------------------------------------------ per tick

## Call once per tick before Sim._physics_process.
func step() -> void:
	var pl: PlayerState = Sim.players.get(player_id)
	if pl == null or not pl.alive:
		return
	var t := Sim.run_time()
	var m := int(t / 60.0)
	while min_hp_by_minute.size() <= m:
		min_hp_by_minute.append(1.0)
	var f := pl.hp / pl.max_hp
	min_hp_by_minute[m] = minf(min_hp_by_minute[m], f)
	while hp_lost_by_minute.size() <= m:
		hp_lost_by_minute.append(0.0)
	if _prev_hp >= 0.0 and pl.hp < _prev_hp:
		hp_lost_by_minute[m] += _prev_hp - pl.hp
	_prev_hp = pl.hp
	for mark in [30, 60, 120]:
		if t >= mark and not hp_at.has(mark):
			hp_at[mark] = f
	if f < 0.999 and t > 0.0 and first_hit_at < 0.0:
		first_hit_at = t
	if f < hp_low:
		hp_low = f
		hp_low_at = t
	if pl.second_wind_left == 0 and second_wind_at < 0.0:
		second_wind_at = t
	if boss_seen_at < 0.0 and not Sim.enemies.boss_info.is_empty():
		boss_seen_at = t
	if _last_pos != Vector2.INF:
		var moved := pl.pos.distance_to(_last_pos)
		distance += moved
		var cmd: InputCommand = Sim._commands.get(player_id)
		var dticks := maxi(Sim.tick - _stuck_tick, 1)
		if cmd != null and cmd.move.length() > 0.5 and not pl.is_dashing() and moved < Sim.player_speed * pl.move_mult() * Sim.tick_dt * dticks * 0.35:
			stuck_s += Sim.tick_dt * dticks
			if Sim.map.has_props() and Sim.map._in_prop(pl.pos, PlayerState.RADIUS + 0.4):
				stuck_prop_s += Sim.tick_dt * dticks
	_stuck_tick = Sim.tick
	_last_pos = pl.pos
	_own_tick += 1
	if (_own_tick if own_clock else Sim.tick) % DECIDE_EVERY == 0:
		decide_ticks += 1
		if mode == "stationary":
			_dir = Vector2.ZERO
		elif mode == "wander":
			_decide_wander(pl)
		elif skilled:
			_decide_skilled(pl, t)
		else:
			_decide_careless(pl, t)
	Sim.submit_input(player_id, InputCommand.make(_dir if override_dir == Vector2.INF else override_dir,
		_dash_next and override_dir == Vector2.INF))
	_dash_next = false

# ------------------------------------------------------------------ stationary / wander probes

func _decide_wander(pl: PlayerState) -> void:
	_wander_left -= DECIDE_EVERY / 60.0
	if _wander_left <= 0.0 or not Sim.map.inside(pl.pos + _dir * 3.0):
		_wander_left = rng.randf_range(6.0, 12.0)
		_dir = Vector2.from_angle(rng.randf() * TAU)
		for k in 12:
			if Sim.map.inside(pl.pos + _dir * 8.0):
				break
			_dir = Vector2.from_angle(rng.randf() * TAU)
	var near := Sim.enemies.nearest(pl.pos, 3.5)
	if near >= 0:
		flee_ticks += 1
		if first_flee_at < 0.0:
			first_flee_at = Sim.run_time()

# ------------------------------------------------------------------ careless

func _decide_careless(pl: PlayerState, _t: float) -> void:
	_wander_left -= DECIDE_EVERY / 60.0
	if _wander_left <= 0.0:
		_wander_left = rng.randf_range(1.0, 3.0)
		var near := Sim.enemies.nearest(pl.pos, 25.0)
		if near >= 0 and rng.randf() < 0.55:
			_dir = (Sim.enemies.pos[near] - pl.pos).normalized()   # walks into the crowd
		else:
			_dir = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.5, 1.0)
	if not Sim.map.inside(pl.pos + _dir * 2.0):
		_dir = (Sim.map.def.spawn - pl.pos).normalized()

# ------------------------------------------------------------------ skilled

func _decide_skilled(pl: PlayerState, t: float) -> void:
	var p := pl.pos
	# nearby enemies: [pos, weight]
	var ep := PackedVector2Array()
	var ew := PackedFloat32Array()
	var en: EnemyManager = Sim.enemies
	var closest := 99.0
	var close_n := 0
	var r2 := NEAR * NEAR
	for i in en.count:
		var d2: float = en.pos[i].distance_squared_to(p)
		if d2 > r2 or en.hp[i] <= 0.0:
			continue
		if en.state[i] == EnemyManager.ST_SWARM and d2 > 36.0:
			pass
		var w := 1.0
		if en.elite[i] > 0:
			w = 2.0
		if en.defs[en.type[i]].final_boss:
			w = 3.0
		if ep.size() < MAX_NEAR:
			ep.append(en.pos[i])
			ew.append(w)
		else:
			break
		var d := sqrt(d2)
		closest = minf(closest, d)
		if d < 2.6:
			close_n += 1
	if closest < 3.5:
		flee_ticks += 1
		if first_flee_at < 0.0:
			first_flee_at = t
	# anti-stuck: a goal behind a fence or blocker that the steering cannot reach is dropped and ignored for a while
	if p.distance_to(_stuck_ref) > 0.8:
		_stuck_ref = p
		_stuck_since = t
	elif _goal != Vector2.INF and t - _stuck_since > 4.0 and not (_goal_kind in ["altar", "shrine", "hold", "stand", "obj2"] and p.distance_to(_goal) < 2.5):
		_blacklist[_goal_kind + str(_goal)] = t + 90.0
		_goal = Vector2.INF
		_stuck_since = t
	# goal selection (only while the crowd is not on top of us)
	_pick_goal(pl, t, closest, ep.size())
	var goal_dir := Vector2.ZERO
	if _goal != Vector2.INF:
		var to := _goal - p
		var gd := to.length()
		if gd < 0.8 and _goal_kind != "stand" and _goal_kind != "altar" and _goal_kind != "obj2":
			_goal = Vector2.INF
		else:
			goal_dir = to / maxf(gd, 0.001)
			if _goal_kind in ["shrine", "hold", "altar", "obj2"] and gd < 1.2 and not (_goal_kind == "obj2" and Sim.objectives.kind in [ObjectiveManager.Kind.SHARDS, ObjectiveManager.Kind.ORB]):
				goal_dir = Vector2.ZERO   # in the circle: stand
	# hazards
	var hz := _hazard_snapshot()
	var pj := _projectile_snapshot(p)
	var gem_dir := _gem_dir(p)
	# score the candidate directions (plus standing still)
	var best_s := -1.0e9
	var best_d := Vector2.ZERO
	var crowd_danger := 0.0
	for k in DIRS + 1:
		var d := Vector2.ZERO if k == DIRS else Vector2.from_angle(k * TAU / DIRS)
		var s := _score_dir(p, d, ep, ew, hz, goal_dir, closest, pj, gem_dir)
		if k < DIRS and d.dot(_last_dir) > 0.7:
			s += 0.25
		if s > best_s:
			best_s = s
			best_d = d
	if best_d != Vector2.ZERO:
		_last_dir = best_d
	_dir = best_d
	# Dash / Blink tome (Space): used to break out when the crowd is on top of us, along the escape direction chosen above
	if pl.has_ability() and pl.dash_cd_left <= 0.0 and _dir != Vector2.ZERO and closest < 1.6 and close_n >= 2:
		_dash_next = true
	crowd_danger = float(close_n)

func _score_dir(p: Vector2, d: Vector2, ep: PackedVector2Array, ew: PackedFloat32Array, hz: Array,
		goal_dir: Vector2, closest: float, pj: Array, gem_dir: Vector2) -> float:
	var q := p + d * 2.6
	var s := 0.0
	# crowd repulsion at the destination
	for i in ep.size():
		var dist := q.distance_to(ep[i])
		if dist < 7.0:
			s -= ew[i] * 1.6 / (dist * dist + 0.7)
	# map edge
	if not Sim.map.inside(q):
		s -= 40.0
	elif not Sim.map.inside(p + d * 6.0):
		s -= 3.0
	if Sim.map.in_water(q):
		s -= 0.8
	s -= _hazard_pen(q, hz, 0.9)
	if d != Vector2.ZERO:
		s -= _hazard_pen(p + d * 1.2, hz, 0.9) * 0.6
	# goal pull: stronger the calmer it is
	if goal_dir != Vector2.ZERO:
		var calm := clampf((closest - 1.5) / 5.0, 0.0, 1.0)
		s += d.dot(goal_dir) * (0.25 + 1.4 * calm)
	elif d == Vector2.ZERO:
		s -= 0.15   # standing still is the fallback, not the default
	for pr in pj:
		var seg: Vector2 = pr[1] * 1.2
		var rel: Vector2 = q - pr[0]
		var tt := clampf(rel.dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
		if rel.distance_to(seg * tt) < pr[2] + 1.0:
			s -= 5.0
	if gem_dir != Vector2.ZERO:
		s += d.dot(gem_dir) * (0.15 + 0.5 * clampf((closest - 2.0) / 6.0, 0.0, 1.0))
	return s

## [kind, pos, radius_or_halfwidth, dir, length, time_left] of every hazard that can hurt.
func _hazard_snapshot() -> Array:
	var out: Array = []
	var hm: HazardManager = Sim.hazards
	for i in hm.count:
		var f: int = hm.flags[i]
		if (f & HazardManager.F_MARKER) != 0 or (f & HazardManager.F_FIRED) != 0:
			continue
		match hm.kind[i]:
			HazardManager.Kind.CIRCLE:
				out.append([0, hm.pos[i], hm.radius[i], Vector2.ZERO, 0.0, hm.delay[i] - hm.age[i]])
			HazardManager.Kind.LINE:
				out.append([1, hm.pos[i], hm.radius[i], hm.dir[i], hm.length[i], hm.delay[i] - hm.age[i]])
			HazardManager.Kind.ZONE:
				out.append([2, hm.pos[i], hm.radius[i], Vector2.ZERO, 0.0, 99.0])
	return out

## Penalty for standing at q: > 3 means "inside a hazard".
func _hazard_pen(q: Vector2, hz: Array, margin: float) -> float:
	var pen := 0.0
	for h in hz:
		match h[0]:
			0, 2:
				var dist := q.distance_to(h[1])
				var rr: float = h[2] + 0.5 + margin
				if dist < rr:
					pen += 6.0 + (rr - dist)
			1:
				var rel: Vector2 = q - h[1]
				var along := rel.dot(h[3])
				if along > -1.0 and along < h[4] + 1.0:
					var side := absf(rel.dot(h[3].orthogonal()))
					if side < h[2] + 0.5 + margin:
						pen += 6.0
	return pen

# --------------------------------------------------------------- goals

func _blocked(key: String, t: float) -> bool:
	return _blacklist.get(key, -1.0) > t

func _pick_goal(pl: PlayerState, t: float, closest: float, near_n: int) -> void:
	if _goal != Vector2.INF and t > _goal_until:
		_blacklist[_goal_kind + str(_goal)] = t + 45.0
		_goal = Vector2.INF
	if closest < 3.5 and _goal_kind != "shrine" and not (_goal_kind == "altar" and pl.hp / pl.max_hp > 0.6 and near_n <= 14):
		# crowd on top of us: the goal waits (but a shrine we stand in is worth finishing if calm enough)
		if _goal != Vector2.INF and near_n > 14:
			_goal = Vector2.INF
		return
	# a held goal stays until reached or timed out
	if _goal != Vector2.INF:
		if _goal_kind == "shrine":
			# shrine used up -> drop it
			for i in Sim.shrines.count:
				if Sim.shrines.pos[i] == _goal and Sim.shrines.used[i] != 0:
					_goal = Vector2.INF
		if _goal_kind == "altar":
			# the altar was summoned (or is spent) / we are hurt -> drop the goal
			for i in Sim.altars.count:
				if Sim.altars.pos[i] == _goal and (Sim.altars.state[i] != AltarManager.State.READY or pl.hp / pl.max_hp < 0.5):
					_goal = Vector2.INF
		if _goal_kind == "hold" and Sim.objectives.state == ObjectiveManager.State.NONE:
			_goal = Vector2.INF
		if _goal_kind == "obj2":
			# the 2026-12-18 objectives: the target moves (the light, the next brazier, the orb), so it is re-asked every decision
			var tgt := Sim.objectives.bot_target(pl.pos, player_id)
			if tgt == Vector2.INF or pl.hp / pl.max_hp < 0.35:
				_goal = Vector2.INF
			else:
				_goal = tgt
				_goal_until = t + 10.0
		if _goal != Vector2.INF:
			return
	var p := pl.pos
	var hp_frac := pl.hp / pl.max_hp
	# food when hurt
	if hp_frac < 0.6:
		var best := Vector2.INF
		var bd := 20.0
		var pk := Sim.pickups
		for i in pk.count:
			if pk.kind[i] == PickupManager.KIND_FOOD and not _blocked("food" + str(pk.pos[i]), t):
				var d := pk.pos[i].distance_to(p)
				if d < bd:
					bd = d
					best = pk.pos[i]
		if best != Vector2.INF:
			_set_goal(best, "food", t, 15.0)
			return
	# elite chests on the ground
	var pk2 := Sim.pickups
	for i in pk2.count:
		if pk2.kind[i] == PickupManager.KIND_CHEST and pk2.pos[i].distance_to(p) < 30.0 and not _blocked("chest" + str(pk2.pos[i]), t):
			_set_goal(pk2.pos[i], "chest", t, 25.0)
			return
	# bought chests
	var cost := Sim.chests.cost()
	if Sim.gold >= cost:
		var bi := -1
		var bdd := 55.0
		for i in Sim.chests.count:
			if Sim.chests.opened[i] == 0 and not _blocked("mapchest" + str(Sim.chests.pos[i]), t):
				var d := Sim.chests.pos[i].distance_to(p)
				if d < bdd:
					bdd = d
					bi = i
		if bi >= 0:
			_set_goal(Sim.chests.pos[bi], "mapchest", t, 40.0)
			return
	# the 2026-12-18 objectives (light, rifts, orb, shards, braziers) are timed and worth more than a shrine detour
	var o2 := Sim.objectives
	if o2.state != ObjectiveManager.State.NONE and o2.kind >= ObjectiveManager.Kind.LIGHT and hp_frac > 0.5:
		if _obj_seen != o2.started_count:
			_obj_seen = o2.started_count
			_obj_skip[_obj_seen] = rng.randf() < 0.45
		if not _obj_skip.get(_obj_seen, false):
			var tgt3 := o2.bot_target(p, player_id)
			if tgt3 != Vector2.INF:
				_set_goal(tgt3, "obj2", t, 10.0)
				return
	# charge shrines (always), curse shrines (healthy and only sometimes)
	var si := -1
	var sd := 45.0
	for i in Sim.shrines.count:
		if Sim.shrines.used[i] != 0 or _blocked("shrine" + str(Sim.shrines.pos[i]), t):
			continue
		if Sim.shrines.kind[i] == ShrineManager.Kind.CURSE and (hp_frac < 0.8 or t < 420.0 or Sim.shrines.pos[i].distance_to(p) > 30.0
				or int(Sim.shrines.pos[i].x * 7.0 + Sim.shrines.pos[i].y * 3.0) % 3 != 0):
			continue
		var d2 := Sim.shrines.pos[i].distance_to(p)
		if d2 < sd:
			sd = d2
			si = i
	if si >= 0 and near_n < 30:
		_set_goal(Sim.shrines.pos[si], "shrine", t, 35.0)
		return
	# summoning altars (the only elite / chest source now): when healthy and the crowd is manageable.
	# Elite altars from the start; champion altars once the build has some punch (after 6:00 and nearly full hp).
	if hp_frac > 0.7 and near_n < 34:
		var ai := -1
		var ad := 70.0
		for i in Sim.altars.count:
			if Sim.altars.state[i] != AltarManager.State.READY or _blocked("altar" + str(Sim.altars.pos[i]), t):
				continue
			if Sim.altars.tier[i] == AltarManager.Tier.CHAMPION and (t < 360.0 or hp_frac < 0.95):
				continue
			var d3: float = Sim.altars.pos[i].distance_to(p)
			if d3 < ad:
				ad = d3
				ai = i
		if ai >= 0:
			_set_goal(Sim.altars.pos[ai], "altar", t, 40.0)
			return
	# objectives: take roughly every other one
	var o := Sim.objectives
	if o.state != ObjectiveManager.State.NONE and hp_frac > 0.5:
		if _obj_seen != o.started_count:
			_obj_seen = o.started_count
			_obj_skip[_obj_seen] = rng.randf() < 0.45
		if not _obj_skip.get(_obj_seen, false) and o.kind != ObjectiveManager.Kind.HUNT:
			if o.kind >= ObjectiveManager.Kind.LIGHT:
				var tgt2 := o.bot_target(p, player_id)
				if tgt2 != Vector2.INF:
					_set_goal(tgt2, "obj2", t, 10.0)
					return
			else:
				var kindname := "hold" if o.kind == ObjectiveManager.Kind.HOLD else "obj"
				_set_goal(o.center, kindname, t, 70.0)
				return
	# gems / coins when it is quiet
	if closest > 6.0:
		var gb := Vector2.INF
		var gd := 9.0
		for i in pk2.count:
			var kk: int = pk2.kind[i]
			if kk == PickupManager.KIND_XP or kk == PickupManager.KIND_GOLD:
				var d := pk2.pos[i].distance_to(p)
				if d < gd:
					gd = d
					gb = pk2.pos[i]
		if gb != Vector2.INF:
			_set_goal(gb, "gem", t, 6.0)

func _set_goal(g: Vector2, k: String, t: float, secs: float) -> void:
	_goal = g
	_goal_kind = k
	_goal_until = t + secs

# --------------------------------------------------------------- pauses

## Resolves everything the sim is paused on. Returns the number of decisions taken.
func resolve_pauses() -> int:
	var n := 0
	var guard := 0
	while Sim.paused_for_levelup and guard < 200:
		guard += 1
		n += 1
		var ch := Sim.current_chest()
		if not ch.is_empty():
			chests_bought += 1
			Sim.close_chest(ch["player_id"])
			continue
		var pk := Sim.current_pick()
		if not pk.is_empty():
			var idx := _pick_index_pick(pk)
			if pk["pick"] == "shrine":
				shrines_taken += 1
			else:
				objectives_done += 1
			Sim.pick_card(pk["player_id"], idx)
			continue
		var lu := Sim.current_levelup()
		if lu.is_empty():
			break
		var cards: Array = lu["cards"]
		var i := _pick_index(cards, Sim.players[lu["player_id"]])
		picks_log.append(cards[i]["name"])
		Sim.apply_card(lu["player_id"], i)
	return n

## Co-op: answers only this bot's own head (level-up, chest or pick), once per entry. Returns true if it answered.
func resolve_own() -> bool:
	var h := Sim.head_for(player_id)
	if h.is_empty() or int(h.get("sid", -2)) == _answered_sid:
		return false
	_answered_sid = int(h.get("sid", -2))
	if h.has("chest"):
		chests_bought += 1
		Sim.close_chest(player_id)
	elif h.has("pick"):
		Sim.pick_card(player_id, _pick_index_pick(h))
	elif h.has("cards") and not h["cards"].is_empty():
		var i := _pick_index(h["cards"], Sim.players[player_id])
		picks_log.append(h["cards"][i]["name"])
		Sim.apply_card(player_id, i)
	return true

func _pick_index_pick(pk: Dictionary) -> int:
	var cards: Array = pk["cards"]
	if not skilled:
		return rng.randi() % cards.size()
	if pk["pick"] == "augment":
		return 0
	var pref := ["damage", "area", "crit", "armor", "move_speed", "magnet"]
	var best := 0
	var bs := 99
	for i in cards.size():
		var r := pref.find(cards[i]["id"])
		if r >= 0 and r < bs:
			bs = r
			best = i
	return best

func _pick_index(cards: Array, pl: PlayerState) -> int:
	if not skilled:
		return rng.randi() % cards.size()
	var best := 0
	var bs := -1.0e9
	for i in cards.size():
		var s := _card_score(cards[i], pl)
		if s > bs:
			bs = s
			best = i
	return best

func _card_score(c: Dictionary, pl: PlayerState) -> float:
	match c["type"]:
		"fusion":
			return 1000.0
		"evolution":
			# a skilled player holds an evolution back while its spell is half of a fusion pair he is building (2026-12-18 pacing pass)
			var ed: SpellDef = Sim.spell_def(c["id"])
			if ed != null:
				for other in pl.spells:
					if other.def.id != ed.evolves_from and Sim.fusion_for(ed.evolves_from, other.def.id) != null:
						return 20.0
			return 1000.0
		"spell_level":
			var s := 60.0 + float(c.get("gain", 1)) * 3.0
			var sp := pl.find_spell(c["id"])
			if sp != null and sp.level >= 6:
				s += 6.0
			if sp != null:   # a skilled player levels a fusion pair first
				for other in pl.spells:
					if other != sp and Sim.fusion_for(sp.def.id, other.def.id) != null:
						s += 8.0
						break
			return s
		"spell_new":
			var n := pl.spells.size()
			var base_score := 66.0 if n < 3 else (40.0 if n < 4 else 0.0)
			if base_score > 0.0:   # a skilled player aims at a fusion: a new spell that pairs with one already held is worth more
				for sp in pl.spells:
					if Sim.fusion_for(sp.def.id, c["id"]) != null:
						return base_score + 30.0
			return base_score
		"boost":   # endless basic boosts: only ever on offer when nothing else fills the slot
			return {"damage": 14.0, "max_hp": 12.0, "armor": 11.0, "regen": 10.0, "move_speed": 9.0, "magnet": 8.0}.get(String(c["stat"]), 5.0)
		"stat":
			var id: String = c["id"]
			var base: float = {"damage": 52.0, "cooldown": 44.0, "projectiles": 44.0, "area": 42.0, "crit": 38.0, "max_hp": 38.0,
				"armor": 36.0, "regen": 34.0, "duration": 34.0, "move_speed": 30.0, "magnet": 26.0, "xp": 28.0,
				"luck": 24.0, "curse": -50.0, "dodge": 40.0, "blink": 31.0, "dash": 29.0, "pinwheel": 27.0,
				"alarm_bell": 25.0}.get(id, 20.0)
			base *= 1.0 + 0.1 * float(c.get("mult", 1.0) - 1.0)
			return base
	return 0.0

# --------------------------------------------------------------- report

func build_text(pl: PlayerState) -> String:
	var sp: Array = []
	for s in pl.spells:
		var tag := ""
		if s.def.is_fusion():
			tag = "[F]"
		elif s.def.evolves_from != "":
			tag = "[E]"
		sp.append("%s%s%d%s" % [s.def.id, tag, s.level, ("+" + "+".join(s.augments)) if not s.augments.is_empty() else ""])
	var tomes: Array = []
	for k in pl.stat_levels:
		if pl.stat_levels[k] > 0:
			tomes.append("%s%d" % [k, pl.stat_levels[k]])
	return "spells=[%s] tomes=[%s] shrine_buffs=%d" % [",".join(sp), ",".join(tomes), pl.shrines_used]

## Hostile shots near the player: [pos, vel, radius].
func _projectile_snapshot(p: Vector2) -> Array:
	var out: Array = []
	var m: EnemyProjectileManager = Sim.enemy_projectiles
	for i in m.count:
		if m.pos[i].distance_squared_to(p) < 196.0:
			out.append([m.pos[i], m.vel[i], m.radius[i]])
	return out

## Unit direction toward the centroid of nearby gems and coins (ZERO if none).
func _gem_dir(p: Vector2) -> Vector2:
	var pk := Sim.pickups
	var sum := Vector2.ZERO
	var n := 0
	for i in pk.count:
		var kk: int = pk.kind[i]
		if (kk == PickupManager.KIND_XP or kk == PickupManager.KIND_GOLD) and pk.pos[i].distance_squared_to(p) < 144.0:
			sum += pk.pos[i]
			n += 1
			if n >= 40:
				break
	if n == 0:
		return Vector2.ZERO
	var to := sum / n - p
	return to.normalized() if to.length() > 0.5 else Vector2.ZERO
