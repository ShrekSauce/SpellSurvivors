class_name InputCommand
extends RefCounted
## One player's input for one sim tick. The only way input reaches the Sim.
## move is in WORLD space (x, z mapped to Vector2 x, y), length <= 1.

var move: Vector2 = Vector2.ZERO
var dash: bool = false

static func make(p_move: Vector2 = Vector2.ZERO, p_dash: bool = false) -> InputCommand:
	var c := InputCommand.new()
	c.move = p_move.limit_length(1.0)
	c.dash = p_dash
	return c

## Compact form for future network transport.
func to_dict() -> Dictionary:
	return {"m": move, "d": dash}

static func from_dict(d: Dictionary) -> InputCommand:
	return make(d.get("m", Vector2.ZERO), d.get("d", false))
