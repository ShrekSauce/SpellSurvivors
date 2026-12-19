class_name LobbyPanel
extends CanvasLayer
## MULTIPLAYER menu, "Party line-up" (mockup art/ui_mockups/mp_A.html). Full screen over the menu's park backdrop. Two pages:
##   connect  "MULTIPLAYER": BACK, three wizards on a stage, a YOUR NAME box (name field, HOST ONLINE = a room code through the
##            relay, Host LAN = join code / IP over ENet) and a JOIN A ROOM box (room code, LAN code or IP, JOIN, the status);
##   lobby    "LOBBY": room code chip with COPY, the map chip (real thumbnail, MAP for the host), four tall player cards (slot
##            colour border, a live 3D wizard with its skin on a podium, name, wizard . start spell, HOST / READY tag, ping;
##            an open slot is a dashed card with a dim silhouette), LEAVE and WIZARD bottom left, the status line and the big
##            START (host) / READY (client) bottom right, and a "LAN details" control in the footer that reveals IP:port.
## The footer hint line is scenes/ui/hint_line.gd (keyboard / controller glyphs / touch follow the device in use).
## Talks to the Net autoload only; the menu owns the wizard and map selects (signals change_wizard / change_map).
## Dev (scenes/ui/menu/main_menu.gd): --lobbyshot / --connectshot take screenshots of both pages.

signal closed
signal change_wizard
signal change_map

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const INK := Color("#202340")
const GOLD := Color("#ffd23f")
const ICE := Color("#53ecff")
const GO := Color("#97e178")
const PANEL := Color("#242948")
const PANEL_EDGE := Color("#161932")
const PANEL_SHADOW := Color("#14172f")
const CARD_BG := Color("#252b4d")
const SOFT := Color("#d4daf9")
const FOOT_BG := Color("#131731")
const FOOT_TEXT := Color("#d1d7f6")
const WAIT := Color("#ffc2d7")
const ERR := Color("#ffb9af")
const DIM := Color("#bac1e3")
const TAG_INK := Color("#172038")
const OFF_BG := Color("#a5aec5")
const OFF_INK := Color("#515a78")

const CARD_W := 281.0
const CARD_H := 393.0
const PARTY_TOP := 145.0
const FOOTER_H := 60.0
const ACTIONS_BOTTOM := 90.0

var _root: Control
var _connect_page: Control
var _lobby_page: Control
var _footer_bar: ColorRect
var _hint: HintLine
var _lan_btn: Button
var _lan_text: Label            # the revealed IP:port lines, in the footer
# connect page
var _name_edit: LineEdit
var _code_edit: LineEdit
var _host_btn: LiftButton       # Host LAN
var _host_online_btn: LiftButton
var _join_btn: LiftButton
var _back_btn: LiftButton
var _conn_status: Label
var _trio_holder: SubViewportContainer
var _trio_root: Node3D
var _trio_cam: Camera3D
var _trio_anims: Array = []     # [WizardAnim, Node3D, base yaw, phase]
var _trio_key := ""
# lobby page
var _code_chip: PanelContainer
var _cap_label: Label
var _code_label: Label
var _code_value := ""
var _copy_btn: LiftButton
var _map_pic: TextureRect
var _map_name: Label
var _map_btn: LiftButton
var _party: HBoxContainer
var _cards: Array[SlotCard] = []
var _wizard_btn: LiftButton
var _leave_btn: LiftButton
var _ready_btn: LiftButton
var _start_btn: LiftButton
var _status_lbl: Label
# state
var _in_lobby := false
var _msg := ""
var _msg_err := false
var _flash_t := 0.0
var _ping_t := 0.0
var _resync := true
var _prev: Dictionary = {}      # slot -> {"in": bool, "kind": String}
var _my_ready := false
var _code_font: FontVariation
var _cap_font: FontVariation

func _ready() -> void:
	layer = 20
	visible = false
	_code_font = _spaced(4)
	_cap_font = _spaced(2)
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_build_backdrop()
	_build_connect()
	_build_lobby()
	_build_footer()
	_wire_connect_focus()
	_root.resized.connect(_relayout)
	_relayout()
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

# ------------------------------------------------------------------------------------------------ build

func _build_backdrop() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color("#17193688"), Color("#10142cbf")])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 128
	var bd := TextureRect.new()
	bd.texture = gt
	bd.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bd.stretch_mode = TextureRect.STRETCH_SCALE
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bd.mouse_filter = Control.MOUSE_FILTER_STOP   # swallows clicks meant for the menu behind
	_root.add_child(bd)

func _page() -> Control:
	var p := Control.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(p)
	TouchMode.apply_safe(p)
	return p

func _build_connect() -> void:
	_connect_page = _page()
	var touch := TouchMode.enabled()
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_top = 34
	col.offset_bottom = -(FOOTER_H + 52.0)
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_connect_page.add_child(col)
	var title := _title("MULTIPLAYER")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	# the three wizards (one small viewport, the player's own wizard in the middle)
	_trio_holder = SubViewportContainer.new()
	_trio_holder.stretch = true
	_trio_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_trio_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trio_holder.visible = not touch   # on a touch screen the keyboard needs the room: boxes right under the title
	col.add_child(_trio_holder)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_4X
	_trio_holder.add_child(sv)
	_trio_cam = _build_stage(sv, Color(0.7, 0.85, 1.0))
	_trio_root = Node3D.new()
	sv.add_child(_trio_root)
	_trio_cam.position = Vector3(0, 1.0, 3.3)
	_trio_cam.rotation_degrees = Vector3(-5.5, 0, 0)
	var gap := Control.new()   # air between the wizards' feet and the boxes
	gap.custom_minimum_size = Vector2(0, 26 if touch else 38)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)
	# the two boxes
	var boxes := HBoxContainer.new()
	boxes.alignment = BoxContainer.ALIGNMENT_CENTER
	boxes.add_theme_constant_override("separation", 30)
	boxes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(boxes)
	var left := _box()
	boxes.add_child(left)
	var lv := left.get_child(0) as VBoxContainer
	lv.add_child(_caption("YOUR NAME"))
	_name_edit = _field(GameSettings.player_name, "Player123")
	_name_edit.max_length = PlayerName.MAX_LEN
	_name_edit.set_meta("pad_kind", "name")   # gamepad: A opens the character picker (scenes/ui/pad_text_picker.gd)
	_name_edit.text_submitted.connect(func(_t): _commit_name(); _name_edit.release_focus())
	_name_edit.focus_exited.connect(_commit_name)
	lv.add_child(_name_edit)
	_host_online_btn = _mk_button("HOST ONLINE", "go", Vector2(410, 52), 22)
	_host_online_btn.pressed.connect(_on_host_online)
	lv.add_child(_host_online_btn)
	_host_btn = _mk_button("Host LAN", "link", Vector2(410, 44), 21)
	_host_btn.pressed.connect(_on_host)
	lv.add_child(_host_btn)
	var right := _box()
	boxes.add_child(right)
	var rv := right.get_child(0) as VBoxContainer
	rv.add_child(_caption("JOIN A ROOM"))
	_code_edit = _field("", "Room code, LAN code or IP")
	_code_edit.set_meta("pad_kind", "code")
	_code_edit.set_meta("pad_title", "ROOM OR JOIN CODE")
	_code_edit.set_meta("pad_done", "JOIN")
	_code_edit.text_submitted.connect(func(_t): _on_join())
	rv.add_child(_code_edit)
	_join_btn = _mk_button("JOIN", "gold", Vector2(410, 52), 22)
	_join_btn.pressed.connect(_on_join)
	rv.add_child(_join_btn)
	_conn_status = _label("", 18, DIM)
	_conn_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_conn_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_conn_status.custom_minimum_size = Vector2(0, 46)
	rv.add_child(_conn_status)
	# BACK (top left)
	_back_btn = _mk_button("‹ BACK", "white", Vector2(122, 50), 21)
	_back_btn.position = Vector2(48, 41)
	_back_btn.pressed.connect(_on_back)
	_connect_page.add_child(_back_btn)

func _box() -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(486, 256)
	p.add_theme_stylebox_override("panel", _panel_style(34, 22))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	return p

func _field(text: String, placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(0, 64 if TouchMode.enabled() else 50)
	e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT   # Android shows its keyboard when tapped
	e.add_theme_font_size_override("font_size", 22)
	e.add_theme_color_override("font_color", INK)
	e.add_theme_color_override("font_placeholder_color", Color("#6b6b7a"))
	e.add_theme_stylebox_override("normal", _field_style(INK))
	e.add_theme_stylebox_override("focus", _field_style(ICE))
	return e

func _build_lobby() -> void:
	_lobby_page = _page()
	_lobby_page.visible = false
	# header: title, code chip, map chip
	var head := HBoxContainer.new()
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_left = 48
	head.offset_right = -48
	head.offset_top = 26
	head.add_theme_constant_override("separation", 24)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby_page.add_child(head)
	var title := _title("LOBBY")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	_code_chip = PanelContainer.new()
	_code_chip.custom_minimum_size = Vector2(370, 98)
	_code_chip.add_theme_stylebox_override("panel", _panel_style(18, 12))
	head.add_child(_code_chip)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 14)
	_code_chip.add_child(crow)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 0)
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crow.add_child(cv)
	_cap_label = _caption("ROOM CODE")
	cv.add_child(_cap_label)
	_code_label = _label("", 39, Color.WHITE)
	_code_label.add_theme_font_override("font", _code_font)
	_code_label.clip_text = true
	cv.add_child(_code_label)
	_copy_btn = _mk_button("COPY", "gold", Vector2(104, 50), 21)
	_copy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_copy_btn.pressed.connect(_on_copy)
	crow.add_child(_copy_btn)
	var mchip := PanelContainer.new()
	mchip.custom_minimum_size = Vector2(0, 98)
	mchip.add_theme_stylebox_override("panel", _panel_style(18, 14))
	head.add_child(mchip)
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 20)
	mchip.add_child(mrow)
	var pic := Panel.new()
	pic.custom_minimum_size = Vector2(110, 68)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("#1b1f3b")
	psb.set_corner_radius_all(13)
	pic.add_theme_stylebox_override("panel", psb)
	pic.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_map_pic = TextureRect.new()
	_map_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_map_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.add_child(_map_pic)
	mrow.add_child(pic)
	_map_name = _label("Sunlit Park", 27, Color.WHITE)
	_map_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mrow.add_child(_map_name)
	_map_btn = _mk_button("MAP", "white", Vector2(92, 50), 21)
	_map_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_map_btn.pressed.connect(func(): change_map.emit())
	mrow.add_child(_map_btn)
	# the four player cards
	_party = HBoxContainer.new()
	_party.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_party.offset_left = 48
	_party.offset_right = -48
	_party.offset_top = PARTY_TOP
	_party.offset_bottom = PARTY_TOP + CARD_H
	_party.alignment = BoxContainer.ALIGNMENT_CENTER
	_party.add_theme_constant_override("separation", 20)
	_party.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby_page.add_child(_party)
	for i in Net.MAX_PLAYERS:
		var c := SlotCard.new()
		_party.add_child(c)
		c.setup(i)
		c.activated.connect(func(): change_wizard.emit())   # tap / click your own card: pick another wizard
		_cards.append(c)
	# bottom row: LEAVE, WIZARD, status, START / READY
	var act := HBoxContainer.new()
	act.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	act.offset_left = 48
	act.offset_right = -48
	act.offset_bottom = -ACTIONS_BOTTOM
	act.offset_top = -ACTIONS_BOTTOM - 73
	act.add_theme_constant_override("separation", 26)
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby_page.add_child(act)
	_leave_btn = _mk_button("LEAVE", "white", Vector2(160, 62), 22)
	_wizard_btn = _mk_button("WIZARD", "white", Vector2(160, 62), 22)
	for b in [_leave_btn, _wizard_btn]:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		act.add_child(b)
	_status_lbl = _label("", 20, Color.WHITE)
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.size_flags_vertical = Control.SIZE_FILL
	_status_lbl.custom_minimum_size = Vector2(220, 0)
	_status_lbl.add_theme_color_override("font_shadow_color", Color("#111111"))
	_status_lbl.add_theme_constant_override("shadow_offset_y", 2)
	act.add_child(_status_lbl)
	_ready_btn = _mk_button("READY", "go", Vector2(260, 73), 31)
	_start_btn = _mk_button("START", "go", Vector2(260, 73), 31)
	for b in [_ready_btn, _start_btn]:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		act.add_child(b)
	_wizard_btn.pressed.connect(func(): change_wizard.emit())
	_ready_btn.pressed.connect(_on_ready)
	_start_btn.pressed.connect(_on_start)
	_leave_btn.pressed.connect(_on_leave)
	_start_btn.button.gui_input.connect(_on_start_input)

func _build_footer() -> void:
	_footer_bar = ColorRect.new()
	_footer_bar.color = FOOT_BG
	_footer_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_footer_bar.offset_top = -FOOTER_H
	_footer_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_footer_bar)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 38
	row.offset_right = -30
	row.add_theme_constant_override("separation", 20)
	_footer_bar.add_child(row)
	_hint = HintLine.new()
	_hint.color = FOOT_TEXT
	_hint.outline_size = 0
	_hint.align = HORIZONTAL_ALIGNMENT_LEFT
	_hint.size_flags_vertical = Control.SIZE_FILL
	row.add_child(_hint)
	_hint.setup("", "", "", 17)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(sp)
	_lan_text = _label("", 16, FOOT_TEXT)
	_lan_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lan_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lan_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lan_text.custom_minimum_size = Vector2(540, 0)
	_lan_text.size_flags_vertical = Control.SIZE_FILL
	_lan_text.visible = false   # hidden until "LAN details" is pressed
	row.add_child(_lan_text)
	_lan_btn = Button.new()
	_lan_btn.text = "LAN details ›"
	_lan_btn.focus_mode = Control.FOCUS_ALL
	_lan_btn.custom_minimum_size = Vector2(0, 52 if TouchMode.enabled() else 44)
	_lan_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_button(_lan_btn, "link", 18)
	_lan_btn.pressed.connect(_toggle_lan)
	_lan_btn.visible = false
	row.add_child(_lan_btn)

## Keeps the card row's height in step with the window (the canvas grows taller on 16:10 screens).
func _relayout() -> void:
	if _party == null or _root == null:
		return
	var h := _root.size.y
	var card_h := clampf(h - PARTY_TOP - 182.0, CARD_H, 520.0)
	_party.offset_top = PARTY_TOP
	_party.offset_bottom = PARTY_TOP + card_h

## D-pad / stick / WASD on the connect page: name, HOST ONLINE, Host LAN on the left; code, JOIN on the right; BACK on top.
func _wire_connect_focus() -> void:
	var ho := _host_online_btn.button
	var hl := _host_btn.button
	var jn := _join_btn.button
	var bk := _back_btn.button
	_nb(bk, null, null, null, _name_edit)
	_nb(_name_edit, null, bk, _code_edit, ho)
	_nb(ho, null, _name_edit, jn, hl)
	_nb(hl, null, ho, jn, null)
	_nb(_code_edit, _name_edit, bk, null, jn)
	_nb(jn, ho, _code_edit, null, null)

## Focus neighbours for the lobby (rewired on every refresh: MAP and COPY come and go).
func _wire_lobby_focus() -> void:
	var primary := _primary().button
	var top_l: Control = _copy_btn.button if _copy_btn.visible else _wizard_btn.button
	var top_r: Control = _map_btn.button if _map_btn.visible else top_l
	_nb(_copy_btn.button, null, null, top_r if top_r != _copy_btn.button else null, _wizard_btn.button)
	_nb(_map_btn.button, top_l, null, null, primary)
	_nb(_leave_btn.button, null, top_l, _wizard_btn.button, _lan_btn)
	_nb(_wizard_btn.button, _leave_btn.button, top_l, primary, _lan_btn)
	_nb(primary, _wizard_btn.button, top_r, null, _lan_btn)
	_nb(_lan_btn, _wizard_btn.button, primary, null, null)

## Sets the four focus neighbours of `c` (null = stay on `c`).
func _nb(c: Control, l: Control, t: Control, r: Control, b: Control) -> void:
	c.focus_neighbor_left = (l if l != null else c).get_path()
	c.focus_neighbor_top = (t if t != null else c).get_path()
	c.focus_neighbor_right = (r if r != null else c).get_path()
	c.focus_neighbor_bottom = (b if b != null else c).get_path()

func _primary() -> LiftButton:
	return _start_btn if Net.is_host() else _ready_btn

# ------------------------------------------------------------------------------------------------ open / close

func open() -> void:
	visible = true
	if _name_edit and not _name_edit.has_focus():
		_name_edit.text = GameSettings.player_name
	_resync = true
	KbdNav.arm()
	_refresh()
	_focus_default()

func close() -> void:
	if not visible:
		return
	_lan_text.visible = false
	visible = false
	closed.emit()

func _focus_default() -> void:
	if not visible:
		return
	if _in_lobby:
		if Net.is_host() and Net.all_ready():
			_start_btn.grab()
		elif Net.is_client():
			_ready_btn.grab()
		else:
			_wizard_btn.grab()
	elif Net.is_active():
		_code_edit.grab_focus()
	else:
		_host_online_btn.grab()

func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if _lan_text.visible:
		get_viewport().set_input_as_handled()
		_toggle_lan()
		return
	if not _in_lobby:
		get_viewport().set_input_as_handled()
		_on_back()

# ------------------------------------------------------------------------------------------------ actions

func _commit_name() -> void:
	var c := PlayerName.clean(_name_edit.text)
	if c == "":
		c = GameSettings.player_name
	_name_edit.text = c
	if c != GameSettings.player_name:
		GameSettings.set_player_name(c)

func _on_host() -> void:
	_commit_name()
	var err := Net.host()
	_set_msg(err, true)
	_refresh()

func _on_host_online() -> void:
	_commit_name()
	var err := Net.host_online()
	if err != "":
		_set_msg(err, true)
	else:
		_set_msg("Creating room…", false)
	_refresh()

func _on_join() -> void:
	_commit_name()
	var err := Net.join(_code_edit.text)
	if err != "":
		_set_msg(err, true)
	else:
		_set_msg("Connecting…", false)
	_refresh()

## BACK on the connect page: also gives up a connection that is still being made.
func _on_back() -> void:
	if Net.is_active() and not _in_lobby:
		Net.last_message = ""
		Net.leave(false)
		_set_msg("", false)
	close()

func _on_copy() -> void:
	if _code_value == "":
		return
	DisplayServer.clipboard_set(_code_value)
	show_message("Code %s copied" % _code_value, false)

func _on_ready() -> void:
	_my_ready = not bool(Net.my_entry().get("ready", false))
	Net.set_ready(_my_ready)

func _on_start() -> void:
	if Net.is_host() and Net.all_ready():
		Net.start_run()

## A press on the greyed-out START explains itself instead of doing nothing.
func _on_start_input(event: InputEvent) -> void:
	if not _start_btn.button.disabled:
		return
	var hit: bool = event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if hit:
		Audio.ui("ui_error")
		show_message(_lobby_status(), false)

func _on_leave() -> void:
	Net.last_message = ""
	Net.leave(false)
	_set_msg("", false)
	_refresh()
	_focus_default()

func _on_session_ended(reason: String) -> void:
	_set_msg(reason, true)
	_refresh()

func _toggle_lan() -> void:
	_lan_text.visible = not _lan_text.visible
	_lan_btn.text = ("%s ‹" if _lan_text.visible else "%s ›") % ("Connection details" if Net.relay else "LAN details")

## A status / error line: on the connect page it sits under JOIN, in the lobby it replaces the status line for a few seconds.
func show_message(text: String, error := true) -> void:
	_set_msg(text, error and not text.ends_with("…") and not text.ends_with("copied"))
	_flash_t = 4.0 if text != "" else 0.0
	_apply_status()

func _set_msg(text: String, error: bool) -> void:
	_msg = text
	_msg_err = error
	_apply_status()

func _apply_status() -> void:
	if _conn_status == null:
		return
	_conn_status.text = _msg
	_conn_status.add_theme_color_override("font_color", ERR if _msg_err else DIM)
	if _in_lobby:
		_status_lbl.text = _msg if _flash_t > 0.0 and _msg != "" else _lobby_status()

func _process(delta: float) -> void:
	if not visible:
		return
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_apply_status()
	_ping_t += delta
	if _ping_t >= 1.0 and _in_lobby:
		_ping_t = 0.0
		_refresh()
	if _connect_page.visible:
		var t := Time.get_ticks_msec() / 1000.0
		for a in _trio_anims:
			(a[0] as WizardAnim).update(delta, 0.0)
			(a[1] as Node3D).rotation.y = float(a[2]) + sin(t * 0.7 + float(a[3])) * 0.18

# ------------------------------------------------------------------------------------------------ refresh

func _refresh() -> void:
	if not is_inside_tree() or _connect_page == null:
		return
	var active := Net.is_active()
	var in_lobby := active and (Net.is_host() or not Net.roster.is_empty())
	var switched := in_lobby != _in_lobby
	_in_lobby = in_lobby
	_connect_page.visible = not in_lobby
	_lobby_page.visible = in_lobby
	_lan_btn.visible = in_lobby
	if not in_lobby:
		_lan_text.visible = false
	_lan_btn.text = ("%s ‹" if _lan_text.visible else "%s ›") % ("Connection details" if Net.relay else "LAN details")
	_update_hint()
	if not in_lobby:
		_host_btn.button.disabled = Net.busy or active
		_host_online_btn.button.disabled = Net.busy or active
		if Net.busy and _msg == "":
			_set_msg("Creating room…", false)
		_ensure_trio()
		if switched:
			_msg = _msg if _msg_err else ""
			_apply_status()
			_focus_default()
		return
	if switched:
		_msg = ""
		_flash_t = 0.0
		_resync = true
		_my_ready = false
	_refresh_lobby()
	_wire_lobby_focus()
	_apply_status()
	var f := get_viewport().gui_get_focus_owner()
	if switched or (visible and (f == null or not f.is_visible_in_tree())):
		_focus_default()   # first time here, or the focused control just went away (START -> READY)

func _update_hint() -> void:
	if _in_lobby:
		_hint.set_texts("WASD / Arrows  Move   ·   Space  Select", "{DPAD} Move   {A} Select", "Tap to select  ·  tap your card to change wizard")
	else:
		_hint.set_texts("WASD / Arrows  Move   ·   Space  Select   ·   Esc  Back", "{DPAD} Move   {A} Select   {B} Back", "Tap to select")

func _refresh_lobby() -> void:
	var host := Net.is_host()
	# room / join code
	_cap_label.text = "ROOM CODE" if Net.relay else "JOIN CODE"
	var code := ""
	var lan := ""
	if Net.relay:
		code = Net.room_code if Net.room_code != "" else "…"
		lan = "Online room: friends type the room code under JOIN.\nIt goes through the online server: no port forwarding needed." if host \
			else "Connected through the online server."
	elif host:
		code = Net.join_code()
		lan = "IP %s : %d\nFriends outside your network need UDP port %d forwarded." % [JoinCode.local_ip(), Net.port, Net.port]
	else:
		var hp: Array = JoinCode.parse(_code_edit.text if _code_edit.text != "" else Net.join_target, Net.DEFAULT_PORT)
		code = JoinCode.encode(hp[0], hp[1]) if hp.size() == 2 and str(hp[0]).count(".") == 3 else "CONNECTED"
		lan = "Host %s : %d" % [hp[0], hp[1]] if hp.size() == 2 else "Connected to the host."
	var ping := Net.rtt_ms()
	if ping > 0.0 and not host:
		lan += "   ·   ping %d ms" % roundi(ping)
	_lan_text.text = lan
	_code_value = code if code != "" and code != "…" and code != "CONNECTED" else ""
	_set_code(code)
	_copy_btn.visible = _code_value != ""
	# map
	var mp: Dictionary = MapSelect.MAPS[0]
	for m in MapSelect.MAPS:
		if m.id == Net.map_id:
			mp = m
	_map_name.text = str(mp.name)
	_map_pic.texture = load(str(mp.thumb)) as Texture2D
	_map_btn.visible = host
	# cards
	for i in _cards.size():
		var e := Net.entry_for_slot(i)
		var card: SlotCard = _cards[i]
		var was: Dictionary = _prev.get(i, {})
		var present := not e.is_empty()
		var kind := ""
		if present:
			kind = "host" if i == 0 else ("ready" if bool(e.get("ready", false)) else "wait")
			card.show_player(e, i == Net.my_slot, Net.rtt_of_slot(i), kind)
		else:
			card.show_open()
		if not _resync:
			if present and not bool(was.get("in", false)):
				card.pop()
				Audio.ui("ui_open")
			elif present and kind != str(was.get("kind", "")) and was.get("kind", "") != "":
				card.flip_tag(kind)
				Audio.ui("ui_confirm" if kind == "ready" else "ui_toggle")
		_prev[i] = {"in": present, "kind": kind}
	_resync = false
	# buttons
	var all := Net.all_ready()
	_ready_btn.visible = Net.is_client()
	_start_btn.visible = host
	_start_btn.button.disabled = not all
	if host and not all and _start_btn.button.has_focus():
		_wizard_btn.grab()   # START just greyed out under the cursor: step aside
	_ready_btn.button.text = "UNREADY" if bool(Net.my_entry().get("ready", false)) else "READY"

func _lobby_status() -> String:
	var waiting: Array = []
	for e in Net.roster:
		if not bool(e.get("ready", false)):
			waiting.append(str(e.name))
	if Net.is_host():
		if waiting.is_empty():
			return "Everyone is ready" if Net.roster.size() > 1 else "Invite friends with the code, or START to play alone"
		if waiting.size() == 1:
			return "Waiting for %s to ready up" % waiting[0]
		if waiting.size() == 2:
			return "Waiting for %s and %s to ready up" % [waiting[0], waiting[1]]
		return "Waiting for %d players to ready up" % waiting.size()
	if bool(Net.my_entry().get("ready", false)):
		return "Everyone is ready: waiting for the host" if waiting.is_empty() else "You are ready: waiting for the others"
	return "Ready up when you’re set"

## Shows the code, shrinking the type and widening the chip for the long LAN join codes.
func _set_code(code: String) -> void:
	var fs := 39
	var w := _code_font.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	while fs > 24 and w + 172.0 > 440.0:
		fs -= 2
		w = _code_font.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_code_label.add_theme_font_size_override("font_size", fs)
	_code_label.text = code
	_code_chip.custom_minimum_size.x = maxf(370.0, w + 172.0)

## The three wizards on the connect page: the player's own (with its skin) in the middle, two others beside it.
func _ensure_trio() -> void:
	if not visible or not _trio_holder.visible:
		return
	var mine := Meta.resolve_wizard(GameSettings.wizard)
	var skin := Meta.skin_of(mine)
	var key := "%s/%s" % [mine, skin]
	if key == _trio_key:
		return
	_trio_key = key
	for c in _trio_root.get_children():
		c.queue_free()
	_trio_anims.clear()
	var others: Array = []
	for d in WizardDef.all():
		if d.id != mine and others.size() < 2:
			others.append(d.id)
	var layout := [[others[0], "", -1.05, 1.0, 0.4], [mine, skin, 0.0, 1.12, 0.0], [others[1], "", 1.05, 1.0, -0.4]]
	for k in 3:
		var l: Array = layout[k]
		var holder := Node3D.new()
		holder.position = Vector3(float(l[2]), 0, 0)
		holder.scale = Vector3.ONE * float(l[3])
		var model := SkinDefs.scene_for(str(l[0]), str(l[1])).instantiate() as Node3D
		holder.add_child(model)
		_trio_root.add_child(holder)
		var anim := WizardAnim.new(model)
		SkinFx.setup(anim, str(l[1]))
		anim.seed_idle(k * 11 + 5)
		holder.rotation.y = PI + float(l[4])
		_trio_anims.append([anim, holder, PI + float(l[4]), k * 1.9])

# ------------------------------------------------------------------------------------------------ small builders

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Small cyan spaced caption ("ROOM CODE", "YOUR NAME").
func _caption(text: String) -> Label:
	var l := _label(text, 17, ICE)
	l.add_theme_font_override("font", _cap_font)
	return l

func _title(text: String) -> Label:
	var l := _label(text, 52, Color.WHITE)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 14)
	l.add_theme_color_override("font_shadow_color", INK)
	l.add_theme_constant_override("shadow_offset_y", 7)
	return l

static func _spaced(px: int) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = THEME.default_font
	fv.spacing_glyph = px
	return fv

static func _panel_style(mx: int, my: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.set_corner_radius_all(23)
	sb.set_border_width_all(4)
	sb.border_color = PANEL_EDGE
	sb.shadow_color = PANEL_SHADOW
	sb.shadow_size = 1
	sb.shadow_offset = Vector2(0, 7)
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	return sb

static func _field_style(edge: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.set_corner_radius_all(15)
	sb.set_border_width_all(4)
	sb.border_color = edge
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

static func _btn_style(bg: Color, shadow_y := 5.0, top := 6.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(15)
	sb.set_border_width_all(4)
	sb.border_color = INK
	sb.shadow_color = INK
	sb.shadow_size = 1
	sb.shadow_offset = Vector2(0, shadow_y)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = top
	sb.content_margin_bottom = 12.0 - top + 2.0
	return sb

## Mockup button looks: "white", "gold", "go" (green) and "link" (cyan text, no box).
static func _style_button(b: Button, kind: String, font_size: int) -> void:
	var base := Color.WHITE
	var hover := Color("#fff3c4")
	match kind:
		"gold":
			base = GOLD
			hover = Color("#ffe27a")
		"go":
			base = GO
			hover = Color("#b4ee9c")
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_constant_override("outline_size", 0)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_corner_radius_all(21)
	focus.set_border_width_all(4)
	focus.border_color = ICE
	focus.set_expand_margin_all(7)
	b.add_theme_stylebox_override("focus", focus)
	if kind == "link":
		var none := StyleBoxEmpty.new()
		none.content_margin_left = 14
		none.content_margin_right = 14
		for s in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(s, none)
		focus.set_corner_radius_all(14)
		focus.set_expand_margin_all(2)
		b.add_theme_color_override("font_color", ICE)
		b.add_theme_color_override("font_focus_color", ICE)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_disabled_color", Color(ICE, 0.4))
		return
	b.add_theme_stylebox_override("normal", _btn_style(base))
	b.add_theme_stylebox_override("hover", _btn_style(hover))
	b.add_theme_stylebox_override("pressed", _btn_style(hover, 1.0, 9.0))
	b.add_theme_stylebox_override("disabled", _btn_style(OFF_BG))
	for c in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, INK)
	b.add_theme_color_override("font_disabled_color", OFF_INK)

func _mk_button(text: String, kind: String, slot: Vector2, font_size: int) -> LiftButton:
	var lb := LiftButton.new().setup(text, "ChunkyButton", slot, font_size)
	_style_button(lb.button, kind, font_size)
	lb.resized.connect(func():
		lb.button.size = lb.size
		lb.button.pivot_offset = lb.size / 2.0)
	return lb

## The shared 3D stage of the previews: a transparent world with soft lights and a camera (positioned by the caller).
static func _build_stage(sv: SubViewport, rim_col: Color) -> Camera3D:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.85)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.1
	sv.add_child(sun)
	var rim := DirectionalLight3D.new()   # cool back light so dark models keep an edge
	rim.rotation_degrees = Vector3(-20, 150, 0)
	rim.light_color = rim_col
	rim.light_energy = 0.5
	sv.add_child(rim)
	var cam := Camera3D.new()
	cam.fov = 30.0
	sv.add_child(cam)
	return cam

## Points of a rounded rectangle outline (clockwise from the left end of the top-left corner), closed.
static func _rrect_path(rc: Rect2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps := 9
	var corners := [
		[rc.position + Vector2(r, r), PI],
		[rc.position + Vector2(rc.size.x - r, r), -PI * 0.5],
		[rc.position + Vector2(rc.size.x - r, rc.size.y - r), 0.0],
		[rc.position + Vector2(r, rc.size.y - r), PI * 0.5]]
	for c in corners:
		for s in steps + 1:
			var a: float = float(c[1]) + (PI * 0.5) * float(s) / float(steps)
			pts.append((c[0] as Vector2) + Vector2(cos(a), sin(a)) * r)
	pts.append(pts[0])
	return pts

# ------------------------------------------------------------------------------------------------ the player card

## One slot of the line-up: slot-coloured border, a live 3D wizard on a podium, name, "Wizard . spell", tag and ping.
## An empty slot is a dashed card with a dim silhouette.
class SlotCard extends Control:
	signal activated

	const INFO_H := 147.0
	const FEET_FROM_BOTTOM := 40.0   # px between the wizard's feet and the bottom of the model area (the podium centre)
	const VIEW_UNITS := 2.0          # world units visible top to bottom in the model area

	var slot := 0
	var accent := Color.WHITE
	var is_me := false
	var occupied := false
	var _panel: Panel
	var _style: StyleBoxFlat
	var _clip: Panel
	var _grad: Gradient
	var _podium: Podium
	var _svc: SubViewportContainer
	var _cam: Camera3D
	var _spin: Node3D
	var _model: Node3D
	var _anim: WizardAnim
	var _model_key := ""
	var _sil_mat: StandardMaterial3D
	var _rule: ColorRect
	var _info: VBoxContainer
	var _name: Label
	var _you: Label
	var _wiz: Label
	var _state_row: HBoxContainer
	var _tag: PanelContainer
	var _tag_style: StyleBoxFlat
	var _tag_check: CheckIcon
	var _tag_lbl: Label
	var _ping: Label
	var _dash: DashFrame
	var _tag_kind := ""
	var _t := 0.0
	var _tween: Tween
	var _tag_tween: Tween

	func setup(i: int) -> void:
		slot = i
		accent = Net.color_of(i)
		custom_minimum_size = Vector2(CARD_W, CARD_H)
		size_flags_vertical = Control.SIZE_FILL
		mouse_filter = Control.MOUSE_FILTER_PASS
		pivot_offset_ratio = Vector2(0.5, 0.5)
		_panel = Panel.new()
		_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_style = StyleBoxFlat.new()
		_style.set_corner_radius_all(23)
		_style.shadow_color = PANEL_SHADOW
		_style.shadow_size = 1
		_style.shadow_offset = Vector2(0, 7)
		_panel.add_theme_stylebox_override("panel", _style)
		add_child(_panel)
		# model area: rounded top, the gradient, the podium, the live wizard
		_clip = Panel.new()
		_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mask := StyleBoxFlat.new()
		mask.bg_color = Color.WHITE
		mask.corner_radius_top_left = 19
		mask.corner_radius_top_right = 19
		_clip.add_theme_stylebox_override("panel", mask)
		_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		add_child(_clip)
		_grad = Gradient.new()
		_grad.offsets = PackedFloat32Array([0.0, 0.8])
		_grad.colors = PackedColorArray([Color.WHITE, Color("#303455")])
		var gt := GradientTexture2D.new()
		gt.gradient = _grad
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 1.0)
		gt.fill_to = Vector2(0.5, 0.0)
		gt.width = 128
		gt.height = 128
		var bg := TextureRect.new()
		bg.texture = gt
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_clip.add_child(bg)
		_podium = Podium.new()
		_podium.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_podium.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_clip.add_child(_podium)
		_svc = SubViewportContainer.new()
		_svc.stretch = true
		_svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_clip.add_child(_svc)
		var sv := SubViewport.new()
		sv.own_world_3d = true
		sv.transparent_bg = true
		sv.msaa_3d = Viewport.MSAA_4X
		_svc.add_child(sv)
		_cam = LobbyPanel._build_stage(sv, accent.lightened(0.3))
		_spin = Node3D.new()
		sv.add_child(_spin)
		_svc.resized.connect(_fit_camera)
		_rule = ColorRect.new()
		_rule.color = Color(1, 1, 1, 0.15)
		_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_rule)
		# the info block
		_info = VBoxContainer.new()
		_info.alignment = BoxContainer.ALIGNMENT_CENTER
		_info.add_theme_constant_override("separation", 3)
		_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_info)
		var nrow := HBoxContainer.new()
		nrow.alignment = BoxContainer.ALIGNMENT_CENTER
		nrow.add_theme_constant_override("separation", 7)
		nrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_info.add_child(nrow)
		_name = _lbl(29, accent)
		_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nrow.add_child(_name)
		_you = _lbl(18, accent)
		_you.text = "(you)"
		nrow.add_child(_you)
		_wiz = _lbl(20, SOFT)
		_wiz.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_wiz.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_info.add_child(_wiz)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 6)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_info.add_child(gap)
		_state_row = HBoxContainer.new()
		_state_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_state_row.add_theme_constant_override("separation", 14)
		_state_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_info.add_child(_state_row)
		_tag = PanelContainer.new()
		_tag.pivot_offset_ratio = Vector2(0.5, 0.5)
		_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tag_style = StyleBoxFlat.new()
		_tag_style.set_corner_radius_all(8)
		_tag_style.content_margin_left = 12
		_tag_style.content_margin_right = 12
		_tag_style.content_margin_top = 5
		_tag_style.content_margin_bottom = 6
		_tag.add_theme_stylebox_override("panel", _tag_style)
		var trow := HBoxContainer.new()
		trow.add_theme_constant_override("separation", 6)
		trow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tag.add_child(trow)
		_tag_check = CheckIcon.new()
		_tag_check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		trow.add_child(_tag_check)
		_tag_lbl = _lbl(17, TAG_INK)
		trow.add_child(_tag_lbl)
		_state_row.add_child(_tag)
		_ping = _lbl(18, SOFT)
		_state_row.add_child(_ping)
		_dash = DashFrame.new()
		_dash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dash.color = accent
		add_child(_dash)
		_layout()
		show_open()

	func _lbl(size: int, color: Color) -> Label:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", color)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return l

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_layout()

	func _layout() -> void:
		if _clip == null:
			return
		var mh := maxf(size.y - 8.0 - INFO_H, 140.0)
		_clip.position = Vector2(4, 4)
		_clip.size = Vector2(size.x - 8.0, mh)
		_rule.position = Vector2(4, 4.0 + mh)
		_rule.size = Vector2(size.x - 8.0, 2)
		var top := 4.0 + mh + 2.0 + 12.0
		_info.position = Vector2(10, top)
		_info.size = Vector2(size.x - 20.0, maxf(size.y - top - 8.0, 60.0))
		_fit_camera()

	## Frames the wizard so its feet land on the podium whatever height the card has.
	func _fit_camera() -> void:
		if _cam == null or not _cam.is_inside_tree():
			return
		var h := maxf(_clip.size.y, 1.0)
		var d := (VIEW_UNITS * 0.5) / tan(deg_to_rad(_cam.fov * 0.5))
		var feet := (h - FEET_FROM_BOTTOM) / h
		var yt := (feet - 0.5) * VIEW_UNITS
		_cam.position = Vector3(0, yt + 0.22, d)
		_cam.rotation_degrees = Vector3(-rad_to_deg(atan2(0.22, d)), 0, 0)

	func _process(delta: float) -> void:
		if _anim == null or not is_visible_in_tree():
			return
		_t += delta
		_spin.rotation.y = PI + 0.5 + sin(_t * 0.7 + float(slot) * 1.7) * 0.35
		_anim.update(delta, 0.0)

	func _paint_gradient(c: Color) -> void:
		_grad.colors = PackedColorArray([Color("#272947").lerp(c, 0.55), Color("#303455")])

	## Swaps the model when the wizard / skin changed. `sil` draws it as a black silhouette (open slots).
	func _set_model(wizard_id: String, skin: String, sil: bool) -> void:
		var key := "%s/%s/%s" % [wizard_id, skin, sil]
		if key == _model_key:
			return
		_model_key = key
		if _model != null:
			_model.queue_free()
		_model = SkinDefs.scene_for(wizard_id, skin).instantiate() as Node3D
		_spin.add_child(_model)
		_anim = WizardAnim.new(_model)
		_anim.seed_idle(slot * 13 + 3)
		if sil:
			if _sil_mat == null:
				_sil_mat = StandardMaterial3D.new()
				_sil_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				_sil_mat.albedo_color = Color.BLACK
			for n in _model.find_children("*", "MeshInstance3D", true, false):
				(n as MeshInstance3D).material_override = _sil_mat
		else:
			SkinFx.setup(_anim, skin)

	func show_open() -> void:
		occupied = false
		is_me = false
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		_style.bg_color = Color("#1c2340ce")
		_style.set_border_width_all(0)
		_dash.visible = true
		_paint_gradient(accent)
		_podium.ring = accent
		_podium.queue_redraw()
		var defs := WizardDef.all()
		_set_model(defs[slot % defs.size()].id, "", true)
		_svc.modulate.a = 0.45
		_style.shadow_color = Color(0, 0, 0, 0)   # the card is see-through: a shadow would show between the dashes
		_you.visible = false
		_fit_name("Open slot", false)
		_wiz.text = "Invite with code"
		_state_row.modulate.a = 0.0   # keeps its height, so "Open slot" sits where the names do

	func show_player(e: Dictionary, me: bool, ping_ms: float, kind: String) -> void:
		occupied = true
		is_me = me
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if me else Control.CURSOR_ARROW
		_style.bg_color = CARD_BG
		_style.shadow_color = PANEL_SHADOW
		_style.set_border_width_all(4)
		_style.border_color = accent
		_dash.visible = false
		_paint_gradient(accent)
		_podium.ring = accent
		_podium.queue_redraw()
		var wid := str(e.get("wizard", "orbit"))
		var def := WizardDef.by_id(wid)
		_set_model(wid if def != null else "orbit", str(e.get("skin", "")), false)
		_svc.modulate.a = 1.0
		_you.visible = me
		_fit_name(str(e.get("name", "")), me)
		_wiz.text = "%s · %s" % [def.display_name, def.spell_label] if def != null else wid
		_state_row.modulate.a = 1.0
		if kind != _tag_kind and (_tag_tween == null or not _tag_tween.is_running()):
			_set_tag(kind)
		_ping.visible = ping_ms > 0.0
		_ping.text = "%d ms" % roundi(ping_ms)

	## The biggest name size that fits next to "(you)".
	func _fit_name(text: String, you: bool) -> void:
		var f: Font = THEME.default_font
		var avail := (size.x if size.x > 60.0 else CARD_W) - 28.0
		var you_w := f.get_string_size("(you)", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 7.0 if you else 0.0
		var fs := 29
		while fs > 17 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + you_w > avail:
			fs -= 1
		_name.add_theme_font_size_override("font_size", fs)
		_name.custom_minimum_size.x = minf(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2.0, avail - you_w)
		_name.text = text

	func _set_tag(kind: String) -> void:
		_tag_kind = kind
		match kind:
			"host":
				_tag_style.bg_color = GOLD
				_tag_lbl.text = "HOST"
			"ready":
				_tag_style.bg_color = GO
				_tag_lbl.text = "READY"
			_:
				_tag_style.bg_color = WAIT
				_tag_lbl.text = "NOT READY"
		_tag_check.visible = kind == "ready"

	## The READY tag turns over like a card and lands with a small bounce.
	func flip_tag(kind: String) -> void:
		if _tag_tween != null:
			_tag_tween.kill()
		_tag.scale = Vector2.ONE
		_tag_tween = create_tween()
		_tag_tween.tween_property(_tag, "scale", Vector2(1.0, 0.05), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tag_tween.tween_callback(_set_tag.bind(kind))
		_tag_tween.tween_property(_tag, "scale", Vector2(1.22, 1.22), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tag_tween.tween_property(_tag, "scale", Vector2.ONE, 0.1)

	## A player just joined: the card pops in.
	func pop() -> void:
		if _tween != null:
			_tween.kill()
		scale = Vector2(0.86, 0.86)
		modulate.a = 0.35
		_tween = create_tween().set_parallel(true)
		_tween.tween_property(self, "scale", Vector2.ONE, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.tween_property(self, "modulate:a", 1.0, 0.2)

	func _gui_input(event: InputEvent) -> void:
		if is_me and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			activated.emit()

## The dark ellipse the wizard stands on: a drop copy, the translucent top, the slot-colour ring.
class Podium extends Control:
	var ring := Color.WHITE

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y - 32.0)
		var rx := 82.5
		var ry := 19.0
		var pts := PackedVector2Array()
		for k in 49:
			var a := TAU * float(k) / 48.0
			pts.append(Vector2(cos(a) * rx, sin(a) * ry))
		var shadow := PackedVector2Array()
		var top := PackedVector2Array()
		for p in pts:
			shadow.append(c + p + Vector2(0, 6))
			top.append(c + p)
		draw_colored_polygon(shadow, Color("#171939"))
		draw_colored_polygon(top, Color("#171939aa"))
		draw_polyline(top, ring, 3.0, true)

## A dashed rounded outline (the open slot).
class DashFrame extends Control:
	var color := Color.WHITE
	var radius := 23.0
	var width := 4.0
	var dash := 13.0
	var gap := 10.0

	func _draw() -> void:
		if size.x < 60.0 or size.y < 60.0:
			return
		var h := width * 0.5
		var pts := LobbyPanel._rrect_path(Rect2(Vector2(h, h), size - Vector2(width, width)), radius - h)
		var pos := pts[0]
		var drawing := true
		var left := dash
		var run := PackedVector2Array([pos])
		for k in range(1, pts.size()):
			var target := pts[k]
			var dist := pos.distance_to(target)
			while dist > 0.001:
				var step := minf(dist, left)
				var nxt := pos.move_toward(target, step)
				if drawing:
					run.append(nxt)
				dist -= step
				left -= step
				pos = nxt
				if left <= 0.001:
					if drawing:
						if run.size() > 1:
							draw_polyline(run, color, width, true)
						run = PackedVector2Array()
					else:
						run = PackedVector2Array([pos])
					drawing = not drawing
					left = dash if drawing else gap
		if drawing and run.size() > 1:
			draw_polyline(run, color, width, true)

## The little check mark of the READY tag.
class CheckIcon extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(15, 15)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_polyline(PackedVector2Array([Vector2(1.5, 8.0), Vector2(5.8, 12.4), Vector2(13.5, 2.6)]), TAG_INK, 3.0, true)
