extends Node
## Rendered dev tool (not exported), 2026-12-18 progression pass:
##   godot --path . --position -10000,-10000 --audio-driver Dummy --resolution 1280x720 res://tests/pacing_shots_test.tscn -- --no-drop --map=park --out=shots/pacing/
## Saves the level-up screen in the states the pass added: a hand of basic boosts, the "+N MORE" counter, the buy-reroll / buy-banish buttons
## (affordable and not), a hand with fusion extras and the 8-card two-row layout. Never touches the real save or meta profile.

var out := "shots/pacing/"

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(name: String) -> void:
	await _wait(1.3)   # cards pop in (0.1 + 0.09 per card + 0.35 s)
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s%s.png" % [out, name])
	print("SHOT ", name)

## Closes every pause with the first option.
func _clear() -> void:
	var guard := 0
	while Sim.paused_for_levelup and guard < 60:
		guard += 1
		var ch := Sim.current_chest()
		if not ch.is_empty():
			Sim.close_chest(ch["player_id"])
			continue
		var pk := Sim.current_pick()
		if not pk.is_empty():
			Sim.pick_card(pk["player_id"], 0)
			continue
		var lu := Sim.current_levelup()
		if lu.is_empty():
			break
		Sim.apply_card(lu["player_id"], 0)
	await _wait(0.6)

func _levels(n: int) -> void:
	var need := 0.0
	var lv := Sim.progress.level
	need += Sim.progress.xp_to_next - Sim.progress.xp
	for k in range(1, n):
		need += Sim.PROGRESSION.xp_to_next(lv + k)
	Sim.grant_xp(need + 0.5)

func _loadout(pl: PlayerState, ids: Array, level_to_max := true) -> void:
	pl.spells.clear()
	for id in ids:
		var si := SpellInstance.new(Sim.spell_def(id))
		if level_to_max:
			si.level = si.def.max_level
		pl.spells.append(si)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	Meta.use_test_profile("user://meta_shots_test.json")
	var main_node: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	await _frames(30)
	var pl: PlayerState = Sim.players[0]
	pl.drop_left = 0.0
	pl.invulnerable = true
	Sim.waves.enabled = false
	Sim.enemies.clear()

	# 1. a maxed wizard: three basic boosts (+ 3 more queued: the counter)
	_loadout(pl, ["cataclysm", "grand_orrery", "permafrost", "radiant_lance"])
	for id in ["damage", "area", "cooldown", "armor"]:
		pl.stat_levels[id] = Sim.stat_def(id).max_level
	Sim.gold = 0
	_levels(3)
	await _shot("boosts_more")
	await _clear()

	# 2. the same wizard, one level at a time, with gold: reroll and banish are bought
	pl.rerolls_left = 0
	pl.banishes_left = 0
	Sim.gold = 340
	_levels(1)
	await _shot("boosts_buy")
	await _clear()

	# 3. a normal hand out of free rerolls, affordable
	_loadout(pl, ["bolt", "orbit"], false)
	pl.stat_levels.clear()
	pl.rerolls_left = 0
	pl.banishes_left = 0
	pl.rerolls_bought = 3
	pl.banishes_bought = 1
	Sim.gold = 1250
	_levels(1)
	await _shot("buy_reroll")
	await _clear()

	# 4. ... and too poor (the buttons grey out, the price stays visible)
	Sim.gold = 12
	_levels(1)
	await _shot("buy_poor")
	await _clear()

	# 5. free charges left: the normal x2 / x1 badges next to a "+N MORE" counter
	pl.rerolls_left = 2
	pl.banishes_left = 1
	pl.skips_left = 1
	Sim.gold = 200
	_levels(5)
	await _shot("more_counter")
	await _clear()

	# 6. fusion extras: 1, 3 and 8 cards (two rows)
	_loadout(pl, ["bolt", "orbit"])
	_levels(1)
	await _shot("fusion_extras_1")
	await _clear()
	_loadout(pl, ["bolt", "orbit", "nova", "fireball"])
	_levels(1)
	await _shot("fusion_extras_6")
	await _clear()
	get_tree().quit()
