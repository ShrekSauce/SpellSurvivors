class_name CoopStatus
extends CanvasLayer
## Co-op HUD extras (M2), added by main.gd only in a network game:
##   - top right, under the gold pill: the shared-lives heart and one small pill per teammate (colour chip, name, a short HP bar,
##     or Down / Landing / Left). Small on purpose: they must not cover the Tab stats panel on the left, the timer in the middle
##     or the touch buttons (touch mode starts the column below the pause button);
##   - the local wizard's own "you are down" panel with the revive bar, while it lies in its revive circle;
##   - while the team is paused on picks: a row of "Choosing... / Ready" chips at the top, and when this player has
##     already answered, a "WAITING FOR TEAMMATES" banner with the slowest timer.
## Reads Sim, Net.pick_status and the roster; writes nothing.

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const READY := Color("#8fd16a")
const COLUMN_TOP := 100.0          # the column's top edge: under the gold pill (the HP bar is at 26, the pill at 58)
const COLUMN_RIGHT := 20.0
const TOUCH_BUTTONS_BOTTOM := 166.0 + 52.0   # the touch pause button (TouchControls._pause_rect(), y 104) and the touch emote button under it (EmoteLayer, y 166) end here
const BAR_W := 58.0
const BAR_H := 8.0

var _root: Control
var _team: VBoxContainer
var _team_rows: Dictionary = {}   # player id -> [row, name label, bar, status label]
var _chips: HBoxContainer
var _chip_nodes: Dictionary = {}  # player id -> [panel, label]
var _wait: PanelContainer
var _wait_label: Label
# Shared life pool (2026-12-18): a heart and the number, a small regain countdown, a pulse when it changes.
var _lives_panel: PanelContainer
var _lives_heart: Control
var _lives_num: Label
var _lives_sub: Label
var _lives_pulse := 0.0
var _lives_dir := 0
var _lives_seen := -1
# The local wizard's own down panel (revive bar).
var _down: PanelContainer
var _down_title: Label
var _down_sub: Label
var _down_bar: ProgressBar

func _ready() -> void:
	layer = 11   # over the level-up cards (10), so the chips stay visible while choosing
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	TouchMode.apply_safe(_root)
	_team = VBoxContainer.new()
	_team.anchor_left = 1.0
	_team.anchor_right = 1.0
	_team.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_team.offset_right = -COLUMN_RIGHT
	_team.offset_top = COLUMN_TOP
	_team.add_theme_constant_override("separation", 4)
	_team.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_team)
	_build_lives()
	_build_down()
	Sim.lives_changed.connect(_on_lives_changed)
	_chips = HBoxContainer.new()
	_chips.alignment = BoxContainer.ALIGNMENT_CENTER
	_chips.anchor_right = 1.0
	_chips.offset_top = 148   # between the LEVEL UP subtitle and the cards
	_chips.add_theme_constant_override("separation", 10)
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_chips)
	_wait = PanelContainer.new()
	_wait.theme_type_variation = "HudPill"
	_wait.anchor_left = 0.5
	_wait.anchor_right = 0.5
	_wait.anchor_top = 0.42
	_wait.anchor_bottom = 0.42
	_wait.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_wait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_label = Label.new()
	_wait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait_label.add_theme_font_size_override("font_size", 34)
	_wait_label.add_theme_color_override("font_color", Color.WHITE)
	_wait_label.add_theme_color_override("font_outline_color", NAVY)
	_wait_label.add_theme_constant_override("outline_size", 10)
	_wait.add_child(_wait_label)
	_root.add_child(_wait)
	_wait.visible = false

var _prog_prev := 0.0
var _prog_up := 0.0   # seconds left of "somebody is reviving you" after the bar last rose (a helper on the circle's rim must not flicker the text)

func _process(delta: float) -> void:
	_team.offset_top = (TOUCH_BUTTONS_BOTTOM + 10.0) if TouchMode.enabled() else COLUMN_TOP
	_prog_up = maxf(0.0, _prog_up - delta)
	_update_lives(delta)
	_update_team()
	_update_down()
	_update_chips()

## A slim dark pill for the top-right column (smaller than the theme's HudPill, which is sized for the big readouts).
func _slim_pill() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(NAVY, 0.78)
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _build_lives() -> void:
	_lives_panel = _slim_pill()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lives_panel.add_child(row)
	_lives_heart = Control.new()
	_lives_heart.custom_minimum_size = Vector2(20, 17)
	_lives_heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lives_heart.draw.connect(_draw_heart)
	row.add_child(_lives_heart)
	_lives_num = Label.new()
	_lives_num.add_theme_font_size_override("font_size", 20)
	_lives_num.add_theme_color_override("font_color", Color.WHITE)
	_lives_num.add_theme_color_override("font_outline_color", NAVY)
	_lives_num.add_theme_constant_override("outline_size", 6)
	_lives_num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_lives_num)
	_lives_sub = Label.new()
	_lives_sub.add_theme_font_size_override("font_size", 12)
	_lives_sub.add_theme_color_override("font_color", Color("#cfd2f5"))
	_lives_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_lives_sub)
	_team.add_child(_lives_panel)

## The green fill of a revive bar (the HP bar's own fill is red, so a colour tint would turn it brown).
func _revive_fill() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#6fe08c")
	sb.set_corner_radius_all(5)
	return sb

func _build_down() -> void:
	_down = PanelContainer.new()
	_down.theme_type_variation = "HudPill"
	_down.anchor_left = 0.5
	_down.anchor_right = 0.5
	_down.anchor_top = 0.74
	_down.anchor_bottom = 0.74
	_down.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_down.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_down.add_child(box)
	_down_title = Label.new()
	_down_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_down_title.add_theme_font_size_override("font_size", 28)
	_down_title.add_theme_color_override("font_color", Color.WHITE)
	_down_title.add_theme_color_override("font_outline_color", NAVY)
	_down_title.add_theme_constant_override("outline_size", 8)
	_down_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_down_title)
	_down_bar = ProgressBar.new()
	_down_bar.theme_type_variation = "HpBar"
	_down_bar.show_percentage = false
	_down_bar.min_value = 0.0
	_down_bar.max_value = 1.0
	_down_bar.custom_minimum_size = Vector2(300, 14)
	_down_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_down_bar.add_theme_stylebox_override("fill", _revive_fill())
	_down_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_down_bar)
	_down_sub = Label.new()
	_down_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_down_sub.add_theme_font_size_override("font_size", 16)
	_down_sub.add_theme_color_override("font_color", Color("#cfd2f5"))
	_down_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_down_sub)
	_root.add_child(_down)
	_down.visible = false

func _on_lives_changed(_n: int, delta: int) -> void:
	if delta != 0:
		_lives_pulse = 1.0
		_lives_dir = delta

func _update_lives(delta: float) -> void:
	_lives_panel.visible = Sim.players.size() > 1
	if _lives_seen >= 0 and Sim.lives != _lives_seen and _lives_pulse <= 0.0:   # a client: the count arrives in snapshots
		_on_lives_changed(Sim.lives, signi(Sim.lives - _lives_seen))
	_lives_seen = Sim.lives
	_lives_pulse = maxf(0.0, _lives_pulse - delta * 1.6)
	_lives_num.text = "%d" % Sim.lives
	var cfg := PlayerState.CONFIG
	if Sim.lives < cfg.coop_lives:
		var left := ceili(cfg.coop_life_regen_s - Sim.lives_timer)
		_lives_sub.text = "+1 in %d:%02d" % [left / 60, left % 60]
	else:
		_lives_sub.text = ""
	var warn := Sim.lives <= 2
	_lives_num.add_theme_color_override("font_color", Color("#ff6a5a") if warn else Color.WHITE)
	_lives_heart.pivot_offset = _lives_heart.size * 0.5
	_lives_heart.scale = Vector2.ONE * (1.0 + 0.45 * _lives_pulse)
	_lives_heart.modulate = Color(1, 1, 1).lerp(Color("#ff4a4a") if _lives_dir < 0 else Color("#7dff9b"), _lives_pulse * 0.8)
	_lives_heart.queue_redraw()

func _draw_heart() -> void:
	var c := Vector2(10, 8.5)
	var pts := PackedVector2Array()
	for k in 28:   # the classic parametric heart, scaled to the 20 x 17 box
		var a := TAU * k / 28.0
		var x := 16.0 * pow(sin(a), 3.0)
		var y := -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))
		pts.append(c + Vector2(x, y) * 0.5)
	var col := Color("#ff4a5e") if Sim.lives > 0 else Color("#6b6f86")
	_lives_heart.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	_lives_heart.draw_polyline(pts, NAVY, 1.5)

func _update_team() -> void:
	for id in Sim.players:
		if id == Sim.local_player_id:
			continue
		var pl: PlayerState = Sim.players[id]
		var r: Array = _team_rows.get(id, [])
		if r.is_empty():
			r = _make_row(id)
			_team_rows[id] = r
		var bar: ProgressBar = r[2]
		var st: Label = r[3]
		var entry := Net.entry_for_slot(id)
		var connected: bool = entry.is_empty() or entry.get("connected", true)   # (no roster entry: an offline run with bot wizards)
		if pl.downed:
			# the bar becomes the revive bar (green) while the wizard lies in the circle
			bar.max_value = 1.0
			bar.value = 1.0 if pl.bleed_left > 0.0 else pl.revive_progress
			bar.add_theme_stylebox_override("fill", _revive_fill())
			st.text = "Landing" if pl.bleed_left > 0.0 else "Down"
			st.add_theme_color_override("font_color", Color("#ff9a8a") if pl.bleed_left <= 0.0 else Color("#b8ffc6"))
		elif not pl.alive:
			bar.max_value = 1.0
			bar.value = 0.0
			bar.remove_theme_stylebox_override("fill")
			st.text = "Dead"
			st.add_theme_color_override("font_color", Color("#c9c9d9"))
		elif not connected:
			bar.max_value = maxf(pl.max_hp, 1.0)
			bar.value = pl.hp
			bar.remove_theme_stylebox_override("fill")
			st.text = "Left"
			st.add_theme_color_override("font_color", Color("#c9c9d9"))
		else:
			bar.max_value = maxf(pl.max_hp, 1.0)
			bar.value = pl.hp
			bar.remove_theme_stylebox_override("fill")
			st.text = ""
		st.visible = st.text != ""
		(r[0] as Control).modulate.a = 1.0 if pl.alive or pl.downed else 0.55
	for id in _team_rows.keys():
		if not Sim.players.has(id):
			(_team_rows[id][0] as Node).queue_free()
			_team_rows.erase(id)

func _make_row(id: int) -> Array:
	var panel := _slim_pill()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var chip := ColorRect.new()
	chip.color = Net.color_of(id)
	chip.custom_minimum_size = Vector2(5, 14)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(chip)
	var name := Label.new()
	name.text = Net.name_of(id)
	name.custom_minimum_size = Vector2(70, 0)
	name.clip_text = true
	name.add_theme_font_size_override("font_size", 13)
	name.add_theme_color_override("font_color", Net.color_of(id))
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name)
	var bar := ProgressBar.new()
	bar.theme_type_variation = "HpBar"
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(BAR_W, BAR_H)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	var st := Label.new()
	st.add_theme_font_size_override("font_size", 12)
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st.visible = false
	row.add_child(st)
	_team.add_child(panel)
	return [panel, name, bar, st]

## The local wizard's own panel while it lies in its revive circle: the bar and what is happening.
func _update_down() -> void:
	var me: PlayerState = Sim.players.get(Sim.local_player_id)
	var show := me != null and me.downed and Sim.run_state == Sim.RunState.RUNNING and not Sim.paused_for_levelup
	_down.visible = show
	if not show:
		return
	if me.bleed_left > 0.0:
		_down_title.text = "Dropping back in"
		_down_bar.value = 1.0
		_down_sub.text = ""
		return
	var helpers := Sim.revive_helpers(me)
	_down_title.text = "You are down"
	_down_bar.value = me.revive_progress
	if me.revive_progress > _prog_prev + 0.0005:
		_prog_up = 0.6
	_prog_prev = me.revive_progress
	if helpers > 1:
		_down_sub.text = "%d helping" % helpers
	elif helpers > 0 or _prog_up > 0.0:
		_down_sub.text = "A teammate is reviving you"
	else:
		_down_sub.text = "A teammate has to stand in your circle"
	if CameraRig.following >= 0 and CameraRig.following != Sim.local_player_id:
		_down_sub.text += "  ·  watching %s" % Net.name_of(CameraRig.following)

func _update_chips() -> void:
	var show := Sim.paused_for_levelup and Sim.players.size() > 1 and Sim.run_state == Sim.RunState.RUNNING
	_chips.visible = show
	if not show:
		_wait.visible = false
		return
	var slowest := 0.0
	for id in Sim.players:
		var c: Array = _chip_nodes.get(id, [])
		if c.is_empty():
			c = _make_chip(id)
			_chip_nodes[id] = c
		var choosing: bool = Net.pick_status.has(id)
		var l: Label = c[1]
		if choosing:
			var left: float = Net.pick_status[id]
			slowest = maxf(slowest, left)
			l.text = "%s  Choosing… %ds" % [Net.name_of(id), ceili(left)]
			l.add_theme_color_override("font_color", Color("#ffe27a"))
		else:
			l.text = "%s  Ready ✓" % Net.name_of(id)
			l.add_theme_color_override("font_color", READY)
	for id in _chip_nodes.keys():
		if not Sim.players.has(id):
			(_chip_nodes[id][0] as Node).queue_free()
			_chip_nodes.erase(id)
	var mine := Net.pick_status.has(Sim.local_player_id) or not Sim.head_for(Sim.local_player_id).is_empty()
	_wait.visible = not mine
	if _wait.visible:
		_wait_label.text = "Waiting for teammates  ·  %ds" % ceili(slowest)

func _make_chip(id: int) -> Array:
	var p := PanelContainer.new()
	p.theme_type_variation = "HudPill"
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	var dot := ColorRect.new()
	dot.color = Net.color_of(id)
	dot.custom_minimum_size = Vector2(10, 20)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 18)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	_chips.add_child(p)
	return [p, l]
