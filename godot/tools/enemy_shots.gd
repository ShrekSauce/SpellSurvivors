extends Node
## Rendered dev tool (export-excluded): godot --path . res://tools/enemy_shots.tscn -- --out=shots/enemies2/ [--only=brood,centipede,goblin,rush,fight,splitter]
## Drives the real game scene and saves the screenshots for the 2026-12-18 enemies and map events.

var out := "shots/enemies2/"
var main: Node
var pl: PlayerState

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
	await get_tree().process_frame

func _shot(n: String) -> void:
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s%s.png" % [out, n])
	print("shot ", n)

func _t(n: String) -> int:
	for k in Sim.enemies.defs.size():
		if Sim.enemies.defs[k].model_name() == n:
			return k
	return -1

func _of(n: String) -> Array:
	var t := _t(n)
	var r := []
	for i in Sim.enemies.count:
		if Sim.enemies.type[i] == t and Sim.enemies.hp[i] > 0.0:
			r.append(i)
	return r

var _home := Vector2.ZERO
var _armed := false

func _on_level_up(pid: int, _lv: int, _cards: Array) -> void:
	Sim.apply_card.call_deferred(pid, 0)
	if not _armed:
		pl.spells.clear.call_deferred()


func _kill(i: int) -> void:
	Sim.enemies.damage_enemy(i, 99999.0, 0, "bolt")

func _ready() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _wait(0.8)
	Sim.waves.enabled = false
	pl = Sim.players[0]
	pl.drop_left = 0.0
	pl.invulnerable = true
	_home = pl.pos
	pl.spells.clear()
	Sim.level_up.connect(_on_level_up)
	await _wait(1.0)
	var all := only == ""
	if "gdebug" in only:
		await _gdebug()
	if "stuck" in only:
		await _stuck()
	if all or "sheet" in only:
		await _sheet()
	if all or "splitter" in only:
		await _splitter()
	if all or "brood" in only:
		await _brood()
	if all or "centipede" in only:
		await _centipede()
	if all or "rush" in only:
		await _rush()
	if all or "goblin" in only:
		await _goblin()
	if all or "fight" in only:
		await _fight()
	print("ENEMY SHOTS done")
	get_tree().quit()

func _at(dx: float, dy: float) -> Vector2:
	return pl.pos + Vector2(dx, dy)

func _splitter() -> void:
	Sim.enemies.clear()
	var t := _t("splitter")
	var a := Sim.enemies.spawn(t, _at(0, -3.5), 0, 1.0, false, PI * 0.5)
	await _wait(0.4)
	await _shot("splitter_before")
	_kill(a)
	for f in [["a_050ms", 0.06], ["b_200ms", 0.15], ["c_450ms", 0.25], ["d_900ms", 0.45]]:
		await _wait(f[1])
		await _shot("splitter_split_" + f[0])

func _brood() -> void:
	Sim.enemies.clear()
	var m := Sim.enemies.spawn(_t("broodmother"), _at(0, -4.0), 0, 1.0, false, PI * 0.5)
	await _wait(0.5)
	await _shot("broodmother_before")
	_kill(m)
	for f in [["a", 0.05], ["b", 0.12], ["c", 0.2], ["d", 0.5]]:
		await _wait(f[1])
		await _shot("broodmother_stage1_" + f[0])
	for i in _of("brood_spawn"):
		_kill(i)
	for f in [["a", 0.06], ["b", 0.14], ["c", 0.5]]:
		await _wait(f[1])
		await _shot("broodmother_stage2_" + f[0])

func _centipede() -> void:
	Sim.enemies.clear()
	var h := Sim.enemies.spawn(_t("centipede_head"), _at(-3.0, -6.0), 0, 1.0, false, PI * 0.5)
	await _wait(1.2)
	while Sim.enemies._cidx.is_empty():   # a level-up pause can hold the sim: wait for the first tick
		await _wait(0.1)
	await _shot("centipede_full")
	print("centipede length ", Sim.enemies.chain_length(Sim.enemies.centipede_heads()[0]))
	# a middle kill: the rest snap together into one shorter centipede
	var ch = Sim.enemies._chains.values()[0]
	_kill(Sim.enemies._cidx[ch.uids[ch.uids.size() / 2]])
	for f in [["a_gap", 0.1], ["b_closing", 0.25], ["c_snapped", 0.9]]:
		await _wait(f[1])
		await _shot("centipede_middle_kill_" + f[0])
	print("after middle kill: chains ", Sim.enemies._chains.size(), " length ", Sim.enemies.chain_length(Sim.enemies.centipede_heads()[0]))
	# whittle it down to a short one
	for k in 6:
		var c2 = Sim.enemies._chains.values()[0]
		if c2.uids.size() <= 3:
			break
		_kill(Sim.enemies._cidx[c2.uids[c2.uids.size() - 1]])
		await _wait(0.05)
	await _wait(1.2)
	await _shot("centipede_short")
	print("short length ", Sim.enemies.chain_length(Sim.enemies.centipede_heads()[0]))
	# head kill promotes the next segment
	var hd: int = Sim.enemies.centipede_heads()[0]
	_kill(hd)
	await _wait(0.5)
	await _shot("centipede_head_promoted")
	for k in 4:
		if Sim.enemies._chains.is_empty():
			break
		var c3 = Sim.enemies._chains.values()[0]
		_kill(Sim.enemies._cidx[c3.uids[0]])
		await _wait(0.05)
	await _wait(0.12)
	await _shot("centipede_last_segment")

func _rush() -> void:
	Sim.enemies.clear()
	Sim.map_events.force(MapEventManager.Kind.GOLD_RUSH)
	await _wait(0.6)
	await _shot("goldrush_banner")
	var t := _t("ghoul")
	for k in 10:
		Sim.enemies.spawn(t, _at(-6.0 + k * 1.3, -3.0 - (k % 3) * 1.2), 0, 1.0, false, PI * 0.5)
	await _wait(1.5)
	for i in _of("ghoul"):
		_kill(i)
	await _wait(0.5)
	await _shot("goldrush_coins")
	await _wait(1.2)
	await _shot("goldrush_glow")

func _goblin() -> void:
	Sim.enemies.clear()
	# wait out the rush
	await _wait(0.2)
	Sim.map_events.force(MapEventManager.Kind.TREASURE_GOBLIN)
	await _wait(0.5)
	await _shot("goblin_appears")
	await _wait(2.5)
	await _shot("goblin_flees_a")
	await _wait(3.0)
	await _shot("goblin_flees_b")
	var g := _of("treasure_goblin")
	if g.is_empty():
		print("NO GOBLIN")
		return
	var i: int = g[0]
	Sim.enemies.pos[i] = _at(2.0, -3.5)   # bring it back on screen for the close-ups
	await _wait(0.5)
	await _shot("goblin_closeup")
	Sim.enemies.damage_enemy(i, 30.0, 0, "bolt")
	await _wait(0.2)
	await _shot("goblin_hit_coins")
	print("goblin hp ", Sim.enemies.hp[i], "/", Sim.enemies.hp_max[i])
	# escape: run the clock down
	Sim.enemies.timer[i] = 0.3
	await _wait(0.7)
	await _shot("goblin_portal_open")
	await _wait(0.5)
	await _shot("goblin_portal_closing")
	await _wait(1.4)
	await _shot("goblin_escaped_banner")
	# the kill case
	await _wait(4.0)
	Sim.map_events.force(MapEventManager.Kind.TREASURE_GOBLIN)
	await _wait(1.5)
	g = _of("treasure_goblin")
	if g.is_empty():
		return
	Sim.enemies.pos[g[0]] = _at(1.0, -3.0)
	await _wait(0.3)
	_kill(g[0])
	await _wait(0.5)
	await _shot("goblin_dead_loot")
	await _wait(1.0)
	await _shot("goblin_dead_banner")

func _fight() -> void:
	_armed = true
	pl.spells.append(SpellInstance.new(Sim.spell_def("bolt")))
	Sim.enemies.clear()
	var t := _t("ghoul")
	for k in 8:
		Sim.enemies.spawn(t, _at(cos(k) * 8.0, sin(k) * 8.0), 0, 1.0, false)
	Sim.enemies.spawn(_t("broodmother"), _at(2.5, -5.0), 0, 1.0, false)
	Sim.enemies.spawn(_t("centipede_head"), _at(-6.0, -4.5), 0, 1.0, false)
	await _wait(1.5)
	await _shot("fight_brood_and_centipede")

## The new models in a row at close range, still, each at its own spot: a sheet at game rendering (not the debug viewer).
func _sheet() -> void:
	Sim.enemies.clear()
	var cam := get_viewport().get_camera_3d()
	var z0 := cam.position.z
	cam.position.z = 8.0
	var names := ["brood_mite", "brood_spawn", "broodmother", "treasure_goblin", "centipede_body"]
	var xs := [-4.2, -2.4, 0.0, 2.8, 4.8]
	for k in names.size():
		var i := Sim.enemies.spawn(_t(names[k]), _at(xs[k], -2.0), 0, 1.0, false, PI * 0.5)
		Sim.enemies.vel[i] = Vector2.ZERO
	for k in 2:
		Sim.enemies.spawn(_t("centipede_head"), _at(-3.0 + k * 6.0, -4.6), 0, 1.0, false, PI)
	Sim.enemies.timer[_of("treasure_goblin")[0]] = 99.0
	await _wait(0.15)
	Sim.enemies.speed_mult = 0.0
	await _shot("model_sheet_close")
	cam.position.z = z0

## Stuck check (--only=stuck, with --map=graveyard / --map=park): five goblins and five centipedes in turn, sampled every 2 s for 24 s;
## reports any window where one barely moved while it was meant to be fleeing / chasing.
func _stuck() -> void:
	var worst := 0
	for round in 5:
		Sim.enemies.clear()
		Sim.map_events.force(MapEventManager.Kind.TREASURE_GOBLIN)
		pl.pos = _home + Vector2(round * 3.0 - 6.0, 0.0)
		Sim.enemies.spawn(_t("centipede_head"), pl.pos + Vector2.from_angle(round * 1.3) * 10.0, 0, 1.0)
		await _wait(0.3)
		var last := {}
		for w in 12:
			await _wait(2.0)
			pl.pos += Vector2(0.1, 0.0)
			for i in Sim.enemies.count:
				var b: int = Sim.enemies.defs[Sim.enemies.type[i]].behavior
				if Sim.enemies.hp[i] <= 0.0 or not (b == EnemyDef.Behavior.GOBLIN or (b == EnemyDef.Behavior.CENTIPEDE and Sim.enemies.aux[i] == 0.0)):
					continue
				var u: int = Sim.enemies.uid[i]
				if last.has(u) and Sim.enemies.pos[i].distance_to(last[u]) < 0.6 and Sim.enemies.state[i] != EnemyManager.ST_PORTAL \
						and pl.pos.distance_to(Sim.enemies.pos[i]) > 2.0:
					worst += 1
					print("STUCK? round %d %s at %s (moved %.2f in 2 s) vel=%.2f head=%.2f cyc=%d state=%d nearest wizard %.1f" % [round, Sim.enemies.defs[Sim.enemies.type[i]].display_name, Sim.enemies.pos[i], Sim.enemies.pos[i].distance_to(last[u]), Sim.enemies.vel[i].length(), Sim.enemies.heading[i], Sim.enemies.cyc[i], Sim.enemies.state[i], pl.pos.distance_to(Sim.enemies.pos[i])])
				last[u] = Sim.enemies.pos[i]
	print("STUCK CHECK done: %d suspicious windows" % worst)

func _gdebug() -> void:
	Sim.map_events.force(MapEventManager.Kind.TREASURE_GOBLIN)
	pl.pos = _home + Vector2(-6.0, 0.0)
	await _wait(0.3)
	for w in 60:
		await _wait(0.5)
		pl.pos += Vector2(0.05, 0.0)
		for i in Sim.enemies.count:
			if Sim.enemies.defs[Sim.enemies.type[i]].behavior == EnemyDef.Behavior.GOBLIN and Sim.enemies.hp[i] > 0.0:
				print("G t=%.1f pos=%s vel=%.2f head=%.2f cyc=%d player=%s arena=%.1f" % [w * 0.5, Sim.enemies.pos[i], Sim.enemies.vel[i].length(), Sim.enemies.heading[i], Sim.enemies.cyc[i], pl.pos, Sim.enemies._arena_half])
