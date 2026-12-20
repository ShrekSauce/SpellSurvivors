extends RefCounted
## Plug-in looks for composed fusions: a payload with "look": "<name>" emits the fx event "kit_<name>"; VfxDirector plays it here
## when the name is listed in LOOKS (one file per phase-2 batch, so batches never edit vfx_director.gd). Visual only, every peer.

const LOOKS := ["ring_pop", "frost"]

func play(look: String, pos: Vector2, _dir: Vector2, size: float, _time: float, col: Color, level: int) -> void:
	match look:
		"ring_pop":   # a thin ring and a small flash
			Vfx.play("nova_cast", pos, {"radius": size, "color": col.lightened(0.25), "level": 1})
			Vfx.play("bolt_hit", pos, {"color": col, "level": level, "height": 0.6, "size": clampf(size * 0.5, 0.3, 1.5)})
		"frost":      # an icy puff
			Vfx.play("nova_cast", pos, {"radius": size, "color": Color(0.75, 0.9, 1.0), "level": level})
