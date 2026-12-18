class_name PlayerStats
extends RefCounted
## Per-player run statistics (kept per player so a co-op scoreboard can use them later).

var kills := 0
var damage_by_spell := {}     # spell id -> damage dealt
var damage_taken := 0.0
var taken_by_type := {}       # enemy type id -> damage taken from it (balance tooling: the BOT summary prints it; not networked)
var killed_by_type := -1      # enemy type id that landed the killing blow, -1 = alive
var died_at := -1.0           # run time (s) of death, -1 = alive
var fusions := 0              # spells this player fused this run (meta unlock: Volt)
var evolved: Array = []       # base spell ids this player evolved this run (meta unlock: Dusk)

## Rolling DPS (the in-run stats overlay): per source, WINDOW one-second buckets in a ring. Sim.roll_stats() advances
## `_sec` once a second and clears the bucket it enters, so adding a hit is two dictionary reads and one array add.
const WINDOW := 10
var _ring := {}               # spell id -> PackedFloat32Array(WINDOW)
var _sec := 0                 # whole run second the ring is at
var _last_id := "\u0001"       # add_damage's one-entry cache (an id that never occurs)
var _last_ring := PackedFloat32Array()

func add_damage(spell_id: String, amount: float) -> void:
	damage_by_spell[spell_id] = damage_by_spell.get(spell_id, 0.0) + amount
	if spell_id != _last_id:   # a blast or an orbit hits many enemies in a row: remember the last source's ring
		var r: PackedFloat32Array = _ring.get(spell_id, PackedFloat32Array())
		if r.is_empty():
			r.resize(WINDOW)
			_ring[spell_id] = r
		_last_id = spell_id
		_last_ring = r
	var ring: PackedFloat32Array = _ring[spell_id]   # packed arrays are values in GDScript: write through the dictionary
	ring[_sec % WINDOW] += amount
	_ring[spell_id] = ring

## Advances the ring to run second `sec` (called by Sim once per second): the bucket entered is emptied.
func roll(sec: int) -> void:
	var gap := mini(sec - _sec, WINDOW)
	for k in range(1, gap + 1):
		var idx := (_sec + k) % WINDOW
		for id in _ring:
			var r: PackedFloat32Array = _ring[id]
			r[idx] = 0.0
	_sec = sec

## Damage per second of one source over the last ~10 s. `t` = run time in seconds (sets the partial current second).
func dps_of(spell_id: String, t: float) -> float:
	var r: PackedFloat32Array = _ring.get(spell_id, PackedFloat32Array())
	if r.is_empty():
		return 0.0
	var sum := 0.0
	for v in r:
		sum += v
	return sum / dps_window(t)

## All sources together.
func dps_total(t: float) -> float:
	var sum := 0.0
	for id in _ring:
		for v in (_ring[id] as PackedFloat32Array):
			sum += v
	return sum / dps_window(t)

## Seconds the ring covers at run time `t`: the previous WINDOW-1 whole seconds plus the part of this one (min 1 s).
static func dps_window(t: float) -> float:
	return maxf(1.0, minf(WINDOW - 1 + (t - floorf(t)), t))

func damage_dealt() -> float:
	var total := 0.0
	for v in damage_by_spell.values():
		total += v
	return total

func to_dict() -> Dictionary:
	return {"kills": kills, "damage_dealt": damage_dealt(), "damage_taken": damage_taken,
		"damage_by_spell": damage_by_spell.duplicate(), "killed_by_type": killed_by_type,
		"died_at": died_at, "fusions": fusions, "evolved": evolved.duplicate()}
