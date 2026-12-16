class_name AugPips
extends Control
## Augment slots of one spell as little diamonds: a filled, coloured one per augment the spell holds and a hollow one
## for each free slot. `offer_id` draws a translucent preview of an augment about to be added in the next free slot.
## Used on the HUD spell icons and on spell upgrade / augment cards.

var augments: Array = []
var slots := Augments.MAX_PER_SPELL
var offer_id := ""
var pip := 12.0          # diamond width / height
var gap := 3.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(p_augments: Array, p_pip := 12.0, p_offer := "") -> AugPips:
	augments = p_augments
	pip = p_pip
	offer_id = p_offer
	custom_minimum_size = Vector2(slots * pip + (slots - 1) * gap, pip + 2.0)
	size = custom_minimum_size
	if not augments.is_empty():
		var names: Array = augments.map(func(a): return Augments.name_of(a))
		tooltip_text = ", ".join(names)
	queue_redraw()
	return self

func _draw() -> void:
	var navy := CardPalette.NAVY
	for k in slots:
		var x := k * (pip + gap)
		var c := Vector2(x + pip / 2.0, pip / 2.0 + 1.0)
		var h := pip / 2.0
		var pts := PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, 0), c + Vector2(0, h), c + Vector2(-h, 0)])
		var loop := pts.duplicate()
		loop.append(pts[0])
		if k < augments.size():
			draw_colored_polygon(pts, Augments.color_of(augments[k]))
			draw_polyline(loop, navy, 2.0, true)
		elif k == augments.size() and offer_id != "":
			draw_colored_polygon(pts, Color(Augments.color_of(offer_id), 0.55))
			draw_polyline(loop, Color.WHITE, 2.0, true)
		else:
			draw_colored_polygon(pts, Color(0, 0, 0, 0.35))
			draw_polyline(loop, Color(1, 1, 1, 0.45), 1.5, true)
