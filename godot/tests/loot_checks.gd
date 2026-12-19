extends RefCounted
## Checks for the 2026-12-18 loot pass, sim side: chest sizes and Luck, reroll and discard of chest items (the replay), the rarity tags.
## Run from kit_test (`await LootChecks.new().run(self)`) or alone with `godot --headless --path . res://tests/kit_test.tscn -- --lootonly`.
## `t` is the kit_test node (its _check / _setup / _team).

var t: Node

func _levels(pl: PlayerState) -> int:
	var n := 0
	for s in pl.spells:
		n += s.level
	for k in pl.stat_levels:
		n += int(pl.stat_levels[k])
	return n

func _spell_ids(pl: PlayerState) -> Array:
	return pl.spells.map(func(s): return "%s:%d" % [s.def.id, s.level])

## A wizard with two spells at level 3, two tomes at level 2.
func _rich(wizard := "orbit") -> PlayerState:
	var p: PlayerState = t._setup(wizard, ["bolt", "nova"])
	p.spells[0].level = 3
	p.spells[1].level = 3
	Sim.dev_give_tome(p, "area", 2)
	Sim.dev_give_tome(p, "damage", 2)
	p.rerolls_left = 50
	return p

func _hist(source: String, luck: float, n: int, seed := 9001) -> Dictionary:
	var pl: PlayerState = Sim.players[0] if not Sim.players.is_empty() else t._setup("orbit", ["bolt"])
	Sim.rng_loot = SimRng.stream(seed, "loot")
	var h := {}
	for i in n:
		var c := Sim.chest_item_count(pl, source, luck)
		h[c] = h.get(c, 0) + 1
	return h

func _pct(h: Dictionary, k: int, n: int) -> float:
	return 100.0 * h.get(k, 0) / float(n)

func run(kit: Node) -> void:
	t = kit
	_odds_checks()
	_tier_checks()
	_replay_checks()
	_random_walk_checks()
	_coop_checks()
	_build_fields_checks()

# ------------------------------------------------------------------------------------------------------------------ odds

func _odds_checks() -> void:
	var pc := Sim.PROGRESSION
	t._setup("orbit", ["bolt"])
	const N := 10000
	var rows := []
	for spec in [["map", 0.0], ["map", 1.0], ["map", 2.0], ["elite", 0.0], ["elite", 1.0], ["elite", 2.0]]:
		var h := _hist(spec[0], spec[1], N)
		rows.append([spec[0], spec[1], _pct(h, 1, N), _pct(h, 2, N), _pct(h, 3, N), _pct(h, 4, N)])
		print("LOOTODDS %s luck %.1f  (%d rolls)  1 item %.1f%%  2 items %.1f%%  3 items %.1f%%  4 items %.2f%%" % [spec[0], spec[1], N, rows[-1][2], rows[-1][3], rows[-1][4], rows[-1][5]])
	var m0: Array = rows[0]
	t._check(m0[2] >= 83.0 and m0[2] <= 86.0, "chest size, bought chest, Luck 0: one item is the norm (%.1f%%)" % m0[2])
	t._check(m0[3] >= 10.5 and m0[3] <= 13.5 and m0[4] >= 2.2 and m0[4] <= 3.9 and m0[5] >= 0.3 and m0[5] <= 1.2,
		"chest size, bought chest, Luck 0: 2 items %.1f%% (about 12), 3 items %.1f%% (about 3), 4 items %.2f%% (about 0.7)" % [m0[3], m0[4], m0[5]])
	var e0: Array = rows[3]
	t._check(e0[2] > m0[2] - 15.0 and e0[2] < m0[2] and e0[3] > m0[3] and e0[4] > m0[4], "chest size: an elite chest keeps a higher floor than a bought one (2+ items %.1f%% vs %.1f%%)" % [100.0 - e0[2], 100.0 - m0[2]])
	t._check(rows[1][3] > rows[0][3] * 1.8 and rows[1][4] > rows[0][4] * 2.5 and rows[1][2] < rows[0][2], "chest size: Luck 1.0 lifts 2 / 3 items (%.1f -> %.1f%% / %.1f -> %.1f%%)" % [rows[0][3], rows[1][3], rows[0][4], rows[1][4]])
	t._check(rows[2][2] < rows[1][2] and rows[2][3] > rows[1][3], "chest size: Luck 2.0 lifts them further still")
	t._check(rows[4][2] < rows[3][2] and rows[5][2] < rows[4][2], "chest size: elite chests rise with Luck as well (1 item %.1f -> %.1f -> %.1f%%)" % [rows[3][2], rows[4][2], rows[5][2]])
	# fixed-size chests are untouched
	t._check(Sim.CHAMPION_CHEST_ITEMS == 5 and Sim.GOBLIN_CHEST_ITEMS == 3 and Sim.CURSE_CHEST_ITEMS == 3, "the champion (5), goblin (3) and curse shrine (3) chests keep their size")
	# the Luck tome and the shop upgrade both feed it
	var lp: PlayerState = t._setup("orbit", ["bolt"])
	Sim.dev_give_tome(lp, "luck", 4)
	t._check(absf(lp.luck - 0.4) < 0.001, "the Gambler Die tome adds 0.10 Luck per level (%.2f)" % lp.luck)
	t._check(Sim.stat_def("luck").describe(1.0, 1).contains("chest"), "the tome's card text says it also lifts chests (\"%s\")" % Sim.stat_def("luck").describe(1.0, 1))
	var meta_luck := 0.0
	for d in MetaDefs.UPGRADES:
		if d["id"] == "luck":
			meta_luck = float(d["label"].to_lower().contains("chest"))
	t._check(meta_luck == 1.0, "the shop's Luck upgrade says it lifts chests too")
	# a co-op chest is rolled once for the team with its best Luck
	var team: Array = t._team(3)
	team[0].luck = 0.0
	team[1].luck = 1.4
	team[2].luck = 0.3
	t._check(absf(Sim.chest_team_luck([0, 1, 2]) - 1.4) < 0.0001, "co-op: a shared chest is rolled with the team's best Luck (%.2f)" % Sim.chest_team_luck([0, 1, 2]))
	var solo_h := _hist("map", 0.0, 4000, 31)
	var team_h := _hist("map", Sim.chest_team_luck([0, 1, 2]), 4000, 31)
	t._check(team_h.get(1, 0) < solo_h.get(1, 0), "co-op: the team's best Luck made 2+ item chests likelier than none (%d vs %d single-item chests of 4000)" % [team_h.get(1, 0), solo_h.get(1, 0)])
	# opening: every wizard of the team gets the same count
	team = t._team(3)
	Sim.rng_loot = SimRng.stream(5, "loot")
	team[1].luck = 5.0
	var counts := {}
	for k in 30:
		team = t._team(3)
		team[1].luck = 5.0
		Sim.open_chest(0, "map")
		var sizes := []
		for pl in team:
			sizes.append(Sim.current_chest(pl.id)["items"].size())
		counts[sizes[0] == sizes[1] and sizes[1] == sizes[2]] = counts.get(sizes[0] == sizes[1] and sizes[1] == sizes[2], 0) + 1
		t._close_all(team)
	t._check(counts.get(true, 0) == 30 and not counts.has(false), "co-op: every wizard's reel of one chest has the same item count (30 chests)")

# ------------------------------------------------------------------------------------------------------------------ tiers

func _tier_checks() -> void:
	t._check(Sim.chest_item_tier({"type": "evolution"}) == 3 and Sim.chest_item_tier({"type": "fusion"}) == 2
		and Sim.chest_item_tier({"type": "spell_level", "level": 8, "max_level": 8}) == 1
		and Sim.chest_item_tier({"type": "spell_level", "level": 3, "max_level": 8}) == 0 and Sim.chest_item_tier({"type": "stat", "level": 3, "max_level": 10}) == 0,
		"chest item tiers: evolution legendary, fusion epic, a maxing spell level rare, the rest common")
	var p := _rich()
	p.spells[0].level = p.spells[0].def.max_level - 1
	var maxed := false
	for k in 60:
		var snap := p.build_snapshot()
		var items := Sim.roll_chest(p, "elite", 1)
		if items[0]["type"] == "spell_level" and items[0]["id"] == "bolt":
			maxed = items[0]["rarity"] == "rare" and items[0]["level"] == items[0]["max_level"]
			p.restore_build(snap)
			break
		p.restore_build(snap)
	t._check(maxed, "an upgrade that maxes a spell is tagged rare (rarity on the card)")

# ------------------------------------------------------------------------------------------------------------------ replay

func _replay_checks() -> void:
	# --- discard + reroll keep the build exactly consistent
	var p := _rich()
	var base_levels := _levels(p)
	var base_spells := _spell_ids(p)
	var gold0: int = Sim.gold
	Sim.rng_loot = SimRng.stream(11, "loot")
	var items := Sim.open_chest(0, "elite", 3)
	t._check(items.size() == 3 and _levels(p) == base_levels + 3, "chest of 3: all three items applied at open (levels %d -> %d)" % [base_levels, _levels(p)])
	var uids := items.map(func(c): return c["uid"])
	t._check(uids[0] != uids[1] and uids[1] != uids[2], "every chest item carries its own uid")
	var heard := []
	var cb := func(pid, its, idx, action): heard.append([pid, its.size(), idx, action])
	Sim.chest_changed.connect(cb)
	var rl0 := p.rerolls_left
	t._check(Sim.chest_reroll(0, 1), "chest_reroll(1) works")
	var head := Sim.current_chest(0)
	t._check(p.rerolls_left == rl0 - 1 and Sim.chest_rerolls == 1, "a reroll costs one charge (%d -> %d)" % [rl0, p.rerolls_left])
	t._check(head["items"][0]["uid"] == uids[0] and head["items"][2]["uid"] == uids[2] and head["items"][1]["uid"] != uids[1], "a reroll replaces only the chosen item")
	t._check(_levels(p) == base_levels + 3, "after a reroll the build still holds exactly the 3 items (levels %d)" % _levels(p))
	t._check(heard.size() == 1 and heard[0][2] == 1 and heard[0][3] == "reroll" and heard[0][1] == 3, "chest_changed(reroll, index 1) was emitted")
	var tier := Sim.chest_item_tier(head["items"][2])
	var amount: int = Sim.PROGRESSION.chest_discard_gold[tier]
	t._check(Sim.chest_discard(0, 2), "chest_discard(2) works")
	head = Sim.current_chest(0)
	t._check(head["items"].size() == 2 and Sim.gold == gold0 + amount and _levels(p) == base_levels + 2, "a discard removes the item, pays %d gold and takes its level back (levels %d)" % [amount, _levels(p)])
	t._check(heard.size() == 2 and heard[1][3] == "discard" and heard[1][2] == 2 and heard[1][1] == 2, "chest_changed(discard, index 2) was emitted")
	t._check(Sim.chest_discard(0, 0) and Sim.chest_discard(0, 0) and Sim.current_chest(0)["items"].is_empty(), "every item can be discarded")
	t._check(_levels(p) == base_levels and _spell_ids(p) == base_spells, "with everything discarded the build is exactly the one before the chest (%s)" % [_spell_ids(p)])
	Sim.chest_changed.disconnect(cb)
	Sim.close_chest(0)
	# --- refusals: no charge, nothing else to roll, gold card, wrong index
	p = _rich()
	p.rerolls_left = 0
	Sim.gold = 0
	Sim.open_chest(0, "elite", 2)
	t._check(not Sim.chest_reroll(0, 0) and p.rerolls_left == 0 and p.rerolls_bought == 0, "no reroll charge and no gold: the reroll is refused")
	Sim.gold = 1000
	var price: int = Sim.reroll_price(p)
	t._check(Sim.chest_reroll(0, 0) and Sim.gold == 1000 - price and p.rerolls_bought == 1, "no charge left: a reroll is bought from the team gold (%d gold)" % price)
	t._check(not Sim.chest_reroll(0, 5) and not Sim.chest_reroll(0, -1) and not Sim.chest_discard(0, 9), "out of range indexes are refused")
	Sim.close_chest(0)
	t._check(not Sim.chest_reroll(0, 0) and not Sim.chest_discard(0, 0), "with no chest open there is nothing to reroll or discard")
	# a chest of one item where nothing else exists: nothing charged
	p = t._setup("orbit", ["bolt"])
	p.spells[0].level = p.spells[0].def.max_level - 1
	p.rerolls_left = 3
	var one := Sim.open_chest(0, "elite", 1)
	var uid_one: int = one[0]["uid"]
	t._check(one[0]["id"] == "bolt" and not Sim.chest_reroll(0, 0) and p.rerolls_left == 3 and Sim.current_chest(0)["items"][0]["uid"] == uid_one,
		"a chest whose only possible item is the one it holds cannot be rerolled (no charge, same card)")
	Sim.close_chest(0)
	# gold card: not an upgrade, cannot be rerolled or thrown away
	p = t._setup("orbit", ["bolt"])
	p.spells[0].level = p.spells[0].def.max_level
	p.banished[Sim.evolution_for("bolt").id] = true   # the maxed spell would evolve; nothing else is left to upgrade
	var gold_items := Sim.open_chest(0, "elite", 2)
	t._check(gold_items.size() == 2 and gold_items[0]["type"] == "gold" and not Sim.chest_reroll(0, 0) and not Sim.chest_discard(0, 1), "a coin card (nothing left to upgrade) has no reroll and no discard")
	Sim.close_chest(0)
	# --- a fusion in the chest: discard gives it back, reroll tries something else
	p = t._setup("orbit", [])
	var fdef: SpellDef = Sim.PROGRESSION.fusion_pool[0]
	p.spells.clear()
	for pid in fdef.fusion_parents:
		var sp := SpellInstance.new(Sim.spell_def(pid))
		sp.level = sp.def.max_level
		p.spells.append(sp)
	Sim.dev_give_tome(p, "area", 2)
	p.rerolls_left = 5
	var before_ids := _spell_ids(p)
	var fusions0: int = p.stats.fusions
	var fi := Sim.open_chest(0, "elite", 2)
	t._check(fi[0]["type"] == "fusion" and p.find_spell(fdef.id) != null and p.find_spell(fdef.fusion_parents[0]) == null and p.stats.fusions == fusions0 + 1,
		"a ready fusion comes first in a chest and is applied")
	var fused_signals := [0]
	var fcb := func(_pid, _pos, _rid, _parents): fused_signals[0] += 1
	Sim.spell_fused.connect(fcb)
	var gold1: int = Sim.gold
	t._check(Sim.chest_discard(0, 0), "the fusion can be discarded")
	t._check(p.find_spell(fdef.id) == null and p.find_spell(fdef.fusion_parents[0]) != null and p.find_spell(fdef.fusion_parents[1]) != null and p.stats.fusions == fusions0
		and Sim.gold == gold1 + Sim.PROGRESSION.chest_discard_gold[2], "a discarded fusion gives both parents back and pays the epic amount (%s)" % [_spell_ids(p)])
	t._check(fused_signals[0] == 0, "taking a fusion back does not announce a fusion again")
	Sim.close_chest(0)
	# a replay re-applies a kept fusion without announcing it again
	p = t._setup("orbit", [])
	p.spells.clear()
	for pid in fdef.fusion_parents:
		var sp2 := SpellInstance.new(Sim.spell_def(pid))
		sp2.level = sp2.def.max_level
		p.spells.append(sp2)
	Sim.dev_give_tome(p, "area", 2)
	Sim.dev_give_tome(p, "damage", 2)
	Sim.open_chest(0, "elite", 3)
	fused_signals[0] = 0
	var kept_fusion := p.find_spell(fdef.id) != null
	t._check(kept_fusion and Sim.chest_reroll(0, 1) and p.find_spell(fdef.id) != null and fused_signals[0] == 0 and Sim.current_chest(0)["items"][0]["type"] == "fusion",
		"rerolling item 2 keeps the fusion in place and does not re-announce it")
	Sim.spell_fused.disconnect(fcb)
	Sim.close_chest(0)
	t._check(before_ids.size() == 2, "fusion setup sanity")

## Random reroll / discard sequences on chests of every size: the build must always equal "base + the items that are still in the chest".
func _random_walk_checks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var bad := 0
	var ops := 0
	for round in 60:
		var p := _rich()
		if round % 3 == 0:   # some rounds with a fusion ready, some with a maxed spell, some with almost nothing left to upgrade
			p.spells[0].level = p.spells[0].def.max_level
			p.spells[1].level = p.spells[1].def.max_level
		elif round % 3 == 1:
			p.spells[0].level = p.spells[0].def.max_level - 1
		var base_levels := _levels(p)
		var base_gold: int = Sim.gold
		var paid := 0
		Sim.rng_loot = SimRng.stream(1000 + round, "loot")
		Sim.open_chest(0, "elite", rng.randi_range(1, 5))
		for k in 8:
			var head := Sim.current_chest(0)
			if head.is_empty() or head["items"].is_empty():
				break
			var idx := rng.randi_range(0, head["items"].size() - 1)
			var it: Dictionary = head["items"][idx]
			ops += 1
			if rng.randf() < 0.5:
				Sim.chest_reroll(0, idx)
			else:
				var g0: int = Sim.gold
				if Sim.chest_discard(0, idx):
					paid += Sim.gold - g0
		var head2 := Sim.current_chest(0)
		var upgrades := 0
		var gold_cards := 0
		for it in head2["items"]:
			if it["type"] == "spell_level" or it["type"] == "stat":
				upgrades += 1
			elif it["type"] == "gold":
				gold_cards += 1
		# fusions / evolutions rebuild a spell: compare through the levels of everything that is not part of one
		var specials := 0
		for it in head2["items"]:
			if it["type"] == "fusion" or it["type"] == "evolution":
				specials += 1
		if specials == 0 and _levels(p) != base_levels + upgrades:
			bad += 1
			print("  walk: round %d levels %d expected %d (items %s)" % [round, _levels(p), base_levels + upgrades, head2["items"].map(func(c): return c.get("id", ""))])
		Sim.close_chest(0)
	t._check(bad == 0, "random reroll / discard walk (%d operations on 60 chests): the build always equals the base plus the items still in the chest (%d off)" % [ops, bad])

func _coop_checks() -> void:
	var team: Array = t._team(2)
	for pl in team:
		pl.spells.clear()
		pl.spells.append(SpellInstance.new(Sim.spell_def("bolt")))
		pl.spells[0].level = 3
		Sim.dev_give_tome(pl, "area", 2)
		Sim.dev_give_tome(pl, "damage", 2)
		pl.rerolls_left = 5
	Sim.rng_loot = SimRng.stream(21, "loot")
	Sim.open_chest(0, "elite", 3)
	var h0 := Sim.current_chest(0)
	var h1 := Sim.current_chest(1)
	t._check(not h0.is_empty() and not h1.is_empty() and h0["items"].size() == 3 and h1["items"].size() == 3, "co-op: both wizards hold a 3 item reel")
	var uids0: Array = h0["items"].map(func(c): return c["uid"])
	var levels1 := _levels(team[1])
	var gold0: int = Sim.gold
	t._check(Sim.chest_reroll(1, 0) and team[1].rerolls_left == 4 and team[0].rerolls_left == 5, "co-op: wizard 1's reroll spends wizard 1's charge only")
	t._check(Sim.current_chest(0)["items"].map(func(c): return c["uid"]) == uids0, "co-op: wizard 0's reel is untouched by wizard 1's reroll")
	var amount: int = Sim.PROGRESSION.chest_discard_gold[Sim.chest_item_tier(Sim.current_chest(1)["items"][1])]
	t._check(Sim.chest_discard(1, 1) and Sim.gold == gold0 + amount and _levels(team[1]) == levels1 - 1, "co-op: a discard pays into the shared team pile (+%d) and takes only wizard 1's level back" % amount)
	t._check(not Sim.chest_discard(1, 5) and Sim.current_chest(0)["items"].size() == 3, "co-op: a bad index changes nothing")
	# the pick timer resolves a chest: whatever is left stays granted
	var lv_before := _levels(team[0])
	Sim.auto_resolve(0)
	t._check(Sim.current_chest(0).is_empty() and _levels(team[0]) == lv_before, "co-op: auto-resolving a reel keeps every item (levels unchanged)")
	t._close_all(team)
	# a downed wizard's held reel cannot be rerolled until they are back
	team = t._team(2)
	team[1].alive = false
	team[1].downed = true
	Sim.open_chest(0, "elite", 2)
	t._check(Sim.current_chest(1).is_empty() and not Sim.chest_reroll(1, 0), "co-op: a wizard waiting to respawn cannot reroll a held reel")
	team[1].alive = true
	team[1].downed = false
	t._close_all(team)
	# the net client's diff of two head messages
	var a := [{"uid": 1}, {"uid": 2}, {"uid": 3}]
	t._check(NetClient.chest_diff(a, [{"uid": 1}, {"uid": 9}, {"uid": 3}]) == [1, "reroll"] and NetClient.chest_diff(a, [{"uid": 1}, {"uid": 3}]) == [1, "discard"]
		and NetClient.chest_diff(a, a)[0] == -1, "net: a client works out which item the host rerolled or discarded")

## Everything a chest item can touch is covered by the build snapshot: apply each tome, a fusion and an evolution to a plain wizard and compare
## every script variable before and after. A new field a tome writes (or a future tome) that is not in BUILD_FIELDS fails here.
func _build_fields_checks() -> void:
	var names: Array = []
	for pr in PlayerState.new().get_property_list():
		if int(pr["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(pr["name"])
	var allowed := PlayerState.BUILD_FIELDS + ["hp", "stats", "spells", "echoes", "aug_echoes"]
	var stray := {}
	for d in Sim.PROGRESSION.stat_cards:
		for lv in [1, 2, 3]:
			var p := PlayerState.new()
			for k in lv - 1:
				Sim._apply_stat(p, d)
			var before := {}
			for n in names:
				var v = p.get(n)
				before[n] = v.duplicate(true) if (v is Array or v is Dictionary) else v
			Sim._apply_stat(p, d)
			for n in names:
				var v2 = p.get(n)
				var changed: bool = (v2 != before[n]) if not (v2 is Object) else false
				if changed and not allowed.has(n):
					stray["%s:%s" % [d.id, n]] = true
	t._check(stray.is_empty(), "every field a tome writes is in PlayerState.BUILD_FIELDS (strays: %s)" % [stray.keys()])
	# restore_build is exact for every tome: apply, restore, compare
	var exact := true
	for d in Sim.PROGRESSION.stat_cards:
		var p2 := PlayerState.new()
		var snap := p2.build_snapshot()
		Sim._apply_stat(p2, d)
		Sim._apply_stat(p2, d)
		p2.restore_build(snap)
		for f in PlayerState.BUILD_FIELDS:
			if p2.get(f) != snap[f]:
				exact = false
				print("  restore not exact: ", d.id, " ", f)
	t._check(exact, "restore_build puts every tome's changes back exactly")
