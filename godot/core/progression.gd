class_name Progression
extends RefCounted
## Team-wide XP pool and level. Curve lives in ProgressionConfig.

var level := 1
var xp := 0.0
var xp_to_next := 0.0
var _cfg: ProgressionConfig

func _init(cfg: ProgressionConfig) -> void:
	_cfg = cfg
	xp_to_next = cfg.xp_to_next(1)

## Adds XP and returns how many levels were gained.
func add_xp(amount: float) -> int:
	xp += amount
	var gained := 0
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		gained += 1
		xp_to_next = _cfg.xp_to_next(level)
	return gained
