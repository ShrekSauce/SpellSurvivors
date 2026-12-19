class_name StartGateUi
extends CanvasLayer
## The co-op start gate as the players see it (net/start_gate.gd is the host-side logic, Net holds the replicated state):
##   - "Waiting for players": every wizard of the run as a row with its machine's state (Loading / Warming up / Ready) and how
##     long it has been in that state, so everybody sees who is holding things up, plus the time left before the run starts
##     without them;
##   - "3, 2, 1" once everyone is ready, then the shared drop;
##   - for a machine the gate left behind (a late wizard): "Joining the run" until its own sky-drop starts, and for the others
##     a small note that a teammate is still loading.
## It also reports this machine's own state to the host: LOADED when the arena is built, READY after the frame time has
## settled and the drop effects were drawn once (a handheld hitches on the first use of a shader, which would eat the drop).
## Only added in an online run; solo never sees any of this.

const NAVY := Color("#202340")
const GOLD := Color("#ffd23f")
const GREEN := Color("#8fe388")
const AMBER := Color("#ffb347")
const GREY := Color("#aab0d6")
const WARM_MIN_FRAMES := 12      # frames drawn before this machine may call itself ready
const WARM_STABLE_FRAMES := 10   # ... and this many in a row must have been smooth: under WARM_FRAME_MAX, or not much slower than the frames before
const WARM_FRAME_MAX := 0.25     # s (a first-use shader / pipeline hitch is 0.3 s and up; a machine that is merely slow keeps a steady, longer frame time)
const WARM_MAX_S := 15.0         # warm-up gives up after this long (a machine that never settles must not hold the others)

var _root: Control
var _dim: ColorRect
var _box: VBoxContainer
var _title: Label
var _sub: Label
var _count: Label
var _panel: PanelContainer
var _rows: VBoxContainer
var _foot: Label
var _note: PanelContainer
var _note_label: Label
var _row_nodes: Dictionary = {}     # slot -> {box, name, status}
var _seen: Dictionary = {}          # slot -> [state, msec first seen in it]
var _frames := 0
var _stable := 0
var _last_us := 0
var _built_ms := 0
var _my_state := 0
var _warm_s := 0.0
var _dt_avg := 0.0
var _dt_max := 0.0
var _count_shown := -1
var _own_drop_seen := false
var _shots_dir := ""            # --gateshots=<dir>: saves the waiting screen, the countdown and the drop (dev / screenshots)
var _shot_names: Dictionary = {}
var _wait_shown_ms := 0

func _ready() -> void:
	layer = 14   # over the level-up cards (10) and the co-op status (11), under the pause menu (15)
	_built_ms = Time.get_ticks_msec()
	_last_us = Time.get_ticks_usec()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_dim = ColorRect.new()
	_dim.color = Color(0.05, 0.04, 0.12, 0.62)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 14)
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_box)
	_title = _label(46, Color.WHITE, 12)
	_box.add_child(_title)
	_sub = _label(22, Color("#cfd2f5"), 6)
	_box.add_child(_sub)
	_count = _label(190, GOLD, 18)
	_count.custom_minimum_size = Vector2(200, 240)
	_count.pivot_offset = Vector2(100, 120)
	_box.add_child(_count)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(NAVY, 0.86)
	sb.set_corner_radius_all(16)
	sb.set_content_margin_all(18)
	sb.border_color = Color("#6f74c9")
	sb.set_border_width_all(2)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 10)
	_rows.custom_minimum_size = Vector2(520, 0)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_rows)
	_box.add_child(_panel)
	_foot = _label(22, Color.WHITE, 8)
	_box.add_child(_foot)
	# a note for everybody else while a teammate is parked (top centre)
	_note = PanelContainer.new()
	var nb := StyleBoxFlat.new()
	nb.bg_color = Color(NAVY, 0.82)
	nb.set_corner_radius_all(12)
	nb.set_content_margin_all(8)
	nb.content_margin_left = 16
	nb.content_margin_right = 16
	_note.add_theme_stylebox_override("panel", nb)
	_note.anchor_left = 0.5
	_note.anchor_right = 0.5
	_note.offset_top = 64
	_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note_label = _label(20, Color.WHITE, 6)
	_note.add_child(_note_label)
	_root.add_child(_note)
	_note.visible = false
	Sim.player_drop.connect(_on_player_drop)
	Net.gate_changed.connect(_refresh)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gateshots="):
			_shots_dir = a.substr(12)
	_refresh()

func _exit_tree() -> void:
	if Sim.player_drop.is_connected(_on_player_drop):
		Sim.player_drop.disconnect(_on_player_drop)
	if Net.gate_changed.is_connected(_refresh):
		Net.gate_changed.disconnect(_refresh)

func _label(size: int, col: Color, outline: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", NAVY)
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _on_player_drop(id: int, _pos: Vector2, delay: float) -> void:
	if id == Net.my_slot and delay < 60.0:
		if Net.gate_late_me:
			_own_drop_seen = true
			_refresh()
		if _shots_dir != "":
			_shoot_drop()

## --gateshots: the marker growing, the wizard falling, the slam (this machine's own drop).
func _shoot_drop() -> void:
	for step in [["drop_marker", 0.7], ["drop_fall", 1.3], ["drop_slam", 1.62]]:
		await get_tree().create_timer(step[1] if step[0] == "drop_marker" else step[1] - (0.7 if step[0] == "drop_fall" else 1.3)).timeout
		_shot(step[0], true)

func _shot(tag: String, force := false) -> void:
	if _shots_dir == "" or (_shot_names.has(tag) and not force):
		return
	_shot_names[tag] = true
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	var path := _shots_dir.path_join("%s_%s.png" % ["host" if Net.is_host() else "client", tag])
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT saved ", path)

# ---------------------------------------------------------------- reporting this machine's state

func _process(_delta: float) -> void:
	var now_us := Time.get_ticks_usec()
	var dt := (now_us - _last_us) / 1.0e6
	_last_us = now_us
	_frames += 1
	if dt > 1.0:
		print("NET start gate: a frame took %.2fs (frame %d, %s)" % [dt, _frames, ["loading", "loaded", "ready"][_my_state]])
	if Net.hitch_s > 0.0 and (_frames == 3 or _frames == 9 or _frames == 15):
		OS.delay_msec(int(Net.hitch_s * 1000.0))   # --net-hitch=S: three S-second stalls on the first frames (a handheld compiling shaders)
	if _my_state == StartGate.St.LOADING and _frames >= 2:
		_my_state = StartGate.St.LOADED
		Net.report_arena_state(_my_state)
		get_tree().call_group("drop_fx", "warm_up", Sim.map.def.spawn)
	elif _my_state == StartGate.St.LOADED:
		_warm_s += dt
		_dt_max = maxf(_dt_max, dt)
		var smooth := dt < WARM_FRAME_MAX or (_dt_avg > 0.0 and dt < 2.5 * _dt_avg)
		_dt_avg = dt if _dt_avg == 0.0 else lerpf(_dt_avg, minf(dt, _dt_avg * 1.5), 0.3)
		_stable = _stable + 1 if smooth else 0
		if (_frames >= WARM_MIN_FRAMES and _stable >= WARM_STABLE_FRAMES) or _warm_s >= WARM_MAX_S:
			_my_state = StartGate.St.READY
			Net.report_arena_state(_my_state)
			print("NET start gate: this machine is ready (%d frames, warm-up %.2fs, worst frame %.2fs)" % [_frames, _warm_s, _dt_max])
	if _root.visible:
		_update_dynamic()
	if _shots_dir != "" and _box.visible:
		_gate_shots()

func _gate_shots() -> void:
	var now := Time.get_ticks_msec()
	if Net.gate_phase == StartGate.Phase.WAIT:
		if _wait_shown_ms == 0:
			_wait_shown_ms = now
		var since := (now - _wait_shown_ms) / 1000.0
		if since >= 1.5:
			_shot("waiting_%02d" % (int(since / 4.0) * 4))
	elif Net.gate_phase == StartGate.Phase.COUNT and _count_shown == 2 and (Net.gate_count_end - now) < 1700:
		_shot("countdown_2")
	elif Net.gate_phase == StartGate.Phase.COUNT and _count_shown == 1 and (Net.gate_count_end - now) < 700:
		_shot("countdown_1")

# ---------------------------------------------------------------- display

func _showing() -> bool:
	if Net.gate_phase == StartGate.Phase.GO:
		return Net.gate_late_me and not _own_drop_seen
	return true

func _refresh() -> void:
	var show := _showing()
	_dim.visible = show
	_box.visible = show
	var others_late := Net.gate_late.filter(func(s): return s != Net.my_slot)
	_note.visible = not show and not others_late.is_empty()
	if _note.visible:
		var names: Array = others_late.map(func(s): return Net.name_of(s))
		_note_label.text = "%s is still loading and drops in when ready" % ", ".join(names)
	if not show:
		return
	var counting := Net.gate_phase == StartGate.Phase.COUNT
	var joining := Net.gate_phase == StartGate.Phase.GO
	_panel.visible = not counting and not joining
	_count.visible = counting
	_foot.visible = not counting and not joining
	if joining:
		_title.text = "Joining the run"
		_sub.text = "Your teammates are already playing.\nYou drop in as soon as this machine is ready."
	elif counting:
		_title.text = "Get ready"
		_sub.text = "Everybody drops in together"
	else:
		_title.text = "Waiting for players"
		_sub.text = "The run starts when every machine has loaded"
	_dim.color.a = 0.62 if not counting else 0.34
	_build_rows()
	_update_dynamic()

func _build_rows() -> void:
	var slots: Array = Net.gate_states.keys()
	slots.sort()
	for s in _row_nodes.keys():
		if not slots.has(s):
			(_row_nodes[s].box as Node).queue_free()
			_row_nodes.erase(s)
	for s in slots:
		if _row_nodes.has(s):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chip := ColorRect.new()
		chip.custom_minimum_size = Vector2(14, 14)
		chip.color = Net.color_of(s)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(chip)
		var nm := _label(26, Color.WHITE, 8)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		var st := _label(24, GREY, 8)
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(st)
		_rows.add_child(row)
		_row_nodes[s] = {"box": row, "name": nm, "status": st}

func _update_dynamic() -> void:
	if not _box.visible:
		return
	var now := Time.get_ticks_msec()
	if Net.gate_phase == StartGate.Phase.COUNT:
		var left := maxf(0.0, (Net.gate_count_end - now) / 1000.0)
		var n := int(ceil(left))
		if n != _count_shown and n > 0:
			_count_shown = n
			_count.text = str(n)
			_count.scale = Vector2(1.5, 1.5)
			Audio.ui("ui_click")
		_count.scale = _count.scale.lerp(Vector2.ONE, 0.18)
		return
	var holders: Array = []
	for s in _row_nodes:
		var st: int = Net.gate_states.get(s, 0)
		var rec: Array = _seen.get(s, [-1, now])
		if rec[0] != st:
			rec = [st, now]
			_seen[s] = rec
		var secs := int((now - int(rec[1])) / 1000)
		var tx: Label = _row_nodes[s].status
		(_row_nodes[s].name as Label).text = Net.name_of(s) + ("  (you)" if s == Net.my_slot else "")
		match st:
			StartGate.St.READY:
				tx.text = "Ready"
				tx.add_theme_color_override("font_color", GREEN)
			StartGate.St.LOADED:
				tx.text = "Warming up" + _dots(now) + ("  %d s" % secs if secs >= 2 else "")
				tx.add_theme_color_override("font_color", AMBER)
				holders.append(Net.name_of(s))
			_:
				tx.text = "Loading" + _dots(now) + ("  %d s" % secs if secs >= 2 else "")
				tx.add_theme_color_override("font_color", GREY)
				holders.append(Net.name_of(s))
	if Net.gate_phase == StartGate.Phase.GO:
		return
	var cap := maxf(0.0, (Net.gate_cap_end - now) / 1000.0)
	if holders.is_empty():
		_foot.text = "Everybody is in"
	else:
		_foot.text = "Waiting for %s\nThe run starts without them in %d s" % [", ".join(holders), ceili(cap)]

func _dots(now: int) -> String:
	return ".".repeat(1 + (now / 400) % 3)
