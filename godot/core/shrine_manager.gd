class_name ShrineManager
extends RefCounted
## Map shrines (phase 5), the same pattern as ChestManager: fixed spots, a player standing on one fills it.
##
## CHARGE shrines (Megabonk style): standing inside the circle (radius CHARGE_RADIUS) fills it in CHARGE_TIME seconds;
## stepping out lets it decay slowly (DECAY x the fill rate). When it is full the sim pauses and the player picks 1 of
## 3 permanent stat buffs. Each one is used once and then goes dormant.
## CURSE shrines (risk / reward): standing on the obelisk for CURSE_HOLD seconds grants a reward at once and adds one
## permanent curse stack for the run. Also used once.

signal charged(index: int, player_id: int)
signal cursed(index: int, player_id: int)

enum Kind { CHARGE, CURSE }

const CHARGE_RADIUS := 3.0
const CHARGE_TIME := 4.0
const DECAY := 0.5              # fill lost per second while nobody stands in the circle, as a share of the fill rate
const CURSE_RADIUS := 1.9
const CURSE_HOLD := 1.0

var count := 0
var kind := PackedByteArray()
var pos := PackedVector2Array()
var fill := PackedFloat32Array()      # seconds of fill, 0..need(i)
var used := PackedByteArray()         # 1 once spent (dormant)
var near_id := PackedInt32Array()     # player standing in it (-1 none), for the renderer

## `charge_spots` and `curse_spots` come from the map.
func _init(charge_spots: PackedVector2Array, curse_spots: PackedVector2Array) -> void:
	count = charge_spots.size() + curse_spots.size()
	kind.resize(count); pos.resize(count); fill.resize(count); used.resize(count); near_id.resize(count)
	for i in count:
		var is_charge := i < charge_spots.size()
		kind[i] = Kind.CHARGE if is_charge else Kind.CURSE
		pos[i] = charge_spots[i] if is_charge else curse_spots[i - charge_spots.size()]
		near_id[i] = -1

## Seconds of standing needed to finish shrine `i`.
func need(i: int) -> float:
	return CHARGE_TIME if kind[i] == Kind.CHARGE else CURSE_HOLD

func radius(i: int) -> float:
	return CHARGE_RADIUS if kind[i] == Kind.CHARGE else CURSE_RADIUS

## 0..1 fill of shrine `i`.
func progress(i: int) -> float:
	return clampf(fill[i] / need(i), 0.0, 1.0)

func tick(dt: float, players: Dictionary) -> void:
	for i in count:
		if used[i] != 0:
			near_id[i] = -1
			continue
		var r := radius(i)
		var who := -1
		var bd := r * r
		for id in players:
			var pl: PlayerState = players[id]
			if pl.alive and pl.pos.distance_squared_to(pos[i]) <= bd:
				bd = pl.pos.distance_squared_to(pos[i])
				who = id
		near_id[i] = who
		if who < 0:
			var loss := DECAY if kind[i] == Kind.CHARGE else 2.0   # the curse hold drops fast: you have to commit
			fill[i] = maxf(0.0, fill[i] - dt * loss)
			continue
		fill[i] += dt
		if fill[i] >= need(i):
			fill[i] = need(i)
			used[i] = 1
			if kind[i] == Kind.CHARGE:
				charged.emit(i, who)
			else:
				cursed.emit(i, who)
			return   # a pick may pause the sim: re-evaluate the rest next tick
