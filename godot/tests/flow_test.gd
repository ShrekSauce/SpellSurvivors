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

func _ready() -> void:
	get_tree().current_scene = null # stay alive across change_scene_to_file
	_run()

func _run() -> void:
	var fails := 0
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
