extends RefCounted
## Composed fusions and evolutions (core/spell_kit.gd, docs/FUSION_MATRIX.md): one data-driven block that covers EVERY SpellDef with
## `ability = "kit"`, so adding a fusion needs no new test code. Run from kit_test, or alone:
##   godot --headless --path . res://tests/kit_test.tscn -- --fusionkitonly [--kit=id1,id2]
## Per spell: the recipe is valid (parents, levels, known hooks / ops / mods), it is offered at 8 + 8 (an evolution at 8) and taking
## it works, it deals damage against a crowd, EVERY payload part of its recipe actually runs, every status its payloads name shows
## up on a foe, its mods visibly act (hops, grow, fuse), the run is deterministic (same seed, same damage) and a co-op snapshot of
## the fight round-trips its projectile / lob ids. `t` is the kit_test node (its _check / _setup / _crowd).

const KitScript := preload("res://core/spell_kit.gd")
const STATUS := {"chill": "slow_t", "burn": "burn_t", "stun": "stun_t", "root": "root_t"}

var t: Node

func _sim(n: int) -> void:
	for i in n:
		Sim._physics_process(0.0)

static func payloads(d: SpellDef) -> Array:
	var out: Array = []
	for h in d.kit:
		if h == "mods" or h == "test":
			continue
		var spec = d.kit[h]
		for p in (spec if spec is Array else [spec]):
			out.append(p)
	return out

func run(host: Node) -> void:
	t = host
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kit="):
			only = a.substr(6)
	var cfg := Sim.PROGRESSION
	var bases := {}
	for d in cfg.spell_pool:
		bases[d.id] = true
	var defs: Array = []
	for d in cfg.fusion_pool + cfg.evolution_pool:
		if d.ability == "kit" and (only == "" or only.split(",").has(d.id)):
			defs.append(d)
	# No composed recipe ships yet (docs/FUSION_MATRIX.md, 2026-12-19: designs only); the plug-in checks below still run the payload engine.
	print("fusion kit: %d composed fusions / evolutions found by auto-discovery" % defs.size())
	var pairs := {}
	for f in cfg.fusion_pool:
		var key := "+".join(PackedStringArray([f.fusion_parents[0], f.fusion_parents[1]]) if f.fusion_parents[0] < f.fusion_parents[1] else PackedStringArray([f.fusion_parents[1], f.fusion_parents[0]]))
		if pairs.has(key):
			t._check(false, "fusion kit: %s and %s are both recipes for %s" % [pairs[key], f.id, key])
		pairs[key] = f.id
	_plugins()
	for d in defs:
		_validate(d, bases)
		await _flow(d)
		await _behaviour(d)

## Every plug-in part (core/kit_ops/) loads and, run once on a crowd from a throwaway recipe, hurts it.
func _plugins() -> void:
	var names: Array = Sim.spells.kit.op_names()
	for f in KitScript.plugin_files():
		var ops: Array = load(KitScript.PLUGIN_DIR + "/" + f).OPS
		for op in ops:
			var p: PlayerState = t._setup("orbit", ["orbit"])
			t._crowd(p)
			Sim._physics_process(0.0)   # the foes enter the spatial grid
			p.spells.clear()
			var d := SpellDef.new()
			d.id = "plug_" + op
			d.damage = 50.0
			d.kit = {"hit": {"do": op, "aim": "nearest"}}
			var before := 0.0
			for k in Sim.enemies.count:
				before += Sim.enemies.hp[k]
			Sim.spells.kit.run("hit", d, 1, p.id, p.pos + Vector2(2, 0), {"dir": Vector2.RIGHT})
			_sim(120)   # 2 s: delayed pops, rays and runes get their turn
			var after := 0.0
			for k in Sim.enemies.count:
				after += Sim.enemies.hp[k]
			t._check(names.has(op) and after < before, "fusion kit: plug-in part %s (%s) is registered and deals damage (%.0f)" % [op, f, before - after])

## Built-in parts plus the plug-in parts in core/kit_ops/.
func _op_names() -> Array:
	var out: Array = KitScript.OPS.duplicate()
	for f in KitScript.plugin_files():
		out.append_array(load(KitScript.PLUGIN_DIR + "/" + f).OPS)
	return out

## The recipe itself: parents / base, level range, and only known hooks, ops and mods (a typo would silently do nothing).
func _validate(d: SpellDef, bases: Dictionary) -> void:
	var ok := true
	var why := ""
	if d.is_fusion():
		ok = d.fusion_parents.size() == 2 and bases.has(d.fusion_parents[0]) and bases.has(d.fusion_parents[1]) \
			and d.fusion_parents[0] != d.fusion_parents[1] and d.max_level == 5
	else:
		ok = d.is_evolved() and bases.has(d.evolves_from) and d.max_level == 3
	for h in d.kit:
		if h != "mods" and h != "test" and not KitScript.HOOKS.has(h):
			ok = false
			why += " unknown hook " + h
	for m in d.kit.get("mods", {}):
		if not KitScript.MODS.has(m):
			ok = false
			why += " unknown mod " + m
	for p in payloads(d):
		if not (p is Dictionary) or not _op_names().has(String(p.get("do", ""))):
			ok = false
			why += " bad payload " + str(p)
		elif String(p.get("fx", "")) != "" and not KitScript.FX.has(String(p.get("fx"))):
			ok = false
			why += " unknown fx " + str(p.get("fx"))
	t._check(ok and d.blurb != "" and d.icon != null, "%s: valid %s recipe (%s), blurb, icon%s" % [d.id, d.tier(),
		(" + ".join(d.fusion_parents) if d.is_fusion() else d.evolves_from), why])

## Offered only when the ingredients are at max level, and taking it puts the result at level 1 (a fusion frees a slot).
func _flow(d: SpellDef) -> void:
	if d.is_fusion():
		var a: String = d.fusion_parents[0]
		var b: String = d.fusion_parents[1]
		var p: PlayerState = t._setup("orbit", [a, b])
		p.spells[0].level = 8
		p.spells[1].level = 7
		var early := Sim.fusion_options(p).has(d)
		p.spells[1].level = 8
		var ready := Sim.fusion_options(p).has(d)
		var took: bool = Sim._apply_fusion(p, d) if ready else false
		t._check(not early and ready and took and p.find_spell(d.id) != null and p.find_spell(d.id).level == 1 and p.spells.size() == 1,
			"%s: offered at 8 + 8 only, fuses %s + %s into one spell at level 1" % [d.id, a, b])
	else:
		var p: PlayerState = t._setup("orbit", [d.evolves_from])
		p.spells[0].level = 7
		var early := Sim.evolution_options(p).has(d)
		p.spells[0].level = 8
		var ready := Sim.evolution_options(p).has(d)
		var took: bool = Sim._apply_evolution(p, d) if ready else false
		t._check(not early and ready and took and p.spells[0].def == d and p.spells[0].level == 1,
			"%s: offered at %s level 8 only, evolves in place at level 1" % [d.id, d.evolves_from])

## Fights a crowd for 8 s: damage, every part, statuses, mods, determinism and a snapshot round trip.
func _fight(d: SpellDef, level: int, snap: Dictionary) -> Dictionary:
	var p: PlayerState = t._setup("orbit", [d.id])
	p.spells[0].level = level
	t._crowd(p)
	var counts := {}
	Sim.spells.kit.debug_counts = counts
	var seen := {}
	var hops := [0]
	var grew := [0]
	var fxcb := func(name, _pos, _dir, _size, _time, sid, _lvl):
		if sid == d.id and name == "bounce":
			hops[0] += 1
	Sim.fx_event.connect(fxcb)
	var walk := d.kind == SpellDef.Kind.TRAIL or d.kind == SpellDef.Kind.TRAPS
	for i in 60 * 8:
		if walk:
			Sim.submit_input(0, InputCommand.make(Vector2.from_angle(float(i / 90) * PI * 0.5)))
		Sim._physics_process(0.0)
		if i % 6 == 0:
			var em := Sim.enemies
			for k in em.count:
				if em.hp[k] <= 0.0:
					continue
				for s in STATUS:
					if float(em.get(STATUS[s])[k]) > 0.0:
						seen[s] = true
			var pm := Sim.projectiles
			for k in pm.count:
				if pm.src[k] == d.id and pm.level[k] < ProjectileManager.CHILD_LEVEL and pm.level[k] > level + 1:
					grew[0] += 1
		if i == 60 * 4 and snap.is_empty():   # mid-fight: the co-op snapshot of this scene round-trips the ids it carries
			var dec := NetCodec.decode_snapshot(NetCodec.encode_snapshot(0, {}, {}))
			var ids_ok := true
			var n_mine := 0
			for pj in dec.proj:
				if pj[2] == d.id:
					n_mine += 1
				ids_ok = ids_ok and pj[2] != ""
			for l in dec.lobs:
				ids_ok = ids_ok and l[4] != ""
			var det := NetCodec.player_detail(p)
			var back := PlayerState.new()
			NetCodec.apply_detail(back, det)
			snap["ok"] = ids_ok and NetCodec.id_index(d.id) >= 0 and back.find_spell(d.id) != null
			snap["proj"] = n_mine
	Sim.fx_event.disconnect(fxcb)
	Sim.spells.kit.debug_counts = null
	return {"dmg": float(p.stats.damage_by_spell.get(d.id, 0.0)), "counts": counts, "seen": seen, "hops": hops[0], "grew": grew[0]}

func _behaviour(d: SpellDef) -> void:
	var snap := {}
	var r: Dictionary = await _fight(d, 1, snap)
	t._check(r.dmg > 100.0, "%s: deals damage at level 1 (%.0f in 8 s)" % [d.id, r.dmg])
	var missing: Array = []
	for p in payloads(d):
		var key := d.id + "|" + String(p.get("do"))
		if int(r.counts.get(key, 0)) <= 0:
			missing.append(p.get("do"))
	t._check(missing.is_empty(), "%s: every part of its recipe fires (%s)%s" % [d.id, str(r.counts).replace(d.id + "|", ""),
		(" MISSING " + str(missing)) if not missing.is_empty() else ""])
	var want: Array = []
	for p in payloads(d):
		var fx := String(p.get("fx", ""))
		if STATUS.has(fx) and not want.has(fx):
			want.append(fx)
	var absent := want.filter(func(s): return not r.seen.has(s))
	t._check(absent.is_empty(), "%s: its statuses show on foes %s%s" % [d.id, str(want), (" MISSING " + str(absent)) if not absent.is_empty() else ""])
	var mods: Dictionary = d.kit.get("mods", {})
	if mods.has("hops"):
		t._check(r.hops > 0, "%s: the glaive hops between foes (%d hops)" % [d.id, r.hops])
	if mods.has("grow"):
		t._check(r.grew > 0, "%s: its shots grow as they bounce (%d grown samples)" % [d.id, r.grew])
	t._check(snap.get("ok", false), "%s: co-op snapshot and player detail round-trip it (%d of its shots in the snapshot)" % [d.id, snap.get("proj", 0)])
	var again: Dictionary = await _fight(d, 1, {"skip": true})
	t._check(is_equal_approx(again.dmg, r.dmg), "%s: deterministic (%.1f vs %.1f damage on the same seed)" % [d.id, r.dmg, again.dmg])
	var hi: Dictionary = await _fight(d, d.max_level, {"skip": true})
	t._check(hi.dmg > r.dmg, "%s: level %d hits harder than level 1 (%.0f vs %.0f)" % [d.id, d.max_level, hi.dmg, r.dmg])
