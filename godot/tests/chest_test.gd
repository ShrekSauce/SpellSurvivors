extends Node
## godot --headless --path . res://tests/chest_test.tscn            the chest panel with the reels playing (headless normally skips them)
## With `-- --old` it loads tests/_old_chest_panel.gd if you put a copy of the pre-loot-pass panel there (used once to reproduce the Take All bug; not kept).
## Loot and blocking pass (2026-12-18). Take All must always take everything: pressed while the reels spin, during the reveal, mid reroll, after
## a click on one card, with a card highlighted by the mouse. Reroll / discard buttons work and keep the chest consistent.
## Prints CHESTTEST PASS / FAIL.

var fails := 0
var checks := 0
var panel: Node
var old_mode := false
var root: Node

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("FAIL ", what)
	elif "--verbose" in OS.get_cmdline_user_args():
		print("ok   ", what)

func _find(r: Node, cls: String) -> Node:
	for c in r.get_children():
		if c.get_class() == cls or (c.get_script() and c.get_script().get_global_name() == cls):
			return c
	return null

func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(2)

func _ready() -> void:
	get_tree().current_scene = null   # stay alive across change_scene_to_file
	old_mode = "--old" in OS.get_cmdline_user_args()
	ChestPanel.dev_reels = true
	Engine.set_meta("dev_reels", true)
	await _boot()
	if old_mode:
		await _scenarios_take_all()
	else:
		await _scenarios_take_all()
		await _scenarios_reroll_discard()
		await _scenarios_misc()
	print("CHESTTEST %s (%d checks, %d failed)%s" % ["PASS" if fails == 0 and checks > 0 else "FAIL", checks, fails, " [old panel]" if old_mode else ""])
	get_tree().quit(1 if fails > 0 or checks == 0 else 0)

func _boot() -> void:
	Sim.start_run(4242)
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _frames(10)
	root = get_tree().current_scene
	Sim.waves.enabled = false
	Sim.enemies.clear()
	var p: PlayerState = Sim.players[0]
	p.invulnerable = true
	await _frames(100)   # past the run-start drop
	panel = _find(root, "ChestPanel")
	if old_mode:
		panel.queue_free()
		panel = load("res://tests/_old_chest_panel.gd").new()
		root.add_child(panel)
	await _frames(2)

## A wizard with plenty to upgrade: three spells at level 2, four tomes at level 2.
func _build() -> PlayerState:
	var p: PlayerState = Sim.players[0]
	for id in ["area", "damage", "cooldown", "magnet", "armor", "crit", "duration", "regen", "xp", "max_hp"]:
		if p.stat_levels.get(id, 0) < 2:
			Sim.dev_give_tome(p, id, 2 - p.stat_levels.get(id, 0))
	p.rerolls_left = 5
	return p

func _drain() -> void:
	for i in 12:
		if Sim.head_for(0).is_empty():
			break
		Sim.auto_resolve(0)
		await _frames(3)
	await _wait(0.4)

## Opens a chest of `n` items, waits `act_at` seconds (or until `phase` plus that), runs `act`, then waits for the chest to close.
## Returns the seconds from the action to the close, or -1 when it never closed.
func _run(n: int, phase: int, delay: float, act: Callable) -> float:
	_build()
	Sim.open_chest(0, "elite", n)
	await _frames(4)
	if phase < 0:
		await _wait(delay)
	else:
		for i in 900:
			if int(panel._phase) == phase:
				break
			await _frames(1)
		await _wait(delay)
	var t0 := Time.get_ticks_msec()
	await act.call()
	for i in 1500:
		if Sim.current_chest(0).is_empty() and not panel.visible:
			return (Time.get_ticks_msec() - t0) / 1000.0
		await _frames(1)
	return -1.0

func _press_button() -> void:
	if panel._take.visible:
		panel._take.button.pressed.emit()
	else:
		await _key(KEY_ENTER)   # the button is not on screen during the reels: Enter is the same ask

func _scenarios_take_all() -> void:
	var P := {"REEL": 1, "LAND": 2, "RESULT": 3}
	# [name, items, phase to wait for (-1 = seconds after open), delay, action, bound (s, press -> closed)]
	var cases := [
		["TAKE ALL via Enter while the reels spin (0.4 s)", 3, -1, 0.4, func(): await _key(KEY_ENTER), 6.0],
		["TAKE ALL via Enter while the reels spin (1.5 s)", 5, -1, 1.5, func(): await _key(KEY_ENTER), 6.0],
		["TAKE ALL via Enter during the landing hold", 3, P["LAND"], 0.1, func(): await _key(KEY_ENTER), 5.0],
		["TAKE ALL button 0.1 s after the reveal (grace)", 3, P["RESULT"], 0.1, _press_button, 4.0],
		["TAKE ALL button 0.2 s after the reveal, 5 items", 5, P["RESULT"], 0.2, _press_button, 4.0],
		["TAKE ALL button 1 s after the reveal", 3, P["RESULT"], 1.0, _press_button, 4.0],
		["TAKE ALL via Enter 0.1 s after the reveal", 3, P["RESULT"], 0.1, func(): await _key(KEY_ENTER), 4.0],
		["Space with a card highlighted by the keyboard (takes one), then Space again", 3, P["RESULT"], 0.7,
			func():
				panel._set_hl(panel._entries[0])
				await _key(KEY_SPACE)
				await _wait(0.4)
				await _key(KEY_ENTER), 5.0],
		["one click on a card, then TAKE ALL right away", 3, P["RESULT"], 0.7,
			func():
				panel._collect_click(panel._entries[1])
				await _wait(0.05)
				await _press_button(), 5.0],
		["TAKE ALL pressed twice", 3, P["RESULT"], 0.7,
			func():
				await _press_button()
				await _wait(0.1)
				await _press_button(), 4.0],
		["TAKE ALL for a single item, pressed 0.1 s after the reveal", 1, P["RESULT"], 0.1, _press_button, 4.0],
		["Space with nothing highlighted takes everything", 4, P["RESULT"], 0.7, func(): await _key(KEY_SPACE), 4.0],
	]
	for c in cases:
		var took: float = await _run(c[1], c[2], c[3], c[4])
		var left: int = panel._entries.size()
		_check(took >= 0.0 and took <= c[5], "%s: closed %.1f s after the press (bound %.0f s)" % [c[0], took, c[5]])
		if not old_mode:
			_check(left == 0 and panel.collected_log.size() == c[1], "%s: every item collected (%d of %d)" % [c[0], panel.collected_log.size(), c[1]])
		await _drain()

func _scenarios_reroll_discard() -> void:
	var pl := _build()
	# --- reroll one item, then take all
	Sim.open_chest(0, "elite", 3)
	await _wait(0.3)
	panel._advance()
	for i in 600:
		if int(panel._phase) == 3:
			break
		await _frames(1)
	await _wait(0.7)
	var uids0: Array = Sim.current_chest(0)["items"].map(func(c): return c["uid"])
	var left0 := pl.rerolls_left
	var e0 = panel._entries[0]
	e0["btn_reroll"].pressed.emit()
	await _frames(3)
	var uids1: Array = Sim.current_chest(0)["items"].map(func(c): return c["uid"])
	_check(uids1[0] != uids0[0] and uids1[1] == uids0[1] and uids1[2] == uids0[2], "REROLL replaces only the first item (uids %s -> %s)" % [uids0, uids1])
	_check(pl.rerolls_left == left0 - 1 and Sim.chest_rerolls >= 1, "REROLL spends one reroll charge (%d -> %d)" % [left0, pl.rerolls_left])
	_check(panel._any_busy(), "the rerolled slot is busy while its reel runs")
	# TAKE ALL while the reroll reel is still spinning is remembered and runs when the card lands
	panel._take.button.pressed.emit()
	var t0 := Time.get_ticks_msec()
	for i in 600:
		if Sim.current_chest(0).is_empty() and not panel.visible:
			break
		await _frames(1)
	_check(Sim.current_chest(0).is_empty() and not panel.visible, "TAKE ALL pressed during a reroll still closes the chest (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	_check(panel.collected_log.size() == 3, "all 3 cards collected after reroll + TAKE ALL (%d)" % panel.collected_log.size())
	await _drain()

	# --- discard one: gold up, card gone, the rest taken
	pl = _build()
	Sim.open_chest(0, "elite", 3)
	await _wait(0.3)
	panel._advance()
	for i in 600:
		if int(panel._phase) == 3:
			break
		await _frames(1)
	await _wait(0.7)
	var gold0: int = Sim.gold
	var tier1: int = Sim.chest_item_tier(Sim.current_chest(0)["items"][1])
	panel._entries[1]["btn_discard"].pressed.emit()
	await _frames(3)
	_check(Sim.current_chest(0)["items"].size() == 2 and panel._entries.size() == 2, "DISCARD removes the card (%d items, %d cards)" % [Sim.current_chest(0)["items"].size(), panel._entries.size()])
	_check(Sim.gold == gold0 + Sim.PROGRESSION.chest_discard_gold[tier1], "DISCARD pays %d gold (%d -> %d)" % [Sim.PROGRESSION.chest_discard_gold[tier1], gold0, Sim.gold])
	await _wait(0.9)
	panel._take.button.pressed.emit()
	for i in 600:
		if Sim.current_chest(0).is_empty() and not panel.visible:
			break
		await _frames(1)
	_check(Sim.current_chest(0).is_empty() and not panel.visible and panel.collected_log.size() == 2, "the 2 cards left are taken and the chest closes (%d collected)" % panel.collected_log.size())
	await _drain()

	# --- discard every item one by one: the chest closes by itself
	pl = _build()
	Sim.open_chest(0, "elite", 2)
	await _wait(0.3)
	panel._advance()
	for i in 600:
		if int(panel._phase) == 3:
			break
		await _frames(1)
	await _wait(0.7)
	panel._entries[0]["btn_discard"].pressed.emit()
	await _wait(0.6)
	panel._entries[0]["btn_discard"].pressed.emit()
	for i in 600:
		if Sim.current_chest(0).is_empty() and not panel.visible:
			break
		await _frames(1)
	_check(Sim.current_chest(0).is_empty() and not panel.visible, "discarding every item closes the chest")
	await _drain()

	# --- keyboard: R rerolls the highlighted card, X discards it
	pl = _build()
	Sim.open_chest(0, "elite", 3)
	await _wait(0.3)
	panel._advance()
	for i in 600:
		if int(panel._phase) == 3:
			break
		await _frames(1)
	await _wait(0.7)
	var rc0 := Sim.chest_rerolls
	await _key(KEY_R)   # nothing highlighted yet: only highlights the first card
	_check(Sim.chest_rerolls == rc0 and panel._hl != null, "R with no highlight only highlights the first card")
	await _key(KEY_R)
	_check(Sim.chest_rerolls == rc0 + 1, "R rerolls the highlighted card")
	await _wait(1.6)
	var dc0 := Sim.chest_discards
	await _key(KEY_X)
	_check(Sim.chest_discards == dc0 + 1 and Sim.current_chest(0)["items"].size() == 2, "X discards the highlighted card")
	await _wait(0.6)
	await _key(KEY_ENTER)
	for i in 600:
		if Sim.current_chest(0).is_empty() and not panel.visible:
			break
		await _frames(1)
	_check(Sim.current_chest(0).is_empty() and not panel.visible, "Enter takes the rest")
	await _drain()

	# --- no charges, no gold: the reroll button is off; with gold it buys
	pl = _build()
	pl.rerolls_left = 0
	Sim.gold = 0
	Sim.open_chest(0, "elite", 2)
	await _wait(0.3)
	panel._advance()
	for i in 600:
		if int(panel._phase) == 3:
			break
		await _frames(1)
	await _wait(0.7)
	_check(panel._entries[0]["btn_reroll"].disabled, "REROLL is greyed with no charge and no gold")
	Sim.gold = 500
	await _wait(0.4)
	_check(not panel._entries[0]["btn_reroll"].disabled, "REROLL is on again once the team can pay (%s)" % panel._entries[0]["btn_reroll"].text.replace("\n", " "))
	var price: int = Sim.reroll_price(pl)
	panel._entries[0]["btn_reroll"].pressed.emit()
	await _frames(3)
	_check(Sim.gold == 500 - price and pl.rerolls_bought == 1, "a bought reroll costs %d gold from the team pile (%d left)" % [price, Sim.gold])
	await _wait(1.6)
	await _drain()

func _scenarios_misc() -> void:
	# a closed-from-outside chest (the co-op pick timer) still shows what was granted, quickly, and leaves nothing behind
	var pl := _build()
	Sim.open_chest(0, "elite", 3)
	await _wait(0.5)   # reels are spinning
	Sim.auto_resolve(0)
	var t0 := Time.get_ticks_msec()
	for i in 600:
		if not panel.visible:
			break
		await _frames(1)
	_check(not panel.visible and panel.collected_log.size() == 3, "a chest closed from outside during the reels still collects its 3 cards (%d, %.1f s)" % [panel.collected_log.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	await _drain()
	# two chests in a row: the stale cascade of the first must not touch the second
	pl = _build()
	Sim.open_chest(0, "elite", 3)
	Sim.open_chest(0, "elite", 3)
	await _wait(0.3)
	panel._advance()
	for i in 600:
		if int(panel._phase) == 3:
			break
		await _frames(1)
	await _wait(0.7)
	panel._take.button.pressed.emit()
	for i in 600:
		if panel.collected_log.size() >= 3 and Sim.current_chest(0).get("sid", 0) != 0 and int(panel._phase) != 3:
			break
		await _frames(1)
	await _wait(0.3)
	var second: Dictionary = Sim.current_chest(0)
	_check(not second.is_empty() and panel.visible, "the second chest opens after the first")
	await _wait(2.5)   # past the first chest's watchdog
	_check(not Sim.current_chest(0).is_empty() and panel.collected_log.size() == 0, "the first chest's watchdog did not take the second chest's cards (%d taken)" % panel.collected_log.size())
	await _drain()
