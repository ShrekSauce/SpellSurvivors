class_name WaveDirector
extends RefCounted
## Spawn Director v2: drives enemy spawning from a per-minute WaveTable (content/wave_table.gd).
## Every row.interval: alive < quota -> spawn groups until the quota is met; otherwise one group of
## each listed type (unless alive is already well above the quota). Events (encircle ring, swarm line,
## elite ambush) and the boss are scheduled from the rows. Everything random comes from the sim's
## seeded wave stream, so the spawn sequence is reproducible.

## Emitted when an encircle ring is about to spawn (UI shows a warning).
signal encircle_warning(seconds: float)
signal encircle_spawned(count_per_player: int)
## A swarm line was released: `count` fast members sweeping along `dir` (sim space).
signal swarm_spawned(count: int, dir: Vector2)
## Any scheduled row event or the boss fired (WaveRow.Event value, or EV_BOSS). For dev tools.
signal event_fired(kind: int)
## The run passed its target time with the King alive: unkillable hunters start to spawn.
signal final_pressure_started
## A shade (final-pressure hunter) appeared (position).
signal shade_spawned(pos: Vector2)

const EV_BOSS := 100
const SPAWN_CLEARANCE := 0.8
const ROW_LEAD := 6.0          # rows are queued this many seconds before they start (encircle warning lead)
const MODS_AFTER := 720.0      # elites roll a second modifier after 12:00
const TOTEM_SPREAD := 4.5      # totems stand this far from the ambush pack

var enabled := true
## Endless mode (Sim._enter_endless): minutes past the final boss scale the waves (WaveConfig.endless_*), the boss comes back every
## so often, stronger each time, and a ring or a swarm line breaks in now and then. -1 = not endless.
var endless_t0 := -1.0
var endless_boss_n := 0
var _endless_boss_at := 0.0
var _endless_event_at := 0.0
var _endless_event_n := 0
## True once the run is past its target time with the boss alive (set by Sim via begin_final_pressure).
var final_pressure := false
var shades := 0
## Curse tome: 0 = none. Enemies get +HP (x(1+curse)) and +speed (x(1+curse/2)), and the quota grows by x(1+curse).
var curse := 0.0
var elapsed := 0.0
## Seconds until the pending encircle ring spawns (> 0 while the warning shows), else 0.
var encircle_warn_left := 0.0
var legacy := false
var map: MapCollision   # set by Sim: spawns land inside the boundary and clear of blockers
## While true, scheduled swarm lines and elite ambushes wait (a team objective is running); they fire when it ends.
var hold_events := false
## Players in the run when it started (CoopScaling table index); set by Sim. 1 = solo, no scaling.
var coop_n := 1
## The map's own final boss (MapDef.boss), spawned where the table schedules its boss; null = the table's boss.
var boss_override: EnemyDef

var _players: Dictionary = {}   # the player dict of the latest tick (boss add waves spawn from the phase signal)
var _boss_add_t := 0.0
## The team's damage rate on everything, smoothed over WaveConfig.dps_ema_s (sampled once a second): what elites and bosses are sized from.
var team_dps := 0.0
var crowd_adapt := 1.0   # extra HP multiplier on new ordinary chasers (EnemyManager applies it), steered by the crowd controller
var _dps_t := 0.0
var _cfg: WaveConfig
var _table: WaveTable
var _rng: SimRng
var _enemies: EnemyManager
var _arena_half: float
var _spawn_timer := 0.0
var _next_row := 0
var _pending: Array = []       # scheduled events: {at, kind, row}
var _ring_count := 0
var _force_encircle := false
var _ids := {}                 # EnemyDef -> sim type id
var _shade_timer := 0.0
var _weights := PackedFloat32Array()

func _init(config: WaveConfig, rng: SimRng, enemies: EnemyManager, arena_half: float, p_legacy := false) -> void:
	legacy = p_legacy
	_arena_half = arena_half
	_cfg = config
	_table = config.table
	_rng = rng
	_enemies = enemies
	for i in config.enemy_types.size():
		_ids[config.enemy_types[i]] = i

func tick(dt: float, players: Dictionary) -> void:
	_players = players
	if not enabled:
		return
	elapsed += dt
	_dps_t += dt
	if _dps_t >= 1.0:
		_dps_t -= 1.0
		var d := 0.0
		for id in _enemies.stats:
			d += _enemies.stats[id].recent_dps()
		team_dps = d if team_dps <= 0.0 else lerpf(team_dps, d, 1.0 - exp(-1.0 / _cfg.dps_ema_s))
		_steer_crowd()
		# While a boss lives its add waves and the thinned crowd come at the ordinary HP curve: the fight is about the boss, not about a swarm of
		# 4x-HP brutes (the first confirmation runs died to the adds, 160 hit points from the Sexton itself against 700 from the crowd).
		_enemies.crowd_adapt = 1.0 if _enemies.bf_uid >= 0 else crowd_adapt * (1.0 + _cfg.hp_growth_late_per_min * maxf(0.0, elapsed / 60.0 - _cfg.hp_growth_late_from))
	if not legacy:
		var em := endless_min()
		_enemies.coop_damage = lerpf(1.0, CoopScaling.damage(coop_n), clampf(elapsed / _cfg.coop_damage_ramp_s, 0.0, 1.0))
		_enemies.contact_damage_mult = _cfg.enemy_damage_scale * _enemies.coop_damage * (1.0 + _cfg.damage_growth_per_min * elapsed / 60.0) * (1.0 + _cfg.endless_damage_per_min * em)
		var base_sp := _cfg.speed_mult(elapsed) * (1.0 + curse * 0.5)
		_enemies.speed_mult = base_sp if em <= 0.0 else maxf(base_sp, minf(base_sp * (1.0 + _cfg.endless_speed_per_min * em), _cfg.endless_speed_cap))
	_enqueue_rows()
	_fire_pending(players)
	if final_pressure:
		_tick_shades(dt, players)
	_tick_encircle_warning(dt, players)
	_tick_boss_adds(dt, players)
	if endless_t0 >= 0.0:
		_tick_endless(players)
	var row := _table.row_at(elapsed)
	var interval := maxf(row.interval, 0.05)
	if endless_t0 >= 0.0:
		interval /= 1.0 + 0.5 * _cfg.endless_spawn_per_min * endless_min()
	if coop_n > 1:
		interval /= _count_ratio()
	_spawn_timer += dt
	var guard := 0
	while _spawn_timer >= interval and guard < 4:
		_spawn_timer -= interval
		guard += 1
		_interval_tick(row, players)
	_spawn_timer = minf(_spawn_timer, interval)

## One spawn tick of the table rule.
func _interval_tick(row: WaveRow, players: Dictionary) -> void:
	var room := _cfg.max_alive - _enemies.count
	var quota := roundi(_table.minimum_at(elapsed) * _cfg.quota_scale * (1.0 + curse) * _count_ratio())
	if endless_t0 >= 0.0:
		quota = maxi(quota, mini(roundi(quota * (1.0 + _cfg.endless_spawn_per_min * endless_min())), _cfg.endless_quota_cap))
	if not _enemies.boss_info.is_empty():
		quota = roundi(quota * _cfg.boss_quota_mult)   # the boss is the fight: a smaller ordinary crowd, plus the add waves below
	var n_alive := _enemies.count
	if room > 0:
		if n_alive < quota:
			var groups := 0
			while n_alive < quota and room > 0 and groups < _cfg.fill_groups_max:
				var n := mini(_group_size(row), room)
				var tid := _pick_type(row)
				n = mini(n, _cfg.enemy_types[tid].group_limit)
				if not _spawn_in_ring(tid, 0, players, n):
					break
				n_alive += n
				room -= n
				groups += 1
		elif n_alive < quota * _cfg.trickle_ceiling:
			for t in _unlocked(row):
				if room <= 0:
					break
				if not _cfg.enemy_types[t].trickle:
					continue   # the big specials (centipede, broodmother) only arrive through the weighted fill
				var n := mini(mini(_group_size(row), room), _cfg.enemy_types[t].group_limit)
				if _spawn_in_ring(t, 0, players, n):
					room -= n
		if room > 0 and row.elite_chance > 0.0 and _rng.randf() < row.elite_chance:
			var et := _pick_elite_type(row)
			if et >= 0:
				_spawn_in_ring(et, 1, players)

func _group_size(row: WaveRow) -> int:
	return _rng.randi_range(row.group_min, maxi(row.group_min, row.group_max))

func _unlocked(row: WaveRow) -> Array:
	var into := elapsed - _table.row_index(elapsed) * 60.0
	var out: Array = []
	for i in row.types.size():
		if row.weights[i] > 0.0 and (i >= row.type_delays.size() or into >= row.type_delays[i]):
			out.append(_ids[row.types[i]])
	return out

## Weighted pick among the row's unlocked types (ring_only: only types allowed in encircle rings).
func _pick_type(row: WaveRow, ring_only := false) -> int:
	var into := elapsed - _table.row_index(elapsed) * 60.0
	_weights.resize(row.types.size())
	var total := 0.0
	for i in row.types.size():
		var w := row.weights[i]
		if i < row.type_delays.size() and into < row.type_delays[i]:
			w = 0.0
		if ring_only and not row.types[i].in_ring:
			w = 0.0
		_weights[i] = w
		total += w
	if total <= 0.0:
		return _ids[row.types[0]]
	var roll := _rng.randf() * total
	for i in _weights.size():
		roll -= _weights[i]
		if roll <= 0.0:
			return _ids[row.types[i]]
	return _ids[row.types[row.types.size() - 1]]

func _pick_elite_type(row: WaveRow) -> int:
	var ok: Array = []
	for t in _unlocked(row):
		if t >= _cfg.elite_min_type and _cfg.enemy_types[t].can_be_elite:
			ok.append(t)
	return _rng.pick(ok) if not ok.is_empty() else -1

# ---- scheduled events ------------------------------------------------------------------------

func _enqueue_rows() -> void:
	while _next_row < _table.rows.size() and elapsed >= _next_row * 60.0 - ROW_LEAD:
		var row := _table.rows[_next_row]
		var start := _next_row * 60.0
		if row.event != WaveRow.Event.NONE:
			var at := start + row.event_time
			if row.event == WaveRow.Event.ENCIRCLE:
				at -= _cfg.encircle_warn # the ring lands at event_time, after the warning
			_pending.append({"at": at, "kind": row.event, "row": row})
		if row.boss != null:
			_pending.append({"at": start + row.boss_time, "kind": EV_BOSS, "row": row})
		_next_row += 1

func _fire_pending(players: Dictionary) -> void:
	var i := 0
	while i < _pending.size():
		var ev: Dictionary = _pending[i]
		if elapsed < ev["at"]:
			i += 1
			continue
		var done := true
		var row: WaveRow = ev["row"]
		if hold_events and (ev["kind"] == WaveRow.Event.SWARM_LINE or ev["kind"] == WaveRow.Event.ELITE_AMBUSH):
			i += 1
			continue
		match ev["kind"]:
			WaveRow.Event.ENCIRCLE:
				_ring_count = row.event_count if row.event_count > 0 else _cfg.encircle_default_count
				_start_encircle_warning()
			WaveRow.Event.SWARM_LINE:
				done = _spawn_swarm(row, players)
			WaveRow.Event.ELITE_AMBUSH:
				done = _spawn_ambush(row, players)
			EV_BOSS:
				done = _spawn_boss(_ids[boss_override if boss_override != null else row.boss], players)
		if done:
			event_fired.emit(ev["kind"])
			_pending.remove_at(i)
		else:
			i += 1 # nowhere valid to spawn this tick: retry next tick

## True if a scheduled swarm / ambush / ring / boss falls within [t - before, t + after] (seconds of run time). Team
## objectives only start in a quiet window. Reads the table, so it also sees events that are not queued yet.
func event_near(t: float, before: float, after: float) -> bool:
	var r0 := maxi(0, int(t / 60.0) - 1)
	for r in range(r0, mini(_table.rows.size(), r0 + 4)):
		var row := _table.rows[r]
		var start := r * 60.0
		if row.event != WaveRow.Event.NONE:
			var at := start + row.event_time
			if row.event == WaveRow.Event.ENCIRCLE:
				at -= _cfg.encircle_warn
			if at >= t - before and at <= t + after:
				return true
		if row.boss != null:
			var at := start + row.boss_time
			if at >= t - before and at <= t + after:
				return true
	return encircle_warn_left > 0.0

## Team-objective spawner: a group of `n` ordinary enemies on a ring of radius `ring_r` around `center`, heading for
## `center`. `lured` marks them to walk to the defend-objective crystal. Returns how many spawned (0 if no valid spot
## or the alive cap is reached).
func spawn_objective_group(center: Vector2, ring_r: float, n: int, lured: bool) -> int:
	var room := _cfg.max_alive - _enemies.count
	n = mini(n, room)
	if n <= 0:
		return 0
	var row := _table.row_at(elapsed)
	var p := Vector2.INF
	for attempt in 12:
		var q := center + Vector2.from_angle(_rng.randf() * TAU) * (ring_r + _rng.randf_range(-2.0, 2.0))
		if map == null or map.spawn_ok(q, SPAWN_CLEARANCE):
			p = q
			break
	if p == Vector2.INF:
		return 0
	var tid := _pick_type(row, true)
	n = mini(n, _cfg.enemy_types[tid].group_limit)
	var heading := (center - p).angle()
	var hp_mult := _hp_mult()
	for k in n:
		var q := p
		if k > 0:
			for attempt in 4:
				var c := p + _rng.unit_circle() * _rng.randf_range(0.3, _cfg.group_spread)
				if map == null or map.spawn_ok(c, SPAWN_CLEARANCE):
					q = c
					break
		var i := _enemies.spawn(tid, q, 0, hp_mult, false, heading)
		if lured:
			_enemies.lure[i] = 1
	return n

## An objective Totem at `p` (the existing static ring-shooting totem). Returns its enemy index, or -1.
func spawn_totem(p: Vector2) -> int:
	var totem_id: int = _ids.get(_totem_def(), -1)
	if totem_id < 0 or _enemies.count >= _cfg.max_alive:
		return -1
	return _enemies.spawn(totem_id, p, 0, _hp_mult())

## Dev helper: jump the director to run time `t` (the current row's later events still happen).
func skip_to(t: float) -> void:
	elapsed = t
	_spawn_timer = 0.0
	_pending.clear()
	_next_row = _table.row_index(t)
	_enqueue_rows()
	_pending = _pending.filter(func(e): return e["at"] >= t)

## Dev: start an encircle ring now (warning first, then the ring).
func force_encircle() -> void:
	_force_encircle = true

## Dev: release a swarm line right away.
func force_swarm() -> void:
	_pending.append({"at": 0.0, "kind": WaveRow.Event.SWARM_LINE, "row": WaveRow.new()})

func _start_encircle_warning() -> void:
	encircle_warn_left = _cfg.encircle_warn
	encircle_warning.emit(_cfg.encircle_warn)

func _tick_encircle_warning(dt: float, players: Dictionary) -> void:
	if _force_encircle and encircle_warn_left <= 0.0:
		_force_encircle = false
		if _ring_count <= 0:
			_ring_count = _cfg.encircle_default_count
		_start_encircle_warning()
	if encircle_warn_left > 0.0:
		encircle_warn_left -= dt
		if encircle_warn_left <= 0.0:
			encircle_warn_left = 0.0
			_spawn_encircle(players)

## A full ring of N enemies around every living player, just on-screen, closing in.
func _spawn_encircle(players: Dictionary) -> void:
	var n := _ring_count
	var hp_mult := _hp_mult()
	var row := _table.row_at(elapsed)
	for id in players:
		var pl: PlayerState = players[id]
		if not pl.alive:
			continue
		var phase := _rng.randf() * TAU
		for k in n:
			if _enemies.count >= _cfg.max_alive:
				break
			var a := phase + TAU * k / n
			var j := _rng.randf_range(-_cfg.encircle_radius_jitter, _cfg.encircle_radius_jitter)
			var off := Vector2(cos(a) * (_cfg.encircle_radius + j), sin(a) * (_cfg.encircle_radius_z + j))
			var tid := _pick_type(row, true)
			_enemies.spawn(tid, pl.pos + off, 0, hp_mult, _roll_flank(tid))
	encircle_spawned.emit(n)

## A line of fast weak enemies that sweeps across the screen past a player, then despawns.
## Sim-side behaviour (EnemyManager.ST_SWARM); reuses an existing enemy def's model.
func _spawn_swarm(row: WaveRow, players: Dictionary) -> bool:
	var target := _random_alive(players)
	if target == null:
		return false
	var tid: int = _ids.get(row.event_type, 0) if row.event_type else 0
	var count := mini(row.event_count if row.event_count > 0 else _cfg.swarm_default_count,
		_cfg.max_alive - _enemies.count)
	if count <= 0:
		return true
	var half_len := (count - 1) * _cfg.swarm_spacing * 0.5
	var speed := _enemies.defs[tid].speed * _cfg.swarm_speed_mult
	var travel := _cfg.swarm_start_dist + _cfg.swarm_exit_dist
	var limit := _arena_half - 1.0
	var d := Vector2.RIGHT
	var start := target.pos
	for attempt in 12:
		d = Vector2.from_angle(_rng.randf() * TAU)
		start = target.pos - d * _cfg.swarm_start_dist
		var half_vec := d.orthogonal() * half_len
		var ok := true
		for e in [start, start + half_vec, start - half_vec]:
			if absf(e.x) > limit or absf(e.y) > limit:
				ok = false
		if ok:
			break
	var perp := d.orthogonal()
	var hp_mult := _hp_mult()
	for k in count:
		var p := start + perp * (k * _cfg.swarm_spacing - half_len) + d * _rng.randf_range(-0.35, 0.35)
		var i := _enemies.spawn(tid, p, 0, hp_mult, false, d.angle())
		_enemies.state[i] = EnemyManager.ST_SWARM
		_enemies.dir[i] = d * speed
		_enemies.timer[i] = travel / speed
	swarm_spawned.emit(count, d)
	return true

## A tight pack of elites arriving together from one side.
func _spawn_ambush(row: WaveRow, players: Dictionary) -> bool:
	var target := _random_alive(players)
	if target == null:
		return false
	var p := _ring_point(target)
	if p == Vector2.INF:
		return false
	var n := row.event_count if row.event_count > 0 else _cfg.ambush_default_count
	n = roundi(n * CoopScaling.spawn(coop_n))
	var hp_mult := _hp_mult(1)
	for k in n:
		var tid := _pick_elite_type(row)
		if tid < 0 or _enemies.count >= _cfg.max_alive:
			break
		var q := p
		if k > 0:
			for attempt in 4:
				var c := p + _rng.unit_circle() * _rng.randf_range(1.0, _cfg.group_spread + 1.0)
				if map == null or map.spawn_ok(c, SPAWN_CLEARANCE):
					q = c
					break
		var ei := _enemies.spawn(tid, q, 1, _elite_floor(tid, hp_mult, _cfg.elite_ttk_s), _roll_flank(tid), (target.pos - p).angle())
		_decorate(ei, 1)
	var totem_id: int = _ids.get(_totem_def(), -1)
	for k in row.event_totems:
		if totem_id < 0 or _enemies.count >= _cfg.max_alive:
			break
		var q := p
		for attempt in 6:
			var c := p + _rng.unit_circle() * _rng.randf_range(2.0, TOTEM_SPREAD)
			if map == null or map.spawn_ok(c, SPAWN_CLEARANCE):
				q = c
				break
		_enemies.spawn(totem_id, q, 0, _hp_mult())
	return true

## The totem def (the first enemy type with the TOTEM behaviour), or null.
func _totem_def() -> EnemyDef:
	for d in _cfg.enemy_types:
		if d.behavior == EnemyDef.Behavior.TOTEM:
			return d
	return null

## Elite spawns roll their modifiers (1; 2 after 12:00) from the wave stream, so a seed reproduces them.
func _decorate(i: int, kind: int) -> void:
	if kind == 1:
		_enemies.roll_mods(i, _rng, 2 if elapsed >= MODS_AFTER else 1)

## Altar summons (AltarManager): one elite (random modifier, two after 12:00) or a champion (two modifiers, much more HP)
## at `at`, from the current minute's elite-eligible types. Each earlier use of the altar adds ALTAR_USE_HP. Returns the
## enemy's uid, or -1 when nothing could be spawned. Elite HP uses the co-op elite row like the old automatic elites.
const CHAMPION_HP := 3.0       # champion HP on top of the elite multiplier
const CHAMPION_MODS := 2
func spawn_altar_enemy(at: Vector2, champion: bool, uses: int) -> int:
	var row := _table.row_at(elapsed)
	var tid := _pick_elite_type(row)
	if tid < 0:
		for t in _unlocked(row):
			if _cfg.enemy_types[t].can_be_elite:
				tid = t
				break
	if tid < 0 or _enemies.count >= _cfg.max_alive + 20:
		return -1
	# A champion's stock x3 only stands in while nobody has shown what the team deals: after that its hit points follow the damage (a x3 stock
	# made champions last two minutes against a team that kills elites in ten seconds).
	var hp_mult := _hp_mult(1) * (1.0 + AltarManager.USE_HP_GROWTH * uses) * (CHAMPION_HP if champion and team_dps <= 0.0 else 1.0)
	hp_mult = _elite_floor(tid, hp_mult, _cfg.champion_ttk_s if champion else _cfg.elite_ttk_s)   # a team that kills a stock elite in a second gets one it needs ~elite_ttk_s for
	var i := _enemies.spawn(tid, at, 1, hp_mult, false)
	_enemies.roll_mods(i, _rng, CHAMPION_MODS if champion else (2 if elapsed >= MODS_AFTER else 1))
	if champion:
		_enemies.mods[i] |= EnemyManager.MOD_CHAMPION
	return _enemies.uid[i]

func _random_alive(players: Dictionary) -> PlayerState:
	var alive: Array = []
	for id in players:
		if players[id].alive:
			alive.append(players[id])
	return _rng.pick(alive)

## `origin + off`, pulled toward `origin` in steps until it is a valid spawn point; INF if none.
func _valid_point(origin: Vector2, off: Vector2) -> Vector2:
	if map == null:
		return origin + off
	for k in 6:
		var p := origin + off * (1.0 - k * 0.16)
		if map.spawn_ok(p, SPAWN_CLEARANCE):
			return p
	return Vector2.INF

func _roll_flank(type_id: int) -> bool:
	if legacy:
		return false
	var d := _cfg.enemy_types[type_id]
	if d.steer != EnemyDef.Steer.INTERCEPT:
		return false
	if d.intercept_ratio >= 1.0:
		return true
	return _rng.randf() < d.intercept_ratio

## Dev/stress helper: scatters n enemies (normal mix) in an annulus around `center`.
func spawn_burst(n: int, center: Vector2, r_min: float, r_max: float) -> void:
	var row := _table.row_at(elapsed)
	for i in n:
		var tid := _pick_type(row)
		for attempt in 12:
			var r := sqrt(_rng.randf_range(r_min * r_min, r_max * r_max))
			var p := center + _rng.unit_circle() * r
			if map == null or map.spawn_ok(p, SPAWN_CLEARANCE):
				_enemies.spawn(tid, p, 0, _hp_mult(), _roll_flank(tid))
				break

## Once a second: nudge `crowd_adapt` toward the HP at which the living crowd is `crowd_life_s` seconds of the team's damage.
func _steer_crowd() -> void:
	if legacy or elapsed < _cfg.crowd_from_min * 60.0 or _enemies.bf_uid >= 0:
		return
	var have := _enemies.ordinary_hp_total()
	var want := team_dps * _cfg.crowd_life_s
	if have < 1.0 or want <= 0.0:
		return
	var f := clampf(want / have, 1.0 - _cfg.crowd_step, 1.0 + _cfg.crowd_step)
	crowd_adapt = clampf(crowd_adapt * f, 1.0, _cfg.crowd_adapt_max)

## An elite spawned at `hp_mult` gets the hit points the team needs `ttk` seconds of its damage rate for: never fewer than the stock elite
## has, never more than `elite_hp_cap` times that (the co-op elite row alone would already make it last two minutes with two wizards).
func _elite_floor(tid: int, hp_mult: float, ttk: float) -> float:
	var def := _cfg.enemy_types[tid]
	var base_hp := def.max_hp * def.elite_hp_mult * hp_mult
	var want := team_dps * _cfg.elite_dps_share * CoopScaling.elite_focus(coop_n) * ttk
	if want <= 0.0:
		return hp_mult
	if want > base_hp:
		return hp_mult * want / base_hp
	var solo := def.max_hp * def.elite_hp_mult * (hp_mult / CoopScaling.elite_hp(coop_n))   # the stock elite without the co-op row
	return maxf(hp_mult * minf(1.0, want * _cfg.elite_hp_cap / base_hp), hp_mult * solo / base_hp)

## kind: 0 normal, 1 elite, 2 boss (picks the co-op HP row). Solo (coop_n 1) multiplies by exactly 1.0.
func _hp_mult(kind := 0) -> float:
	var m := elapsed / 60.0
	var base := (1.0 + _cfg.hp_growth_per_min * m) * (1.0 + curse) * (1.0 + _cfg.endless_hp_per_min * endless_min())
	if coop_n <= 1:
		return base
	match kind:
		2:
			return base * CoopScaling.boss_hp(coop_n)
		1:
			return base * CoopScaling.elite_hp(coop_n)
	# Ordinary enemies: when the quota is capped, the count we could not add comes back as HP.
	return base * CoopScaling.hp(coop_n) * CoopScaling.spawn(coop_n) / _count_ratio()

## The HP multiplier a spawn of `kind` gets right now (minute growth, curse, co-op row); map events use it for the treasure goblin.
func scaled_hp(kind := 0) -> float:
	return _hp_mult(kind)

## Quota / spawn-rate factor for the current minute (1.0 solo; less than the table value near the enemy cap).
func _count_ratio() -> float:
	if coop_n <= 1:
		return 1.0
	return CoopScaling.count_ratio(coop_n, roundi(_table.minimum_at(elapsed) * (1.0 + curse)))

## A valid point on the spawn ring around `target` (ahead of a moving player some of the time), or
## Vector2.INF. Points outside the map boundary or inside a blocker are re-rolled, never clamped.
func _ring_point(target: PlayerState, r_min := -1.0, r_max := -1.0) -> Vector2:
	var limit := _arena_half - 0.5
	# Spawn ahead of a moving player: some spawns are forced into a cone around the
	# player's recent average move direction. Standing still (or legacy) stays uniform.
	var bias_dir := Vector2.ZERO
	if not legacy and target.move_avg.length() >= _cfg.bias_min_speed:
		bias_dir = target.move_avg.normalized()
	var biased := bias_dir != Vector2.ZERO and _rng.randf() < _cfg.bias_share * (1.0 if legacy else clampf(elapsed / _cfg.bias_ramp_seconds, 0.0, 1.0))
	var cone := deg_to_rad(_cfg.bias_cone_deg)
	for attempt in 16:
		var r := _rng.randf_range(_cfg.ring_min if r_min < 0.0 else r_min, _cfg.ring_max if r_max < 0.0 else r_max)
		var ang := _rng.randf() * TAU
		if biased and attempt < 4: # near an arena edge the cone may be out of bounds: fall back to uniform
			ang = bias_dir.angle() + _rng.randf_range(-cone, cone)
		var p := target.pos + Vector2.from_angle(ang) * r
		var ok := map.spawn_ok(p, SPAWN_CLEARANCE) if map else (absf(p.x) <= limit and absf(p.y) <= limit)
		if ok:
			return p
	return Vector2.INF

## Boss: on the map's fixed arena (MapDef.boss_arena, big maps) - it then walks toward the players like any enemy - else on
## the usual ring around a player.
func _spawn_boss(type_id: int, players: Dictionary, hp_extra := 1.0) -> bool:
	if map == null or map.def.boss_arena.z <= 0.0:
		return _spawn_in_ring(type_id, 2, players, 1, hp_extra)
	var target := _random_alive(players)
	if target == null:
		return false
	var a := map.def.boss_arena
	_enemies.boss_plan = _boss_plan(hp_extra)
	_spawn_group(type_id, 2, Vector2(a.x, a.y), target.pos, 1, 1.0)
	return true

## What the enemy manager needs to size a boss fight: the target seconds per phase, the minimum phase length, and a first guess at the team's
## damage rate on the boss (its recent damage rate on everything x boss_dps_share). `extra` scales the hit points (endless returns).
func _boss_plan(extra: float) -> Dictionary:
	var dps := team_dps
	var endless_return := endless_t0 >= 0.0
	return {"phase_secs": _cfg.endless_boss_phase_secs if endless_return else _cfg.boss_phase_secs,
		"min_secs": _cfg.endless_boss_min_s if endless_return else _cfg.boss_phase_min_s,
		"prior_dps": dps * _cfg.boss_dps_share, "extra": extra, "floor_mult": CoopScaling.boss_hp(coop_n)}

## The boss is alive: every few seconds a wave of melee enemies comes in from a ring nearer than the ordinary one (so it reaches the
## team), more often in later phases. A phase change sends a bigger one (`on_boss_phase`).
func _tick_boss_adds(dt: float, players: Dictionary) -> void:
	var bi := _enemies.boss_info
	if bi.is_empty():
		_boss_add_t = _cfg.boss_add_every * 0.5
		return
	_boss_add_t -= dt
	if _boss_add_t > 0.0:
		return
	_boss_add_t = maxf(_cfg.boss_add_every - _cfg.boss_add_faster * int(bi.get("phase", 0)), 6.0)
	_spawn_boss_adds(players, 1.0)

func on_boss_phase(_phase: int, _pos: Vector2) -> void:
	_boss_add_t = maxf(_cfg.boss_add_every - _cfg.boss_add_faster * _phase, 6.0) + _cfg.boss_roar_s
	_spawn_boss_adds(_players, 1.6)

func _spawn_boss_adds(players: Dictionary, mult: float) -> void:
	var n := roundi(_cfg.boss_add_count * mult * CoopScaling.spawn(coop_n))
	var row := _table.row_at(elapsed)
	var hp_mult := _hp_mult()
	while n > 0 and _enemies.count < _cfg.max_alive:
		var target := _random_alive(players)
		if target == null:
			return
		var tid := _pick_type(row, true)
		var g := mini(mini(n, _rng.randi_range(3, 5)), _cfg.enemy_types[tid].group_limit)
		var p := _ring_point(target, _cfg.boss_add_ring_min, _cfg.boss_add_ring_max)
		if p == Vector2.INF:
			return
		_spawn_group(tid, 0, p, target.pos, g, hp_mult)
		n -= g

## Spawns a group of `group` enemies at a ring point around a random living player.
## kind: 0 normal, 1 elite, 2 boss.
func _spawn_in_ring(type_id: int, kind: int, players: Dictionary, group := 1, hp_extra := 1.0) -> bool:
	var target := _random_alive(players)
	if target == null:
		return false
	var hp_mult := _hp_mult(kind) * hp_extra
	var p := _ring_point(target)
	if p == Vector2.INF:
		return false
	if kind == 2:
		_enemies.boss_plan = _boss_plan(hp_extra)
		hp_mult = 1.0
	_spawn_group(type_id, kind, p, target.pos, group, hp_mult)
	return true

## `n` enemies of one type scattered around `p`, sharing an initial heading toward `toward`.
func _spawn_group(type_id: int, kind: int, p: Vector2, toward: Vector2, n: int, hp_mult: float) -> void:
	var heading := (toward - p).angle() + _rng.randf_range(-0.25, 0.25)
	for k in n:
		var q := p
		if k > 0:
			for attempt in 4:
				var c := p + _rng.unit_circle() * _rng.randf_range(0.3, _cfg.group_spread)
				if map == null or map.spawn_ok(c, SPAWN_CLEARANCE):
					q = c
					break
		var si := _enemies.spawn(type_id, q, kind, hp_mult, _roll_flank(type_id), heading)
		_decorate(si, kind)

## Run start: the crowd already on screen before the wizard drops in (see WaveConfig.opening_groups).
func opening(center: Vector2) -> void:
	var a0 := _rng.randf() * TAU
	var spec := _cfg.opening_groups
	for g in spec.size() / 2:
		var n := int(spec[g * 2])
		var dist := spec[g * 2 + 1]
		var a := a0 + g * (TAU * 0.382) + _rng.randf_range(-0.4, 0.4)
		for attempt in 10:
			var p := center + Vector2.from_angle(a + attempt * 0.5) * dist
			if map == null or map.spawn_ok(p, SPAWN_CLEARANCE):
				var row0 := _table.rows[0]
				var tid := _pick_type(row0)
				if dist >= _cfg.opening_fast_from and row0.types.size() > 1:
					tid = _ids[row0.types[1]]   # imps: fast closers reach the wizard within seconds of the landing
				_spawn_group(tid, 0, p, center, n, 1.0)
				break

# ---- final pressure ---------------------------------------------------------------------------------------------

## After the target time with the boss still alive: one unkillable, fast shade every few seconds, up to a cap.
func begin_final_pressure() -> void:
	if final_pressure:
		return
	final_pressure = true
	_shade_timer = 0.0
	final_pressure_started.emit()

func _tick_shades(dt: float, players: Dictionary) -> void:
	_shade_timer -= dt
	if _shade_timer > 0.0 or shades >= _cfg.shade_max or _cfg.final_shade == null:
		return
	var target := _random_alive(players)
	if target == null:
		return
	var p := _ring_point(target)
	if p == Vector2.INF:
		return
	_shade_timer = _cfg.shade_interval
	var tid: int = _ids[_cfg.final_shade]
	_enemies.spawn(tid, p, 0, 1.0, false, (target.pos - p).angle())
	shades += 1
	shade_spawned.emit(p)

# ---- endless mode -----------------------------------------------------------------------------------------------

## Minutes since the endless part began (0 outside endless).
func endless_min() -> float:
	return maxf(elapsed - endless_t0, 0.0) / 60.0 if endless_t0 >= 0.0 else 0.0

## The final boss is dead and the run goes on: the waves start to escalate, the Shades stand down, and the boss will return.
func begin_endless() -> void:
	endless_t0 = elapsed
	final_pressure = false
	shades = 0
	endless_boss_n = 0
	_endless_boss_at = elapsed + _cfg.endless_boss_first
	_endless_event_at = elapsed + _cfg.endless_event_every * 0.5
	_endless_event_n = 0

## Dev (--endless=N): pretend N minutes of endless have gone by (the boss clock and the event clock catch up too).
func dev_jump_endless(secs: float) -> void:
	elapsed += secs
	endless_boss_n = maxi(0, int((secs - _cfg.endless_boss_first) / _cfg.endless_boss_every) + 1)
	_endless_boss_at = elapsed + 12.0
	_endless_event_at = elapsed + 8.0
	_pending.clear()

func final_boss_name() -> String:
	for r in _table.rows:
		if r.boss != null and r.boss.final_boss:
			return r.boss.display_name
	return ""

func _endless_boss_id() -> int:
	if boss_override != null:
		return _ids.get(boss_override, -1)
	for r in _table.rows:
		if r.boss != null and r.boss.final_boss:
			return _ids.get(r.boss, -1)
	return -1

func _tick_endless(players: Dictionary) -> void:
	if not _enemies.boss_info.is_empty():
		_endless_boss_at = maxf(_endless_boss_at, elapsed + 45.0)   # a breather after it falls
	elif elapsed >= _endless_boss_at:
		var bid := _endless_boss_id()
		if bid >= 0 and _spawn_boss(bid, players, 1.0 + _cfg.endless_boss_hp_step * (endless_boss_n + 1)):
			endless_boss_n += 1
			_endless_boss_at = elapsed + _cfg.endless_boss_every
			event_fired.emit(EV_BOSS)
	if elapsed >= _endless_event_at and not hold_events and _enemies.boss_info.is_empty() and encircle_warn_left <= 0.0:
		_endless_event_at = elapsed + _cfg.endless_event_every
		_endless_event_n += 1
		var em := endless_min()
		if _endless_event_n % 2 == 1:
			_ring_count = mini(40, _cfg.encircle_default_count + roundi(2.0 * em))
			_start_encircle_warning()
		else:
			var row := WaveRow.new()
			row.event_count = mini(60, _cfg.swarm_default_count + roundi(4.0 * em))
			row.event_type = _cfg.enemy_types[1]
			_pending.append({"at": elapsed, "kind": WaveRow.Event.SWARM_LINE, "row": row})
