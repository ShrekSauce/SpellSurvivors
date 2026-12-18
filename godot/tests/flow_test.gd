extends Node
## godot --headless --path . res://tests/flow_test.tscn
## menu -> PLAY -> wizard select (BACK once, then pick with a 1-4 key) -> START RUN -> forced defeat ->
## MAIN MENU -> PLAY -> select -> START RUN -> defeat -> MAIN MENU; checks counts stay flat, that the
## picked wizard reaches Sim.add_player (join data) and is remembered in GameSettings.

func _counts(label: String) -> Array:
	var c := [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))]
	print("COUNTS %s nodes=%d orphans=%d tick=%d players=%d enemies=%d paused=%s" % [label, c[0], c[1],
		Sim.tick, Sim.players.size(), Sim.enemies.count, Sim.paused])
	return c

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _find(root: Node, cls: String) -> Node:
	for c in root.get_children():
		if c.get_class() == cls or (c.get_script() and c.get_script().get_global_name() == cls):
			return c
	return null

func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)

## Synthetic keyboard event (both keycodes set, like a real key). `echo` = OS auto-repeat of a held key.
func _kbd(code: Key, down := true, echo := false, uni := 0) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	ev.echo = echo
	ev.unicode = uni
	Input.parse_input_event(ev)

func _tap(code: Key, uni := 0) -> void:
	_kbd(code, true, false, uni)
	await _frames(3)
	_kbd(code, false)
	await _frames(3)

func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()

func _shot(name: String, prefix := "kbd_") -> void:
	if "--shots" in OS.get_cmdline_user_args():
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("res://shots/%s%s.png" % [prefix, name])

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

## Level-up with the keyboard: a key held while the cards open does nothing until it is released and pressed again.
func _kbd_levelup() -> int:
	var fails := 0
	var picker: LevelUpPicker = _find(get_tree().current_scene, "LevelUpPicker")
	_kbd(KEY_D)                      # walking right when the level-up pops
	await _frames(2)
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	if not (picker.visible and Sim.paused_for_levelup):
		print("FAIL level-up did not open"); return 1
	await get_tree().create_timer(0.45).timeout
	for i in 3:
		_kbd(KEY_D, true, true)      # OS auto-repeat of the held key
		await _frames(2)
	if picker._focus_idx != 1:
		print("FAIL held D moved the level-up focus: ", picker._focus_idx); fails += 1
	_kbd(KEY_D, false)
	await _frames(2)
	await _tap(KEY_D)
	if picker._focus_idx != 2 or not picker._cards[2].has_focus():
		print("FAIL re-pressed D did not move the focus to the right card: ", picker._focus_idx); fails += 1
	await _shot("levelup")
	await _tap(KEY_A)
	await _tap(KEY_A)
	if picker._focus_idx != 0:
		print("FAIL A did not move left: ", picker._focus_idx); fails += 1
	await _tap(KEY_S)                # S hops down to the REROLL / SKIP / BANISH row
	var fo := _focus()
	if fo == null or not (fo in picker._buttons.values()):
		print("FAIL S did not reach the charge buttons: ", fo); fails += 1
	await _tap(KEY_W)
	await _tap(KEY_D)
	_kbd(KEY_SPACE)
	await get_tree().create_timer(0.22).timeout   # mid select animation (rendered runs only)
	await _shot("a", "pick_anim_")
	_kbd(KEY_SPACE, false)
	await _frames(6)
	if Sim.paused_for_levelup or picker.visible:
		print("FAIL Space did not take the card"); fails += 1
	# Space held while the next level-up opens: ignored until released and pressed again.
	_kbd(KEY_SPACE)
	await _frames(2)
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	await get_tree().create_timer(0.45).timeout
	for i in 3:
		_kbd(KEY_SPACE, true, true)
		await _frames(2)
	if not (picker.visible and Sim.paused_for_levelup):
		print("FAIL held Space took a card"); fails += 1
	_kbd(KEY_SPACE, false)
	await _frames(2)
	await _tap(KEY_SPACE)
	await _frames(6)
	if Sim.paused_for_levelup:
		print("FAIL Space after release did not take the card"); fails += 1
	return fails

func _ready() -> void:
	get_tree().current_scene = null # stay alive across change_scene_to_file
	_run()

func _run() -> void:
	var fails := 0
	Meta.use_test_profile("user://meta_flow_test.json")   # own save file, never the real profile
	Meta.unlock_all = false
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/ui/menu/main_menu.tscn")
	await _frames(5)
	var menu := get_tree().current_scene
	print("menu scene: ", menu.name, " tick=", Sim.tick, " paused=", Sim.paused)
	var t0: int = Sim.tick
	await _frames(30)
	if Sim.tick != t0:
		print("FAIL sim ticking in menu"); fails += 1
	# Keyboard selection: WASD / Space on the main menu, the shop and a text field (core/kbd_nav.gd).
	if _focus() != menu._play.button:
		print("FAIL main menu should start focused on PLAY: ", _focus()); fails += 1
	await _tap(KEY_S)
	if _focus() != menu._multi.button:
		print("FAIL S did not move main menu focus down"); fails += 1
	await _shot("menu")
	await _tap(KEY_W)
	if _focus() != menu._play.button:
		print("FAIL W did not move main menu focus up"); fails += 1
	await _tap(KEY_S); await _tap(KEY_S)
	if _focus() != menu._shop_btn.button:
		print("FAIL main menu focus not on SHOP"); fails += 1
	await _tap(KEY_SPACE)
	await _frames(5)
	var shop: ShopPanel = menu._shop
	if not shop.visible or _focus() != shop._first_buy:
		print("FAIL Space on SHOP / first tile focus"); fails += 1
	else:
		await _tap(KEY_D)
		var f1 := _focus()
		await _tap(KEY_S)
		var f2 := _focus()
		await _shot("shop")
		if f1 == shop._first_buy or f2 == f1 or f2.global_position.y <= f1.global_position.y:
			print("FAIL shop grid D / S navigation"); fails += 1
		var before: int = Meta.owned_ranks()
		var gold0: int = Meta.gold
		Meta.gold = 100000
		_kbd(KEY_SPACE)   # a Button fires on key release: release in the same frame (no stray mouse-motion in between)
		_kbd(KEY_SPACE, false)
		await _frames(2)
		if Meta.owned_ranks() != before + 1:
			print("FAIL Space did not buy on the focused shop tile"); fails += 1
		Meta.refund_all()
		Meta.gold = gold0
	shop.close()
	await _frames(3)
	menu._open_lobby()
	await _frames(5)
	var code_edit: LineEdit = menu._lobby._code_edit
	code_edit.grab_focus()
	await _frames(2)
	for ch in "wasd ":
		var kc: Key = KEY_SPACE if ch == " " else ch.to_upper().unicode_at(0)
		await _tap(kc, ch.unicode_at(0))
	if code_edit.text.to_lower() != "wasd ":
		print("FAIL typing wasd + space into the join-code field gave '%s'" % code_edit.text); fails += 1
	code_edit.text = ""
	menu._lobby.close()
	await _frames(3)
	# Locked wizards: Rime (key 3) can be looked at, START RUN refuses it, the SHOP opens and closes from the menu.
	menu._on_play()
	await _frames(5)
	_key(KEY_3)
	await _frames(3)
	var lsel: WizardSelect = menu._select
	menu._select._on_go()
	await _frames(3)
	if not (lsel.selected_id() == "rime" and lsel._cards[2].locked and lsel._go.button.disabled and lsel.visible and not menu._map_select.visible):
		print("FAIL a locked wizard could be started"); fails += 1
	_key(KEY_1)
	await _frames(3)
	if lsel._go.button.disabled or lsel._cards[0].locked:
		print("FAIL Orbit should be playable"); fails += 1
	lsel.close()
	await _frames(3)
	menu._open_shop()
	await _frames(5)
	if not menu._shop.visible or menu._ui_layer.visible:
		print("FAIL shop did not open"); fails += 1
	menu._shop.close()
	await _frames(3)
	if menu._shop.visible or not menu._ui_layer.visible:
		print("FAIL shop did not close"); fails += 1
	Meta.unlock_all = true                                  # the picks below include locked wizards
	var base = _counts("menu0")
	var samples := []
	var saved_wizard: String = GameSettings.wizard
	# Wizard picks per round: Rime (key 3, starts Frost Nova), then Kiln (key 2, starts Fireball).
	# Rounds 2 and 3 are the new wizards (Volt key 5, Dusk key 6); the map pick alternates park / graveyard / park.
	var picks := [["rime", KEY_3, "nova"], ["volt", KEY_5, "chain_spark"], ["dusk", KEY_6, "moon_glaive"]]
	var maps := ["park", "graveyard", "park"]
	for round in 3:
		menu._on_play()
		await _frames(5)
		var sel: WizardSelect = menu._select
		if not sel.visible or menu._ui_layer.visible:
			print("FAIL PLAY did not open the select screen"); fails += 1
		if round == 0: # BACK returns to the menu and keeps the pick
			_key(KEY_4)
			await _frames(3)
			sel.close()
			await _frames(3)
			if sel.visible or not menu._ui_layer.visible or GameSettings.wizard != "clover":
				print("FAIL BACK (wizard=%s)" % GameSettings.wizard); fails += 1
			menu._on_play()
			await _frames(5)
		_key(picks[round][1])
		await _frames(3)
		if sel.selected_id() != picks[round][0]:
			print("FAIL key select: ", sel.selected_id()); fails += 1
		sel._go.pressed.emit() # START RUN -> the map pick
		await _frames(5)
		var msel: MapSelect = menu._map_select
		if not msel.visible or sel.visible:
			print("FAIL the map pick did not open after the wizard select"); fails += 1
		if round == 0: # BACK from the map pick returns to the wizard select
			msel.close()
			await _frames(3)
			if msel.visible or not sel.visible or sel.selected_id() != picks[0][0]:
				print("FAIL BACK from the map pick"); fails += 1
			sel._go.pressed.emit()
			await _frames(5)
		msel.select(MapSelect.MAPS.find_custom(func(m): return m.id == maps[round]))
		msel._go.pressed.emit() # START RUN
		await _frames(5)
		if Sim.map_id != maps[round] or (Sim.map.def.resource_path.get_file().get_basename() != maps[round]):
			print("FAIL map not applied: ", Sim.map_id, " ", Sim.map.def.resource_path); fails += 1
		var pl: PlayerState = Sim.players.get(0)
		if pl == null or pl.wizard_id != picks[round][0] or pl.spells[0].def.id != picks[round][2] \
				or GameSettings.wizard != picks[round][0] or Sim.player_joins.get(0, {}).get("wizard") != picks[round][0]:
			print("FAIL wizard not applied: ", pl.wizard_id if pl else "no player"); fails += 1
		await _frames(600)
		_counts("play%d" % round)
		if round == 0:
			fails += await _kbd_levelup()
		# pause menu: Esc opens, sim frozen, Esc closes
		var pm: PauseMenu = _find(get_tree().current_scene, "PauseMenu")
		var ev := InputEventKey.new()
		ev.keycode = KEY_ESCAPE
		ev.pressed = true
		Input.parse_input_event(ev)
		await _frames(3)
		var tp: int = Sim.tick
		await _frames(30)
		if not (pm.visible and Sim.paused and Sim.tick == tp):
			print("FAIL pause menu"); fails += 1
		pm.close()
		await _frames(10)
		if Sim.tick <= tp:
			print("FAIL resume"); fails += 1
		if not await _defeat():
			print("FAIL no end screen"); fails += 1
			break
		var end: EndScreen = _find(get_tree().current_scene, "EndScreen")
		end.secondary_button.pressed.emit()
		await _frames(10)
		await get_tree().process_frame
		menu = get_tree().current_scene
		print("back at: ", menu.name, " players=", Sim.players.size(), " enemies=", Sim.enemies.count,
			" paused=", Sim.paused, " time_scale=", Engine.time_scale)
		if menu.name != "MainMenu" and menu.get_script() == null:
			fails += 1
		await _frames(30)
		var cnt: Array = _counts("menu%d" % (round + 1))
		# The pedestal hero is the last-picked wizard model: different wizards have different part counts.
		cnt[0] -= 1 + menu._hero.find_children("*", "", true, false).size()
		samples.append(cnt)
	if samples.size() == 3 and (samples[0] != samples[1] or samples[1] != samples[2]):
		print("FAIL counts not flat: ", samples); fails += 1
	GameSettings.set_wizard(saved_wizard)
	print("FLOWTEST ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(fails)
