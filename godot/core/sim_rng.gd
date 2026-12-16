class_name SimRng
extends RefCounted
## Seeded, deterministic RNG wrapper. Use named streams (waves, drops, cards)
## derived from the run seed so hosts and clients can match.

var _rng := RandomNumberGenerator.new()

func _init(p_seed: int = 0) -> void:
	_rng.seed = p_seed

static func stream(run_seed: int, name: String) -> SimRng:
	return SimRng.new(hash(name) ^ run_seed)

func randf() -> float:
	return _rng.randf()

func randf_range(a: float, b: float) -> float:
	return _rng.randf_range(a, b)

func randi_range(a: int, b: int) -> int:
	return _rng.randi_range(a, b)

func pick(arr: Array):
	return arr[_rng.randi() % arr.size()] if not arr.is_empty() else null

func unit_circle() -> Vector2:
	return Vector2.from_angle(_rng.randf() * TAU)
