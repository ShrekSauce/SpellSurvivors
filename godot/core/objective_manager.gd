class_name ObjectiveManager
extends RefCounted
## Team objectives (Spell Brigade style, phase 5). Every 2.5 to 3 minutes (the first around 2:30) one random event
## clearing lights up with a task; finishing it earns every living player an augment, failing costs nothing.
##
##   HOLD    stand in the circle for 15 s in total while extra enemies close in on it
##   TOTEMS  three totems appear around the clearing: destroy them all within 45 s
##   DEFEND  a crystal stands in the clearing; a share of the horde walks to it for 30 s and it must survive
##   HUNT    kill 60 enemies within 30 s, anywhere
##
## An objective is WAITING until a player takes part (steps into the circle, or comes within ENGAGE_RADIUS of the
## clearing); if nobody does within IDLE_TIMEOUT seconds it fades away (no reward, no penalty). It only starts in a
## quiet window (no swarm, ambush, ring or boss close by), and while it runs scheduled swarms and ambushes wait.
## Sim-only: no nodes. The HUD and ObjectiveRenderer read the public fields.

signal started(kind: int, pos: Vector2)
signal engaged(kind: int, pos: Vector2)
signal succeeded(kind: int, pos: Vector2)
## reason: "time" | "ignored" | "crystal" | "cancelled"
signal failed(kind: int, pos: Vector2, reason: String)
## The crystal took damage this tick (for a flash).
signal crystal_hurt(pos: Vector2, hp_frac: float)

enum Kind { HOLD, TOTEMS, DEFEND, HUNT }
enum State { NONE, WAITING, ACTIVE }

const NAMES := ["Hold the circle", "Destroy the totems", "Defend the crystal", "Timed hunt"]

const FIRST_AT := 150.0          # 2:30
const GAP_MIN := 150.0           # next start comes 2.5 to 3 minutes after the previous start
const GAP_MAX := 180.0
const LAST_START := 1000.0       # no new objective after 16:40 (the 19:00 King gets a clear stage)
const IDLE_TIMEOUT := 60.0       # a waiting objective fades after this long without anyone joining in
const QUIET_BEFORE := 10.0       # start only if no scheduled event fell this many seconds ago ...
const QUIET_AFTER := 22.0        # ... or falls within this many seconds from now
const ENGAGE_RADIUS := 24.0      # TOTEMS / DEFEND start when a player comes this close to the clearing
const CHECK_EVERY := 0.5

const HOLD_RADIUS := 4.0
const HOLD_NEED := 15.0
const HOLD_LIMIT := 60.0         # once it has begun, the circle must be filled within this time
const HOLD_SPAWN_EVERY := 2.5
const HOLD_GROUP := 3
const HOLD_RING := 21.0

const TOTEM_COUNT := 3
const TOTEM_TIME := 45.0
const TOTEM_RING := 4.5
const AREA_RADIUS := 5.5         # the marked area for TOTEMS and DEFEND

const DEFEND_TIME := 30.0
const CRYSTAL_HP := 600.0
const CRYSTAL_RADIUS := 1.2
const CRYSTAL_DPS_SCALE := 0.4   # share of an enemy's contact damage the crystal takes per second
const DEFEND_SPAWN_EVERY := 2.0
const DEFEND_GROUP := 4
const DEFEND_RING := 19.0
const DEFEND_LURE_RADIUS := 45.0
const DEFEND_LURE_EVERY := 3     # every third nearby grunt joins in from the start

const HUNT_KILLS := 60
const HUNT_TIME := 30.0
const HUNT_EXTRA := 36           # extra enemies thrown into the arena so the count is reachable

var state := State.NONE
var kind := Kind.HOLD
var center := Vector2.ZERO       # clearing centre (HUNT: where the player stood when it began)
var radius := HOLD_RADIUS        # marked radius
var idle_left := 0.0             # WAITING: seconds until it fades
var time_left := 0.0             # ACTIVE: seconds left on the clock
var held := 0.0                  # HOLD: seconds stood in the circle so far
var kills := 0                   # HUNT: kills so far
var crystal_hp := 0.0
var crystal_max := CRYSTAL_HP
var totem_pos := PackedVector2Array()   # live objective totems (refreshed a few times a second)
var totems_total := 0
var inside := false              # HOLD: somebody stands in the circle right now
var started_count := 0
var won_count := 0
var next_at := FIRST_AT
## Dev: set by --objective: no waiting for the schedule, and the quiet-window check is skipped.
var force_next := -1

var _enemies: EnemyManager
var _waves: WaveDirector
var _map: MapCollision
var _rng: SimRng
var _spawn_t := 0.0
var _check_t := 0.0
var _scan_t := 0.0
var _totem_uids: Dictionary = {}
var _last_clearing := -1
var _clearing := -1

func _init(enemies: EnemyManager, waves: WaveDirector, map: MapCollision, rng: SimRng) -> void:
	_enemies = enemies
	_waves = waves
	_map = map
	_rng = rng

func active() -> bool:
	return state != State.NONE

func kind_name() -> String:
	return NAMES[kind]

## 0..1 progress shown on the banner and the circle ring.
func progress() -> float:
	if state == State.NONE:
		return 0.0
	match kind:
		Kind.HOLD:
			return clampf(held / HOLD_NEED, 0.0, 1.0)
		Kind.TOTEMS:
			return 0.0 if state == State.WAITING else 1.0 - float(_totem_uids.size()) / maxf(totems_total, 1.0)
		Kind.DEFEND:
			return 0.0 if state == State.WAITING else 1.0 - time_left / DEFEND_TIME
		Kind.HUNT:
			return clampf(float(kills) / HUNT_KILLS, 0.0, 1.0)
	return 0.0

## One line of progress text for the banner.
func detail() -> String:
	if state == State.WAITING:
		return "Head to the marker  (%d s)" % ceili(idle_left)
	match kind:
		Kind.HOLD:
			return "%.1f / %d s in the circle" % [held, int(HOLD_NEED)]
		Kind.TOTEMS:
			return "%d of %d totems left  (%d s)" % [_totem_uids.size(), totems_total, ceili(time_left)]
		Kind.DEFEND:
			return "Crystal %d%%  (%d s)" % [roundi(100.0 * crystal_hp / crystal_max), ceili(time_left)]
		Kind.HUNT:
			return "%d / %d kills  (%d s)" % [kills, HUNT_KILLS, ceili(time_left)]
	return ""

func tick(dt: float, players: Dictionary, run_time: float) -> void:
	_waves.hold_events = state != State.NONE
	if state == State.NONE:
		_check_t -= dt
		if _check_t > 0.0:
			return
		_check_t = CHECK_EVERY
		var due: bool = run_time >= (next_at if force_next < 0.0 else force_next)
		if due and _can_start(run_time, players):
			_start(_pick_kind(), run_time, players)
		return
	if not _enemies.boss_info.is_empty() or _waves.final_pressure:
		_end(false, "cancelled")
		return
	if _anyone_alive(players) == false:
		return
	match kind:
		Kind.HOLD: _tick_hold(dt, players)
		Kind.TOTEMS: _tick_totems(dt, players)
		Kind.DEFEND: _tick_defend(dt, players)
		Kind.HUNT: _tick_hunt(dt)

## A kill happened (any enemy). Only the hunt counts them.
func note_kill() -> void:
	if state == State.ACTIVE and kind == Kind.HUNT:
		kills += 1

# ---------------------------------------------------------------- starting

func _anyone_alive(players: Dictionary) -> bool:
	for id in players:
		if players[id].alive:
			return true
	return false

func _can_start(run_time: float, players: Dictionary) -> bool:
	if not _anyone_alive(players) or not _enemies.boss_info.is_empty() or _waves.final_pressure:
		return false
	if force_next >= 0.0:
		return true
	if run_time > LAST_START:
		return false
	return not _waves.event_near(run_time, QUIET_BEFORE, QUIET_AFTER)

func _pick_kind() -> int:
	return _rng.randi_range(0, 3)

## Begins an objective of `k`. `at` overrides the clearing (dev / tests); otherwise one is picked.
func start(k: int, run_time: float, players: Dictionary, at := -1) -> void:
	_start(k, run_time, players, at)

func _start(k: int, run_time: float, players: Dictionary, at := -1) -> void:
	kind = k
	started_count += 1
	_waves.hold_events = true   # swarms and ambushes wait from this moment on
	force_next = -1.0
	next_at = run_time + _rng.randf_range(GAP_MIN, GAP_MAX)
	held = 0.0
	kills = 0
	inside = false
	totem_pos = PackedVector2Array()
	_totem_uids.clear()
	totems_total = 0
	_spawn_t = 0.0
	crystal_hp = CRYSTAL_HP
	crystal_max = CRYSTAL_HP
	var ref := Vector2.ZERO
	var n := 0
	for id in players:
		if players[id].alive:
			ref += players[id].pos
			n += 1
	ref /= maxf(n, 1.0)
	if k == Kind.HUNT:
		center = ref
		radius = 0.0
		_clearing = -1
		state = State.WAITING
		started.emit(kind, center)
		_engage(players)
		return
	_clearing = at if at >= 0 else _pick_clearing(ref)
	var c := _map.def.clearings[_clearing]
	center = _clear_of_chests(Vector2(c.x, c.y))
	radius = HOLD_RADIUS if k == Kind.HOLD else AREA_RADIUS
	state = State.WAITING
	idle_left = IDLE_TIMEOUT
	started.emit(kind, center)

## Chests stand at the clearings; slide the objective's centre away from any chest so the two do not overlap.
## The objective centre used for clearing `i` (the clearing, nudged off any chest).
func clearing_center(i: int) -> Vector2:
	var c := _map.def.clearings[i]
	return _clear_of_chests(Vector2(c.x, c.y))

func _clear_of_chests(c: Vector2) -> Vector2:
	var clear := 6.5
	for ch in _map.def.chest_spots:
		if c.distance_to(ch) >= clear:
			continue
		var dir := (c - ch).normalized() if c.distance_to(ch) > 0.01 else Vector2.RIGHT
		for step in 12:
			var ang := (step / 2 + 1) * (0.5 if step % 2 == 0 else -0.5) if step > 0 else 0.0
			var cand: Vector2 = ch + dir.rotated(ang) * clear
			if _map.spawn_ok(cand, 1.5) and not _map.in_water(cand):
				return cand
	return c

## A clearing that is not the last one used, not right on top of the players, and (if possible) within reach.
func _pick_clearing(ref: Vector2) -> int:
	var good: Array = []
	var any: Array = []
	for i in _map.def.clearings.size():
		if i == _last_clearing:
			continue
		var c := _map.def.clearings[i]
		var d := ref.distance_to(Vector2(c.x, c.y))
		any.append(i)
		if d >= 14.0 and d <= 75.0:
			good.append(i)
	var pool := good if not good.is_empty() else any
	var pick: int = _rng.pick(pool)
	_last_clearing = pick
	return pick

# ---------------------------------------------------------------- running

## A player took part: the task is on.
func _engage(players: Dictionary) -> void:
	state = State.ACTIVE
	match kind:
		Kind.HOLD:
			time_left = HOLD_LIMIT
		Kind.TOTEMS:
			time_left = TOTEM_TIME
			var phase := _rng.randf() * TAU
			for k in TOTEM_COUNT:
				var p := center
				for attempt in 8:
					var c := center + Vector2.from_angle(phase + TAU * k / TOTEM_COUNT + attempt * 0.35) * (TOTEM_RING - attempt * 0.2)
					if _map.spawn_ok(c, 0.9):
						p = c
						break
				var i := _waves.spawn_totem(p)
				if i >= 0:
					_totem_uids[_enemies.uid[i]] = true
			totems_total = _totem_uids.size()
			_refresh_totems()
			if totems_total == 0:
				state = State.NONE   # nowhere to put them: drop the objective quietly
				_end(false, "cancelled")
				return
		Kind.DEFEND:
			time_left = DEFEND_TIME
			_enemies.decoy_on = true
			_enemies.decoy_pos = center
			_enemies.decoy_radius = CRYSTAL_RADIUS
			_enemies.lure_nearby(center, DEFEND_LURE_RADIUS, DEFEND_LURE_EVERY)
		Kind.HUNT:
			time_left = HUNT_TIME
			_waves.spawn_burst(HUNT_EXTRA, center, 7.0, 20.0)
	engaged.emit(kind, center)

func _near_clearing(players: Dictionary, r: float) -> bool:
	for id in players:
		var pl: PlayerState = players[id]
		if pl.alive and pl.pos.distance_squared_to(center) <= r * r:
			return true
	return false

func _tick_waiting(dt: float, players: Dictionary) -> bool:
	idle_left -= dt
	var joined := _near_clearing(players, HOLD_RADIUS if kind == Kind.HOLD else ENGAGE_RADIUS)
	if joined:
		_engage(players)
		return true
	if idle_left <= 0.0:
		_end(false, "ignored")
	return false

func _tick_hold(dt: float, players: Dictionary) -> void:
	if state == State.WAITING:
		if not _tick_waiting(dt, players):
			return
	time_left -= dt
	inside = _near_clearing(players, HOLD_RADIUS)
	if inside:
		held += dt
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = HOLD_SPAWN_EVERY
		_waves.spawn_objective_group(center, HOLD_RING, HOLD_GROUP, false)
	if held >= HOLD_NEED:
		_end(true, "")
	elif time_left <= 0.0:
		_end(false, "time")

func _tick_totems(dt: float, players: Dictionary) -> void:
	if state == State.WAITING:
		if not _tick_waiting(dt, players):
			return
	time_left -= dt
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.15
		_refresh_totems()
	if _totem_uids.is_empty():
		_end(true, "")
	elif time_left <= 0.0:
		_end(false, "time")

## Drops the dead totems from the set and refreshes their positions for the renderer.
func _refresh_totems() -> void:
	var alive := {}
	var ps := PackedVector2Array()
	for i in _enemies.count:
		if _enemies.hp[i] > 0.0 and _totem_uids.has(_enemies.uid[i]):
			alive[_enemies.uid[i]] = true
			ps.append(_enemies.pos[i])
	_totem_uids = alive
	totem_pos = ps

func _tick_defend(dt: float, players: Dictionary) -> void:
	if state == State.WAITING:
		if not _tick_waiting(dt, players):
			return
	time_left -= dt
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = DEFEND_SPAWN_EVERY
		_waves.spawn_objective_group(center, DEFEND_RING, DEFEND_GROUP, true)
	var dps := _enemies.lured_contact(center, CRYSTAL_RADIUS + 0.5) * CRYSTAL_DPS_SCALE
	if dps > 0.0:
		crystal_hp -= dps * dt
		crystal_hurt.emit(center, maxf(crystal_hp, 0.0) / crystal_max)
	if crystal_hp <= 0.0:
		crystal_hp = 0.0
		_end(false, "crystal")
	elif time_left <= 0.0:
		_end(true, "")

func _tick_hunt(dt: float) -> void:
	time_left -= dt
	if kills >= HUNT_KILLS:
		_end(true, "")
	elif time_left <= 0.0:
		_end(false, "time")

func _end(won: bool, reason: String) -> void:
	var k := kind
	var at := center
	state = State.NONE
	_enemies.decoy_on = false
	_waves.hold_events = false
	totem_pos = PackedVector2Array()
	inside = false
	next_at = maxf(next_at, _waves.elapsed + 25.0)
	if won:
		won_count += 1
		succeeded.emit(k, at)
	else:
		failed.emit(k, at, reason)
