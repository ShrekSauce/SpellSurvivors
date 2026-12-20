extends RefCounted
## Plug-in parts for composed fusions (see core/spell_kit.gd, "PLUG-IN OPS"). Each phase-2 batch adds its own file here
## (core/kit_ops/<batch>.gd) instead of editing spell_kit.gd, so batches never collide.
##
##   "ring"  n small bursts on a circle of radius `range` around the spot (default n 6, range 2.0, r 1.0), `stagger` s apart.
##   "line"  n bursts along the hook's direction, `gap` metres apart (default n 4, gap 1.2, r 1.0): a short line of pops.
##   "lance" a straight beam from the spot: along the hook's direction turned by `turn` degrees, or at the nearest foe with
##           "aim": "nearest"; n > 1 fans n beams evenly round the spot (n 4 = a cross). range 6, r 0.4 half width, time 0.3 s
##           (it stings every 0.12 s while it lasts). Drawn as the "kit_ray" streak.
##   "trap"  plants n runes (the Traps spell's rune: arms after `delay` 0.5 s, lasts `time` 8 s, bursts for the damage and roots
##           when a foe steps on it): "layout" "here" (default) or "ring" (n on a circle of `range` 2.5). At most 10 per wizard.
##           A Traps-led recipe cannot plant runes from its own "end" (a rune planting runes would never stop).
## Shared parts: more than one phase-2 batch uses these, so they were built before phase 2 (docs/FUSION_MATRIX.md).

const OPS := ["ring", "line", "lance", "trap"]   # look: any VfxDirector look or a scenes/kit_looks/ one, e.g. "ring_pop"

func run(kit, op: String, p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, a: Dictionary) -> void:
	if op == "lance":
		_lance(kit, p, d, level, owner, pl, at, a)
		return
	if op == "trap":
		_trap(kit, p, d, level, owner, at, a)
		return
	var em: EnemyManager = kit._em
	var n := int(p.get("n", 6 if op == "ring" else 4))
	var spots: Array = []
	if op == "ring":
		var rad := float(p.get("range", 2.0))
		for k in n:
			spots.append(at + Vector2.from_angle(TAU * k / n) * rad)
	else:
		var dir: Vector2 = a.ctx.get("dir", Vector2.RIGHT)
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		var gap := float(p.get("gap", 1.2))
		for k in n:
			spots.append(at + dir.normalized() * gap * (k + 1))
	var stagger := float(p.get("stagger", 0.0))
	var r := float(a.r) if p.has("r") else float(a.r) / 1.5   # default radius 1.0 (x Area tome)
	for k in spots.size():
		var spot: Vector2 = spots[k]
		var hit := func():
			em.blast(spot, r, a.dmg, owner, d.id, a.fx, a.fx_time, a.fx_power)
			kit._ss.fx_event.emit(a.look, spot, Vector2.ZERO, r, 0.35, d.id, level)
		if stagger > 0.0 and k > 0:
			kit._ss._later(stagger * k, hit)
		else:
			hit.call()

func _lance(kit, p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, a: Dictionary) -> void:
	var dir: Vector2 = a.ctx.get("dir", Vector2.RIGHT)
	if String(p.get("aim", "")) == "nearest":
		var t: int = kit._em.nearest(at, float(p.get("range", 6.0)) * 1.2)
		if t >= 0 and kit._em.pos[t].distance_to(at) > 0.05:
			dir = kit._em.pos[t] - at
	if dir.length() < 0.01:
		dir = Vector2.RIGHT
	dir = dir.normalized().rotated(deg_to_rad(float(p.get("turn", 0.0))))
	var area: float = pl.area_mult if pl else 1.0
	var length := float(p.get("range", 6.0)) * area
	var half := float(p.get("r", 0.4)) * area
	var time := float(p.get("time", 0.3)) * float(a.dur)
	var n := maxi(1, int(p.get("n", 1)))
	for k in n:
		var v := dir.rotated(TAU * k / n)
		if kit.rays.size() >= kit.MAX_RAYS:
			kit.rays.remove_at(0)
		var ray = kit.Ray.new()
		ray.from = at
		ray.dir = v
		ray.length = length
		ray.half = half
		ray.left = time
		ray.dmg = a.dmg
		ray.owner = owner
		ray.src = d.id
		kit.rays.append(ray)
		kit._ss.fx_event.emit("kit_ray", at, v * length, half, time, d.id, level)

func _trap(kit, p: Dictionary, d: SpellDef, level: int, owner: int, at: Vector2, a: Dictionary) -> void:
	if d.kind == SpellDef.Kind.TRAPS and String(a.hook) == "end":
		return
	var ss = kit._ss
	var spots: Array = [at]
	var n := maxi(1, int(p.get("n", 1)))
	if String(p.get("layout", "here")) == "ring":
		spots.clear()
		for k in n:
			spots.append(at + Vector2.from_angle(TAU * k / n) * float(p.get("range", 2.5)))
	var r := float(a.r) if p.has("r") else float(a.r) / 1.5 * 1.3   # default burst radius 1.3 (x Area tome)
	for spot in spots:
		var mine := 0
		var oldest := -1
		for k in ss.traps.size():
			if ss.traps[k].owner == owner:
				mine += 1
				if oldest < 0:
					oldest = k
		if mine >= SpellSystem.TRAP_CAP and oldest >= 0:
			var o = ss.traps[oldest]
			ss.traps.remove_at(oldest)
			ss.fx_event.emit("trap_gone", o.pos, Vector2.ZERO, o.radius, 0.0, o.def.id, o.level)
		var t := SpellSystem.Trap.new()
		t.pos = spot
		t.left = float(p.get("time", 8.0)) * float(a.dur)
		t.arm = float(p.get("delay", 0.5))
		t.radius = r
		t.trig = 0.9
		t.dmg = a.dmg
		t.root = float(a.fx_time) if int(a.fx) == EnemyManager.FX_ROOT else 0.6
		t.owner = owner
		t.def = d
		t.level = level
		ss.traps.append(t)
		ss.fx_event.emit("trap_set", spot, Vector2.ZERO, r, t.left, d.id, level)
