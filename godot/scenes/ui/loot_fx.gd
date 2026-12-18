class_name LootFx
extends Control
## Cheap 2D particle layer for the chest reveal: sparks, falling gold coins, expanding rings and (rays mode) a slowly
## turning fan of light behind the reels. Presentation only. Particle counts go through GraphicsPreset.vfx_amount.

const MAX_PARTICLES := 420

var rays_mode := false
var rays_color := Color("#ffd23f")
var rays_center := Vector2(640, 360)
var _rays_alpha := 0.0
var _rays_target := 0.0
var _rot := 0.0
var _p: Array[Dictionary] = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func clear() -> void:
	_p.clear()
	_rays_alpha = 0.0
	_rays_target = 0.0
	queue_redraw()

func set_rays(on: bool, col := Color("#ffd23f")) -> void:
	_rays_target = 1.0 if on else 0.0
	rays_color = col

func burst(pos: Vector2, col: Color, n: int, speed: float, rainbow := false) -> void:
	n = GraphicsPreset.vfx_amount(n)
	for i in n:
		if _p.size() >= MAX_PARTICLES:
			return
		var a := randf() * TAU
		var v := Vector2.from_angle(a) * speed * randf_range(0.35, 1.0)
		var c := col
		if rainbow:
			c = Color.from_hsv(randf(), 0.55, 1.0)
		elif randf() < 0.3:
			c = col.lerp(Color.WHITE, 0.6)
		_p.append({"k": 0, "p": pos, "v": v, "g": 520.0, "life": randf_range(0.45, 0.95), "max": 0.95,
			"c": c, "s": randf_range(4.0, 9.0), "r": randf() * TAU, "vr": randf_range(-8.0, 8.0)})
	set_process(true)

func ring(pos: Vector2, col: Color, radius: float, time := 0.45) -> void:
	_p.append({"k": 2, "p": pos, "v": Vector2.ZERO, "g": 0.0, "life": time, "max": time, "c": col, "s": radius,
		"r": 0.0, "vr": 0.0})
	set_process(true)

## Coins that rain down between x0 and x1 (view units).
func coins(x0: float, x1: float, n: int) -> void:
	n = GraphicsPreset.vfx_amount(n)
	for i in n:
		if _p.size() >= MAX_PARTICLES:
			return
		_p.append({"k": 1, "p": Vector2(randf_range(x0, x1), randf_range(-120.0, -10.0)),
			"v": Vector2(randf_range(-40.0, 40.0), randf_range(40.0, 200.0)), "g": 900.0,
			"life": randf_range(1.0, 1.8) + i * 0.0, "max": 1.8, "c": Color("#ffd23f"),
			"s": randf_range(11.0, 17.0), "r": randf() * TAU, "vr": randf_range(6.0, 14.0)})
	set_process(true)

func _process(delta: float) -> void:
	_rot += delta * 0.22
	_rays_alpha = move_toward(_rays_alpha, _rays_target, delta * 2.0)
	var i := 0
	while i < _p.size():
		var q: Dictionary = _p[i]
		q["life"] -= delta
		if q["life"] <= 0.0:
			_p.remove_at(i)
			continue
		q["v"] = (q["v"] as Vector2) + Vector2(0, q["g"] * delta)
		q["p"] = (q["p"] as Vector2) + (q["v"] as Vector2) * delta
		q["r"] += q["vr"] * delta
		i += 1
	queue_redraw()
	if _p.is_empty() and _rays_alpha <= 0.0 and _rays_target <= 0.0:
		set_process(false)

func _draw() -> void:
	if _rays_alpha > 0.01:
		var n := 14
		for i in n:
			var a0 := _rot + i * TAU / n
			var a1 := a0 + TAU / n * 0.45
			var r := 900.0
			var col := Color(rays_color, 0.16 * _rays_alpha)
			var c0 := Color(rays_color, 0.0)
			draw_polygon(PackedVector2Array([rays_center, rays_center + Vector2.from_angle(a0) * r, rays_center + Vector2.from_angle(a1) * r]),
				PackedColorArray([col, c0, c0]))
	for q in _p:
		var t: float = clampf(q["life"] / q["max"], 0.0, 1.0)
		var p: Vector2 = q["p"]
		match q["k"]:
			0:
				var s: float = q["s"] * (0.4 + 0.6 * t)
				var c: Color = q["c"]
				c.a = clampf(t * 1.6, 0.0, 1.0)
				var r: float = q["r"]
				draw_colored_polygon(PackedVector2Array([p + Vector2.from_angle(r) * s, p + Vector2.from_angle(r + PI / 2.0) * s * 0.55,
					p + Vector2.from_angle(r + PI) * s, p + Vector2.from_angle(r - PI / 2.0) * s * 0.55]), c)
			1:
				var sx: float = absf(cos(float(q["r"]))) * float(q["s"])
				var sy: float = q["s"]
				var pts := PackedVector2Array()
				for k in 12:
					pts.append(p + Vector2(cos(k * TAU / 12.0) * maxf(sx, 2.0), sin(k * TAU / 12.0) * sy))
				var a := clampf(t * 3.0, 0.0, 1.0)
				draw_colored_polygon(pts, Color("#c98f1a", a))
				var pts2 := PackedVector2Array()
				for k in 12:
					pts2.append(p + Vector2(cos(k * TAU / 12.0) * maxf(sx * 0.7, 1.0), sin(k * TAU / 12.0) * sy * 0.7))
				draw_colored_polygon(pts2, Color("#ffe58a", a))
			2:
				var rad: float = q["s"] * (1.0 - t * t)
				var c2: Color = q["c"]
				c2.a = t * 0.9
				draw_arc(p, maxf(rad, 1.0), 0.0, TAU, 48, c2, 6.0 * t + 1.0)
