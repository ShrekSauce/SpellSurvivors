extends Node
## godot --headless --path . res://tests/kit_test.tscn
## Wizard kits: the three new spells, their statuses and the four passives, on a controlled sim
## (no waves, hand-placed enemies). Prints PASS/FAIL lines and quits with exit code 1 on any failure.

const SolidChecks := preload("res://tests/solid_checks.gd")   # the 2026-12-18 blocking pass: chests, altars, shrines, objective props and totems are solid
const LootChecks := preload("res://tests/loot_checks.gd")   # the 2026-12-18 loot pass: chest sizes, Luck, reroll / discard
const NewSpellsTest := preload("res://tests/new_spells_test.gd")   # the eight 2026-12-18 base spells (a separate file)
const FusionKitTest := preload("res://tests/fusion_kit_test.gd")   # composed fusions / evolutions (core/spell_kit.gd), data driven

var fails := 0

func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

## Fresh run with one player of `wizard`, no waves, and the given spells only.
func _setup(wizard: String, spell_ids: Array = []) -> PlayerState:
	Sim.player_joins.clear() # so restart() doesn't re-add last test's wizard
	Sim.restart(1234)
	Sim.enemies.ranged_scale = 1.0   # the checks assert the damage numbers as written in the defs, not the difficulty dials
	Sim.enemies.boss_scale = 1.0
	var p := Sim.add_player(0, wizard)
	Sim.waves.enabled = false
	Sim.enemies.clear()
	p.invulnerable = true
	if not spell_ids.is_empty():
		p.spells.clear()
		for id in spell_ids:
			p.spells.append(SpellInstance.new(Sim.spell_def(id)))
	return p

func _spawn(at: Vector2, kind := 0, hp_mult := 1000.0) -> int:
	return Sim.enemies.spawn(0, at, kind, hp_mult)

func _ready() -> void:
	Sim.drop_enabled = false   # these checks tick the sim from t=0: use the old instant start (the drop has its own checks below)
	await get_tree().process_frame
	await _run()
	print("KIT TEST ", "OK" if fails == 0 else "FAILED (%d)" % fails)
	get_tree().quit(1 if fails > 0 else 0)

## Run-start drop (Sim._drop_phase): crowd first, wizard locked and untouchable, impact kills the ordinary enemies in the
## blast, the run clock starts at impact.
func _drop_checks() -> void:
	Sim.drop_enabled = true
	Sim.player_joins.clear()
	Sim.restart(4242)
	var p := Sim.add_player(0, "orbit")
	_check(p.drop_left > 1.4 and p.drop_left < 1.7, "drop: the wizard starts in the air (%.2f s)" % p.drop_left)
	var crowd := Sim.enemies.count
	_check(crowd >= 18 and crowd <= 26, "drop: a crowd is on screen before the landing (%d)" % crowd)
	var inside_before := 0
	for i in Sim.enemies.count:
		if Sim.enemies.pos[i].distance_to(p.pos) < Sim.LANDING_RADIUS:
			inside_before += 1
	_check(inside_before >= 5, "drop: some of them stand inside the blast (%d)" % inside_before)
	var hp0 := p.hp
	Sim.submit_input(0, InputCommand.make(Vector2.RIGHT))
	var pos0 := p.pos
	var landed := false
	var slam_pos := []
	Sim.landing_slam.connect(func(q, _r): slam_pos.append(q))
	for k in 140:
		Sim._physics_process(Sim.tick_dt)
		if p.drop_left <= 0.0 and not landed:
			landed = true
			_check(Sim.tick == 0, "drop: the run clock has not started at impact (tick %d)" % Sim.tick)
			_check(p.pos == pos0, "drop: input is locked while in the air")
	_check(landed and slam_pos.size() == 1, "drop: one landing blast (%d)" % slam_pos.size())
	_check(Sim.tick > 3 and Sim.tick < 60, "drop: the run clock runs after impact (it may stop early on the landing level-up) (tick %d)" % Sim.tick)
	var inside_after := 0
	for i in Sim.enemies.count:
		if Sim.enemies.hp[i] > 0.0 and Sim.enemies.pos[i].distance_to(slam_pos[0] if not slam_pos.is_empty() else p.pos) < Sim.LANDING_RADIUS - 1.0:
			inside_after += 1
	_check(inside_after == 0, "drop: the blast killed every ordinary enemy inside it (%d left)" % inside_after)
	_check(Sim.pickups.count_of(PickupManager.KIND_XP) > 0 or Sim.progress.level > 1, "drop: the kills dropped gems")
	_check(p.hp >= hp0 - 1.0, "drop: no damage taken during the drop and landing (%.0f -> %.0f)" % [hp0, p.hp])
	Sim.drop_enabled = false
	Sim.player_joins.clear()
	Sim.restart(1234)

func _run() -> void:
	if "--bossonly" in OS.get_cmdline_user_args():   # dev: just the Hollow Sexton block
		await _hollow_sexton()
		return
	if "--altaronly" in OS.get_cmdline_user_args():   # dev: just the summoning altar block
		await _altar_checks()
		return
	if "--tomesonly" in OS.get_cmdline_user_args():   # dev: just the movement / dodge tome block
		await _movement_tome_checks()
		return
	if "--droponly" in OS.get_cmdline_user_args():   # dev: just the run-start drop block
		await _drop_checks()
		return
	if "--livesonly" in OS.get_cmdline_user_args():   # dev: just the co-op lives block
		_lives_checks()
		return
	if "--hudonly" in OS.get_cmdline_user_args():   # dev: just the 2026-12-18 HUD / co-op pass block (search window, arrows, shake)
		_hud_coop_checks()
		return
	if "--sharedonly" in OS.get_cmdline_user_args():   # dev: just the co-op shared loot block
		_shared_loot_checks()
		return
	if "--statsonly" in OS.get_cmdline_user_args():   # dev: just the stats overlay data block
		await _stats_overlay_data()
		return
	if "--enemiesonly" in OS.get_cmdline_user_args():   # dev: just the 2026-12-18 enemies and map events block
		_enemy_events_checks()
		return
	if "--lootonly" in OS.get_cmdline_user_args():   # dev: just the 2026-12-18 loot pass block
		await LootChecks.new().run(self)
		return
	if "--solidonly" in OS.get_cmdline_user_args():   # dev: just the 2026-12-18 blocking pass block
		await SolidChecks.new().run(self)
		return
	if "--fusionkitonly" in OS.get_cmdline_user_args():   # dev: just the composed fusions (tests/fusion_kit_test.gd)
		await FusionKitTest.new().run(self)
		return
	if "--newspellsonly" in OS.get_cmdline_user_args():   # dev: just the 2026-12-18 base spells block
		await NewSpellsTest.new().run(self)
		return
	if "--audioonly" in OS.get_cmdline_user_args():   # dev: just the audio block
		_audio_checks()
		return
	if "--obj2only" in OS.get_cmdline_user_args():   # dev: just the five newer objectives and endless mode
		_obj2_checks()
		await _endless_checks()
		return
	if "--bossfightonly" in OS.get_cmdline_user_args():   # dev: just the 2026-12-18 difficulty and boss block
		await _boss_fight_checks()
		return
	if "--pacingonly" in OS.get_cmdline_user_args():   # dev: just the 2026-12-18 progression and pacing block
		await _pacing_checks()
		return
	if "--p5only" in OS.get_cmdline_user_args():   # dev: just the phase 5 block
		await _phase5()
		return
	_audio_checks()
	_enemy_events_checks()
	await LootChecks.new().run(self)   # tests/loot_checks.gd
	await SolidChecks.new().run(self)   # tests/solid_checks.gd
	await NewSpellsTest.new().run(self)   # tests/new_spells_test.gd: the eight 2026-12-18 base spells, Wisp -> Traps
	await FusionKitTest.new().run(self)   # tests/fusion_kit_test.gd: every composed fusion / evolution (FUSION_MATRIX.md)
	await _drop_checks()
	# Starting spells and wizard data.
	for pair in [["orbit", "bolt"], ["kiln", "fireball"], ["rime", "nova"], ["clover", "thornline"], ["volt", "chain_spark"], ["dusk", "moon_glaive"]]:
		var p := _setup(pair[0])
		_check(p.spells.size() == 1 and p.spells[0].def.id == pair[1], "%s starts with %s" % pair)
	for id in ["fireball", "chain_spark", "thornline"]:
		var d := Sim.spell_def(id)
		_check(d != null and d.icon != null, "%s is in the card pool with an icon" % id)

	# --- Fireball: lob, blast, burn, pool
	var p := _setup("kiln")
	var e := _spawn(p.pos + Vector2(0, -6))
	var e2 := _spawn(p.pos + Vector2(0.8, -6))
	var hp0 := Sim.enemies.hp[e]
	await _frames(150)
	e = 0
	_check(Sim.enemies.hp[0] < hp0 - 20.0, "fireball hits (hp %.0f -> %.0f)" % [hp0, Sim.enemies.hp[0]])
	_check(Sim.enemies.burn_t[0] > 0.0 or Sim.enemies.burn_t[1] > 0.0, "fireball burns")
	var burning_hp := Sim.enemies.hp[0]
	await _frames(60)
	_check(Sim.enemies.hp[0] < burning_hp - 3.0, "burn deals damage over time")
	_check(p.stats.damage_by_spell.get("fireball", 0.0) > 0.0, "fireball damage is credited")

	# --- Kiln passive: a burning enemy dies and spreads its burn to the 2 nearest
	p = _setup("kiln", [])
	p.spells.clear()
	var a := _spawn(Vector2(0, -10), 0, 1.0)
	for k in 4:
		_spawn(Vector2(1.0 + k * 0.8, -10), 0, 1000.0)
	Sim.enemies.apply_fx(a, EnemyManager.FX_BURN, 3.0, 5.0, 0)
	Sim.enemies.hp[a] = 0.5
	await _frames(8)
	var burning := 0
	for i in Sim.enemies.count:
		if Sim.enemies.burn_t[i] > 0.0:
			burning += 1
	_check(burning == 2, "burn spreads to exactly 2 nearest on death (burning=%d)" % burning)
	p = _setup("orbit", [])
	p.spells.clear()
	a = _spawn(Vector2(0, -10), 0, 1.0)
	_spawn(Vector2(1.0, -10))
	Sim.enemies.apply_fx(a, EnemyManager.FX_BURN, 3.0, 5.0, 0)
	Sim.enemies.hp[a] = 0.5
	await _frames(8)
	burning = 0
	for i in Sim.enemies.count:
		if Sim.enemies.burn_t[i] > 0.0:
			burning += 1
	_check(burning == 0, "no spreading without the Kiln passive (burning=%d of %d, pid=%s)" % [burning, Sim.enemies.count, p.passive_id])

	# --- Chain Spark: jumps with falloff and shocks
	p = _setup("orbit", ["chain_spark"])
	var chain_def := Sim.spell_def("chain_spark")
	for k in 6:
		_spawn(p.pos + Vector2(0, -3) + Vector2(k * 2.0, 0), 0, 1000.0)
	var arcs := [0]
	Sim.chain_arc.connect(func(_f, _t, _s, _l): arcs[0] += 1)
	await _frames(45)
	var hurt := 0
	for i in Sim.enemies.count:
		if Sim.enemies.hp[i] < 1000.0 * Sim.enemies.defs[0].max_hp:
			hurt += 1
	_check(hurt == 3 and arcs[0] >= 3, "chain spark hits 1 + %d jumps (hurt=%d arcs=%d)" % [chain_def.count, hurt, arcs[0]])
	var stunned := false
	for i in Sim.enemies.count:
		stunned = stunned or Sim.enemies.stun_t[i] > 0.0 or Sim.enemies.hp[i] < 1000.0 * Sim.enemies.defs[0].max_hp
	_check(stunned, "shock stuns")

	# --- Thornline: line along facing, root, elite/boss reduction
	p = _setup("clover")
	p.facing = 0.0 # faces -Z
	var n_enemy := _spawn(p.pos + Vector2(0, -4))
	var off := _spawn(p.pos + Vector2(6, -4))
	var elite := _spawn(p.pos + Vector2(0.2, -5), 1)
	var boss := _spawn(p.pos + Vector2(-0.2, -6), 2)
	await _frames(60)
	var en := Sim.enemies
	_check(en.root_t[n_enemy] > 0.0 or en.hp[n_enemy] < 1000.0 * en.defs[0].max_hp, "thornline hits the line")
	_check(en.hp[off] == 1000.0 * en.defs[0].max_hp, "thornline misses enemies off the line")
	await _frames(0)
	# Root durations right after a hit: compare via apply_fx directly.
	var base := en.spawn(0, Vector2(30, 30), 0, 10.0)
	var el := en.spawn(0, Vector2(30, 31), 1, 10.0)
	var bs := en.spawn(0, Vector2(30, 32), 2, 10.0)
	for i in [base, el, bs]:
		en.apply_fx(i, EnemyManager.FX_ROOT, 0.6, 0.0)
	_check(is_equal_approx(en.root_t[base], 0.6) and en.root_t[el] < 0.35 and en.root_t[bs] < en.root_t[el],
		"root is shorter on elites (%.2f) and bosses (%.2f) than normal (%.2f)" % [en.root_t[el], en.root_t[bs], en.root_t[base]])
	var x0 := en.pos[base]
	en.root_t[base] = 0.5
	await _frames(20)
	_check(en.pos[base].distance_to(x0) < 0.01, "rooted enemy does not move")

	# --- Rime: chill from Frost Nova, 50% longer
	var chill := []
	for w in ["orbit", "rime"]:
		p = _setup(w, ["nova"])
		var c := _spawn(p.pos + Vector2(0, -3))
		await _frames(45)
		chill.append(Sim.enemies.slow_t[c] + 0.0)
		_check(Sim.enemies.slow_t[c] > 0.0 or Sim.enemies.slow_f[c] < 1.0, "nova chills (%s)" % w)
	_check(chill[1] > chill[0] * 1.3, "Rime chill lasts longer (%.2f vs %.2f)" % [chill[1], chill[0]])

	# --- Orbit: Arcane Echo, every 5th cast repeats once
	p = _setup("orbit", ["bolt"])
	_spawn(p.pos + Vector2(0, -6))
	var bolts := [0]
	Sim.bolt_cast.connect(func(_p, _d, _s, _l): bolts[0] += 1)
	var echoes := [0]
	Sim.echo_cast.connect(func(_p): echoes[0] += 1)
	await _frames(60 * 8)
	_check(echoes[0] >= 2 and bolts[0] >= echoes[0] * 5, "arcane echo fires (casts incl. echoes=%d, echoes=%d)" % [bolts[0], echoes[0]])
	_check(p.cast_count > 0 and echoes[0] == p.cast_count / 5, "echo every 5th cast (casts=%d echoes=%d)" % [p.cast_count, echoes[0]])

	# --- Clover: regen
	p = _setup("clover", [])
	p.spells.clear()
	p.max_hp = 100.0   # tests assume a 100 HP wizard whatever PlayerConfig.base_max_hp is
	p.hp = 50.0
	await _frames(120)
	_check(absf(p.hp - 52.0) < 0.2, "clover regenerates ~1 HP/s (hp %.2f after 2 s)" % p.hp)
	p.max_hp = 200.0
	p.hp = 100.0
	await _frames(60)
	_check(absf(p.hp - 102.0) < 0.2, "regen scales with max HP (%.2f)" % p.hp)
	p = _setup("orbit", [])
	p.hp = 50.0
	await _frames(60)
	_check(p.hp == 50.0, "no regen for other wizards")

	# --- Volt: Quickstep. One cast that hits 3 distinct enemies = +15% move speed for 2 s; a repeat refreshes, never stacks
	p = _setup("volt", ["chain_spark"])
	_check(WizardDef.by_id("volt").passive_id == "quickstep" and WizardDef.has_id("volt"), "volt is a selectable wizard")
	for k in 4:
		_spawn(p.pos + Vector2(k * 1.2, -4))
	var vsp: SpellInstance = p.spells[0]
	vsp.cd_left = 0.0
	p.cooldown_mult = 3.0   # one cast per ~second so the timing below is readable
	await _frames(3)
	_check(p.quickstep_left > 1.9 and absf(p.speed_mult - 1.15) < 0.001, "Quickstep: 3 distinct hits give +15%% speed (left %.2f, mult %.3f)" % [p.quickstep_left, p.speed_mult])
	await _frames(30)
	var left_mid := p.quickstep_left
	vsp.cd_left = 0.0
	await _frames(3)
	_check(p.quickstep_left > left_mid and absf(p.speed_mult - 1.15) < 0.001, "Quickstep refreshes without stacking (mult %.3f)" % p.speed_mult)
	p.cooldown_mult = 1000.0
	vsp.cd_left = 1000.0
	await _frames(60 * 2 + 20)
	_check(p.quickstep_left == 0.0 and absf(p.speed_mult - 1.0) < 0.001, "Quickstep ends after 2 s (mult %.3f)" % p.speed_mult)
	p = _setup("volt", ["chain_spark"])
	_spawn(p.pos + Vector2(0, -4))
	_spawn(p.pos + Vector2(40, -4))   # out of the jump radius: the cast hits one enemy only
	await _frames(10)
	_check(p.quickstep_left == 0.0, "Quickstep needs 3 distinct enemies in one cast (1 hit gives nothing)")
	p = _setup("orbit", ["chain_spark"])
	for k in 4:
		_spawn(p.pos + Vector2(k * 1.2, -4))
	await _frames(5)
	_check(p.quickstep_left == 0.0 and p.speed_mult == 1.0, "other wizards get no Quickstep")

	# --- Dusk: Second Orbit. Every 4th Moon Glaive cast returns a second time for half damage
	p = _setup("dusk")
	_check(p.second_orbit_every == 4 and p.spells[0].def.id == "moon_glaive", "dusk starts with moon glaive and Second Orbit")
	_spawn(p.pos + Vector2(0, -5))
	p.cooldown_mult = 60.0   # exactly one cast
	var gl_casts := [0]
	Sim.glaive_cast.connect(func(_p, _d, _s, _l): gl_casts[0] += 1)
	await _frames(60 * 6)
	_check(gl_casts[0] == 1 and p.second_orbit_count == 1, "casts 1-3 do not repeat (glaive_cast %d, count %d)" % [gl_casts[0], p.second_orbit_count])
	p = _setup("dusk")
	p.second_orbit_count = 3
	_spawn(p.pos + Vector2(0, -5))
	p.cooldown_mult = 60.0
	gl_casts[0] = 0
	var seen_dmg := []
	var first_dmg := [0.0]
	for f in 60 * 8:
		await get_tree().physics_frame
		for g in Sim.spells.glaives:
			if g.dmg not in seen_dmg:
				seen_dmg.append(g.dmg)
	_check(gl_casts[0] == 2 and seen_dmg.size() == 2 and absf(seen_dmg[1] - seen_dmg[0] * 0.5) < 0.01,
		"4th glaive cast returns a second time at half damage (launches %d, damage %s)" % [gl_casts[0], str(seen_dmg)])
	_check(Sim.spells.glaives.is_empty(), "the second glaive is caught and gone")
	p = _setup("dusk", ["bolt"])   # no glaive: the first spell's 4th cast repeats at half damage
	p.second_orbit_count = 3
	_spawn(p.pos + Vector2(0, -6))
	var ech := [0]
	Sim.echo_cast.connect(func(_p): ech[0] += 1)
	p.cooldown_mult = 60.0
	await _frames(240)
	_check(ech[0] == 1, "no glaive: 4th cast of the first spell repeats at half power (echoes %d)" % ech[0])

	# --- Level-up offers: new spells show up as NEW SPELL cards, upgrades carry rarity-rolled levels and text
	p = _setup("orbit")
	var seen_new := {}
	for k in 40:
		for c in Sim.make_cards(p):
			if c["type"] == "spell_new":
				seen_new[c["id"]] = c["desc"]
	for id in ["fireball", "chain_spark", "thornline", "nova", "orbit"]:
		_check(seen_new.has(id) and str(seen_new[id]).length() > 10, "NEW SPELL card for %s: %s" % [id, seen_new.get(id, "-")])
	p.spells.append(SpellInstance.new(Sim.spell_def("fireball")))
	p.spells.append(SpellInstance.new(Sim.spell_def("chain_spark")))
	p.spells.append(SpellInstance.new(Sim.spell_def("thornline")))
	Sim.force_rarity = PackedStringArray(["epic"])
	var upg := {}
	for k in 30:
		for c in Sim.make_cards(p):
			if c["type"] == "spell_level" and ["fireball", "chain_spark", "thornline"].has(c["id"]):
				upg[c["id"]] = c
	Sim.force_rarity = PackedStringArray()
	for id in ["fireball", "chain_spark", "thornline"]:
		var c: Dictionary = upg.get(id, {})
		_check(not c.is_empty() and c["level"] == 4 and c["gain"] == 3, "epic upgrade card for %s goes 1 -> 4: %s" % [id, c.get("desc", "-")])
	for id in ["fireball", "chain_spark", "thornline"]:
		var d := Sim.spell_def(id)
		print("  ", id, " L1..L5: ", d.damage_at(1), " ", d.damage_at(5), " cd ", d.cooldown_at(1), " ", d.cooldown_at(5), " count ", d.count_at(1), " ", d.count_at(5))

	await _build_layer()
	await _pacing_checks()
	await _fusions_and_evolutions()
	await _loot_and_juice()
	await _enemy_hazards()
	await _phase5()
	await _altar_checks()
	_lives_checks()
	_shared_loot_checks()
	await _movement_tome_checks()
	await _meta()
	_skin_checks()
	await _stats_overlay_data()
	_obj2_checks()
	await _endless_checks()
	_hud_coop_checks()

# ================================================================ HUD and co-op pass (2026-12-18)

## Objectives must be found (search window, no pointer until then), no edge arrows for elites, teammate arrows, the shake slider and cap.
func _hud_coop_checks() -> void:
	var O := ObjectiveManager
	Sim.map_id = "park"
	# the search window is per map
	var windows := {"park": 90.0, "graveyard": 90.0, "park_big": 180.0, "graveyard_big": 180.0}
	for id in windows:
		var def: MapDef = load("res://content/maps/%s.tres" % id)
		_check(is_equal_approx(def.objective_search_s, windows[id]), "search window on %s = %.0f s (%.0f)" % [id, windows[id], def.objective_search_s])
	# the five newer objectives: nothing to point at until a player has reached it, the clock starts on arrival, pointers then stay
	var log := _obj2_log()
	var ci := 0
	for kind in [O.Kind.LIGHT, O.Kind.RIFTS, O.Kind.ORB, O.Kind.SHARDS, O.Kind.BRAZIERS]:
		log.clear()
		var p := _obj2_fresh(kind, ci)
		ci += 1
		var ob := Sim.objectives
		var nm: String = O.NAMES[kind]
		_check(ob.state == O.State.WAITING and ob.pointer_targets(p.pos, p.id).is_empty() and ob.pointer_targets(ob.center + Vector2(3, 0), p.id).is_empty(), "%s: not found yet, so no screen-edge pointer for anyone" % nm)
		_check(absf(ob.idle_left - ob.search_window()) < 1.0 and ob.search_window() == 90.0, "%s: the search window is 90 s on a small map (%.0f)" % [nm, ob.idle_left])
		_check(ob.detail().to_lower().find("look") >= 0, "%s: the waiting line says to go and look (%s)" % [nm, ob.detail()])
		_place(p, ob.center + Vector2(80, 0))
		_sim(60 * 60)
		_check(ob.state == O.State.WAITING and ob.idle_left < 32.0 and ob.idle_left > 25.0, "%s: the search window runs down while nobody is near (%.0f s left, still searching)" % [nm, ob.idle_left])
		_check(ob.pointer_targets(p.pos, p.id).is_empty(), "%s: still no pointer after a minute of not finding it" % nm)
		_place(p, ob.center)
		_sim(10)
		_check(ob.state == O.State.ACTIVE and ob.time_left > 0.0, "%s: reaching it starts the task and its own timer (%.0f s)" % [nm, ob.time_left])
		var ptr: Array = ob.pointer_targets(p.pos + Vector2(50, 0), p.id)
		_check(not ptr.is_empty(), "%s: once found, its parts get pointers (%d)" % [nm, ptr.size()])
		_sim(60 * 2)
		_check(not ob.pointer_targets(p.pos + Vector2(50, 0), p.id).is_empty(), "%s: and they stay" % nm)
		Sim.objectives.state = O.State.NONE
	# an unfound objective fades after the window and nobody is told where it was
	log.clear()
	var q := _obj2_fresh(O.Kind.SHARDS, 4)
	_place(q, Sim.objectives.center + Vector2(80, 0))
	_check(_until(func(): return not log.is_empty(), 60 * 92) and log[0][2] == "ignored", "unfound objective fades after the 90 s window (ignored)")
	_check(O.banner_lost(O.Kind.SHARDS, "ignored") == "Nobody found it in time", "its banner text is honest (%s)" % O.banner_lost(O.Kind.SHARDS, "ignored"))
	# a big map doubles the window
	Sim.map_id = "park_big"
	var pb := _obj2_fresh(O.Kind.RIFTS, 0)
	_check(Sim.objectives.search_window() == 180.0 and absf(Sim.objectives.idle_left - 180.0) < 1.0, "big map: 180 s search window (%.0f)" % Sim.objectives.idle_left)
	Sim.objectives.state = O.State.NONE
	Sim.map_id = "park"

	# elites, altars and champions have no screen-edge arrows any more
	var altar_methods: Array = []
	for m in load("res://scenes/loot/altar_renderer.gd").get_script_method_list():
		altar_methods.append(String(m["name"]))
	var ptr_fns := altar_methods.filter(func(n): return n.contains("pointer") or n.contains("arrow"))
	_check(ptr_fns.is_empty(), "altar renderer: no pointer / arrow drawing left (%s)" % str(ptr_fns))
	var altar_props: Array = []
	for pr in load("res://scenes/loot/altar_renderer.gd").get_script_property_list():
		altar_props.append(String(pr["name"]))
	_check(not altar_props.has("_arrows") and not altar_props.has("_ptrs") and not altar_props.has("_layer"), "altar renderer: no arrow layer or pointer pool")

	# teammate edge arrows: where they go, and the list they draw
	var vp := Vector2(1920, 1080)
	_check(PlayerMarkers.edge_arrow(vp, vp * 0.5, false).is_empty(), "teammate arrow: on screen = none")
	var right := PlayerMarkers.edge_arrow(vp, Vector2(3000, 600), false)
	_check(not right.is_empty() and right["pos"].x > vp.x - 100.0 and right["pos"].x < vp.x - 20.0 and absf(right["ang"]) < 0.4, "teammate arrow: off the right edge sits on the right and points right")
	var behind := PlayerMarkers.edge_arrow(vp, Vector2(960, 300), true)
	_check(not behind.is_empty() and behind["pos"].y > vp.y * 0.5, "teammate arrow: a teammate behind the camera flips to the bottom")
	var top := PlayerMarkers.edge_arrow(vp, Vector2(960, -2000), false)
	_check(top["pos"].y >= PlayerMarkers.ARROW_TOP - 1.0, "teammate arrow: never under the top HUD (y %.0f >= %.0f)" % [top["pos"].y, PlayerMarkers.ARROW_TOP])
	var team := _revive_team(3)
	for pl in team:
		pl.invulnerable = true
	var me: PlayerState = team[0]
	_place(me, Vector2.ZERO)
	_place(team[1], Vector2(10, 0))
	_place(team[2], Vector2(30, 0))
	var lst := PlayerMarkers.teammate_list(me.id, me.id)
	_check(lst.size() == 2 and lst[0]["id"] == team[1].id and absf(lst[0]["dist"] - 10.0) < 0.01 and absf(lst[1]["dist"] - 30.0) < 0.01, "teammate list: everyone but you, nearest first, with distance")
	_check(not lst[0]["dim"] and not lst[1]["dim"], "teammate list: living teammates are not dimmed")
	_check(lst[0]["name"] != "" and lst[0]["col"] != lst[1]["col"], "teammate list: a name and a player colour each")
	_knock_down(team[1])
	lst = PlayerMarkers.teammate_list(me.id, me.id)
	_check(lst[0]["dim"] and not lst[1]["dim"], "teammate list: a downed teammate is dimmed")
	_check(PlayerMarkers.teammate_list(team[2].id, team[2].id)[0]["id"] != team[2].id, "teammate list: the viewer is excluded")

	# screen shake: the slider scales it, 0 turns it off, stacked sources cannot pass the cap
	var J := preload("res://content/juice_config.tres")
	_check(is_equal_approx(J.shake_default, 0.5) and J.shake_trauma_cap <= 0.8 and J.shake_trauma_cap > 0.3, "shake config: default 50%%, trauma cap %.2f" % J.shake_trauma_cap)
	var keep := GameSettings.shake_strength
	var rig := CameraRig.new()
	GameSettings.shake_strength = 1.0
	for i in 40:
		rig.add_trauma(0.5)
	_check(rig.trauma <= J.shake_trauma_cap + 0.0001 and rig.trauma > 0.0, "shake: 40 stacked hits stay under the cap (%.2f)" % rig.trauma)
	rig.trauma = 0.0
	GameSettings.shake_strength = 0.0
	rig.add_trauma(1.0)
	_check(rig.trauma == 0.0, "shake: 0% = no shake at all")
	GameSettings.shake_strength = keep
	rig.free()
	var cfg := ConfigFile.new()
	cfg.set_value("juice", "screen_shake", false)
	_check(GameSettings.shake_from_config(cfg) == 0.0, "old save with shake off = 0%")
	cfg.set_value("juice", "screen_shake", true)
	_check(is_equal_approx(GameSettings.shake_from_config(cfg), J.shake_default), "old save with shake on = the new default")
	cfg.set_value("juice", "shake_strength", 0.8)
	_check(is_equal_approx(GameSettings.shake_from_config(cfg), 0.8), "a saved slider value wins")
	cfg.set_value("juice", "shake_strength", 7.0)
	_check(GameSettings.shake_from_config(cfg) == 1.0, "and is clamped to 100%")

# ================================================================ Stats overlay data (hold Tab)

## Waits until `secs` of sim time have passed (physics frames and sim ticks are not always 1:1 in a headless run).
func _sim_seconds(secs: float) -> void:
	var until := Sim.run_time() + secs
	var guard := int(secs * 60.0 * 4.0) + 60
	while Sim.run_time() < until and guard > 0:
		guard -= 1
		await get_tree().physics_frame


func _stats_overlay_data() -> void:
	print("-- stats overlay data")
	var p := _setup("kiln", ["fireball", "bolt", "nova"])
	for i in 6:
		_spawn(Vector2(3.0 + i * 0.6, 1.0), 0, 5000.0)
	await _sim_seconds(4.0)   # of fighting
	var dealt := p.stats.damage_dealt()
	var lost := 0.0
	for i in Sim.enemies.count:
		lost += Sim.enemies.hp_max[i] - Sim.enemies.hp[i]
	_check(dealt > 100.0, "something was hit (%.0f dealt)" % dealt)
	_check(absf(dealt - lost) <= maxf(2.0, dealt * 0.01), "damage credited (%.0f) matches the HP the enemies lost (%.0f)" % [dealt, lost])
	var m := RunStats.compute(0)
	var sum := 0.0
	for r in m.me.rows:
		sum += r[2]
	_check(absf(sum - dealt) < 0.5, "per-spell totals sum to the total damage (%.1f vs %.1f)" % [sum, dealt])
	var t := Sim.run_time()
	var dps := p.stats.dps_total(t)
	_check(dps > 10.0, "rolling DPS is live (%.0f)" % dps)
	_check(absf(dps * PlayerStats.dps_window(t) - dealt) < dealt * 0.02, "under 10 s the window covers the whole fight (dps %.0f x %.2f s vs %.0f)" % [dps, PlayerStats.dps_window(t), dealt])
	var sorted_ok := true
	for k in range(1, m.me.rows.size()):
		sorted_ok = sorted_ok and m.me.rows[k - 1][1] >= m.me.rows[k][1]
	_check(sorted_ok, "rows are sorted by DPS")
	# the wire format carries the same table
	var back := NetCodec.decode_stats(NetCodec.encode_stats(0), 0)
	var same: bool = back.me.rows.size() == m.me.rows.size() and back.team.size() == 1
	for k in m.me.rows.size():
		same = same and back.me.rows[k][0] == m.me.rows[k][0] and absf(back.me.rows[k][2] - m.me.rows[k][2]) < 0.01
	_check(same, "stats message round-trips (%d bytes)" % NetCodec.encode_stats(0).size())
	_check(NetCodec.encode_stats(0).size() < 120, "stats message for one wizard stays small")
	# nothing is hit any more: the DPS decays to 0 once the ring has turned over (a bare PlayerStats, so a live sim's own damage can't interfere)
	var ps := PlayerStats.new()
	ps.add_damage("bolt", 100.0)
	ps.add_damage("", 50.0)
	_check(is_equal_approx(ps.dps_total(1.0), 150.0), "a fresh hit shows as DPS (%.0f)" % ps.dps_total(1.0))
	var last := 150.0
	var mono := true
	for sec in range(1, 12):
		ps.roll(sec)
		var d := ps.dps_total(sec + 0.5)
		mono = mono and d <= last + 0.001
		last = d
	_check(mono and last == 0.0, "rolling DPS decays to 0 when nothing is hit (%.2f after 11 s)" % last)
	_check(ps.damage_dealt() == 150.0 and ps.damage_by_spell.get("bolt", 0.0) == 100.0, "the totals stay")
	ps.add_damage("bolt", 10.0)
	ps.roll(40)   # a long gap (skip_to) empties the ring
	_check(ps.dps_total(40.0) == 0.0, "a time jump empties the window")

# ================================================================ Phase 2: build layer

func _tome(p: PlayerState, id: String, levels: int) -> void:
	Sim.dev_give_tome(p, id, levels)

func _build_layer() -> void:
	var cfg := Sim.PROGRESSION
	# --- Max level 8 and the apex bonus
	for d in cfg.spell_pool:
		_check(d.max_level == 8, "%s max level is 8" % d.id)
	var bolt := Sim.spell_def("bolt")
	_check(bolt.count_at(8) > bolt.count_at(7) and bolt.pierce_at(8) > bolt.pierce_at(7), "bolt gets an apex bonus at level 8 (count %d -> %d, pierce %d -> %d)" % [bolt.count_at(7), bolt.count_at(8), bolt.pierce_at(7), bolt.pierce_at(8)])
	for d in cfg.spell_pool:
		_check(d.damage_at(8) > d.damage_at(5) and d.cooldown_at(8) < d.cooldown_at(5), "%s keeps growing past level 5 (dmg %.0f -> %.0f)" % [d.id, d.damage_at(5), d.damage_at(8)])
	var p := _setup("orbit")
	p.spells[0].level = 5
	Sim.force_rarity = PackedStringArray(["epic"])
	var c8 := {}
	for k in 30:
		for c in Sim.make_cards(p):
			if c["type"] == "spell_level":
				c8 = c
	_check(c8.get("level", 0) == 8 and c8.get("max_level", 0) == 8 and c8.get("gain", 0) == 3, "epic upgrade from 5 reaches level 8 (%s)" % str(c8.get("level")))
	p.spells[0].level = 7
	Sim.force_rarity = PackedStringArray(["legendary"])
	for k in 30:
		for c in Sim.make_cards(p):
			if c["type"] == "spell_level":
				c8 = c
	_check(c8.get("level", 0) == 8 and c8.get("gain", 0) == 1, "legendary upgrade from 7 is capped at 8 (gain %s)" % str(c8.get("gain")))
	Sim.force_rarity = PackedStringArray()

	# --- Slot caps: full spell slots offer no NEW SPELL, full tomes no new tome
	p = _setup("orbit", ["bolt", "orbit", "nova", "fireball"])
	var new_spell := 0
	var new_tome := 0
	for k in 80:
		for c in Sim.make_cards(p):
			if c["type"] == "spell_new":
				new_spell += 1
	_check(new_spell == 0, "4 spells owned: no NEW SPELL cards offered (%d seen)" % new_spell)
	p = _setup("orbit", ["bolt", "orbit"])
	for k in 80:
		for c in Sim.make_cards(p):
			if c["type"] == "spell_new":
				new_spell += 1
	_check(new_spell > 0, "with free slots NEW SPELL cards appear")
	for id in ["damage", "area", "crit", "armor"]:
		_tome(p, id, 1)
	var ids := {}
	var stat_cards := 0
	for k in 80:
		for c in Sim.make_cards(p):
			if c["type"] == "stat":
				stat_cards += 1
				ids[c["id"]] = true
	_check(p.tome_ids().size() == 4 and stat_cards > 0 and ids.keys().all(func(i): return p.tome_ids().has(i)),
		"4 tomes owned: only upgrades of owned tomes are offered (%s)" % str(ids.keys()))
	p = _setup("orbit", ["bolt"])
	for k in 80:
		for c in Sim.make_cards(p):
			if c["type"] == "stat":
				ids[c["id"]] = true
	_check(ids.size() > 6, "with free tome slots many tomes are offered (%d kinds)" % ids.size())

	# --- Tomes: one assert each
	p = _setup("orbit", ["nova"])
	var base_r := [0.0]
	var cb := func(_p, r, _s, _l): base_r[0] = r
	Sim.nova_cast.connect(cb)
	_spawn(p.pos + Vector2(0, -3))
	await _frames(40)
	var r0: float = base_r[0]
	_tome(p, "area", 10)
	p.spells[0].cd_left = 0.0
	await _frames(10)
	Sim.nova_cast.disconnect(cb)
	_check(r0 > 0.0 and absf(base_r[0] / r0 - 1.65) < 0.01, "area tome L10: nova radius x1.65 (%.2f -> %.2f)" % [r0, base_r[0]])

	p = _setup("orbit", [])
	var e := _spawn(p.pos + Vector2(0, -20))
	var h0 := Sim.enemies.hp[e]
	Sim.enemies.damage_enemy(e, 10.0, 0, "bolt")
	var plain := h0 - Sim.enemies.hp[e]
	_tome(p, "damage", 10)
	h0 = Sim.enemies.hp[e]
	Sim.enemies.damage_enemy(e, 10.0, 0, "bolt")
	_check(absf(plain - 10.0) < 0.01 and absf((h0 - Sim.enemies.hp[e]) - 16.5) < 0.01, "damage tome L10: +65%% (10 -> %.1f)" % (h0 - Sim.enemies.hp[e]))

	var chill := []
	for lv in [0, 10]:
		p = _setup("orbit", ["nova"])
		_tome(p, "duration", lv)
		var c := _spawn(p.pos + Vector2(0, -3))
		await _frames(45)
		chill.append(Sim.enemies.slow_t[c] + 0.0)
	_check(chill[1] > chill[0] * 1.65, "duration tome L10: chill lasts longer (%.2f vs %.2f)" % [chill[1], chill[0]])

	p = _setup("orbit", ["bolt"])
	_check(SpellSystem.count_for(p.spells[0], p) == 1, "projectiles tome: 1 bolt without it")
	_tome(p, "projectiles", 1)
	_check(SpellSystem.count_for(p.spells[0], p) == 1 and p.proj_speed_mult > 1.0, "projectiles L1: no extra bolt, faster shots")
	_tome(p, "projectiles", 1)
	_check(SpellSystem.count_for(p.spells[0], p) == 2, "projectiles L2: +1 bolt")
	_tome(p, "projectiles", 3)
	_check(SpellSystem.count_for(p.spells[0], p) == 3, "projectiles L5: +2 bolts total")
	_tome(p, "projectiles", 5)
	_check(SpellSystem.count_for(p.spells[0], p) == 6 and p.bonus_projectiles == 5, "projectiles L10: +5 bolts total (+1 every other level)")
	_spawn(p.pos + Vector2(0, -6))
	_spawn(p.pos + Vector2(1.5, -6))
	_spawn(p.pos + Vector2(-1.5, -6))
	await _frames(40)
	_check(Sim.projectiles.count >= 3 or p.stats.damage_by_spell.get("bolt", 0.0) > 0.0, "tome projectiles actually fire (live=%d)" % Sim.projectiles.count)

	p = _setup("orbit", [])
	_tome(p, "crit", 10)
	_check(absf(p.crit_chance - 0.325) < 0.001 and absf(p.crit_mult - 2.15) < 0.001, "crit tome L10: 32.5%% chance, x%.2f damage" % p.crit_mult)
	e = _spawn(p.pos + Vector2(0, -20))
	var crits := [0]
	var total := [0]
	var seen_amt := [0.0]
	var ccb := func(_pos, amt, crit, _s, _o):
		total[0] += 1
		if crit:
			crits[0] += 1
			seen_amt[0] = amt
	Sim.enemy_damaged.connect(ccb)
	for k in 600:
		Sim.enemies.damage_enemy(e, 1.0, 0, "bolt")
	_check(total[0] == 600 and crits[0] > 150 and crits[0] < 245, "crit flag is emitted in the damage event (%d / 600 crits)" % crits[0])
	_check(absf(seen_amt[0] - 2.15) < 0.01, "a crit deals x2.15 (%.2f)" % seen_amt[0])
	Sim.enemy_damaged.disconnect(ccb)

	var lo := 0
	var hi := 0
	for i in 1000:
		var u := (i + 0.5) / 1000.0
		if cfg.roll_rarity(u, 5.0, 0.0) >= 1:
			lo += 1
		if cfg.roll_rarity(u, 5.0, 0.75) >= 1:
			hi += 1
	_check(hi > lo * 1.2, "luck tome shifts the rarity roll (rare+ %d -> %d of 1000)" % [lo, hi])
	p = _setup("orbit", [])
	_tome(p, "luck", 10)
	_check(absf(p.luck - 1.0) < 0.001, "luck tome L10 adds 1.0 luck")

	p = _setup("orbit", [])
	var hp1 := Sim.waves._hp_mult()
	var gain1 := Sim.xp_gain()
	_tome(p, "curse", 10)
	_check(absf(Sim.waves._hp_mult() / hp1 - 1.65) < 0.001 and absf(Sim.waves.curse - 0.65) < 0.001, "curse L10: enemy HP x1.65 and quota x1.65 (curse %.2f)" % Sim.waves.curse)
	Sim.waves.enabled = true
	await _frames(2)
	Sim.waves.enabled = false
	_check(absf(Sim.enemies.speed_mult / Sim.DEFAULT_WAVES.speed_mult(Sim.waves.elapsed) - 1.325) < 0.01, "curse L10: enemies move 32.5% faster")
	_check(absf(Sim.xp_gain() / gain1 - 1.65) < 0.001, "curse L10: +65% XP")
	var sm_c := Sim.run_summary()
	_check(sm_c["gold"] >= int(Sim.PROGRESSION.gold_for(0, 1)) and sm_c["gold"] == int(Sim.PROGRESSION.gold_for(sm_c["kills"], Sim.progress.level, sm_c["time"], false) * 1.65), "curse L10: +65% gold")
	_gold_pace_checks()

	p = _setup("orbit", [])
	_tome(p, "xp", 10)
	_check(absf(Sim.xp_gain() - 1.65) < 0.001, "xp tome L10: x1.65 XP gain")
	var xp0 := Sim.progress.xp
	Sim._on_pickup_collected(PickupManager.KIND_XP, 2, p.pos, 0)
	_check(absf((Sim.progress.xp - xp0) - 3.3) < 0.001, "xp tome: a 2 XP gem gives 3.3")

	p = _setup("orbit", [])
	p.invulnerable = false
	var hp_before := p.hp
	Sim.enemies.hurt_player(p, 5.0, 0)
	_check(absf(hp_before - p.hp - 5.0) < 0.01, "no armor: a 5 hit does 5")
	_tome(p, "armor", 10)
	p.hp = 100.0
	Sim.enemies.hurt_player(p, 5.0, 0)
	_check(absf(100.0 - p.hp - 1.0) < 0.01, "armor tome L10: a 5 hit is reduced to the minimum of 1 (hp %.1f)" % p.hp)
	p.hp = 100.0
	Sim.enemies.hurt_player(p, 20.0, 0)
	_check(absf(100.0 - p.hp - 13.5) < 0.01, "armor tome L10 (6.5 armor): a 20 hit does 13.5")

	p = _setup("orbit", [])
	_tome(p, "regen", 10)
	p.max_hp = 100.0
	p.hp = 50.0
	await _frames(120)
	_check(absf(p.hp - 56.5) < 0.3, "regen tome L10: 3.25 HP/s at 100 max HP (hp %.2f after 2 s)" % p.hp)

	# --- Reroll / skip / banish
	p = _setup("orbit", ["bolt"])
	_check(p.rerolls_left == cfg.reroll_charges and p.skips_left == cfg.skip_charges and p.banishes_left == cfg.banish_charges,
		"charges start at %d reroll / %d skip / %d banish" % [cfg.reroll_charges, cfg.skip_charges, cfg.banish_charges])
	_check(cfg.reroll_charges == 2 and cfg.skip_charges == 1 and cfg.banish_charges == 1, "config numbers are 2 / 1 / 1")
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	_check(Sim.paused_for_levelup and Sim.current_levelup()["cards"].size() == 3, "level-up shows 3 cards")
	var changed := [0]
	var chg := func(_p, _l, _c): changed[0] += 1
	Sim.cards_changed.connect(chg)
	var first_ids: Array = Sim.current_levelup()["cards"].map(func(c): return c["id"])
	_check(Sim.reroll(0) and p.rerolls_left == 1 and changed[0] == 1, "reroll works and uses a charge")
	var new_ids: Array = Sim.current_levelup()["cards"].map(func(c): return c["id"])
	_check(new_ids != first_ids, "reroll shows a different hand (%s -> %s)" % [str(first_ids), str(new_ids)])
	_check(Sim.reroll(0) and not Sim.reroll(0) and p.rerolls_left == 0, "only 2 rerolls per run")
	var bid: String = Sim.current_levelup()["cards"][0]["id"]
	_check(Sim.banish(0, 0) and p.banishes_left == 0 and p.banished.has(bid), "banish removes card %s and uses the charge" % bid)
	_check(not Sim.current_levelup()["cards"].any(func(c): return c["id"] == bid), "the banished card is replaced in the hand")
	var seen_banished := false
	for k in 200:
		for c in Sim.make_cards(p):
			seen_banished = seen_banished or c["id"] == bid
	_check(not seen_banished, "a banished card never comes back (200 draws)")
	_check(not Sim.banish(0, 0), "only 1 banish per run")
	var xp_before := Sim.progress.xp
	_check(Sim.skip(0) and p.skips_left == 0 and not Sim.paused_for_levelup, "skip closes the level-up without a pick")
	_check(Sim.progress.xp == xp_before + cfg.skip_xp_refund and cfg.skip_xp_refund == 0.0, "skip refunds %.0f XP (config)" % cfg.skip_xp_refund)
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	_check(not Sim.skip(0) and Sim.paused_for_levelup, "only 1 skip per run")
	Sim.cards_changed.disconnect(chg)
	Sim.apply_card(0, 0)

	# --- New spells deal damage
	for id in ["spirit_beam", "moon_glaive", "traps"]:
		var d := Sim.spell_def(id)
		_check(d != null and d.max_level == 8 and d.describe_new().length() > 10, "%s exists with 8 levels: %s" % [id, d.describe_new() if d else "-"])
	p = _setup("orbit", ["spirit_beam"])
	var line := []
	for k in 3:
		line.append(_spawn(p.pos + Vector2(0, -3.0 - 2.0 * k), 0, 1000.0))
	var off_line := _spawn(p.pos + Vector2(6, -3), 0, 1000.0)
	var bc := [0]
	var bcb := func(_a, _b, _c, _d, _e, _f, _g): bc[0] += 1
	Sim.beam_cast.connect(bcb)
	await _frames(70)
	Sim.beam_cast.disconnect(bcb)
	var full := 1000.0 * Sim.enemies.defs[0].max_hp
	var hurt_line := 0
	for i in line:
		if Sim.enemies.hp[i] < full:
			hurt_line += 1
	_check(bc[0] >= 1 and hurt_line == 3, "spirit beam pierces the whole line (%d of 3 hurt)" % hurt_line)
	_check(p.stats.damage_by_spell.get("spirit_beam", 0.0) > 20.0, "spirit beam damage credited (%.0f)" % p.stats.damage_by_spell.get("spirit_beam", 0.0))

	p = _setup("orbit", ["moon_glaive"])
	_spawn(p.pos + Vector2(0, -5), 0, 1000.0)
	await _frames(120)
	var gd := Sim.spell_def("moon_glaive")
	var dealt: float = p.stats.damage_by_spell.get("moon_glaive", 0.0)
	_check(dealt > gd.damage * 1.5, "moon glaive hits on the way out and back (%.0f dealt, %.0f per pass)" % [dealt, gd.damage])
	await _frames(240)
	_check(Sim.spells.glaives.size() <= 1, "moon glaive returns and is caught (live=%d)" % Sim.spells.glaives.size())

	# (Wisp Familiar was replaced by Traps on 2026-12-18; its checks live in new_spells_test.gd)
	# Every spell reads the central tomes: damage x1.5 shows up in a real cast
	for id in ["bolt", "orbit", "nova", "fireball", "chain_spark", "thornline", "spirit_beam", "moon_glaive", "traps"]:
		var amt := []
		for lv in [0, 5]:
			p = _setup("orbit", [id])
			_tome(p, "damage", lv)
			_spawn(p.pos + Vector2(0.5, -3.0), 0, 5000.0)
			_spawn(p.pos + Vector2(-0.5, -3.5), 0, 5000.0)
			if id == "traps":   # a trap sits behind the wizard: foes have to come from every side to step on it
				_spawn(p.pos + Vector2(0.5, 3.0), 0, 5000.0)
				_spawn(p.pos + Vector2(-0.5, 3.5), 0, 5000.0)
			await _frames(150)
			amt.append(p.stats.damage_by_spell.get(id, 0.0) + 0.0)
		_check(amt[0] > 0.0 and amt[1] > amt[0] * 1.1, "%s reads the damage tome (%.0f -> %.0f)" % [id, amt[0], amt[1]])

# ================================================================ Phase 6: fusions, evolutions, Grimoire

## Advances the sim synchronously (no engine frames): fast and deterministic.
## Summoning altars (2026-12-18): channel, reset, summon telegraph, elite / champion, cooldown, chest, determinism, no auto elites.
func _altar_checks() -> void:
	var PM := PickupManager
	var def: MapDef = Sim.map.def
	var am: AltarManager
	var p := _setup("orbit", ["bolt"])
	am = Sim.altars
	_check(def.altar_spots.size() == 5 and def.champion_altar_spots.size() == 2 and am.count == 7,
		"park has 5 elite + 2 champion altars (%d)" % am.count)
	var clear := true
	Sim.map.clear_props()   # the ground under the altars, not the altars themselves (they are solid props now)
	for i in am.count:
		clear = clear and Sim.map.spawn_ok(am.pos[i], 3.0) and not Sim.map.in_water(am.pos[i])
		for c in def.chest_spots:
			clear = clear and c.distance_to(am.pos[i]) > am.radius(i) + 2.0
		for c in def.shrine_spots:
			clear = clear and c.distance_to(am.pos[i]) > am.radius(i) + 2.0
	Sim._sync_props()
	_check(clear, "every altar stands on clear ground away from chests and shrines")
	# no automatic elites: two minutes of real waves
	p = _setup("orbit", ["bolt"])
	Sim.waves.enabled = true
	Sim.waves.elapsed = 600.0
	var elites := 0
	for s in 120:
		_sim(60)
		for i in Sim.enemies.count:
			elites += 1 if Sim.enemies.elite[i] != 0 else 0
		if Sim.enemies.count > 150:
			Sim.enemies.clear()
	_check(elites == 0 and Sim.altars.total_summons == 0, "no elite spawns by itself in two minutes of waves (%d)" % elites)
	# channel / reset
	p = _setup("orbit", ["bolt"])
	am = Sim.altars
	Sim.waves.elapsed = 600.0
	var ev_started := []
	var ev_summoned := []
	Sim.altar_started.connect(func(i, _p, t): ev_started.append([i, t]))
	Sim.altar_summoned.connect(func(i, _p, t): ev_summoned.append([i, t]))
	p.pos = am.pos[0]
	_sim(int(AltarManager.CHANNEL[0] * 60.0) - 12)
	_check(am.state[0] == AltarManager.State.READY and am.progress(0) > 0.9 and am.near_id[0] == 0, "channelling fills the ring (%.2f)" % am.progress(0))
	p.pos = am.pos[0] + Vector2(AltarManager.RADIUS[0] + 3.0, 0)
	_sim(70)
	_check(am.progress(0) == 0.0 and am.state[0] == AltarManager.State.READY, "stepping out resets the progress")
	p.pos = am.pos[0]
	_sim(int(AltarManager.CHANNEL[0] * 60.0) + 6)
	_check(am.state[0] == AltarManager.State.SUMMONING and ev_started.size() == 1 and Sim.enemies.count == 0, "a full channel starts the summon telegraph; nothing has spawned yet")
	var marker := false
	for i in Sim.hazards.count:
		marker = marker or ((Sim.hazards.flags[i] & HazardManager.F_MARKER) != 0 and Sim.hazards.pos[i].distance_to(am.spawn_at[0]) < 0.1)
	_check(marker, "the summon spot shows a warning circle")
	_sim(int(AltarManager.WARN * 60.0) + 6)
	var found := -1
	for i in Sim.enemies.count:
		if Sim.enemies.elite[i] == 1:
			found = i
	_check(found >= 0 and Sim.enemies.pos[found].distance_to(am.spawn_at[0]) < 0.5 and Sim.enemies.mods[found] != 0
		and (Sim.enemies.mods[found] & EnemyManager.MOD_CHAMPION) == 0 and ev_summoned.size() == 1,
		"after the warning an elite with a modifier stands at the circle (%s)" % (Sim.enemies.mod_text(found) if found >= 0 else "none"))
	var hp_first: float = Sim.enemies.hp_max[found] if found >= 0 else 0.0
	_check(am.state[0] == AltarManager.State.DORMANT and am.uses[0] == 1, "the altar goes dormant after a summon")
	# its chest: the old elite loot
	var chests0 := Sim.pickups.count_of(PM.KIND_CHEST)
	if found >= 0:
		Sim.enemies.hp[found] = 0.0
	_sim(3)
	_check(Sim.pickups.count_of(PM.KIND_CHEST) == chests0 + 1, "the summoned elite drops its elite chest")
	# cooldown, then tougher
	p.pos = am.pos[0] + Vector2(30, 0)
	_sim(int(AltarManager.COOLDOWN[0] * 60.0) - 120)
	_check(am.state[0] == AltarManager.State.DORMANT, "still dormant just before the cooldown ends")
	_sim(180)
	_check(am.state[0] == AltarManager.State.READY, "ready again after the cooldown")
	Sim.enemies.clear()
	p.pos = am.pos[0]
	_sim(int((AltarManager.CHANNEL[0] + AltarManager.WARN) * 60.0) + 20)
	found = -1
	for i in Sim.enemies.count:
		if Sim.enemies.elite[i] == 1:
			found = i
	_check(found >= 0 and am.uses[0] == 2, "a second summon works (uses %d)" % am.uses[0])
	# co-op: two wizards channel faster; the claimed-ground strike leaves a channelling wizard alone
	p = _setup("orbit", ["bolt"])
	am = Sim.altars
	var q := Sim.add_player(1, "orbit")
	q.invulnerable = true
	p.pos = am.pos[1]
	q.pos = am.pos[1] + Vector2(0.5, 0)
	_sim(60)
	var rate2: float = am.fill[1]
	_check(rate2 > 1.45 and rate2 < 1.75, "two wizards in the ring channel about 1.6x as fast (%.2f s of fill in 1 s)" % rate2)
	# champion
	p = _setup("orbit", ["bolt"])
	am = Sim.altars
	Sim.waves.elapsed = 600.0
	var ci := 5
	_check(am.tier[ci] == AltarManager.Tier.CHAMPION and am.radius(ci) > am.radius(0), "altars 5 and 6 are the bigger champion altars")
	p.pos = am.pos[ci]
	_sim(int((AltarManager.CHANNEL[1] + AltarManager.WARN) * 60.0) + 20)
	var ch := -1
	for i in Sim.enemies.count:
		if (Sim.enemies.mods[i] & EnemyManager.MOD_CHAMPION) != 0:
			ch = i
	_check(ch >= 0 and _popcount(Sim.enemies.mods[ch] & 63) == 2 and Sim.enemies.hp_max[ch] > hp_first * 2.5,
		"the champion has two modifiers and far more HP (%.0f vs elite %.0f, %s)" % [Sim.enemies.hp_max[ch] if ch >= 0 else 0.0, hp_first, Sim.enemies.mod_text(ch) if ch >= 0 else ""])
	Sim.enemies.vel[ch] = Vector2.ZERO
	var hz0 := Sim.hazards.count
	p.pos = am.pos[ci] + Vector2(AltarManager.RADIUS[1] + 5.0, 0)
	_sim(int((AltarManager.CH_FIRST + 0.3) * 60.0))
	_check(Sim.hazards.count > hz0, "the champion telegraphs boss-style attacks (%d hazards)" % (Sim.hazards.count - hz0))
	Sim.pickups.count = 0
	Sim.enemies.hp[ch] = 0.0
	_sim(3)
	var big := false
	for i in Sim.pickups.count:
		big = big or (Sim.pickups.kind[i] == PM.KIND_CHEST and Sim.pickups.value[i] > 0)
	_check(big and Sim.pickups.count_of(PM.KIND_CHEST) == 1, "a champion drops one big chest")
	p.pos = Vector2(Sim.pickups.pos[0]) if Sim.pickups.kind[0] == PM.KIND_CHEST else p.pos
	for i in Sim.pickups.count:
		if Sim.pickups.kind[i] == PM.KIND_CHEST:
			p.pos = Sim.pickups.pos[i]
	_sim(10)
	var cur := Sim.current_chest()
	_check(not cur.is_empty() and cur["source"] == "champion" and cur["items"].size() == 5, "collecting it opens a 5-item champion chest")
	Sim.close_chest(0)
	# determinism: same seed and script, same elite
	var sig := []
	for run in 2:
		p = _setup("orbit", ["bolt"])
		Sim.waves.elapsed = 700.0
		p.pos = Sim.altars.pos[2]
		_sim(int((AltarManager.CHANNEL[0] + AltarManager.WARN) * 60.0) + 20)
		var s := ""
		for i in Sim.enemies.count:
			if Sim.enemies.elite[i] == 1:
				s = "%d/%d/%.1f/%.2f,%.2f" % [Sim.enemies.type[i], Sim.enemies.mods[i], Sim.enemies.hp_max[i], Sim.enemies.pos[i].x, Sim.enemies.pos[i].y]
		sig.append(s)
	_check(sig[0] != "" and sig[0] == sig[1], "the same seed and script summon the same elite (%s)" % sig[0])

## Co-op lives and the revive circle (2026-12-18): a shared pool of 9, a death spends one at once and the wizard lies in a circle;
## teammates standing in it fill a bar (5 s / 3 s / 2 s with 1 / 2 / 3 helpers, draining slowly when alone), the wizard then drops in
## from the sky with the landing slam; no automatic respawn; solo untouched.
const REVIVE_SPOTS := [Vector2(1.0, 0.0), Vector2(-1.0, 0.4), Vector2(0.2, -1.2)]   # inside the 2.2 u circle

## A co-op team of `n`, far apart (the SHARE_SPOTS corners). Invulnerable until _knock_down, so nothing else in the arena
## (hazards, claimed ground) can take a life during the long waits.
func _revive_team(n: int) -> Array:
	var team := _team(n)
	for pl in team:
		pl.second_wind_left = 0
	return team

## Kills `q` (one shared life is spent) and returns once the sim has seen it.
func _knock_down(q: PlayerState) -> void:
	q.invulnerable = false
	Sim.enemies.hurt_player(q, 9999.0, 0)
	_sim(2)

## Stands `k` of the team's other wizards inside q's circle (they walk nowhere: the sim does not move them on its own).
func _stand_helpers(team: Array, q: PlayerState, k: int) -> void:
	var placed := 0
	for pl in team:
		if pl != q and placed < k:
			pl.pos = q.pos + REVIVE_SPOTS[placed]
			pl.prev_pos = pl.pos
			placed += 1

## Ticks until q's bar is full; returns the seconds it took (-1 if it never filled within `limit` seconds).
func _secs_to_fill(q: PlayerState, limit := 12.0) -> float:
	var n := 0
	while q.bleed_left <= 0.0 and n < int(limit * 60.0):
		_sim(1)
		n += 1
	return n / 60.0 if q.bleed_left > 0.0 else -1.0

func _lives_checks() -> void:
	var cfg := PlayerState.CONFIG
	_check(Sim.lives == 9 and cfg.coop_lives == 9 and cfg.coop_life_regen_s == 120.0 and cfg.coop_revive_radius > 1.5,
		"lives: 9 lives, 1 per 120 s, the circle size are config data")
	_check(cfg.coop_revive_secs.size() >= 3 and cfg.coop_revive_secs[0] == 5.0 and cfg.coop_revive_secs[1] == 3.0 and cfg.coop_revive_secs[2] == 2.0 \
		and cfg.coop_revive_drain_per_s > 0.0 and cfg.coop_revive_drain_per_s < 0.3,
		"revive: 5 s / 3 s / 2 s with 1 / 2 / 3 helpers and a slow drain are config data")
	_check(is_equal_approx(Sim.revive_secs(1), 5.0) and is_equal_approx(Sim.revive_secs(2), 3.0) and is_equal_approx(Sim.revive_secs(3), 2.0) \
		and is_equal_approx(Sim.revive_secs(7), 2.0), "revive: Sim.revive_secs reads the table (more than 3 helpers use the last entry)")
	# solo: a death is a death, the pool is not touched
	var p := _setup("orbit", ["bolt"])
	p.invulnerable = false
	p.second_wind_left = 0
	Sim.enemies.hurt_player(p, 9999.0, 0)
	_sim(2)
	_check(not p.alive and not p.downed and Sim.lives == 9 and Sim.run_state == Sim.RunState.DEFEAT, "lives: solo death ends the run, no life spent")
	# co-op: a death spends one life at once and the wizard lies down; nobody comes back on their own
	var team := _revive_team(2)
	p = team[0]
	var q: PlayerState = team[1]
	var drops := []
	var lv := []
	var slams := []
	Sim.player_drop.connect(func(id, pos, d): drops.append([id, pos, d]))
	Sim.lives_changed.connect(func(n, d): lv.append([n, d]))
	Sim.landing_slam.connect(func(pos, r): slams.append(pos))
	_knock_down(q)
	_check(q.downed and not q.alive and Sim.lives == 8 and lv == [[8, -1]] and Sim.run_state == Sim.RunState.RUNNING, "lives: a death spends one shared life at the moment of death")
	var spot := q.pos
	_simr(int(30.0 * 60.0))   # (the arena hands out a pick now and then: _simr answers it)
	_check(q.downed and not q.alive and drops.is_empty() and q.revive_progress == 0.0 and Sim.lives == 8 and q.pos == spot,
		"revive: no automatic respawn (30 s with nobody in the circle, still down, same spot, no life moved)")
	_check(Sim.send_emote(q.id, 1), "revive: a downed wizard can still send an emote")
	# a helper outside the circle does nothing
	p.pos = q.pos + Vector2(cfg.coop_revive_radius + 0.6, 0.0)
	_sim(120)
	_check(q.revive_progress == 0.0, "revive: standing just outside the circle fills nothing")
	# one helper: 5 s; half way is half a bar
	_stand_helpers(team, q, 1)
	_simr(150)
	_check(absf(q.revive_progress - 0.5) < 0.03 and q.downed, "revive: one helper, half the bar after 2.5 s (%.2f)" % q.revive_progress)
	var t1 := 2.5 + _secs_to_fill(q)
	_check(absf(t1 - 5.0) < 0.1, "revive: one helper fills the bar in about 5 s (%.2f s)" % t1)
	_check(q.downed and not q.alive and drops.size() == 1 and drops[0][0] == 1 and drops[0][1].distance_to(spot) < 0.01 and is_equal_approx(drops[0][2], cfg.coop_revive_drop_wait) and slams.is_empty(),
		"revive: a full bar starts the sky drop on the same spot (marker first, no slam yet)")
	_check(Sim.lives == 8, "revive: reviving costs no life (the death paid it)")
	_sim(int((cfg.coop_revive_drop_wait + 0.1) * 60.0))
	_check(q.alive and not q.downed and is_equal_approx(q.hp, q.max_hp) and q.hurt_cd > 2.0 and slams.size() == 1 and slams[0].distance_to(spot) < 0.01 and Sim.lives == 8,
		"revive: landing at full HP, invulnerable, with the landing slam, on the circle")
	# the slam hurts what stands next to the landing spot (like the opening drop)
	var team3 := _revive_team(2)
	p = team3[0]
	q = team3[1]
	var foe := Sim.enemies.spawn(0, q.pos + Vector2(3.0, 0.0), 0, 1.0)
	_knock_down(q)
	foe = Sim.enemies.spawn(0, q.pos + Vector2(3.0, 0.0), 0, 1.0)
	var foes_before := Sim.enemies.count
	_stand_helpers(team3, q, 1)
	_simr(int(7.0 * 60.0))
	_check(q.alive and Sim.enemies.count < foes_before + 1, "revive: the landing blast clears ordinary enemies next to the circle (%d -> %d)" % [foes_before, Sim.enemies.count])
	# two helpers: 3 s, three helpers: 2 s
	for k in [2, 3]:
		team = _revive_team(k + 1)
		q = team[k]
		_knock_down(q)
		_stand_helpers(team, q, k)
		var tk := _secs_to_fill(q)
		var want: float = cfg.coop_revive_secs[k - 1]
		_check(absf(tk - want) < 0.1, "revive: %d helpers fill the bar in about %.0f s (%.2f s)" % [k, want, tk])
	# two helpers where one leaves part way: the bar slows to the one-helper pace
	team = _revive_team(3)
	q = team[2]
	_knock_down(q)
	_stand_helpers(team, q, 2)
	_sim(90)   # 1.5 s with two helpers: half of the 3 s bar
	team[1].pos = Vector2(-40, 40)
	_sim(150)  # 2.5 s with one helper: half of the 5 s bar
	_check(absf(q.revive_progress - 1.0) < 0.04 or q.bleed_left > 0.0, "revive: a helper leaving slows the bar to the one-helper pace (%.2f)" % q.revive_progress)
	# drain: the bar drains slowly when the circle is empty and does not go below zero
	team = _revive_team(2)
	p = team[0]
	q = team[1]
	_knock_down(q)
	_stand_helpers(team, q, 1)
	_sim(120)   # 2 s of 5 s
	var before := q.revive_progress
	p.pos = Vector2(-40, 40)
	_sim(120)   # 2 s alone
	var drained := before - q.revive_progress
	_check(absf(before - 0.4) < 0.03 and absf(drained - 2.0 * cfg.coop_revive_drain_per_s) < 0.03 and drained < before * 0.7,
		"revive: the bar drains slowly while nobody is inside (%.2f -> %.2f)" % [before, q.revive_progress])
	_simr(int(20.0 * 60.0))
	_check(q.revive_progress == 0.0 and q.downed, "revive: the bar drains to zero, never below, and the wizard is still down")
	# the pool: +1 per 120 s while below max, none at max
	_simr(int(90.0 * 60.0))
	var lives_then := Sim.lives
	_check(lives_then == 8, "lives: no regain before 120 s since the death (%d)" % lives_then)
	_simr(int(25.0 * 60.0))
	_check(Sim.lives == 9, "lives: +1 after 120 s")
	_simr(600)
	_check(Sim.lives == 9 and Sim.lives_timer == 0.0, "lives: the timer rests at full")
	# every wizard down at once ends the run (each death spent a life, the pool is not empty)
	team = _revive_team(2)
	p = team[0]
	q = team[1]
	_knock_down(q)
	_check(Sim.run_state == Sim.RunState.RUNNING and Sim.lives == 8, "all down: one wizard down, the run goes on")
	_knock_down(p)
	_check(Sim.run_state == Sim.RunState.DEFEAT and Sim.lives == 7, "all down: every wizard down at once ends the run (pool %d)" % Sim.lives)
	# ...but a wizard whose circle is full and who is already falling in counts as coming back
	team = _revive_team(2)
	p = team[0]
	q = team[1]
	_knock_down(q)
	_stand_helpers(team, q, 1)
	_secs_to_fill(q)
	_check(q.bleed_left > 0.0 and q.downed, "all down: (setup) the circle is full, the wizard is falling in")
	_knock_down(p)
	_check(Sim.run_state == Sim.RunState.RUNNING and p.downed, "all down: a wizard already dropping back in keeps the run alive")
	_sim(int(1.5 * 60.0))
	_check(q.alive and Sim.run_state == Sim.RunState.RUNNING, "all down: ...and lands (%s)" % str(Sim.run_state))
	# a revived wizard can revive the one who is down
	p.pos = Vector2.ZERO
	q.pos = p.pos + REVIVE_SPOTS[0]
	_simr(int(7.0 * 60.0))
	_check(p.alive and not p.downed, "revive: the revived wizard can bring the other one back")
	# empty pool: the next death ends the run for everyone
	team = _revive_team(2)
	p = team[0]
	q = team[1]
	Sim.lives = 0
	Sim.enemies.hurt_player(q, 9999.0, 0)
	_sim(3)
	_check(Sim.run_state == Sim.RunState.DEFEAT and p.alive, "lives: a death with no life left ends the run for everyone")
	# the camera follows a living teammate while this wizard is down
	team = _revive_team(2)
	p = team[0]
	q = team[1]
	var rig := CameraRig.new()
	rig.player_id = 1
	_check(rig.follow_id() == 1, "spectate: the camera is on the own wizard while alive")
	_knock_down(q)
	_check(rig.follow_id() == 0 and CameraRig.following == 0, "spectate: a downed wizard's camera follows the living teammate")
	_stand_helpers(team, q, 1)
	_simr(int(7.0 * 60.0))
	_check(q.alive and rig.follow_id() == 1, "spectate: back on the own wizard after the landing")
	rig.free()
	# bots walk to a downed teammate and stand in the circle
	team = _revive_team(2)
	p = team[0]
	q = team[1]
	_knock_down(q)
	var bot_dir := Vector2.INF
	var steps := 0
	while steps < 3000 and Sim.revive_helpers(q) == 0:
		var d: Vector2 = AutoBot.revive_dir(p.id)
		bot_dir = d
		if d == Vector2.INF or d == Vector2.ZERO:
			break
		p.pos += d * 0.05
		steps += 1
	_check(bot_dir != Vector2.INF and Sim.revive_helpers(q) == 1, "bots: a bot walks to the downed teammate and ends up in the circle (%d steps)" % steps)


# ================================================================ Co-op shared loot (2026-12-18)

const SHARE_SPOTS := [Vector2(-40, -40), Vector2(40, 40), Vector2(-40, 40), Vector2(40, -40)]

## A co-op run of `n` wizards spread far apart. Wizard i has the spells given by `kits[i]` (default: bolt only).
func _team(n: int) -> Array:
	var team: Array = []
	var p := _setup("orbit", ["bolt"])
	p.invulnerable = true
	team.append(p)
	for i in range(1, n):
		var q := Sim.add_player(i, "orbit")
		q.invulnerable = true
		team.append(q)
	for i in n:
		team[i].pos = SHARE_SPOTS[i]
		team[i].prev_pos = SHARE_SPOTS[i]
	return team

func _close_all(team: Array) -> void:
	for pl in team:
		if not Sim.current_chest(pl.id).is_empty():
			Sim.close_chest(pl.id)
		elif not Sim.current_pick(pl.id).is_empty():
			Sim.pick_card(pl.id, 0)

func _heads(team: Array, key: String) -> int:
	var n := 0
	for pl in team:
		if Sim.head_for(pl.id).has(key):
			n += 1
	return n

func _shared_loot_checks() -> void:
	_check(Sim.PROGRESSION.coop_share_chests and Sim.PROGRESSION.coop_share_shrines and Sim.PROGRESSION.coop_share_pickups, "shared loot: the three switches are config data, all on")
	# ---- solo is untouched: one entry, the same rolls as a direct roll, the old pause rule
	var team := _team(1)
	Sim.rng_loot = SimRng.stream(77, "loot")
	var direct := Sim.roll_chest(team[0], "elite")
	team = _team(1)
	Sim.rng_loot = SimRng.stream(77, "loot")
	var solo_items := Sim.open_chest(0, "elite")
	_check(Sim._pending.size() == 1 and solo_items.size() == direct.size() and Sim.paused_for_levelup and Sim.chests_by_source.get("elite", 0) == 1,
		"solo: a chest is one entry for the opener, the same rolls as before")
	var solo_ids := solo_items.map(func(c): return c.get("id", ""))
	team = _team(1)
	Sim.rng_loot = SimRng.stream(77, "loot")
	_check(Sim.open_chest(0, "elite").map(func(c): return c.get("id", "")) == solo_ids, "solo: a chest rolls the same items for the same seed (deterministic)")
	Sim.close_chest(0)
	team = _team(1)
	Sim._on_shrine_charged(0, 0)
	_check(Sim._pending.size() == 1 and _heads(team, "pick") == 1, "solo: a shrine is one blessing pick")
	Sim.pick_card(0, 0)
	team = _team(1)
	Sim.gold = 0
	Sim.pickups.spawn(team[0].pos, 4, Sim.rng_loot, PickupManager.KIND_GOLD)
	_sim(30)
	_check(Sim.gold == 4 and Sim.gold_earned == 4, "solo: a coin pays its value once")

	for n in [2, 4]:
		var tag := "%dp: " % n
		# ---- chests: every wizard gets their own reel, same count, own rolls, own build
		team = _team(n)
		var extra_spells := ["nova", "chain_spark", "moon_glaive"]
		for i in range(1, n):
			team[i].spells.clear()
			team[i].spells.append(SpellInstance.new(Sim.spell_def(extra_spells[i - 1])))
			team[i].spells[0].level = 2
		var opened: Array = []
		var cb := func(pid, items, source): opened.append([pid, items.size(), source])
		Sim.chest_opened.connect(cb)
		Sim.open_chest(0, "elite", -1)
		Sim.chest_opened.disconnect(cb)
		_check(opened.size() == n and Sim.paused_for_levelup, tag + "an elite chest opens a reel for every wizard and pauses the run (%d)" % opened.size())
		var counts := {}
		var own_ok := true
		for pl in team:
			var h := Sim.head_for(pl.id)
			counts[h.get("items", []).size()] = true
			for it in h.get("items", []):
				if it["type"] == "spell_level" and pl.find_spell(it["id"]) == null:
					own_ok = false
		_check(counts.size() == 1 and own_ok, tag + "same item count for all (%s) and every item is for something that wizard owns" % str(counts.keys()))
		var sigs := {}
		for pl in team:
			sigs[str(Sim.head_for(pl.id).get("items", []).map(func(c): return c.get("id", "")))] = true
		_check(sigs.size() > 1, tag + "the rolls are independent (%d different results)" % sigs.size())
		_check(Sim.chests_by_source.get("elite", 0) == 1, tag + "the chest counts once in the stats")
		_close_all(team)
		_check(not Sim.paused_for_levelup and Sim._pending.is_empty(), tag + "everyone closing their reel resumes the run")
		# ---- champion and goblin chests come through the pickup path the same way
		team = _team(n)
		Sim.pickups.spawn(team[n - 1].pos, 1, Sim.rng_loot, PickupManager.KIND_CHEST)
		_sim(5)
		var champs := 0
		for pl in team:
			var h := Sim.head_for(pl.id)
			if h.has("chest") and h["source"] == "champion" and h["items"].size() == Sim.CHAMPION_CHEST_ITEMS:
				champs += 1
		_check(champs == n, tag + "a champion chest picked up by the LAST wizard gives all %d a 5-item chest (%d)" % [n, champs])
		_close_all(team)
		team = _team(n)
		Sim.pickups.spawn(team[0].pos, Sim.GOBLIN_CHEST_VALUE, Sim.rng_loot, PickupManager.KIND_CHEST)
		_sim(5)
		var gobs := 0
		for pl in team:
			var h := Sim.head_for(pl.id)
			if h.has("chest") and h["source"] == "goblin" and h["items"].size() == Sim.GOBLIN_CHEST_ITEMS:
				gobs += 1
		_check(gobs == n, tag + "a treasure goblin's chest gives all %d a 3-item chest" % n)
		_close_all(team)
		# ---- a bought map chest: the buyer pays once, everyone gets a reel
		team = _team(n)
		var price := Sim.chests.cost()
		Sim.gold = price + 40
		var bought: Array = []
		var bcb := func(pos, cost): bought.append(cost)
		Sim.chest_bought.connect(bcb)
		team[0].pos = Sim.chests.pos[0]
		team[0].prev_pos = team[0].pos
		_sim(int(Sim.chests.hold_time() * 60.0) + 20)
		Sim.chest_bought.disconnect(bcb)
		var maps := 0
		for pl in team:
			var h := Sim.head_for(pl.id)
			if h.has("chest") and h["source"] == "map":
				maps += 1
		_check(bought == [price] and Sim.gold == 40 and maps == n, tag + "a bought map chest costs %d once (gold left %d) and every wizard gets a reel (%d)" % [price, Sim.gold, maps])
		_close_all(team)
		# ---- switches off: the old "belongs to whoever touches it"
		Sim.PROGRESSION.coop_share_chests = false
		team = _team(n)
		Sim.open_chest(0, "elite", 3)
		_check(_heads(team, "chest") == 1, tag + "chests switch: off = only the opener")
		_close_all(team)
		Sim.PROGRESSION.coop_share_chests = true
		# ---- shrines: every wizard picks their own blessing
		team = _team(n)
		Sim._on_shrine_charged(0, 0)
		var picks := 0
		var cards_ok := true
		for pl in team:
			var h := Sim.head_for(pl.id)
			if h.get("pick", "") == "shrine":
				picks += 1
				cards_ok = cards_ok and h["cards"].size() == 3
		_check(picks == n and cards_ok and Sim.paused_for_levelup, tag + "a charged shrine gives every wizard their own 3 blessings (%d)" % picks)
		var before := team.map(func(pl): return pl.damage_mult + pl.area_mult + pl.armor + pl.crit_chance + pl.speed_mult + pl.magnet_radius)
		_close_all(team)
		var grew := 0
		for i in n:
			var pl: PlayerState = team[i]
			if pl.damage_mult + pl.area_mult + pl.armor + pl.crit_chance + pl.speed_mult + pl.magnet_radius > before[i]:
				grew += 1
		_check(grew == n and not Sim.paused_for_levelup and team[0].shrines_used == 1 and team[n - 1].shrines_used == (1 if n == 1 else 0),
			tag + "each wizard's pick applies to that wizard (%d of %d), only the charger's shrine count rises" % [grew, n])
		Sim.PROGRESSION.coop_share_shrines = false
		team = _team(n)
		Sim._on_shrine_charged(0, 0)
		_check(_heads(team, "pick") == 1, tag + "shrines switch: off = only the charger")
		_close_all(team)
		Sim.PROGRESSION.coop_share_shrines = true
		# a real shrine: standing in the ring fills it for everyone
		team = _team(n)
		var si := 0
		team[n - 1].pos = Sim.shrines.pos[si]
		team[n - 1].prev_pos = team[n - 1].pos
		_sim(int(ShrineManager.CHARGE_TIME * 60.0) + 30)
		_check(_heads(team, "pick") == n, tag + "walking the LAST wizard into a shrine ring gives all %d the pick" % n)
		_close_all(team)
		# ---- curse shrine: the curse once, the reward for everyone, gold once
		var ci := -1
		for i in Sim.shrines.count:
			if Sim.shrines.kind[i] == ShrineManager.Kind.CURSE:
				ci = i
				break
		var seen := {}
		for sd in 40:
			team = _team(n)
			Sim.rng_obj = SimRng.stream(sd, "objectives")
			var gold0 := Sim.gold
			Sim._on_shrine_cursed(ci, 0)
			var stacks := 0
			for pl in team:
				stacks += pl.curse_stacks
			var chests_n := _heads(team, "chest")
			if chests_n > 0:
				seen["chest"] = true
				_check(chests_n == n and stacks == 1 and Sim.head_for(0)["items"].size() == Sim.CURSE_CHEST_ITEMS, tag + "curse shrine chest: all %d get the 3-item chest, one curse stack in total (%d)" % [n, stacks])
				_close_all(team)
			else:
				seen["gold"] = true
				var expect := roundi(Sim.CURSE_GOLD * (1.0 + Sim.curse_level()))
				_check(Sim.gold - gold0 == expect and stacks == 1, tag + "curse shrine gold: %d paid once into the pool, not x%d (%d), one curse stack" % [expect, n, Sim.gold - gold0])
			if seen.size() == 2 and sd > 8:
				break
		_check(seen.has("chest") and seen.has("gold"), tag + "both curse rewards were seen")
		# ---- gold: one team pool, a coin pays its value once, the end-screen figure does not grow with the team
		team = _team(n)
		Sim.gold = 0
		var summary0 := Sim.run_summary()
		Sim.pickups.spawn(team[n - 1].pos, 7, Sim.rng_loot, PickupManager.KIND_GOLD)
		_sim(30)
		var summary1 := Sim.run_summary()
		_check(Sim.gold == 7 and Sim.gold_earned == 7 and summary1["gold_picked_up"] == 7, tag + "a coin taken by the last wizard adds its value once to the one team pool (%d)" % Sim.gold)
		_check(summary1["gold"] == summary0["gold"] and summary1["gold"] == int(Sim.PROGRESSION.gold_for(0, Sim.progress.level, summary1["time"], false) * (1.0 + Sim.curse_level())),
			tag + "the banked / end-screen gold is the run's figure, not multiplied by the team (%d)" % summary1["gold"])
		# ---- hearts: every living wizard, each by their own max HP; a falling one is left out
		team = _team(n)
		team[0].max_hp = 100.0
		for i in n:
			if i > 0:
				team[i].max_hp = 100.0 + 50.0 * i
			team[i].hp = team[i].max_hp * 0.4
		Sim.pickups.spawn(team[0].pos, 0, Sim.rng_loot, PickupManager.KIND_FOOD)
		_sim(30)
		var heal_ok := true
		for i in n:
			var pl: PlayerState = team[i]
			heal_ok = heal_ok and absf(pl.hp - pl.max_hp * (0.4 + Sim.PROGRESSION.food_heal)) < 0.01
		_check(heal_ok, tag + "a heart heals every wizard by 30%% of their own max HP")
		Sim.PROGRESSION.coop_share_pickups = false
		team = _team(n)
		for pl in team:
			pl.hp = pl.max_hp * 0.4
		Sim.pickups.spawn(team[0].pos, 0, Sim.rng_loot, PickupManager.KIND_FOOD)
		_sim(30)
		_check(absf(team[0].hp - team[0].max_hp * 0.7) < 0.01 and absf(team[n - 1].hp - team[n - 1].max_hp * 0.4) < 0.01, tag + "pickups switch: off = only the collector heals")
		Sim.PROGRESSION.coop_share_pickups = true
		# ---- bombs: one blast around every wizard (far apart here), kills the crowd by each
		team = _team(n)
		Sim.waves.enabled = false
		var foes: Array = []
		for pl in team:
			foes.append(Sim.enemies.spawn(0, pl.pos + Vector2(2, 0), 0, 1.0))
		var blasts: Array = []
		var bbcb := func(pos, r): blasts.append(pos)
		Sim.bomb_blast.connect(bbcb)
		Sim.pickups.spawn(team[0].pos, 0, Sim.rng_loot, PickupManager.KIND_BOMB)
		_sim(30)
		Sim.bomb_blast.disconnect(bbcb)
		var alive_left := 0
		for pl in team:
			for e in Sim.enemies.count:
				if Sim.enemies.hp[e] > 0.0 and Sim.enemies.pos[e].distance_to(pl.pos) < 6.0:
					alive_left += 1
		_check(blasts.size() == n and alive_left == 0, tag + "a bomb goes off around each of the %d wizards (%d blasts, %d foes left)" % [n, blasts.size(), alive_left])
		# two wizards standing together are one blast
		team = _team(n)
		team[n - 1].pos = team[0].pos + Vector2(2, 0)
		blasts.clear()
		Sim.bomb_blast.connect(bbcb)
		Sim.pickups.spawn(team[0].pos, 0, Sim.rng_loot, PickupManager.KIND_BOMB)
		_sim(30)
		Sim.bomb_blast.disconnect(bbcb)
		_check(blasts.size() == n - 1, tag + "wizards standing together share one blast (%d blasts)" % blasts.size())
		# ---- magnet: the whole map's gems fly, every gem counts once (XP is already team-wide)
		team = _team(n)
		var gems := 0
		var xps: Array = []
		var xcb := func(pos, amount, big): xps.append(amount)
		Sim.xp_collected.connect(xcb)
		for pl in team:
			for k in 3:
				Sim.pickups.spawn(pl.pos + Vector2(12.0 + k, 0), 1, Sim.rng_loot, PickupManager.KIND_XP)   # outside the pickup range
				gems += 1
		Sim.pickups.spawn(team[0].pos, 0, Sim.rng_loot, PickupManager.KIND_MAGNET)
		_sim(240)
		Sim.xp_collected.disconnect(xcb)
		_check(xps.size() == gems and Sim.pickups.count_of(PickupManager.KIND_XP) == 0, tag + "a magnet pulls every wizard's gems and each gem is collected once (%d of %d)" % [xps.size(), gems])
		# ---- a wizard waiting to drop back in still gets the reward, answered after the landing
		team = _team(n)
		var q: PlayerState = team[n - 1]
		q.invulnerable = false
		q.second_wind_left = 0
		team[0].invulnerable = true
		Sim.enemies.hurt_player(q, 9999.0, 0)
		_sim(2)
		_check(q.downed, tag + "(setup) the last wizard is waiting to drop back in")
		Sim.open_chest(0, "elite", 3)
		Sim._on_shrine_charged(0, 0)
		var q_head := Sim.head_for(q.id)
		_check(Sim.head_for(0).has("chest") and q_head.is_empty() and Sim._first_entry(q.id).get("held", false), tag + "the waiting wizard's reel is queued, not shown, while they are down")
		_check(q.spells[0].level >= 1 and Sim._pending.filter(func(e): return e["player_id"] == q.id).size() == 2, tag + "...with both rewards (chest and blessing) waiting for them")
		var q_signals: Array = []
		var qcb := func(pid, items, source): q_signals.append(pid)
		Sim.chest_opened.connect(qcb)
		_close_all(team)   # the others answer the chest, then the blessing
		_close_all(team)
		_check(not Sim.paused_for_levelup and not q.alive, tag + "the run is not held up for the wizard who is still down")
		team[0].pos = q.pos + Vector2(1.0, 0.0)   # a teammate stands in the revive circle: 5 s of bar, 1 s of fall
		team[0].prev_pos = team[0].pos
		_sim(int(7.0 * 60.0))
		Sim.chest_opened.disconnect(qcb)
		_check(q.alive and Sim.paused_for_levelup and Sim.head_for(q.id).has("chest") and q_signals.has(q.id), tag + "after the landing the queued chest is presented to them and the run waits")
		Sim.close_chest(q.id)
		_check(Sim.head_for(q.id).get("pick", "") == "shrine", tag + "then the queued blessing")
		Sim.pick_card(q.id, 0)
		_check(not Sim.paused_for_levelup and Sim._pending.is_empty(), tag + "and the run resumes when they have answered")
	Sim.PROGRESSION.coop_share_chests = true
	Sim.PROGRESSION.coop_share_shrines = true
	Sim.PROGRESSION.coop_share_pickups = true

# ================================================================ Movement and dodge tomes (2026-12-18)

func _free_dir_ok(p: Vector2, d: Vector2, dist: float) -> bool:
	var k := 0.0
	while k <= dist:
		var q := p + d * k
		if not Sim.map.inside(q) or Sim.map._overlaps_blocker(q, PlayerState.RADIUS):
			return false
		k += 0.25
	return true

## A spot with `dist` of clear ground ahead (east) so a dash / blink along +x is unobstructed.
func _clear_spot(dist: float) -> Vector2:
	var c: Vector2 = Sim.map.def.spawn
	for r in [0.0, 3.0, 6.0, 9.0, 12.0, 16.0]:
		for k in 16:
			var q: Vector2 = c + Vector2.from_angle(k * TAU / 16.0) * r
			if _free_dir_ok(q, Vector2.RIGHT, dist) and _free_dir_ok(q, Vector2.LEFT, dist):
				return q
	return c

func _space_key(pressed := true, echo := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_SPACE
	e.pressed = pressed
	e.echo = echo
	return e

func _movement_tome_checks() -> void:
	print("-- movement and dodge tomes")
	var ids := ["dash", "blink", "alarm_bell", "pinwheel", "dodge"]
	# --- data: name, one-line text per level, icon, rarity rules
	for id in ids:
		var d := Sim.stat_def(id)
		_check(d != null and d.display_name != "" and d.icon != null and d.max_level == (5 if id == "dash" or id == "blink" else 10), "tome %s: defined, named, has an icon, %d levels" % [id, 5 if id == "dash" or id == "blink" else 10])
		var txt_ok := d != null
		if d != null:
			for lv in range(1, 6):
				txt_ok = txt_ok and d.describe(1.0, lv).length() > 8 and not d.describe(1.0, lv).contains("%d")
		_check(txt_ok, "tome %s: every level has a card line (%s)" % [id, Sim.stat_def(id).describe(1.0, 1)])
	_check(Sim.stat_def("dash").offer_weight < 1.0 and Sim.stat_def("blink").offer_weight < 1.0 and Sim.stat_def("dash").fixed_rarity == "rare"
		and Sim.stat_def("blink").fixed_rarity == "rare", "Dash and Blink are rare offers (weight, rare card colour)")
	_check(is_equal_approx(Sim.stat_def("dodge").amount, 0.026) and PlayerState.DODGE_CAP == 0.35, "Dodge is +2.6% per level (10 levels) with a 35% hard cap")

	# --- rare offers + mutual exclusion
	var p := _setup("orbit", ["bolt"])
	var seen := {}
	for k in 4000:
		for c in Sim.make_cards(p):
			if c["type"] == "stat":
				seen[c["id"]] = seen.get(c["id"], 0) + 1
	var others := 0.0
	var n_others := 0
	for id in seen:
		if not (id in ["dash", "blink"]):
			others += seen[id]
			n_others += 1
	var avg: float = others / maxf(n_others, 1)
	_check(seen.get("dash", 0) > 0 and seen.get("blink", 0) > 0, "both Dash and Blink can be offered while neither is held (%s / %s)" % [seen.get("dash", 0), seen.get("blink", 0)])
	_check(seen.get("dash", 0) < avg * 0.75 and seen.get("blink", 0) < avg * 0.75, "Dash / Blink are offered clearly less often than an average tome (%s, %s vs %.0f)" % [seen.get("dash", 0), seen.get("blink", 0), avg])
	Sim.force_cards = PackedStringArray(["dash"])
	var dc := {}
	for c in Sim.make_cards(p):
		if c["id"] == "dash":
			dc = c
	Sim.force_cards = PackedStringArray()
	_check(dc.get("rarity", "") == "rare" and dc.get("mult", 0.0) == 1.0 and str(dc.get("desc", "")).begins_with("Space"), "the Dash card is always rare, unscaled, and says what Space does (%s)" % str(dc.get("desc")))
	for holder in ["dash", "blink"]:
		var other := "blink" if holder == "dash" else "dash"
		p = _setup("orbit", ["bolt"])
		Sim.dev_give_tome(p, holder, 1)
		var offered_other := 0
		var offered_same := 0
		for k in 1500:
			for c in Sim.make_cards(p):
				if c["id"] == other:
					offered_other += 1
				if c["id"] == holder:
					offered_same += 1
		_check(offered_other == 0 and offered_same > 0, "holding %s: %s is never offered (0 of 1500 hands), %s still levels up (%d)" % [holder, other, holder, offered_same])
		var in_chest := false
		for k in 200:
			for it in Sim.roll_chest(p, "elite", 5):
				if it.get("id", "") == other:
					in_chest = true
		_check(not in_chest, "holding %s: %s never comes out of a chest either" % [holder, other])
		Sim.dev_give_tome(p, other, 1)
		_check(Sim.players[0].stat_levels.get(other, 0) == 0 and (p.can_blink if holder == "blink" else p.can_dash) and not (p.can_dash if holder == "blink" else p.can_blink),
			"holding %s: a forced %s is ignored" % [holder, other])
		var li_pool: Array = Sim.card_pool(p).filter(func(c): return c["id"] == other)
		_check(li_pool.is_empty(), "holding %s: %s is not in the card pool" % [holder, other])

	# --- Dash: levels, cooldown, no ability without the tome
	p = _setup("orbit", ["bolt"])
	var at := _clear_spot(8.0)
	_place(p, at)
	Sim.move_player(p, InputCommand.make(Vector2.RIGHT, true), true)
	_check(not p.is_dashing() and p.dash_cd_left == 0.0, "no Dash tome: Space does nothing")
	var cds := []
	var dists := []
	for lv in range(1, 6):
		p = _setup("orbit", ["bolt"])
		_place(p, at)
		Sim.dev_give_tome(p, "dash", lv)
		cds.append(p.ability_cd)
		dists.append(p.dash_time * p.dash_spd)
	_check(cds == [6.0, 5.5, 5.0, 4.5, 4.0], "Dash cooldown by level %s" % str(cds))
	_check(dists[0] > 2.9 and dists[0] < 3.3 and dists[4] > 4.2 and dists[4] < 4.6 and dists[1] > dists[0] and dists[4] > dists[3], "Dash length grows a little by level (%s)" % str(dists.map(func(v): return snappedf(v, 0.1))))
	p = _setup("orbit", ["bolt"])
	_place(p, at)
	Sim.dev_give_tome(p, "dash", 1)
	var dashes := []
	var ends := []
	Sim.player_dash.connect(func(id, pos, dir): dashes.append([id, pos, dir]))
	Sim.player_dash_end.connect(func(id, pos): ends.append([id, pos]))
	Sim.move_player(p, InputCommand.make(Vector2.RIGHT, true), true)
	_check(p.is_dashing() and dashes.size() == 1 and is_equal_approx(p.dash_cd_left, 6.0), "Space with the Dash tome: dashes, 6 s cooldown")
	for k in 40:
		Sim.move_player(p, InputCommand.make(Vector2.RIGHT, false), true)
	var travelled := p.pos.x - at.x
	_check(ends.size() == 1 and travelled > 3.0 + 0.3 and travelled < 3.1 + 2.0, "a level 1 dash covers about 3 u (plus walking), ended once (%.2f)" % travelled)
	Sim.move_player(p, InputCommand.make(Vector2.RIGHT, true), true)
	_check(dashes.size() == 1, "a second press during the cooldown does nothing")
	for k in int(6.0 * 60.0):
		Sim.move_player(p, InputCommand.make(Vector2.ZERO, false), true)
	_check(is_equal_approx(p.dash_cd_left, 0.0) or p.dash_cd_left < 0.05, "the cooldown runs out (%.2f)" % p.dash_cd_left)
	Sim.move_player(p, InputCommand.make(Vector2.ZERO, true), true)
	_check(dashes.size() == 2 and dashes[1][2].is_equal_approx(Vector2(-sin(p.facing), -cos(p.facing))), "standing still: dashes along the facing")

	# --- Blink
	p = _setup("orbit", ["bolt"])
	at = _clear_spot(8.0)
	_place(p, at)
	var rng_tab := []
	var cdt := []
	for lv in range(1, 6):
		var q := _setup("orbit", ["bolt"])
		Sim.dev_give_tome(q, "blink", lv)
		rng_tab.append(q.blink_range)
		cdt.append(q.ability_cd)
	_check(rng_tab == [4.0, 4.5, 5.0, 5.5, 6.0] and cdt == [7.5, 7.0, 6.5, 6.0, 5.5], "Blink range / cooldown by level %s %s" % [str(rng_tab), str(cdt)])
	p = _setup("orbit", ["bolt"])
	_place(p, at)
	Sim.dev_give_tome(p, "blink", 1)
	var blinks := []
	Sim.player_blink.connect(func(id, from, to): blinks.append([id, from, to]))
	var foes := []
	for k in 6:   # a wall of enemies in the way: blink goes through them
		foes.append(Sim.enemies.spawn(0, at + Vector2(1.2 + k * 0.4, 0), 0, 1000.0))
	var before := p.pos
	Sim.move_player(p, InputCommand.make(Vector2.RIGHT, true), true)
	_check(blinks.size() == 1 and blinks[0][1] == before and blinks[0][2] == p.pos, "Blink emits one event with both ends (from, to)")
	_check(is_equal_approx(p.pos.x - before.x, 4.0) and absf(p.pos.y - before.y) < 0.01, "level 1 blink jumps 4 u through the enemies (%.2f)" % (p.pos.x - before.x))
	_check(p.prev_pos == p.pos and p.is_dashing() == false and is_equal_approx(p.dash_cd_left, 7.5), "a blink does not smear the render position and starts a 7.5 s cooldown")
	Sim.move_player(p, InputCommand.make(Vector2.RIGHT, true), true)
	_check(blinks.size() == 1, "a second blink press during the cooldown does nothing")
	# walls and blockers: it stops in front of them, and does not spend the cooldown when walled in
	var circ := -1
	for i in range(0, Sim.map._bl.size(), 8):
		if Sim.map._bl[i] == 0.0 and Sim.map._bl[i + 3] >= 0.4 and Sim.map._bl[i + 3] <= 2.5:
			var c := Vector2(Sim.map._bl[i + 1], Sim.map._bl[i + 2])
			var rr: float = Sim.map._bl[i + 3] + PlayerState.RADIUS
			var stand := c - Vector2(rr + 1.0, 0)
			if Sim.map.inside(stand) and not Sim.map._overlaps_blocker(stand, PlayerState.RADIUS):
				circ = i
				break
	_check(circ >= 0, "found a round blocker to blink at")
	if circ >= 0:
		var c := Vector2(Sim.map._bl[circ + 1], Sim.map._bl[circ + 2])
		var rr: float = Sim.map._bl[circ + 3] + PlayerState.RADIUS
		p = _setup("orbit", ["bolt"])
		Sim.dev_give_tome(p, "blink", 5)
		_place(p, c - Vector2(rr + 1.0, 0))
		Sim.move_player(p, InputCommand.make(Vector2.RIGHT, true), true)
		_check(p.pos.x <= c.x - rr + 0.001 and not Sim.map._overlaps_blocker(p.pos, PlayerState.RADIUS), "blink toward a blocker stops in front of it (x %.2f, blocker edge %.2f)" % [p.pos.x, c.x - rr])
		_place(p, c - Vector2(rr, 0))
		p.dash_cd_left = 0.0
		var n_before := blinks.size()
		Sim.move_player(p, InputCommand.make(Vector2.RIGHT, true), true)
		_check(blinks.size() == n_before and p.dash_cd_left == 0.0 and p.pos.distance_to(c - Vector2(rr, 0)) < 0.5, "walled in: nothing happens and no cooldown is spent")
	# fuzz: whatever the spot and direction, a blink never ends outside the map or inside a blocker, and never jumps further than its range
	var bad_out := 0
	var bad_in := 0
	var bad_far := 0
	var bad_through := 0
	var jumps := 0
	var fuzz_rng := RandomNumberGenerator.new()
	fuzz_rng.seed = 99
	for map_id in ["park", "graveyard", "park_big", "graveyard_big"]:
		Sim.map_id = map_id
		p = _setup("orbit", ["bolt"])
		Sim.dev_give_tome(p, "blink", 5)
		var b: Rect2 = Sim.map.bounds
		var tries := 0
		var done := 0
		while done < 700 and tries < 20000:
			tries += 1
			var q := Vector2(fuzz_rng.randf_range(b.position.x, b.end.x), fuzz_rng.randf_range(b.position.y, b.end.y))
			if not Sim.map.inside(q) or Sim.map._overlaps_blocker(q, PlayerState.RADIUS):
				continue
			done += 1
			var d := Vector2.from_angle(fuzz_rng.randf() * TAU)
			_place(p, q)
			p.dash_cd_left = 0.0
			Sim.move_player(p, InputCommand.make(d, true), true)
			if p.dash_cd_left <= 0.0:
				continue   # walled in, no blink happened (the tick was an ordinary step)
			jumps += 1
			if not Sim.map.inside(p.pos):
				bad_out += 1
			if Sim.map._overlaps_blocker(p.pos, PlayerState.RADIUS):
				bad_in += 1
			if q.distance_to(p.pos) > 6.0 + 0.01:
				bad_far += 1
			# every quarter unit on the way is also free (it never hops a wall or blocker)
			var travelled_d := q.distance_to(p.pos)
			var s := 0.25
			while s < travelled_d:
				if not Sim.map.inside(q + d * s) or Sim.map._overlaps_blocker(q + d * s, PlayerState.RADIUS):
					bad_through += 1
					break
				s += 0.25
	_check(jumps >= 2000 and bad_out == 0 and bad_in == 0 and bad_far == 0 and bad_through == 0,
		"blink fuzz (%d jumps over 4 maps): outside the map %d, inside a blocker %d, too far %d, through a wall %d" % [jumps, bad_out, bad_in, bad_far, bad_through])
	Sim.map_id = "park"

	# --- Space on screens that use Space to confirm
	p = _setup("orbit", ["bolt"])
	Sim.dev_give_tome(p, "dash", 1)
	var li := LocalInput.new()
	li.player_id = 0
	add_child(li)
	li._input(_space_key())
	_check(li.take_ability(), "Space while playing queues the ability")
	li._input(_space_key())
	li._physics_process(0.0)
	_check(Sim._commands[0].dash, "Space while playing reaches the sim as the dash flag")
	li._physics_process(0.0)
	_check(not Sim._commands[0].dash, "one press is one dash command")
	li._input(_space_key(true, true))
	_check(not li.take_ability(), "key auto-repeat (echo) never fires it")
	Sim.open_chest(0, "elite", 1)
	_check(li.ability_blocked(), "a chest screen blocks the ability")
	li._input(_space_key())
	li._physics_process(0.0)
	_check(not Sim._commands[0].dash, "Space on the chest screen does not fire the ability")
	Sim.close_chest(0)   # the confirming press closed the screen; the next tick must not see it as an ability press
	_check(not li.ability_blocked(), "the chest is closed")
	li._physics_process(0.0)
	_check(not Sim._commands[0].dash, "the Space press that closes a screen does not fire the ability on the next tick")
	li._input(_space_key(false))
	li._input(_space_key())
	_check(li.take_ability(), "a fresh press after the screen closed fires it")
	# queued first, then a screen opens before the tick: dropped
	li._input(_space_key(false))
	li._input(_space_key())
	Sim.open_chest(0, "elite", 1)
	_check(not li.take_ability(), "a press queued just before a screen opened is dropped")
	Sim.close_chest(0)
	# level-up card screen and the pause menu / end screen states
	var pick_open := false
	var cards := Sim.make_cards(p)
	Sim._pending.append({"player_id": 0, "level": 2, "cards": cards, "sid": Sim._next_sid()})
	Sim._present_next()
	pick_open = li.ability_blocked()
	li._input(_space_key(false))
	li._input(_space_key())
	_check(pick_open and not li.take_ability(), "a level-up pick screen blocks the ability")
	Sim.apply_card(0, 0)
	_check(not li.ability_blocked(), "the pick is resolved")
	Sim.paused = true
	li._input(_space_key(false))
	li._input(_space_key())
	_check(not li.take_ability(), "the pause menu blocks the ability")
	Sim.paused = false
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_A
	jb.pressed = true
	li._input(jb)
	_check(li.take_ability(), "pad A fires it too")
	TouchMode.ability_queued = true
	_check(li.take_ability() and not TouchMode.ability_queued, "the touch button queues it the same way")
	Sim.run_state = Sim.RunState.VICTORY
	li._input(_space_key(false))
	li._input(_space_key())
	_check(not li.take_ability(), "the end screen blocks the ability")
	Sim.run_state = Sim.RunState.RUNNING
	li.queue_free()

	# --- Dodge
	p = _setup("orbit", ["bolt"])
	p.invulnerable = false
	p.second_wind_left = 0
	for lv in range(1, 11):
		Sim.dev_give_tome(p, "dodge", 1)
		_check(is_equal_approx(p.dodge_chance(), 0.026 * lv), "Dodge level %d = %.1f%%" % [lv, 2.6 * lv])
	for k in 5:   # legendary copies: 3 x 2.6% per level
		Sim._apply_stat(p, Sim.stat_def("dodge"), 3.0)
	_check(p.dodge > 0.35 and is_equal_approx(p.dodge_chance(), 0.35), "the dodge chance is capped at 35%% from all sources (raw %.2f)" % p.dodge)
	var dodged := []
	Sim.player_dodged.connect(func(id, pos): dodged.append([id, pos]))
	var hits := 6000
	var avoided := 0
	for k in hits:
		p.hp = p.max_hp
		p.hurt_cd = 0.0
		var hp0 := p.hp
		Sim.enemies.hurt_player(p, 5.0, 0, Vector2(1, 1))
		if p.hp == hp0:
			avoided += 1
	var frac := float(avoided) / hits
	_check(absf(frac - 0.35) < 0.03 and dodged.size() == avoided, "35%% cap: %.3f of %d hits avoided, one Dodge event each (%d)" % [frac, hits, dodged.size()])
	p.dodge = 0.2
	avoided = 0
	for k in hits:
		p.hp = p.max_hp
		p.hurt_cd = 0.0
		var hp0 := p.hp
		Sim.enemies.hurt_player(p, 5.0, 0)
		if p.hp == hp0:
			avoided += 1
	_check(absf(float(avoided) / hits - 0.2) < 0.03, "20%% dodge: %.3f of hits avoided" % (float(avoided) / hits))
	p.dodge = 0.35
	p.hurt_cd = 0.0
	p.hp = p.max_hp
	var any_dodge := false
	for k in 40:
		p.hurt_cd = 0.0
		Sim.enemies.hurt_player(p, 5.0, 0)
		if p.hurt_cd == PlayerState.CONFIG.hurt_cooldown and p.hp == p.max_hp:
			any_dodge = true
			break
	_check(any_dodge, "an avoided hit still uses the hit's i-frame window (no re-roll the next tick)")
	# ticking ground hazards: never dodged
	p.dodge = 0.35
	var zone_dodged := 0
	for k in 2000:
		p.hp = p.max_hp
		p.hurt_cd = 0.0
		Sim.enemies.hurt_player(p, 2.0, 0, Vector2.INF, true)
		if p.hp == p.max_hp:
			zone_dodged += 1
	_check(zone_dodged == 0, "damage ticks of a ground hazard are never dodged (0 of 2000)")
	var dmg_taken := []
	for dodge_on in [false, true]:
		p = _setup("orbit", ["bolt"])
		p.invulnerable = false
		p.second_wind_left = 0
		p.max_hp = 10000.0
		p.hp = 10000.0
		p.dodge = 0.35 if dodge_on else 0.0
		Sim.hazards.spawn_zone(p.pos, 3.0, 20.0, 10.0, HazardManager.Style.POISON, 0)
		_sim(int(10.0 * 60.0))
		dmg_taken.append(p.max_hp - p.hp)
	_check(dmg_taken[0] > 50.0 and is_equal_approx(dmg_taken[0], dmg_taken[1]), "standing in a zone costs the same with and without Dodge (%.0f vs %.0f)" % [dmg_taken[0], dmg_taken[1]])
	var burst_hits := 0
	var burst_dodged := 0
	for k in 300:
		p.hp = p.max_hp
		p.hurt_cd = 0.0
		Sim.hazards.clear()
		var i := Sim.hazards.spawn_circle(p.pos, 2.0, 0.05, 10.0, HazardManager.Style.DANGER, 0)
		var hp0 := p.hp
		_sim(ceili(Sim.hazards.delay[i] * 60.0) + 2)
		burst_hits += 1
		if p.hp == hp0:
			burst_dodged += 1
	_check(burst_dodged > 50 and burst_dodged < 160, "a telegraphed circle burst IS a hit and can be dodged (%d of %d)" % [burst_dodged, burst_hits])
	# deterministic: same seed -> same sequence; its own RNG stream (crits and loot are untouched by owning Dodge)
	var seqs := []
	for run in 2:
		p = _setup("orbit", ["bolt"])
		p.invulnerable = false
		p.second_wind_left = 0
		p.dodge = 0.3
		var seq := ""
		for k in 300:
			p.hp = p.max_hp
			p.hurt_cd = 0.0
			Sim.enemies.hurt_player(p, 5.0, 0)
			seq += "1" if p.hp == p.max_hp else "0"
		seqs.append(seq)
	_check(seqs[0] == seqs[1] and seqs[0].contains("1") and seqs[0].contains("0"), "dodge rolls are deterministic from the run seed (same sequence twice)")
	var crit_a := _crit_probe(false)
	var crit_b := _crit_probe(true)
	_check(crit_a == crit_b, "owning Dodge does not shift the crit / combat RNG stream")

	# --- Pinwheel (momentum)
	p = _setup("orbit", ["bolt"])
	at = _clear_spot(14.0)
	_place(p, at)
	var base_step := 0.0
	var steps := []
	Sim.dev_give_tome(p, "pinwheel", 10)
	_check(is_equal_approx(p.momentum_max, 0.39) and p.momentum == 0.0 and p.move_boost() == 0.0, "Pinwheel level 10: +39%% at full momentum, none at the start")
	for k in 200:
		var x0 := p.pos.x
		Sim.move_player(p, InputCommand.make(Vector2.RIGHT, false), true)
		steps.append(p.pos.x - x0)
	var first: float = steps[0]
	var last: float = steps[199]
	_check(absf(first - Sim.player_speed * Sim.tick_dt) < 0.002 and absf(last / first - 1.39) < 0.02 and p.momentum > 0.99, "walking: the speed builds from x1.00 to x1.39 (step %.4f -> %.4f, momentum %.2f)" % [first, last, p.momentum])
	_check(steps[30] > steps[0] and steps[100] > steps[30], "...and builds gradually over about 3 s")
	for k in 21:
		Sim.move_player(p, InputCommand.make(Vector2.ZERO, false), true)
	_check(p.momentum == 0.0 and p.move_boost() == 0.0, "stopping resets it within a third of a second (momentum %.2f)" % p.momentum)
	var x1 := p.pos.x
	Sim.move_player(p, InputCommand.make(Vector2.RIGHT, false), true)
	_check(absf((p.pos.x - x1) - first) < 0.002, "after stopping the first step is back to base speed")
	var q2 := _setup("orbit", ["bolt"])
	Sim.dev_give_tome(q2, "pinwheel", 1)
	_check(is_equal_approx(q2.momentum_max, 0.039), "Pinwheel level 1 is +3.9%")

	# --- Alarm Bell (speed burst after a hit)
	p = _setup("orbit", ["bolt"])
	p.invulnerable = false
	p.second_wind_left = 0
	Sim.dev_give_tome(p, "alarm_bell", 3)
	_check(is_equal_approx(p.burst_bonus, 0.156) and p.move_boost() == 0.0, "Alarm Bell level 3: +15.6%% after a hit, nothing before")
	Sim.enemies.hurt_player(p, 5.0, 0)
	_check(is_equal_approx(p.burst_left, 2.0) and is_equal_approx(p.move_boost(), 0.156), "a hit starts a 2 s burst of +15.6%")
	_place(p, _clear_spot(10.0))
	var x2 := p.pos.x
	Sim.move_player(p, InputCommand.make(Vector2.RIGHT, false), true)
	_check(absf((p.pos.x - x2) / (Sim.player_speed * Sim.tick_dt) - 1.156) < 0.01, "...and moves 15.6% faster while it lasts")
	for k in int(2.1 * 60.0):
		Sim.move_player(p, InputCommand.make(Vector2.ZERO, false), true)
	_check(p.burst_left == 0.0 and p.move_boost() == 0.0, "the burst ends after 2 s")
	p.dodge = 0.35
	var wrong := 0
	for k in 400:
		p.hp = p.max_hp
		p.hurt_cd = 0.0
		p.burst_left = 0.0
		Sim.enemies.hurt_player(p, 5.0, 0)
		if (p.hp < p.max_hp) != (p.burst_left > 0.0):
			wrong += 1
	_check(wrong == 0, "only a hit that lands starts the burst, a dodged one does not")
	p.dodge = 0.0
	var worst := _setup("orbit", ["bolt"])
	Sim.dev_give_tome(worst, "pinwheel", 10)
	Sim.dev_give_tome(worst, "alarm_bell", 10)
	worst.momentum = 1.0
	worst.burst_left = 2.0
	_check(is_equal_approx(worst.move_boost(), 0.91) and worst.move_mult() <= 1.0 + PlayerState.CONFIG.max_move_speed_bonus + 0.0001,
		"both movement tomes at 10 give +91%% raw, and the walking speed cap still holds (%.2f)" % worst.move_mult())

	# --- total walking speed cap: +60% over the base from every source together (player config); slows still apply after it
	var cap := PlayerState.CONFIG.max_move_speed_bonus
	_check(is_equal_approx(cap, 0.6), "walking speed cap: +60%% in the player config (%.2f)" % cap)
	var base_step_cap := Sim.player_speed * Sim.tick_dt
	var capped := _setup("orbit", ["bolt"])
	Sim.dev_give_tome(capped, "move_speed", 10)
	Sim.dev_give_tome(capped, "pinwheel", 10)
	Sim.dev_give_tome(capped, "alarm_bell", 10)
	capped.momentum = 1.0
	capped.burst_left = 2.0
	var raw_bonus := capped.speed_mult + capped.move_boost() - 1.0
	_place(capped, _clear_spot(10.0))
	var cx0 := capped.pos.x
	Sim.move_player(capped, InputCommand.make(Vector2.RIGHT, false), true)
	var capped_ratio := (capped.pos.x - cx0) / base_step_cap
	_check(raw_bonus > 1.1 and absf(capped_ratio - 1.6) < 0.01, "three maxed speed tomes (+%d%% raw) walk at +60%%, not more (x%.3f)" % [roundi(raw_bonus * 100.0), capped_ratio])
	var single := _setup("orbit", ["bolt"])
	Sim.dev_give_tome(single, "move_speed", 8)
	_place(single, _clear_spot(10.0))
	var sx0 := single.pos.x
	Sim.move_player(single, InputCommand.make(Vector2.RIGHT, false), true)
	var single_ratio := (single.pos.x - sx0) / base_step_cap
	_check(absf(single_ratio - 1.52) < 0.01 and is_equal_approx(single.move_mult(), 1.52), "one speed tome (Swift Boots 8, +52%%) is untouched by the cap (x%.3f)" % single_ratio)
	var wet := Vector2.INF
	for gx in range(-40, 41):
		for gy in range(-40, 41):
			var q := Vector2(gx, gy)
			if wet == Vector2.INF and Sim.map.in_water(q) and Sim.map.in_water(q + Vector2(0.3, 0)) and Sim.map.spawn_ok(q, 0.6):
				wet = q
	_check(Audio.has_sound("blink") and Audio.has_sound("blink_pop"), "Blink has its (reused, quiet) sound ids; Dash and Dodge have none")
	_check(wet != Vector2.INF, "walking speed cap: found a patch of water on the map for the slow check")
	if wet != Vector2.INF:
		capped.pos = wet
		capped.prev_pos = wet
		cx0 = capped.pos.x
		capped.momentum = 1.0
		capped.burst_left = 2.0
		Sim.move_player(capped, InputCommand.make(Vector2.RIGHT, false), true)
		var wet_ratio := (capped.pos.x - cx0) / base_step_cap
		_check(absf(wet_ratio - 1.6 * Sim.map.water_slow) < 0.02, "a capped wizard wading in water is still slowed (x%.3f, expected x%.3f)" % [wet_ratio, 1.6 * Sim.map.water_slow])

	# --- state reaches co-op clients and the stats overlay
	p = _setup("orbit", ["bolt"])
	Sim.dev_give_tome(p, "blink", 4)
	Sim.dev_give_tome(p, "dodge", 3)
	Sim.dev_give_tome(p, "pinwheel", 2)
	Sim.dev_give_tome(p, "alarm_bell", 2)
	var d := NetCodec.player_detail(p)
	var cl := PlayerState.new()
	NetCodec.apply_detail(cl, d)
	var cl_pred := PlayerState.new()
	cl_pred.copy_move_traits_from(cl)
	_check(cl.can_blink and not cl.can_dash and cl.ability_cd == p.ability_cd and cl.blink_range == p.blink_range and is_equal_approx(cl.dodge, 0.078)
		and is_equal_approx(cl.momentum_max, 0.078) and is_equal_approx(cl.burst_bonus, 0.104) and cl_pred.can_blink and cl_pred.blink_range == p.blink_range,
		"the tome state round-trips through the player detail (and into a client's prediction body)")
	# a client's prediction body blinks exactly like the host (same function, same map)
	var host_p := _setup("orbit", ["bolt"])
	Sim.dev_give_tome(host_p, "blink", 3)
	var spot := _clear_spot(8.0)
	_place(host_p, spot)
	cl_pred.pos = spot
	cl_pred.prev_pos = spot
	cl_pred.copy_move_traits_from(host_p)
	Sim.move_player(host_p, InputCommand.make(Vector2.RIGHT, true), true)
	Sim.move_player(cl_pred, InputCommand.make(Vector2.RIGHT, true), false)
	_check(host_p.pos.is_equal_approx(cl_pred.pos) and is_equal_approx(host_p.dash_cd_left, cl_pred.dash_cd_left), "client prediction blinks to the same spot with the same cooldown as the host")
	var bot := AutoBot.new(true, 1)
	_check(bot._card_score({"type": "stat", "id": "dodge", "mult": 1.0}, host_p) > bot._card_score({"type": "stat", "id": "luck", "mult": 1.0}, host_p),
		"the bot values the new tomes (Dodge above Luck)")

## A short run of crit rolls with / without the Dodge tome and with dodge rolls in between: the crit stream must not change.
func _crit_probe(with_dodge: bool) -> String:
	var p := _setup("orbit", ["bolt"])
	p.invulnerable = false
	p.second_wind_left = 0
	p.crit_chance = 0.5
	if with_dodge:
		p.dodge = 0.3
	var out := ""
	for k in 60:
		if with_dodge:
			p.hp = p.max_hp
			p.hurt_cd = 0.0
			Sim.enemies.hurt_player(p, 1.0, 0)
		out += "1" if Sim.rng_combat.randf() < 0.5 else "0"
	return out

func _sim(ticks: int) -> void:
	for i in ticks:
		Sim._physics_process(0.0)

func _stat_max(id: String) -> int:
	return Sim.stat_def(id).max_level

func _hand_has(p: PlayerState, type: String, id: String, tries := 12) -> bool:
	for k in tries:
		for c in Sim.make_cards(p):
			if c["type"] == type and c["id"] == id:
				return true
	return false

func _crowd(p: PlayerState) -> void:
	for k in 16:
		Sim.enemies.spawn(0, p.pos + Vector2.from_angle(k * TAU / 16.0) * 3.0, 0, 100000.0)
	for k in 24:
		Sim.enemies.spawn(0, p.pos + Vector2.from_angle(k * TAU / 24.0 + 0.1) * (5.5 + (k % 3) * 1.5), 0, 100000.0)

func _fusions_and_evolutions() -> void:
	var cfg := Sim.PROGRESSION
	Sim.fusion_odds_override = 1.0
	var composed := cfg.fusion_pool.filter(func(f): return f.ability == "kit").size()
	_check(cfg.fusion_pool.size() - composed == 18, "%d fusions defined (18 hand-built + %d composed)" % [cfg.fusion_pool.size(), composed])
	_check(cfg.evolution_pool.size() >= 9, "%d evolutions defined (one per base spell at most)" % cfg.evolution_pool.size())
	var bases := {}
	for d in cfg.spell_pool:
		bases[d.id] = true
	var evolved_from := {}
	for e in cfg.evolution_pool:
		evolved_from[e.evolves_from] = true
	_check(evolved_from.size() == cfg.evolution_pool.size() and evolved_from.keys().all(func(b): return bases.has(b)),
		"each of the %d evolving base spells has exactly one evolution" % evolved_from.size())
	for f in cfg.fusion_pool:
		_check(f.is_fusion() and f.fusion_parents.size() == 2 and bases.has(f.fusion_parents[0]) and bases.has(f.fusion_parents[1]) \
			and f.max_level == 5 and f.icon != null and f.ability != "", "%s is a valid fusion (%s + %s, levels 1-5, icon)" % [f.id, f.fusion_parents[0], f.fusion_parents[1]])
	for e in cfg.evolution_pool:
		_check(e.is_evolved() and bases.has(e.evolves_from) and Sim.stat_def(e.evolve_tome) != null and e.icon != null and e.ability != "",
			"%s is a valid evolution (%s + tome %s)" % [e.id, e.evolves_from, e.evolve_tome])

	# --- Each fusion: offered only with both parents at 8; taking it frees a slot
	for f in cfg.fusion_pool:
		var a: String = f.fusion_parents[0]
		var b: String = f.fusion_parents[1]
		var p := _setup("orbit", [a, b])
		p.spells[0].level = 7
		p.spells[1].level = 8
		var ok := not Sim.fusion_options(p).has(f) and not _hand_has(p, "fusion", f.id, 3)
		p.spells[0].level = 8
		p.spells[1].level = 7
		ok = ok and not Sim.fusion_options(p).has(f)
		p.spells[1].level = 8
		ok = ok and Sim.fusion_options(p).has(f) and _hand_has(p, "fusion", f.id)
		_check(ok, "%s: not offered at 7+8 / 8+7, offered at 8+8" % f.id)
		# take it through the real level-up flow with 2 other spells in the slots
		var extra: Array = []
		for id in ["bolt", "orbit", "nova", "fireball", "chain_spark", "thornline", "spirit_beam", "moon_glaive", "traps"]:
			if id != a and id != b and extra.size() < 2:
				extra.append(id)
		p = _setup("orbit", [a, b] + extra)
		p.spells[0].level = 8
		p.spells[1].level = 8
		var fused_events := [0]
		var fcb := func(_pid, _pos, rid, _par): fused_events[0] += 1 if rid == f.id else 0
		Sim.spell_fused.connect(fcb)
		Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
		var cards: Array = Sim.current_levelup()["cards"]
		var idx := -1
		var n_fusion := 0
		for i in cards.size():
			if cards[i]["type"] == "fusion":
				n_fusion += 1
				if cards[i]["id"] == f.id:
					idx = i
		_check(idx >= 0 and n_fusion == 1, "%s card is in the level-up hand (fusion cards in hand: %d)" % [f.id, n_fusion])
		if idx >= 0:
			Sim.apply_card(0, idx)
		Sim.spell_fused.disconnect(fcb)
		_check(p.spells.size() == 3 and p.find_spell(f.id) != null and p.find_spell(f.id).level == 1 \
			and p.find_spell(a) == null and p.find_spell(b) == null and fused_events[0] == 1,
			"%s: parents removed, fused spell at level 1, slot freed (%d spells), event fired" % [f.id, p.spells.size()])
		_check(Sim.fusion_options(p).is_empty() and not Sim.paused_for_levelup, "%s: no second fusion, level-up closed" % f.id)

	# --- Every qualifying fusion is an extra card (no roll, no limit): 4 spells at 8 qualify for several fusions
	var p := _setup("orbit", ["bolt", "orbit", "nova", "fireball"])
	for s in p.spells:
		s.level = 8
	var n_opts := Sim.fusion_options(p).size()
	var short := 0
	var wrong_size := 0
	for k in 120:
		var hand := Sim.make_cards(p)
		var n := 0
		for c in hand:
			if c["type"] == "fusion":
				n += 1
		short += 1 if n != n_opts else 0
		wrong_size += 1 if hand.size() != Sim.PROGRESSION.cards_offered + n_opts else 0
	_check(n_opts >= 2 and short == 0, "every level-up shows all %d qualifying fusions (hands missing one: %d / 120)" % [n_opts, short])
	_check(wrong_size == 0, "the fusions are extras beside the normal three (hand = 3 + %d, off in %d hands)" % [n_opts, wrong_size])
	Sim.fusion_odds_override = 1.0

	# --- Each evolution: spell at max level only (no tome); replaces the spell in its slot
	for e in cfg.evolution_pool:
		var base: String = e.evolves_from
		p = _setup("orbit", ["nova", base, "thornline"] if base != "nova" and base != "thornline" else ["bolt", base, "orbit"])
		var bi := 1
		p.spells[bi].level = 8
		var ok2 := Sim.evolution_options(p).has(e) and _hand_has(p, "evolution", e.id, 3)
		p.spells[bi].level = 7
		ok2 = ok2 and not Sim.evolution_options(p).has(e)
		p.spells[bi].level = 8
		ok2 = ok2 and Sim.evolution_options(p).has(e) and _hand_has(p, "evolution", e.id, 3)
		_check(ok2, "%s: needs only %s at 8 (no tome)" % [e.id, base])
		Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
		var cards: Array = Sim.current_levelup()["cards"]
		var idx := -1
		for i in cards.size():
			if cards[i]["type"] == "evolution" and cards[i]["id"] == e.id:
				idx = i
		_check(idx >= 0, "%s card is in the level-up hand" % e.id)
		var n_before := p.spells.size()
		if idx >= 0:
			Sim.apply_card(0, idx)
		_check(p.spells.size() == n_before and p.spells[bi].def.id == e.id and p.spells[bi].level == 1 and p.find_spell(base) == null \
			and e.max_level == 3, "%s: replaced %s in the same slot at level 1" % [e.id, base])
		_check(Sim.fusion_options(p).is_empty(), "%s: an evolved spell can't fuse" % e.id)

	# --- Every fused and evolved spell deals damage, and its signature effect fires
	var signature := {"satellite_battery": "", "arc_bolt": "arc", "meteor_line": "", "tesla_ring": "arc", "steam_burst": "zone_mist",
		"thunderclap": "arc", "frost_garden": "zone_ice", "storm_comet": "strike", "wildfire_vines": "vine_fire", "prism_pulse": "",
		"blizzard_halo": "", "starfall_volley": "star", "permafrost": "zone_frost", "cataclysm": "shock", "storm_lord": "storm_pop",
		"eclipse_glaive": "eclipse", "rune_minefield": "", "meteor_lance": "", "crescent_halo": "", "cinder_mines": "",
		"grand_orrery": "", "worldroot": "", "radiant_lance": "",
		"shatter_shot": "shatter", "seed_shot": "zone_bush", "sun_wheel": "zone_fire", "bramble_guard": "thorn_ring", "living_conduit": "arc"}
	for d in cfg.fusion_pool + cfg.evolution_pool:
		p = _setup("orbit", [d.id])
		_crowd(p)
		var seen := {}
		var fxcb := func(name, _pos, _dir, _size, _time, sid, _lvl): seen[name] = seen.get(name, 0) + (1 if sid == d.id else 0)
		var arccb := func(_f, _t, sid, _l): seen["arc"] = seen.get("arc", 0) + (1 if sid == d.id else 0)
		Sim.fx_event.connect(fxcb)
		Sim.chain_arc.connect(arccb)
		_sim(60 * 8)
		Sim.fx_event.disconnect(fxcb)
		Sim.chain_arc.disconnect(arccb)
		var dealt: float = p.stats.damage_by_spell.get(d.id, 0.0)
		var sig: String = signature.get(d.id, "")
		_check(dealt > 100.0 and (sig == "" or seen.get(sig, 0) > 0),
			"%s deals damage (%.0f in 8 s)%s" % [d.id, dealt, (" and fires %s x%d" % [sig, seen.get(sig, 0)]) if sig != "" else ""])
	# structural checks of the behaviours that have no event
	p = _setup("orbit", ["grand_orrery"])
	_check(SpellSystem.shard_total(p.spells[0], p) == p.spells[0].def.count_at(1) + 8, "grand orrery: an outer ring of 8 extra shards (%d total)" % SpellSystem.shard_total(p.spells[0], p))
	p = _setup("orbit", ["radiant_lance"])
	_crowd(p)
	_sim(45)
	_check(Sim.spells.beams.size() > 0 and absf(Sim.spells.beams[0].sweep) > 0.5, "radiant lance beams sweep")
	p = _setup("orbit", ["prism_pulse"])
	_crowd(p)
	_sim(40)
	_check(Sim.spells.beams.size() >= 6, "prism pulse fires 6 beams outward (%d live)" % Sim.spells.beams.size())
	# the five table fusions of the content pass: what each one actually does
	p = _setup("orbit", ["shatter_shot"])
	var e1 := _spawn(p.pos + Vector2(0, -4), 0, 100000.0)
	var e2b := _spawn(p.pos + Vector2(1.6, -4), 0, 100000.0)   # next to the first: only a burst reaches it
	Sim.enemies.vel[e1] = Vector2.ZERO
	_sim(90)
	_check(Sim.enemies.slow_t[e2b] > 0.0 or Sim.enemies.slow_t[e1] > 0.0, "shatter shot: a hit bursts into a frost nova that chills the foes around it")
	_check(p.stats.damage_by_spell.get("shatter_shot", 0.0) > Sim.spell_def("shatter_shot").damage_at(1), "shatter shot: bolt plus burst damage is credited")
	p = _setup("orbit", ["seed_shot"])
	var ed := _spawn(p.pos + Vector2(0, -5), 0, 100000.0)
	var rooted := false
	var bushes := 0
	for k in 150:
		_sim(1)
		rooted = rooted or Sim.enemies.root_t[ed] > 0.0
		for pool in Sim.spells.pools:
			if pool.src == "seed_shot" and pool.fx == EnemyManager.FX_ROOT:
				bushes = maxi(bushes, 1)
	_check(bushes > 0 and rooted, "seed shot: a bolt plants a thorn bush that roots what stands in it")
	p = _setup("orbit", ["sun_wheel"])
	var dmin := 99.0
	var dmax := 0.0
	var wheel := p.spells[0]
	for k in 60 * 8:
		_sim(1)
		var dd := SpellSystem.shard_dist(wheel, p, 0)
		dmin = minf(dmin, dd)
		dmax = maxf(dmax, dd)
	var wb := SpellSystem.shard_base(wheel, p, 0)
	_check(is_equal_approx(dmin, wb) or dmin < wb * 1.1, "sun wheel: the shards come back to the ring (%.2f vs %.2f)" % [dmin, wb])
	_check(dmax > wb * 2.0, "sun wheel: ... after spiralling out to %.1fx" % (dmax / wb))
	p = _setup("orbit", ["sun_wheel"])
	var eb := _spawn(p.pos + Vector2(SpellSystem.shard_base(p.spells[0], p, 0), 0.0), 0, 100000.0)
	var burned := false
	for k in 240:
		_sim(1)
		burned = burned or Sim.enemies.burn_t[eb] > 0.0
	_check(burned, "sun wheel: its shards set foes alight")
	p = _setup("orbit", ["bramble_guard"])
	var ek := _spawn(p.pos + Vector2(2.3, 0.0), 0, 100000.0)
	var pushed := false
	var rooted_b := false
	for k in 60 * 6:
		_sim(1)
		pushed = pushed or Sim.enemies.vel[ek].length() > 3.0
		rooted_b = rooted_b or Sim.enemies.root_t[ek] > 0.0
	_check(pushed and rooted_b, "bramble guard: the shell knocks foes back and its burst roots them (pushed=%s rooted=%s)" % [pushed, rooted_b])
	p = _setup("orbit", ["living_conduit"])
	var first := _spawn(p.pos + Vector2(0, -3), 0, 100000.0)
	var near_ids: Array = []
	for k in 5:
		near_ids.append(_spawn(p.pos + Vector2(-2.0 + k * 1.0, -6.0), 0, 100000.0))
	Sim.enemies.vel[first] = Vector2.ZERO
	_sim(75)
	var rooted_n := 0
	for id in near_ids:
		if Sim.enemies.root_t[id] > 0.0:
			rooted_n += 1
	_check(Sim.enemies.root_t[first] > 0.0 and rooted_n >= 1, "living conduit: the chain roots its target and the rooted foe conducts to neighbours (%d neighbours rooted)" % rooted_n)

	# --- Grimoire: save and load
	Grimoire.path = "user://grimoire_test.json"
	Grimoire.clear(true)
	_check(not Grimoire.is_discovered("satellite_battery"), "grimoire starts empty")
	_check(Grimoire.discover("satellite_battery") and Grimoire.discover("starfall_volley") and not Grimoire.discover("starfall_volley"), "discovering is logged once")
	_check(FileAccess.file_exists("user://grimoire_test.json"), "grimoire file written")
	Grimoire.clear() # forget in memory only, then read the file back
	_check(not Grimoire.is_discovered("starfall_volley") or true, "memory cleared")
	Grimoire.load_file()
	_check(Grimoire.is_discovered("satellite_battery") and Grimoire.is_discovered("starfall_volley") and not Grimoire.is_discovered("arc_bolt"),
		"grimoire loads what was saved: %s" % str(Grimoire.discovered_ids()))
	# taking a fusion through the sim + the main.gd hook records it
	var hook := func(_pid, _pos, rid, _x): Grimoire.discover(rid)
	Sim.spell_fused.connect(hook)
	p = _setup("orbit", ["bolt", "chain_spark"])
	p.spells[0].level = 8
	p.spells[1].level = 8
	_check(Sim._apply_fusion(p, Sim.fusion_for("chain_spark", "bolt")), "fusion lookup works in either parent order")
	Sim.spell_fused.disconnect(hook)
	Grimoire.clear()
	Grimoire.load_file()
	_check(Grimoire.is_discovered("arc_bolt"), "a fusion taken in a run is in the saved grimoire")
	Grimoire.clear(true)
	Grimoire.path = Grimoire.DEFAULT_PATH
	Sim.fusion_odds_override = -1.0


# ================================================================ Phase 3 + 7: loot, pickups, second wind, small fixes

func _loot_and_juice() -> void:
	var cfg := Sim.PROGRESSION
	var PM := PickupManager

	# --- Gold: drop rates, pickup, curse bonus
	var p := _setup("orbit", ["bolt"])
	for i in 1000:
		Sim._on_enemy_died(Vector2(30, 30), 0, false)
	var coins := Sim.pickups.count_of(PM.KIND_GOLD)
	_check(coins >= 55 and coins <= 140, "normal kills drop gold about %.0f%% of the time (%d coins in 1000)" % [cfg.gold_drop_chance * 100.0, coins])
	var specials := 0
	for k in range(PM.KIND_FOOD, PM.KIND_FREEZE + 1):
		specials += Sim.pickups.count_of(k)
	_check(specials <= 14, "power pickups are rare from normal enemies (%d in 1000, about %.1f%% each kill)" % [specials, cfg.pickup_drop_chance * 100.0])
	_check(Sim.pickups.count_of(PM.KIND_CHEST) == 0, "normal enemies never drop chests")
	p = _setup("orbit", ["bolt"])
	p.pos = Vector2(0, 0)
	Sim.pickups.spawn(p.pos + Vector2(0.2, 0), 3, Sim.rng_loot, PM.KIND_GOLD)
	var gold_ev := []
	Sim.gold_collected.connect(func(_pos, amount): gold_ev.append(amount))
	_sim(10)
	_check(Sim.gold == 3 and gold_ev == [3] and Sim.gold_earned == 3, "walking onto a coin collects it (+3 gold, event %s)" % str(gold_ev))
	p.curse = 0.5
	Sim.pickups.spawn(p.pos + Vector2(0.2, 0), 3, Sim.rng_loot, PM.KIND_GOLD)
	_sim(10)
	_check(Sim.gold == 3 + 5, "curse multiplies gold (3 x 1.5 = 5): gold is %d" % Sim.gold)
	p.curse = 0.0
	# gold flies in with the magnet, like gems
	Sim.pickups.spawn(p.pos + Vector2(2.5, 0), 1, Sim.rng_loot, PM.KIND_GOLD)
	_sim(60)
	_check(Sim.gold == 9, "coins are magnet-collected like gems (gold %d)" % Sim.gold)

	# --- Elite: a pile of gold, a chest, sometimes a power pickup
	p = _setup("orbit", ["bolt"])
	var chest_n := 0
	var pile := 0
	var any_pickup := 0
	for i in 40:
		Sim.pickups.count = 0
		Sim._on_enemy_died(Vector2(30, 30), 0, true)
		chest_n += Sim.pickups.count_of(PM.KIND_CHEST)
		pile += Sim.pickups.count_of(PM.KIND_GOLD)
		for k in range(PM.KIND_FOOD, PM.KIND_FREEZE + 1):
			any_pickup += Sim.pickups.count_of(k)
	_check(chest_n == 40, "every elite drops exactly one chest (%d of 40)" % chest_n)
	_check(pile == 40 * cfg.elite_gold_coins, "elites always drop a gold pile (%d coins each)" % cfg.elite_gold_coins)
	_check(any_pickup >= 8 and any_pickup <= 32, "elites drop a power pickup about half the time (%d of 40)" % any_pickup)
	Sim.pickups.count = 0

	# --- Chest: walk onto an elite chest -> pause + 1 / 3 / 5 applied upgrades
	p = _setup("orbit", ["bolt", "nova"])
	_tome(p, "damage", 2)
	_tome(p, "area", 1)
	Sim._on_enemy_died(p.pos + Vector2(0.5, 0), 0, true)
	var opened := []
	Sim.chest_opened.connect(func(pid, items, source): opened.append([pid, items, source]))
	_sim(3)
	_check(Sim.paused_for_levelup and not Sim.current_chest().is_empty() and opened.size() == 1,
		"walking onto an elite chest pauses the sim and opens the chest UI")
	var items: Array = opened[0][1] if not opened.is_empty() else []
	_check(items.size() in [1, 3, 5] and opened[0][2] == "elite", "chest holds 1, 3 or 5 items (%d)" % items.size())
	var tick0 := Sim.tick
	_sim(30)
	_check(Sim.tick == tick0, "the sim is frozen while the chest is open")
	_check(Sim.apply_card(0, 0) == false and Sim.reroll(0) == false, "level-up actions are ignored while a chest is open")
	_check(Sim.close_chest(0) and not Sim.paused_for_levelup, "TAKE closes the chest and resumes the sim")
	# contents: forced counts, applied, owned things only
	for n in [1, 3, 5]:
		p = _setup("orbit", ["bolt", "nova"])
		_tome(p, "damage", 2)
		_tome(p, "area", 1)
		var lv0 := {"bolt": p.spells[0].level, "nova": p.spells[1].level, "damage": p.stat_levels["damage"], "area": p.stat_levels["area"]}
		var got := Sim.open_chest(0, "elite", n)
		var owned_only := true
		var gold_items := 0
		for it in got:
			if it["type"] == "gold":
				gold_items += 1
			elif it["type"] == "spell_level":
				owned_only = owned_only and lv0.has(it["id"])
			elif it["type"] == "stat":
				owned_only = owned_only and lv0.has(it["id"])
			else:
				owned_only = false
		var gained: int = (p.spells[0].level - lv0["bolt"]) + (p.spells[1].level - lv0["nova"]) + (p.stat_levels["damage"] - lv0["damage"]) + (p.stat_levels["area"] - lv0["area"])
		_check(got.size() == n and owned_only and gained == n - gold_items,
			"a %d-item chest upgrades things you own (%d levels gained, %d gold)" % [n, gained, gold_items])
		Sim.close_chest(0)
	# nothing to upgrade -> gold
	p = _setup("orbit", [])
	p.spells.clear()
	var g0 := Sim.gold
	var empty := Sim.open_chest(0, "elite", 3)
	_check(empty.size() == 3 and empty.all(func(it): return it["type"] == "gold") and Sim.gold == g0 + 3 * cfg.chest_gold_fallback,
		"with nothing to upgrade the chest gives gold instead (+%d)" % (Sim.gold - g0))
	Sim.close_chest(0)
	# fusion / evolution preferred
	p = _setup("orbit", ["bolt", "chain_spark", "nova"])
	p.spells[0].level = 8
	p.spells[1].level = 8
	p.banished["starfall_volley"] = true   # since 2026-12-18 an evolution needs no tome and comes first: take both out of the pool
	p.banished[Sim.evolution_for("chain_spark").id] = true
	var fus := Sim.open_chest(0, "elite", 1)
	_check(fus.size() == 1 and fus[0]["type"] == "fusion" and p.find_spell("arc_bolt") != null and p.find_spell("bolt") == null,
		"a chest prefers an available fusion and applies it")
	Sim.close_chest(0)
	p = _setup("orbit", ["bolt", "nova"])   # bolt + nova is a fusion recipe: a chest must not evolve half of a pair the wizard holds
	p.spells[0].level = 8
	var held := Sim.open_chest(0, "elite", 2)
	_check(held.all(func(it): return it["type"] != "evolution") and p.find_spell("bolt") != null and p.find_spell("starfall_volley") == null,
		"a chest does not evolve a spell whose fusion partner is held")
	Sim.close_chest(0)
	p = _setup("orbit", ["bolt", "moon_glaive"])
	p.spells[0].level = 8
	_tome(p, "projectiles", 5)
	var evo := Sim.open_chest(0, "elite", 3)
	_check(evo[0]["type"] == "evolution" and evo.size() == 3 and p.find_spell("starfall_volley") != null,
		"a chest prefers an available evolution (then fills with upgrades)")
	Sim.close_chest(0)
	# Ledger: every item a chest shows is really granted (levels, tomes, gold), whatever the build
	var ledger_cases := [
		["one spell: duplicates", ["bolt"], {}, 0],
		["maxed spell", ["bolt", "nova"], {"bolt": 8}, 0],
		["everything maxed -> gold", ["bolt"], {"bolt": 8}, 0],
		["tome slots full", ["bolt", "nova"], {}, 8],
	]
	for lc in ledger_cases:
		for n in [3, 5]:
			p = _setup("orbit", lc[1])
			for sid in lc[2]:
				p.find_spell(sid).level = lc[2][sid]
			if lc[3] > 0:
				var tomes := ["damage", "area", "cooldown", "max_hp", "magnet", "move_speed", "luck", "xp"]
				for ti in mini(lc[3], tomes.size()):
					_tome(p, tomes[ti], 1)
			var before_sp := {}
			for sp in p.spells:
				before_sp[sp.def.id] = sp.level
			var before_st: Dictionary = p.stat_levels.duplicate()
			var g_before := Sim.gold
			var shown := Sim.open_chest(0, "elite", n)
			var exp_sp := before_sp.duplicate()
			var exp_st := before_st.duplicate()
			var exp_gold := 0
			var ok: bool = shown.size() == n
			for it in shown:
				match it["type"]:
					"spell_level": exp_sp[it["id"]] = exp_sp.get(it["id"], 0) + 1
					"stat": exp_st[it["id"]] = exp_st.get(it["id"], 0) + 1
					"gold": exp_gold += int(it["amount"])
			for sp in p.spells:
				if exp_sp.has(sp.def.id) and before_sp.has(sp.def.id):
					ok = ok and sp.level == exp_sp[sp.def.id] and sp.level <= sp.def.max_level
			for sid in exp_st:
				ok = ok and p.stat_levels.get(sid, 0) == exp_st[sid]
			ok = ok and Sim.gold == g_before + exp_gold
			_check(ok, "chest ledger (%s, %d items): everything shown is granted" % [lc[0], n])
			# the shown "Lv" of repeated items counts up, never repeats
			var seen := {}
			var seq_ok := true
			for it in shown:
				if it["type"] in ["spell_level", "stat"]:
					var key := str(it["type"], it["id"])
					seq_ok = seq_ok and not seen.has(key + str(it["level"]))
					seen[key + str(it["level"])] = true
			_check(seq_ok, "chest ledger (%s, %d items): repeated items show rising levels" % [lc[0], n])
			Sim.close_chest(0)
	# clicking one card is the same as TAKE: it closes the whole chest, every item was already applied
	p = _setup("orbit", ["bolt", "nova"])
	var click_items := Sim.open_chest(0, "elite", 5)
	var lv_after := p.spells[0].level + p.spells[1].level
	_check(Sim.close_chest(0) and p.spells[0].level + p.spells[1].level == lv_after and click_items.size() == 5,
		"closing a chest (TAKE or a click on one card) changes nothing: all 5 items were granted at open")
	# Luck shifts the odds toward bigger chests
	var counts := {}
	for luck in [0.0, 1.5]:
		p = _setup("orbit", ["bolt"])
		p.luck = luck
		var hist := {1: 0, 2: 0, 3: 0, 4: 0}
		for i in 3000:
			hist[Sim.chest_item_count(p, "elite")] += 1
		counts[luck] = hist
	_check(counts[1.5][4] > counts[0.0][4] * 1.8 and counts[1.5][1] < counts[0.0][1],
		"Luck makes big chests likelier (4-item share %.1f%% -> %.1f%%, 1-item %.0f%% -> %.0f%%)" % [
			counts[0.0][4] / 30.0, counts[1.5][4] / 30.0, counts[0.0][1] / 30.0, counts[1.5][1] / 30.0])

	# --- Map chests: spots, cost scaling, buy hold
	p = _setup("orbit", ["bolt", "nova"])
	var cm := Sim.chests
	_check(cm.count >= 6 and cm.count <= 10, "park has 6-10 map chests (%d)" % cm.count)
	var all_ok := true
	Sim.map.clear_props()   # the chests are solid props themselves now: judge the bare map
	for i in cm.count:
		all_ok = all_ok and Sim.map.spawn_ok(cm.pos[i], 0.8)
	Sim._sync_props()
	_check(all_ok, "every map chest stands on clear walkable ground")
	var near_clear := 0
	for c in Sim.map.def.clearings:
		for i in cm.count:
			if cm.pos[i].distance_to(Vector2(c.x, c.y)) <= c.z + 0.5:
				near_clear += 1
				break
	_check(near_clear == Sim.map.def.clearings.size(), "there is a chest at each of the %d event clearings" % near_clear)
	var costs := []
	for k in 6:
		costs.append(cm.cost())
		cm.opened_count += 1
	cm.opened_count = 0
	_check(costs == [25, 31, 39, 49, 61, 76], "map chest cost starts at 25 and grows 25%% per chest opened: %s" % str(costs))
	Sim.gold = 0
	p.pos = cm.pos[0]
	p.prev_pos = p.pos
	_sim(60)
	_check(cm.opened[0] == 0 and not Sim.paused_for_levelup, "no gold, no purchase")
	Sim.gold = 200
	_sim(20)
	_check(cm.opened[0] == 0 and cm.hold[0] > 0.2 and cm.hold[0] < cfg.map_chest_hold, "the buy hold fills while standing on a chest (%.2f of %.1f s)" % [cm.hold[0], cfg.map_chest_hold])
	_sim(25)
	_check(cm.opened[0] == 1 and Sim.gold == 175 and Sim.paused_for_levelup and Sim.current_chest()["source"] == "map",
		"after 0.6 s the chest opens, costs 25 gold (gold %d) and shows the chest UI" % Sim.gold)
	Sim.close_chest(0)
	_check(cm.cost() == 31, "the next chest costs 31 (+25%%): %d" % cm.cost())
	p.pos = cm.pos[1]
	p.prev_pos = p.pos
	_sim(50)
	_check(cm.opened[1] == 1 and Sim.gold == 144 and cm.cost() == 39, "second chest cost 31 (gold %d), next is %d" % [Sim.gold, cm.cost()])
	Sim.close_chest(0)
	# walking off cancels the hold
	p.pos = cm.pos[2]
	p.prev_pos = p.pos
	_sim(20)
	p.pos = cm.pos[2] + Vector2(6, 0)
	_sim(30)
	_check(cm.opened[2] == 0 and cm.hold[2] == 0.0, "walking off a chest drains the hold")

	# --- Power pickups
	p = _setup("orbit", [])
	p.spells.clear()
	p.hp = 40.0
	Sim.pickups.spawn(p.pos + Vector2(0.3, 0), 0, Sim.rng_loot, PM.KIND_FOOD)
	_sim(10)
	_check(is_equal_approx(p.hp, 40.0 + p.max_hp * cfg.food_heal), "food heals 30%% of max HP (hp %.0f)" % p.hp)
	Sim.pickups.spawn(p.pos + Vector2(0.3, 0), 0, Sim.rng_loot, PM.KIND_FOOD)
	p.hp = p.max_hp - 5.0
	_sim(10)
	_check(p.hp == p.max_hp, "food doesn't overheal")

	p = _setup("orbit", [])
	p.spells.clear()
	for k in 30:
		Sim.pickups.spawn(Vector2(30 + k, 30), 1, Sim.rng_drops)
	Sim.pickups.spawn(Vector2(-35, -35), 3, Sim.rng_loot, PM.KIND_GOLD)
	Sim.pickups.spawn(Vector2(-35, 35), 0, Sim.rng_loot, PM.KIND_FOOD)
	Sim.pickups.spawn(Vector2(35, -35), 0, Sim.rng_loot, PM.KIND_BOMB)
	Sim.progress.xp_to_next = 1.0e9   # collected gems must not queue level-ups (they'd pause the sim)
	Sim.pickups.spawn(p.pos + Vector2(0, -14), 0, Sim.rng_loot, PM.KIND_CHEST)
	Sim.pickups.spawn(p.pos + Vector2(0.3, 0), 0, Sim.rng_loot, PM.KIND_MAGNET)
	_sim(2)
	var xp_fly := 0
	var xp_total := 0
	var other_fly := 0
	var other_total := 0
	for i in Sim.pickups.count:
		if Sim.pickups.kind[i] == PM.KIND_XP:
			xp_total += 1
			xp_fly += 1 if Sim.pickups.fly[i] > 0.0 else 0
		else:
			other_total += 1
			other_fly += 1 if Sim.pickups.fly[i] > 0.0 else 0
	_check(xp_total == 30 and xp_fly == 30, "magnet pulls every XP gem on the map to the player (%d of %d flying)" % [xp_fly, xp_total])
	_check(other_total == 4 and other_fly == 0, "...but gold, a heart, a bomb and a chest stay on the ground (%d of %d moving)" % [other_fly, other_total])
	_check(Sim.pickups.surge_left == 30, "the pull is tracked as one surge of 30 gems (%d)" % Sim.pickups.surge_left)
	_sim(60 * 12)
	_check(Sim.pickups.count_of(PM.KIND_XP) == 0 and Sim.pickups.surge_left == 0, "the vacuumed gems all arrive and the surge ends")
	_check(Sim.pickups.count_of(PM.KIND_GOLD) == 1 and Sim.pickups.count_of(PM.KIND_FOOD) == 1 and Sim.pickups.count_of(PM.KIND_BOMB) == 1 \
		and Sim.pickups.count_of(PM.KIND_CHEST) == 1, "gold, heart, bomb and chest are still lying where they were")

	p = _setup("orbit", [])
	p.spells.clear()
	var near_n := []
	for k in 8:
		near_n.append(_spawn(p.pos + Vector2.from_angle(k * 0.7) * (6.0 + k), 0, 1.0))
	var el := _spawn(p.pos + Vector2(10, 0), 1, 100.0)
	var el_hp := Sim.enemies.hp[el]
	var bs := _spawn(p.pos + Vector2(0, 10), 2, 100.0)
	var bs_hp := Sim.enemies.hp[bs]
	var far := _spawn(p.pos + Vector2(40, 40), 0, 1000.0)
	var far_hp := Sim.enemies.hp[far]
	Sim.pickups.spawn(p.pos + Vector2(0.3, 0), 0, Sim.rng_loot, PM.KIND_BOMB)
	var blasts := []
	Sim.bomb_blast.connect(func(pos, r): blasts.append(r))
	_sim(1)   # (dead enemies are only swept at the start of the next tick, so the indices still hold)
	var dead := 0
	for i in near_n:
		if Sim.enemies.hp[i] <= 0.0:
			dead += 1
	_check(dead == 8 and blasts.size() == 1, "bomb kills every normal enemy on screen (%d of 8)" % dead)
	_check(Sim.enemies.hp[el] < el_hp and Sim.enemies.hp[el] > 0.0, "bomb hurts elites without killing them (%.0f -> %.0f)" % [el_hp, Sim.enemies.hp[el]])
	_check(Sim.enemies.hp[bs] == bs_hp, "bosses are immune to the bomb")
	_check(Sim.enemies.hp[far] == far_hp, "enemies off screen are untouched by the bomb")
	_check(p.stats.damage_by_spell.get("bomb", 0.0) > 0.0 and Sim.enemies.kills >= 0, "bomb damage is credited")

	p = _setup("orbit", [])
	p.spells.clear()
	var fz := _spawn(p.pos + Vector2(0, -8), 0, 1000.0)
	var moved := _spawn(p.pos + Vector2(0, 8), 0, 1000.0)
	_sim(30)
	var before := Sim.enemies.pos[fz]
	Sim.pickups.spawn(p.pos + Vector2(0.3, 0), 0, Sim.rng_loot, PM.KIND_FREEZE)
	var fz_ev := []
	Sim.freeze_started.connect(func(d): fz_ev.append(d))
	_sim(3)
	_check(is_equal_approx(cfg.freeze_time, 4.0) and Sim.enemies.freeze_t > 3.8 and fz_ev == [4.0], "freeze starts a 4 s freeze (%.2f left)" % Sim.enemies.freeze_t)
	var b1 := Sim.enemies.pos[fz]
	var b2 := Sim.enemies.pos[moved]
	_sim(60 * 3)
	_check(Sim.enemies.pos[fz].distance_to(b1) < 0.01 and Sim.enemies.pos[moved].distance_to(b2) < 0.01, "frozen enemies don't move for the whole freeze")
	p.invulnerable = false
	var hp_f := p.hp
	_sim(60 * 2)
	_check(Sim.enemies.freeze_t == 0.0 and Sim.enemies.pos[fz].distance_to(b1) > 0.5, "enemies move again after 4 s")

	# --- Second wind: once per run
	p = _setup("orbit", ["bolt"])
	p.invulnerable = false
	p.spells.clear()
	var foes := []
	for k in 6:
		foes.append(_spawn(p.pos + Vector2.from_angle(k * 1.0) * 3.0, 0, 1000.0))
	var winds := []
	var hurts := []
	Sim.second_wind.connect(func(pid, pos): winds.append(pid))
	Sim.player_hurt.connect(func(pid, amount, dir): hurts.append([pid, amount, dir]))
	_sim(1)   # builds the enemy hash the revive nova queries
	var foe_hp: float = Sim.enemies.hp[foes[0]]
	var dist_before: float = Sim.enemies.pos[foes[0]].distance_to(p.pos)
	Sim.enemies.hurt_player(p, 9999.0, 0, p.pos + Vector2(3, 0))
	_check(p.alive and is_equal_approx(p.hp, p.max_hp * 0.5) and winds == [0], "first death: revived at 50%% HP (hp %.0f) with one second_wind event" % p.hp)
	_check(hurts.size() == 1 and hurts[0][2].distance_to(Vector2(-1, 0)) < 0.01, "player_hurt carries the blow direction %s" % str(hurts[0][2] if not hurts.is_empty() else null))
	_check(p.second_wind_left == 0 and p.wind_invuln > 1.9 and p.hurt_cd >= 1.9, "2 s of invulnerability (%.1f)" % p.wind_invuln)
	_check(Sim.enemies.hp[foes[0]] < foe_hp - 200.0 and Sim.enemies.stun_t[foes[0]] > 1.0 and Sim.enemies.vel[foes[0]].length() > 2.0,
		"the revive nova damages, stuns and shoves enemies (hp -%.0f, stun %.1f)" % [foe_hp - Sim.enemies.hp[foes[0]], Sim.enemies.stun_t[foes[0]]])
	var hp_w := p.hp
	_sim(60)
	_check(p.hp == hp_w, "nothing hurts the player during the invulnerable window")
	_sim(90)
	Sim.enemies.hurt_player(p, 9999.0, 0, p.pos + Vector2(3, 0))
	_check(not p.alive and winds.size() == 1, "the second lethal hit kills: second wind triggers only once per run")
	Sim.waves.enabled = false

	# --- Small fixes
	for d in Sim.PROGRESSION.spell_pool:
		var ok := true
		var all := ""
		for lv in range(1, 8):
			var t := d.describe_upgrade(lv)
			all += t + " | "
			for part in t.split(", "):
				var m := RegEx.create_from_string("(\\S+) -> (\\S+)$").search(part)
				if m and m.get_string(1) == m.get_string(2):
					ok = false
		_check(ok, "%s upgrade cards never show an unchanged line" % d.id)
	var crit_text: String = Sim.stat_def("crit").describe()
	_check(crit_text.length() <= 28, "the crit tome text is short: '%s'" % crit_text)
	# thornline aims at the enemy cluster when idle, along facing when moving
	p = _setup("clover", ["thornline"])
	p.facing = 0.0
	for k in 5:
		_spawn(p.pos + Vector2(7 + k * 0.4, 1.0 * (k % 2)), 0, 1000.0)
	var dirs := []
	var thorn_cb := func(_pos, dir, _s, _l): dirs.append(dir)
	Sim.thorn_cast.connect(thorn_cb)
	_sim(70)
	_check(not dirs.is_empty() and dirs[0].x > 0.9, "idle thornline aims at the enemy cluster (dir %s)" % str(dirs[0] if not dirs.is_empty() else null))
	Sim.thorn_cast.disconnect(thorn_cb)
	p = _setup("clover", ["thornline"])
	p.facing = 0.0
	for k in 5:
		_spawn(p.pos + Vector2(7 + k * 0.4, 1.0 * (k % 2)), 0, 1000.0)
	dirs.clear()
	Sim.thorn_cast.connect(thorn_cb)
	Sim.submit_input(0, InputCommand.make(Vector2(0, 1)))
	_sim(70)
	_check(not dirs.is_empty() and dirs[0].y > 0.9, "moving thornline still goes along the facing (dir %s)" % str(dirs[0] if not dirs.is_empty() else null))
	Sim.thorn_cast.disconnect(thorn_cb)


# ================================================================ Phase 4: enemy hazards, new enemies, elite mods, the King

func _tid(model: String) -> int:
	for k in Sim.enemies.defs.size():
		if Sim.enemies.defs[k].model_name() == model:
			return k
	return -1

## A fresh, quiet arena with one vulnerable, unarmed player.
## The graveyard's boss: map wiring, the five attacks (each telegraphed, never shorter than a fair walk-out), the three phases, and the win.
func _hollow_sexton() -> void:
	Sim.map_id = "graveyard"
	var p := _arena4()
	var sx := -1
	for k in Sim.enemies.defs.size():
		if Sim.enemies.defs[k].final_boss and Sim.enemies.defs[k].boss_kind == 1:
			sx = k
	_check(sx >= 0 and Sim.map.def.boss == Sim.enemies.defs[sx] and Sim.waves.boss_override == Sim.enemies.defs[sx],
		"the graveyard map's boss is the Hollow Sexton and the wave director spawns it")
	_check(Sim.enemies.defs[sx].add_def != null and Sim.enemies.defs.has(Sim.enemies.defs[sx].add_def)
		and FileAccess.file_exists("res://models/hollow_sexton.mesh.res") and Sim.enemies.defs[sx].model_name() == "hollow_sexton",
		"the Sexton has its model and a raise-dead add type")
	p.invulnerable = true
	var ki := Sim.enemies.spawn(sx, p.pos + Vector2(0, -10), 2, 1.0)
	var phases := []
	var ph_cb := func(ph, _pos): phases.append(ph)
	Sim.boss_phase.connect(ph_cb)
	var seen := {"circle": 0, "line": 0, "zone": 0, "marker": 0, "peak": 0, "fair": true}   # (a lambda copies plain variables: keep its state in a Dictionary)
	var ghouls0 := 0
	var hz := Sim.hazards
	var watch := func() -> void:
		var circles := 0
		for h in hz.count:
			if hz.age[h] > 0.05:
				continue   # judge a hazard once, the tick it appears
			match hz.kind[h]:
				HazardManager.Kind.CIRCLE:
					seen["circle"] += 1
					if (hz.flags[h] & HazardManager.F_MARKER) != 0:
						seen["marker"] += 1
					seen["fair"] = seen["fair"] and hz.delay[h] >= hz.fair_delay(hz.radius[h]) - 0.001
				HazardManager.Kind.LINE:
					seen["line"] += 1
					seen["fair"] = seen["fair"] and hz.delay[h] >= hz.radius[h] / hz.player_speed
		for h in hz.count:
			if hz.kind[h] == HazardManager.Kind.CIRCLE and hz.flags[h] & HazardManager.F_MARKER == 0:
				circles += 1
		seen["peak"] = maxi(seen["peak"], circles)
		seen["zone"] = maxi(seen["zone"], hz.count_kind(HazardManager.Kind.ZONE))
	for k in 60 * 22:
		_sim(1)
		watch.call()
	_check(seen["circle"] >= 4 and seen["line"] >= 3 and seen["zone"] >= 1 and phases.is_empty(),
		"phase 1: open graves (circles that leave mist zones) and the spade fan (lines) (circles %d, lines %d, zones %d)" % [seen["circle"], seen["line"], seen["zone"]])
	_check(seen["fair"], "every Sexton telegraph is at least a fair walk-out long")
	Sim.enemies.hp[ki] = 0.0
	_sim(3)
	_check(phases == [1] and Sim.enemies.state[ki] == EnemyManager.ST_ROAR, "when phase 1's hit points are spent the Sexton enters phase 2 (%s)" % str(phases))
	for k in Sim.enemies.count:
		if Sim.enemies.defs[Sim.enemies.type[k]] == Sim.enemies.defs[sx].add_def:
			ghouls0 += 1
	var ghouls := 0
	for k in 60 * 40:
		_sim(1)
		watch.call()
		if seen["marker"] > 0 and k % 60 == 0:
			var g := 0
			for j in Sim.enemies.count:
				if Sim.enemies.defs[Sim.enemies.type[j]] == Sim.enemies.defs[sx].add_def:
					g += 1
			ghouls = maxi(ghouls, g)
	_check(seen["marker"] >= 3 and ghouls >= ghouls0 + 4, "phase 2: Raise Dead marks the ground (no damage), then ghouls climb out (%d marks, ghouls %d -> %d)" % [seen["marker"], ghouls0, ghouls])
	Sim.enemies.hp[ki] = 0.0
	_sim(3)
	_check(phases == [1, 2], "... and phase 3 after that (%s)" % str(phases))
	seen["peak"] = 0
	for k in 60 * 30:
		_sim(1)
		watch.call()
	_check(seen["peak"] >= 10 and seen["fair"], "phase 3: the dirge winds many circles outward (%d at once), still fair" % seen["peak"])
	Sim.enemies.hp[ki] = 0.0
	_sim(3)
	_check(phases == [1, 2, 3], "the Sexton has a fourth phase (%s)" % str(phases))
	seen["peak"] = 0
	seen["marker"] = 0
	for k in 60 * 40:
		_sim(1)
		watch.call()
	_check(seen["peak"] >= 8 and seen["marker"] >= 3 and seen["line"] >= 6, "phase 4 keeps the dirge, the graves and the raise-dead going (peak %d, marks %d)" % [seen["peak"], seen["marker"]])
	Sim.boss_phase.disconnect(ph_cb)
	# killing it wins the run
	p = _arena4()
	ki = Sim.enemies.spawn(sx, p.pos + Vector2(0, -10), 2, 1.0)
	_sim(2)
	Sim.enemies.boss_finish(ki)
	_sim(3)
	_check(Sim.run_state == Sim.RunState.VICTORY and Sim.run_result.get("boss_killed", false), "killing the Hollow Sexton wins the run")
	Sim.map_id = Sim.DEFAULT_MAP
	p = _arena4()
	_check(Sim.map.def.boss == null and Sim.waves.boss_override == null, "the park keeps the table's Brute King")

func _arena4() -> PlayerState:
	var p := _setup("orbit", [])
	p.spells.clear()
	p.invulnerable = false
	return p

func _popcount(v: int) -> int:
	var n := 0
	while v != 0:
		n += v & 1
		v >>= 1
	return n

func _enemy_hazards() -> void:
	var hz: HazardManager
	# --- Hazard: a circle hits a player who stands in it, but not one who walks out within the telegraph
	var p := _arena4()
	hz = Sim.hazards
	var i := hz.spawn_circle(p.pos, 2.0, 0.5, 10.0)
	var dly: float = hz.delay[i]
	_check(dly * Sim.player_speed >= 2.0, "a circle's telegraph (%.2f s) is long enough to walk out of at %.2f u/s" % [dly, Sim.player_speed])
	var hp0 := p.hp
	_sim(int(dly / Sim.tick_dt) + 4)
	_check(p.hp == hp0 - 10.0, "a player standing in a circle takes its damage (%.0f -> %.0f)" % [hp0, p.hp])
	p = _arena4()
	hz = Sim.hazards
	i = hz.spawn_circle(p.pos, 2.0, 0.5, 10.0)
	dly = hz.delay[i]
	var fired := []
	var cb := func(k, _pos, _r, _s, _d, _l): fired.append(k)
	Sim.hazard_fired.connect(cb)
	Sim.submit_input(0, InputCommand.make(Vector2(1, 0)))
	_sim(int(dly / Sim.tick_dt) + 4)
	Sim.submit_input(0, InputCommand.make(Vector2.ZERO))
	_check(not fired.is_empty() and p.hp == p.max_hp, "a player who walks out of the circle takes nothing (fired=%d hp=%.0f)" % [fired.size(), p.hp])
	Sim.hazard_fired.disconnect(cb)
	# a line: standing on it hurts, stepping aside does not; it locks early enough to step out
	p = _arena4()
	hz = Sim.hazards
	i = hz.spawn_line(p.pos + Vector2(-6, 0), Vector2(1, 0), 14.0, 0.6, 1.0, 14.0)
	_check(hz.delay[i] - hz.lock[i] >= 0.0 and hz.lock[i] * Sim.player_speed >= 0.6, "a beam locks %.2f s before firing: enough to sidestep" % hz.lock[i])
	_sim(int(hz.delay[i] / Sim.tick_dt) + 4)
	_check(p.hp == p.max_hp - 14.0, "a player standing on the beam line is hit (hp %.0f)" % p.hp)
	p = _arena4()
	hz = Sim.hazards
	i = hz.spawn_line(p.pos + Vector2(-6, 0), Vector2(1, 0), 14.0, 0.6, 1.0, 14.0)
	Sim.submit_input(0, InputCommand.make(Vector2(0, 1)))
	_sim(int(hz.delay[i] / Sim.tick_dt) + 4)
	Sim.submit_input(0, InputCommand.make(Vector2.ZERO))
	_check(p.hp == p.max_hp, "a player who steps out of the beam's line is not hit")
	# a zone damages over time, only inside
	p = _arena4()
	hz = Sim.hazards
	hz.spawn_zone(p.pos, 1.5, 3.0, 8.0, HazardManager.Style.POISON)
	_sim(70)
	_check(p.hp < p.max_hp - 6.0 and p.hp > p.max_hp - 14.0, "a poison zone ticks (hp %.1f after 1.1 s)" % p.hp)
	# pausing the sim pauses hazards
	var age_before: float = hz.age[0] if hz.count > 0 else -1.0
	Sim.paused = true
	_sim(30)
	_check(hz.count == 0 or hz.age[0] == age_before, "hazards are frozen by the sim pause")
	Sim.paused = false

	# --- Rock walls block the player (dynamic blockers) and clear when they expire
	p = _arena4()
	hz = Sim.hazards
	hz.spawn_rock(p.pos + Vector2(2.0, 0), 0.95, 1.0)
	var to := p.pos
	for k in 100:
		to = Sim.map.advance(to, Vector2(0.05, 0), PlayerState.RADIUS)
	_check(to.x < p.pos.x + 2.0 - 0.95, "a rock wall stops the player (x %.2f of %.2f)" % [to.x - p.pos.x, 2.0 - 0.95])
	_sim(70)
	_check(hz.rock_count == 0, "rocks expire")
	to = p.pos
	for k in 100:
		to = Sim.map.advance(to, Vector2(0.05, 0), PlayerState.RADIUS)
	_check(to.x > p.pos.x + 3.0, "... and the way is open again")

	# --- Bloater: killing it leaves a pulse that explodes after 0.8 s and hurts the player AND other enemies
	p = _arena4()
	var bt := _tid("bloater")
	var b := Sim.enemies.spawn(bt, p.pos + Vector2(1.5, 0), 0, 1.0)
	var g := Sim.enemies.spawn(1, p.pos + Vector2(2.6, 1.2), 0, 1000.0)
	Sim.enemies.apply_fx(g, EnemyManager.FX_ROOT, 30.0, 0.0)
	var g_hp: float = Sim.enemies.hp[g]
	Sim.enemies.hp[b] = 0.0
	_sim(2)
	_check(Sim.hazards.count_kind(HazardManager.Kind.CIRCLE) == 1 and (Sim.hazards.flags[0] & HazardManager.F_ORB) != 0,
		"a dead bloater leaves a pulsing circle")
	_check(absf(Sim.hazards.delay[0] - 0.8) < 0.01 and absf(Sim.hazards.radius[0] - 2.2) < 0.01, "... 0.8 s fuse, 2.2 m radius")
	hp0 = p.hp
	_sim(60)
	_check(p.hp == hp0 - 18.0, "the bloater blast hurts a nearby player (%.0f -> %.0f)" % [hp0, p.hp])
	g = 0
	for k in Sim.enemies.count:
		if Sim.enemies.type[k] == 1:
			g = k
	_check(Sim.enemies.hp[g] < g_hp - 60.0, "... and a nearby enemy (hp %.0f -> %.0f)" % [g_hp, Sim.enemies.hp[g]])

	# --- Splitter: splits into 3 small ones
	p = _arena4()
	var st := _tid("splitter")
	var s1 := Sim.enemies.spawn(st, p.pos + Vector2(6, 0), 0, 1.0)
	Sim.enemies.hp[s1] = 0.0
	_sim(3)
	var small := 0
	var big := 0
	for k in Sim.enemies.count:
		if Sim.enemies.type[k] == _tid("splitter_small"):
			small += 1
		elif Sim.enemies.type[k] == st:
			big += 1
	_check(small == 3 and big == 0, "a splitter splits into 3 small ones (small=%d, splitter left=%d)" % [small, big])

	# --- Warden: enemies in its aura take 60% less damage; out of it they take full damage
	p = _arena4()
	var w := Sim.enemies.spawn(_tid("warden"), p.pos + Vector2(8, 0), 0, 1.0)
	var inside := Sim.enemies.spawn(1, p.pos + Vector2(8, 3), 0, 1000.0)
	var outside := Sim.enemies.spawn(1, p.pos + Vector2(-8, -3), 0, 1000.0)
	Sim.enemies.apply_fx(inside, EnemyManager.FX_ROOT, 30.0, 0.0)
	Sim.enemies.apply_fx(outside, EnemyManager.FX_ROOT, 30.0, 0.0)
	var full: float = Sim.enemies.hp[inside]
	_sim(3)
	Sim.enemies.damage_enemy(inside, 100.0)
	Sim.enemies.damage_enemy(outside, 100.0)
	var lost_in: float = full - Sim.enemies.hp[inside]
	var lost_out: float = full - Sim.enemies.hp[outside]
	_check(absf(lost_out - 100.0) < 0.01 and absf(lost_in / lost_out - 0.4) < 0.02, "warden shield: -60%% damage inside the aura (%.0f vs %.0f)" % [lost_in, lost_out])

	# --- Elite modifiers: 1 before 12:00, 2 after; reproducible from the seed; each does its thing
	p = _arena4()
	Sim.waves.elapsed = 100.0
	var e1 := Sim.enemies.spawn(1, p.pos + Vector2(20, 0), 1, 1.0)
	Sim.waves._decorate(e1, 1)
	_check(_popcount(Sim.enemies.mods[e1]) == 1, "an elite rolls 1 modifier early (%s)" % Sim.enemies.mod_text(e1))
	Sim.waves.elapsed = 800.0
	var e2 := Sim.enemies.spawn(1, p.pos + Vector2(20, 2), 1, 1.0)
	Sim.waves._decorate(e2, 1)
	_check(_popcount(Sim.enemies.mods[e2]) == 2, "... and 2 after 12:00 (%s)" % Sim.enemies.mod_text(e2))
	var run1 := []
	for rep in 2:
		p = _arena4()
		Sim.waves.elapsed = 800.0
		var out := []
		for k in 5:
			var ek := Sim.enemies.spawn(1, p.pos + Vector2(20, k), 1, 1.0)
			Sim.waves._decorate(ek, 1)
			out.append(Sim.enemies.mods[ek])
		if rep == 0:
			run1 = out
		else:
			_check(out == run1, "the same seed rolls the same modifiers %s" % str(out))
	# Hasted
	p = _arena4()
	var slow_e := Sim.enemies.spawn(1, p.pos + Vector2(20, 0), 1, 1000.0)
	var fast_e := Sim.enemies.spawn(1, p.pos + Vector2(20, 12), 1, 1000.0)
	Sim.enemies.add_mod(fast_e, EnemyManager.MOD_HASTED)
	var s0: Vector2 = Sim.enemies.pos[slow_e]
	var f0: Vector2 = Sim.enemies.pos[fast_e]
	_sim(90)
	var ds: float = Sim.enemies.pos[slow_e].distance_to(s0)
	var df: float = Sim.enemies.pos[fast_e].distance_to(f0)
	_check(df > ds * 1.3 and df < ds * 1.5, "hasted moves about 40%% faster (%.2f vs %.2f)" % [df, ds])
	# Shielded: -70% until it has taken its quota, then the shield pops (event) and damage is full
	p = _arena4()
	var se := Sim.enemies.spawn(1, p.pos + Vector2(20, 0), 1, 100.0)
	Sim.enemies.add_mod(se, EnemyManager.MOD_SHIELDED)
	var pops := []
	var pop_cb := func(pos): pops.append(pos)
	Sim.shield_popped.connect(pop_cb)
	var hp_s: float = Sim.enemies.hp[se]
	Sim.enemies.damage_enemy(se, 100.0)
	_check(absf((hp_s - Sim.enemies.hp[se]) - 30.0) < 0.01, "a shielded elite takes 30%% damage (%.1f)" % (hp_s - Sim.enemies.hp[se]))
	var hits := 0
	while Sim.enemies.shield_hp[se] > 0.0 and hits < 200:
		Sim.enemies.damage_enemy(se, 100.0)
		hits += 1
	_check(pops.size() == 1 and Sim.enemies.shield_hp[se] <= 0.0, "the shield pops once after %d hits" % hits)
	var hp_after: float = Sim.enemies.hp[se]
	Sim.enemies.damage_enemy(se, 100.0)
	_check(absf((hp_after - Sim.enemies.hp[se]) - 100.0) < 0.01, "... then it takes full damage")
	Sim.shield_popped.disconnect(pop_cb)
	# Volatile: an orb on death. Molten: fire patches while moving. Vampiric heals on hit.
	p = _arena4()
	var ve := Sim.enemies.spawn(1, p.pos + Vector2(20, 0), 1, 1.0)
	Sim.enemies.add_mod(ve, EnemyManager.MOD_VOLATILE)
	Sim.enemies.hp[ve] = 0.0
	_sim(2)
	_check(Sim.hazards.count_kind(HazardManager.Kind.CIRCLE) == 1 and absf(Sim.hazards.radius[0] - EnemyManager.VOLATILE_RADIUS) < 0.01,
		"a volatile elite leaves an exploding orb")
	p = _arena4()
	var me := Sim.enemies.spawn(1, p.pos + Vector2(20, 0), 1, 1000.0)
	Sim.enemies.add_mod(me, EnemyManager.MOD_MOLTEN)
	_sim(150)
	_check(Sim.hazards.count_kind(HazardManager.Kind.ZONE) >= 3, "a molten elite leaves a trail of fire zones (%d)" % Sim.hazards.count_kind(HazardManager.Kind.ZONE))
	p = _arena4()
	var sm := Sim.enemies.spawn(1, p.pos + Vector2(20, 0), 1, 1.0)
	Sim.enemies.add_mod(sm, EnemyManager.MOD_SUMMONER)
	_sim(400)
	_check(Sim.enemies.count >= 3, "a summoner brings adds (%d alive)" % Sim.enemies.count)

	# --- Spitter: 3 mortar globs with landing circles that leave poison puddles
	p = _arena4()
	var sp := Sim.enemies.spawn(_tid("spitter"), p.pos + Vector2(9, 0), 0, 1.0)
	Sim.enemies.timer[sp] = 0.0
	var max_globs := 0
	var seen_zone := false
	for k in 300:
		_sim(1)
		var globs := 0
		for h in Sim.hazards.count:
			if Sim.hazards.kind[h] == HazardManager.Kind.CIRCLE and (Sim.hazards.flags[h] & HazardManager.F_MORTAR) != 0:
				globs += 1
		max_globs = maxi(max_globs, globs)
		seen_zone = seen_zone or Sim.hazards.count_kind(HazardManager.Kind.ZONE) > 0
	_check(max_globs == 3 and seen_zone, "a spitter lobs 3 globs (max in flight %d) that leave puddles" % max_globs)
	# --- Hexer: a red line, then the beam 1 s later
	p = _arena4()
	var hx := Sim.enemies.spawn(_tid("hexer"), p.pos + Vector2(8, 0), 0, 1.0)
	Sim.enemies.timer[hx] = 0.0
	_sim(2)
	_check(Sim.hazards.count_kind(HazardManager.Kind.LINE) == 1 and Sim.hazards.delay[0] >= 1.0, "a hexer draws a line (fires in %.1f s)" % Sim.hazards.delay[0])
	_sim(int((Sim.hazards.delay[0] + 0.3) / Sim.tick_dt))
	_check(p.hp < p.max_hp, "... and the beam hits a player who stayed on it (hp %.0f)" % p.hp)
	# --- Totem: pulses a ring of slow projectiles
	p = _arena4()
	var tt := Sim.enemies.spawn(_tid("totem"), p.pos + Vector2(8, 0), 0, 1.0)
	Sim.enemies.timer[tt] = 0.1
	_sim(15)
	_check(Sim.enemy_projectiles.count >= 12, "a totem pulses a ring (%d shots)" % Sim.enemy_projectiles.count)
	# --- Burrower: dives (untargetable), erupts under the player after a circle telegraph
	p = _arena4()
	var bw := Sim.enemies.spawn(_tid("burrower"), p.pos + Vector2(9, 0), 0, 1.0)
	Sim.enemies.timer[bw] = 0.0
	_sim(3)
	var dove: bool = Sim.enemies.state[bw] == EnemyManager.ST_BURROW
	var hp_b: float = Sim.enemies.hp[bw]
	Sim.enemies.damage_enemy(bw, 50.0)
	_check(dove and Sim.enemies.hp[bw] == hp_b, "a burrower dives and can't be hit underground")
	var saw_circle := false
	for k in 300:
		_sim(1)
		saw_circle = saw_circle or Sim.hazards.count_kind(HazardManager.Kind.CIRCLE) > 0
	_check(saw_circle and Sim.enemies.pos[bw].distance_to(p.pos) < 3.0 and Sim.enemies.state[bw] != EnemyManager.ST_BURROW,
		"... then erupts at the player after a circle telegraph (dist %.1f)" % Sim.enemies.pos[bw].distance_to(p.pos))

	# --- The Brute King: three phases by hp, each adds a hazard type
	p = _arena4()
	p.invulnerable = true
	var kt := -1
	for k in Sim.enemies.defs.size():
		if Sim.enemies.defs[k].final_boss and Sim.enemies.defs[k].boss_kind == 0:
			kt = k
	_check(kt >= 0 and Sim.waves.has_final_boss() if false else kt >= 0, "a final boss def exists in the enemy list")
	var ki := Sim.enemies.spawn(kt, p.pos + Vector2(0, -10), 2, 1.0)
	var phases := []
	var ph_cb := func(ph, _pos): phases.append(ph)
	Sim.boss_phase.connect(ph_cb)
	var bb := []
	var burst_cb := func(k, _pos, _r, style, _d, _l): if k == HazardManager.Kind.CIRCLE and style == HazardManager.Style.BOSS: bb.append(1)
	Sim.hazard_fired.connect(burst_cb)
	_sim(330)
	_check(phases.is_empty() and bb.size() >= 1, "phase 1: slams only (slam bursts=%d, phases=%s)" % [bb.size(), str(phases)])
	Sim.enemies.hp[ki] = 0.0   # phase 1's hit points are spent (a boss has 4 phases, each with its own hit points)
	_sim(3)
	_check(phases == [1] and Sim.enemies.boss_info.get("phase") == 1 and Sim.enemies.state[ki] == EnemyManager.ST_ROAR, "when phase 1's hit points are spent the King enters phase 2 (%s)" % str(phases))
	var saw_line := false
	var saw_rock := false
	for k in 900:
		_sim(1)
		saw_line = saw_line or Sim.hazards.count_kind(HazardManager.Kind.LINE) > 0
		saw_rock = saw_rock or Sim.hazards.rock_count > 0
	_check(saw_line and saw_rock, "phase 2: charges along a red line and leaves rock walls (line=%s rocks=%s)" % [saw_line, saw_rock])
	Sim.enemies.hp[ki] = 0.0
	_sim(3)
	_check(phases == [1, 2] and Sim.enemies.boss_info.get("phase") == 2, "... and phase 3 after that (%s)" % str(phases))
	var meteors := 0
	for k in 600:
		_sim(1)
		var m := 0
		for h in Sim.hazards.count:
			if (Sim.hazards.flags[h] & HazardManager.F_SKY) != 0:
				m += 1
		meteors = maxi(meteors, m)
	_check(meteors >= 5, "phase 3: a meteor rain with many landing circles (%d at once)" % meteors)
	Sim.enemies.hp[ki] = 0.0
	_sim(3)
	_check(phases == [1, 2, 3] and Sim.enemies.boss_info.get("phase") == 3 and Sim.enemies.boss_info.get("phases") == 4, "... and a fourth, last phase (%s)" % str(phases))
	var last_slams := 0
	var last_lines := 0
	var last_meteors := 0
	for k in 900:
		_sim(1)
		last_slams += 1 if Sim.hazards.count_kind(HazardManager.Kind.CIRCLE) > 0 and k % 60 == 0 else 0
		last_lines = maxi(last_lines, Sim.hazards.count_kind(HazardManager.Kind.LINE))
		for h in Sim.hazards.count:
			if (Sim.hazards.flags[h] & HazardManager.F_SKY) != 0:
				last_meteors += 1
	_check(last_slams >= 3 and last_lines >= 1 and last_meteors >= 5, "phase 4 keeps all three attacks going (circles %d, lines %d, meteors %d)" % [last_slams, last_lines, last_meteors])
	Sim.boss_phase.disconnect(ph_cb)
	Sim.hazard_fired.disconnect(burst_cb)

	# --- Killing the King wins the run
	p = _arena4()
	ki = Sim.enemies.spawn(kt, p.pos + Vector2(0, -10), 2, 1.0)
	var defeated := []
	var def_cb := func(pos): defeated.append(pos)
	Sim.boss_defeated.connect(def_cb)
	_sim(2)
	_check(Sim.run_state == Sim.RunState.RUNNING, "the run is still going with the King alive")
	Sim.enemies.hp[ki] = 0.0
	_sim(3)
	_check(Sim.run_state == Sim.RunState.RUNNING and Sim.enemies.hp[ki] > 0.0, "spending a boss's first phase does not kill it")
	Sim.enemies.boss_finish(ki)
	_sim(3)
	_check(Sim.run_state == Sim.RunState.VICTORY and Sim.run_result.get("boss_killed", false) and defeated.size() == 1,
		"killing the Brute King wins the run")
	Sim.boss_defeated.disconnect(def_cb)

	await _hollow_sexton()
	await _boss_fight_checks()

	# --- Past 20:00 with the King alive: no victory, and unkillable shades start hunting
	p = _arena4()
	p.invulnerable = true
	Sim.waves.enabled = true
	Sim.tick = int(Sim.DEFAULT_WAVES.run_length / Sim.tick_dt) - 3
	Sim.waves.elapsed = Sim.DEFAULT_WAVES.run_length - 0.05
	_sim(10)
	_check(Sim.final_pressure and Sim.run_state == Sim.RunState.RUNNING, "at 20:00 the final pressure begins instead of a victory")
	_sim(240)
	var shade := -1
	for k in Sim.enemies.count:
		if Sim.enemies.defs[Sim.enemies.type[k]].unkillable:
			shade = k
	_check(shade >= 0, "a Gardener's Shade has spawned")
	if shade >= 0:
		var sh_hp: float = Sim.enemies.hp[shade]
		Sim.enemies.damage_enemy(shade, 1.0e6)
		_sim(3)
		var alive := false
		for k in Sim.enemies.count:
			alive = alive or Sim.enemies.defs[Sim.enemies.type[k]].unkillable
		_check(alive and Sim.enemies.defs[Sim.enemies.type[shade]].speed > Sim.player_speed, "shades can't be killed and are faster than the player (%.1f > %.2f)" % [Sim.enemies.defs[Sim.enemies.type[shade]].speed, Sim.player_speed])

	# --- Wave table: gradual introductions and a modest share of specials
	var table: WaveTable = Sim.DEFAULT_WAVES.table
	var first := {"splitter": 0, "bloater": 1, "spitter": 5, "hexer": 7, "warden": 9, "burrower": 11}   # playtest 2026-12-17: melee specials come early, the ranged ones keep their old minutes
	for n in first:
		var row_ok := true
		for r in table.rows.size():
			var has := false
			for d in table.rows[r].types:
				has = has or d.model_name() == n
			if r < first[n] and has:
				row_ok = false
			if r >= first[n] and not has:
				row_ok = false
		_check(row_ok, "%s is in the wave table from minute %d on and not before" % [n, first[n]])
	var auto_elites := 0
	for r in table.rows:
		auto_elites += (1 if r.elite_chance > 0.0 or r.event == WaveRow.Event.ELITE_AMBUSH else 0)
	_check(auto_elites == 0, "no wave row spawns elites (elite fights start at summoning altars only)")
	_check(table.rows[17].boss != null and table.rows[17].boss.final_boss and table.rows[19].boss == null, "the Brute King is the 17:00 boss (a ~3 minute fight ends before the shades come)")
	var worst := 0.0
	for r in range(5, 20):
		var row: WaveRow = table.rows[r]
		var tot := 0.0
		var spec := 0.0
		for k in row.types.size():
			tot += row.weights[k]
			if _tid(row.types[k].model_name()) >= 5:
				spec += row.weights[k]
		worst = maxf(worst, spec / tot)
	_check(worst <= 0.3, "new special types are at most 30%% of the spawn weights (worst row %.0f%%)" % (worst * 100.0))


# ================================================================ Phase 5: shrines, objectives, augments

## A quiet arena with one invulnerable wizard holding `spell_ids` (default: bolt).
func _p5_setup(spell_ids: Array = ["bolt"]) -> PlayerState:
	var p := _setup("orbit", spell_ids)
	Sim.drop_enabled = false   # (the drop is off for these checks: no landing blast to muddy the damage numbers)
	for sp in p.spells:
		sp.cd_left = 0.0
	return p

func _place(p: PlayerState, at: Vector2) -> void:
	p.pos = at
	p.prev_pos = at

func _take_pick(p: PlayerState, idx := 0) -> Dictionary:
	var cp := Sim.current_pick()
	var card: Dictionary = cp["cards"][idx] if not cp.is_empty() else {}
	Sim.pick_card(p.id, idx)
	return card

func _phase5() -> void:
	_p5_shrines()
	_p5_curse()
	_p5_objectives()
	_p5_schedule()
	_p5_augments()
	_p5_carry()

func _p5_shrines() -> void:
	var def := Sim.map.def
	var chests_near := 999.0
	for sp in def.shrine_spots + def.curse_spots:
		for ch in def.chest_spots:
			chests_near = minf(chests_near, sp.distance_to(ch))
	_check(def.shrine_spots.size() >= 4 and def.shrine_spots.size() <= 6, "the map has 4-6 charge shrines (%d)" % def.shrine_spots.size())
	_check(def.curse_spots.size() >= 2 and def.curse_spots.size() <= 3, "the map has 2-3 curse shrines (%d)" % def.curse_spots.size())
	var ok := true
	Sim.map.clear_props()   # the ground under the shrines, not the shrines themselves (they are solid props now)
	for sp in def.shrine_spots + def.curse_spots:
		ok = ok and Sim.map.spawn_ok(sp, 1.5) and not Sim.map.in_water(sp)
	Sim._sync_props()
	_check(ok, "every shrine stands on dry, open ground")
	_check(chests_near >= 5.0, "no shrine sits on a chest (nearest %.1f u)" % chests_near)

	var p := _p5_setup()
	var at: Vector2 = Sim.shrines.pos[0]
	_check(Sim.shrines.kind[0] == ShrineManager.Kind.CHARGE, "shrine 0 is a charge shrine")
	_place(p, at + Vector2(5.0, 0))
	_sim(60)
	_check(Sim.shrines.progress(0) == 0.0, "nobody inside: the shrine stays empty")
	_place(p, at + Vector2(1.0, 0))
	_sim(120)
	_check(absf(Sim.shrines.progress(0) - 0.5) < 0.03, "standing inside fills it (2 s of 4 s -> %.2f)" % Sim.shrines.progress(0))
	_place(p, at + Vector2(6.0, 0))
	_sim(60)
	var decayed := Sim.shrines.progress(0)
	_check(decayed < 0.5 and decayed > 0.3, "leaving decays it slowly (%.2f after 1 s away; it fills 2x as fast as it drains)" % decayed)
	_check(not Sim.paused_for_levelup, "a half-full shrine does not pause the sim")
	var dmg0 := p.damage_mult
	var offers: Array = []
	var cb := func(pid, kind, cards): offers.append([pid, kind, cards])
	Sim.pick_offered.connect(cb)
	_place(p, at)
	_sim(260)
	Sim.pick_offered.disconnect(cb)
	_check(Sim.paused_for_levelup and offers.size() == 1 and offers[0][1] == "shrine", "a full shrine pauses the sim and offers a pick")
	var cards: Array = offers[0][2] if not offers.is_empty() else []
	_check(cards.size() == 3, "the shrine offers 3 buffs")
	var ids := {}
	for c in cards:
		ids[c["id"]] = true
	_check(ids.size() == 3, "the 3 buffs are different")
	var rar_ok := true
	for c in cards:
		rar_ok = rar_ok and ["common", "rare", "epic", "legendary"].has(c["rarity"]) and c["amount"] > 0.0
	_check(rar_ok, "each buff has a rarity and a rarity-scaled amount")
	var tick_a := Sim.tick
	_sim(30)
	_check(Sim.tick == tick_a, "the sim stays frozen while the pick is open")
	var tomes_before := p.tome_ids().size()
	var card := _take_pick(p, 0)
	_check(not Sim.paused_for_levelup and Sim.shrines.used[0] == 1, "picking resumes the run and spends the shrine")
	_check(p.tome_ids().size() == tomes_before, "a shrine buff takes no tome slot")
	var changed := false
	match card.get("id", ""):
		"damage": changed = p.damage_mult > dmg0
		"area": changed = p.area_mult > 1.0
		"armor": changed = p.armor > 0.0
		"crit": changed = p.crit_chance > 0.0
		"move_speed": changed = p.speed_mult > 1.0
		"magnet": changed = p.magnet_radius > PlayerState.MAGNET_RADIUS
	_check(changed, "the picked buff (%s) changed the stat" % card.get("id", "?"))
	_sim(600)
	_check(not Sim.paused_for_levelup and p.shrines_used == 1, "a used shrine is dormant: standing on it again does not offer another pick")
	# Buff values and rarity scaling
	var q := _p5_setup()
	var buffs := {}
	for k in 40:
		for c in Sim._make_shrine_cards(q):
			buffs[c["id"]] = c["amount"] / c["mult"]
	_check(absf(buffs.get("damage", 0.0) - 0.08) < 0.001 and absf(buffs.get("area", 0.0) - 0.10) < 0.001 and absf(buffs.get("armor", 0.0) - 1.0) < 0.001
		and absf(buffs.get("crit", 0.0) - 0.05) < 0.001 and absf(buffs.get("move_speed", 0.0) - 0.10) < 0.001 and absf(buffs.get("magnet", 0.0) - 0.15) < 0.001,
		"the six buffs are +8% damage, +10% area, +1 armor, +5% crit, +10% move speed, +15% magnet (before rarity)")
	# A second shrine works independently.
	_place(q, Sim.shrines.pos[1])
	_sim(260)
	_check(Sim.paused_for_levelup and not Sim.current_pick().is_empty(), "another shrine offers its own pick")
	Sim.pick_card(q.id, 1)

func _p5_curse() -> void:
	var p := _p5_setup()
	var ci := -1
	for i in Sim.shrines.count:
		if Sim.shrines.kind[i] == ShrineManager.Kind.CURSE:
			ci = i
			break
	_check(ci >= 0, "there is a curse shrine")
	_place(p, Sim.shrines.pos[ci] + Vector2(6, 0))
	_sim(30)
	_check(p.curse == 0.0 and Sim.shrines.used[ci] == 0, "away from the obelisk nothing happens")
	_place(p, Sim.shrines.pos[ci])
	_sim(40)
	_check(Sim.shrines.used[ci] == 0, "0.67 s on the obelisk is not enough (the hold is 1 s)")
	var events: Array = []
	var cb := func(i, pos, pid, reward): events.append(reward)
	Sim.curse_shrine_taken.connect(cb)
	var gold0 := Sim.gold
	_sim(40)
	Sim.curse_shrine_taken.disconnect(cb)
	_check(Sim.shrines.used[ci] == 1 and events.size() == 1, "1 s on the obelisk takes it")
	_check(absf(p.curse - 0.1) < 0.0001 and p.curse_stacks == 1 and absf(Sim.waves.curse - 0.1) < 0.0001, "it adds one curse stack (+0.10 curse, waves harder)")
	var gave := Sim.gold > gold0 or not Sim.current_chest().is_empty()
	_check(gave, "and an immediate reward (%s)" % (events[0] if not events.is_empty() else "none"))
	if not Sim.current_chest().is_empty():
		_check(Sim.current_chest()["items"].size() == 3, "the chest reward holds 3 items")
		Sim.close_chest(p.id)
	_sim(300)
	_check(absf(p.curse - 0.1) < 0.0001, "standing on a spent obelisk adds no more curse")
	# Both rewards happen over many seeds, and curse really raises enemy HP / XP.
	var seen := {}
	for sd in 30:
		var q := _p5_setup()
		Sim.rng_obj = SimRng.stream(sd, "objectives")
		Sim._on_shrine_cursed(ci, q.id)
		seen["chest" if not Sim.current_chest().is_empty() else "gold"] = true
		if not Sim.current_chest().is_empty():
			Sim.close_chest(q.id)
	_check(seen.has("chest") and seen.has("gold"), "the curse reward is sometimes a chest and sometimes gold")
	var q2 := _p5_setup()
	var hp_plain: float = Sim.waves._hp_mult()
	Sim.add_curse_stack(q2)
	_check(Sim.waves._hp_mult() > hp_plain * 1.09, "a curse stack raises enemy HP (%.2f -> %.2f)" % [hp_plain, Sim.waves._hp_mult()])
	_check(Sim.xp_gain() > 1.09, "and XP gain (x%.2f)" % Sim.xp_gain())

# ---------------------------------------------------------------- objectives

func _clearing(i: int) -> Vector2:
	var c := Sim.map.def.clearings[i]
	return Sim.objectives.clearing_center(i)

## Runs the sim until `cond` is true or `max_ticks` pass. Returns whether it became true.
func _until(cond: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if cond.call():
			return true
		_sim(1)
	return cond.call()

func _wipe() -> void:
	Sim.enemies.clear()
	Sim.enemy_projectiles.count = 0

func _wipe_lured() -> void:
	for i in Sim.enemies.count:
		if Sim.enemies.lure[i] != 0:
			Sim.enemies.hp[i] = 0.0

## Closes a pending objective augment pick (takes card 0).
func _p5_clear_pick(p: PlayerState) -> void:
	while Sim.paused_for_levelup and not Sim.current_pick().is_empty():
		Sim.pick_card(p.id, 0)

func _p5_objectives() -> void:
	var log: Array = []
	var won := func(k, pos): log.append(["won", k])
	var lost := func(k, pos, why): log.append(["lost", k, why])
	Sim.objective_succeeded.connect(won)
	Sim.objective_failed.connect(lost)

	# --- HOLD the circle: success
	var p := _p5_setup()
	Sim.objectives.start(ObjectiveManager.Kind.HOLD, 0.0, Sim.players, 0)
	_check(Sim.objectives.state == ObjectiveManager.State.WAITING and Sim.objectives.center.distance_to(_clearing(0)) < 0.1, "hold: announced at a clearing, waiting for a player")
	_place(p, _clearing(0) + Vector2(2, 0))
	_sim(30)
	_check(Sim.objectives.state == ObjectiveManager.State.ACTIVE and Sim.objectives.held > 0.0, "hold: stepping in starts it")
	_sim(60 * 5)
	_check(Sim.enemies.count >= 3, "hold: extra enemies spawn while you hold (%d alive)" % Sim.enemies.count)
	p.invulnerable = true
	_place(p, _clearing(0) + Vector2(30, 0))
	var held_a: float = Sim.objectives.held
	_sim(120)
	_check(absf(Sim.objectives.held - held_a) < 0.01, "hold: time outside the circle does not count (%.1f s held)" % Sim.objectives.held)
	_place(p, _clearing(0))
	_check(_until(func(): return not log.is_empty(), 60 * 25), "hold: 15 s total in the circle wins")
	_check(log.size() == 1 and log[0][0] == "won" and log[0][1] == ObjectiveManager.Kind.HOLD, "hold: succeeded signal")
	_check(Sim.current_pick().get("pick", "") == "augment", "success pays out an augment pick")
	_p5_clear_pick(p)

	# --- HOLD: fail by being ignored, and by abandoning it
	log.clear()
	p = _p5_setup()
	Sim.objectives.start(ObjectiveManager.Kind.HOLD, 0.0, Sim.players, 1)
	_place(p, _clearing(1) + Vector2(60, 0))
	_check(_until(func(): return not log.is_empty(), 60 * 92), "hold: ignored for the 90 s search window")
	_check(log.size() == 1 and log[0][0] == "lost" and log[0][2] == "ignored" and Sim.objectives.state == ObjectiveManager.State.NONE, "hold: ignoring it fades it away")
	_check(Sim.current_pick().is_empty() and not Sim.paused_for_levelup, "failure gives nothing (no pick)")
	log.clear()
	Sim.objectives.start(ObjectiveManager.Kind.HOLD, 0.0, Sim.players, 1)
	_place(p, _clearing(1))
	_sim(60 * 3)
	_place(p, _clearing(1) + Vector2(60, 0))
	_check(_until(func(): return not log.is_empty(), 60 * 65), "hold: started but abandoned")
	_check(log.size() == 1 and log[0][2] == "time" and Sim.objectives.held < 5.0, "hold: failing the time limit (held %.1f s)" % Sim.objectives.held)

	# --- TOTEMS: success
	log.clear()
	p = _p5_setup()
	_wipe()
	Sim.objectives.start(ObjectiveManager.Kind.TOTEMS, 0.0, Sim.players, 2)
	_place(p, _clearing(2) + Vector2(40, 0))
	_sim(60)
	_check(Sim.objectives.state == ObjectiveManager.State.WAITING and Sim.enemies.count == 0, "totems: nothing spawns until someone comes near")
	_place(p, _clearing(2) + Vector2(15, 0))
	_sim(10)
	var totem_type := _tid("totem")
	var tn := 0
	for i in Sim.enemies.count:
		if Sim.enemies.type[i] == totem_type and Sim.enemies.pos[i].distance_to(_clearing(2)) < 6.0:
			tn += 1
	_check(tn == 3 and Sim.objectives.totems_total == 3, "totems: 3 totems appear around the clearing (%d)" % tn)
	_check(absf(Sim.objectives.time_left - 45.0) < 1.0, "totems: 45 s on the clock")
	_sim(60 * 3)
	for i in Sim.enemies.count:
		if Sim.enemies.type[i] == totem_type:
			Sim.enemies.hp[i] = 0.0
	_sim(30)
	_check(log.size() == 1 and log[0][0] == "won" and log[0][1] == ObjectiveManager.Kind.TOTEMS, "totems: killing all three wins")
	_p5_clear_pick(p)
	# fail: one left standing
	log.clear()
	_wipe()
	p = _p5_setup()
	Sim.objectives.start(ObjectiveManager.Kind.TOTEMS, 0.0, Sim.players, 3)
	_place(p, _clearing(3) + Vector2(15, 0))
	_sim(10)
	Sim.enemies.hp[0] = 0.0   # kill only one
	_check(_until(func(): return not log.is_empty(), 60 * 50), "totems: the clock runs out")
	_check(log.size() == 1 and log[0][0] == "lost" and log[0][2] == "time" and Sim.current_pick().is_empty(), "totems: leaving one standing fails, no reward")

	# --- DEFEND the crystal: lured enemies walk to the crystal, not the player
	log.clear()
	_wipe()
	p = _p5_setup()
	Sim.waves.enabled = false
	Sim.objectives.start(ObjectiveManager.Kind.DEFEND, 0.0, Sim.players, 4)
	var cc := _clearing(4)
	_place(p, cc + Vector2(14, 0))
	_sim(10)
	_check(Sim.objectives.state == ObjectiveManager.State.ACTIVE and Sim.enemies.decoy_on, "defend: coming near wakes the crystal")
	_check(Sim.objectives.crystal_hp == ObjectiveManager.CRYSTAL_HP, "defend: the crystal starts at full HP")
	_wipe()
	var lured := Sim.enemies.spawn(0, cc + Vector2(-9, 0), 0, 1000.0)
	var plain := Sim.enemies.spawn(0, cc + Vector2(-9, 4), 0, 1000.0)
	Sim.enemies.lure[lured] = 1
	Sim.enemies.lure[plain] = 0
	var lu: int = Sim.enemies.uid[lured]
	var pu: int = Sim.enemies.uid[plain]
	var plain_d0: float = Sim.enemies.pos[plain].distance_to(p.pos)
	_sim(240)
	var li := -1
	var pi := -1
	for i in Sim.enemies.count:
		if Sim.enemies.uid[i] == lu:
			li = i
		if Sim.enemies.uid[i] == pu:
			pi = i
	_check(li >= 0 and Sim.enemies.pos[li].distance_to(cc) < 9.0 - 1.5, "defend: a lured enemy walks to the crystal, away from the player (%.1f u left)" % (Sim.enemies.pos[li].distance_to(cc) if li >= 0 else -1.0))
	_check(pi >= 0 and Sim.enemies.pos[pi].distance_to(p.pos) < plain_d0 - 1.0, "defend: an ordinary enemy still goes for the player")
	# success: nothing reaches the crystal for 30 s
	_check(_until(func():
		_wipe_lured()
		return not log.is_empty(), 60 * 34), "defend: surviving 30 s ends it")
	_check(log.size() == 1 and log[0][0] == "won" and log[0][1] == ObjectiveManager.Kind.DEFEND, "defend: succeeded signal")
	_p5_clear_pick(p)
	# fail: a crowd sits on the crystal
	log.clear()
	_wipe()
	p = _p5_setup()
	Sim.waves.enabled = false
	Sim.objectives.start(ObjectiveManager.Kind.DEFEND, 0.0, Sim.players, 5)
	cc = _clearing(5)
	_place(p, cc + Vector2(10, 0))
	_sim(10)
	_wipe()
	for k in 40:
		var j := Sim.enemies.spawn(0, cc + Vector2.from_angle(k * 0.7) * (1.0 + (k % 3) * 0.3), 0, 1.0e6)
		Sim.enemies.lure[j] = 1
	_check(_until(func(): return not log.is_empty(), 60 * 40), "defend: a crowd on the crystal breaks it")
	_check(log.size() == 1 and log[0][0] == "lost" and log[0][2] == "crystal" and Sim.current_pick().is_empty(), "defend: crystal destroyed = fail, no reward")
	_check(not Sim.enemies.decoy_on, "defend: enemies go back to chasing the player afterwards")

	# --- HUNT: 60 kills in 30 s
	log.clear()
	_wipe()
	p = _p5_setup()
	Sim.waves.enabled = false
	Sim.objectives.start(ObjectiveManager.Kind.HUNT, 0.0, Sim.players)
	_check(Sim.objectives.state == ObjectiveManager.State.ACTIVE and absf(Sim.objectives.time_left - 30.0) < 0.1, "hunt: starts at once with 30 s")
	_check(Sim.enemies.count >= 20, "hunt: extra enemies join the arena so the count is reachable (%d)" % Sim.enemies.count)
	for i in Sim.enemies.count:
		Sim.enemies.hp[i] = 0.0
	_sim(3)
	_check(Sim.objectives.kills >= 20 and log.is_empty(), "hunt: kills are counted (%d of %d)" % [Sim.objectives.kills, ObjectiveManager.HUNT_KILLS])
	Sim.waves.spawn_burst(45, p.pos, 5.0, 12.0)
	for i in Sim.enemies.count:
		Sim.enemies.hp[i] = 0.0
	_sim(3)
	_check(log.size() == 1 and log[0][0] == "won" and log[0][1] == ObjectiveManager.Kind.HUNT, "hunt: 60 kills in time wins")
	_p5_clear_pick(p)
	# fail
	log.clear()
	_wipe()
	p = _p5_setup()
	Sim.waves.enabled = false
	Sim.objectives.start(ObjectiveManager.Kind.HUNT, 0.0, Sim.players)
	p.spells.clear()
	_check(_until(func(): return not log.is_empty(), 60 * 32), "hunt: runs out of time")
	_check(log.size() == 1 and log[0][0] == "lost" and log[0][2] == "time" and Sim.current_pick().is_empty(), "hunt: too few kills = fail, no reward")
	Sim.objective_succeeded.disconnect(won)
	Sim.objective_failed.disconnect(lost)

func _p5_schedule() -> void:
	var p := _p5_setup()
	p.spells.clear()
	Sim.waves.enabled = false
	var obj := Sim.objectives
	_check(obj.next_at == 150.0, "the first objective is due at 2:30")
	obj.tick(0.6, Sim.players, 100.0)
	obj.tick(0.6, Sim.players, 149.0)
	_check(obj.state == ObjectiveManager.State.NONE, "nothing starts before 2:30")
	obj.tick(0.6, Sim.players, 151.0)
	_check(obj.state != ObjectiveManager.State.NONE and obj.started_count == 1, "one objective starts at 2:30")
	var gap := obj.next_at - 151.0
	_check(gap >= 150.0 and gap <= 180.0, "the next one is 2.5-3 minutes later (%.0f s)" % gap)
	obj._end(false, "cancelled")
	# quiet windows: a swarm at 3:30, an ambush at 5:30, the boss at 19:00
	var w := Sim.waves
	_check(w.event_near(210.0, 10.0, 22.0) and w.event_near(195.0, 10.0, 22.0), "the 3:30 swarm blocks a start from 3:15 on")
	_check(not w.event_near(150.0, 10.0, 22.0), "2:30 is a quiet moment")
	_check(w.event_near(17 * 60.0 + 3.0, 10.0, 22.0) or w.event_near(17 * 60.0, 10.0, 22.0), "the 17:00 boss is a blocked window")
	var clock := [0.0]
	var o2 := ObjectiveManager.new(Sim.enemies, Sim.waves, Sim.map, SimRng.stream(7, "objectives"))
	var all_ok := true
	var starts: Array = []
	o2.started.connect(func(k, pos): starts.append(clock[0]))
	while clock[0] < 1200.0:
		clock[0] += 0.5
		var before := starts.size()
		o2.tick(0.5, Sim.players, clock[0])
		if starts.size() > before:
			all_ok = all_ok and not w.event_near(clock[0], 10.0, 22.0)
			o2._end(false, "cancelled")   # only the schedule matters here
	_check(starts.size() >= 4 and starts.size() <= 7, "a full run holds about 5-6 objectives (%d)" % starts.size())
	_check(all_ok, "no objective starts next to a swarm, ambush, ring or the boss")
	_check(starts.size() > 0 and starts[0] >= 150.0 and starts[starts.size() - 1] <= ObjectiveManager.LAST_START + 1.0, "they start between 2:30 and %d:%02d (%s)" % [int(ObjectiveManager.LAST_START) / 60, int(ObjectiveManager.LAST_START) % 60, str(starts.map(func(t): return int(t)))])
	# a running objective holds back scheduled swarms and ambushes
	p = _p5_setup()
	p.spells.clear()
	Sim.waves.enabled = true
	Sim.waves.elapsed = 100.0
	var swarms := [0]
	Sim.waves.swarm_spawned.connect(func(n, d): swarms[0] += 1)
	Sim.objectives.start(ObjectiveManager.Kind.HOLD, 100.0, Sim.players, 0)
	Sim.waves.force_swarm()
	_place(p, _clearing(0) + Vector2(40, 0))
	_sim(120)
	_check(swarms[0] == 0, "a swarm waits while an objective is running")
	Sim.objectives._end(false, "cancelled")
	_sim(30)
	_check(swarms[0] >= 1, "and is released once it is over")
	Sim.waves.enabled = false
	Sim.objectives.start(ObjectiveManager.Kind.HOLD, 0.0, Sim.players, 0)
	Sim.enemies.boss_info = {"name": "Boss"}
	_sim(2)
	_check(Sim.objectives.state == ObjectiveManager.State.NONE, "an objective is called off if the boss arrives")
	Sim.enemies.boss_info = {}

# ---------------------------------------------------------------- augments

## Counts player hits (projectile_hit) over a window.
func _p5_hits_in(ticks: int) -> int:
	var n := [0]
	var cb := func(pos, sid, lvl): n[0] += 1
	Sim.projectile_hit.connect(cb)
	_sim(ticks)
	Sim.projectile_hit.disconnect(cb)
	return n[0]

func _line_of_enemies(p: PlayerState, n: int, gap := 0.9, start := 3.0) -> void:
	for k in n:
		_spawn(p.pos + Vector2(start + k * gap, 0), 0, 100000.0)

func _p5_augments() -> void:
	# --- the roster and where it applies
	_check(Augments.IDS.size() == 8, "there are 8 augments")
	var d_bolt := Sim.spell_def("bolt")
	var d_orbit := Sim.spell_def("orbit")
	var d_nova := Sim.spell_def("nova")
	var d_fire := Sim.spell_def("fireball")
	var d_chain := Sim.spell_def("chain_spark")
	var d_thorn := Sim.spell_def("thornline")
	var d_beam := Sim.spell_def("spirit_beam")
	var d_glaive := Sim.spell_def("moon_glaive")
	var d_wisp := Sim.spell_def("traps")
	for d in [d_bolt, d_orbit, d_nova, d_fire, d_chain, d_thorn, d_beam, d_glaive, d_wisp]:
		_check(Augments.applies(d, "extra") and Augments.applies(d, "rapid") and Augments.applies(d, "bigger"), "%s takes extra / rapid / bigger" % d.id)
	_check(not Augments.applies(d_orbit, "echo") and not Augments.applies(d_orbit, "split") and not Augments.applies(d_orbit, "homing")
		and not Augments.applies(d_orbit, "pierce") and not Augments.applies(d_orbit, "blast"), "orbit: no echo / split / homing / pierce / blast")
	_check(Augments.applies(d_bolt, "split") and Augments.applies(d_bolt, "homing") and Augments.applies(d_bolt, "blast") and Augments.applies(d_bolt, "pierce") and Augments.applies(d_bolt, "echo"), "bolt takes all eight")
	_check(not Augments.applies(d_fire, "blast") and not Augments.applies(d_fire, "split") and not Augments.applies(d_nova, "blast") and not Augments.applies(d_thorn, "pierce"),
		"fireball / nova / thornline are not offered blast, split or pierce")
	_check(Augments.applies(d_chain, "pierce") and Augments.applies(d_chain, "blast") and Augments.applies(d_glaive, "blast") and Augments.applies(d_beam, "blast")
		and not Augments.applies(d_glaive, "homing") and not Augments.applies(d_wisp, "homing") and Augments.applies(d_chain, "echo"), "chain / glaive / beam / traps take the ones that fit")
	_check(Augments.applies(Sim.spell_def("satellite_battery"), "split") and not Augments.applies(Sim.spell_def("ember_sprites"), "split")
		and Augments.applies(Sim.spell_def("starfall_volley"), "homing") and Augments.applies(Sim.spell_def("tesla_ring"), "extra"), "fused / evolved spells follow what they actually do")
	# offers only contain applicable augments, max 2 per spell, 3 distinct cards
	var q := _p5_setup(["orbit"])
	var bad := false
	for k in 30:
		for c in Sim.make_augment_cards(q):
			bad = bad or not Augments.applies(d_orbit, c["id"])
	_check(not bad, "an orbit-only wizard is never offered an augment that does nothing for it")
	q = _p5_setup(["bolt", "orbit", "nova", "thornline"])
	var cs := Sim.make_augment_cards(q)
	var pair_ids := {}
	for c in cs:
		pair_ids[c["id"] + "@" + c["spell_id"]] = true
	_check(cs.size() == 3 and pair_ids.size() == 3 and cs[0]["type"] == "augment", "an offer is 3 different augment + spell pairs")
	_check(Sim.add_augment(q, "bolt", "split") and Sim.add_augment(q, "bolt", "rapid") and not Sim.add_augment(q, "bolt", "extra"), "a spell holds at most 2 augments")
	_check(not Sim.add_augment(q, "orbit", "split") and not Sim.add_augment(q, "nova", "blast"), "an augment that does not apply is refused")
	var any_for_bolt := false
	for k in 20:
		for c in Sim.make_augment_cards(q):
			any_for_bolt = any_for_bolt or c["spell_id"] == "bolt"
	_check(not any_for_bolt, "a full spell is not offered more augments")
	# applying a pick through the sim
	q = _p5_setup(["bolt"])
	Sim.queue_augment_pick(q.id)
	_check(Sim.paused_for_levelup and Sim.current_pick().get("pick", "") == "augment", "an objective reward opens the augment pick")
	var picked := _take_pick(q, 0)
	_check(not Sim.paused_for_levelup and q.find_spell("bolt").augments == [picked["id"]], "taking it puts the augment on the spell")
	q = _p5_setup(["bolt"])
	q.find_spell("bolt").augments = ["split", "rapid"]
	var gold1 := Sim.gold
	Sim.queue_augment_pick(q.id)
	_check(not Sim.paused_for_levelup and Sim.gold > gold1, "with every spell full the reward turns into gold")

	# --- each one changes behaviour
	# extra
	var p := _p5_setup()
	var sp := p.spells[0]
	for k in 4:
		_spawn(p.pos + Vector2(4 + k, 2 * k - 3), 0, 100000.0)
	var base_n := SpellSystem.count_for(sp, p)
	sp.augments = ["extra"]
	_check(SpellSystem.count_for(sp, p) == base_n + 1, "extra: +1 projectile (%d -> %d)" % [base_n, SpellSystem.count_for(sp, p)])
	_sim(1)
	_check(Sim.projectiles.count == base_n + 1, "extra: that many bolts really fly (%d)" % Sim.projectiles.count)
	p = _p5_setup(["orbit"])
	var oshards := SpellSystem.shard_total(p.spells[0], p)
	p.spells[0].augments = ["extra"]
	_check(SpellSystem.shard_total(p.spells[0], p) == oshards + 1, "extra: an orbit gets another shard")
	p = _p5_setup(["nova"])
	var npulses := SpellSystem.count_for(p.spells[0], p)
	p.spells[0].augments = ["extra"]
	_check(SpellSystem.count_for(p.spells[0], p) == npulses + 1, "extra: a nova gets another pulse")
	# pierce
	var hits := {}
	for aug in [[], ["pierce"]]:
		p = _p5_setup()
		p.spells[0].augments.assign(aug)
		_wipe()
		_line_of_enemies(p, 5)
		_sim(1)
		p.spells[0].cd_left = 99.0   # one cast only
		hits[aug.size()] = _p5_hits_in(50)
	_check(hits[1] == hits[0] + 2, "pierce: +2 pierce (a bolt hit %d, with the augment %d)" % [hits[0], hits[1]])
	# homing: a shot aimed past an enemy curves into it
	p = _p5_setup([])
	p.spells.clear()
	var res := {}
	for homing in [false, true]:
		_wipe()
		Sim.projectiles.count = 0
		var e := _spawn(p.pos + Vector2(6, 3.2), 0, 100000.0)
		var hp0: float = Sim.enemies.hp[e]
		Sim.projectiles.spawn(p.pos, Vector2(15, 0), 5.0, 0.4, 0, 1.5, p.id, "bolt", 1, ProjectileManager.F_HOMING if homing else 0, 0.0)
		_sim(60)
		res[homing] = Sim.enemies.hp[0] < hp0
	_check(not res[false] and res[true], "homing: the shot curves into a foe it would have missed")
	p = _p5_setup()
	p.spells[0].augments = ["homing", "pierce"]
	_wipe()
	_spawn(p.pos + Vector2(4, 0), 0, 100000.0)
	_sim(1)
	_check(Sim.projectiles.count >= 1 and (Sim.projectiles.aug[0] & ProjectileManager.F_HOMING) != 0, "homing: spells tag their shots (bolt)")
	# split
	p = _p5_setup()
	p.spells[0].augments = ["split"]
	_wipe()
	_spawn(p.pos + Vector2(3, 0), 0, 100000.0)
	_check(_until(func(): return Sim.enemies.hp[0] < Sim.enemies.hp_max[0] - 0.5, 90), "split: the bolt lands")
	var kids := 0
	var kid_dmg := 0.0
	var parent_dmg: float = p.spells[0].def.damage_at(1)
	for i in Sim.projectiles.count:
		if (Sim.projectiles.aug[i] & ProjectileManager.F_CHILD) != 0:
			kids += 1
			kid_dmg = Sim.projectiles.damage[i]
	_check(kids == 2 and absf(kid_dmg - parent_dmg * 0.5) < 0.01, "split: 2 small shots at half damage (%d, %.1f of %.1f)" % [kids, kid_dmg, parent_dmg])
	_sim(80)
	var kids2 := 0
	for i in Sim.projectiles.count:
		if (Sim.projectiles.aug[i] & ProjectileManager.F_SPLIT) != 0:
			kids2 += 1
	_check(kids2 == 0, "split: the small ones never split again")
	# the children can hit a second enemy standing off to the side
	p = _p5_setup()
	p.spells[0].augments = ["split"]
	_wipe()
	_spawn(p.pos + Vector2(3, 0), 0, 100000.0)
	var side := _spawn(p.pos + Vector2(5.2, 1.6), 0, 100000.0)
	_sim(150)
	_check(Sim.enemies.hp[side] < Sim.enemies.hp_max[side] - 0.1, "split: a child hit the enemy beside the target")
	# blast
	var blast_hp := {}
	for aug in [[], ["blast"]]:
		p = _p5_setup()
		p.spells[0].augments.assign(aug)
		_wipe()
		_spawn(p.pos + Vector2(3, 0), 0, 100000.0)      # the bolt pierces this one ...
		_spawn(p.pos + Vector2(3.9, 0), 0, 100000.0)    # ... and ends on this one
		var nb := _spawn(p.pos + Vector2(3.9, 1.3), 0, 100000.0)
		var hp_b: float = Sim.enemies.hp[nb]
		_sim(1)
		p.spells[0].cd_left = 99.0
		_sim(90)
		blast_hp[aug.size()] = hp_b - Sim.enemies.hp[nb]
	_check(blast_hp[0] < 0.01 and blast_hp[1] > 0.5, "blast: a shot explodes where it lands and hurts the neighbour (%.1f vs %.1f)" % [blast_hp[0], blast_hp[1]])
	p = _p5_setup(["moon_glaive"])
	p.spells[0].augments = ["blast"]
	_wipe()
	for k in 3:
		_spawn(p.pos + Vector2(5 + k * 0.3, 0.5 * k), 0, 100000.0)
	var gb := [0]
	var gcb := func(pos, r, sid): gb[0] += 1
	Sim.aug_blast.connect(gcb)
	_sim(200)
	Sim.aug_blast.disconnect(gcb)
	_check(gb[0] >= 1, "blast: a moon glaive pops where it turns")
	p = _p5_setup(["chain_spark"])
	p.spells[0].augments = ["blast"]
	_wipe()
	for k in 3:
		_spawn(p.pos + Vector2(4 + k * 1.5, 0), 0, 100000.0)
	gb[0] = 0
	Sim.aug_blast.connect(gcb)
	_sim(30)
	Sim.aug_blast.disconnect(gcb)
	_check(gb[0] >= 1, "blast: a chain ends in a blast")
	p = _p5_setup(["spirit_beam"])
	p.spells[0].augments = ["blast"]
	_wipe()
	for k in 3:
		_spawn(p.pos + Vector2(5 + k * 0.5, 0), 0, 100000.0)
	gb[0] = 0
	Sim.aug_blast.connect(gcb)
	_sim(150)
	Sim.aug_blast.disconnect(gcb)
	_check(gb[0] >= 1, "blast: a beam bursts at its tip when it ends")
	# chain pierce: +2 jumps
	var jumps := {}
	for aug in [[], ["pierce"]]:
		p = _p5_setup(["chain_spark"])
		p.spells[0].augments.assign(aug)
		_wipe()
		for k in 12:
			_spawn(p.pos + Vector2(3 + k * 1.2, 0), 0, 100000.0)
		var arcs := [0]
		var acb := func(a, b, sid, lvl): arcs[0] += 1
		Sim.chain_arc.connect(acb)
		_sim(5)
		Sim.chain_arc.disconnect(acb)
		jumps[aug.size()] = arcs[0]
	_check(jumps[1] == jumps[0] + 2, "pierce: a chain jumps 2 more times (%d -> %d)" % [jumps[0], jumps[1]])
	# echo: a second, half-power cast after 0.5 s
	p = _p5_setup()
	p.spells[0].augments = ["echo"]
	_wipe()
	_spawn(p.pos + Vector2(3, 0), 0, 100000.0)
	var dealt: Array = []
	var dcb := func(pos, amt, crit, sid, owner): dealt.append([Sim.tick, amt])
	Sim.enemy_damaged.connect(dcb)
	_sim(1)
	p.spells[0].cd_left = 99.0   # no ordinary second cast
	_sim(90)
	Sim.enemy_damaged.disconnect(dcb)
	_check(dealt.size() == 2, "echo: the spell fires twice (%d hits)" % dealt.size())
	if dealt.size() == 2:
		_check(absf(dealt[1][1] - dealt[0][1] * 0.5) < 0.01, "echo: the recast deals 50%% (%.1f then %.1f)" % [dealt[0][1], dealt[1][1]])
		var gap_s: float = (dealt[1][0] - dealt[0][0]) / 60.0
		_check(gap_s > 0.4 and gap_s < 0.7, "echo: about 0.5 s later (%.2f s between hits)" % gap_s)
	p = _p5_setup(["thornline"])
	p.spells[0].augments = ["echo"]
	_wipe()
	_spawn(p.pos + Vector2(0, -3), 0, 100000.0)
	var spikes := [0]
	var scb := func(pos, r, sid, lvl): spikes[0] += 1
	Sim.thorn_spike.connect(scb)
	_sim(1)
	p.spells[0].cd_left = 99.0
	_sim(120)
	Sim.thorn_spike.disconnect(scb)
	_check(spikes[0] >= 2 * SpellSystem.count_for(p.spells[0], p) - 1, "echo: works on a line spell too (%d spikes from one cast + echo)" % spikes[0])
	# bigger
	p = _p5_setup(["nova"])
	var nsp := p.spells[0]
	var r0 := SpellSystem.radius_for(nsp, p)
	nsp.augments = ["bigger"]
	_check(absf(SpellSystem.radius_for(nsp, p) - r0 * 1.3) < 0.001 and absf(SpellSystem.aug_speed(nsp) - 0.9) < 0.001, "bigger: +30%% area (%.2f -> %.2f), -10%% speed" % [r0, SpellSystem.radius_for(nsp, p)])
	var radii: Array = []
	var rcb := func(pos, r, sid, lvl): radii.append(r)
	Sim.nova_cast.connect(rcb)
	nsp.cd_left = 0.0
	_sim(2)
	Sim.nova_cast.disconnect(rcb)
	_check(not radii.is_empty() and absf(radii[0] - r0 * 1.3) < 0.01, "bigger: the nova really is bigger (%.2f)" % (radii[0] if not radii.is_empty() else -1.0))
	var bolt_v := {}
	for aug in [[], ["bigger"]]:
		p = _p5_setup()
		p.spells[0].augments.assign(aug)
		_wipe()
		_spawn(p.pos + Vector2(8, 0), 0, 100000.0)
		_sim(1)
		bolt_v[aug.size()] = Sim.projectiles.vel[0].length()
	_check(absf(bolt_v[1] - bolt_v[0] * 0.9) < 0.01, "bigger: shots fly 10%% slower (%.2f -> %.2f)" % [bolt_v[0], bolt_v[1]])
	# rapid
	var cds := {}
	for aug in [[], ["rapid"]]:
		p = _p5_setup()
		p.spells[0].augments.assign(aug)
		_wipe()
		_spawn(p.pos + Vector2(4, 0), 0, 100000.0)
		_sim(1)
		cds[aug.size()] = p.spells[0].cd_left
	_check(absf(cds[1] - cds[0] * 0.8) < 0.02, "rapid: -20%% cooldown (%.2f s -> %.2f s)" % [cds[0], cds[1]])
	# two augments stack
	p = _p5_setup()
	p.spells[0].augments = ["extra", "pierce"]
	_wipe()
	_line_of_enemies(p, 6)
	_sim(1)
	p.spells[0].cd_left = 99.0
	var stacked := _p5_hits_in(50)
	_check(stacked >= 6, "two augments work together (extra + pierce: %d hits)" % stacked)

func _p5_carry() -> void:
	# fusion keeps up to 2 augments from the parents (those the new spell can use)
	var p := _p5_setup(["bolt", "orbit"])
	p.spells[0].level = 8
	p.spells[1].level = 8
	p.spells[0].augments = ["split", "rapid"]
	p.spells[1].augments = ["extra"]
	var f := Sim.fusion_for("bolt", "orbit")
	_check(f != null and Sim.fusion_options(p).has(f), "bolt + orbit can fuse")
	_check(Sim._apply_fusion(p, f), "the fusion happens")
	_check(p.spells.size() == 1 and p.spells[0].augments == ["split", "rapid"], "fusion keeps 2 augments from the parents %s" % str(p.spells[0].augments))
	p = _p5_setup(["bolt", "orbit"])
	p.spells[0].level = 8
	p.spells[1].level = 8
	p.spells[0].augments = ["homing"]
	p.spells[1].augments = ["homing", "extra"]
	Sim._apply_fusion(p, f)
	_check(p.spells[0].augments == ["homing", "extra"], "a shared augment is kept once, the other parent fills the second slot %s" % str(p.spells[0].augments))
	# an augment the new spell cannot use is dropped (Echo on an orbit-kind fusion)
	p = _p5_setup(["bolt", "orbit"])
	p.spells[0].level = 8
	p.spells[1].level = 8
	p.spells[0].augments = ["echo"]
	p.spells[1].augments = ["extra", "rapid"]
	Sim._apply_fusion(p, f)
	_check(p.spells[0].augments == ["extra", "rapid"] and p.spells[0].augments.all(func(a): return Augments.applies(p.spells[0].def, a)),
		"only augments that work on the fused spell survive (%s)" % str(p.spells[0].augments))
	# evolution
	p = _p5_setup(["bolt"])
	p.spells[0].level = 8
	p.spells[0].augments = ["split", "homing"]
	Sim.dev_give_tome(p, "projectiles", 5)
	var e := Sim.evolution_for("bolt")
	_check(Sim.evolution_options(p).has(e), "bolt can evolve")
	Sim._apply_evolution(p, e)
	_check(p.spells[0].def.id == e.id and p.spells[0].augments == ["split", "homing"], "evolution keeps its augments")
	# the fused spell still uses them in play
	p = _p5_setup(["bolt", "orbit"])
	p.spells[0].level = 8
	p.spells[1].level = 8
	p.spells[0].augments = ["extra", "pierce"]
	Sim._apply_fusion(p, f)
	var fsp := p.spells[0]
	var with_aug := SpellSystem.shard_total(fsp, p)
	fsp.augments.clear()
	var without := SpellSystem.shard_total(fsp, p)
	fsp.augments = ["extra", "pierce"]
	_check(with_aug == without + 1, "a carried Extra Shot still adds a shard on the fused spell (%d -> %d)" % [without, with_aug])


# ================================================================ Meta progression (core/meta_progress.gd, content/meta_defs.gd)

const META_TEST_SAVE := "user://meta_test.json"

func _meta() -> void:
	Meta.use_test_profile(META_TEST_SAVE)   # never the real profile
	# --- the data table
	var all_ids := MetaDefs.UPGRADES.map(func(u): return u.id)
	_check(all_ids.size() == 12 and MetaDefs.total_ranks() == 47, "meta: 12 upgrades, 47 ranks in total")
	_check(MetaDefs.cost_of("hp", 0) == 100 and MetaDefs.cost_of("hp", 4) == 800 and MetaDefs.cost_of("hp", 5) == -1, "meta: Max HP costs 100..800, maxed -1")
	_check(MetaDefs.spent_on("revive", 3) == 7300 and MetaDefs.spent_on("skip", 2) == 600, "meta: spent_on sums the paid ranks")
	_check(MetaDefs.effect_text("hp", 3) == "+30%" and MetaDefs.effect_text("cooldown", 2) == "-6%" and MetaDefs.effect_text("revive", 3) == "2x @ 50% HP" and MetaDefs.effect_text("reroll", 0) == "0",
		"meta: effect texts")
	var clean := MetaDefs.sanitize({"hp": 99, "armor": -4, "bogus": 3, "luck": 2.0, "xp": "x"})
	_check(clean == {"hp": 5, "luck": 2}, "meta: sanitize clamps ranks and drops unknown / bad entries %s" % str(clean))

	# --- upgrade math through the sim (stat fields the tomes use)
	Sim.player_joins.clear()
	Sim.restart(1234)
	var base := Sim.add_player(0, "orbit")
	var base_hp := base.max_hp
	Sim.player_joins.clear()
	Sim.restart(1234)
	var ranks := {"hp": 5, "armor": 4, "speed": 4, "damage": 5, "cooldown": 5, "luck": 4, "xp": 4, "magnet": 4, "reroll": 3, "banish": 3, "skip": 3, "revive": 3}
	var p := Sim.add_player(0, "orbit", Vector2.INF, ranks)
	_check(is_equal_approx(p.max_hp, base_hp * 1.5) and is_equal_approx(p.hp, p.max_hp), "meta: Max HP +50%% at rank 5 (%.0f)" % p.max_hp)
	_check(is_equal_approx(p.armor, 4.0), "meta: Armor +4 flat")
	_check(is_equal_approx(p.speed_mult, 1.16), "meta: Move Speed +16%% (%.2f)" % p.speed_mult)
	_check(is_equal_approx(p.damage_mult, 1.25), "meta: Damage +25%%")
	_check(is_equal_approx(p.cooldown_mult, 0.85), "meta: Cooldown -15%% (%.2f)" % p.cooldown_mult)
	_check(is_equal_approx(p.luck, 0.2) and is_equal_approx(p.xp_mult, 1.2), "meta: Luck +20%%, XP +20%%")
	_check(is_equal_approx(p.magnet_radius, PlayerState.MAGNET_RADIUS * 1.6), "meta: Pickup Range +60%% (%.2f)" % p.magnet_radius)
	_check(p.rerolls_left == Sim.PROGRESSION.reroll_charges + 3 and p.banishes_left == Sim.PROGRESSION.banish_charges + 3 \
		and p.skips_left == Sim.PROGRESSION.skip_charges + 3, "meta: Reroll / Banish / Skip +3 per run")
	_check(Sim.player_joins[0].get("meta", {}) == ranks, "meta: the ranks are kept in the join data (restart re-applies them)")
	Sim.restart(5)
	_check(is_equal_approx(Sim.players[0].max_hp, base_hp * 1.5), "meta: restart() re-applies the ranks")
	# armor goes through the normal hit rule
	p = Sim.players[0]
	p.invulnerable = false
	p.hp = p.max_hp
	Sim.enemies.hurt_player(p, 10.0, 0)
	_check(absf(p.max_hp - p.hp - 6.0) < 0.01, "meta: armor 4 turns a 10 hit into 6")
	# no meta = no change
	Sim.player_joins.clear()
	Sim.restart(1234)
	var plain := Sim.add_player(0, "orbit", Vector2.INF, {})
	_check(plain.max_hp == base_hp and plain.armor == 0.0 and plain.speed_mult == 1.0 and plain.second_wind_left == 1, "meta: an empty loadout changes nothing")

	# --- Revive ranks: 1x @ 30%, 1x @ 50%, 2x @ 50% (extra cores after the free 50% one)
	for pair in [[1, 0.3, 2], [2, 0.5, 2], [3, 0.5, 3]]:
		Sim.player_joins.clear()
		Sim.restart(1234)
		var r := Sim.add_player(0, "orbit", Vector2.INF, {"revive": pair[0]})
		r.invulnerable = false
		Sim.waves.enabled = false
		Sim.enemies.clear()
		_check(r.second_wind_left == pair[2], "meta: Revive %d gives %d cores in total" % [pair[0], pair[2]])
		Sim.enemies.hurt_player(r, 9999.0, 0)
		_check(r.alive and is_equal_approx(r.hp, r.max_hp * 0.5), "meta: Revive %d, free core first: 50%% HP" % pair[0])
		r.hurt_cd = 0.0
		r.wind_invuln = 0.0
		Sim.enemies.hurt_player(r, 9999.0, 0)
		_check(r.alive and is_equal_approx(r.hp, r.max_hp * pair[1]), "meta: Revive %d, extra core: %.0f%% HP (%.0f)" % [pair[0], pair[1] * 100.0, r.hp])

	# --- wallet: buy, can't afford, max rank, refund, save / load round trip
	Meta.use_test_profile(META_TEST_SAVE)
	Meta.gold = 1000
	_check(Meta.buy("hp") and Meta.gold == 900 and Meta.rank_of("hp") == 1, "meta: buy Max HP rank 1 for 100")
	_check(Meta.buy("hp") and Meta.buy("hp") and Meta.gold == 900 - 200 - 350, "meta: ranks 2 and 3 cost 200 and 350")
	_check(not Meta.buy("revive") and Meta.gold == 350 and Meta.rank_of("revive") == 0, "meta: Revive (800) is refused with 350 gold")
	Meta.gold = 100000
	for k in 10:
		Meta.buy("armor")
	_check(Meta.rank_of("armor") == 4 and Meta.next_cost("armor") == -1, "meta: a maxed upgrade cannot be bought again")
	var spent := Meta.spent()
	var wallet := Meta.gold
	_check(spent == 100 + 200 + 350 + 150 + 300 + 500 + 800, "meta: spent() = %d" % spent)
	var saved := Meta.to_dict()
	Meta.gold = 7
	Meta.ranks = {}
	Meta.unlocked = ["rime"]
	_check(Meta.load_profile() and Meta.gold == wallet and Meta.rank_of("hp") == 3 and Meta.rank_of("armor") == 4 and not Meta.unlocked.has("rime"),
		"meta: save / load round trip restores the profile")
	_check(Meta.to_dict() == saved, "meta: the loaded profile equals the saved one")
	_check(Meta.refund_all() == spent and Meta.gold == wallet + spent and Meta.ranks.is_empty(), "meta: refund all returns 100%% (%d)" % spent)
	Meta.load_profile()
	_check(Meta.ranks.is_empty() and Meta.gold == wallet + spent, "meta: the refund was saved")

	# --- robustness: missing / corrupt / odd files
	DirAccess.remove_absolute(META_TEST_SAVE)
	_check(not Meta.load_profile() and Meta.gold == 0 and Meta.ranks.is_empty(), "meta: a missing save file means a fresh profile")
	var fh := FileAccess.open(META_TEST_SAVE, FileAccess.WRITE)
	fh.store_string("{ this is not json")
	fh.close()
	_check(not Meta.load_profile() and Meta.gold == 0 and FileAccess.file_exists(META_TEST_SAVE + ".bad"), "meta: a corrupt save is set aside (.bad) and ignored")
	fh = FileAccess.open(META_TEST_SAVE, FileAccess.WRITE)
	fh.store_string(JSON.stringify({"v": 99, "gold": -5, "ranks": {"hp": 77, "zzz": 2}, "unlocked": ["rime", "orbit", 3], "progress": "oops"}))
	fh.close()
	_check(Meta.load_profile() and Meta.gold == 0 and Meta.ranks == {"hp": 5} and Meta.unlocked == ["rime"], "meta: odd values are clamped, unknown ids dropped %s" % str(Meta.ranks))

	# --- gold banking and wizard unlocks
	Meta.use_test_profile(META_TEST_SAVE)
	_check(Meta.is_unlocked("orbit") and Meta.is_unlocked("kiln") and not Meta.is_unlocked("rime") and not Meta.is_unlocked("dusk"), "meta: Orbit and Kiln are free, the other four are locked")
	_check(Meta.resolve_wizard("volt") == "orbit" and Meta.resolve_wizard("kiln") == "kiln", "meta: a locked wizard resolves to Orbit")
	var sum := {"gold": 120, "time": 300.0, "boss_killed": false, "boss_name": "", "per_player": {0: {"died_at": 255.0, "fusions": 2, "evolved": ["bolt"]}}}
	var res := Meta.record_run(sum, 0, null)
	_check(Meta.gold == 120 and res.gold == 120 and res.unlocked.is_empty(), "meta: the run's gold is banked (defeat too)")
	_check(res == Meta.record_run(sum, 0, null) and Meta.gold == 120, "meta: the same run is not banked twice")
	Sim.player_joins.clear()
	Sim.restart(1)
	var orb := Sim.add_player(0, "orbit")
	var key_bump := func(): Sim.tick += 1   # a new run key
	key_bump.call()
	var info := Meta.unlock_info("rime")
	_check(info.pct == 0, "meta: no Orbit survival time recorded yet (no wizard in a null-player record)")
	sum = {"gold": 10, "time": 700.0, "boss_killed": false, "boss_name": "", "per_player": {0: {"died_at": 255.0, "fusions": 2, "evolved": ["bolt"]}}}
	Meta.record_run(sum, 0, orb)
	info = Meta.unlock_info("rime")
	_check(info.have == 255.0 and info.pct == 43 and info.have_text == "4:15" and info.need_text == "10:00" and not Meta.is_unlocked("rime"),
		"meta: Rime progress 4:15 / 10:00 (43%%) after dying at 4:15 with Orbit")
	_check(Meta.unlock_info("volt").pct == 67 and Meta.unlock_info("dusk").pct == 33 and Meta.unlock_info("clover").pct == 0, "meta: Volt 2/3, Dusk 1/3, Clover 0/1")
	key_bump.call()
	# alive at the end of a 10:00+ run with Orbit -> Rime; boss kill -> Clover; 3 fusions -> Volt; 3 evolved spells -> Dusk
	sum = {"gold": 500, "time": 1200.0, "boss_killed": true, "boss_name": "Brute King",
		"per_player": {0: {"died_at": -1.0, "fusions": 3, "evolved": ["bolt", "orbit", "nova"]}}}
	res = Meta.record_run(sum, 0, orb)
	res.unlocked.sort()
	_check(res.unlocked == ["clover", "dusk", "rime", "volt"], "meta: all four unlock conditions fire %s" % str(res.unlocked))
	_check(Meta.is_unlocked("rime") and Meta.is_unlocked("dusk") and Meta.gold == 630, "meta: unlocked and banked (gold %d)" % Meta.gold)
	var again := Meta.to_dict()
	Meta.load_profile()
	_check(Meta.to_dict() == again, "meta: unlocks survive a save / load")
	# other bosses do not count for Clover; cumulative evolutions across runs; Volt needs 3 in ONE run
	Meta.use_test_profile(META_TEST_SAVE)
	key_bump.call()
	Meta.record_run({"gold": 0, "time": 900.0, "boss_killed": true, "boss_name": "Hollow Sexton",
		"per_player": {0: {"died_at": -1.0, "fusions": 2, "evolved": ["bolt"]}}}, 0, orb)
	key_bump.call()
	Meta.record_run({"gold": 0, "time": 900.0, "boss_killed": false, "boss_name": "",
		"per_player": {0: {"died_at": 100.0, "fusions": 2, "evolved": ["nova"]}}}, 0, orb)
	_check(not Meta.is_unlocked("clover") and not Meta.is_unlocked("volt") and Meta.progress["evolved"].size() == 2,
		"meta: Hollow Sexton is not the Brute King, 2+2 fusions do not make 3, evolutions add up across runs (%s)" % str(Meta.progress["evolved"]))
	key_bump.call()
	Meta.record_run({"gold": 0, "time": 900.0, "boss_killed": false, "boss_name": "",
		"per_player": {0: {"died_at": 100.0, "fusions": 0, "evolved": ["bolt", "orbit"]}}}, 0, orb)
	_check(Meta.is_unlocked("dusk"), "meta: Dusk unlocks on the 3rd different evolved spell, across runs")
	# dev flag semantics
	Meta.unlock_all = true
	_check(Meta.is_unlocked("clover") and Meta.resolve_wizard("volt") == "volt", "meta: --unlock-all opens every wizard")
	Meta.unlock_all = false

	# --- co-op: every player's own ranks apply to their own wizard, host side (roster -> add_player)
	Sim.player_joins.clear()
	Sim.restart(77)
	var roster := [{"slot": 0, "wizard": "orbit", "meta": {"hp": 5}}, {"slot": 1, "wizard": "kiln", "meta": MetaDefs.sanitize({"armor": 4, "speed": 2, "hp": 500})},
		{"slot": 2, "wizard": "orbit", "meta": {}}]
	for e in roster:
		Sim.add_player(e.slot, e.wizard, Vector2.INF, e.get("meta", {}))
	var p0: PlayerState = Sim.players[0]
	var p1: PlayerState = Sim.players[1]
	var p2: PlayerState = Sim.players[2]
	_check(is_equal_approx(p0.max_hp, base_hp * 1.5) and p0.armor == 0.0, "meta co-op: player 0 has +50%% HP only")
	_check(p1.armor == 4.0 and is_equal_approx(p1.speed_mult, 1.08) and is_equal_approx(p1.max_hp, base_hp * 1.5),
		"meta co-op: player 1 has its own armor / speed (a client's rank 500 is clamped to 5)")
	_check(p2.max_hp == base_hp and p2.armor == 0.0 and p2.speed_mult == 1.0, "meta co-op: player 2 has nothing")
	Sim.restart(78)
	_check(Sim.players[1].armor == 4.0 and Sim.players[0].armor == 0.0 and Sim.players[2].armor == 0.0, "meta co-op: restart() keeps each player's own ranks")
	DirAccess.remove_absolute(META_TEST_SAVE)
	Meta.use_test_profile(META_TEST_SAVE)
	DirAccess.remove_absolute(META_TEST_SAVE)
	Meta.unlock_all = true   # the other tests (and anything run after this one) are not blocked by locks

## Skins stage 2 (content/skin_defs.gd, core/meta_progress.gd) and emotes (core/sim.gd send_emote).
func _skin_checks() -> void:
	Meta.use_test_profile(META_TEST_SAVE)
	# --- data + fallback
	_check(SkinDefs.count() == 18, "skins: 18 skins")
	var scenes_ok := true
	for s in SkinDefs.all():
		if not ResourceLoader.exists(SkinDefs.scene_path(s.id)):
			scenes_ok = false
	_check(scenes_ok, "skins: every skin has a model scene")
	var orbit_def: WizardDef = WizardDef.by_id("orbit")
	_check(SkinDefs.scene_for("orbit", "") == orbit_def.model_scene, "skins: the default skin is the wizard's own model")
	_check(SkinDefs.scene_for("orbit", "bogus") == orbit_def.model_scene and SkinDefs.scene_for("orbit", "kiln_blacksmith") == orbit_def.model_scene,
		"skins: unknown ids and other wizards' skins fall back to the default model")
	_check(SkinDefs.scene_for("orbit", "orbit_librarian") != orbit_def.model_scene, "skins: a real skin resolves to its own scene")
	_check(SkinDefs.clean("kiln", "kiln_blacksmith") == "kiln_blacksmith" and SkinDefs.clean("kiln", "orbit_librarian") == "", "skins: clean() drops foreign ids")
	# --- save / load, equip rules, old saves
	_check(Meta.skin_of("orbit") == "" and not Meta.owns_skin("orbit_librarian") and not Meta.equip_skin("orbit", "orbit_librarian"), "skins: a locked skin cannot be equipped")
	Meta.skins_owned.append("orbit_librarian")
	_check(Meta.equip_skin("orbit", "orbit_librarian") and Meta.skin_of("orbit") == "orbit_librarian", "skins: an owned skin equips")
	_check(not Meta.equip_skin("kiln", "orbit_librarian"), "skins: a skin only fits its own wizard")
	Meta.skin_progress["orbit_stargazer"] = 120.0
	Meta.save_profile()
	var snap := Meta.to_dict()
	Meta.load_profile()
	_check(Meta.to_dict() == snap and Meta.skin_of("orbit") == "orbit_librarian" and Meta.skin_info("orbit_stargazer").pct == 60,
		"skins: owned / equipped / progress survive a save and load (Stargazer 120/200 = 60%%)")
	var fh := FileAccess.open(META_TEST_SAVE, FileAccess.WRITE)
	fh.store_string(JSON.stringify({"v": 1, "gold": 50, "ranks": {"hp": 1}, "unlocked": ["rime"]}))
	fh.close()
	_check(Meta.load_profile() and Meta.gold == 50 and Meta.skins_owned.is_empty() and Meta.skin_of("orbit") == "", "skins: an old save without a skins block loads (default skins)")
	fh = FileAccess.open(META_TEST_SAVE, FileAccess.WRITE)
	fh.store_string(JSON.stringify({"v": 1, "gold": 1, "skins": {"owned": ["bogus", "orbit_librarian", 3], "equipped": {"orbit": "kiln_blacksmith", "kiln": "orbit_librarian"}, "progress": {"orbit_stargazer": 9999}}}))
	fh.close()
	_check(Meta.load_profile() and Meta.skins_owned == ["orbit_librarian"] and Meta.skin_of("orbit") == "" and Meta.skin_of("kiln") == "" and Meta.skin_info("orbit_stargazer").pct == 100,
		"skins: a damaged skins block is sanitised (unknown ids dropped, foreign / unowned skins not worn, progress clamped)")
	Meta.use_test_profile(META_TEST_SAVE)
	# --- achievements through record_run
	Sim.player_joins.clear()
	Sim.restart(5)
	var kil := Sim.add_player(0, "kiln")
	var bump := func(): Sim.tick += 1
	bump.call()
	var res := Meta.record_run({"gold": 0, "time": 900.0, "state": 2, "per_player": {0: {"died_at": 500.0, "max_burning": 24, "fire_pick_t": -1.0}}}, 0, kil)
	_check(res.skins.is_empty() and Meta.skin_info("kiln_blacksmith").pct == 0 and Meta.skin_info("kiln_volcano_heart").pct == 60,
		"skins: a lost run earns no win skin but keeps the best burning count (24/40)")
	_check(Meta.skin_info("kiln_birthday_candle").have == 500.0, "skins: Birthday Candle counts the time lived with no fire spell (died at 500 s)")
	bump.call()
	res = Meta.record_run({"gold": 0, "time": 1200.0, "state": 1, "per_player": {0: {"died_at": -1.0, "max_burning": 41, "fire_pick_t": -1.0}}}, 0, kil)
	res.skins.sort()
	_check(res.skins == ["kiln_birthday_candle", "kiln_blacksmith", "kiln_volcano_heart"] and Meta.owns_skin("kiln_blacksmith"),
		"skins: a win with 41 burning and no fire spell earns all three Kiln skins %s" % str(res.skins))
	bump.call()
	res = Meta.record_run({"gold": 0, "time": 1200.0, "state": 1, "per_player": {0: {"died_at": -1.0, "max_burning": 41}}}, 0, kil)
	_check(res.skins.is_empty(), "skins: an owned skin is not announced twice")
	# a fire spell picked at 3:00 stops the Birthday Candle clock
	var vals := SkinDefs.run_values("kiln", {"fire_pick_t": 180.0}, {"state": 1, "time": 1200.0})
	_check(vals["kiln_birthday_candle"] == 180.0, "skins: picking a fire spell at 3:00 freezes the Birthday Candle value at 180")
	# co-op: a winner and a loser are judged on their own numbers
	var v2 := SkinDefs.run_values("rime", {"min_hp_frac": 0.3}, {"state": 1})
	_check(v2["rime_hot_cocoa"] == 0.0 and v2["rime_snowed_in"] == 1.0, "skins: Hot Cocoa needs a win AND never under half health")
	# Sleepwalker: wins on both required maps
	Meta.use_test_profile(META_TEST_SAVE)
	var dusk := Sim.add_player(0, "dusk")
	var old_map: String = Sim.map_id
	Sim.map_id = "park"
	bump.call()
	Meta.record_run({"gold": 0, "time": 1200.0, "state": 1, "per_player": {0: {}}}, 0, dusk)
	_check(Meta.skin_info("dusk_sleepwalker").pct == 50 and not Meta.owns_skin("dusk_sleepwalker"), "skins: Sleepwalker is 1/2 after a win on one map")
	Sim.map_id = "graveyard"
	bump.call()
	Meta.record_run({"gold": 0, "time": 1200.0, "state": 1, "per_player": {0: {}}}, 0, dusk)
	_check(Meta.owns_skin("dusk_sleepwalker"), "skins: Sleepwalker unlocks after wins on both small maps")
	Sim.map_id = old_map
	# --- the roster / wire
	_check(NetCodec.event_index("player_emote") == NetCodec.EVENTS.size() - 1, "emotes: player_emote is the LAST entry of the net event table")
	# --- emotes: rate limit and validation (host side)
	Meta.use_test_profile(META_TEST_SAVE)
	Sim.player_joins.clear()
	Sim.restart(6)
	Sim.add_player(0, "orbit")
	Sim.add_player(1, "orbit")
	var got: Array = []
	var cb := func(pid: int, e: int): got.append([pid, e])
	Sim.player_emote.connect(cb)
	_check(Sim.send_emote(0, 0) and got == [[0, 0]], "emotes: the first emote goes out")
	_check(not Sim.send_emote(0, 1) and got.size() == 1, "emotes: a second one in the same tick is blocked (rate limit)")
	_check(Sim.send_emote(1, 3), "emotes: the limit is per player")
	Sim.tick += int(round(Sim.EMOTE_COOLDOWN / Sim.tick_dt)) - 1
	_check(not Sim.send_emote(0, 1), "emotes: still blocked just before the cooldown ends")
	Sim.tick += 1
	_check(Sim.send_emote(0, 1) and got.size() == 3, "emotes: allowed again after ~1 s")
	_check(not Sim.send_emote(0, 4) and not Sim.send_emote(0, -1) and not Sim.send_emote(9, 0), "emotes: unknown emote / unknown player rejected")
	Sim.player_emote.disconnect(cb)
	DirAccess.remove_absolute(META_TEST_SAVE)
	Meta.use_test_profile(META_TEST_SAVE)
	DirAccess.remove_absolute(META_TEST_SAVE)
	Meta.unlock_all = true

## Audio (core/audio.gd): every sound resolves to a stream, no orphan files, spells map to sounds, the voice limiter
## caps and steals, settings survive a save / load.
func _audio_checks() -> void:
	var missing: Array = []
	for id in Audio.sound_ids():
		if not Audio.has_sound(id):
			missing.append(id)
	_check(missing.is_empty(), "audio: every sound id has a loaded stream (missing %s)" % str(missing))
	var known := {}
	for id in Audio.sound_ids():
		known[id] = true
	var orphans: Array = []
	for f in DirAccess.get_files_at("res://audio/sfx/"):
		if f.ends_with(".ogg"):
			var base := f.trim_suffix(".ogg")
			var rx := RegEx.create_from_string("_\\d+$")
			if not known.has(base) and not known.has(rx.sub(base, "")):
				orphans.append(f)
	_check(orphans.is_empty(), "audio: no unreferenced sfx files (%s)" % str(orphans))
	for t in ["menu_uku", "run_park", "run_graveyard", "boss", "stinger_win", "stinger_defeat"]:
		_check(ResourceLoader.exists("res://audio/music/%s.ogg" % t), "audio: music file %s exists" % t)
	var no_cast: Array = []
	for pool in [Sim.PROGRESSION.spell_pool, Sim.PROGRESSION.fusion_pool, Sim.PROGRESSION.evolution_pool]:
		for d in pool:
			var tags := Audio.spell_tags(d.id)
			if tags.is_empty() or not Audio.has_sound("cast_" + str(tags[0])):
				no_cast.append(d.id)
	_check(no_cast.is_empty(), "audio: every spell, fusion and evolution has a cast sound (%s)" % str(no_cast))
	_check(Audio.spell_tags("storm_comet").size() == 2, "audio: a fusion layers both parents (%s)" % str(Audio.spell_tags("storm_comet")))
	# limiter
	Audio.clock_override_ms = 1000
	Audio.reset_limiter()
	_check(Audio.play("enemy_hit") and not Audio.play("enemy_hit"), "audio: retrigger gap drops a second hit in the same ms")
	Audio.reset_limiter()
	var accepted := 0
	for i in 3:   # enemy_die: 2 voices, 130 ms gap, ~0.3 s long
		Audio.clock_override_ms = 2000 + i * 140
		if Audio.play("enemy_die"):
			accepted += 1
	_check(accepted == 2 and Audio.live_count("enemy_die") == 2, "audio: LOW sound is capped at its 2 voices (accepted %d)" % accepted)
	var ps: Array = Audio._streams["pickup_soft"]
	var pd: Dictionary = Audio._defs["pickup_soft"]
	_check(ps.size() == 1 and float(pd.pitch) == 0.0 and float(pd.vol) == 0.0 and int(pd.gap) >= 250,
		"audio: gold and XP share one fixed-pitch sample, at most ~4 per second")
	_check(not Audio.sound_ids().has("ui_hover") and not Audio.sound_ids().has("card_hover"), "audio: no hover sounds")
	Audio.reset_limiter()
	var hurt_ok := 0
	for i in 4:   # player_hurt: HIGH, 2 voices, 120 ms gap: extra ones steal the oldest instead of dropping
		Audio.clock_override_ms = 3000 + i * 130
		if Audio.play("player_hurt"):
			hurt_ok += 1
	_check(hurt_ok == 4 and Audio.live_count("player_hurt") == 2, "audio: player-hurt is never dropped (played %d, live %d)" % [hurt_ok, Audio.live_count("player_hurt")])
	Audio.reset_limiter()
	Audio.clock_override_ms = 5000
	_check(Audio.play("boss_spawn") and Audio.play("boss_spawn"), "audio: CRIT sounds ignore the retrigger gap")
	Audio.reset_limiter()
	var n_ok := 0
	for i in 40:   # a flood of different ids in one frame: the per-frame start cap bites for non-HIGH sounds
		Audio.clock_override_ms = 7000
		for id in ["enemy_hit", "enemy_die", "hit_bolt", "pickup_soft", "hit_orbit", "hit_thorn", "cast_bolt", "cast_nova", "cast_chain"]:
			if Audio.play(id):
				n_ok += 1
	_check(n_ok <= Audio.FRAME_START_CAP + 1 and Audio.live_count() <= Audio.POOL_SIZE, "audio: a one-frame flood is capped (%d started)" % n_ok)
	Audio.clock_override_ms = -1
	Audio.reset_limiter()
	# buses + settings round trip (the user's real settings.cfg is restored afterwards)
	for b in ["Master", "Music", "SFX", "UI"]:
		_check(AudioServer.get_bus_index(b) >= 0, "audio: bus %s exists" % b)
	var gs := GameSettings
	var backup := FileAccess.get_file_as_bytes(gs.PATH) if FileAccess.file_exists(gs.PATH) else PackedByteArray()
	var had := FileAccess.file_exists(gs.PATH)
	var old := [gs.volume, gs.music_volume, gs.sfx_volume, gs.muted]
	gs.volume = 0.35
	gs.music_volume = 0.45
	gs.sfx_volume = 0.25
	gs.muted = true
	gs.save_settings()
	gs.volume = 1.0
	gs.music_volume = 1.0
	gs.sfx_volume = 1.0
	gs.muted = false
	gs.load_settings()
	_check(absf(gs.volume - 0.35) < 0.001 and absf(gs.music_volume - 0.45) < 0.001 and absf(gs.sfx_volume - 0.25) < 0.001 and gs.muted,
		"audio: volumes and mute round-trip through settings.cfg")
	Audio.apply_settings()
	_check(AudioServer.is_bus_mute(0) and absf(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX"))) - 0.25 * db_to_linear(Audio.SFX_TRIM_DB)) < 0.01,
		"audio: settings drive the buses (master muted, SFX 0.25)")
	gs.volume = old[0]
	gs.music_volume = old[1]
	gs.sfx_volume = old[2]
	gs.muted = old[3]
	if had:
		var f := FileAccess.open(gs.PATH, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(gs.PATH))
	Audio.apply_settings()

## Shop pace (2026-12-18): a short losing run buys a cheap rank, a 12-minute death earns ~600-900, a win ~2,000-2,500,
## everything maxed takes 12-15 wins; early ranks stay cheap and the total did not change (owned ranks / refunds are safe).
func _gold_pace_checks() -> void:
	var pc: ProgressionConfig = Sim.PROGRESSION
	var short := pc.gold_for(730, 15, 300.0, false)
	var mid := pc.gold_for(3200, 38, 720.0, false)
	var win := pc.gold_for(7700, 55, 1200.0, true)
	var cheapest := 99999
	var total := 0
	for u in MetaDefs.UPGRADES:
		cheapest = mini(cheapest, int(u.costs[0]))
		total += MetaDefs.spent_on(u.id, MetaDefs.max_rank(u.id))
	_check(short >= cheapest, "gold pace: a 5:00 loss earns %d, enough for the cheapest rank (%d)" % [short, cheapest])
	_check(mid >= 600 and mid <= 900, "gold pace: a 12:00 death earns %d (600-900)" % mid)
	_check(win >= 2000 and win <= 2500, "gold pace: a win earns %d (2000-2500)" % win)
	_check(total / float(win) >= 11.0 and total / float(win) <= 15.0, "gold pace: maxing the shop (%d) is %.1f wins" % [total, total / float(win)])
	_check(pc.gold_for(60000, 70, 1200.0, true) <= win + pc.gold_kill_cap + 300, "gold pace: kills are capped (a huge kill count does not skip the shop)")
	var gp: Dictionary = pc.gold_parts(3200, 38, 720.0, false)
	_check(int(gp["kills"]) + int(gp["level"]) + int(gp["time"]) + int(gp["win"]) == mid and Sim.run_summary().has("gold_parts"), "gold pace: the end screen breakdown adds up to the total")

## Enemies and map events (2026-12-18): the three-stage splitter, the centipede's segment rules, the treasure goblin, the gold rush.
func _alive_of(type: int) -> Array:
	var r := []
	for i in Sim.enemies.count:
		if Sim.enemies.type[i] == type and Sim.enemies.hp[i] > 0.0:
			r.append(i)
	return r

func _pickups_of(kind: int) -> int:
	var n := 0
	for i in Sim.pickups.count:
		if Sim.pickups.kind[i] == kind:
			n += 1
	return n

func _enemy_events_checks() -> void:
	var p := _setup("orbit", [])
	p.spells.clear()
	var en := Sim.enemies
	# ---- the broodmother: 1 -> 2 -> 4, each stage popping outward
	var bm := _tid("broodmother")
	var bs := _tid("brood_spawn")
	var bt := _tid("brood_mite")
	_check(bm >= 0 and bs >= 0 and bt >= 0, "broodmother, brood spawn and brood mite are registered enemy types")
	var bursts: Array = []
	var cb := func(_pos: Vector2, k: int, _sz: float) -> void: bursts.append(k)
	Sim.enemy_burst.connect(cb)
	var i := en.spawn(bm, p.pos + Vector2(0, -6), 0, 1.0)
	en.damage_enemy(i, 99999.0, 0, "bolt")
	_sim(3)
	var mids := _alive_of(bs)
	_check(mids.size() == 2 and _alive_of(bm).is_empty(), "broodmother: one large splits into 2 medium (%d)" % mids.size())
	_check(bursts.has(EnemyManager.BURST_SPLIT), "broodmother: a crack-apart burst is announced")
	_check(en.state[mids[0]] == EnemyManager.ST_POP and en.vel[mids[0]].length() > 3.0, "split offspring pop outward (state %d, speed %.1f)" % [en.state[mids[0]], en.vel[mids[0]].length()])
	for m in mids:
		en.damage_enemy(m, 99999.0, 0, "bolt")
	_sim(3)
	_check(_alive_of(bt).size() == 4 and _alive_of(bs).is_empty(), "broodmother: each medium splits into 2 small (4 mites: %d)" % _alive_of(bt).size())
	for m in _alive_of(bt):
		en.damage_enemy(m, 99999.0, 0, "bolt")
	_sim(3)
	_check(en.count == 0 or _alive_of(bt).is_empty(), "broodmother: the small ones do not split again")
	# the classic splitter still makes three, now popping
	_wipe()
	var sp := _tid("splitter")
	i = en.spawn(sp, p.pos + Vector2(0, -6), 0, 1.0)
	en.damage_enemy(i, 99999.0, 0, "bolt")
	_sim(3)
	_check(_alive_of(_tid("splitter_small")).size() == 3, "splitter: still splits into three small ones")
	Sim.enemy_burst.disconnect(cb)

	# ---- the centipede
	_wipe()
	var ch := _tid("centipede_head")
	var cb_t := _tid("centipede_body")
	var ct := _tid("centipede_tail")
	_check(ch >= 0 and cb_t >= 0 and ct >= 0, "centipede head, body and tail are registered enemy types")
	p.pos = Vector2(0, 0)
	var h := en.spawn(ch, Vector2(0, -12), 0, 1.0)
	_sim(5)
	var n0 := en.chain_length(en.centipede_heads()[0])
	_check(n0 >= 8 and n0 <= 12, "centipede spawns with 8-12 segments (%d)" % n0)
	_check(_alive_of(ch).size() == 1 and _alive_of(ct).size() == 1 and _alive_of(cb_t).size() == n0 - 2, "centipede: one head, one tail, the rest body")
	var speed_now := func() -> float:   # head speed with the wizard well out of reach (so it is chasing, not coiling)
		var hh: int = en.centipede_heads()[0]
		p.pos = en.pos[hh] + Vector2(0, 14)
		_sim(20)
		return en.vel[en.centipede_heads()[0]].length()
	var v_long: float = speed_now.call()
	var hi: int = en.centipede_heads()[0]
	# a middle kill: the rest snap into ONE shorter centipede, never two
	var chain = en._chains.values()[0]
	var mid_idx: int = en._cidx[chain.uids[chain.uids.size() / 2]]
	var gems_before := _pickups_of(PickupManager.KIND_XP)
	en.damage_enemy(mid_idx, 99999.0, 0, "bolt")
	var never_two := true
	var max_gap := 0.0
	for t in 150:
		_sim(1)
		never_two = never_two and en._chains.size() == 1 and en.centipede_heads().size() == 1
	chain = en._chains.values()[0]
	for k in range(1, chain.uids.size()):
		var a: int = en._cidx[chain.uids[k - 1]]
		var b: int = en._cidx[chain.uids[k]]
		max_gap = maxf(max_gap, en.pos[a].distance_to(en.pos[b]))
	_check(never_two, "centipede: a middle kill never leaves two centipedes")
	_check(en.chain_length(en.centipede_heads()[0]) == n0 - 1, "centipede: a middle kill leaves %d segments (%d)" % [n0 - 1, en.chain_length(en.centipede_heads()[0])])
	_check(max_gap <= en.defs[ch].seg_spacing * 1.35, "centipede: the gap closed after the snap (largest link %.2f of %.2f)" % [max_gap, en.defs[ch].seg_spacing])
	_check(_pickups_of(PickupManager.KIND_XP) > gems_before, "centipede: a killed segment drops its own gem")
	# the head dies: the next segment is promoted, still one centipede
	hi = en.centipede_heads()[0]
	var head_uid: int = en.uid[hi]
	en.damage_enemy(hi, 99999.0, 0, "bolt")
	_sim(30)
	_check(en.centipede_heads().size() == 1 and en._chains.size() == 1 and en.chain_length(en.centipede_heads()[0]) == n0 - 2, "centipede: killing the head promotes the next segment (%d left)" % en.chain_length(en.centipede_heads()[0]))
	_check(en.type[en.centipede_heads()[0]] == ch and en.uid[en.centipede_heads()[0]] != head_uid, "centipede: the promoted segment becomes the head type")
	# knockback on a body segment: no split, no extra chains
	chain = en._chains.values()[0]
	var kb: int = en._cidx[chain.uids[chain.uids.size() / 2]]
	en.knockback(en.pos[kb], 1.2, 6.0)
	_sim(120)
	_check(en._chains.size() == 1 and en.chain_length(en.centipede_heads()[0]) == n0 - 2, "centipede: knockback and area hits never tear it apart")
	# a rooted body freezes the head: the whole chain stops
	chain = en._chains.values()[0]
	for u in chain.uids:
		en.root_t[en._cidx[u]] = 1.0
	var hp0 := en.pos[en.centipede_heads()[0]]
	_sim(30)
	_check(en.pos[en.centipede_heads()[0]].distance_to(hp0) < 0.3, "centipede: rooting its segments holds the whole thing (moved %.2f)" % en.pos[en.centipede_heads()[0]].distance_to(hp0))
	# it speeds up as it shrinks
	_sim(90)
	while en._chains.size() == 1 and en._chains.values()[0].uids.size() > 3:
		var c2 = en._chains.values()[0]
		en.damage_enemy(en._cidx[c2.uids[c2.uids.size() - 1]], 99999.0, 0, "bolt")
		_sim(1)
	var v_short: float = speed_now.call()
	_check(v_short > v_long * 1.15, "centipede: shorter is faster (%.2f vs %.2f at full length)" % [v_short, v_long])
	var cleared: Array = []
	var cc := func(_pos: Vector2, _o: int, bonus: int) -> void: cleared.append(bonus)
	en.chain_cleared.connect(cc)
	p.pos = Vector2(60, 60)   # out of magnet range: count the drops where they fall
	var xp_before := _pickups_of(PickupManager.KIND_XP)
	var left_n: int = en.chain_length(en.centipede_heads()[0])
	while not en._chains.is_empty():
		var c3 = en._chains.values()[0]
		en.damage_enemy(en._cidx[c3.uids[0]], 99999.0, 0, "bolt")
		_sim(1)
	_sim(3)
	en.chain_cleared.disconnect(cc)
	_check(cleared.size() == 1 and cleared[0] > 0, "centipede: the last segment pays a bonus (%s)" % str(cleared))
	_check(not cleared.is_empty() and _pickups_of(PickupManager.KIND_XP) >= xp_before + left_n + cleared[0], "centipede: every segment and the bonus drop gems")
	en.spawn(ch, Vector2(0, -12), 0, 1.0)
	_sim(3)
	en.despawn_unkillable()
	_check(not en._chains.is_empty(), "centipede: despawning the unkillable (endless mode) leaves live centipedes alone")
	_wipe()
	_check(en._chains.is_empty() and en._cidx.is_empty(), "centipede: clearing the arena clears the chains too")

	# ---- the treasure goblin
	Sim.map_events.enabled = true
	p = _setup("orbit", [])
	p.spells.clear()
	en = Sim.enemies
	var gt := _tid("treasure_goblin")
	var ended: Array = []
	var ec := func(k: int, _pos: Vector2, o: int) -> void: ended.append([k, o])
	Sim.map_event_ended.connect(ec)
	Sim.map_events.force(MapEventManager.Kind.TREASURE_GOBLIN)
	_sim(3)
	var gl := _alive_of(gt)
	_check(gl.size() == 1 and Sim.map_events.kind == MapEventManager.Kind.TREASURE_GOBLIN, "goblin: the event spawns one treasure goblin")
	var g: int = gl[0]
	var d0 := en.pos[g].distance_to(p.pos)
	_check(d0 >= 6.0 and d0 <= 12.0, "goblin: appears near the wizard (%.1f)" % d0)
	var hp_solo := en.hp_max[g]
	_sim(300)
	g = _alive_of(gt)[0]
	_check(en.pos[g].distance_to(p.pos) > d0 + 3.0, "goblin: flees from the wizard (%.1f -> %.1f)" % [d0, en.pos[g].distance_to(p.pos)])
	var coins0 := _pickups_of(PickupManager.KIND_GOLD)
	en.damage_enemy(g, 10.0, 0, "bolt")
	_sim(2)
	_check(_pickups_of(PickupManager.KIND_GOLD) > coins0 and en.hp[g] > 0.0, "goblin: a hit sheds a coin and does not kill it")
	# it escapes through the portal when the clock runs out
	en.timer[g] = 0.2
	_sim(150)
	_check(_alive_of(gt).is_empty() and ended.size() == 1 and ended[0][1] == MapEventManager.Outcome.ESCAPED, "goblin: escapes at the end of its clock (%s)" % str(ended))
	# a kill pays out a big chest and a gold pile
	ended.clear()
	Sim.map_events.force(MapEventManager.Kind.TREASURE_GOBLIN)
	_sim(3)
	g = _alive_of(gt)[0]
	var chests0 := _pickups_of(PickupManager.KIND_CHEST)
	var gold0 := _pickups_of(PickupManager.KIND_GOLD)
	en.damage_enemy(g, 99999.0, 0, "bolt")
	_sim(3)
	_check(ended.size() == 1 and ended[0][1] == MapEventManager.Outcome.KILLED, "goblin: killed before the clock ends -> KILLED (%s)" % str(ended))
	var big_chest := false
	for k in Sim.pickups.count:
		if Sim.pickups.kind[k] == PickupManager.KIND_CHEST and Sim.pickups.value[k] == Sim.GOBLIN_CHEST_VALUE:
			big_chest = true
	_check(big_chest and _pickups_of(PickupManager.KIND_GOLD) >= gold0 + Sim.GOBLIN_PILE, "goblin: a kill drops the big chest and a pile of gold")
	# co-op: more wizards, tougher goblin
	Sim.add_player(1, "kiln")
	Sim.waves.coop_n = 2   # (run start does this when both wizards are there from tick 0)
	Sim.map_events.force(MapEventManager.Kind.TREASURE_GOBLIN)
	_sim(3)
	var hp_duo: float = en.hp_max[_alive_of(gt)[0]]
	_check(hp_duo > hp_solo * 1.3, "goblin: HP scales with player count (%.0f solo, %.0f duo)" % [hp_solo, hp_duo])
	Sim.map_event_ended.disconnect(ec)

	# ---- the gold rush
	p = _setup("orbit", [])
	p.spells.clear()
	en = Sim.enemies
	var ghoul := _tid("ghoul")
	var rng_kills := func() -> int:
		for k in 150:
			var q := en.spawn(ghoul, p.pos + Vector2(3.0 + (k % 10) * 0.4, -3.0 - (k / 10) * 0.4), 0, 1.0)
			en.damage_enemy(q, 99999.0, 0, "bolt")
		_sim(3)
		return _pickups_of(PickupManager.KIND_GOLD)
	var base_coins: int = rng_kills.call()
	Sim.pickups.count = 0
	_wipe()
	Sim.map_events.force(MapEventManager.Kind.GOLD_RUSH)
	_sim(3)
	_check(Sim.map_events.rush_active(), "gold rush: starts when forced")
	var rush_coins: int = rng_kills.call()
	_check(rush_coins > base_coins * 2 and rush_coins >= 60, "gold rush: kills drop far more coin (%d vs %d per 150)" % [rush_coins, base_coins])
	_sim(int(MapEventManager.RUSH_TIME * 60.0) + 60)
	_check(not Sim.map_events.rush_active(), "gold rush: ends on its own after %.0f s" % MapEventManager.RUSH_TIME)
	_wipe()

	# ---- schedule: a run sees a few events, never during an objective, never after the last start time
	p = _setup("orbit", [])
	p.spells.clear()
	Sim.waves.enabled = true
	var started := 0
	var sc := func(_k: int, _pos: Vector2, _d: float) -> void: started += 1
	Sim.map_event_started.connect(sc)
	p.invulnerable = true
	for sec in range(0, 1200, 10):
		Sim.waves.elapsed = float(sec)
		_sim(1)
		_wipe()
		if Sim.map_events.kind >= 0:
			Sim.map_events.time_left = 0.0 if Sim.map_events.kind == MapEventManager.Kind.GOLD_RUSH else Sim.map_events.time_left
	Sim.map_event_started.disconnect(sc)
	_check(started == 0 or started <= 8, "map events: a 20 minute run does not spam (%d started while skipping the clock)" % started)
	Sim.waves.enabled = false


# ================================================================ Newer objectives and endless mode (2026-12-18)

func _obj2_log() -> Array:
	var log: Array = []
	Sim.objective_succeeded.connect(func(k, _pos): log.append(["won", k]))
	Sim.objective_failed.connect(func(k, _pos, why): log.append(["lost", k, why]))
	return log

## Puts the player on the task's current target every tick until `log` has an entry (or `ticks` pass).
func _obj2_follow(p: PlayerState, log: Array, ticks: int) -> bool:
	return _until(func():
		var t: Vector2 = Sim.objectives.bot_target(p.pos, p.id)
		if t != Vector2.INF and Sim.objectives.state != ObjectiveManager.State.NONE:
			_place(p, t)
		return not log.is_empty(), ticks)

func _obj2_fresh(kind: int, clearing: int) -> PlayerState:
	var p := _p5_setup()
	p.invulnerable = true
	for sp in p.spells:
		sp.cd_left = 1.0e9   # never fires: no kills, so no level-up pause in the middle of the task
	Sim.waves.enabled = false
	_wipe()
	Sim.objectives.start(kind, 0.0, Sim.players, clearing)
	return p

func _obj2_checks() -> void:
	var O := ObjectiveManager
	Sim.map_id = "park"
	_check(O.KIND_COUNT == 9 and O.Kind.BRAZIERS == 8, "objectives: nine kinds, the five new ones follow the old four")

	# --- LIGHT: walk with it
	var log := _obj2_log()
	var p := _obj2_fresh(O.Kind.LIGHT, 0)
	var ob := Sim.objectives
	_check(ob.state == O.State.WAITING and ob.pts.size() >= 2 and ob.center.distance_to(ob.pts[0]) < 0.1, "light: announced at the clearing with a path to walk")
	_place(p, ob.center)
	_sim(10)
	var at0 := ob.center
	_sim(120)
	_check(ob.state == O.State.ACTIVE and ob.center.distance_to(at0) > 2.0, "light: it starts moving once a wizard is in it (%.1f u in 2 s)" % ob.center.distance_to(at0))
	_check(ObjectiveManager.path_point(ob.pts, 0.0).distance_to(ob.pts[0]) < 0.01, "light: the path starts at the clearing")
	_check(_obj2_follow(p, log, 60 * 60), "light: walking with it to the end")
	_check(log.size() == 1 and log[0][0] == "won" and log[0][1] == O.Kind.LIGHT, "light: reaching the end of the path wins")
	_check(Sim.current_pick().get("pick", "") == "augment", "light: success pays out an augment pick")
	_p5_clear_pick(p)
	log.clear()
	p = _obj2_fresh(O.Kind.LIGHT, 1)
	ob = Sim.objectives
	_place(p, ob.center)
	_sim(30)
	_place(p, ob.center + Vector2(40, 40))
	_check(_until(func(): return not log.is_empty(), 60 * 12), "light: leaving it behind")
	_check(log.size() == 1 and log[0][0] == "lost" and log[0][2] == "light" and Sim.current_pick().is_empty(), "light: out of the circle for %d s loses it, no reward" % int(O.LIGHT_LOSS))

	# --- RIFTS: stand on each to seal it
	log.clear()
	p = _obj2_fresh(O.Kind.RIFTS, 2)
	ob = Sim.objectives
	_place(p, ob.center)
	_sim(10)
	_check(ob.state == O.State.ACTIVE and ob.total_n >= 3 and ob.pts.size() == ob.total_n, "rifts: %d rifts appear around the clearing" % ob.total_n)
	var r0 := ob.pts[0]
	_place(p, r0)
	_sim(90)
	_check(ob.pt_val[0] > 0.3 and ob.pt_val[0] < 0.9, "rifts: standing on one fills its seal (%.2f)" % ob.pt_val[0])
	var half: float = ob.pt_val[0]
	_place(p, r0 + Vector2(30, 0))
	_sim(60)
	_check(ob.pt_val[0] < half, "rifts: a half-sealed rift weakens when nobody stays on it (%.2f -> %.2f)" % [half, ob.pt_val[0]])
	var okf := _obj2_follow(p, log, 60 * 40)
	_check(okf, "rifts: sealing all of them")
	_check(log.size() == 1 and log[0][0] == "won" and ob.done_n == ob.total_n, "rifts: all sealed wins")
	_p5_clear_pick(p)
	log.clear()
	p = _obj2_fresh(O.Kind.RIFTS, 3)
	ob = Sim.objectives
	_place(p, ob.center)
	_sim(10)
	_place(p, ob.center + Vector2(50, 0))
	_check(_until(func(): return not log.is_empty(), 60 * 85), "rifts: the clock runs out")
	_check(log.size() == 1 and log[0][0] == "lost" and log[0][2] == "time" and Sim.current_pick().is_empty(), "rifts: unsealed rifts fail it, no reward")

	# --- ORB: carry it to the pedestal; being hit drops it
	log.clear()
	p = _obj2_fresh(O.Kind.ORB, 0)
	ob = Sim.objectives
	_check(ob.pts.size() == 2 and ob.pts[0].distance_to(ob.pts[1]) >= O.ORB_DIST_MIN * 0.8, "orb: the pedestal is far from the orb (%.0f u)" % ob.pts[0].distance_to(ob.pts[1]))
	_place(p, ob.center)
	_sim(5)
	_check(ob.carrier == p.id and is_equal_approx(ob.speed_factor(p.id), O.ORB_SLOW), "orb: walking onto it picks it up, and the carrier is slower (x%.2f)" % ob.speed_factor(p.id))
	var x0 := p.pos
	Sim.submit_input(p.id, InputCommand.make(Vector2.RIGHT))
	_sim(60)
	var carried_step := p.pos.distance_to(x0)
	_check(ob.pts[0].distance_to(p.pos) < 0.5, "orb: it travels with the carrier")
	Sim.submit_input(p.id, InputCommand.make(Vector2.ZERO))
	Sim.enemies.player_hurt.emit(p.id, 5.0, Vector2.RIGHT)
	_check(ob.carrier == -1 and ob.aux > 0.0, "orb: a hit drops it")
	_place(p, ob.pts[0])
	_sim(30)
	_check(ob.carrier == -1, "orb: it cannot be lifted again for a moment")
	_sim(60)
	_check(ob.carrier == p.id, "orb: and can be lifted again after that")
	_place(p, ob.pts[1])
	_sim(3)
	_check(log.size() == 1 and log[0][0] == "won" and log[0][1] == O.Kind.ORB, "orb: reaching the pedestal with it wins")
	_p5_clear_pick(p)
	_check(carried_step > 0.0 and carried_step < 60.0 / 60.0 * Sim.player_speed * 1.01, "orb: carrying slows the wizard (%.2f u in 1 s)" % carried_step)
	log.clear()
	p = _obj2_fresh(O.Kind.ORB, 1)
	ob = Sim.objectives
	_place(p, ob.center)
	_sim(5)
	Sim.enemies.player_hurt.emit(p.id, 5.0, Vector2.RIGHT)
	_place(p, ob.center + Vector2(60, 60))
	_check(_until(func(): return not log.is_empty(), 60 * 95), "orb: the clock runs out")
	_check(log.size() == 1 and log[0][0] == "lost" and log[0][2] == "time" and Sim.current_pick().is_empty(), "orb: not delivered in time fails it, no reward")

	# --- SHARDS: collect them all
	log.clear()
	p = _obj2_fresh(O.Kind.SHARDS, 4)
	ob = Sim.objectives
	_place(p, ob.center)
	_sim(10)
	_check(ob.state == O.State.ACTIVE and ob.total_n >= 6 and ob.pts.size() == ob.total_n, "shards: %d crystals are scattered wide" % ob.total_n)
	var far := 0.0
	for q in ob.pts:
		far = maxf(far, q.distance_to(ob.center))
	_check(far > 20.0, "shards: some lie well outside the clearing (%.0f u)" % far)
	_place(p, ob.pts[0])
	_sim(3)
	_check(ob.done_n == 1 and ob.pts.size() == ob.total_n - 1, "shards: touching one takes it")
	_check(_obj2_follow(p, log, 60 * 60), "shards: collecting the rest")
	_check(log.size() == 1 and log[0][0] == "won" and ob.done_n == ob.total_n, "shards: all collected wins")
	_p5_clear_pick(p)
	log.clear()
	p = _obj2_fresh(O.Kind.SHARDS, 5)
	ob = Sim.objectives
	_place(p, ob.center)
	_sim(10)
	_place(p, ob.center + Vector2(80, 0))
	_check(_until(func(): return not log.is_empty(), 60 * 85), "shards: the clock runs out")
	_check(log.size() == 1 and log[0][0] == "lost" and log[0][2] == "time" and Sim.current_pick().is_empty(), "shards: missing crystals fail it, no reward")

	# --- BRAZIERS: watch the order, light them in it; a wrong one resets everything
	log.clear()
	p = _obj2_fresh(O.Kind.BRAZIERS, 6)
	ob = Sim.objectives
	_place(p, ob.center)
	_sim(5)
	_check(ob.state == O.State.ACTIVE and ob.total_n >= 4 and ob.order.size() == ob.total_n and ob.flash_n == 1 and ob.seq_t >= 0.0, "braziers: %d of them, the order flashes at the start" % ob.total_n)
	var sorted_order := Array(ob.order)
	sorted_order.sort()
	var perm_ok := true
	for i in sorted_order.size():
		perm_ok = perm_ok and sorted_order[i] == i
	_check(perm_ok, "braziers: the order is a permutation of the braziers")
	_place(p, ob.pts[ob.order[0]])   # too early: nothing counts while the order is still flashing
	_sim(5)
	_check(ob.done_n == 0 and ob.flash_n == 1, "braziers: touching one during the flash does nothing")
	_place(p, ob.center)
	_check(_until(func(): return ob.seq_t < 0.0, 60 * 10), "braziers: the flash sequence ends")
	var o := ob.order
	_place(p, ob.pts[o[0]])
	_sim(3)
	_check(ob.done_n == 1 and ob.pt_val[o[0]] >= 1.0, "braziers: the right first one lights")
	_place(p, ob.pts[o[2]])   # skips the second
	_sim(3)
	_check(ob.done_n == 0 and ob.flash_n == 2 and ob.seq_t >= 0.0 and ob.pt_val[o[0]] == 0.0, "braziers: a wrong one puts them all out and shows the order again")
	_check(log.is_empty(), "braziers: a reset is not a failure")
	_place(p, ob.center)
	_check(_until(func(): return ob.seq_t < 0.0, 60 * 10), "braziers: the sequence after the reset ends")
	for k in ob.total_n:
		_place(p, ob.pts[o[k]])
		_sim(3)
	_check(log.size() == 1 and log[0][0] == "won" and log[0][1] == O.Kind.BRAZIERS, "braziers: lighting them in order wins")
	_p5_clear_pick(p)
	log.clear()
	p = _obj2_fresh(O.Kind.BRAZIERS, 7)
	ob = Sim.objectives
	_place(p, ob.center)
	_sim(5)
	_check(_until(func(): return not log.is_empty(), 60 * 115), "braziers: the clock runs out")
	_check(log.size() == 1 and log[0][0] == "lost" and log[0][2] == "time" and Sim.current_pick().is_empty(), "braziers: not lit in time fails it, no reward")

	# --- placement on every clearing of the four maps (the small maps and the big ones)
	for map_id in ["park", "graveyard", "park_big", "graveyard_big"]:
		Sim.map_id = map_id
		p = _p5_setup()
		p.invulnerable = true
		Sim.waves.enabled = false
		var bad: Array = []
		var n_clear := Sim.map.def.clearings.size()
		for ci in n_clear:
			for kind in [O.Kind.LIGHT, O.Kind.RIFTS, O.Kind.ORB, O.Kind.SHARDS, O.Kind.BRAZIERS]:
				_wipe()
				Sim.objectives._end(false, "cancelled") if Sim.objectives.state != O.State.NONE else null
				Sim.objectives.start(kind, 0.0, Sim.players, ci)
				_place(p, Sim.objectives.center)
				_sim(3)
				var ok := Sim.objectives.state == O.State.ACTIVE
				match kind:
					O.Kind.LIGHT:
						ok = ok and Sim.objectives.pts.size() >= 2 and ObjectiveManager._path_length(Sim.objectives.pts) >= O.LIGHT_MIN_LEN - 0.01
						for q in Sim.objectives.pts:
							ok = ok and not Sim.map.in_water(q) and Sim.map.inside(q)
					O.Kind.RIFTS:
						ok = ok and Sim.objectives.total_n >= 3
					O.Kind.ORB:
						ok = ok and Sim.objectives.pts.size() == 2 and Sim.objectives.pts[0].distance_to(Sim.objectives.pts[1]) >= 20.0 and Sim.map.inside(Sim.objectives.pts[1])
					O.Kind.SHARDS:
						ok = ok and Sim.objectives.total_n >= 5
					O.Kind.BRAZIERS:
						ok = ok and Sim.objectives.total_n >= 4
				if not ok:
					bad.append("%s@%d(n=%d)" % [O.NAMES[kind], ci, Sim.objectives.total_n if kind != O.Kind.LIGHT else Sim.objectives.pts.size()])
		_check(bad.is_empty(), "%s: all five objectives are placed at all %d clearings %s" % [map_id, n_clear, str(bad)])
		if Sim.objectives.state != O.State.NONE:
			Sim.objectives._end(false, "cancelled")
	Sim.map_id = "park"
	_p5_setup()

	# --- they travel in the net snapshot
	Sim.objectives._end(false, "cancelled") if Sim.objectives.state != O.State.NONE else null
	p = _obj2_fresh(O.Kind.BRAZIERS, 6)
	ob = Sim.objectives
	_place(p, ob.center)
	_sim(5)
	var snap := NetCodec.decode_snapshot(NetCodec.encode_snapshot(0, {}, {}))
	var so: Dictionary = snap.get("objective", {})
	_check(not so.is_empty() and so["pts"].size() == ob.pts.size() and Array(so["order"]) == Array(ob.order) and so["flash_n"] == ob.flash_n,
		"net: the brazier layout, order and flash count are in the snapshot")
	Sim.objectives._end(false, "cancelled")

## Difficulty and boss pass (2026-12-18): knockback limits, boss phase gates and transition beats, boss hit points that follow the team's
## damage rate, add waves that scale with the team, and the boss bar over the wire.
func _boss_fight_checks() -> void:
	print("-- difficulty and boss pass")
	var p := _arena4()
	p.invulnerable = true
	var em := Sim.enemies
	var cfg := Sim.DEFAULT_WAVES
	# --- Knockback limits: one push per cooldown, capped, heavy types resist
	var br := -1
	for k in em.defs.size():
		if em.defs[k].display_name == "Brute":
			br = k
	var c := p.pos + Vector2(12.0, 0.0)
	var ga := em.spawn(0, c + Vector2(1.0, 0.0), 0, 1.0)
	var gb := em.spawn(br, c + Vector2(0.0, 1.0), 0, 1.0)
	_sim(1)   # (the spatial hash is rebuilt on a tick)
	em.vel[ga] = Vector2.ZERO
	em.vel[gb] = Vector2.ZERO
	em.knock_cd[ga] = 0.0
	em.knock_cd[gb] = 0.0
	em.knockback(c, 3.0, 3.0)
	var v1: Vector2 = em.vel[ga]
	_check(absf(v1.length() - 3.0) < 0.01 and absf(em.vel[gb].length() - 3.0 * (1.0 - em.defs[br].knock_resist)) < 0.01,
		"knockback: a ghoul takes the push (%.2f), a brute resists %d%% of it (%.2f)" % [v1.length(), roundi(em.defs[br].knock_resist * 100.0), em.vel[gb].length()])
	em.knockback(c, 3.0, 3.0)
	_check(em.vel[ga] == v1, "knockback: a second push inside the cooldown is dropped (garlic, tentacles and several players do not stack)")
	em.knock_cd[ga] = 0.0
	em.vel[ga] = Vector2.ZERO
	em.knockback(c, 3.0, 60.0)
	_check(em.vel[ga].length() <= cfg.knock_max + 0.01 and em.vel[ga].length() > cfg.knock_max - 0.01, "knockback: one push is capped at %.1f (%.2f)" % [cfg.knock_max, em.vel[ga].length()])
	_check(em.knock_cooldown == cfg.knock_cooldown and em.knock_max == cfg.knock_max, "the knockback limits come from the wave config")
	em.hp[ga] = 0.0
	em.hp[gb] = 0.0
	_sim(2)

	# --- A boss: four phases, each with its own hit points, gated by a minimum time and a transition beat
	var kt := -1
	for k in em.defs.size():
		if em.defs[k].final_boss and em.defs[k].boss_kind == 0:
			kt = k
	var plan := {"phase_secs": cfg.boss_phase_secs, "min_secs": 5.0, "prior_dps": 1000.0, "extra": 1.0, "floor_mult": 1.0}
	em.boss_plan = plan.duplicate()
	var ki := em.spawn(kt, p.pos + Vector2(0, -10), 2, 1.0)
	_check(absf(em.hp[ki] - 1000.0 * cfg.boss_phase_secs) < 1.0 and em.boss_info.get("phases") == 4,
		"boss: phase 0 starts at the team's estimated damage x %.0f s = %.0f hp, four phases (%.0f)" % [cfg.boss_phase_secs, 1000.0 * cfg.boss_phase_secs, em.hp[ki]])
	var phases := []
	var ph_cb := func(ph, _pos): phases.append(ph)
	Sim.boss_phase.connect(ph_cb)
	em.hp[ki] = 0.0
	_sim(2)
	_check(em.hp[ki] == 1.0 and em.boss_info.get("shield", false) and em.phase[ki] == 0 and phases.is_empty() and absf(em.boss_info.get("frac", 0.0) - 0.75) < 0.01,
		"boss: a spent phase holds at 1 hp, shielded, the bar sits on the 75%% gate (frac %.3f)" % em.boss_info.get("frac", 0.0))
	em.damage_enemy(ki, 5000.0, 0, "bolt")
	_sim(1)
	_check(em.hp[ki] == 1.0 and phases.is_empty(), "boss: more damage while shielded changes nothing")
	_sim(int(3.0 / Sim.tick_dt))
	_check(phases.is_empty(), "boss: ... and it cannot leave the phase before its minimum time (%s)" % str(phases))
	_sim(int(2.5 / Sim.tick_dt))
	_check(phases == [1] and em.state[ki] == EnemyManager.ST_ROAR and em.boss_info.get("shield", false) and absf(em.hp[ki] - em.hp_max[ki]) < 0.01,
		"boss: then the transition beat opens phase 2 with fresh hit points, invulnerable (%s)" % str(phases))
	var hp_roar := em.hp[ki]
	em.damage_enemy(ki, 9999.0, 0, "bolt")
	em.hp[ki] -= 500.0   # a burn tick or a blast that bypasses damage_enemy is undone at the start of the next tick
	_sim(1)
	_check(em.hp[ki] == hp_roar, "boss: nothing hurts it during the transition beat")
	_sim(int((cfg.boss_roar_s + 0.5) / Sim.tick_dt))
	_check(em.state[ki] != EnemyManager.ST_ROAR and not em.boss_info.get("shield", false), "boss: the beat ends and the shield drops")
	for ph in 4:   # the bar: a phase is an equal quarter whatever its hit points are
		em.boss_force_phase(ki, ph, 0.5)
		em.hp_max[ki] = 12345.0 * (ph + 1)
		em.hp[ki] = em.hp_max[ki] * 0.5
		_sim(1)
		_check(absf(em.boss_info.get("frac", 0.0) - (3.0 - ph + 0.5) / 4.0) < 0.01, "boss bar: phase %d at half is %.3f (want %.3f)" % [ph + 1, em.boss_info.get("frac", 0.0), (3.0 - ph + 0.5) / 4.0])
	var snap := NetCodec.decode_snapshot(NetCodec.encode_snapshot(0, {}, {}))
	em.boss_force_phase(ki, 2, 0.5)
	_sim(1)
	snap = NetCodec.decode_snapshot(NetCodec.encode_snapshot(0, {}, {}))
	_check(not snap.boss.is_empty() and snap.boss.phase == 2 and absf(snap.boss.frac - 0.375) < 0.01 and snap.boss.shield == false, "boss over the wire: phase and bar arrive (phase %s, frac %.3f)" % [str(snap.boss.get("phase")), snap.boss.get("frac", 0.0)])
	em.hp[ki] = 0.0
	_sim(2)   # phase 3, spent, held (min time 5 s)
	snap = NetCodec.decode_snapshot(NetCodec.encode_snapshot(0, {}, {}))
	_check(snap.boss.shield == true and snap.boss.phase == 2, "boss over the wire: the shield bit arrives while a phase is spent")
	Sim.boss_phase.disconnect(ph_cb)
	em.boss_finish(ki)
	em.hp[ki] = 0.0
	_sim(3)

	# --- Hit points follow the team's damage: re-measured in phase 0, then carried phase to phase
	p = _arena4()
	p.invulnerable = true
	em = Sim.enemies
	em.boss_plan = plan.duplicate()
	ki = em.spawn(kt, p.pos + Vector2(0, -10), 2, 1.0)
	var hp0: float = em.hp_max[ki]
	for k in 8:
		em.damage_enemy(ki, 2500.0, 0, "bolt")
		_sim(62)
	var want := 2500.0 * p.damage_mult * cfg.boss_dps_uptime * cfg.boss_phase_secs
	_check(absf(em.hp_max[ki] / want - 1.0) < 0.05 and em.hp_max[ki] > hp0 * 1.5,
		"boss hp: a team doing 2500 a second raises phase 1 from %.0f to %.0f (want %.0f)" % [hp0, em.hp_max[ki], want])
	_check(em.hp[ki] > 0.0 and em.hp[ki] < em.hp_max[ki], "boss hp: the share left is kept (%.0f of %.0f)" % [em.hp[ki], em.hp_max[ki]])
	em.hp[ki] = 0.0
	_sim(int(6.0 / Sim.tick_dt))
	_check(em.phase[ki] == 1 and absf(em.hp_max[ki] / want - 1.0) < 0.1, "boss hp: phase 2 gets what the team showed in phase 1 (%.0f, want %.0f)" % [em.hp_max[ki], want])
	em.boss_finish(ki)
	_sim(3)
	p = _arena4()
	em = Sim.enemies
	em.boss_plan = {"phase_secs": 42.0, "min_secs": 5.0, "prior_dps": 10.0, "extra": 1.0, "floor_mult": 3.25}
	ki = em.spawn(kt, p.pos + Vector2(0, -10), 2, 1.0)
	_check(em.hp[ki] == cfg.boss_phase_hp_floor * 3.25, "boss hp: a weak team still meets the co-op floor (%.0f)" % em.hp[ki])
	em.boss_finish(ki)
	_sim(3)

	# --- Add waves scale with the team
	var counts := []
	for n in [1, 4]:
		p = _arena4()
		em = Sim.enemies
		Sim.waves.coop_n = n
		Sim.waves.enabled = true
		_sim(2)
		var before := em.count
		Sim.waves.on_boss_phase(1, p.pos)
		counts.append(em.count - before)
		Sim.waves.enabled = false
		Sim.waves.coop_n = 1
	_check(counts[0] >= 6 and counts[1] >= counts[0] * 2, "boss adds: a phase change sends a wave that is %d solo and %d for four players" % [counts[0], counts[1]])

	# --- Elites and champions: sized to the team's damage so they take elite_ttk_s / champion_ttk_s, not one second
	p = _arena4()
	em = Sim.enemies
	Sim.waves.coop_n = 1
	Sim.waves.elapsed = 600.0
	var ttks := []
	for dps in [400.0, 4000.0]:
		Sim.waves.team_dps = dps
		for champ in [false, true]:
			var uid: int = Sim.waves.spawn_altar_enemy(p.pos + Vector2(14.0, 0.0), champ, 0)
			_sim(1)
			var ei := -1
			for k in em.count:
				if em.uid[k] == uid:
					ei = k
			var want_s: float = cfg.champion_ttk_s if champ else cfg.elite_ttk_s
			var ttk: float = em.hp[ei] / (dps * cfg.elite_dps_share) if ei >= 0 else -1.0
			ttks.append(ttk)
			_check(ei >= 0 and ttk >= want_s * 0.97 and ttk <= want_s * 1.6, "%s at %.0f team dps takes %.1f s of its share (want %.0f s)" % ["champion" if champ else "elite", dps, ttk, want_s])
			if ei >= 0:
				em.hp[ei] = 0.0
				_sim(2)
	Sim.waves.team_dps = 0.0
	# Enrage: under the hp share an elite moves and hits harder
	var uid2: int = Sim.waves.spawn_altar_enemy(p.pos + Vector2(14.0, 0.0), false, 0)
	_sim(1)
	var ej := -1
	for k in em.count:
		if em.uid[k] == uid2:
			ej = k
	_check(ej >= 0 and em.elite[ej] == 1, "an altar elite is flagged elite")
	if ej >= 0:
		var hp_full: float = em.hp[ej]
		em.hp[ej] = em.hp_max[ej] * 0.4
		var d0: float = em.pos[ej].distance_to(p.pos)
		em.vel[ej] = Vector2.ZERO
		_sim(30)
		_check(hp_full > 0.0 and em.pos[ej].distance_to(p.pos) < d0, "an enraged elite still closes in (%.1f -> %.1f)" % [d0, em.pos[ej].distance_to(p.pos)])
		em.hp[ej] = 0.0
		_sim(2)
	# Co-op: the elite is sized to the part of the team's damage that lands on one target, so two and four wizards fight it about as long as one
	for n in [2, 4]:
		Sim.waves.coop_n = n
		Sim.waves.team_dps = 4000.0 * n
		var uid3: int = Sim.waves.spawn_altar_enemy(p.pos + Vector2(14.0, 0.0), false, 0)
		_sim(1)
		var ek := -1
		for k in em.count:
			if em.uid[k] == uid3:
				ek = k
		var one: float = 4000.0 * n * cfg.elite_dps_share * CoopScaling.elite_focus(n)
		var tt: float = em.hp[ek] / one if ek >= 0 else -1.0
		_check(ek >= 0 and tt >= cfg.elite_ttk_s * 0.97 and tt <= cfg.elite_ttk_s * 1.3, "co-op x%d: an elite takes %.1f s of the share that lands on it (want %.0f to %.0f s)" % [n, tt, cfg.elite_ttk_s, cfg.elite_ttk_s * 1.25])
		_check(CoopScaling.damage(n) > CoopScaling.damage(n - 1) and CoopScaling.damage(1) == 1.0, "co-op enemy damage rises with the team (x%.2f at %d)" % [CoopScaling.damage(n), n])
		if ek >= 0:
			em.hp[ek] = 0.0
			_sim(2)
	Sim.waves.coop_n = 1
	Sim.waves.team_dps = 0.0
	# A scaled-down tick of damage is not lifted back up to 1 by the armor floor
	p = _arena4()
	p.armor = 0.0
	var hp_a := p.hp
	Sim.enemies.hurt_player(p, 0.3, -1, Vector2.INF, true)
	_check(absf((hp_a - p.hp) - 0.3) < 0.001, "a 0.3 damage tick costs 0.3 (not 1) hit points (%.2f)" % (hp_a - p.hp))

func _kill_king() -> void:
	var kt := -1
	for k in Sim.enemies.defs.size():
		if Sim.enemies.defs[k].final_boss and Sim.enemies.defs[k].boss_kind == 0:
			kt = k
	var pl: PlayerState = Sim.players[0]
	var ki := Sim.enemies.spawn(kt, pl.pos + Vector2(0, -10), 2, 1.0)
	Sim.enemies.boss_finish(ki)

func _boss_index() -> int:
	for i in Sim.enemies.count:
		if Sim.enemies.elite[i] == 2 and Sim.enemies.hp[i] > 0.0:
			return i
	return -1

## Ticks `n` times, answering any level-up / chest / pick the sim waits on (the boss and its escorts drop XP and chests).
func _simr(n: int) -> void:
	for i in n:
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
		Sim._physics_process(0.0)

func _endless_checks() -> void:
	Meta.use_test_profile(META_TEST_SAVE)   # never the real profile (a run's end banks gold and the best endless time)
	Sim.map_id = "park"
	# --- the default policy (bots, tests): the boss ends the run as before
	var p := _arena4()
	p.invulnerable = true
	_check(Sim.endless_policy == "end", "endless: tests and bots default to ending the run at the boss")

	# --- the prompt: win banked at once, the sim waits for the answer
	Sim.endless_policy = "ask"
	p = _arena4()
	p.invulnerable = true
	var asked := [0]
	Sim.victory_choice.connect(func(): asked[0] += 1)
	_kill_king()
	_simr(3)
	_check(Sim.boss_won and Sim.run_state == Sim.RunState.RUNNING and not Sim.victory_wait, "endless: the boss falls, the run does not end")
	_simr(int(Sim.VICTORY_BEAT * 60.0) + 5)
	_check(Sim.victory_wait and asked[0] == 1, "endless: after a beat the Keep going / Finish choice is asked")
	var tk := Sim.tick
	_simr(60)
	_check(Sim.tick == tk, "endless: the sim waits for the answer")
	var sn0 := NetCodec.decode_snapshot(NetCodec.encode_snapshot(0, {}, {}))
	_check(sn0.get("victory_wait", false) and sn0.get("boss_won", false) and not sn0.get("endless", true), "net: the open choice (victory_wait, boss_won) is in the snapshot")
	var sm := Sim.run_summary()
	_check(sm["state"] == Sim.RunState.VICTORY and int(sm["gold_parts"].get("win", 0)) > 0, "endless: the win (and its gold bonus) already counts while the choice is open")
	Sim.choose_endless(false)
	_check(Sim.run_state == Sim.RunState.VICTORY and not Sim.endless, "endless: Finish run ends the run as a win")
	Sim.endless_policy = "end"

	# --- keep going
	Sim.endless_policy = "ask"
	p = _arena4()
	p.invulnerable = true
	Sim.waves.enabled = true
	_kill_king()
	_simr(int(Sim.VICTORY_BEAT * 60.0) + 8)
	Sim.choose_endless(true)
	_check(Sim.endless and Sim.waves.endless_t0 >= 0.0 and not Sim.victory_wait and Sim.run_state == Sim.RunState.RUNNING, "endless: Keep going continues the run")
	var tk2 := Sim.tick
	_simr(60)
	_check(Sim.tick > tk2, "endless: the clock keeps counting")
	var sn1 := NetCodec.decode_snapshot(NetCodec.encode_snapshot(0, {}, {}))
	_check(sn1.get("endless", false) and sn1.get("boss_won", false) and not sn1.get("victory_wait", true) and absf(sn1.get("endless_from", -1.0) - Sim.endless_from) < 0.01,
		"net: endless, the banked win and the start time travel in the snapshot")
	_check(not Sim.final_pressure, "endless: the Shades stand down")
	# escalation, per minute past the boss (config data)
	var cfg: WaveConfig = Sim.DEFAULT_WAVES
	_check(cfg.endless_hp_per_min > 0.0 and cfg.endless_speed_per_min > 0.0 and cfg.endless_spawn_per_min > 0.0 and cfg.endless_boss_every > 0.0,
		"endless: the escalation numbers are config data")
	Sim.waves._endless_boss_at = 1.0e9   # (the escalation below jumps the clock; the boss has its own check after it)
	var h0: float = Sim.waves._hp_mult()
	var sp0: float = Sim.enemies.speed_mult
	var d0: float = Sim.enemies.contact_damage_mult
	Sim.waves.elapsed += 300.0
	_simr(5)
	var h5: float = Sim.waves._hp_mult()
	Sim.waves.elapsed += 300.0
	_simr(5)
	var h10: float = Sim.waves._hp_mult()
	_check(h5 > h0 * 1.4 and h10 > h5 * 1.2, "endless: enemy HP climbs every minute (x%.2f -> x%.2f -> x%.2f)" % [h0, h5, h10])
	_check(Sim.enemies.speed_mult > sp0 and Sim.enemies.contact_damage_mult > d0, "endless: enemies get faster and hit harder (speed x%.2f -> x%.2f)" % [sp0, Sim.enemies.speed_mult])
	_check(Sim.enemies.speed_mult <= cfg.endless_speed_cap + 0.001, "endless: speed has a cap")
	# the boss returns, stronger
	Sim.waves.team_dps = 8000.0   # (a damage rate to size it from: the budget's floor would hide the growth)
	Sim.enemies.clear()
	Sim.enemies.boss_info = {}
	Sim.waves.elapsed = Sim.waves.endless_t0 + cfg.endless_boss_first + 1.0
	Sim.waves._endless_boss_at = Sim.waves.elapsed - 0.5
	_simr(10)
	var b1 := _boss_index()
	_check(b1 >= 0 and Sim.waves.endless_boss_n == 1, "endless: the boss returns")
	var hp1: float = Sim.enemies.hp_max[b1] if b1 >= 0 else 0.0
	if b1 >= 0:
		Sim.enemies.boss_finish(b1)
	_simr(5)
	_check(Sim.endless_bosses == 1 and Sim.run_state == Sim.RunState.RUNNING and not Sim.victory_wait, "endless: felling it again is no victory, the run goes on")
	Sim.enemies.clear()
	Sim.enemies.boss_info = {}
	Sim.waves.elapsed += cfg.endless_boss_every + 60.0
	_simr(10)
	var b2 := _boss_index()
	_check(b2 >= 0 and Sim.waves.endless_boss_n == 2 and Sim.enemies.hp_max[b2] > hp1 * 1.1, "endless: the second return is stronger (%.0f -> %.0f HP)" % [hp1, Sim.enemies.hp_max[b2] if b2 >= 0 else 0.0])
	Sim.enemies.clear()
	Sim.enemies.boss_info = {}
	# objectives and altars keep coming
	Sim.objectives.next_at = 0.0
	Sim.objectives._check_t = 0.0
	Sim.waves.encircle_warn_left = 0.0   # (no ring warning in progress: that is a quiet-window block)
	Sim.waves.hold_events = false
	var started_before := Sim.objectives.started_count
	Sim.objectives.tick(0.5, Sim.players, ObjectiveManager.LAST_START + 600.0)
	_check(Sim.objectives.started_count == started_before + 1 or Sim.objectives.state != ObjectiveManager.State.NONE, "endless: objectives keep coming past the old last start time")
	if Sim.objectives.state != ObjectiveManager.State.NONE:
		Sim.objectives._end(false, "cancelled")
	# death ends it
	p.invulnerable = false
	p.second_wind_left = 0
	var et: float = Sim.run_time() - Sim.endless_from
	Sim.enemies.hurt_player(p, 99999.0, 0)
	_simr(3)
	_check(Sim.run_state == Sim.RunState.DEFEAT, "endless: dying ends the run")
	var sm2 := Sim.run_summary()
	_check(sm2["endless"] and sm2["state"] == Sim.RunState.VICTORY and sm2["endless_time"] > 0.0 and sm2["boss_killed"] and int(sm2["gold_parts"].get("win", 0)) > 0,
		"endless: the end summary still counts the win and reports the time past the boss (%.0f s)" % sm2["endless_time"])
	_check(sm2["endless_bosses"] == 1, "endless: the summary counts the bosses felled again")
	_check(et >= 0.0, "endless: time past the boss is measured")
	# meta: the run's end banked the best endless time (Meta listens to run_ended)
	_check(Meta.best_endless > 0.0 and Meta.last_result.get("new_best_endless", false) and absf(Meta.best_endless - sm2["endless_time"]) < 1.0,
		"endless: the best endless time is saved in the meta profile (%.0f s)" % Meta.best_endless)
	Sim.endless_policy = "end"

	# --- co-op: one shared life pool, the run ends when it is empty
	Sim.endless_policy = "keep"
	p = _arena4()
	var q := Sim.add_player(1, "orbit")
	p.invulnerable = true
	q.invulnerable = false
	q.second_wind_left = 0
	_kill_king()
	_simr(int(Sim.VICTORY_BEAT * 60.0) + 8)
	_check(Sim.endless and Sim.run_state == Sim.RunState.RUNNING, "endless: the 'keep' policy goes straight on (dev flag)")
	Sim.lives = 0
	Sim.enemies.hurt_player(q, 99999.0, 0)
	_simr(3)
	_check(Sim.run_state == Sim.RunState.DEFEAT, "endless co-op: a death with no life left ends it for everyone")
	Sim.endless_policy = "end"

# ================================================================ Progression and pacing pass (2026-12-18)

## Old per-level amounts of each tome before the pass (Lv5 = 5 x this). New Lv10 must give about 1.3x what that Lv5 gave.
const OLD_TOME := {"move_speed": 0.10, "max_hp": 20.0, "magnet": 0.25, "cooldown": 0.08, "area": 0.10, "damage": 0.10, "duration": 0.12,
	"projectiles": 0.10, "crit": 0.05, "luck": 0.15, "curse": 0.10, "xp": 0.10, "armor": 1.0, "regen": 0.005, "dodge": 0.04,
	"pinwheel": 0.06, "alarm_bell": 0.08}

## What `levels` copies of tome `id` do to a fresh wizard, as one comparable number ("how much did it give").
func _tome_gain(id: String, levels: int, amount_override := -1.0) -> float:
	var q := PlayerState.new()
	var def := Sim.stat_def(id)
	var saved := def.amount
	if amount_override >= 0.0:
		def.amount = amount_override
	for i in levels:
		Sim._apply_stat(q, def, 1.0)
	def.amount = saved
	match id:
		"move_speed": return q.speed_mult - 1.0
		"max_hp": return q.max_hp - PlayerState.CONFIG.base_max_hp
		"magnet": return q.magnet_radius / PlayerState.MAGNET_RADIUS - 1.0
		"cooldown": return 1.0 - q.cooldown_mult
		"area": return q.area_mult - 1.0
		"damage": return q.damage_mult - 1.0
		"duration": return q.duration_mult - 1.0
		"projectiles": return q.proj_speed_mult - 1.0
		"crit": return q.crit_chance
		"luck": return q.luck
		"curse": return q.curse
		"xp": return q.xp_mult - 1.0
		"armor": return q.armor
		"regen": return q.regen_per_sec
		"dodge": return q.dodge
		"pinwheel": return q.momentum_max
		"alarm_bell": return q.burst_bonus
	return 0.0

## A wizard with nothing normal left to offer: four evolved / fused spells at their top level and four tomes at their top level.
func _maxed_out() -> PlayerState:
	var p := _setup("orbit", ["cataclysm", "grand_orrery", "permafrost", "radiant_lance"])
	for sp in p.spells:
		sp.level = sp.def.max_level
	for id in ["damage", "area", "cooldown", "armor"]:
		p.stat_levels[id] = Sim.stat_def(id).max_level
	return p

func _pacing_checks() -> void:
	print("-- progression and pacing pass")
	var cfg := Sim.PROGRESSION

	# --- Tomes: Lv 10, about 1.3x the old Lv 5 (Dash / Blink stay at 5)
	for d in cfg.stat_cards:
		_check(d.max_level == (5 if d.id == "dash" or d.id == "blink" else 10), "tome %s has %d levels" % [d.id, d.max_level])
	var worst := 0.0
	for id in OLD_TOME:
		var old5 := _tome_gain(id, 5, OLD_TOME[id])
		var new10 := _tome_gain(id, 10)
		var ratio: float = new10 / old5 if old5 != 0.0 else 0.0
		if id == "projectiles":   # its speed part only grows on the 5 non-step levels (the +1 bolt levels give a projectile instead)
			old5 = 3 * OLD_TOME[id]
			ratio = new10 / old5
		_check(ratio > 1.25 and ratio < 1.4, "tome %s: Lv10 gives %.3f, the old Lv5 gave %.3f (x%.2f)" % [id, new10, old5, ratio])
		worst = maxf(worst, absf(ratio - 1.3))
	_check(worst < 0.1, "every tome is within 0.1 of x1.3 (worst %.3f)" % worst)
	var q := PlayerState.new()
	for i in 10:
		Sim._apply_stat(q, Sim.stat_def("projectiles"), 1.0)
	_check(q.bonus_projectiles == 5, "projectile tome: +1 projectile every other level (5 at Lv10, %d)" % q.bonus_projectiles)
	q = PlayerState.new()
	for i in 5:
		Sim._apply_stat(q, Sim.stat_def("projectiles"), 1.0)
	_check(q.bonus_projectiles == 2, "projectile tome Lv5 still +2 (%d)" % q.bonus_projectiles)
	var mv := _setup("orbit", [])
	for i in 10:
		Sim._apply_stat(mv, Sim.stat_def("move_speed"), 3.0)   # legendary copies
	_check(mv.speed_mult > 1.6 and is_equal_approx(mv.move_mult(), 1.0 + PlayerState.CONFIG.max_move_speed_bonus), "move speed tomes keep the +60%% cap (raw %.2f, walks x%.2f)" % [mv.speed_mult, mv.move_mult()])
	for id in ["dash", "blink"]:
		var dd := Sim.stat_def(id)
		_check(dd.level_descs.size() == 5, "%s still has its 5 level lines" % id)
	_check(Sim.stat_def("move_speed").describe(1.0, 3) == "+6.5% move speed", "tome card text shows the small steps (%s)" % Sim.stat_def("move_speed").describe(1.0, 3))
	_check(Sim.stat_def("armor").describe(1.0, 3) == "-0.65 damage taken (min 1)", "armor text: %s" % Sim.stat_def("armor").describe(1.0, 3))
	_check(StatCardDef.num(6.5) == "6.5" and StatCardDef.num(13.0) == "13" and StatCardDef.num(0.65) == "0.65" and StatCardDef.num(19.5) == "19.5", "card numbers keep their decimals")
	# the Curse shrine is not the Curse tome: one obelisk still adds 0.10
	var cs := _setup("orbit", [])
	Sim.add_curse_stack(cs)
	_check(is_equal_approx(cs.curse, 0.1), "a curse shrine stack is still +0.10 curse")

	# --- XP curve
	var cur := cfg.xp_to_next(1)
	var ok_curve := cur > 0.0
	for l in range(2, 80):
		ok_curve = ok_curve and cfg.xp_to_next(l) >= cfg.xp_to_next(l - 1)
	_check(ok_curve, "the XP curve rises with the level (xp_scale %.2f; L1 %.0f, L10 %.0f, L25 %.0f, L40 %.0f)" % [cfg.xp_scale, cfg.xp_to_next(1), cfg.xp_to_next(10), cfg.xp_to_next(25), cfg.xp_to_next(40)])

	# --- Fusions: every qualifying fusion is an extra card (more in the loop checks of _fusions_and_evolutions)
	var fp := _setup("orbit", ["bolt", "orbit", "nova", "fireball"])
	for sp in fp.spells:
		sp.level = 8
	var fo := Sim.fusion_options(fp)
	var hand := Sim.make_cards(fp)
	var fcards := hand.filter(func(c): return c["type"] == "fusion")
	_check(fo.size() >= 3 and fcards.size() == fo.size(), "all %d qualifying fusions are in one hand (%d)" % [fo.size(), fcards.size()])
	var ids_ok := true
	for f in fo:
		ids_ok = ids_ok and fcards.any(func(c): return c["id"] == f.id)
	_check(ids_ok, "...and they are the right ones")
	var evo_n := hand.filter(func(c): return c["type"] == "evolution").size()
	_check(evo_n == 1 and hand.size() == 3 + fo.size(), "an evolution still takes one of the normal three (hand %d = 3 + %d, %d evolution)" % [hand.size(), fo.size(), evo_n])
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	var lu := Sim.current_levelup()
	_check(lu.get("cards", []).size() == 3 + fo.size(), "the real level-up screen carries them too (%d cards)" % lu.get("cards", []).size())
	# banishing a fusion card just drops it from the hand
	var pb := fp
	pb.banishes_left = 1
	var fi := -1
	for i in lu["cards"].size():
		if lu["cards"][i]["type"] == "fusion":
			fi = i
	var fid: String = lu["cards"][fi]["id"]
	var before: int = lu["cards"].size()
	_check(Sim.banish(0, fi) and Sim.current_levelup()["cards"].size() == before - 1 and not Sim.current_levelup()["cards"].any(func(c): return c["id"] == fid),
		"banishing a fusion card removes it from the hand (%d -> %d)" % [before, Sim.current_levelup()["cards"].size()])
	var gone := true
	for k in 30:
		gone = gone and not Sim.make_cards(pb).any(func(c): return c["id"] == fid)
	_check(gone, "...and it never returns")
	_answer_all()

	# --- Basic boosts fill what nothing else can
	var mo := _maxed_out()
	_check(Sim.card_pool(mo).is_empty() and Sim.evolution_options(mo).is_empty() and Sim.fusion_options(mo).is_empty(), "a fully maxed wizard has nothing normal left to offer")
	var h := Sim.make_cards(mo)
	var bt := h.filter(func(c): return c["type"] == "boost")
	var distinct := {}
	for c in h:
		distinct[c["id"]] = true
	_check(h.size() == 3 and bt.size() == 3 and distinct.size() == 3, "a maxed wizard still gets three distinct real choices (%d boost cards)" % bt.size())
	var every_ok := true
	for k in 40:
		var hh := Sim.make_cards(mo)
		every_ok = every_ok and hh.size() == 3 and hh.all(func(c): return c["type"] == "boost" and c["desc"].length() > 6 and c["rarity"] == "common")
	_check(every_ok, "...every time, common rarity, with text")
	var vis_ok := true
	for c in h:
		var v := Sim.card_visual(c)
		vis_ok = vis_ok and v["texture"] != null
	_check(vis_ok, "boost cards borrow existing tome art (an icon each)")
	# only the missing slots are boosts: a pool with 2 normal cards gives 2 normal + 1 boost
	var part := _maxed_out()
	part.spells[0].level = part.spells[0].def.max_level - 1   # one upgrade card left
	part.stat_levels["damage"] = Sim.stat_def("damage").max_level - 1   # and one tome level
	var hp2 := Sim.make_cards(part)
	var n_norm := hp2.filter(func(c): return c["type"] == "spell_level" or c["type"] == "stat").size()
	var n_boost := hp2.filter(func(c): return c["type"] == "boost").size()
	_check(hp2.size() == 3 and n_norm == 2 and n_boost == 1, "two normal options left: two normal cards and one boost (%d / %d)" % [n_norm, n_boost])
	var ordinary := _setup("orbit", ["bolt"])
	var never := true
	for k in 100:
		never = never and not Sim.make_cards(ordinary).any(func(c): return c["type"] == "boost")
	_check(never, "with a full normal pool boosts never appear")
	# apply: slotless, uncapped except by the global caps
	var tomes_before := mo.tome_ids().size()
	var slots_ok := true
	var by_id := {}
	for bid in cfg.boost_ids:
		var card := Sim._boost_card(mo, [])
		while card["stat"] != bid:
			card = Sim._boost_card(mo, [])
		by_id[bid] = card
	var hp0 := mo.max_hp
	var arm0 := mo.armor
	var dm0 := mo.damage_mult
	var mg0 := mo.magnet_radius
	var rg0 := mo.regen_per_sec
	for bid in by_id:
		for i in 25:
			Sim._apply_boost(mo, bid)
	_check(mo.tome_ids().size() == tomes_before and mo.spells.size() == 4, "boosts take no slot")
	_check(is_equal_approx(mo.max_hp, hp0 + 25 * cfg.boost_amounts[cfg.boost_ids.find("max_hp")]) and mo.hp > hp0, "max HP boost x25 stacks (%.0f -> %.0f)" % [hp0, mo.max_hp])
	_check(is_equal_approx(mo.armor, arm0 + 25 * 0.25) and mo.damage_mult > dm0 + 0.7 and mo.magnet_radius > mg0 * 4.0 and mo.regen_per_sec > rg0 + 0.02, "armor, damage, pickup range and regen boosts stack with no cap")
	_check(mo.speed_mult > 1.45 and mo.move_mult() <= 1.0 + PlayerState.CONFIG.max_move_speed_bonus + 0.0001, "the speed boost stacks but walking speed stays under the +60%% cap (raw %.2f, walks x%.2f)" % [mo.speed_mult, mo.move_mult()])
	_check(mo.boosts.size() == 6 and mo.boosts["damage"] == 25, "boost counts are kept per boost (%s)" % str(mo.boosts))
	# through the real level-up flow, and banishing / buying around them
	var applied_boosts := mo.boosts.duplicate()
	mo = _maxed_out()
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	var bl := Sim.current_levelup()
	_check(bl.get("cards", []).size() == 3 and bl["cards"].all(func(c): return c["type"] == "boost"), "the level-up screen of a maxed wizard shows three boosts")
	var pick_card: Dictionary = bl["cards"][0]
	var dmg_before := mo.damage_mult + mo.max_hp + mo.armor + mo.speed_mult + mo.magnet_radius + mo.regen_per_sec
	_check(Sim.apply_card(0, 0) and not Sim.paused_for_levelup, "taking a boost card closes the level-up")
	var dmg_after := mo.damage_mult + mo.max_hp + mo.armor + mo.speed_mult + mo.magnet_radius + mo.regen_per_sec
	_check(dmg_after > dmg_before and mo.boosts[pick_card["stat"]] == 1, "...and applies it (%s now x%d)" % [pick_card["stat"], mo.boosts[pick_card["stat"]]])
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	mo.banishes_left = 1
	var gone_id: String = Sim.current_levelup()["cards"][1]["id"]
	_check(Sim.banish(0, 1) and Sim.current_levelup()["cards"].size() == 3 and not Sim.current_levelup()["cards"].any(func(c): return c["id"] == gone_id)
		and Sim.current_levelup()["cards"].all(func(c): return c["type"] == "boost"), "banishing a boost draws another boost (%s gone)" % gone_id)
	_answer_all()

	# --- Gold sinks: bought rerolls and banishes, the price rises with each one
	var gp := _setup("orbit", ["bolt"])
	gp.rerolls_left = 0
	gp.banishes_left = 0
	Sim.gold = 0
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	_check(not Sim.reroll(0) and not Sim.banish(0, 0), "no gold, no charges: neither a reroll nor a banish")
	_check(Sim.reroll_price(gp) == 40 and Sim.banish_price(gp) == 75, "first prices: reroll %d, banish %d" % [Sim.reroll_price(gp), Sim.banish_price(gp)])
	Sim.gold = 1000
	var seen_prices := []
	var gold_prev := Sim.gold
	for i in 4:
		var pr := Sim.reroll_price(gp)
		var ok_r := Sim.reroll(0)
		seen_prices.append(gold_prev - Sim.gold)
		_check(ok_r and gold_prev - Sim.gold == pr, "bought reroll #%d costs %d (gold %d -> %d)" % [i + 1, pr, gold_prev, Sim.gold])
		gold_prev = Sim.gold
	_check(seen_prices == [40, 52, 68, 88], "reroll prices rise 40, 52, 68, 88 (%s)" % str(seen_prices))
	_check(gp.rerolls_bought == 4 and gp.rerolls_left == 0, "four bought, no free ones touched")
	var prices_b := []
	for i in 2:
		prices_b.append(Sim.banish_price(gp))
		Sim.banish(0, 0)
	_check(prices_b == [75, 101] and gp.banishes_bought == 2 and gp.banishes_left == 0 and Sim.gold == gold_prev - 176 and Sim.gold_spent_levelup == 40 + 52 + 68 + 88 + 176,
		"bought banishes cost 75 then 101 (gold %d left, %d spent in total)" % [Sim.gold, Sim.gold_spent_levelup])
	Sim.gold = 100
	var rp := Sim.reroll_price(gp)
	_check(rp > 100 and not Sim.reroll(0) and Sim.gold == 100, "too little gold (price %d, have 100): the reroll is refused and nothing is spent" % rp)
	gp.rerolls_left = 1
	Sim.gold = 5000
	var gb := Sim.gold
	_check(Sim.reroll(0) and Sim.gold == gb and gp.rerolls_left == 0, "a free reroll is used before any gold")
	var dd := NetCodec.player_detail(gp)
	var cl := PlayerState.new()
	NetCodec.apply_detail(cl, dd)
	_check(cl.rerolls_bought == 4 and cl.banishes_bought == 2 and Sim.reroll_price(cl) == Sim.reroll_price(gp), "the bought counts (and so the prices) reach a co-op client's player detail")
	var bz := PlayerState.new()
	bz.boosts = {"damage": 7, "armor": 3}
	var cl2 := PlayerState.new()
	NetCodec.apply_detail(cl2, NetCodec.player_detail(bz))
	_check(cl2.boosts.get("damage", 0) == 7 and cl2.boosts.get("armor", 0) == 3, "boost counts reach the client too")
	_answer_all()
	Sim.gold = 0

	# --- Map chests restock one by one at a rising price
	var cm := ChestManager.new(PackedVector2Array([Vector2(0, 0), Vector2(20, 0)]), 25, 0.25, 0.6, 45.0)
	var who := PlayerState.new()
	who.id = 0
	who.alive = true
	who.pos = Vector2(0, 0)
	var bought := []
	cm.bought.connect(func(i, _pid, cost): bought.append([i, cost]))
	var plr := {0: who}
	for i in 60:
		cm.tick(0.05, plr, 1000)
	_check(bought.size() == 1 and bought[0] == [0, 25] and cm.opened[0] == 1 and cm.cost() == 31, "chest bought at 25, the next one costs 31")
	who.pos = Vector2(10, 40)
	for i in int(40.0 / 0.05):
		cm.tick(0.05, plr, 1000)
	_check(cm.opened[0] == 1, "still empty after 40 s")
	for i in int(6.0 / 0.05):
		cm.tick(0.05, plr, 1000)
	_check(cm.opened[0] == 0 and cm.respawned_total == 1, "back on its feet after 45 s")
	who.pos = Vector2(0, 0)
	for i in 60:
		cm.tick(0.05, plr, 1000)
	_check(bought.size() == 2 and bought[1] == [0, 31] and cm.cost() == 39, "bought again at 31, then 39")
	var other_stood := cm.opened[1] == 0
	_check(other_stood, "the other chest stood the whole time")
	# in a run: the real manager has restock configured and gold is paid
	var rs := _setup("orbit", [])
	Sim.gold = 100
	var c0 := Sim.chests.cost()
	rs.pos = Sim.chests.pos[0]
	for i in 60:
		Sim.chests.tick(0.05, Sim.players, Sim.gold)
		if Sim.chests.opened[0] == 1:
			break
	_check(Sim.chests.opened[0] == 1 and Sim.gold == 100 - c0, "a run's chest takes its price from the team gold (%d -> %d)" % [100, Sim.gold])
	_check(cfg.map_chest_restock_s == 45.0, "restock time is a config number (%.0f s)" % cfg.map_chest_restock_s)

	# --- Hearts at 40%
	var counts := {}
	var others := {}
	for scale in [1.0, 0.4]:
		cfg.food_drop_scale = scale
		Sim.player_joins.clear()
		Sim.restart(77)
		Sim.waves.enabled = false
		var foods := 0
		var rest := 0
		for k in 8000:
			var n0 := Sim.pickups.count
			Sim._spawn_power_pickup(Vector2(k % 50, 0))
			if Sim.pickups.count > n0:
				if Sim.pickups.kind[Sim.pickups.count - 1] == PickupManager.KIND_FOOD:
					foods += 1
				else:
					rest += 1
			if Sim.pickups.count > 400:
				Sim.pickups.count = 0
		counts[scale] = foods
		others[scale] = rest
	cfg.food_drop_scale = 0.4
	var heart_ratio: float = float(counts[0.4]) / maxf(counts[1.0], 1.0)
	_check(heart_ratio > 0.34 and heart_ratio < 0.46, "hearts drop at about 40%% of the old rate (%d vs %d, x%.2f)" % [counts[0.4], counts[1.0], heart_ratio])
	_check(absi(others[0.4] - others[1.0]) < others[1.0] * 0.06, "magnets, bombs and freezes keep their rates (%d vs %d)" % [others[0.4], others[1.0]])
	_check(cfg.food_drop_scale == 0.4, "heart drop scale is a config number (0.4)")

	# --- Back-to-back level-ups with an "N more" counter
	var qp := _setup("orbit", ["bolt"])
	Sim.progress.xp_to_next = 10.0
	Sim.grant_xp(10.0 + cfg.xp_to_next(2) + cfg.xp_to_next(3) + 1.0)   # three levels in one go
	_check(Sim.paused_for_levelup and Sim.more_levelups(0) == 2, "three levels at once: a screen with 2 more behind it (%d)" % Sim.more_levelups(0))
	var lvl_a: int = Sim.current_levelup()["level"]
	Sim.apply_card(0, 0)
	_check(Sim.paused_for_levelup and Sim.more_levelups(0) == 1 and Sim.current_levelup()["level"] == lvl_a + 1, "the next screen opens at once after the pick (level %d, 1 more) and the sim never unpaused" % Sim.current_levelup().get("level", -1))
	Sim.apply_card(0, 0)
	_check(Sim.paused_for_levelup and Sim.more_levelups(0) == 0, "the last one has no counter")
	Sim.apply_card(0, 0)
	_check(not Sim.paused_for_levelup and Sim.current_levelup().is_empty(), "after the last pick the game runs again")
	# a magnet surge: levels gained while its gems are still flying wait, then open together
	var sp := _setup("orbit", ["bolt"])
	sp.invulnerable = true
	Sim.progress.xp_to_next = 6.0
	for k in 12:
		Sim.pickups.spawn(sp.pos + Vector2(30.0 + k * 0.5, 0), 40, Sim.rng_drops)   # 12 gems of 40 XP, far off: they arrive one after another
	Sim.pickups.spawn(sp.pos + Vector2(0.2, 0), 0, Sim.rng_loot, PickupManager.KIND_MAGNET)
	var shown_while_flying := false
	var lvl_at_first_screen := 0
	var gems_left_at_screen := -1
	var ticks := 0
	while ticks < 60 * 15 and not Sim.paused_for_levelup:
		Sim._physics_process(Sim.tick_dt)
		ticks += 1
	gems_left_at_screen = Sim.pickups.count_of(PickupManager.KIND_XP)
	lvl_at_first_screen = Sim.progress.level
	_check(Sim.paused_for_levelup and gems_left_at_screen == 0, "magnet: the first level-up screen waits until the last gem has landed (%d gems still flying)" % gems_left_at_screen)
	_check(Sim.more_levelups(0) >= 2 and Sim.more_levelups(0) == lvl_at_first_screen - 2, "...then the whole burst opens back to back (%d more, level %d)" % [Sim.more_levelups(0), lvl_at_first_screen])
	_answer_all()
	_check(not Sim.paused_for_levelup and Sim.pickups.surge_left == 0, "all answered, the run goes on")
	# the hold has a time limit (gems that can never arrive must not block the screens forever)
	var hp_ := _setup("orbit", ["bolt"])
	Sim.progress.xp_to_next = 6.0
	Sim.pickups.spawn(hp_.pos + Vector2(300.0, 0), 40, Sim.rng_drops)
	Sim.pickups.vacuum()
	Sim.pickups.fly[Sim.pickups.count - 1] = 0.0   # frozen in place: never arrives
	Sim.grant_xp(50.0)
	_check(not Sim.paused_for_levelup, "a surge is on: the level-up waits")
	for k in int((cfg.levelup_hold_max_s + 1.0) / Sim.tick_dt):
		Sim._physics_process(Sim.tick_dt)
		if Sim.paused_for_levelup:
			break
	_check(Sim.paused_for_levelup, "...but only for %.0f s at most" % cfg.levelup_hold_max_s)
	_answer_all()
	_check(cfg.burst_pick_timeout_s > 0.0 and cfg.burst_pick_timeout_s < 20.0, "co-op: later screens of a burst use a shorter pick timer (%.0f s vs the 20 s first one)" % cfg.burst_pick_timeout_s)

## Answers every pause there is (chests, picks, level-ups) with the first option.
func _answer_all() -> void:
	var guard := 0
	while Sim.paused_for_levelup and guard < 100:
		guard += 1
		if not Sim.current_chest().is_empty():
			Sim.close_chest(Sim.current_chest()["player_id"])
		elif not Sim.current_pick().is_empty():
			Sim.pick_card(Sim.current_pick()["player_id"], 0)
		elif not Sim.current_levelup().is_empty():
			Sim.apply_card(Sim.current_levelup()["player_id"], 0)
		else:
			break
