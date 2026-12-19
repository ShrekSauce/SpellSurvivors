extends Node
## Rendered dev tool (not exported), loot pass 2026-12-18:
##   godot --path . --position -10000,-10000 --audio-driver Dummy --resolution 1280x720 res://tests/loot_shots_test.tscn -- --no-drop --out=shots/loot_block/ [--legacy]
## Saves a 7-card level-up hand that holds every tier (`hand_*.png`, 4-card too), a shrine pick, and a multi-item chest at every stage
## (`chest_*.png`). `--legacy` draws the cards the way they looked before the pass, for the before / after pair. Never touches the real save.

var out := "shots/loot_block/"
var legacy := false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(name: String, wait := 1.3) -> void:
	await _wait(wait)
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s%s.png" % [out, name])
	print("SHOT ", name)

func _find(r: Node, cls: String) -> Node:
	for c in r.get_children():
		if c.get_class() == cls or (c.get_script() and c.get_script().get_global_name() == cls):
			return c
	return null

func _card(pl: PlayerState, type: String, id: String, rarity: String) -> Dictionary:
	for c in Sim.card_pool(pl):
		if c["type"] == type and c["id"] == id:
			var d: Dictionary = c.duplicate(true)
			d["rarity"] = rarity
			if type == "stat":
				var k := ["common", "rare", "epic", "legendary"].find(rarity)
				d["mult"] = Sim.PROGRESSION.rarity_stat_mult[k]
				d["desc"] = Sim.stat_def(id).describe(d["mult"], d["level"])
			return d
	push_error("no card %s %s" % [type, id])
	return {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--legacy":
			legacy = true
	RarityDeco.legacy = legacy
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
	var sfx := "_legacy" if legacy else ""
	pl.spells.clear()
	for id in ["bolt", "orbit", "nova", "fireball"]:
		var si := SpellInstance.new(Sim.spell_def(id))
		si.level = 3
		pl.spells.append(si)
	for id in ["area", "damage", "cooldown", "magnet"]:
		Sim.dev_give_tome(pl, id, 2)
	var fus: SpellDef = Sim.PROGRESSION.fusion_pool[0]
	var evo: SpellDef = Sim.PROGRESSION.evolution_pool[0]
	var hand7 := [_card(pl, "stat", "area", "common"), _card(pl, "spell_level", "bolt", "rare"), _card(pl, "spell_level", "orbit", "epic"),
		_card(pl, "stat", "damage", "legendary"), _card(pl, "spell_level", "nova", "legendary"), Sim._fusion_card(fus), Sim._evolution_card(evo)]
	var hand4 := [_card(pl, "spell_level", "bolt", "common"), _card(pl, "stat", "area", "rare"), _card(pl, "spell_level", "orbit", "epic"),
		_card(pl, "stat", "damage", "legendary")]
	var picker: LevelUpPicker = _find(main_node, "LevelUpPicker")
	Sim.level_up.emit(0, 12, hand4)
	await _shot("hand4" + sfx)
	picker.call("_hide")
	Sim.level_up.emit(0, 13, hand7)
	await _shot("hand7" + sfx, 1.8)
	picker.call("_hide")
	# the shrine pick: three blessings of different tiers
	var pick: PickPanel = _find(main_node, "PickPanel")
	var shr: Array = []
	for i in 3:
		var sc := _card(pl, "stat", ["area", "damage", "cooldown"][i], ["rare", "epic", "legendary"][i])
		sc["shrine"] = true
		sc["level"] = 1
		sc["max_level"] = 1
		shr.append(sc)
	Sim.pick_offered.emit(0, "shrine", shr)
	await _shot("shrine" + sfx, 1.6)
	(pick as Node).call("_hide")
	if not legacy:
		await _chest_shots(main_node, pl)
	get_tree().quit()

## A 4-item chest at every stage: the reels spinning, the landing (the multi-item event), the result with REROLL / DISCARD, a reroll playing, a discard flying.
func _chest_shots(main_node: Node, pl: PlayerState) -> void:
	pl.rerolls_left = 3
	var panel: Node = _find(main_node, "ChestPanel")
	Sim.open_chest(0, "elite", 4)
	await _shot("chest_spin", 0.9)
	for i in 900:
		if int(panel._phase) == 2:
			break
		await get_tree().process_frame
	await _shot("chest_land", 0.45)
	for i in 900:
		if int(panel._phase) == 3:
			break
		await get_tree().process_frame
	await _shot("chest_result", 1.3)
	panel._entries[1]["btn_reroll"].pressed.emit()
	await _shot("chest_reroll", 0.55)
	await _wait(1.5)
	panel._entries[2]["btn_discard"].pressed.emit()
	await _shot("chest_discard", 0.3)
	await _wait(1.0)
	Sim.auto_resolve(0)
	await _wait(0.5)
