class_name MapEventManager
extends RefCounted
## Map events: short timed twists that start at random a few times per run, decided on the host and announced to everyone
## (Sim.map_event_started / map_event_ended, replicated like every other presentation event). First batch (👤 2026-12-18):
##   GOLD_RUSH       for RUSH_TIME seconds every kill drops far more gold (ordinary kills nearly always, elites double).
##   TREASURE_GOBLIN a tough, harmless goblin appears near a wizard and flees from all of them (EnemyManager._goblin_desire);
##                   it sheds coins when hit, steps into a portal after EnemyDef.escape_time, and pays a big chest, a pile of
##                   gold and gems if it is killed first (Sim._drop_goblin).
## One event at a time; none while a team objective runs or a boss is alive; nothing new starts after LAST_START.
## The schedule comes from the "events" stream (Sim.rng_events), so a seed reproduces it. Dev: `force(kind)`.

signal started(kind: int, pos: Vector2, duration: float)
signal ended(kind: int, pos: Vector2, outcome: int)

enum Kind { GOLD_RUSH, TREASURE_GOBLIN }
enum Outcome { DONE, KILLED, ESCAPED }

const FIRST_MIN := 140.0         # first event: this long into the run ...
const FIRST_MAX := 200.0         # ... to this
const GAP_MIN := 210.0           # then one every GAP_MIN..GAP_MAX seconds (about four per run)
const GAP_MAX := 300.0
const LAST_START := 1020.0       # nothing starts after 17:00 (the boss row is at 19:00)
const RUSH_TIME := 20.0
const RUSH_COIN_CHANCE := 0.65   # per ordinary kill (normally ProgressionConfig.gold_drop_chance, 10%)
const RUSH_ELITE_MULT := 2       # elite gold piles are this many times bigger
const GOBLIN_DIST := Vector2(7.0, 9.5)   # where it appears: this far from the wizard it is picked for (about on screen)
const GOBLIN_LOST_TICKS := 90    # the goblin's uid is missing this long without a kill or escape: end the event quietly

var enabled := true
var kind := -1                   # the event running now, -1 none
var time_left := 0.0
var duration := 0.0
var goblin_uid := -1
var event_pos := Vector2.ZERO    # where the running event started (the goblin: its last known spot)
var next_at := 0.0
var started_count := 0
var by_kind := {}                # Kind -> times started
var outcomes := {}               # Outcome -> count

var _rng: SimRng
var _enemies: EnemyManager
var _waves: WaveDirector
var _goblin_type := -2
var _force := -1
var _last_kind := -1
var _lost := 0
var _now := 0.0

func _init(rng: SimRng, enemies: EnemyManager, waves: WaveDirector) -> void:
	_rng = rng
	_enemies = enemies
	_waves = waves
	next_at = rng.randf_range(FIRST_MIN, FIRST_MAX)
	enemies.goblin_escaped.connect(_on_goblin_escaped)

func active() -> bool:
	return kind >= 0

func rush_active() -> bool:
	return kind == Kind.GOLD_RUSH

## Dev / tests: start this kind at the next tick (even when waves are off).
func force(k: int) -> void:
	_force = k

func tick(dt: float, players: Dictionary, run_t: float, objective_busy: bool) -> void:
	if not enabled:
		return
	_now = run_t
	if _force >= 0 and kind >= 0:
		_end(Outcome.DONE, event_pos)   # dev: a forced event replaces the running one
	if kind >= 0:
		time_left = maxf(0.0, time_left - dt)
		if kind == Kind.GOLD_RUSH:
			if time_left <= 0.0:
				_end(Outcome.DONE, event_pos)
		else:
			_watch_goblin()
		return
	if _force >= 0:
		var k := _force
		_force = -1
		_begin(k, players)
		return
	if not _waves.enabled:
		return
	if run_t - next_at > 120.0:
		next_at = run_t + 10.0   # the clock was skipped (dev): don't fire a backlog
	if run_t < next_at or run_t > LAST_START or objective_busy or not _enemies.boss_info.is_empty():
		return
	var pick := Kind.GOLD_RUSH if _rng.randf() < 0.45 else Kind.TREASURE_GOBLIN
	if pick == _last_kind and _rng.randf() < 0.6:
		pick = Kind.GOLD_RUSH if pick == Kind.TREASURE_GOBLIN else Kind.TREASURE_GOBLIN   # mostly alternate
	_begin(pick, players)

func _begin(k: int, players: Dictionary) -> void:
	match k:
		Kind.GOLD_RUSH:
			kind = k
			duration = RUSH_TIME
			time_left = RUSH_TIME
			event_pos = _first_alive_pos(players)
		Kind.TREASURE_GOBLIN:
			if not _spawn_goblin(players):
				_force = -1
				next_at += 10.0   # nowhere to put it right now: try again soon
				return
	started_count += 1
	by_kind[k] = by_kind.get(k, 0) + 1
	_last_kind = k
	next_at = maxf(next_at, _now) + _rng.randf_range(GAP_MIN, GAP_MAX)
	started.emit(k, event_pos, duration)

func _spawn_goblin(players: Dictionary) -> bool:
	var alive: Array = []
	for id in players:
		if players[id].alive:
			alive.append(players[id])
	var target: PlayerState = _rng.pick(alive)
	if target == null:
		return false
	var tid := _goblin_type_id()
	if tid < 0:
		return false
	var p := Vector2.INF
	var map := _enemies.map
	for attempt in 16:
		var q := target.pos + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(GOBLIN_DIST.x, GOBLIN_DIST.y)
		if map == null or map.spawn_ok(q, 0.9):
			p = q
			break
	if p == Vector2.INF:
		return false
	var d := _enemies.defs[tid]
	var i := _enemies.spawn(tid, p, 1, _waves.scaled_hp(1), false, (p - target.pos).angle())
	goblin_uid = _enemies.uid[i]
	kind = Kind.TREASURE_GOBLIN
	duration = d.escape_time + EnemyManager.PORTAL_TIME
	time_left = duration
	event_pos = p
	_lost = 0
	return true

func _goblin_type_id() -> int:
	if _goblin_type == -2:
		_goblin_type = -1
		for k in _enemies.defs.size():
			if _enemies.defs[k].behavior == EnemyDef.Behavior.GOBLIN:
				_goblin_type = k
				break
	return _goblin_type

func goblin_index() -> int:
	if goblin_uid < 0:
		return -1
	for i in _enemies.count:
		if _enemies.uid[i] == goblin_uid:
			return i
	return -1

func _watch_goblin() -> void:
	var i := goblin_index()
	if i >= 0 and _enemies.hp[i] > 0.0:
		event_pos = _enemies.pos[i]
		_lost = 0
	else:
		_lost += 1
		if _lost > GOBLIN_LOST_TICKS:
			_end(Outcome.DONE, event_pos)

## Sim._on_enemy_died: the goblin was killed.
func notify_died(type_id: int, pos: Vector2) -> void:
	if kind == Kind.TREASURE_GOBLIN and _enemies.defs[type_id].behavior == EnemyDef.Behavior.GOBLIN:
		_end(Outcome.KILLED, pos)

func _on_goblin_escaped(pos: Vector2, uid: int) -> void:
	if kind == Kind.TREASURE_GOBLIN and uid == goblin_uid:
		_end(Outcome.ESCAPED, pos)

func _end(outcome: int, pos: Vector2) -> void:
	var k := kind
	kind = -1
	time_left = 0.0
	goblin_uid = -1
	outcomes[outcome] = outcomes.get(outcome, 0) + 1
	ended.emit(k, pos, outcome)

func _first_alive_pos(players: Dictionary) -> Vector2:
	for id in players:
		if players[id].alive:
			return players[id].pos
	return Vector2.ZERO
