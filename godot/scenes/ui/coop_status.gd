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

func _process(_delta: float) -> void:
	_update_team()
	_update_chips()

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
			st.text = "DOWNED %ds" % ceili(pl.bleed_left)
			st.add_theme_color_override("font_color", Color("#ff6a5a"))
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
		_wait_label.text = "WAITING FOR TEAMMATES  ·  %ds" % ceili(slowest)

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
