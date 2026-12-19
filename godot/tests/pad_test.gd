extends Node
## godot --headless --path . res://tests/pad_test.tscn          (no dev flags: any flag makes the menu skip straight into a run)
## Gamepad only: every event below is a synthetic InputEventJoypadButton / InputEventJoypadMotion (no key, no mouse). Plays
## main menu -> shop -> wardrobe -> lobby text entry -> settings -> wizard select -> map select -> a run (ability on A / right
## bumper / right trigger, level-up with reroll / banish / pick, chest, pause, emotes, stats, the endless prompt) -> end screen,
## then hot-plug and the live key-hint switch. Rendered runs (`--shots`, with `--position -10000,-10000 --audio-driver Dummy`
## before `--`) also save shots/pad/*.png. It uses its own meta profile and puts settings.cfg back exactly as it was.

var fails := 0
var _settings_backup := PackedByteArray()
var _had_settings := false

func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame

func _scene_named(n: String) -> void:
	for i in 400:
		await get_tree().process_frame
		var cs := get_tree().current_scene
		if cs != null and cs.name == n and cs.is_node_ready():
			break
	await _frames(8)

func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout
	await get_tree().process_frame

func _find(root: Node, cls: String) -> Node:
	for c in root.get_children():
		if c.get_class() == cls or (c.get_script() and c.get_script().get_global_name() == cls):
			return c
	return null

func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()

# ------------------------------------------------------------------------------------------------ synthetic pad

func _pb(button: int, down := true) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)

func _pax(axis: int, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = axis
	e.axis_value = v
	Input.parse_input_event(e)

## One button press and release, with frames between so polled state (the D-pad navigation) sees it.
func _tap(button: int, hold := 3) -> void:
	_pb(button)
	await _frames(hold)
	_pb(button, false)
	await _frames(3)

func _kbd(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)

## D-pad presses until `target` has the focus (at most `max_steps`).
func _goto(target: Control, key: int = JOY_BUTTON_DPAD_DOWN, max_steps := 10) -> bool:
	for i in max_steps:
		if _focus() == target:
			return true
		await _tap(key)
	return _focus() == target

## A faked co-op roster (no network): the lobby page is driven by Net.mode / Net.roster alone.
func _fake_lobby(host: bool, sam_ready: bool) -> void:
	Net.mode = Net.Mode.HOST if host else Net.Mode.CLIENT
	Net.my_slot = 0 if host else 1
	Net.relay = false
	Net.map_id = "park"
	Net.roster = [
		{"peer": 1, "slot": 0, "name": "Ada", "wizard": "orbit", "skin": "", "ready": true, "connected": true},
		{"peer": 2, "slot": 1, "name": "Bo", "wizard": "rime", "skin": "", "ready": host or sam_ready, "connected": true},
		{"peer": 3, "slot": 2, "name": "Sam", "wizard": "kiln", "skin": "", "ready": sam_ready, "connected": true}]
	Net.lobby_changed.emit()

func _end_fake_lobby() -> void:
	Net.mode = Net.Mode.OFFLINE
	Net.roster = []
	Net.my_slot = 0
	Net.lobby_changed.emit()

func _shot(name: String) -> void:
	if "--shots" in OS.get_cmdline_user_args():
		await get_tree().process_frame
		await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/pad"))
		img.save_png("res://shots/pad/%s.png" % name)

# ------------------------------------------------------------------------------------------------ run

func _ready() -> void:
	get_tree().current_scene = null   # stay alive across change_scene_to_file
	_run()

func _run() -> void:
	# settings.cfg is the player's real file: remember it, put it back at the end
	_had_settings = FileAccess.file_exists(GameSettings.PATH)
	if _had_settings:
		_settings_backup = FileAccess.get_file_as_bytes(GameSettings.PATH)
	Meta.use_test_profile("user://meta_pad_test.json")
	Meta.unlock_all = true
	GameSettings.player_name = "PadTester"
	await _frames(3)
	await _unit_checks()
	get_tree().change_scene_to_file("res://scenes/ui/menu/main_menu.tscn")
	await _scene_named("MainMenu")
	await _menu_flow()
	await _run_flow()
	await _hotplug_and_hints()
	# put the player's settings file back
	if _had_settings:
		var f := FileAccess.open(GameSettings.PATH, FileAccess.WRITE)
		f.store_buffer(_settings_backup)
		f.close()
	elif FileAccess.file_exists(GameSettings.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.PATH))
	print("PADTEST ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(fails)

## Pure logic: styles, glyph labels, nav direction, dead zone.
func _unit_checks() -> void:
	_check(Pad.style_from_name("Sony DualSense") == "ps" and Pad.style_from_name("Nintendo Switch Pro Controller") == "switch" \
		and Pad.style_from_name("Xbox 360 Controller") == "xbox" and Pad.style_from_name("") == "xbox", "pad style from the controller name")
	Pad.style = "switch"
	_check(Pad.face_label("A") == "B" and Pad.face_label("Y") == "X" and Pad.shoulder_label("RT") == "ZR", "Nintendo letters sit on other positions")
	Pad.style = "ps"
	_check(Pad.face_label("A") == "" and Pad.shoulder_label("LB") == "L1", "PlayStation pads draw shapes (L1 / R1)")
	Pad.style = "xbox"
	_check(Pad.face_label("X") == "X" and Pad.shoulder_label("RB") == "RB", "Xbox letters")
	# nav direction: D-pad wins, the stick needs 0.6 (hysteresis 0.4), diagonals go to the stronger axis
	_pax(JOY_AXIS_LEFT_X, 0.3)
	await _frames(2)
	_check(Pad.nav_dir() == Vector2i.ZERO, "a light stick push does not navigate")
	_pax(JOY_AXIS_LEFT_X, 0.8)
	_pax(JOY_AXIS_LEFT_Y, 0.5)
	await _frames(2)
	_check(Pad.nav_dir() == Vector2i(1, 0), "stick right (x stronger than y)")
	_pax(JOY_AXIS_LEFT_X, 0.45)
	await _frames(2)
	_check(Pad.nav_dir(true) == Vector2i(0, 1) or Pad.nav_dir(true) == Vector2i(1, 0), "an engaged stick stays on above the release level")
	_pax(JOY_AXIS_LEFT_X, 0.0)
	_pax(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(2)
	_check(Pad.nav_dir(true) == Vector2i.ZERO, "released stick is neutral")
	_pb(JOY_BUTTON_DPAD_LEFT)
	await _frames(2)
	_check(Pad.nav_dir() == Vector2i(-1, 0) and Pad.is_held(JOY_BUTTON_DPAD_LEFT), "D-pad left held")
	_pb(JOY_BUTTON_DPAD_LEFT, false)
	await _frames(2)
	_check(Pad.nav_dir() == Vector2i.ZERO and not Pad.is_held(JOY_BUTTON_DPAD_LEFT), "D-pad released")
	# the stock pad bindings of the four direction actions are gone (KbdNav generates navigation itself)
	var stock := false
	for a in ["ui_left", "ui_right", "ui_up", "ui_down"]:
		for e in InputMap.action_get_events(a):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				stock = true
	_check(not stock, "no stock pad binding left on ui_left / right / up / down")
	var accept_pad := false
	for e in InputMap.action_get_events("ui_accept"):
		if e is InputEventJoypadButton and e.button_index == JOY_BUTTON_A:
			accept_pad = true
	_check(accept_pad, "A is still ui_accept")
	await _frames(2)
	Pad._set_active(false)

# ------------------------------------------------------------------------------------------------ menus

func _menu_flow() -> void:
	var menu := get_tree().current_scene
	_check(menu != null and menu.name == "MainMenu", "main menu loaded")
	await _frames(20)
	_check(_focus() == menu._play.button, "menu starts on PLAY")
	_check(not Pad.active, "keyboard hints before any pad input")
	# D-pad down: first press is a pad event, focus moves one row
	await _tap(JOY_BUTTON_DPAD_DOWN)
	_check(Pad.active, "a D-pad press switches the hints to the controller")
	_check(_focus() == menu._multi.button, "D-pad down: PLAY -> MULTIPLAYER (got %s)" % _focus())
	await _tap(JOY_BUTTON_DPAD_UP)
	_check(_focus() == menu._play.button, "D-pad up back to PLAY")
	# held stick: delay, then repeat
	var n0 := KbdNav.nav_count
	_pax(JOY_AXIS_LEFT_Y, 1.0)
	await _wait(0.2)
	var n1 := KbdNav.nav_count
	await _wait(0.9)
	var n2 := KbdNav.nav_count
	_pax(JOY_AXIS_LEFT_Y, 0.0)
	await _wait(0.2)
	_check(n1 - n0 == 1, "stick down: one step at once (%d)" % (n1 - n0))
	_check(n2 - n1 >= 3 and n2 - n1 <= 6, "held stick repeats after the delay, ~7 steps/s (%d steps in 0.9 s)" % (n2 - n1))
	_check(_focus() == menu._quit.button or _focus() == menu._settings_btn.button, "the held stick walked down the column (%s)" % _focus())
	var nn := KbdNav.nav_count
	await _wait(0.5)
	_check(KbdNav.nav_count == nn, "no steps after the stick is released")
	await _goto(menu._play.button, JOY_BUTTON_DPAD_UP)

	# ---- shop: D-pad to SHOP, A opens, A buys, B closes
	_check(await _goto(menu._shop_btn.button), "D-pad reaches SHOP")
	await _tap(JOY_BUTTON_A)
	await _frames(5)
	var shop: ShopPanel = menu._shop
	_check(shop.visible and _focus() == shop._first_buy, "A opens the shop on its first tile")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	var f_right := _focus()
	await _tap(JOY_BUTTON_DPAD_DOWN)
	var f_down := _focus()
	_check(f_right != shop._first_buy and f_down != f_right and f_down.global_position.y > f_right.global_position.y, "D-pad right / down walk the shop grid")
	shop._first_buy.grab_focus()
	Meta.gold = 100000
	var before: int = Meta.owned_ranks()
	await _wait(0.2)
	await _shot("shop_pad")
	await _tap(JOY_BUTTON_A)
	await _frames(3)
	_check(Meta.owned_ranks() == before + 1, "A buys the focused shop tile (%d -> %d)" % [before, Meta.owned_ranks()])
	Meta.refund_all()
	await _tap(JOY_BUTTON_B)
	await _frames(4)
	_check(not shop.visible and menu._ui_layer.visible, "B closes the shop")

	# ---- wardrobe: A on WARDROBE, D-pad down to an owned skin, A equips, B closes
	Meta.skins_owned.append("orbit_librarian")
	GameSettings.wizard = "orbit"
	_check(await _goto(menu._wardrobe_btn.button), "D-pad reaches WARDROBE")
	await _tap(JOY_BUTTON_A)
	await _frames(6)
	var ward: WardrobePanel = menu._wardrobe
	_check(ward.visible and _focus() != null, "A opens the wardrobe with a focused tile")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_A)
	_check(Meta.skin_of("orbit") == "orbit_librarian", "A equips the focused owned skin (wears '%s')" % Meta.skin_of("orbit"))
	await _wait(0.3)
	await _shot("wardrobe_pad")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_A)
	_check(Meta.skin_of("orbit") == "orbit_librarian", "A on a locked skin equips nothing")
	await _tap(JOY_BUTTON_B)
	await _frames(4)
	_check(not ward.visible and menu._ui_layer.visible, "B closes the wardrobe")
	Meta.skin_equipped.clear()

	# ---- lobby: join-code entry with the character picker
	await _goto(menu._play.button, JOY_BUTTON_DPAD_UP)
	_check(await _goto(menu._multi.button, JOY_BUTTON_DPAD_DOWN), "D-pad reaches MULTIPLAYER")
	await _tap(JOY_BUTTON_A)
	await _frames(6)
	var lobby: LobbyPanel = menu._lobby
	_check(lobby.visible, "A opens the multiplayer panel")
	var code_edit: LineEdit = lobby._code_edit
	var submitted := [""]
	for c in code_edit.text_submitted.get_connections():
		code_edit.text_submitted.disconnect(c["callable"])   # no real network join from a test
	code_edit.text_submitted.connect(func(t): submitted[0] = t)
	_check(_focus() == lobby._host_online_btn.button, "the connect page starts on HOST ONLINE (%s)" % _focus())
	var at_join: bool = await _goto(lobby._join_btn.button, JOY_BUTTON_DPAD_RIGHT, 3)
	_check(at_join, "D-pad right from HOST ONLINE reaches JOIN (%s)" % _focus())
	var at_code: bool = await _goto(code_edit, JOY_BUTTON_DPAD_UP, 3)
	_check(at_code, "D-pad up from JOIN reaches the room-code field (%s)" % _focus())
	if not at_code:
		code_edit.grab_focus()   # never press A on HOST ONLINE: that would open a real room
	await _tap(JOY_BUTTON_A)
	await _frames(6)
	_check(PadTextPicker.is_open(), "A on the room-code field opens the character picker")
	var pk := PadTextPicker.current()
	if pk != null:
		await _wait(0.2)
		await _shot("text_picker")
		for ch in "7KD3Q":
			_check(await _picker_type(pk, ch), "picker types '%s'" % ch)
		_check(pk._text == "7KD3Q", "picker holds 7KD3Q (has '%s')" % pk._text)
		await _tap(JOY_BUTTON_X)
		_check(pk._text == "7KD3", "X deletes the last character")
		await _picker_type(pk, "Q")
		await _wait(0.2)
		await _shot("text_picker_filled")
		await _tap(JOY_BUTTON_START)
		await _frames(4)
		_check(not PadTextPicker.is_open() and code_edit.text == "7KD3Q" and submitted[0] == "7KD3Q",
			"Start accepts: field = '%s', submitted '%s'" % [code_edit.text, submitted[0]])
		_check(_focus() == code_edit, "focus returns to the field")
		# B cancels without touching the field
		await _tap(JOY_BUTTON_A)
		await _frames(6)
		pk = PadTextPicker.current()
		_check(pk != null and pk._text == "7KD3Q", "the picker starts from the field's text")
		await _picker_type(pk, "Z")
		await _tap(JOY_BUTTON_B)
		await _frames(4)
		_check(not PadTextPicker.is_open() and code_edit.text == "7KD3Q", "B cancels, the field keeps its text")
	# keyboard paste still works next to the picker
	code_edit.clear()
	code_edit.insert_text_at_caret("ABCDE")
	_check(code_edit.text == "ABCDE", "pasting into the field still works")
	code_edit.text = ""
	# name field: the picker offers lower case and a space
	var name_edit: LineEdit = lobby._name_edit
	name_edit.grab_focus()
	await _frames(2)
	await _tap(JOY_BUTTON_A)
	await _frames(6)
	pk = PadTextPicker.current()
	_check(pk != null and pk._kind == "name", "A on the name field opens the name picker")
	if pk != null:
		var name_done := [""]
		name_edit.text_submitted.connect(func(t): name_done[0] = t)
		pk._text = ""
		pk._refresh()
		await _picker_type(pk, "Z")
		await _tap(JOY_BUTTON_RIGHT_SHOULDER)   # lower case
		await _picker_type(pk, "E")
		await _tap(JOY_BUTTON_Y)                 # space
		await _picker_type(pk, "D")
		_check(pk._text == "Ze d", "name picker: Z, lower e, space, lower d (got '%s')" % pk._text)
		await _tap(JOY_BUTTON_B)
		await _frames(4)
		name_edit.text = GameSettings.player_name
	# name field -> BACK on the pad (the connect page's top-left corner)
	name_edit.grab_focus()
	await _frames(2)
	_check(await _goto(lobby._back_btn.button, JOY_BUTTON_DPAD_UP, 2), "D-pad up from the name field reaches BACK (%s)" % _focus())
	# the lobby page with a faked roster (no network): D-pad over every control, A on LAN details, B closes it
	_fake_lobby(true, false)
	await _frames(6)
	_check(lobby._lobby_page.visible and _focus() == lobby._wizard_btn.button, "host lobby: focus starts on WIZARD while START is greyed (%s)" % _focus())
	_check(await _goto(lobby._start_btn.button, JOY_BUTTON_DPAD_RIGHT, 2), "D-pad right reaches START")
	_check(await _goto(lobby._map_btn.button, JOY_BUTTON_DPAD_UP, 2), "D-pad up from START reaches MAP")
	_check(await _goto(lobby._copy_btn.button, JOY_BUTTON_DPAD_LEFT, 2), "D-pad left from MAP reaches COPY")
	_check(await _goto(lobby._wizard_btn.button, JOY_BUTTON_DPAD_DOWN, 2), "D-pad down from COPY reaches WIZARD")
	_check(await _goto(lobby._leave_btn.button, JOY_BUTTON_DPAD_LEFT, 2), "D-pad left reaches LEAVE")
	_check(await _goto(lobby._lan_btn, JOY_BUTTON_DPAD_DOWN, 2), "D-pad down reaches LAN details")
	await _tap(JOY_BUTTON_A)
	_check(lobby._lan_text.visible, "A on LAN details reveals the IP and port")
	await _shot("lobby_lan")
	await _tap(JOY_BUTTON_B)
	_check(not lobby._lan_text.visible and lobby.visible, "B hides the LAN details and stays in the lobby")
	_end_fake_lobby()
	await _frames(4)
	_fake_lobby(false, false)
	await _frames(6)
	_check(_focus() == lobby._ready_btn.button and lobby._ready_btn.visible and not lobby._start_btn.visible, "client lobby: READY has the focus (%s)" % _focus())
	_check(await _goto(lobby._wizard_btn.button, JOY_BUTTON_DPAD_LEFT, 2), "D-pad left from READY reaches WIZARD")
	_end_fake_lobby()
	await _frames(4)
	lobby.close()
	await _frames(4)
	_check(not lobby.visible and _focus() != null, "the lobby closes and the menu has a focus again")

	# ---- settings: controller section
	_check(await _goto(menu._settings_btn.button), "D-pad reaches SETTINGS")
	await _tap(JOY_BUTTON_A)
	await _frames(6)
	var sp: SettingsPanel = menu._panel
	_check(sp.visible, "A opens the settings")
	var dz0: float = sp._p_dz
	_check(await _goto(sp._dz_slider, JOY_BUTTON_DPAD_UP, 20), "D-pad scrolls down to the stick dead zone slider (%s)" % _focus())
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_check(sp._p_dz > dz0 + 0.05, "D-pad right raises the dead zone (%.2f -> %.2f)" % [dz0, sp._p_dz])
	await _tap(JOY_BUTTON_DPAD_DOWN)   # to the vibration row
	var rc0 := Pad.rumble_count
	var on_btn: Button = sp._juice_btns["pad_vibration"][1]
	_check(await _goto(on_btn, JOY_BUTTON_DPAD_RIGHT, 3) or await _goto(on_btn, JOY_BUTTON_DPAD_DOWN, 3), "D-pad reaches the vibration ON button (%s)" % _focus())
	await _tap(JOY_BUTTON_A)
	_check(sp._juice["pad_vibration"] == true and Pad.rumble_count == rc0 + 1, "ON is pending and buzzes once")
	_check(GameSettings.pad_vibration == false, "nothing is applied before APPLY (vibration still off)")
	# the screen shake slider is a normal focusable row: the D-pad reaches it and left/right move it
	var shake0: float = sp._p_shake
	var shake_ok: bool = await _goto(sp._shake_slider, JOY_BUTTON_DPAD_UP, 30) or await _goto(sp._shake_slider, JOY_BUTTON_DPAD_DOWN, 30)
	_check(shake_ok, "D-pad reaches the screen shake slider (%s)" % _focus())
	await _tap(JOY_BUTTON_DPAD_LEFT)
	await _tap(JOY_BUTTON_DPAD_LEFT)
	_check(sp._p_shake < shake0 - 0.04, "D-pad left lowers the shake strength (%.2f -> %.2f)" % [shake0, sp._p_shake])
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_check(sp._p_shake > 0.0 and sp._p_shake <= 1.0, "D-pad right raises it again (%.2f)" % sp._p_shake)
	_check(is_equal_approx(GameSettings.shake_strength, GameSettings.JUICE.shake_default), "shake strength is not applied before APPLY")
	await _wait(0.3)
	await _shot("settings_shake")
	await _wait(0.3)
	await _shot("settings_pad")
	await _tap(JOY_BUTTON_B)
	await _frames(4)
	_check(not sp.visible, "B closes the settings without applying")
	_check(GameSettings.pad_deadzone == 0.2 and not GameSettings.pad_vibration, "dead zone and vibration unchanged after B")
	await _goto(menu._play.button, JOY_BUTTON_DPAD_UP)

	# ---- PLAY -> wizard select -> map select -> run
	await _tap(JOY_BUTTON_A)
	await _frames(6)
	var sel: WizardSelect = menu._select
	_check(sel.visible and _focus() is Control and sel._cards.has(_focus()), "A on PLAY opens the wizard select on a card")
	var i0: int = sel.selected
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_check(sel.selected == i0 + 1 or (i0 == 5 and sel.selected == 5), "D-pad right selects the next wizard")
	var nn2 := KbdNav.nav_count
	_pax(JOY_AXIS_LEFT_X, -1.0)
	await _wait(1.0)
	_pax(JOY_AXIS_LEFT_X, 0.0)
	_check(KbdNav.nav_count - nn2 >= 3 and sel.selected == 0, "a held stick left runs to the first wizard (selected %d)" % sel.selected)
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_DPAD_LEFT)
	await _wait(0.2)
	await _shot("wizard_select_pad")
	await _tap(JOY_BUTTON_B)
	await _frames(4)
	_check(not sel.visible and menu._ui_layer.visible, "B backs out of the wizard select")
	await _tap(JOY_BUTTON_A)
	await _frames(6)
	await _tap(JOY_BUTTON_A)   # the card: start -> the map pick
	await _frames(6)
	var msel: MapSelect = menu._map_select
	_check(msel.visible, "A on the card opens the map select")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_DPAD_LEFT)
	await _wait(0.2)
	await _shot("map_select_pad")
	await _tap(JOY_BUTTON_A)
	for i in 60:
		await _frames(5)
		if Sim.players.size() > 0 and _find(get_tree().current_scene, "LevelUpPicker") != null:
			break
	_check(_find(get_tree().current_scene, "LevelUpPicker") != null and Sim.players.size() == 1, "the run started with pad events only")

# ------------------------------------------------------------------------------------------------ in a run

## Moves the picker's focus to the key labelled `ch` with D-pad presses and types it with A.
func _picker_type(pk: PadTextPicker, ch: String) -> bool:
	var target: Button = null
	var tr := -1
	var tc := -1
	for r in pk._grid_rows.size():
		for c in pk._grid_rows[r].size():
			var b: Button = pk._grid_rows[r][c]
			if pk._chars.has(b) and pk._chars[b] == ch:
				target = b
				tr = r
				tc = c
	if target == null:
		return false
	for i in 24:
		var f := _focus()
		if f == target:
			break
		var fr := -1
		var fc := -1
		for r in pk._grid_rows.size():
			for c in pk._grid_rows[r].size():
				if pk._grid_rows[r][c] == f:
					fr = r
					fc = c
		if fr < 0:
			return false
		if fr != tr:
			await _tap(JOY_BUTTON_DPAD_DOWN if tr > fr else JOY_BUTTON_DPAD_UP, 2)
		else:
			await _tap(JOY_BUTTON_DPAD_RIGHT if tc > fc else JOY_BUTTON_DPAD_LEFT, 2)
	if _focus() != target:
		return false
	await _tap(JOY_BUTTON_A, 2)
	return true

func _run_flow() -> void:
	var root := get_tree().current_scene
	var picker: LevelUpPicker = _find(root, "LevelUpPicker")
	var chest: ChestPanel = _find(root, "ChestPanel")
	var pm: PauseMenu = _find(root, "PauseMenu")
	var so: StatsOverlay = _find(root, "StatsOverlay")
	var emotes: EmoteLayer = _find(root, "EmoteLayer")
	var hud: Hud = _find(root, "Hud")
	Sim.waves.enabled = false
	Sim.enemies.clear()
	var pl: PlayerState = Sim.players[0]
	pl.invulnerable = true
	Sim.force_cards = PackedStringArray(["pinwheel", "dodge", "alarm_bell"])   # what --cards= does: the first hands offer these
	await _frames(100)
	if not pl.has_ability():
		Sim.dev_give_tome(pl, "dash", 1)
	_check(pl.has_ability(), "the wizard owns Dash")
	var dashes := [0]
	var on_dash := func(_id, _pos, _dir): dashes[0] += 1
	Sim.player_dash.connect(on_dash)
	await _frames(20)

	# ---- ability on A, right bumper, right trigger (no screen open)
	pl.dash_cd_left = 0.0
	await _tap(JOY_BUTTON_A)
	await _frames(6)
	_check(dashes[0] == 1 and pl.dash_cd_left > 0.0, "A with nothing open dashes (dashes=%d)" % dashes[0])
	await _wait(0.6)   # the dash itself lasts a third of a second
	pl.dash_cd_left = 0.0
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(6)
	_check(dashes[0] == 2, "the right bumper dashes too (dashes=%d)" % dashes[0])
	await _wait(0.6)
	pl.dash_cd_left = 0.0
	_pax(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _frames(4)
	_pax(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _frames(6)
	_check(dashes[0] == 3, "the right trigger dashes too (dashes=%d)" % dashes[0])
	await _wait(0.6)
	pl.dash_cd_left = 0.0
	await _tap(JOY_BUTTON_B)
	await _tap(JOY_BUTTON_X)
	await _frames(6)
	_check(dashes[0] == 3, "B and X do not fire the ability")

	# ---- ability chip with the A glyph
	await _wait(0.3)
	await _shot("hud_ability_chip")

	# ---- level-up: D-pad moves, X reroll, RB banish, A takes (and does not dash)
	dashes[0] = 0
	pl.dash_cd_left = 0.0
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	_check(picker.visible and Sim.paused_for_levelup, "the level-up opened")
	await _wait(0.5)
	_check(picker._subtitle.mode() == "pad", "the level-up hint line shows controller text")
	await _shot("levelup_pad")
	for st in ["ps", "switch"]:   # the other glyph sets: PlayStation shapes, Nintendo letters
		Pad.style_forced = st
		Pad.style = st
		Pad.rev += 1
		await _wait(0.3)
		await _shot("levelup_pad_" + st)
	Pad.style_forced = ""
	Pad.style = "xbox"
	Pad.rev += 1
	_check(_focus() == picker._cards[1], "focus starts on the middle card")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_check(picker._focus_idx == 2, "D-pad right: third card")
	await _tap(JOY_BUTTON_DPAD_LEFT)
	await _tap(JOY_BUTTON_DPAD_LEFT)
	_check(picker._focus_idx == 0, "D-pad left x2: first card")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	_check(_focus() in picker._buttons.values(), "D-pad down hops to the charge buttons")
	await _tap(JOY_BUTTON_DPAD_UP)
	var rr0: int = pl.rerolls_left
	await _tap(JOY_BUTTON_X)
	await _wait(0.5)
	_check(pl.rerolls_left == rr0 - 1, "X rerolls (%d -> %d)" % [rr0, pl.rerolls_left])
	var bb0: int = pl.banishes_left
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _wait(0.5)
	_check(pl.banishes_left == bb0 - 1, "the right bumper banishes the highlighted card (%d -> %d)" % [bb0, pl.banishes_left])
	_check(picker.visible and Sim.paused_for_levelup and dashes[0] == 0, "still choosing, no dash from X / RB")
	await _tap(JOY_BUTTON_A)
	await _frames(8)
	_check(not Sim.paused_for_levelup and not picker.visible, "A takes the card")
	_check(dashes[0] == 0 and pl.dash_cd_left <= 0.0, "the A that took the card did not dash (dashes=%d)" % dashes[0])
	await _tap(JOY_BUTTON_A)
	await _frames(6)
	_check(dashes[0] == 1, "a fresh A afterwards dashes")
	# Y skips
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	await _wait(0.5)
	var sk0: int = pl.skips_left
	await _tap(JOY_BUTTON_Y)
	await _frames(8)
	_check(pl.skips_left == sk0 - 1 and not Sim.paused_for_levelup, "Y skips the level-up (%d -> %d)" % [sk0, pl.skips_left])
	await _drain()

	# ---- chest: A skips the reel, D-pad + A collect one, Y the rest
	dashes[0] = 0
	pl.dash_cd_left = 0.0
	Sim.open_chest(0, "elite", 3)
	await _frames(8)
	_check(chest.visible, "the chest opened")
	for i in 14:
		await _wait(0.6)
		if chest._phase == ChestPanel.Phase.RESULT:
			break
		await _tap(JOY_BUTTON_A)
	_check(chest._phase == ChestPanel.Phase.RESULT, "A skipped the reel to the result")
	await _wait(1.4)
	await _shot("chest_pad")
	_check(chest._hint != null and chest._subtitle.mode() == "pad", "the chest header shows controller text")
	var left0: int = chest._entries.size()
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_A)
	await _wait(0.6)
	_check(chest._entries.size() == left0 - 1, "D-pad + A collect one card (%d -> %d)" % [left0, chest._entries.size()])
	await _tap(JOY_BUTTON_Y)
	for i in 20:
		await _wait(0.3)
		if Sim.head_for(0).is_empty():
			break
	_check(Sim.head_for(0).is_empty() and not chest.visible, "Y collects the rest and the chest closes")
	_check(dashes[0] == 0, "no dash from any A on the chest screens (dashes=%d)" % dashes[0])
	await _frames(10)

	# ---- shrine pick (the augment pick is the same panel): D-pad + A
	var pick: PickPanel = _find(root, "PickPanel")
	Sim.queue_shrine_pick(0)
	await _frames(8)
	_check(pick.visible and Sim.paused_for_levelup, "a shrine pick opened")
	await _wait(0.5)
	_check(_focus() == pick._cards[1], "the shrine pick starts on the middle card")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_check(_focus() == pick._cards[2], "D-pad right: third card")
	await _shot("shrine_pick_pad")
	await _tap(JOY_BUTTON_A)
	await _frames(10)
	_check(not pick.visible and not Sim.paused_for_levelup, "A takes the shrine blessing")
	await _frames(10)

	# ---- pause: Start opens, D-pad moves, B resumes, Start again
	await _tap(JOY_BUTTON_START)
	await _frames(4)
	_check(pm.visible and Sim.paused, "Start pauses")
	var tp: int = Sim.tick
	await _wait(0.3)
	_check(Sim.tick == tp, "the sim is frozen while paused")
	await _wait(0.2)
	await _shot("pause_pad")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	_check(_focus() == pm._grim_btn.button, "D-pad down in the pause menu")
	await _tap(JOY_BUTTON_A)
	await _frames(6)
	_check(pm._grimoire.visible and _focus() != null, "A opens the Grimoire with a focus")
	await _tap(JOY_BUTTON_B)
	await _frames(4)
	_check(not pm._grimoire.visible and pm.visible and _focus() == pm._grim_btn.button, "B closes the Grimoire, the pause menu stays")
	await _tap(JOY_BUTTON_B)
	await _frames(4)
	_check(not pm.visible and not Sim.paused, "B resumes")
	await _tap(JOY_BUTTON_START)
	await _frames(4)
	_check(pm.visible, "Start pauses again")
	await _tap(JOY_BUTTON_START)
	await _frames(4)
	_check(not pm.visible and not Sim.paused, "Start resumes")
	await _frames(20)
	var t2: int = Sim.tick
	await _frames(20)
	_check(Sim.tick > t2, "the sim runs again")

	# ---- emotes on the D-pad
	var seen := []
	var on_emote := func(pid, e): seen.append([pid, e])
	Sim.player_emote.connect(on_emote)
	await _wait(1.1)
	for pair in [[JOY_BUTTON_DPAD_UP, 0], [JOY_BUTTON_DPAD_DOWN, 1], [JOY_BUTTON_DPAD_LEFT, 2], [JOY_BUTTON_DPAD_RIGHT, 3]]:
		await _tap(pair[0])
		await _wait(1.1)
	Sim.player_emote.disconnect(on_emote)
	_check(seen == [[0, 0], [0, 1], [0, 2], [0, 3]], "D-pad up / down / left / right send emotes 0..3 (%s)" % [seen])
	var nn3 := KbdNav.nav_count
	await _tap(JOY_BUTTON_DPAD_UP)
	_check(KbdNav.nav_count == nn3, "the D-pad does not navigate while a run is going")
	await _wait(1.1)

	# ---- stats: Back held, double tap pins
	_pb(JOY_BUTTON_BACK)
	await _frames(6)
	_check(so._held, "holding Back shows the stats")
	_pb(JOY_BUTTON_BACK, false)
	await _frames(6)
	_check(not so._held, "released Back hides them")
	await _tap(JOY_BUTTON_BACK, 1)
	await _tap(JOY_BUTTON_BACK, 1)
	await _frames(2)
	_check(so._pin_me, "double-tapping Back pins the stats (solo)")
	await _wait(0.5)
	await _shot("stats_pad")
	await _tap(JOY_BUTTON_BACK, 1)
	await _tap(JOY_BUTTON_BACK, 1)
	await _frames(2)
	_check(not so._pin_me, "double-tap again unpins")
	await _wait(0.4)

	# ---- rumble hooks
	var rc := Pad.rumble_count
	GameSettings.pad_vibration = false
	Sim.player_hurt.emit(0, 5.0, Vector2.ZERO)
	_check(Pad.rumble_count == rc, "no rumble while the setting is off")
	GameSettings.pad_vibration = true
	Pad.active = true
	Sim.player_hurt.emit(0, 5.0, Vector2.ZERO)
	_check(Pad.rumble_count == rc + 1, "a hit rumbles when vibration is on")
	Sim.landing_slam.emit(pl.pos, 3.0)
	_check(Pad.rumble_count == rc + 2, "a landing slam nearby rumbles")
	Pad.active = false
	Sim.player_hurt.emit(0, 5.0, Vector2.ZERO)
	_check(Pad.rumble_count == rc + 2, "no rumble when the keyboard is the device in use")
	GameSettings.pad_vibration = false
	Pad.active = true

	# ---- endless prompt: a stick held through the boss kill does not answer it
	await _victory_prompt(root)
	Sim.player_dash.disconnect(on_dash)

	# ---- end screen: D-pad to MAIN MENU, A
	if not await _defeat():
		print("FAIL no end screen")
		fails += 1
		return
	var end: EndScreen = _find(get_tree().current_scene, "EndScreen")
	_check(_focus() == end.primary_button, "the end screen starts on the primary button (%s)" % _focus())
	await _wait(0.3)
	await _shot("end_pad")
	var reached := await _goto(end.secondary_button, JOY_BUTTON_DPAD_DOWN, 2)
	if not reached:
		reached = await _goto(end.secondary_button, JOY_BUTTON_DPAD_RIGHT, 2)
	_check(reached, "D-pad reaches MAIN MENU")
	await _tap(JOY_BUTTON_A)
	for i in 30:
		await _frames(5)
		if get_tree().current_scene != null and get_tree().current_scene.name == "MainMenu":
			break
	_check(get_tree().current_scene != null and get_tree().current_scene.name == "MainMenu", "A on MAIN MENU returns to the menu")

func _victory_prompt(root: Node) -> void:
	var vp: VictoryPrompt = _find(root, "VictoryPrompt")
	var kt := -1
	for k in Sim.enemies.defs.size():
		if Sim.enemies.defs[k].final_boss and Sim.enemies.defs[k].boss_kind == (1 if Sim.map_id == "graveyard" else 0):
			kt = k
	var pl: PlayerState = Sim.players[0]
	pl.invulnerable = true
	var ki := Sim.enemies.spawn(kt, pl.pos + Vector2(0, -10), 2, 1.0)
	Sim.enemies.boss_finish(ki)
	_pax(JOY_AXIS_LEFT_X, 1.0)   # walking right when the boss falls
	for i in 240:
		await get_tree().physics_frame
		if vp.visible:
			break
	_check(vp.visible and Sim.victory_wait, "the endless prompt opened")
	await get_tree().process_frame
	var nn := KbdNav.nav_count
	await _wait(1.0)
	_check(_focus() == vp.keep_button and KbdNav.nav_count == nn, "a stick held from before does not move the prompt's focus")
	await _shot("endless_prompt_pad")
	_pax(JOY_AXIS_LEFT_X, 0.0)
	await _wait(0.7)   # past the prompt's own grace
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_check(_focus() == vp.finish_button, "D-pad right: FINISH RUN")
	await _tap(JOY_BUTTON_DPAD_LEFT)
	_check(_focus() == vp.keep_button, "D-pad left: KEEP GOING")
	await _tap(JOY_BUTTON_A)
	await _frames(8)
	_check(not vp.visible and Sim.endless and Sim.run_state == Sim.RunState.RUNNING, "A on KEEP GOING continues the run (endless)")
	var t1: int = Sim.tick
	await _frames(20)
	_check(Sim.tick > t1, "the clock runs after Keep going")

func _defeat() -> bool:
	for id in Sim.players:
		var p = Sim.players[id]
		p.hp = 0.0
		p.alive = false
		p.stats.killed_by_type = 2
	var end: EndScreen = _find(get_tree().current_scene, "EndScreen")
	for i in 600:
		await get_tree().process_frame
		if end.visible:
			await get_tree().create_timer(0.7).timeout
			return true
	return false

func _drain() -> void:
	for i in 12:
		if Sim.head_for(0).is_empty():
			break
		Sim.auto_resolve(0)
		await _frames(3)
	await _frames(4)

# ------------------------------------------------------------------------------------------------ hot-plug, hints

func _hotplug_and_hints() -> void:
	var menu := get_tree().current_scene
	await _frames(20)
	# unplugging a pad in a menu keeps the focus and falls back to the keyboard hints
	Pad._set_active(true, 0)
	var f0 := _focus()
	Input.joy_connection_changed.emit(0, false)
	await _frames(3)
	_check(not Pad.active, "unplugging the last pad switches to the keyboard hints")
	_check(_focus() == f0, "the menu focus survives an unplug")
	Input.joy_connection_changed.emit(0, true)
	await _frames(3)
	await _tap(JOY_BUTTON_DPAD_DOWN)
	_check(Pad.active and _focus() != f0, "plugging in again: the D-pad works at once")
	# the hint line follows the device live
	var h := HintLine.new().setup("W / S choose", "{DPAD_V} choose", " ")
	add_child(h)
	await _frames(2)
	_check(h.mode() == "pad", "hint line: pad text while a pad is in use")
	_kbd(KEY_W)
	await _frames(3)
	_check(h.mode() == "kb" and not Pad.active, "hint line: a key press switches it back to keyboard text, live")
	await _tap(JOY_BUTTON_A)
	await _frames(3)
	_check(h.mode() == "pad", "hint line: and a pad press back to controller text")
	h.queue_free()
	# mid-run: the pad in use disappears -> the pause menu opens
	Sim.start_run(randi())
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _frames(12)
	var root := get_tree().current_scene
	var pm: PauseMenu = _find(root, "PauseMenu")
	Sim.waves.enabled = false
	Sim.enemies.clear()
	Sim.players[0].invulnerable = true
	await _frames(100)
	await _tap(JOY_BUTTON_DPAD_UP)   # a pad press: the pad is the device in use
	_check(Pad.active and not pm.visible, "in a run, pad in use, nothing open")
	Input.joy_connection_changed.emit(0, false)
	await _frames(6)
	_check(pm.visible and Sim.paused, "the pad in use is unplugged mid-run: the game pauses")
	_check(_focus() != null, "the pause menu has a focus after the unplug")
	_kbd(KEY_ESCAPE)
	await _frames(4)
	_check(not pm.visible and not Sim.paused, "Esc resumes from the keyboard")
	# an idle pad unplugged while the keyboard plays does not pause
	await _tap(JOY_BUTTON_DPAD_UP)
	_kbd(KEY_W)
	await _frames(3)
	Input.joy_connection_changed.emit(0, false)
	await _frames(4)
	_check(not pm.visible, "an unplug while the keyboard is in use does not pause")
	Sim.enter_idle()
