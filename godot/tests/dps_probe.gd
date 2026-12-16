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
	for i in int(SECS * 60):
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
