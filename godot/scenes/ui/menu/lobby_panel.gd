class_name LobbyPanel
extends CanvasLayer
## MULTIPLAYER (M2): a modal panel in the settings-panel style. Two pages:
##   connect  HOST ONLINE (a room code through the relay, works over the internet), HOST LAN (join code / IP, ENet),
##            JOIN (a room code, join code or IP, detected by format), BACK;
##   lobby    the room code or join code (big, COPY for the host) and the raw IP:port / ping, up to four player rows
##            (slot colour, name, wizard, ready), WIZARD, MAP (host), READY (clients), START (host), LEAVE.
## Talks to the Net autoload only; the menu owns the wizard select (signal change_wizard).

signal closed
signal change_wizard
signal change_map

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const INK := Color("#222222")
const MUTED := Color("#6b6b7a")
const GREEN := Color("#3f9b2a")

var _root: Control
var _title: Label
var _connect_page: VBoxContainer
var _lobby_page: VBoxContainer
var _code_edit: LineEdit
var _name_edit: LineEdit
var _status: Label
var _host_btn: LiftButton       # HOST LAN
var _host_online_btn: LiftButton
var _copy_btn: LiftButton
var _ping_t := 0.0
var _join_btn: LiftButton
var _back_btn: LiftButton
var _code_label: Label
var _cap_label: Label
var _ip_label: Label
var _rows: Array = []      # [chip, name, wizard, ready] x 4
var _wizard_btn: LiftButton
var _map_btn: LiftButton
var _map_label: Label
var _ready_btn: LiftButton
var _start_btn: LiftButton
var _leave_btn: LiftButton
var _my_ready := false

func _ready() -> void:
	layer = 20
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "EndPanel"
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	_title = _label("MULTIPLAYER", 40, INK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_build_name_row(box)
	_build_connect(box)
	_build_lobby(box)
	_status = _label("", 20, MUTED)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(700, 0)
	box.add_child(_status)
	Net.lobby_changed.connect(_refresh)
	Net.session_ended.connect(_on_session_ended)
	Net.notice.connect(show_message)

func _exit_tree() -> void:
	if Net.lobby_changed.is_connected(_refresh):
		Net.lobby_changed.disconnect(_refresh)
	if Net.session_ended.is_connected(_on_session_ended):
		Net.session_ended.disconnect(_on_session_ended)
	if Net.notice.is_connected(show_message):
		Net.notice.disconnect(show_message)

## "Name: [____]" under the title, on both pages (your co-op name; saved, shown to everyone in the lobby and the run).
## It sits at the top so a phone's on-screen keyboard (bottom half) does not cover it.
func _build_name_row(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_label("Your name", 20, MUTED))
	_name_edit = LineEdit.new()
	_name_edit.max_length = PlayerName.MAX_LEN
	_name_edit.text = GameSettings.player_name
	_name_edit.placeholder_text = "Player123"
	_name_edit.custom_minimum_size = Vector2(300, 52 if TouchMode.enabled() else 44)
	_name_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	_name_edit.add_theme_font_size_override("font_size", 22)
	_name_edit.add_theme_color_override("font_color", INK)
	_name_edit.add_theme_stylebox_override("normal", _flat(Color.WHITE, 12, 3, INK))
	_name_edit.add_theme_stylebox_override("focus", _flat(Color.WHITE, 12, 4, Color("#53b9ff")))
	_name_edit.set_meta("pad_kind", "name")   # gamepad: A opens the character picker (scenes/ui/pad_text_picker.gd)
	_name_edit.text_submitted.connect(func(_t): _commit_name(); _name_edit.release_focus())
	_name_edit.focus_exited.connect(_commit_name)
	row.add_child(_name_edit)
	box.add_child(row)

func _commit_name() -> void:
	var c := PlayerName.clean(_name_edit.text)
	if c == "":
		c = GameSettings.player_name
	_name_edit.text = c
	if c != GameSettings.player_name:
		GameSettings.set_player_name(c)

func _build_connect(box: VBoxContainer) -> void:
	_connect_page = VBoxContainer.new()
	_connect_page.add_theme_constant_override("separation", 14)
	box.add_child(_connect_page)
	var hint := _label("Play with up to 4 wizards. Host a room and share its code, or join a friend's.", 20, MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_connect_page.add_child(hint)
	var hrow := HBoxContainer.new()
	hrow.alignment = BoxContainer.ALIGNMENT_CENTER
	hrow.add_theme_constant_override("separation", 14)
	_host_online_btn = LiftButton.new().setup("HOST ONLINE", "ChunkyButtonGo", Vector2(330, 64), 28)
	_host_online_btn.pressed.connect(_on_host_online)
	hrow.add_child(_host_online_btn)
	_host_btn = LiftButton.new().setup("HOST LAN", "ChunkyButton", Vector2(250, 64), 26)
	_host_btn.pressed.connect(_on_host)
	hrow.add_child(_host_btn)
	_connect_page.add_child(hrow)
	var jrow := HBoxContainer.new()
	jrow.alignment = BoxContainer.ALIGNMENT_CENTER
	jrow.add_theme_constant_override("separation", 14)
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "Room code, e.g. 7KD3Q, or IP"
	_code_edit.custom_minimum_size = Vector2(430, 64 if TouchMode.enabled() else 58)
	_code_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT   # Android shows its keyboard when tapped
	_code_edit.add_theme_font_size_override("font_size", 22)
	_code_edit.add_theme_color_override("font_color", INK)
	_code_edit.add_theme_color_override("font_placeholder_color", Color(MUTED, 0.8))
	_code_edit.add_theme_stylebox_override("normal", _flat(Color.WHITE, 12, 3, INK))
	_code_edit.add_theme_stylebox_override("focus", _flat(Color.WHITE, 12, 4, Color("#53b9ff")))
	_code_edit.set_meta("pad_kind", "code")
	_code_edit.set_meta("pad_title", "ROOM OR JOIN CODE")
	_code_edit.set_meta("pad_done", "JOIN")
	_code_edit.text_submitted.connect(func(_t): _on_join())
	jrow.add_child(_code_edit)
	_join_btn = LiftButton.new().setup("JOIN", "ChunkyButton", Vector2(160, 58), 28)
	_join_btn.pressed.connect(_on_join)
	jrow.add_child(_join_btn)
	_connect_page.add_child(jrow)
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	_back_btn = LiftButton.new().setup("BACK", "ChunkyButton", Vector2(200, 56), 26)
	_back_btn.pressed.connect(close)
	brow.add_child(_back_btn)
	_connect_page.add_child(brow)
	# D-pad / stick: HOST ONLINE | HOST LAN, then the code field | JOIN, then BACK, without jumping around
	var ho := _host_online_btn.button
	var hl := _host_btn.button
	var jn := _join_btn.button
	var bk := _back_btn.button
	ho.focus_neighbor_left = ho.get_path()
	ho.focus_neighbor_right = hl.get_path()
	ho.focus_neighbor_top = ho.get_path()
	ho.focus_neighbor_bottom = _code_edit.get_path()
	hl.focus_neighbor_left = ho.get_path()
	hl.focus_neighbor_right = hl.get_path()
	hl.focus_neighbor_top = hl.get_path()
	hl.focus_neighbor_bottom = jn.get_path()
	_code_edit.focus_neighbor_top = ho.get_path()
	_code_edit.focus_neighbor_left = _code_edit.get_path()
	_code_edit.focus_neighbor_right = jn.get_path()
	_code_edit.focus_neighbor_bottom = bk.get_path()
	jn.focus_neighbor_top = hl.get_path()
	jn.focus_neighbor_left = _code_edit.get_path()
	jn.focus_neighbor_right = jn.get_path()
	jn.focus_neighbor_bottom = bk.get_path()
	bk.focus_neighbor_top = _code_edit.get_path()
	bk.focus_neighbor_left = bk.get_path()
	bk.focus_neighbor_right = bk.get_path()
	bk.focus_neighbor_bottom = bk.get_path()

func _build_lobby(box: VBoxContainer) -> void:
	_lobby_page = VBoxContainer.new()
	_lobby_page.add_theme_constant_override("separation", 10)
	box.add_child(_lobby_page)
	var code_box := VBoxContainer.new()
	code_box.add_theme_constant_override("separation", 0)
	_cap_label = _label("JOIN CODE", 18, MUTED)
	_cap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_box.add_child(_cap_label)
	_code_label = _label("", 52, INK)
	_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_box.add_child(_code_label)
	_ip_label = _label("", 18, MUTED)
	_ip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_box.add_child(_ip_label)
	_lobby_page.add_child(code_box)
	for i in Net.MAX_PLAYERS:
		var wrap := PanelContainer.new()
		wrap.add_theme_stylebox_override("panel", _flat(Color("#f3f3f7"), 12, 2, Color("#d9d9e3")))
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(0, 48)
		row.add_theme_constant_override("separation", 14)
		wrap.add_child(row)
		var chip := ColorRect.new()
		chip.color = Net.color_of(i)
		chip.custom_minimum_size = Vector2(16, 34)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(chip)
		var nm := _label("", 22, INK)
		nm.custom_minimum_size = Vector2(250, 0)
		nm.clip_text = true
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(nm)
		var wz := _label("", 22, INK)
		wz.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wz.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(wz)
		var rd := _label("", 20, GREEN)
		rd.custom_minimum_size = Vector2(150, 0)
		rd.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(rd)
		_lobby_page.add_child(wrap)
		_rows.append([chip, nm, wz, rd, wrap])
	_map_label = _label("", 22, INK)
	_map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_page.add_child(_map_label)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 14)
	_wizard_btn = LiftButton.new().setup("WIZARD", "ChunkyButton", Vector2(140, 56), 22)
	_map_btn = LiftButton.new().setup("MAP", "ChunkyButton", Vector2(110, 56), 22)
	_map_btn.pressed.connect(func(): change_map.emit())
	_ready_btn = LiftButton.new().setup("READY", "ChunkyButtonGo", Vector2(140, 56), 22)
	_start_btn = LiftButton.new().setup("START", "ChunkyButtonGo", Vector2(140, 56), 24)
	_leave_btn = LiftButton.new().setup("LEAVE", "ChunkyButton", Vector2(140, 56), 22)
	_wizard_btn.pressed.connect(func(): change_wizard.emit())
	_ready_btn.pressed.connect(_on_ready)
	_start_btn.pressed.connect(_on_start)
	_leave_btn.pressed.connect(_on_leave)
	_copy_btn = LiftButton.new().setup("COPY CODE", "ChunkyButton", Vector2(170, 56), 20)
	_copy_btn.pressed.connect(_on_copy)
	for b in [_wizard_btn, _map_btn, _copy_btn, _ready_btn, _start_btn, _leave_btn]:
		btns.add_child(b)
	_lobby_page.add_child(btns)

func open() -> void:
	visible = true
	if _name_edit and not _name_edit.has_focus():
		_name_edit.text = GameSettings.player_name
	_refresh()
	if Net.is_active():
		_wizard_btn.grab()
	else:
		_host_online_btn.grab()

func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel") and not Net.is_active():
		get_viewport().set_input_as_handled()
		close()

func _on_host() -> void:
	_commit_name()
	var err := Net.host()
	_status.text = err if err != "" else ""
	_refresh()

func _on_host_online() -> void:
	_commit_name()
	var err := Net.host_online()
	_status.text = err if err != "" else "Creating room…"
	_refresh()

func _on_copy() -> void:
	var c := Net.room_code if Net.is_relay() else Net.join_code()
	DisplayServer.clipboard_set(c)
	_status.text = "Code %s copied" % c

func _process(delta: float) -> void:
	_ping_t += delta
	if _ping_t >= 1.0 and visible and Net.is_relay() and _lobby_page.visible:
		_ping_t = 0.0
		_refresh()

func _on_join() -> void:
	_commit_name()
	var err := Net.join(_code_edit.text)
	_status.text = err if err != "" else "Connecting…"
	_refresh()

func _on_ready() -> void:
	_my_ready = not bool(Net.my_entry().get("ready", false))
	Net.set_ready(_my_ready)

func _on_start() -> void:
	if Net.is_host() and Net.all_ready():
		Net.start_run()

func _on_leave() -> void:
	Net.last_message = ""
	Net.leave(false)
	_status.text = ""
	_refresh()
	_host_online_btn.grab()

func _on_session_ended(reason: String) -> void:
	_status.text = reason
	_refresh()

func show_message(text: String) -> void:
	_status.text = text

func _refresh() -> void:
	if not is_inside_tree():
		return
	var active := Net.is_active()
	var in_lobby := active and (Net.is_host() or not Net.roster.is_empty())
	_connect_page.visible = not in_lobby
	_lobby_page.visible = in_lobby
	_title.text = "LOBBY" if in_lobby else "MULTIPLAYER"
	if not in_lobby:
		_host_btn.visible = not active
		_host_online_btn.visible = not active
		_host_btn.button.disabled = Net.busy
		_host_online_btn.button.disabled = Net.busy
		if Net.busy:
			_status.text = "Creating room…"
		return
	_cap_label.text = "ROOM CODE" if Net.relay else "JOIN CODE"
	_copy_btn.visible = Net.is_host()
	if Net.relay:
		_code_label.text = Net.room_code if Net.room_code != "" else "…"
		var ping := "  ·  ping %d ms" % roundi(Net.rtt_ms()) if Net.rtt_ms() > 0.0 else ""
		if Net.is_host():
			_ip_label.text = "Online: friends type this code under JOIN, no port forwarding" + ping
		else:
			_ip_label.text = "Connected through the online server" + ping
		if _status.text == "Connecting…" or _status.text == "Creating room…":
			_status.text = ""
	elif Net.is_host():
		_code_label.text = Net.join_code()
		_ip_label.text = "IP %s : %d   ·   friends outside your network need UDP port %d forwarded" % [JoinCode.local_ip(), Net.port, Net.port]
		if _status.text == "Connecting…":
			_status.text = ""
	else:
		var hp: Array = JoinCode.parse(_code_edit.text if _code_edit.text != "" else Net.join_target, Net.DEFAULT_PORT)
		_code_label.text = JoinCode.encode(hp[0], hp[1]) if hp.size() == 2 and str(hp[0]).count(".") == 3 else "CONNECTED"
		_ip_label.text = "Host %s : %d" % [hp[0], hp[1]] if hp.size() == 2 else ""
		if _status.text == "Connecting…":
			_status.text = ""
	for i in _rows.size():
		var r: Array = _rows[i]
		var e := Net.entry_for_slot(i)
		(r[4] as Control).modulate.a = 1.0 if not e.is_empty() else 0.45
		if e.is_empty():
			r[1].text = "Open slot"
			r[2].text = "waiting for a player…"
			r[3].text = ""
			continue
		r[1].text = e.name + ("  (you)" if i == Net.my_slot else "")
		var wiz := WizardDef.by_id(e.wizard)
		r[2].text = "%s · %s" % [wiz.display_name, wiz.element.capitalize()] if wiz else e.wizard
		if i == 0:
			r[3].text = "HOST"
			r[3].add_theme_color_override("font_color", Color("#b07a00"))
		elif e.ready:
			r[3].text = "READY ✓"
			r[3].add_theme_color_override("font_color", GREEN)
		else:
			r[3].text = "NOT READY"
			r[3].add_theme_color_override("font_color", Color("#c0392b"))
	var mname := "Park"
	for m in MapSelect.MAPS:
		if m.id == Net.map_id:
			mname = m.name
	_map_label.text = "Map: %s%s" % [mname, "" if Net.is_host() else "  (chosen by the host)"]
	_map_btn.visible = Net.is_host()
	_ready_btn.visible = Net.is_client()
	_ready_btn.button.text = "UNREADY" if bool(Net.my_entry().get("ready", false)) else "READY"
	_start_btn.visible = Net.is_host()
	_start_btn.button.disabled = not Net.all_ready()
	_start_btn.modulate.a = 1.0 if Net.all_ready() else 0.5
	if Net.is_host() and not Net.all_ready():
		_status.text = "Waiting for everyone to be ready…"
	elif Net.is_host():
		_status.text = "Everyone is ready: press START" if Net.roster.size() > 1 else "Share the room code with your friends (START plays alone)" if Net.relay else "Share the code with your friends (START plays alone)"

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func _flat(bg: Color, radius: int, border: int, edge: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = edge
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb
