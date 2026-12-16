class_name ChestManager
extends RefCounted
## Gold-cost chests standing on the map (MapDef.chest_spots). A player standing on an unopened chest with enough gold
## fills a short buy hold (about 0.6 s); when it fills the chest opens and the price is paid. The price starts at
## `base_cost` and every chest opened makes the next one `growth` dearer (25, 31, 39, 49, 61, 76 ...), all chests alike.

## `cost` is what was paid.
signal bought(index: int, player_id: int, cost: int)

const RADIUS := 1.7
## Gold sink: every RESPAWN_EVERY seconds up to RESPAWN_BATCH opened chests stand again (the price keeps growing with opened_count).
const RESPAWN_EVERY := 180.0
const RESPAWN_BATCH := 3

var count := 0
var pos := PackedVector2Array()
var opened := PackedByteArray()
var hold := PackedFloat32Array()      # 0..hold_time buy progress
var near_id := PackedInt32Array()     # player standing on it (-1 none), for the renderer's prompt
var opened_count := 0
var respawn_timer := 0.0
var respawned_total := 0

var _base: int
var _growth: float
var _hold_time: float

func _init(spots: PackedVector2Array, base_cost: int, growth: float, hold_time: float) -> void:
	_base = base_cost
	_growth = growth
	_hold_time = hold_time
	count = spots.size()
	pos = spots.duplicate()
	opened.resize(count); hold.resize(count); near_id.resize(count)
	for i in count:
		near_id[i] = -1

func hold_time() -> float:
	return _hold_time

## Price of the next chest.
func cost() -> int:
	return roundi(_base * pow(1.0 + _growth, opened_count))

func tick(dt: float, players: Dictionary, gold: int) -> void:
	respawn_timer += dt
	if respawn_timer >= RESPAWN_EVERY:
		respawn_timer = 0.0
		var n := 0
		for i in count:
			if opened[i] != 0 and n < RESPAWN_BATCH:
				opened[i] = 0
				n += 1
		respawned_total += n
	var price := cost()
	for i in count:
		if opened[i] != 0:
			continue
		var who := -1
		var bd := RADIUS * RADIUS
		for id in players:
			var pl: PlayerState = players[id]
			if pl.alive and pl.pos.distance_squared_to(pos[i]) <= bd:
				bd = pl.pos.distance_squared_to(pos[i])
				who = id
		near_id[i] = who
		if who < 0 or gold < price:
			hold[i] = maxf(0.0, hold[i] - dt * 2.0)
			continue
		hold[i] += dt
		if hold[i] >= _hold_time:
			hold[i] = 0.0
			opened[i] = 1
			opened_count += 1
			bought.emit(i, who, price)
			return # the price changed: re-evaluate the others next tick
