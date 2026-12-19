class_name ObjectiveManager
extends RefCounted
## Team objectives (Spell Brigade style, phase 5). Every 2.5 to 3 minutes (the first around 2:30) one random event
## clearing lights up with a task; finishing it earns every living player an augment, failing costs nothing.
##
##   HOLD    stand in the circle for 15 s in total while extra enemies close in on it
##   TOTEMS  three totems appear around the clearing: destroy them all within 45 s
##   DEFEND  a crystal stands in the clearing; a share of the horde walks to it for 30 s and it must survive
##   HUNT    kill 60 enemies within 30 s, anywhere
##   LIGHT   (2026-12-18) a lit circle drifts along a path (a moonbeam on the park, a lantern spirit on the graveyard); stay in it
##   RIFTS   four rifts spill enemies; stand on each for 3 s to seal it, all of them before the timer
##   ORB     carry the orb to a pedestal at another clearing; it slows you and a hit makes you drop it
##   SHARDS  eight shards lie scattered over a wide area around the clearing: collect them all before the timer
##   BRAZIERS  4-5 braziers flash in an order; light them in that order, a wrong one puts them all out (and replays the order)
##
## An objective is WAITING (the search phase) until a player finds it (steps into the circle, or comes within ENGAGE_RADIUS of the
## clearing); nothing on the HUD or the map points to it meanwhile, and the task's own timer has not started. If nobody finds it
## within MapDef.objective_search_s seconds (90 on the small maps, 180 on the big ones) it fades away (no reward, no penalty).
## Once found, the pointers to its own parts (rifts, shards, orb and pedestal, the braziers' clearing) stay. It only starts in a
## quiet window (no swarm, ambush, ring or boss close by), and while it runs scheduled swarms and ambushes wait.
## Sim-only: no nodes. The HUD and ObjectiveRenderer read the public fields.

signal started(kind: int, pos: Vector2)
signal engaged(kind: int, pos: Vector2)
signal succeeded(kind: int, pos: Vector2)
## reason: "time" | "ignored" | "crystal" | "cancelled"
signal failed(kind: int, pos: Vector2, reason: String)
## The crystal took damage this tick (for a flash).
signal crystal_hurt(pos: Vector2, hp_frac: float)
## Small moments of the newer objectives, for sound and sparks. what: "seal" | "lit" | "reset" | "pickup" | "drop" | "shard"
## | "flash"; `idx` is the brazier / counter index.
signal beat(pos: Vector2, what: String, idx: int)

enum Kind { HOLD, TOTEMS, DEFEND, HUNT, LIGHT, RIFTS, ORB, SHARDS, BRAZIERS }
const KIND_COUNT := 9
enum State { NONE, WAITING, ACTIVE }

const NAMES := ["Hold the circle", "Destroy the totems", "Defend the crystal", "Timed hunt", "Walk with the light", "Seal the rifts",
	"Carry the orb", "Gather the shards", "Light the braziers"]

const FIRST_AT := 150.0          # 2:30
const GAP_MIN := 150.0           # next start comes 2.5 to 3 minutes after the previous start
const GAP_MAX := 180.0
const LAST_START := 1000.0       # no new objective after 16:40 (the 19:00 King gets a clear stage)
const IDLE_TIMEOUT := 90.0       # fallback search window when the map does not set one (MapDef.objective_search_s)
const QUIET_BEFORE := 10.0       # start only if no scheduled event fell this many seconds ago ...
const QUIET_AFTER := 22.0        # ... or falls within this many seconds from now
const ENGAGE_RADIUS := 16.0      # TOTEMS / DEFEND / RIFTS / ORB / SHARDS are found when a player comes this close to the clearing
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

# ---- the five newer objectives (2026-12-18)
const LIGHT_RADIUS := 4.0
const LIGHT_SPEED := 1.6         # u/s the light drifts (the wizard walks 2.4)
const LIGHT_LEN := 44.0          # path length (shorter ones are tried when the map is in the way)
const LIGHT_MIN_LEN := 16.0
const LIGHT_LOSS := 6.0          # seconds spent outside the light before it is lost for good
const LIGHT_SPAWN_EVERY := 3.0
const LIGHT_GROUP := 3
const LIGHT_RING := 19.0

const RIFT_COUNT := 4
const RIFT_RADIUS := 2.3         # stand this close to seal
const RIFT_SEAL := 3.0           # seconds of one wizard on it (each extra wizard adds 50 %)
const RIFT_DECAY := 0.35         # seal progress lost per second with nobody on it
const RIFT_TIME := 80.0
const RIFT_SPILL_EVERY := 5.0
const RIFT_GROUP := 2
const RIFT_RING_MIN := 7.0
const RIFT_RING_MAX := 13.0

const ORB_TIME := 90.0
const ORB_PICK := 1.7
const ORB_SLOW := 0.85           # speed factor while carrying
const ORB_GRACE := 1.2           # after a drop nobody can lift it for this long
const ORB_PEDESTAL_RADIUS := 2.2
const ORB_DIST_MIN := 26.0
const ORB_DIST_WANT := 46.0
const ORB_DIST_MAX := 85.0
const ORB_SPAWN_EVERY := 2.8
const ORB_GROUP := 3
const ORB_RING := 17.0

const SHARD_COUNT := 8
const SHARD_PICK := 1.4
const SHARD_TIME := 80.0
const SHARD_RING_MIN := 9.0
const SHARD_RING_MAX := 38.0
const SHARD_SPAWN_EVERY := 4.0
const SHARD_GROUP := 3
const SHARD_ENEMY_RING := 17.0

const BRAZIER_RING := 4.3
const BRAZIER_TOUCH := 1.3
const BRAZIER_ENGAGE := 12.0     # the order is shown once somebody is close enough to see it
const BRAZIER_TIME := 110.0
const BRAZIER_LEAD := 1.0        # seconds between starting to show the order and the first flash
const BRAZIER_ON := 0.55
const BRAZIER_STEP := 0.85
const BRAZIER_TAIL := 0.6
const BRAZIER_SPAWN_EVERY := 3.5
const BRAZIER_GROUP := 3
const BRAZIER_ENEMY_RING := 19.0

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
var inside := false              # HOLD / LIGHT: somebody stands in the circle right now
## --- state of the five newer objectives (all of it is in the net snapshot) ---
## LIGHT: the path (waypoints, the first is the start); RIFTS: rift positions; ORB: [orb, pedestal]; SHARDS: shards not yet
## taken; BRAZIERS: brazier positions.
var pts := PackedVector2Array()
## RIFTS: seal progress 0..1; BRAZIERS: 1 = lit (parallel to pts).
var pt_val := PackedFloat32Array()
## BRAZIERS: the order the braziers have to be lit in (indices into pts).
var order := PackedByteArray()
## BRAZIERS: seconds into the flash sequence; negative = not showing.
var seq_t := -1.0
var flash_n := 0                 # BRAZIERS: how many times the order was shown (1 = at the start, +1 per reset)
var carrier := -1                # ORB: the wizard carrying it, -1 = on the ground
## LIGHT: how far along the path it is (u); ORB: seconds before a dropped orb can be lifted again.
var aux := 0.0
var lost := 0.0                  # LIGHT: seconds spent outside the light; ORB: orb-to-pedestal distance at the start
var done_n := 0                  # RIFTS sealed / SHARDS taken / BRAZIERS lit
var total_n := 0
var started_count := 0
var won_count := 0
var next_at := FIRST_AT
## Dev: set by --objective: no waiting for the schedule, and the quiet-window check is skipped.
var force_next := -1
## Set by Sim in endless mode: objectives keep coming past the old last start time.
var endless := false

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
var _last_kind := -1
var _players: Dictionary = {}    # the players of the latest tick (the hurt handler reads positions)
var _spill_t := PackedFloat32Array()   # RIFTS: seconds until each rift spills again
var _light_len := 0.0

func _init(enemies: EnemyManager, waves: WaveDirector, map: MapCollision, rng: SimRng) -> void:
	_enemies = enemies
	_waves = waves
	_map = map
	_rng = rng
	_enemies.player_hurt.connect(_on_player_hurt)

func active() -> bool:
	return state != State.NONE

func kind_name() -> String:
	return title_for(kind, grave())

## True on the graveyard maps (themes the light objective: a lantern spirit instead of a moonbeam).
func grave() -> bool:
	return _map != null and _map.def != null and _map.def.resource_path.contains("graveyard")

## Banner texts per kind. `title` opens the objective, `hint` is the task in plain words, `won` the success line,
## `lost` what a timeout is called. The light is themed per map.
const TEXT := [
	{"title": "Hold the circle", "hint": "Stand inside it until it fills", "won": "Circle held", "lost": "Out of time"},
	{"title": "Smash the totems", "hint": "Break them all before time runs out", "won": "Totems smashed", "lost": "Out of time"},
	{"title": "Guard the crystal", "hint": "Keep it standing until the timer ends", "won": "Crystal saved", "lost": "Out of time"},
	{"title": "Timed hunt", "hint": "Cut down the marked horde in time", "won": "Hunt complete", "lost": "Out of time"},
	{"title": "Walk with the moonbeam", "hint": "Stay inside the moonlight until it arrives", "won": "The moonbeam arrived", "lost": "Out of time"},
	{"title": "Seal the rifts", "hint": "Stand on each rift until it closes", "won": "The rifts are sealed", "lost": "The rifts stayed open"},
	{"title": "Carry the orb", "hint": "Bring it to the pedestal; a hit makes you drop it", "won": "Orb delivered", "lost": "The orb never arrived"},
	{"title": "Gather the shards", "hint": "Find every shard before time runs out", "won": "Every shard found", "lost": "Shards left behind"},
	{"title": "Light the braziers", "hint": "Watch the flashes, then light them in that order", "won": "The braziers burn", "lost": "The braziers went cold"},
]
const LIGHT_GRAVE := {"title": "Follow the lantern spirit", "hint": "Stay inside its glow until it arrives", "won": "The lantern spirit rests"}

static func title_for(k: int, grave := false) -> String:
	return LIGHT_GRAVE.title if k == Kind.LIGHT and grave else NAMES[k]

static func banner_title(k: int, grave := false) -> String:
	return LIGHT_GRAVE.title if k == Kind.LIGHT and grave else TEXT[k].title

static func banner_hint(k: int, grave := false) -> String:
	return LIGHT_GRAVE.hint if k == Kind.LIGHT and grave else TEXT[k].hint

static func banner_won(k: int, grave := false) -> String:
	return LIGHT_GRAVE.won if k == Kind.LIGHT and grave else TEXT[k].won

## Failure line for `reason` ("time" | "ignored" | "crystal" | "light").
static func banner_lost(k: int, reason: String, grave := false) -> String:
	match reason:
		"ignored": return "Nobody found it in time"
		"crystal": return "The crystal shattered"
		"light": return "The lantern spirit drifted off" if grave else "The moonlight slipped away"
	return TEXT[k].lost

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
		Kind.LIGHT:
			return clampf(aux / maxf(_path_length(pts), 1.0), 0.0, 1.0) if state == State.ACTIVE else 0.0
		Kind.RIFTS, Kind.SHARDS, Kind.BRAZIERS:
			return clampf(float(done_n) / maxf(total_n, 1.0), 0.0, 1.0) if state == State.ACTIVE else 0.0
		Kind.ORB:
			if state != State.ACTIVE or pts.size() < 2:
				return 0.0
			return clampf(1.0 - pts[0].distance_to(pts[1]) / maxf(lost, 1.0), 0.0, 1.0)
	return 0.0

## One line of progress text for the banner.
func detail() -> String:
	if state == State.WAITING:
		return "Go and look for it  (%d:%02d)" % [ceili(idle_left) / 60, ceili(idle_left) % 60]
	match kind:
		Kind.HOLD:
			return "%.1f / %d s in the circle" % [held, int(HOLD_NEED)]
		Kind.TOTEMS:
			return "%d of %d totems left  (%d s)" % [_totem_uids.size(), totems_total, ceili(time_left)]
		Kind.DEFEND:
			return "Crystal %d%%  (%d s)" % [roundi(100.0 * crystal_hp / crystal_max), ceili(time_left)]
		Kind.HUNT:
			return "%d / %d kills  (%d s)" % [kills, HUNT_KILLS, ceili(time_left)]
		Kind.LIGHT:
			var what := "lantern's glow" if grave() else "moonlight"
			if not inside:
				return "Step back into the %s  (%d s left)" % [what, maxi(0, ceili(LIGHT_LOSS - lost))]
			return "Stay in the %s: it arrives in %d s" % [what, ceili(time_left)]
		Kind.RIFTS:
			return "Stand on a rift to seal it: %d of %d sealed  (%d s)" % [done_n, total_n, ceili(time_left)]
		Kind.ORB:
			if pts.size() < 2:
				return ""
			if carrier < 0:
				return "Pick up the orb and take it to the pedestal  (%d s)" % ceili(time_left)
			return "Carry the orb to the pedestal: %d m  (%d s)" % [int(pts[0].distance_to(pts[1])), ceili(time_left)]
		Kind.SHARDS:
			return "Collect the shards: %d of %d  (%d s)" % [done_n, total_n, ceili(time_left)]
		Kind.BRAZIERS:
			if seq_t >= 0.0:
				return "Watch the order the braziers flash in"
			return "Light them in the flashed order: %d of %d  (%d s)" % [done_n, total_n, ceili(time_left)]
	return ""

func tick(dt: float, players: Dictionary, run_time: float) -> void:
	_players = players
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
		Kind.LIGHT: _tick_light(dt, players)
		Kind.RIFTS: _tick_rifts(dt, players)
		Kind.ORB: _tick_orb(dt, players)
		Kind.SHARDS: _tick_shards(dt, players)
		Kind.BRAZIERS: _tick_braziers(dt, players)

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
	if run_time > LAST_START and not endless:
		return false
	return not _waves.event_near(run_time, QUIET_BEFORE, QUIET_AFTER)

## Any kind except the one that just ran (a repeat feels like a bug).
func _pick_kind() -> int:
	var k := _rng.randi_range(0, KIND_COUNT - 1)
	if k == _last_kind:
		k = (k + 1 + _rng.randi_range(0, KIND_COUNT - 2)) % KIND_COUNT
	_last_kind = k
	return k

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
	pts = PackedVector2Array()
	pt_val = PackedFloat32Array()
	order = PackedByteArray()
	seq_t = -1.0
	flash_n = 0
	carrier = -1
	aux = 0.0
	lost = 0.0
	done_n = 0
	total_n = 0
	_light_len = 0.0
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
	radius = HOLD_RADIUS if k == Kind.HOLD or k == Kind.LIGHT else AREA_RADIUS
	if k == Kind.LIGHT:
		pts = _build_light_path(center)
		var tries := 0
		while pts.size() < 2 and tries < 8:   # no room to walk from this clearing (a walled-in one): try another
			tries += 1
			_clearing = _pick_clearing(ref)
			c = _map.def.clearings[_clearing]
			center = _clear_of_chests(Vector2(c.x, c.y))
			pts = _build_light_path(center)
		if pts.size() < 2:
			pts = PackedVector2Array([center, center + Vector2(LIGHT_MIN_LEN, 0)])   # last resort: a straight line
		_light_len = _path_length(pts)
	elif k == Kind.ORB:
		_place_orb()
	state = State.WAITING
	idle_left = search_window()
	started.emit(kind, center)

## Seconds a player has to find a new objective (the map's own value).
func search_window() -> float:
	if _map != null and _map.def != null and _map.def.objective_search_s > 0.0:
		return _map.def.objective_search_s
	return IDLE_TIMEOUT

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
		Kind.LIGHT:
			time_left = _light_len / LIGHT_SPEED
			_spawn_t = LIGHT_SPAWN_EVERY
		Kind.RIFTS:
			time_left = RIFT_TIME
			_place_rifts()
			if total_n == 0:
				state = State.NONE
				_end(false, "cancelled")
				return
		Kind.ORB:
			time_left = ORB_TIME
			_spawn_t = ORB_SPAWN_EVERY
		Kind.SHARDS:
			time_left = SHARD_TIME
			_spawn_t = SHARD_SPAWN_EVERY
			_place_shards()
			if total_n == 0:
				state = State.NONE
				_end(false, "cancelled")
				return
		Kind.BRAZIERS:
			time_left = BRAZIER_TIME
			_spawn_t = BRAZIER_SPAWN_EVERY
			_place_braziers()
			if total_n < 3:
				state = State.NONE
				_end(false, "cancelled")
				return
			_begin_sequence()
	engaged.emit(kind, center)

func _near_clearing(players: Dictionary, r: float) -> bool:
	for id in players:
		var pl: PlayerState = players[id]
		if pl.alive and pl.pos.distance_squared_to(center) <= r * r:
			return true
	return false

func _tick_waiting(dt: float, players: Dictionary) -> bool:
	idle_left -= dt
	var er := ENGAGE_RADIUS
	match kind:
		Kind.HOLD, Kind.LIGHT: er = HOLD_RADIUS
		Kind.BRAZIERS: er = BRAZIER_ENGAGE
	var joined := _near_clearing(players, er)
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
	carrier = -1
	seq_t = -1.0
	next_at = maxf(next_at, _waves.elapsed + 25.0)
	if won:
		won_count += 1
		succeeded.emit(k, at)
	else:
		failed.emit(k, at, reason)

# ---------------------------------------------------------------- the five newer objectives (2026-12-18)

func _count_near(players: Dictionary, p: Vector2, r: float) -> int:
	var n := 0
	for id in players:
		var pl: PlayerState = players[id]
		if pl.alive and pl.pos.distance_squared_to(p) <= r * r:
			n += 1
	return n

func _random_alive_pos(players: Dictionary) -> Vector2:
	var alive: Array = []
	for id in players:
		if players[id].alive:
			alive.append(players[id].pos)
	var p = _rng.pick(alive)
	return p if p != null else center

## `n` groups of ordinary enemies on a ring around `at`, heading in (the same helper the older objectives use).
func _pressure(at: Vector2, ring: float, group: int) -> void:
	_waves.spawn_objective_group(at, ring, group, false)

func _line_clear(a: Vector2, b: Vector2) -> bool:
	var steps := maxi(1, int(a.distance_to(b) / 1.5))
	for s in range(1, steps + 1):
		if not _map.spawn_ok(a.lerp(b, float(s) / steps), 0.6):
			return false
	return true

# ---- LIGHT

## A gently bending path from `start`: the longest of a few tries that stays on open ground (4 legs, sampled every 1.5 u).
func _build_light_path(start: Vector2) -> PackedVector2Array:
	var best := PackedVector2Array()
	var best_len := 0.0
	var base := _rng.randf() * TAU
	for want in [LIGHT_LEN, 34.0, 26.0]:
		for k in 14:
			var ang := base + k * TAU / 14.0
			var bend := (_rng.randf() - 0.5) * 0.9
			var seg: float = want / 4.0
			var pts_try := PackedVector2Array([start])
			var p := start
			for leg in 4:
				ang += bend * 0.5
				var np := p + Vector2.from_angle(ang) * seg
				var ok := true
				for s in range(1, int(seg / 1.5) + 1):
					var q := p.lerp(np, s / floorf(seg / 1.5))
					if not _map.spawn_ok(q, 1.4) or _map.in_water(q):
						ok = false
						break
				if not ok:
					break
				pts_try.append(np)
				p = np
			var l := _path_length(pts_try)
			if l > best_len:
				best_len = l
				best = pts_try
			if l >= want - 0.1:
				return pts_try
	return best if best_len >= LIGHT_MIN_LEN else PackedVector2Array()

static func _path_length(p: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, p.size()):
		l += p[i - 1].distance_to(p[i])
	return l

## The point `d` units along the polyline.
static func path_point(p: PackedVector2Array, d: float) -> Vector2:
	for i in range(1, p.size()):
		var seg := p[i - 1].distance_to(p[i])
		if d <= seg or i == p.size() - 1:
			return p[i - 1].lerp(p[i], clampf(d / maxf(seg, 0.001), 0.0, 1.0))
		d -= seg
	return p[0] if p.size() > 0 else Vector2.ZERO

func _tick_light(dt: float, players: Dictionary) -> void:
	if state == State.WAITING:
		if not _tick_waiting(dt, players):
			return
	aux = minf(aux + LIGHT_SPEED * dt, _light_len)
	center = path_point(pts, aux)
	time_left = maxf(0.0, (_light_len - aux) / LIGHT_SPEED)
	inside = _near_clearing(players, LIGHT_RADIUS)
	if inside:
		lost = maxf(0.0, lost - dt * 0.35)
	else:
		lost += dt
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = LIGHT_SPAWN_EVERY
		_pressure(center, LIGHT_RING, LIGHT_GROUP)
	if aux >= _light_len:
		_end(true, "")
	elif lost >= LIGHT_LOSS:
		_end(false, "light")

# ---- RIFTS

func _place_rifts() -> void:
	pts = PackedVector2Array()
	_spill_t = PackedFloat32Array()
	var phase := _rng.randf() * TAU
	for k in RIFT_COUNT:
		for attempt in 40:
			var a := phase + TAU * k / RIFT_COUNT + _rng.randf_range(-0.5, 0.5)
			var rr := _rng.randf_range(RIFT_RING_MIN, RIFT_RING_MAX)
			if attempt >= 12:   # a cramped clearing: any direction, a little nearer or farther
				a = _rng.randf() * TAU
				rr = _rng.randf_range(RIFT_RING_MIN - 2.5, RIFT_RING_MAX + 0.3 * attempt)
			var c := center + Vector2.from_angle(a) * rr
			if not _map.spawn_ok(c, SolidProps.room(SolidProps.RIFT_R, attempt)) or _map.in_water(c):
				continue
			var apart := true
			for q in pts:
				if q.distance_to(c) < 6.0:
					apart = false
			if apart:
				pts.append(c)
				_spill_t.append(2.0 + k * 1.3)
				break
	total_n = pts.size()
	pt_val = PackedFloat32Array()
	pt_val.resize(total_n)
	done_n = 0

func _tick_rifts(dt: float, players: Dictionary) -> void:
	if state == State.WAITING:
		if not _tick_waiting(dt, players):
			return
	time_left -= dt
	for i in pts.size():
		if pt_val[i] >= 1.0:
			continue
		var n := _count_near(players, pts[i], RIFT_RADIUS)
		if n > 0:
			pt_val[i] = minf(1.0, pt_val[i] + dt / RIFT_SEAL * (1.0 + 0.5 * (n - 1)))
			if pt_val[i] >= 1.0:
				done_n += 1
				beat.emit(pts[i], "seal", done_n)
				continue
		else:
			pt_val[i] = maxf(0.0, pt_val[i] - dt * RIFT_DECAY)
		_spill_t[i] -= dt
		if _spill_t[i] <= 0.0:
			_spill_t[i] = RIFT_SPILL_EVERY
			_pressure(pts[i], 2.4, RIFT_GROUP)
	if done_n >= total_n:
		_end(true, "")
	elif time_left <= 0.0:
		_end(false, "time")

# ---- ORB

## Moves a prop spot to the nearest place around it that keeps the gap SolidProps asks for to trees, rocks and walls (no random draws), so a
## solid prop never narrows a way. Stays put when it already fits or nothing near does.
func _nudge_prop(c: Vector2, r: float) -> Vector2:
	if _map.spawn_ok(c, r + SolidProps.GAP):
		return c
	for room in [SolidProps.GAP, SolidProps.GAP_MIN]:
		for ring in [0.5, 1.0, 1.5, 2.0, 3.0]:
			for k in 12:
				var q: Vector2 = c + Vector2.from_angle(TAU * k / 12.0) * ring
				if _map.spawn_ok(q, r + room) and not _map.in_water(q):
					return q
	return c

## The pedestal stands at another clearing (about ORB_DIST_WANT away), the orb at this one.
func _place_orb() -> void:
	var cands: Array = []
	for i in _map.def.clearings.size():
		if i == _clearing:
			continue
		var cc := clearing_center(i)
		var d := center.distance_to(cc)
		if d >= ORB_DIST_MIN and d <= ORB_DIST_MAX:
			cands.append([absf(d - ORB_DIST_WANT), cc])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var ped := Vector2.INF
	if not cands.is_empty():
		ped = cands[_rng.randi_range(0, mini(2, cands.size() - 1))][1]
	else:
		for k in 16:
			var c := center + Vector2.from_angle(_rng.randf() * TAU) * ORB_DIST_WANT * 0.8
			if _map.spawn_ok(c, SolidProps.room(SolidProps.PEDESTAL_R, k, 10)) and not _map.in_water(c):
				ped = c
				break
	if ped == Vector2.INF:
		ped = center + Vector2(30.0, 0.0)
	ped = _nudge_prop(ped, SolidProps.PEDESTAL_R)
	pts = PackedVector2Array([center, ped])
	lost = center.distance_to(ped)
	carrier = -1
	aux = 0.0

func speed_factor(id: int) -> float:
	return ORB_SLOW if state == State.ACTIVE and kind == Kind.ORB and carrier == id else 1.0

func _drop_orb(at: Vector2) -> void:
	carrier = -1
	pts[0] = at
	aux = ORB_GRACE
	beat.emit(at, "drop", 0)

func _on_player_hurt(pid: int, _amount: float, dir: Vector2) -> void:
	if state != State.ACTIVE or kind != Kind.ORB or carrier != pid or pts.size() < 2:
		return
	var pl: PlayerState = _players.get(pid)
	var at: Vector2 = pl.pos if pl != null else pts[0]
	var toss := at + dir * 1.8
	_drop_orb(toss if _map.spawn_ok(toss, 0.6) else at)

func _tick_orb(dt: float, players: Dictionary) -> void:
	if state == State.WAITING:
		if not _tick_waiting(dt, players):
			return
	time_left -= dt
	aux = maxf(0.0, aux - dt)
	if carrier >= 0:
		var pl: PlayerState = players.get(carrier)
		if pl == null or not pl.alive:
			_drop_orb(pl.pos if pl != null else pts[0])
		else:
			pts[0] = pl.pos
			if pl.pos.distance_to(pts[1]) <= ORB_PEDESTAL_RADIUS:
				beat.emit(pts[1], "deliver", 0)
				_end(true, "")
				return
	elif aux <= 0.0:
		for id in players:
			var pl2: PlayerState = players[id]
			if pl2.alive and pl2.pos.distance_to(pts[0]) <= ORB_PICK:
				carrier = id
				beat.emit(pts[0], "pickup", 0)
				break
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = ORB_SPAWN_EVERY
		_pressure(pts[0], ORB_RING, ORB_GROUP)
	if time_left <= 0.0:
		_end(false, "time")

# ---- SHARDS

func _place_shards() -> void:
	pts = PackedVector2Array()
	var phase := _rng.randf() * TAU
	for k in SHARD_COUNT:
		for attempt in 70:
			var a := phase + TAU * k / SHARD_COUNT + _rng.randf_range(-0.4, 0.4)
			var u := (float((k * 3) % SHARD_COUNT) + _rng.randf()) / SHARD_COUNT   # spread near and far over the sectors
			var rr := lerpf(SHARD_RING_MIN, SHARD_RING_MAX, u)
			if attempt >= 28:   # the sector is walled in: any direction, any distance
				a = _rng.randf() * TAU
				rr = _rng.randf_range(SHARD_RING_MIN - 3.0, SHARD_RING_MAX + 4.0)
			var c := center + Vector2.from_angle(a) * rr
			if not _map.spawn_ok(c, 1.0) or _map.in_water(c):
				continue
			if attempt < 18 and not _line_clear(center, c):
				continue
			var apart := true
			for q in pts:
				if q.distance_to(c) < 5.0:
					apart = false
			if apart:
				pts.append(c)
				break
	total_n = pts.size()
	pt_val = PackedFloat32Array()
	pt_val.resize(total_n)
	done_n = 0

func _tick_shards(dt: float, players: Dictionary) -> void:
	if state == State.WAITING:
		if not _tick_waiting(dt, players):
			return
	time_left -= dt
	for i in range(pts.size() - 1, -1, -1):
		if _count_near(players, pts[i], SHARD_PICK) > 0:
			done_n += 1
			beat.emit(pts[i], "shard", done_n)
			pts.remove_at(i)
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = SHARD_SPAWN_EVERY
		_pressure(_random_alive_pos(players), SHARD_ENEMY_RING, SHARD_GROUP)
	if pts.is_empty():
		_end(true, "")
	elif time_left <= 0.0:
		_end(false, "time")

# ---- BRAZIERS

func _place_braziers() -> void:
	pts = PackedVector2Array()
	var n := 4 + _rng.randi_range(0, 1)
	var phase := _rng.randf() * TAU
	for k in n:
		for attempt in 40:
			var a := phase + TAU * k / n + ((attempt / 2) * 0.12) * (1.0 if attempt % 2 == 0 else -1.0)
			var rr := BRAZIER_RING - (attempt / 3) * 0.4
			if attempt >= 12:   # cramped: anywhere in a wider disc, but never right on top of another brazier
				a = _rng.randf() * TAU
				rr = _rng.randf_range(3.0, 7.5)
			var c := center + Vector2.from_angle(a) * rr
			var clear := true
			for q in pts:
				clear = clear and q.distance_to(c) > (3.2 if attempt >= 12 else 0.0)
			if clear and _map.spawn_ok(c, SolidProps.room(SolidProps.BRAZIER_R, attempt, 24)) and not _map.in_water(c):
				pts.append(c)
				break
	total_n = pts.size()
	pt_val = PackedFloat32Array()
	pt_val.resize(total_n)
	done_n = 0
	var perm: Array = range(total_n)
	for i in range(total_n - 1, 0, -1):   # Fisher-Yates from the objective stream
		var j := _rng.randi_range(0, i)
		var t = perm[i]
		perm[i] = perm[j]
		perm[j] = t
	order = PackedByteArray()
	for v in perm:
		order.append(int(v))

static func seq_length(n: int) -> float:
	return BRAZIER_LEAD + n * BRAZIER_STEP + BRAZIER_TAIL

## Which step of the order is flashing at `t` seconds into the sequence (-1 = none right now).
static func flash_step(t: float, n: int) -> int:
	var u := t - BRAZIER_LEAD
	if u < 0.0:
		return -1
	var i := int(u / BRAZIER_STEP)
	return i if i < n and fmod(u, BRAZIER_STEP) < BRAZIER_ON else -1

func _begin_sequence() -> void:
	seq_t = 0.0
	flash_n += 1

func _tick_braziers(dt: float, players: Dictionary) -> void:
	if state == State.WAITING:
		if not _tick_waiting(dt, players):
			return
	time_left -= dt
	if seq_t >= 0.0:
		var before := flash_step(seq_t, total_n)
		seq_t += dt
		if seq_t >= seq_length(total_n):
			seq_t = -1.0
		elif flash_step(seq_t, total_n) != before and flash_step(seq_t, total_n) >= 0:
			var bi := order[flash_step(seq_t, total_n)]
			beat.emit(pts[bi], "flash", flash_step(seq_t, total_n))
	else:
		for i in pts.size():
			if pt_val[i] >= 1.0 or _count_near(players, pts[i], BRAZIER_TOUCH) == 0:
				continue
			if done_n < total_n and i == order[done_n]:
				pt_val[i] = 1.0
				beat.emit(pts[i], "lit", done_n)
				done_n += 1
			else:
				for j in pts.size():
					pt_val[j] = 0.0
				done_n = 0
				beat.emit(pts[i], "reset", 0)
				_begin_sequence()
			break
	_spawn_t -= dt
	if _spawn_t <= 0.0:
		_spawn_t = BRAZIER_SPAWN_EVERY
		_pressure(center, BRAZIER_ENEMY_RING, BRAZIER_GROUP)
	if done_n >= total_n:
		_end(true, "")
	elif time_left <= 0.0:
		_end(false, "time")

# ---- pointers and bot help

## Where the HUD should point when the thing is off screen: Array of [Vector2 world pos, String tag] (tags: main, rift, orb,
## pedestal, shard). Nearest first and capped, so a scatter of shards does not fill the screen edge.
## Nothing at all until a player has found the objective (state ACTIVE): the search is the point.
func pointer_targets(from: Vector2, local_id: int) -> Array:
	var out: Array = []
	if state != State.ACTIVE:
		return out
	match kind:
		Kind.RIFTS:
			for i in pts.size():
				if pt_val[i] < 1.0:
					out.append([pts[i], "rift"])
		Kind.SHARDS:
			for p in pts:
				out.append([p, "shard"])
		Kind.ORB:
			if pts.size() >= 2:
				if carrier != local_id:
					out.append([pts[0], "orb"])
				out.append([pts[1], "pedestal"])
		_:
			out.append([center, "main"])
	out.sort_custom(func(a, b): return from.distance_squared_to(a[0]) < from.distance_squared_to(b[0]))
	if out.size() > 4:
		out.resize(4)
	return out

## Dev / bot: where a player should head for the current task (Vector2.INF = nothing to do).
func bot_target(from: Vector2, id: int) -> Vector2:
	if state == State.NONE:
		return Vector2.INF
	if state == State.WAITING:
		return center
	match kind:
		Kind.RIFTS:
			var best := Vector2.INF
			for i in pts.size():
				if pt_val[i] < 1.0 and (best == Vector2.INF or from.distance_squared_to(pts[i]) < from.distance_squared_to(best)):
					best = pts[i]
			return best
		Kind.SHARDS:
			var bs := Vector2.INF
			for p in pts:
				if bs == Vector2.INF or from.distance_squared_to(p) < from.distance_squared_to(bs):
					bs = p
			return bs
		Kind.ORB:
			if pts.size() < 2:
				return Vector2.INF
			return pts[1] if carrier == id else (pts[0] if carrier < 0 else pts[1])
		Kind.BRAZIERS:
			if seq_t >= 0.0 or done_n >= total_n:
				return center
			return pts[order[done_n]]
	return center
