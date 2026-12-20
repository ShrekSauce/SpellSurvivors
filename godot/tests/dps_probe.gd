extends Node
## godot --headless --path . res://tests/dps_probe.tscn
## Dev: damage dealt in 15 s against a standing crowd, for every fusion (level 1) vs its two parents at level 8,
## and every evolution (level 1) vs its base at level 8. Prints the ratios used to tune the numbers.

const SECS := 15.0

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _dmg(ids: Array, levels: Array) -> float:
	Sim.player_joins.clear()
	Sim.restart(77)
	var p := Sim.add_player(0, "orbit")
	Sim.waves.enabled = false
	Sim.enemies.clear()
	p.invulnerable = true
	p.spells.clear()
	for i in ids.size():
		var sp := SpellInstance.new(Sim.spell_def(ids[i]))
		sp.level = levels[i]
		p.spells.append(sp)
	# a standing crowd of 24 tough enemies in a 5 m blob 4-9 m ahead
	for k in 24:
		var a := k * 2.4
		Sim.enemies.spawn(0, p.pos + Vector2(0, -6.5) + Vector2.from_angle(a) * (1.0 + (k % 6) * 0.7), 0, 100000.0)
	var walks := false   # Trail and Traps need a walking wizard: a loop of 3 s out, 3 s back (the others are measured standing, as before)
	for sp in p.spells:
		walks = walks or sp.def.kind == SpellDef.Kind.TRAIL or sp.def.kind == SpellDef.Kind.TRAPS
	for i in int(SECS * 60):
		if walks:
			Sim.submit_input(0, InputCommand.make(Vector2.from_angle(float(i / 180) * PI)))
		Sim._physics_process(0.0)
	var total := 0.0
	for k in p.stats.damage_by_spell:
		total += p.stats.damage_by_spell[k]
	return total

func _ready() -> void:
	await get_tree().process_frame
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	var base_cache := {}
	if "--budget" in OS.get_cmdline_user_args():
		await _budget(only)
		get_tree().quit()
		return
	if "--bases" in OS.get_cmdline_user_args():   # every base spell in the card pool: level 1 and level 8 damage over SECS
		for d in Sim.PROGRESSION.spell_pool:
			if only != "" and not only.split(",").has(d.id):
				continue
			var a: float = await _dmg([d.id], [1])
			var b: float = await _dmg([d.id], [8])
			print("BASE   %-16s L1 %6.0f (%.1f/s)  L8 %7.0f (%.1f/s)" % [d.id, a, a / SECS, b, b / SECS])
		get_tree().quit()
		return
	for f in Sim.PROGRESSION.fusion_pool:
		if only != "" and not only.split(",").has(f.id):
			continue
		var sum := 0.0
		for pid in f.fusion_parents:
			if not base_cache.has(pid):
				base_cache[pid] = await _dmg([pid], [8])
			sum += base_cache[pid]
		var v: float = await _dmg([f.id], [1])
		print("FUSION %-16s parents %6.0f  fused %6.0f  ratio %.2f" % [f.id, sum, v, v / maxf(sum, 1.0)])
	for e in Sim.PROGRESSION.evolution_pool:
		if only != "" and not only.split(",").has(e.id):
			continue
		if not base_cache.has(e.evolves_from):
			base_cache[e.evolves_from] = await _dmg([e.evolves_from], [8])
		var v: float = await _dmg([e.id], [1])
		print("EVO    %-16s base    %6.0f  evolved %6.0f  ratio %.2f" % [e.id, base_cache[e.evolves_from], v, v / maxf(base_cache[e.evolves_from], 1.0)])
	get_tree().quit()

## Power budget (docs/FUSION_MATRIX.md, "Balance rule"): with A, B = the two parents' damage at level 8 in this arena and
## S = the median level-8 damage of all base spells (what the freed slot is worth once something is maxed in it), a fusion at
## level 1 must land in  [1.25 x max(A, B),  A + B + S]  (better than either parent alone, not better than both plus the slot);
## an evolution at level 1 in [1.5, 2.6] x its base at level 8. Prints every recipe with its window and flags the outliers.
##   godot --headless --path . res://tests/dps_probe.tscn -- --budget [--only=id,id]
func _budget(only: String) -> void:
	var l8 := {}
	for d in Sim.PROGRESSION.spell_pool:
		l8[d.id] = await _dmg([d.id], [8])
	var vals: Array = l8.values()
	vals.sort()
	var slot: float = vals[vals.size() / 2]
	print("BUDGET slot value S = median base L8 = %.0f (%.1f/s)" % [slot, slot / SECS])
	var flagged := 0
	var n := 0
	for f in Sim.PROGRESSION.fusion_pool:
		if only != "" and not only.split(",").has(f.id):
			continue
		var a: float = l8[f.fusion_parents[0]]
		var b: float = l8[f.fusion_parents[1]]
		var lo := 1.25 * maxf(a, b)
		var hi := a + b + slot
		var v: float = await _dmg([f.id], [1])
		var tag := "ok" if v >= lo and v <= hi else ("LOW" if v < lo else "HIGH")
		flagged += 0 if tag == "ok" else 1
		n += 1
		print("BUDGET fusion %-16s %-5s F1 %7.0f  window [%7.0f, %7.0f]  x(A+B) %.2f  %s%s" % [f.id, tag, v, lo, hi, v / maxf(a + b, 1.0),
			"composed" if f.ability == "kit" else "hand-built", "" if tag == "ok" else "  <-- outlier"])
	for e in Sim.PROGRESSION.evolution_pool:
		if only != "" and not only.split(",").has(e.id):
			continue
		var b: float = l8[e.evolves_from]
		var v: float = await _dmg([e.id], [1])
		var r := v / maxf(b, 1.0)
		var tag := "ok" if r >= 1.5 and r <= 2.6 else ("LOW" if r < 1.5 else "HIGH")
		flagged += 0 if tag == "ok" else 1
		n += 1
		print("BUDGET evo    %-16s %-5s E1 %7.0f  base L8 %7.0f  ratio %.2f (window 1.50-2.60)  %s%s" % [e.id, tag, v, b, r,
			"composed" if e.ability == "kit" else "hand-built", "" if tag == "ok" else "  <-- outlier"])
	print("BUDGET %d recipes, %d outside the window" % [n, flagged])

