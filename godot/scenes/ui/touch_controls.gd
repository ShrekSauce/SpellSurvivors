class_name TouchControls
extends CanvasLayer
## On-screen controls for phones (and `--touch` on desktop, where the mouse stands in for a finger):
## a floating joystick (left half: appears under the thumb, with a dead zone), a small PAUSE button top-right.
## Each finger is tracked by its touch index. The joystick writes TouchMode.move; LocalInput turns it into the same
## InputCommand the keyboard produces. Hidden / inert while any overlay (level-up, chest, pause, end screen) is up.

signal pause_pressed

const NAVY := Color("#202340")
const GOLD := Color("#ffd23f")
const CYAN := Color("#53ecff")
const STICK_R := 96.0          # base ring radius (viewport units)
const DEAD := 0.18             # fraction of the radius with no output
const PAUSE_SIZE := 52.0
const ABILITY_SIZE := 92.0     # the Dash / Blink button (only drawn while the tome is held)
const MOUSE_IDX := -100        # `--touch` on desktop: the real mouse acts as one finger

var pause_menu: PauseMenu      # set by main.gd, only used to know when the pause menu is open
var stats: StatsOverlay        # set by main.gd: a tap on the slot HUD pins the stats panel, its ME | TEAM chip switches
var _canvas: Control
var _joy_idx := -999
var _joy_origin := Vector2.ZERO
var _joy_pos := Vector2.ZERO
var _pause_idx := -999
var _stats_idx := -999
var _stats_chip := false
var _ability_idx := -999
var _was_blocked := false

func _ready() -> void:
	layer = 5   # over the HUD (1), under the level-up / chest / pause layers (10+)
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_controls)
	add_child(_canvas)
	TouchMode.apply_safe(_canvas)
	if "--touch-demo" in OS.get_cmdline_user_args():   # dev screenshots: a thumb held down-left
		_joy_idx = 77
		_joy_origin = Vector2(220, 520)
		_joy_pos = Vector2(280, 490)
		_update_stick()

func _exit_tree() -> void:
	_release_all()

func _blocked() -> bool:
	return Sim.paused or Sim.paused_for_levelup or Sim.victory_wait or Sim.run_state != Sim.RunState.RUNNING \
		or (pause_menu != null and pause_menu.visible)

func _view() -> Rect2:
	return Rect2(Vector2.ZERO, _canvas.size)   # the safe-area rect, in canvas coordinates

func _pause_rect() -> Rect2:
	var v := _view()
	return Rect2(v.end.x - PAUSE_SIZE - 16.0, v.position.y + 104.0, PAUSE_SIZE, PAUSE_SIZE)

## The local wizard when it holds the Dash or Blink tome, else null.
func _ability_player() -> PlayerState:
	var p: PlayerState = Sim.players.get(Sim.local_player_id)
	return p if p != null and p.has_ability() else null

func _ability_rect() -> Rect2:
	var v := _view()
	return Rect2(v.end.x - ABILITY_SIZE - 44.0, v.end.y - ABILITY_SIZE - 64.0, ABILITY_SIZE, ABILITY_SIZE)

func _release_all() -> void:
	_ability_idx = -999
	_joy_idx = -999
	_pause_idx = -999
	_stats_idx = -999
	TouchMode.move = Vector2.ZERO

func _process(_delta: float) -> void:
	var b := _blocked()
	if b != _was_blocked:
		_was_blocked = b
		if b:
			_release_all()
	_canvas.visible = not b
	if not b:
		_canvas.queue_redraw()

func _input(event: InputEvent) -> void:
	if _blocked():
		return
	var idx := -999
	var pos := Vector2.ZERO
	var down := false
	var kind := 0   # 1 press/release, 2 drag
	if event is InputEventScreenTouch:
		idx = event.index
		pos = _to_canvas(event.position)
		down = event.pressed
		kind = 1
	elif event is InputEventScreenDrag:
		idx = event.index
		pos = _to_canvas(event.position)
		kind = 2
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		idx = MOUSE_IDX
		pos = _to_canvas(event.position)
		down = event.pressed
		kind = 1
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		idx = MOUSE_IDX
		pos = _to_canvas(event.position)
		kind = 2
	if kind == 0:
		return
	if kind == 2:
		if idx == _joy_idx:
			_joy_pos = pos
			_update_stick()
			get_viewport().set_input_as_handled()
		return
	if down:
		if _ability_idx == -999 and _ability_player() != null and _ability_rect().grow(14.0).has_point(pos):
			_ability_idx = idx
			TouchMode.ability_queued = true
		elif _pause_rect().grow(10.0).has_point(pos) and _pause_idx == -999:
			_pause_idx = idx
		elif stats != null and _stats_idx == -999 and (stats.chip_rect().grow(10.0).has_point(pos) or StatsOverlay.TAP_RECT.has_point(pos)):
			_stats_idx = idx
			_stats_chip = stats.chip_rect().grow(10.0).has_point(pos)
		elif _joy_idx == -999 and pos.x < get_viewport().get_visible_rect().size.x * 0.5:
			_joy_idx = idx
			_joy_origin = pos
			_joy_pos = pos
			_update_stick()
		else:
			return
		get_viewport().set_input_as_handled()
	else:
		if idx == _joy_idx:
			_joy_idx = -999
			TouchMode.move = Vector2.ZERO
		elif idx == _ability_idx:
			_ability_idx = -999
		elif idx == _stats_idx:
			_stats_idx = -999
			if _stats_chip:
				if stats.chip_rect().grow(10.0).has_point(pos):
					stats.touch_chip()
			elif StatsOverlay.TAP_RECT.has_point(pos):
				stats.touch_tap()
		elif idx == _pause_idx:
			_pause_idx = -999
			if _pause_rect().grow(10.0).has_point(pos):
				pause_pressed.emit()
		else:
			return
		get_viewport().set_input_as_handled()

func _to_canvas(p: Vector2) -> Vector2:
	return p - _canvas.global_position   # event positions are already viewport units; subtract the safe-area offset

func _update_stick() -> void:
	var d := _joy_pos - _joy_origin
	var f := minf(d.length() / STICK_R, 1.0)
	if f < DEAD:
		TouchMode.move = Vector2.ZERO
	else:
		TouchMode.move = d.normalized() * ((f - DEAD) / (1.0 - DEAD))

func _draw_controls() -> void:
	var c := _canvas
	# joystick
	if _joy_idx != -999:
		var knob := _joy_origin + (_joy_pos - _joy_origin).limit_length(STICK_R)
		c.draw_circle(_joy_origin, STICK_R, Color(NAVY, 0.38))
		c.draw_arc(_joy_origin, STICK_R, 0.0, TAU, 48, Color(CYAN, 0.7), 4.0, true)
		c.draw_circle(_joy_origin, STICK_R * DEAD, Color(1, 1, 1, 0.10))
		c.draw_circle(knob, 44.0, Color(NAVY, 0.75))
		c.draw_arc(knob, 44.0, 0.0, TAU, 40, Color(CYAN, 0.95), 4.0, true)
	_draw_ability(c)
	# pause
	var pr := _pause_rect()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(NAVY, 0.6)
	sb.border_color = Color(1, 1, 1, 0.6)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	c.draw_style_box(sb, pr)
	for k in 2:
		c.draw_rect(Rect2(pr.position + Vector2(15.0 + k * 14.0, 13.0), Vector2(8, 26)), Color(1, 1, 1, 0.85), true)

## The Dash / Blink button: the tome's icon on a round navy disc, a dark pie that drains with the cooldown and the seconds left.
func _draw_ability(c: Control) -> void:
	var p := _ability_player()
	if p == null:
		return
	var r := _ability_rect()
	var ctr := r.get_center()
	var rad := ABILITY_SIZE * 0.5
	var ready := p.dash_cd_left <= 0.0
	var held := _ability_idx != -999
	c.draw_circle(ctr, rad, Color(NAVY, 0.72 if not held else 0.9))
	var def := Sim.stat_def("blink" if p.can_blink else "dash")
	if def != null and def.icon != null:
		var ir := Rect2(ctr - Vector2(rad, rad) * 0.7, Vector2(rad, rad) * 1.4)
		c.draw_texture_rect(def.icon, ir, false, Color(1, 1, 1, 1.0 if ready else 0.55))
	if not ready and p.ability_cd > 0.0:
		var frac := clampf(p.dash_cd_left / p.ability_cd, 0.0, 1.0)
		var pts := PackedVector2Array([ctr])
		var n := 28
		for k in n + 1:
			var a := -PI * 0.5 + TAU * frac * (float(k) / n)
			pts.append(ctr + Vector2(cos(a), sin(a)) * (rad - 3.0))
		if pts.size() > 2:
			c.draw_colored_polygon(pts, Color(0, 0, 0, 0.5))
		var f := ThemeDB.fallback_font
		var txt := "%.1f" % p.dash_cd_left
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		c.draw_string_outline(f, ctr + Vector2(-w * 0.5, 9.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, NAVY)
		c.draw_string(f, ctr + Vector2(-w * 0.5, 9.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	c.draw_arc(ctr, rad, 0.0, TAU, 40, Color(GOLD if ready else Color(1, 1, 1, 0.5), 1.0), 4.0, true)
