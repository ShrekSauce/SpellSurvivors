class_name ChestManager
extends RefCounted
## Gold-cost chests standing on the map (MapDef.chest_spots). A player standing on an unopened chest with enough gold
## fills a short buy hold (about 0.6 s); when it fills the chest opens and the price is paid. The price starts at
## `base_cost` and every chest opened makes the next one `growth` dearer (25, 31, 39, 49, 61, 76 ...), all chests alike.
## Gold sink (2026-12-18): a bought chest stands again after `restock_s` (45 s) at the then-current, higher price, so gold always has a use.

## `cost` is what was paid.
signal bought(index: int, player_id: int, cost: int)

const RADIUS := 1.7

var count := 0
var pos := PackedVector2Array()
var opened := PackedByteArray()
var hold := PackedFloat32Array()      # 0..hold_time buy progress
var near_id := PackedInt32Array()     # player standing on it (-1 none), for the renderer's prompt
var restock := PackedFloat32Array()   # seconds until an opened chest stands again (host only; clients see `opened` flip back)
var opened_count := 0
var respawned_total := 0   # chests that came back (balance runs)

var _base: int
var _growth: float
var _hold_time: float
var _restock_s: float

func _init(spots: PackedVector2Array, base_cost: int, growth: float, hold_time: float, restock_s: float = 45.0) -> void:
	_base = base_cost
	_growth = growth
	_hold_time = hold_time
	_restock_s = restock_s
	count = spots.size()
	pos = spots.duplicate()
	opened.resize(count); hold.resize(count); near_id.resize(count); restock.resize(count)
	for i in count:
		near_id[i] = -1

func hold_time() -> float:
	return _hold_time

## True when a taken chest comes back after a while (so its place stays occupied).
func restocks() -> bool:
	return _restock_s > 0.0

## Price of the next chest.
func cost() -> int:
	return roundi(_base * pow(1.0 + _growth, opened_count))

func tick(dt: float, players: Dictionary, gold: int) -> void:
	var price := cost()
	for i in count:
		if opened[i] != 0:
			if _restock_s > 0.0:
				restock[i] -= dt
				if restock[i] <= 0.0:
					opened[i] = 0
					hold[i] = 0.0
					respawned_total += 1
					price = cost()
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
			restock[i] = _restock_s
			opened_count += 1
			bought.emit(i, who, price)
			return # the price changed: re-evaluate the others next tick
