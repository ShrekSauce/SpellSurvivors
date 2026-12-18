class_name CoopScaling
extends RefCounted
## Co-op difficulty scaling: every multiplier lives in this one table, indexed by the run's player count (1..4).
## Row 1 is all 1.0, so a solo run takes exactly the same numbers as before this table existed.
## The count is fixed when the run starts (see Sim.run_players); a disconnect later does not lower it.

const MAX_PLAYERS := 4
## Enemy count the scaled quota may reach (the hard cap is WaveConfig.max_alive = 600). Above this the extra
## difficulty moves into HP instead, so snapshots, the spatial hash and the MultiMesh stay inside their budget.
const COUNT_CAP := 540

## Per player count n = 1..4 (index n - 1):
const HP := [1.0, 1.8, 2.6, 3.4]         # ordinary enemy HP, x(1 + 0.8 (n-1)); was 1.6 / 2.2 / 2.8 before the lives pass (bots won 12/12)
const ELITE_HP := [1.0, 1.8, 2.6, 3.4]   # elite HP, x(1 + 0.8 (n-1))
const BOSS_HP := [1.0, 1.75, 2.5, 3.25]  # boss HP, x(1 + 0.75 (n-1)): below x n, since a spread-out team never all hits it
const SPAWN := [1.0, 1.5, 2.0, 2.5]      # alive quota, spawn rate and ambush pack size, x(1 + 0.5 (n-1)); was 1.35 / 1.7 / 2.05
const XP := [1.0, 0.68, 0.52, 0.42]       # XP per gem, x1/(1 + 0.33 (n-1)): keeps the shared level pace near solo
## Items per chest, x this (never below 1 item). A co-op team opens about 2.6x the chests of a solo run at 4 players (more elites,
## more gold) and every wizard gets the full reward, so without it the first fusion came at 3:30 instead of ~9:30 (pacing pass 2026-12-18).
const CHEST := [1.0, 0.6, 0.4, 0.33]

static func _at(table: Array, n: int) -> float:
	return table[clampi(n, 1, MAX_PLAYERS) - 1]

static func hp(n: int) -> float:
	return _at(HP, n)

static func elite_hp(n: int) -> float:
	return _at(ELITE_HP, n)

static func boss_hp(n: int) -> float:
	return _at(BOSS_HP, n)

static func spawn(n: int) -> float:
	return _at(SPAWN, n)

static func xp(n: int) -> float:
	return _at(XP, n)

static func chest(n: int) -> float:
	return _at(CHEST, n)

## The count multiplier actually applied at a solo quota of `quota`: the full SPAWN factor, less when the scaled quota
## would pass COUNT_CAP (never below 1, so a solo quota already above the cap is left alone).
static func count_ratio(n: int, quota: int) -> float:
	var s := spawn(n)
	if s <= 1.0 or quota <= 0:
		return 1.0
	return maxf(1.0, minf(s, float(COUNT_CAP) / quota))
