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
	if c[1] > 0 and "--orphans" in OS.get_cmdline_user_args():
		print_orphan_nodes()   # dev: names the leaked nodes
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

## The multiplayer lobby with the keyboard only (WASD + Space + Esc): the page, the default focus, every button reachable.
func _lobby_keyboard(menu: MainMenu) -> int:
	var fails := 0
	var lobby: LobbyPanel = menu._lobby
	menu._open_lobby()
	await _frames(4)
	if _focus() != lobby._host_online_btn.button:
		print("FAIL the connect page should start on HOST ONLINE (focus: %s)" % _focus()); fails += 1
	await _tap(KEY_W)
	if _focus() != lobby._name_edit:
		print("FAIL W from HOST ONLINE should reach the name field (focus: %s)" % _focus()); fails += 1
	_fake_lobby(true, false)
	await _frames(6)
	var wiz_asked := [0]
	lobby.change_wizard.connect(func(): wiz_asked[0] += 1)
	if not (lobby._lobby_page.visible and not lobby._connect_page.visible and lobby._start_btn.visible and lobby._start_btn.button.disabled and not lobby._ready_btn.visible and lobby._map_btn.visible):
		print("FAIL lobby page as host with Sam not ready: START should be visible but disabled"); fails += 1
	if not lobby._status_lbl.text.contains("Sam"):
		print("FAIL the status line should name Sam ('%s')" % lobby._status_lbl.text); fails += 1
	if _focus() != lobby._wizard_btn.button:
		print("FAIL the host lobby should start on WIZARD while START is greyed (focus: %s)" % _focus()); fails += 1
	await _shot("lobby_host")
	await _tap(KEY_D)
	if _focus() != lobby._start_btn.button:
		print("FAIL D from WIZARD should reach START (focus: %s)" % _focus()); fails += 1
	await _tap(KEY_A)
	await _tap(KEY_A)
	if _focus() != lobby._leave_btn.button:
		print("FAIL A, A from START should reach LEAVE (focus: %s)" % _focus()); fails += 1
	await _tap(KEY_W)
	if _focus() != lobby._copy_btn.button:
		print("FAIL W from LEAVE should reach COPY (focus: %s)" % _focus()); fails += 1
	await _tap(KEY_D)
	if _focus() != lobby._map_btn.button:
		print("FAIL D from COPY should reach MAP (focus: %s)" % _focus()); fails += 1
	await _tap(KEY_S)
	if _focus() != lobby._start_btn.button:
		print("FAIL S from MAP should reach START (focus: %s)" % _focus()); fails += 1
	await _tap(KEY_S)
	if _focus() != lobby._lan_btn:
		print("FAIL S from START should reach LAN details (focus: %s)" % _focus()); fails += 1
	await _tap(KEY_SPACE)
	if not lobby._lan_text.visible or not lobby._lan_text.text.contains("IP "):
		print("FAIL Space on LAN details should reveal the IP and port ('%s')" % lobby._lan_text.text); fails += 1
	await _shot("lobby_lan")
	_kbd(KEY_ESCAPE)
	_kbd(KEY_ESCAPE, false)
	await _frames(3)
	if lobby._lan_text.visible or not lobby.visible:
		print("FAIL Esc should only hide the LAN details, not leave the lobby"); fails += 1
	lobby._wizard_btn.grab()
	await _tap(KEY_SPACE)
	if wiz_asked[0] != 1:
		print("FAIL Space on WIZARD should ask for the wizard select (%d)" % wiz_asked[0]); fails += 1
	await _frames(3)
	if not (menu._select.visible and not lobby.visible):
		print("FAIL WIZARD should open the wizard select over the lobby"); fails += 1
	menu._select.close()   # back to the lobby (as BACK / CONFIRM do)
	await _frames(4)
	if not lobby.visible or _focus() == null:
		print("FAIL the lobby should be back, with a focus, after the wizard select closes"); fails += 1
	_fake_lobby(true, true)
	await _frames(4)
	if lobby._start_btn.button.disabled or not lobby._status_lbl.text.contains("Everyone is ready"):
		print("FAIL START should be enabled with everyone ready ('%s')" % lobby._status_lbl.text); fails += 1
	# the same page as a client (a new session): READY instead of START, no MAP, READY has the focus
	_end_fake_lobby()
	await _frames(4)
	_fake_lobby(false, false)
	await _frames(6)
	if not (lobby._ready_btn.visible and not lobby._start_btn.visible and not lobby._map_btn.visible):
		print("FAIL client lobby: READY should replace START and MAP should be hidden"); fails += 1
	if _focus() != lobby._ready_btn.button:
		print("FAIL the client lobby should start on READY (focus: %s)" % _focus()); fails += 1
	await _shot("lobby_client")
	_end_fake_lobby()
	await _frames(4)
	if not lobby._connect_page.visible:
		print("FAIL the panel should fall back to the connect page when the session ends"); fails += 1
	lobby.close()
	await _frames(3)
	return fails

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

## Spell previews (design B, the fixed stage right of the level-up cards): focusing a spell card with a clip plays that clip on the stage,
## moving the focus to a tome blanks the stage without moving anything, the setting off gives the old layout, and none of it touches the sim.
func _preview_flow() -> int:
	var fails := 0
	var picker: LevelUpPicker = _find(get_tree().current_scene, "LevelUpPicker")
	GameSettings.spell_previews = true
	Sim.force_cards = PackedStringArray(["garlic", "damage", "ricochet"])
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	await get_tree().create_timer(0.5).timeout
	if not (picker.visible and Sim.paused_for_levelup):
		print("FAIL preview hand did not open"); Sim.force_cards = PackedStringArray(); return 1
	var ids: Array = []
	for c in Sim.current_levelup(0)["cards"]:
		ids.append(c["id"])
	var gi := ids.find("garlic")
	var ti := ids.find("damage")
	if gi < 0 or ti < 0:
		print("FAIL forced hand has no Garlic / tome: ", ids); Sim.force_cards = PackedStringArray(); return 1
	if not picker.preview_info()["on"]:
		print("FAIL the stage is not on for a hand with spell cards"); fails += 1
	var tick0: int = Sim.tick
	picker._cards[gi].grab_focus()
	var t := 0.0
	while t < 6.0 and not picker.preview_info()["playing"]:
		await _frames(2)
		t += 0.033
	var info: Dictionary = picker.preview_info()
	if info["clip"] != "garlic" or not info["playing"]:
		print("FAIL focusing Garlic did not play its clip: ", info); fails += 1
	var stage_at: Vector2 = picker._stage.position
	var card_at: Vector2 = picker._cards[0].global_position
	picker._cards[ti].grab_focus()
	await _frames(6)
	info = picker.preview_info()
	if info["clip"] != "" or info["playing"] or not info["on"]:
		print("FAIL focusing the tome did not blank the stage: ", info); fails += 1
	if picker._stage.position != stage_at or picker._cards[0].global_position != card_at:
		print("FAIL the layout moved when the focus went to a tome"); fails += 1
	picker._cards[gi].grab_focus()
	await _frames(4)
	if picker.preview_info()["clip"] != "garlic":
		print("FAIL moving the focus back did not queue the clip: ", picker.preview_info()); fails += 1
	if Sim.tick != tick0 or not Sim.paused_for_levelup:
		print("FAIL previews moved the sim: tick %d -> %d" % [tick0, Sim.tick]); fails += 1
	# the setting off: the hand redraws without a stage
	GameSettings.spell_previews = false
	Sim.reroll(0)
	await _frames(8)
	await get_tree().create_timer(0.4).timeout
	if picker.preview_info()["on"] or picker._stage.visible:
		print("FAIL previews off still shows the stage"); fails += 1
	GameSettings.spell_previews = true
	await _frames(2)
	var guard := 0
	while Sim.paused_for_levelup and guard < 20:
		guard += 1
		Sim.apply_card(0, 0)
		await _frames(6)
	Sim.force_cards = PackedStringArray()
	await get_tree().create_timer(0.3).timeout
	if picker.visible or picker.preview_info()["clip"] != "":
		print("FAIL the stage is still up after the pick: ", picker.preview_info()); fails += 1
	return fails

## Space is the confirm key of the pick and chest screens AND the Dash / Blink ability key: the press that confirms or closes a
## screen must not also fire the ability, and nothing fires while a screen is open; a fresh press afterwards does.
func _ability_space_flow() -> int:
	var fails := 0
	var picker: LevelUpPicker = _find(get_tree().current_scene, "LevelUpPicker")
	var chest: ChestPanel = _find(get_tree().current_scene, "ChestPanel")
	var pl: PlayerState = Sim.players[0]
	Sim.dev_give_tome(pl, "dash", 1)
	var dashes := [0]
	var cb := func(_id, _pos, _dir): dashes[0] += 1
	Sim.player_dash.connect(cb)
	await _frames(20)
	pl.dash_cd_left = 0.0
	# 1. level-up screen: Space takes the card and must not dash
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	if not (picker.visible and Sim.paused_for_levelup):
		print("FAIL ability: level-up did not open"); Sim.player_dash.disconnect(cb); return 1
	await get_tree().create_timer(0.45).timeout
	await _tap(KEY_SPACE)
	await _frames(12)
	if Sim.paused_for_levelup or picker.visible:
		print("FAIL ability: Space did not take the card"); fails += 1
	if dashes[0] != 0 or pl.dash_cd_left > 0.0:
		print("FAIL ability: the Space that took a card also dashed (dashes=%d)" % dashes[0]); fails += 1
	# 2. screen closed: a fresh press dashes
	await _tap(KEY_SPACE)
	await _frames(6)
	if dashes[0] != 1 or pl.dash_cd_left <= 0.0:
		print("FAIL ability: Space with no screen open did not dash (dashes=%d)" % dashes[0]); fails += 1
	# 3. chest screen: Space closes it (TAKE) without a dash
	pl.dash_cd_left = 0.0
	Sim.open_chest(0, "elite", 1)
	await _frames(8)
	if not chest.visible:
		print("FAIL ability: chest did not open"); fails += 1
	for i in 10:   # the loot reel skips on Space, then Space collects: keep pressing until the sim runs again
		await get_tree().create_timer(0.6).timeout
		if Sim.head_for(0).is_empty() and not Sim.paused_for_levelup:
			break   # closed (the close lags the press by the collect animation): no further press until the checks below
		await _tap(KEY_SPACE)
	await _frames(8)
	if Sim.paused_for_levelup or not Sim.head_for(0).is_empty():
		print("FAIL ability: Space did not close the chest"); fails += 1
	if dashes[0] != 1:
		print("FAIL ability: the Space that closed the chest also dashed (dashes=%d)" % dashes[0]); fails += 1
	await _tap(KEY_SPACE)
	await _frames(6)
	if dashes[0] != 2:
		print("FAIL ability: Space after the chest closed did not dash (dashes=%d)" % dashes[0]); fails += 1
	# 4. Space held through a level-up that opens (and its auto-repeat) never dashes
	pl.dash_cd_left = 0.0
	_kbd(KEY_SPACE)
	await _frames(2)
	var before: int = dashes[0]
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	for i in 3:
		_kbd(KEY_SPACE, true, true)
		await _frames(2)
	_kbd(KEY_SPACE, false)
	await _frames(2)
	if dashes[0] != before + 1 and dashes[0] != before:
		print("FAIL ability: unexpected dash count while Space was held (%d -> %d)" % [before, dashes[0]]); fails += 1
	await _drain_picks()
	Sim.player_dash.disconnect(cb)
	print("ability flow: dashes=%d fails=%d" % [dashes[0], fails])
	return fails

## Resolves whatever the pick queue shows (level-ups: first card, chests: close) so the sim runs again.
func _drain_picks() -> void:
	for i in 12:
		var h: Dictionary = Sim.head_for(0)
		if h.is_empty():
			break
		Sim.auto_resolve(0)
		await _frames(3)
	await _frames(4)

func _ticks_again(label: String) -> int:
	var t: int = Sim.tick
	await _frames(40)
	if Sim.tick <= t:
		print("FAIL sim does not run after: ", label, " (paused=%s levelup_pause=%s)" % [Sim.paused, Sim.paused_for_levelup])
		return 1
	return 0

## Interaction edge cases (QA 2026-12-18): queued picks, pause at odd moments, death during a pick, restart state.
func _edge_cases() -> int:
	var fails := 0
	Sim.start_run(randi())   # what the menu's START RUN does
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _frames(10)
	var root := get_tree().current_scene
	var picker: LevelUpPicker = _find(root, "LevelUpPicker")
	var chest: ChestPanel = _find(root, "ChestPanel")
	var pm: PauseMenu = _find(root, "PauseMenu")
	var end: EndScreen = _find(root, "EndScreen")
	var hud: Hud = _find(root, "Hud")
	var so: StatsOverlay = _find(root, "StatsOverlay")
	Sim.waves.enabled = false
	Sim.enemies.clear()
	var p: PlayerState = Sim.players[0]
	p.invulnerable = true
	await _frames(100)   # past the run-start drop
	fails += await _ticks_again("start")
	# 1. a level-up arriving while a chest is open waits its turn; closing the chest shows it
	Sim.open_chest(0, "elite", 3)
	await _frames(10)
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(10)
	if not (chest.visible and Sim.paused_for_levelup and not picker.visible):
		print("FAIL level-up during a chest: chest=%s picker=%s" % [chest.visible, picker.visible]); fails += 1
	Sim.close_chest(0)
	await _frames(40)
	if not picker.visible:
		print("FAIL the queued level-up did not show after the chest closed"); fails += 1
	# 2. two level-ups queued: both are answered one after the other
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(4)
	await _drain_picks()
	if picker.visible or chest.visible or Sim.paused_for_levelup or not Sim.head_for(0).is_empty():
		print("FAIL queued level-ups left something open"); fails += 1
	fails += await _ticks_again("queued level-ups")
	# 3. pause during the run-start drop / a pick, then resume
	pm.open()
	await _frames(3)
	var tp: int = Sim.tick
	await _frames(20)
	if not (pm.visible and Sim.paused and Sim.tick == tp):
		print("FAIL pause freeze"); fails += 1
	pm.close()
	fails += await _ticks_again("pause / resume")
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	pm.open()   # Esc over a pick: either refused or harmless
	await _frames(3)
	pm.close()
	await _drain_picks()
	fails += await _ticks_again("pause over a pick")
	# 4. Tab held when a pick opens: no stats panel over the cards; released, it works again
	_kbd(KEY_TAB)
	await _frames(3)
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	if so._held or so._me_panel.modulate.a > 0.1 and picker.visible:
		print("FAIL stats panel shown over a pick while Tab is held"); fails += 1
	_kbd(KEY_TAB, false)
	await _drain_picks()
	# 5. dying during a pick: the end screen shows, no pick UI is left, nothing is stuck paused
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	Sim._end_run(Sim.RunState.DEFEAT)
	for i in 600:
		await get_tree().process_frame
		if end.visible:
			break
	await get_tree().create_timer(0.7).timeout
	if not end.visible or picker.visible:
		print("FAIL death during a pick: end=%s picker=%s" % [end.visible, picker.visible]); fails += 1
	# 6. restart from the end screen: everything of the last run is gone
	so._pin_me = true
	hud._banner.show_text("Test banner")
	end.primary_button.pressed.emit()
	await _frames(30)
	if end.visible or so._pin_me or hud._banner.is_showing() or picker.visible or chest.visible:
		print("FAIL restart left state behind: end=%s pin=%s banner=%s" % [end.visible, so._pin_me, hud._banner.is_showing()]); fails += 1
	if Sim.run_state != Sim.RunState.RUNNING or Sim.paused or Sim.paused_for_levelup:
		print("FAIL restarted run is not running"); fails += 1
	await _frames(100)
	await _drain_picks()   # the drop's kills can level the new run up at once
	fails += await _ticks_again("restart")
	# 7. a banner waits out a pick screen instead of expiring behind it
	hud._banner.clear()
	hud._banner.show_text("Waits", "", Color.WHITE, "", 1, 0.3)
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await _frames(8)
	await get_tree().create_timer(1.0).timeout
	if not hud._banner.is_showing():
		print("FAIL banner expired behind a pick screen"); fails += 1
	await _drain_picks()
	return fails

## The final boss falls: the win is banked and the Keep going / Finish run prompt opens (scenes/ui/victory_prompt.gd).
## `mode`: "keep_kbd" (D / A to move the highlight, Space to confirm), "finish_kbd" (D to FINISH RUN, Space), "keep_click" (the
## button's pressed signal: what a mouse click or a touch tap sends).
func _victory_prompt_flow(mode: String) -> int:
	var fails := 0
	var vp: VictoryPrompt = _find(get_tree().current_scene, "VictoryPrompt")
	if vp == null:
		print("FAIL no VictoryPrompt in the run scene"); return 1
	if Sim.endless_policy != "ask":
		print("FAIL a normal run should ask at the boss: ", Sim.endless_policy); fails += 1
	var kt := -1
	for k in Sim.enemies.defs.size():
		if Sim.enemies.defs[k].final_boss and Sim.enemies.defs[k].boss_kind == (1 if Sim.map_id == "graveyard" else 0):
			kt = k
	var pl: PlayerState = Sim.players[0]
	pl.invulnerable = true
	var ki := Sim.enemies.spawn(kt, pl.pos + Vector2(0, -10), 2, 1.0)
	Sim.enemies.boss_finish(ki)
	_kbd(KEY_D)                      # walking right when the boss falls: the held key must not answer the prompt
	for i in 240:
		await get_tree().physics_frame
		if vp.visible:
			break
	if not (vp.visible and Sim.victory_wait and Sim.boss_won):
		print("FAIL the prompt did not open after the boss fell (visible=%s wait=%s)" % [vp.visible, Sim.victory_wait]); _kbd(KEY_D, false); return fails + 1
	var t0: int = Sim.tick
	for i in 3:
		_kbd(KEY_D, true, true)      # OS auto-repeat of the held key
		await _frames(2)
	if Sim.tick != t0:
		print("FAIL the sim ran while the prompt was up"); fails += 1
	if _focus() != vp.keep_button:
		print("FAIL a held D moved the prompt focus: ", _focus()); fails += 1
	_kbd(KEY_D, false)
	await _frames(2)
	await _shot("victory_prompt", "flow_")
	await get_tree().create_timer(0.7).timeout   # past the prompt's own input grace
	match mode:
		"keep_kbd":
			await _tap(KEY_D)
			if _focus() != vp.finish_button:
				print("FAIL D did not move to FINISH RUN: ", _focus()); fails += 1
			await _tap(KEY_A)
			if _focus() != vp.keep_button:
				print("FAIL A did not move back to KEEP GOING: ", _focus()); fails += 1
			await _tap(KEY_SPACE)
		"finish_kbd":
			await _tap(KEY_D)
			if _focus() != vp.finish_button:
				print("FAIL D did not move to FINISH RUN: ", _focus()); fails += 1
			await _tap(KEY_SPACE)
		_:
			vp.keep_button.pressed.emit()
	await _frames(6)
	if vp.visible or Sim.victory_wait:
		print("FAIL the prompt stayed up after the answer"); fails += 1
	if mode == "finish_kbd":
		if Sim.run_state != Sim.RunState.VICTORY or Sim.endless:
			print("FAIL Finish run did not end the run as a win: ", Sim.run_state); fails += 1
	else:
		if not Sim.endless or Sim.run_state != Sim.RunState.RUNNING:
			print("FAIL Keep going did not continue the run: endless=%s state=%s" % [Sim.endless, Sim.run_state]); fails += 1
		var t1: int = Sim.tick
		await _frames(20)
		if Sim.tick <= t1:
			print("FAIL the clock did not run after Keep going"); fails += 1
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
	# Wardrobe: WASD + Space only (core/kbd_nav.gd): S steps to the owned Librarian skin, Space wears it, the locked Stargazer refuses.
	Meta.skins_owned.append("orbit_librarian")
	menu._open_wardrobe("")
	await _frames(5)
	var ward: WardrobePanel = menu._wardrobe
	if not ward.visible or _focus() == null:
		print("FAIL the Wardrobe did not open with a focused tile"); fails += 1
	else:
		var wz: String = GameSettings.wizard
		await _tap(KEY_S)
		await _tap(KEY_SPACE)
		var worn: String = Meta.skin_of(wz)
		print("wardrobe: wizard %s wears '%s' after S + Space" % [wz, worn])
		if wz == "orbit" and worn != "orbit_librarian":
			print("FAIL Space did not equip the focused owned skin"); fails += 1
		await _tap(KEY_S)
		await _tap(KEY_SPACE)
		if Meta.skin_of(wz) != worn:
			print("FAIL Space equipped a locked skin"); fails += 1
		await _tap(KEY_D)
		await _tap(KEY_A)
		_kbd(KEY_ESCAPE)
		_kbd(KEY_ESCAPE, false)
		await _frames(3)
		if ward.visible or not menu._ui_layer.visible:
			print("FAIL Esc did not close the Wardrobe"); fails += 1
	Meta.skin_equipped.clear()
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
	fails += await _lobby_keyboard(menu)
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
			fails += await _preview_flow()
			fails += await _ability_space_flow()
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
		fails += await _victory_prompt_flow(["keep_kbd", "finish_kbd", "keep_click"][round])
		if not await _defeat():
			print("FAIL no end screen"); fails += 1
			break
		var end: EndScreen = _find(get_tree().current_scene, "EndScreen")
		var endless_title: bool = end._title_label.text == "ENDLESS OVER"
		if endless_title != (round != 1):
			print("FAIL end screen title '%s' in round %d" % [end._title_label.text, round]); fails += 1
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
	fails += await _edge_cases()
	print("FLOWTEST ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(fails)
