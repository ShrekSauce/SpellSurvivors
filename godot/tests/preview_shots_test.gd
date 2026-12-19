extends Node
## Rendered dev tool (not exported), 2026-12-18 spell previews: the level-up screen with the preview stage in the states of the mockups
## (art/ui_mockups/pv_B*.png) and the Grimoire. Never touches the real save or meta profile.
##   godot --path . --position -10000,-10000 --audio-driver Dummy --resolution 1280x720 res://tests/preview_shots_test.tscn -- --win=1280x720 --no-drop --map=park --out=shots/previews/ [--tag=720]

var out := "shots/previews/"
var tag := "720"
var main_node: Node
var picker: LevelUpPicker

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(name: String) -> void:
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s%s_%s.png" % [out, name, tag])
	print("SHOT ", name, " ", get_viewport().get_visible_rect().size, " ", picker.preview_info() if picker else "")

func _clear() -> void:
	var guard := 0
	while Sim.paused_for_levelup and guard < 60:
		guard += 1
		var lu := Sim.current_levelup()
		if lu.is_empty():
			break
		Sim.apply_card(lu["player_id"], 0)
	await _wait(0.5)

func _levels(n: int) -> void:
	var need := Sim.progress.xp_to_next - Sim.progress.xp
	var lv := Sim.progress.level
	for k in range(1, n):
		need += Sim.PROGRESSION.xp_to_next(lv + k)
	Sim.grant_xp(need + 0.5)

func _loadout(pl: PlayerState, spec: Dictionary) -> void:
	pl.spells.clear()
	for id in spec:
		var si := SpellInstance.new(Sim.spell_def(id))
		si.level = int(spec[id])
		pl.spells.append(si)

func _wait_playing(limit := 6.0) -> void:
	var t := 0.0
	while t < limit and not picker.preview_info()["playing"]:
		await get_tree().process_frame
		t += get_process_delta_time()

func _find_card(spell_id: String) -> int:
	var lu := Sim.current_levelup()
	for i in lu["cards"].size():
		if lu["cards"][i]["id"] == spell_id:
			return i
	return 0

func _focus(i: int) -> void:
	picker._cards[i].grab_focus()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--tag="):
			tag = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	Meta.use_test_profile("user://meta_previews_shots_test.json")
	main_node = load("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	await _frames(30)
	for c in main_node.get_children():
		if c is LevelUpPicker:
			picker = c
	var pl: PlayerState = Sim.players[0]
	pl.drop_left = 0.0
	pl.invulnerable = true
	Sim.waves.enabled = false
	Sim.enemies.clear()
	Sim.gold = 0
	GameSettings.spell_previews = true

	# 1. the default three-card hand: Garlic (new), a tome, Ricochet (new). Focus on Garlic, then on the tome.
	_loadout(pl, {"bolt": 1})
	Sim.force_cards = PackedStringArray(["garlic", "damage", "ricochet"])
	_levels(1)
	await _wait(1.0)
	_focus(_find_card("damage"))
	await _wait(0.5)
	await _shot("lu3_tome")
	_focus(_find_card("garlic"))
	await _wait(0.4)
	await _wait_playing()
	await _wait(0.5)
	await _shot("lu3_spell")
	await _clear()

	# 2. a crowded hand: three base cards + fusion extras (three maxed spells -> 3 fusions)
	Sim.force_cards = PackedStringArray(["garlic", "ricochet", "damage"])
	_loadout(pl, {"bolt": 8, "orbit": 8, "nova": 8})
	_levels(1)
	await _wait(1.4)
	print("HAND ", picker._cards.size())
	var gi := _find_card("garlic")
	_focus(gi)
	await _wait(0.4)
	await _wait_playing()
	await _wait(0.5)
	await _shot("lu6_spell")
	_focus(picker._cards.size() - 1)
	await _wait(0.5)
	await _shot("lu6_fusion")
	await _clear()

	# 3. nine cards (four maxed spells -> 6 fusions, one slot more so a new spell can still be offered)
	Sim.PROGRESSION.spell_slots = 5
	Sim.force_cards = PackedStringArray(["garlic", "ricochet", "damage"])
	_loadout(pl, {"bolt": 8, "orbit": 8, "nova": 8, "fireball": 8})
	_levels(1)
	await _wait(1.6)
	print("HAND ", picker._cards.size())
	_focus(_find_card("garlic"))
	await _wait(0.4)
	await _wait_playing()
	await _wait(0.5)
	await _shot("lu9_spell")
	await _clear()
	Sim.PROGRESSION.spell_slots = 4

	# 4. previews off: the screen as before
	GameSettings.spell_previews = false
	_loadout(pl, {"bolt": 1})
	Sim.force_cards = PackedStringArray(["garlic", "damage", "ricochet"])
	_levels(1)
	await _wait(1.2)
	await _shot("lu3_off")
	await _clear()
	GameSettings.spell_previews = true

	# 5. Grimoire
	Grimoire.path = "user://grimoire_previews_shot.json"
	Grimoire.clear(true)
	for id in ["blizzard_halo", "satellite_battery", "shatter_shot", "steam_burst"]:
		Grimoire.discover(id)
	var pm: PauseMenu
	for c in main_node.get_children():
		if c is PauseMenu:
			pm = c
	pm.open()
	pm._open_grimoire()
	await _wait(0.6)
	await _shot("grimoire_first")
	var gr: GrimoirePanel = pm._grimoire
	var tiles := gr._body.find_children("*", "Button", true, false)
	print("TILES ", tiles.size())
	if tiles.size() > 3:
		tiles[2].grab_focus()   # a base spell in the middle
		await _wait(0.6)
		await _wait_stage(gr)
		await _shot("grimoire_spell")
		tiles[tiles.size() - 20].grab_focus()
		await _wait(0.5)
		await _shot("grimoire_fusion")
	pm._grimoire.close()
	await _wait(0.3)
	pm._open_settings()
	await _wait(0.6)
	await _shot("settings")
	Grimoire.clear(true)
	get_tree().quit()

func _wait_stage(gr: GrimoirePanel) -> void:
	var t := 0.0
	while t < 6.0 and not gr._stage.is_playing():
		await get_tree().process_frame
		t += get_process_delta_time()
