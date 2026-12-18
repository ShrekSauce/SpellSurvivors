extends Node
## Rendered dev tool (not exported): godot --path . --position -10000,-10000 --audio-driver Dummy res://tests/endless_shots_test.tscn -- --no-drop --map=park --out=shots/endless/
## The final boss falls -> the Keep going / Finish prompt -> Keep going -> endless at +0, +5 and +10 minutes (the crowd and a returning
## boss each time) -> death -> the end screen. Saves a screenshot of each moment.

var out := "shots/endless/"

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s%s.png" % [out, name])
	print("SHOT ", name)

func _boss_up() -> bool:
	for i in Sim.enemies.count:
		if Sim.enemies.elite[i] == 2 and Sim.enemies.hp[i] > 0.0:
			return true
	return false

func _until(cond: Callable, secs: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()

## Answers whatever the sim waits on (level-up, chest, pick) so the shots never show a card screen.
func _process(_delta: float) -> void:
	var guard := 0
	while Sim.paused_for_levelup and guard < 40:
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

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	Meta.use_test_profile("user://meta_shots_test.json")   # the run ends in this tool: never bank it in the real profile
	var main_node: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	await _frames(30)
	var pl: PlayerState = Sim.players[0]
	pl.drop_left = 0.0
	pl.invulnerable = true
	for sid in ["orbit", "nova", "fireball", "chain_spark"]:
		if pl.find_spell(sid) == null and Sim.spell_def(sid):
			pl.spells.append(SpellInstance.new(Sim.spell_def(sid)))
		if pl.find_spell(sid):
			pl.find_spell(sid).level = 5
	Sim.skip_to(600.0)
	await _frames(60)
	Sim.waves.enabled = true
	# the boss falls
	var kt := -1
	for k in Sim.enemies.defs.size():
		if Sim.enemies.defs[k].final_boss and Sim.enemies.defs[k].boss_kind == (1 if Sim.map_id == "graveyard" else 0):
			kt = k
	var ki := Sim.enemies.spawn(kt, pl.pos + Vector2(0, -9), 2, 1.0)
	Sim.enemies.hp[ki] = 0.0
	await _until(func(): return Sim.victory_wait, 6.0)
	await _wait(0.8)
	await _shot("victory_prompt")
	var vp: VictoryPrompt = null
	for c in main_node.get_children():
		if c is VictoryPrompt:
			vp = c
	vp.keep_button.pressed.emit()
	await _wait(2.5)
	await _shot("endless_plus0")
	for m in [5, 5]:
		Sim.dev_endless_jump(m)
		await _wait(4.0)
		await _shot("endless_plus%d_crowd" % int(Sim.endless_minutes()))
		await _until(func(): return _boss_up(), 30.0)
		await _wait(2.0)
		await _shot("endless_plus%d_boss" % int(Sim.endless_minutes()))
		for i in Sim.enemies.count:   # clear the boss so the next jump starts clean
			if Sim.enemies.elite[i] == 2:
				Sim.enemies.hp[i] = 0.0
		await _wait(1.0)
	pl.invulnerable = false
	pl.second_wind_left = 0
	Sim.enemies.hurt_player(pl, 99999.0, 0)
	await _until(func(): return Sim.run_state != Sim.RunState.RUNNING, 6.0)
	print("RUN STATE ", Sim.run_state, " alive=", pl.alive, " hp=", pl.hp)
	await _wait(3.0)
	await _shot("endless_endscreen")
	print("ENDLESS SHOTS done")
	get_tree().quit()
