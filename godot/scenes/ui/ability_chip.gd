class_name AbilityChip
extends Control
## HUD cooldown indicator of the Dash / Blink tome: the tome's icon on a round navy chip, a dark pie that drains while the
## ability recharges with the seconds left in the middle, a gold ring and a small "Space" hint (not on touch devices, where
## the on-screen button does the job) once it is ready. Hidden unless the local wizard holds Dash or Blink. Reads the local
## PlayerState only (on a network client its cooldown comes from the host's snapshots / its own prediction).

const NAVY := Color("#202340")
const GOLD := Color("#ffd23f")
const SIZE := 38.0

func _init() -> void:
	custom_minimum_size = Vector2(SIZE + 60.0, SIZE)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func _player() -> PlayerState:
	var p: PlayerState = Sim.players.get(Sim.local_player_id)
	return p if p != null and p.has_ability() else null

func _process(_delta: float) -> void:
	var p := _player()
	visible = p != null
	if visible:
		queue_redraw()

func _draw() -> void:
	var p := _player()
	if p == null:
		return
	var c := Vector2(SIZE, SIZE) * 0.5
	var rad := SIZE * 0.5 - 2.0
	var ready := p.dash_cd_left <= 0.0
	draw_circle(c, rad, Color(NAVY, 0.85))
	var def := Sim.stat_def("blink" if p.can_blink else "dash")
	if def != null and def.icon != null:
		draw_texture_rect(def.icon, Rect2(c - Vector2(rad, rad) * 0.78, Vector2(rad, rad) * 1.56), false,
			Color(1, 1, 1, 1.0 if ready else 0.5))
	var f := ThemeDB.fallback_font
	if not ready and p.ability_cd > 0.0:
		var frac := clampf(p.dash_cd_left / p.ability_cd, 0.0, 1.0)
		var pts := PackedVector2Array([c])
		var n := 24
		for k in n + 1:
			var a := -PI * 0.5 + TAU * frac * (float(k) / n)
			pts.append(c + Vector2(cos(a), sin(a)) * (rad - 1.5))
		if pts.size() > 2:
			draw_colored_polygon(pts, Color(0, 0, 0, 0.5))
		var txt := "%.1f" % p.dash_cd_left if p.dash_cd_left < 10.0 else "%d" % ceili(p.dash_cd_left)
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_string_outline(f, c + Vector2(-w * 0.5, 5.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, NAVY)
		draw_string(f, c + Vector2(-w * 0.5, 5.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
	var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.008)
	draw_arc(c, rad, 0.0, TAU, 32, Color(GOLD, pulse) if ready else Color(1, 1, 1, 0.45), 2.5, true)
	if ready and Pad.active:   # a pad is in use: the A button (right bumper / trigger also fire it)
		HintLine.draw_glyph(self, "A", Vector2(SIZE + 6.0, c.y - 14.0), 28.0, f)
	elif ready and not TouchMode.enabled():
		draw_string_outline(f, Vector2(SIZE + 6.0, c.y + 5.0), "Space", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, NAVY)
		draw_string(f, Vector2(SIZE + 6.0, c.y + 5.0), "Space", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#ffeaa0"))
