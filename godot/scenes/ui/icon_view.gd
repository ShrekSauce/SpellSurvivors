class_name IconView
extends Control
## Placeholder card icon: a coloured, outlined glyph picked by `shape`.
## If a real Texture2D is supplied it is drawn instead.

const INK := Color("#222222")

var shape := "bolt"
var color := Color.WHITE
var texture: Texture2D

func _draw() -> void:
	if texture:
		draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
		return
	var s := size
	match shape:
		"bolt":
			_poly([Vector2(0.58, 0.05), Vector2(0.24, 0.56), Vector2(0.46, 0.56),
				Vector2(0.38, 0.95), Vector2(0.76, 0.40), Vector2(0.53, 0.40)])
		"orbit":
			var c := s / 2.0
			draw_arc(c, s.x * 0.3, 0, TAU, 40, INK, 3.0)
			draw_circle(c, s.x * 0.1, color)
			for k in 3:
				var p := c + Vector2.from_angle(k * TAU / 3.0 - 1.2) * s.x * 0.3
				draw_circle(p, s.x * 0.12, INK)
				draw_circle(p, s.x * 0.09, color)
		"nova":
			var c := s / 2.0
			draw_arc(c, s.x * 0.36, 0, TAU, 40, INK, 12.0)
			draw_arc(c, s.x * 0.36, 0, TAU, 40, color, 6.0)
			draw_circle(c, s.x * 0.12, color)
		"boots":
			_poly([Vector2(0.2, 0.15), Vector2(0.55, 0.15), Vector2(0.55, 0.55),
				Vector2(0.85, 0.65), Vector2(0.85, 0.85), Vector2(0.2, 0.85)])
		"heart":
			var r := s.x * 0.22
			draw_circle(Vector2(0.33, 0.38) * s, r + 3, INK)
			draw_circle(Vector2(0.67, 0.38) * s, r + 3, INK)
			_poly([Vector2(0.1, 0.45), Vector2(0.5, 0.88), Vector2(0.9, 0.45)])
			draw_circle(Vector2(0.33, 0.38) * s, r, color)
			draw_circle(Vector2(0.67, 0.38) * s, r, color)
		"magnet":
			var c := Vector2(0.5, 0.45) * s
			draw_arc(c, s.x * 0.3, PI, TAU, 24, INK, 20.0)
			draw_arc(c, s.x * 0.3, PI, TAU, 24, color, 13.0)
			for x in [0.2, 0.8]:
				draw_rect(Rect2(Vector2(x - 0.07, 0.45) * s, Vector2(0.14, 0.38) * s), color)
				draw_rect(Rect2(Vector2(x - 0.07, 0.45) * s, Vector2(0.14, 0.38) * s), INK, false, 3.0)
		"clock":
			var c := s / 2.0
			draw_circle(c, s.x * 0.4, INK)
			draw_circle(c, s.x * 0.34, color)
			draw_line(c, c + Vector2(0, -0.24) * s, INK, 4.0)
			draw_line(c, c + Vector2(0.16, 0.06) * s, INK, 4.0)
		_:
			draw_circle(s / 2.0, s.x * 0.38, INK)
			draw_circle(s / 2.0, s.x * 0.32, color)

func _poly(pts: Array) -> void:
	var packed := PackedVector2Array()
	for p in pts:
		packed.append(p * size)
	draw_colored_polygon(packed, color)
	packed.append(packed[0])
	draw_polyline(packed, INK, 3.0, true)
