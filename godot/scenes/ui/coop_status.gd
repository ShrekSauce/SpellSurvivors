class_name CoopStatus
extends CanvasLayer
## Co-op HUD extras (M2), added by main.gd only in a network game:
##   - teammates' HP bars down the left side (colour chip, name, HP, or DOWNED / DEAD / LEFT);
##   - while the team is paused on picks: a row of "Choosing... / Ready" chips at the top, and when this player has
##     already answered, a "WAITING FOR TEAMMATES" banner with the slowest timer.
## Reads Sim, Net.pick_status and the roster; writes nothing.

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const READY := Color("#8fd16a")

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

func _ready() -> void:
	layer = 11   # over the level-up cards (10), so the chips stay visible while choosing
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	TouchMode.apply_safe(_root)
	_team = VBoxContainer.new()
	_team.position = Vector2(20, 186)
	_team.add_theme_constant_override("separation", 6)
	_team.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_team)
	_build_lives()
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

func _process(delta: float) -> void:
	_update_lives(delta)
	_update_team()
	_update_chips()

func _build_lives() -> void:
	_lives_panel = PanelContainer.new()
	_lives_panel.theme_type_variation = "HudPill"
	_lives_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lives_panel.add_child(row)
	_lives_heart = Control.new()
	_lives_heart.custom_minimum_size = Vector2(28, 24)
	_lives_heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lives_heart.draw.connect(_draw_heart)
	row.add_child(_lives_heart)
	_lives_num = Label.new()
	_lives_num.add_theme_font_size_override("font_size", 26)
	_lives_num.add_theme_color_override("font_color", Color.WHITE)
	_lives_num.add_theme_color_override("font_outline_color", NAVY)
	_lives_num.add_theme_constant_override("outline_size", 8)
	_lives_num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_lives_num)
	_lives_sub = Label.new()
	_lives_sub.add_theme_font_size_override("font_size", 14)
	_lives_sub.add_theme_color_override("font_color", Color("#cfd2f5"))
	_lives_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_lives_sub)
	_team.add_child(_lives_panel)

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
	var c := Vector2(14, 12)
	var pts := PackedVector2Array()
	for k in 28:   # the classic parametric heart, scaled to the 28 x 24 box
		var a := TAU * k / 28.0
		var x := 16.0 * pow(sin(a), 3.0)
		var y := -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))
		pts.append(c + Vector2(x, y) * 0.72)
	var col := Color("#ff4a5e") if Sim.lives > 0 else Color("#6b6f86")
	_lives_heart.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	_lives_heart.draw_polyline(pts, NAVY, 2.0)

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
		bar.max_value = maxf(pl.max_hp, 1.0)
		bar.value = pl.hp
		var connected: bool = not Net.entry_for_slot(id).is_empty() and Net.entry_for_slot(id).get("connected", true)
		if pl.downed:
			st.text = "BACK IN %ds" % ceili(pl.bleed_left)
			st.add_theme_color_override("font_color", Color("#ff9a8a"))
		elif not pl.alive:
			st.text = "DEAD"
			st.add_theme_color_override("font_color", Color("#c9c9d9"))
		elif not connected:
			st.text = "LEFT"
			st.add_theme_color_override("font_color", Color("#c9c9d9"))
		else:
			st.text = "%d" % ceili(pl.hp)
			st.add_theme_color_override("font_color", Color.WHITE)
		(r[0] as Control).modulate.a = 1.0 if pl.alive or pl.downed else 0.55
	for id in _team_rows.keys():
		if not Sim.players.has(id):
			(_team_rows[id][0] as Node).queue_free()
			_team_rows.erase(id)

func _make_row(id: int) -> Array:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "HudPill"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var chip := ColorRect.new()
	chip.color = Net.color_of(id)
	chip.custom_minimum_size = Vector2(12, 22)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(chip)
	var name := Label.new()
	name.text = Net.name_of(id)
	name.custom_minimum_size = Vector2(120, 0)
	name.clip_text = true
	name.add_theme_font_size_override("font_size", 16)
	name.add_theme_color_override("font_color", Net.color_of(id))
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name)
	var bar := ProgressBar.new()
	bar.theme_type_variation = "HpBar"
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(130, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	var st := Label.new()
	st.custom_minimum_size = Vector2(84, 0)
	st.add_theme_font_size_override("font_size", 15)
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(st)
	_team.add_child(panel)
	return [panel, name, bar, st]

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
