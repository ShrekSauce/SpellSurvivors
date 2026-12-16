class_name PlayerStats
extends RefCounted
## Per-player run statistics (kept per player so a co-op scoreboard can use them later).

var kills := 0
var damage_by_spell := {}     # spell id -> damage dealt
var damage_taken := 0.0
var killed_by_type := -1      # enemy type id that landed the killing blow, -1 = alive
var died_at := -1.0           # run time (s) of death, -1 = alive

func add_damage(spell_id: String, amount: float) -> void:
	damage_by_spell[spell_id] = damage_by_spell.get(spell_id, 0.0) + amount

func damage_dealt() -> float:
	var total := 0.0
	for v in damage_by_spell.values():
		total += v
	return total

func to_dict() -> Dictionary:
	return {"kills": kills, "damage_dealt": damage_dealt(), "damage_taken": damage_taken,
		"damage_by_spell": damage_by_spell.duplicate(), "killed_by_type": killed_by_type,
		"died_at": died_at}
