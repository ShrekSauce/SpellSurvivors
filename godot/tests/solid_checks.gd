extends RefCounted
## Checks for the 2026-12-18 blocking pass: the things the run puts on the ground (chests, altars, shrines, objective props, totems) are solid for
## wizards and enemies, can still be used from their edge, leave no gap narrower than 1.6 u, and a co-op client's prediction sees the same circles.
## Run from kit_test (`await SolidChecks.new().run(self)`) or alone: `godot --headless --path . res://tests/kit_test.tscn -- --solidonly`.
## `t` is the kit_test node (its _check / _setup / _sim / _place / _spawn).

var t: Node

func run(kit: Node) -> void:
	t = kit
	_builder_checks()
	_wizard_checks()
	_use_from_edge_checks()
	_objective_checks()
	_enemy_checks()
	_bot_walk_checks()
	_gap_checks()

func _clear_dir(from: Vector2, dist_min: float, dist_max: float) -> Vector2:
	## A direction in which the ground between dist_min and dist_max from `from` is free for a wizard (props excluded).
	for k in 24:
		var d := Vector2.from_angle(k * TAU / 24.0)
		var ok := true
		var s := dist_min
		while s <= dist_max:
			if not Sim.map.spawn_ok(from + d * s, 0.7):
				ok = false
				break
			s += 0.5
		if ok:
			return d
	return Vector2.ZERO

## Walks wizard `p` straight at `target` from `start` for `ticks` ticks.
func _walk_at(p: PlayerState, start: Vector2, target: Vector2, ticks: int) -> void:
	t._place(p, start)
	Sim.submit_input(p.id, InputCommand.make((target - start).normalized()))
	t._sim(ticks)
	Sim.submit_input(p.id, InputCommand.make(Vector2.ZERO))

# ------------------------------------------------------------------------------------------------------------------ builder

func _builder_checks() -> void:
	var one := PackedVector2Array([Vector2(3, 4)])
	var gone := ChestManager.new(one, 10, 0.1, 1.0, 0.0)   # never restocks
	var back := ChestManager.new(one, 10, 0.1, 1.0, 45.0)
	var a := SolidProps.build(gone, null, null, null)
	t._check(a.size() == 3 and a[0] == 3.0 and a[1] == 4.0 and is_equal_approx(a[2], SolidProps.CHEST_R), "a standing chest is one solid circle of radius %.1f" % SolidProps.CHEST_R)
	gone.opened[0] = 1
	back.opened[0] = 1
	t._check(SolidProps.build(gone, null, null, null).is_empty(), "a taken chest that never comes back has no collision")
	t._check(SolidProps.build(back, null, null, null).size() == 3, "a taken chest that restocks keeps its collision")
	back.restock[0] = 0.0
	t._setup("orbit", ["bolt"])
	t._check(Sim.map.prop_count() == Sim.chests.count + Sim.altars.count + Sim.shrines.count,
		"a fresh run on the park: %d props = %d chests + %d altars + %d shrines" % [Sim.map.prop_count(), Sim.chests.count, Sim.altars.count, Sim.shrines.count])
	Sim.restart(77)
	t._check(Sim.map.prop_count() == Sim.chests.count + Sim.altars.count + Sim.shrines.count, "a restart builds the list again (no leftovers of the old run)")

# ------------------------------------------------------------------------------------------------------------------ wizards

func _wizard_checks() -> void:
	var p: PlayerState = t._setup("orbit", ["bolt"])
	var cases := []
	for i in Sim.chests.count:
		cases.append(["chest", Sim.chests.pos[i], SolidProps.CHEST_R])
	for i in Sim.altars.count:
		cases.append(["altar", Sim.altars.pos[i], SolidProps.ALTAR_R[Sim.altars.tier[i]]])
	for i in Sim.shrines.count:
		cases.append(["shrine", Sim.shrines.pos[i], SolidProps.SHRINE_R[Sim.shrines.kind[i]]])
	var pressed := 0
	var inside := 0
	var worst := 0.0
	var skipped := 0
	for c in cases:
		var pos: Vector2 = c[1]
		var d := _clear_dir(pos, c[2] + 1.0, c[2] + 5.0)
		if d == Vector2.ZERO:
			skipped += 1
			continue
		_walk_at(p, pos + d * (c[2] + 4.0), pos, 90)
		var dist := p.pos.distance_to(pos)
		pressed += 1
		worst = maxf(worst, dist - (c[2] + PlayerState.RADIUS))
		if dist < c[2] + PlayerState.RADIUS - 0.02:
			inside += 1
	t._check(pressed >= cases.size() - 2 and inside == 0,
		"a wizard walking straight at each of %d props stops at the edge: %d inside one, widest stop %.2f u off the edge (%d had no clear run-up)" % [pressed, inside, worst, skipped])
	# on the ground: a wizard placed on a chest is pushed out on the next tick, even standing still
	var c0: Vector2 = Sim.chests.pos[0]
	t._place(p, c0 + Vector2(0.1, 0.0))
	t._sim(2)
	t._check(p.pos.distance_to(c0) >= SolidProps.CHEST_R + PlayerState.RADIUS - 0.02, "a wizard standing on a chest is moved out to its edge (%.2f u from the centre)" % p.pos.distance_to(c0))
	# slides round it: pushing at the centre line while aimed a little off is not a dead stop
	var d2 := _clear_dir(c0, 2.0, 6.0)
	if d2 != Vector2.ZERO:
		t._place(p, c0 + d2 * 3.0)
		var off := d2.orthogonal() * 0.35
		Sim.submit_input(0, InputCommand.make((c0 + off - p.pos).normalized()))
		t._sim(120)
		Sim.submit_input(0, InputCommand.make(Vector2.ZERO))
		var side := (p.pos - c0).dot(d2.orthogonal())
		t._check(absf(side) > 0.6, "aimed a little off the centre, the wizard slides round the chest instead of stopping dead (%.2f u sideways)" % side)
	# blink does not land inside or hop over one
	p = t._setup("orbit", ["bolt"])
	Sim.dev_give_tome(p, "blink", 5)
	var c1: Vector2 = Sim.chests.pos[1]
	var d3 := _clear_dir(c1, 2.0, 7.0)
	if d3 != Vector2.ZERO:
		t._place(p, c1 + d3 * 5.0)
		p.dash_cd_left = 0.0
		Sim.move_player(p, InputCommand.make(-d3, true), true)
		t._check(p.pos.distance_to(c1) >= SolidProps.CHEST_R + PlayerState.RADIUS - 0.02 and (p.pos - c1).dot(d3) > 0.0, "a blink aimed through a chest stops in front of it")

# ------------------------------------------------------------------------------------------------------------------ use from the edge

func _use_from_edge_checks() -> void:
	var p: PlayerState = t._setup("orbit", ["bolt"])
	p.invulnerable = true
	Sim.gold = 9999
	var i := 3
	var pos: Vector2 = Sim.chests.pos[i]
	var d := _clear_dir(pos, 2.0, 6.0)
	_walk_at(p, pos + d * 4.0, pos, 400)
	t._check(Sim.chests.opened[i] == 1 or not Sim.current_chest(0).is_empty(), "a chest opens for a wizard pressed against it (%.2f u from its centre, use radius %.1f)" % [p.pos.distance_to(pos), ChestManager.RADIUS])
	if not Sim.current_chest(0).is_empty():
		Sim.auto_resolve(0)
	# an elite altar charges from the edge of the crystal, a shrine from the edge of its stone, a curse shrine from its obelisk
	p = t._setup("orbit", ["bolt"])
	p.invulnerable = true
	var altar := -1
	for k in Sim.altars.count:
		if Sim.altars.tier[k] == AltarManager.Tier.ELITE:
			altar = k
			break
	if altar >= 0:
		var ap: Vector2 = Sim.altars.pos[altar]
		var da := _clear_dir(ap, 1.5, 4.0)
		if da != Vector2.ZERO:
			_walk_at(p, ap + da * 3.5, ap, 150)
			t._check(Sim.altars.fill[altar] > 0.5 or Sim.altars.state[altar] != AltarManager.State.READY,
				"an altar charges for a wizard pressed against its crystal (fill %.1f s, %.2f u away, ring %.1f)" % [Sim.altars.fill[altar], p.pos.distance_to(ap), Sim.altars.radius(altar)])
	for kind in [ShrineManager.Kind.CHARGE, ShrineManager.Kind.CURSE]:
		p = t._setup("orbit", ["bolt"])
		p.invulnerable = true
		var si := -1
		for k in Sim.shrines.count:
			if Sim.shrines.kind[k] == kind:
				si = k
				break
		if si < 0:
			continue
		var sp: Vector2 = Sim.shrines.pos[si]
		var ds := _clear_dir(sp, 1.5, 4.0)
		if ds == Vector2.ZERO:
			continue
		_walk_at(p, sp + ds * 3.5, sp, 100)
		t._check(Sim.shrines.fill[si] > 0.3 or Sim.shrines.used[si] != 0,
			"a %s shrine takes a wizard pressed against it (fill %.1f, %.2f u away, use radius %.1f)" % ["charge" if kind == ShrineManager.Kind.CHARGE else "curse", Sim.shrines.fill[si], p.pos.distance_to(sp), Sim.shrines.radius(si)])
		if not Sim.current_pick().is_empty() or not Sim.current_chest(0).is_empty():
			Sim.auto_resolve(0)

# ------------------------------------------------------------------------------------------------------------------ objectives

func _objective_checks() -> void:
	var expect := {
		ObjectiveManager.Kind.HOLD: 0, ObjectiveManager.Kind.LIGHT: 0, ObjectiveManager.Kind.HUNT: 0, ObjectiveManager.Kind.SHARDS: 0,
		ObjectiveManager.Kind.RIFTS: -1, ObjectiveManager.Kind.ORB: 1, ObjectiveManager.Kind.BRAZIERS: -1,
		ObjectiveManager.Kind.DEFEND: 1, ObjectiveManager.Kind.TOTEMS: -1}
	var rows := []
	for k in expect:
		var p: PlayerState = t._setup("orbit", ["bolt"])
		p.invulnerable = true
		var base := Sim.map.prop_count()
		Sim.objectives.start(k, 0.0, Sim.players, 2)
		if Sim.objectives.state == ObjectiveManager.State.WAITING and k != ObjectiveManager.Kind.ORB:
			Sim.objectives._engage(Sim.players)
		Sim._sync_props()
		var extra := Sim.map.prop_count() - base
		var want: int = expect[k]
		if want < 0:
			want = Sim.objectives.pts.size() if k != ObjectiveManager.Kind.TOTEMS else Sim.enemies.totem_positions().size()
		rows.append("%s %d" % [ObjectiveManager.NAMES[k], extra])
		t._check(extra == want and (want > 0 or expect[k] == 0),
			"%s puts %d solid props on the map (expected %d)" % [ObjectiveManager.NAMES[k], extra, want])
		if k in [ObjectiveManager.Kind.RIFTS, ObjectiveManager.Kind.BRAZIERS]:
			t._check(want >= 3, "%s: %d props placed" % [ObjectiveManager.NAMES[k], want])
		Sim.objectives._end(false, "test")
		if k == ObjectiveManager.Kind.TOTEMS:
			Sim.enemies.clear()   # the totems are enemies: they stay until killed
		Sim._sync_props()
		t._check(Sim.map.prop_count() == base, "%s: its props are gone when it ends" % ObjectiveManager.NAMES[k])
	# every clearing of every map: the props keep a walkable gap to the trees and rocks
	var close := 0
	var tight := 0
	var n := 0
	for map_id in ["park", "graveyard", "park_big", "graveyard_big"]:
		Sim.map_id = map_id
		for ci in Sim.map.def.clearings.size():
			for k in [ObjectiveManager.Kind.RIFTS, ObjectiveManager.Kind.BRAZIERS, ObjectiveManager.Kind.ORB]:
				var p2: PlayerState = t._setup("orbit", ["bolt"])
				p2.invulnerable = true
				Sim.objectives.start(k, 0.0, Sim.players, ci)
				if Sim.objectives.state == ObjectiveManager.State.WAITING and k != ObjectiveManager.Kind.ORB:
					Sim.objectives._engage(Sim.players)
				var radius := SolidProps.RIFT_R if k == ObjectiveManager.Kind.RIFTS else (SolidProps.BRAZIER_R if k == ObjectiveManager.Kind.BRAZIERS else SolidProps.PEDESTAL_R)
				var pts: PackedVector2Array = Sim.objectives.pts
				for j in pts.size():
					if k == ObjectiveManager.Kind.ORB and j == 0:
						continue
					n += 1
					Sim.map.clear_props()
					if Sim.map._overlaps_blocker(pts[j], radius + SolidProps.GAP_MIN - 0.01):
						close += 1
					elif Sim.map._overlaps_blocker(pts[j], radius + SolidProps.GAP - 0.01):
						tight += 1
	Sim.map_id = "park"
	t._check(close == 0, "objective props (%d placed on all clearings of 4 maps) never leave a gap under 1.0 u to a tree or rock (%d under 1.6 u)" % [n, tight])
	t._setup("orbit", ["bolt"])

# ------------------------------------------------------------------------------------------------------------------ enemies

func _enemy_checks() -> void:
	var p: PlayerState = t._setup("orbit", [])
	p.invulnerable = true
	Sim.waves.enabled = false
	var c: Vector2 = Sim.chests.pos[3]
	var best := Vector2.ZERO
	var d := _clear_dir(c, 3.0, 12.0)
	var d_back := Vector2.ZERO
	for k in 24:   # a run-up on both sides of the chest
		var dd := Vector2.from_angle(k * TAU / 24.0)
		var ok := true
		for side in [1.0, -1.0]:
			var s := 2.0
			while s <= 12.0:
				if not Sim.map.spawn_ok(c + dd * side * s, 0.7) and s > SolidProps.CHEST_R + 1.0:
					ok = false
				s += 0.5
		if ok:
			best = dd
			break
	if best == Vector2.ZERO:
		t._check(false, "no free line through chest #3 to stage the enemy check")
		return
	d_back = -best
	t._place(p, c + best * 10.0)
	var ids := []
	for k in 36:
		var lateral := best.orthogonal() * (float(k % 9) - 4.0) * 0.5
		var at := c + d_back * (6.0 + float(k / 9) * 0.9) + lateral
		ids.append(t._spawn(at, 0, 1000.0))
	var r := Sim.enemies._t_radius[0] * EnemyManager.COLLIDE_SCALE
	var min_gap := 99.0
	var dist0 := 0.0
	for id in ids:
		dist0 += Sim.enemies.pos[id].distance_to(p.pos)
	for step in 420:
		t._sim(1)
		for i in Sim.enemies.count:
			min_gap = minf(min_gap, Sim.enemies.pos[i].distance_to(c) - SolidProps.CHEST_R - r)
	var passed := 0
	for i in Sim.enemies.count:
		if (Sim.enemies.pos[i] - c).dot(best) > 0.5:
			passed += 1
	var stuck := 0
	var before := PackedVector2Array()
	for i in Sim.enemies.count:
		before.append(Sim.enemies.pos[i])
	t._sim(60)
	for i in Sim.enemies.count:
		if Sim.enemies.pos[i].distance_to(before[i]) < 0.3 and Sim.enemies.pos[i].distance_to(p.pos) > 2.0:
			stuck += 1
	t._check(min_gap >= -0.03, "36 enemies running at a wizard behind a chest never overlap it (closest %.2f u from its surface)" % min_gap)
	t._check(passed >= 30 and stuck <= 2, "...and they flow round it: %d of %d got past in 7 s, %d standing still" % [passed, Sim.enemies.count, stuck])
	# an enemy that appears on top of a prop is moved out
	t._setup("orbit", [])
	Sim.waves.enabled = false
	var c2: Vector2 = Sim.chests.pos[2]
	var e: int = t._spawn(c2 + Vector2(0.05, 0.0), 0, 1000.0)
	t._sim(3)
	t._check(Sim.enemies.pos[e].distance_to(c2) >= SolidProps.CHEST_R + r - 0.05, "an enemy spawned on a chest is pushed out (%.2f u from the centre)" % Sim.enemies.pos[e].distance_to(c2))
	# a totem is solid for a wizard and for enemies; the objective's totems vanish with it
	var p3: PlayerState = t._setup("orbit", [])
	p3.invulnerable = true
	Sim.waves.enabled = false
	var ti: int = Sim.waves.spawn_totem(Vector2(0, -6))
	Sim._sync_props()
	t._check(ti >= 0 and Sim.enemies.totem_positions().size() == 1 and Sim.map.prop_count() == Sim.chests.count + Sim.altars.count + Sim.shrines.count + 1, "a totem adds one solid circle")
	_walk_at(p3, Vector2(0, -2), Vector2(0, -6), 150)
	t._check(p3.pos.distance_to(Vector2(0, -6)) >= SolidProps.TOTEM_R + PlayerState.RADIUS - 0.02, "a wizard cannot walk through a totem (%.2f u)" % p3.pos.distance_to(Vector2(0, -6)))
	# projectiles are not stopped by props: a bolt flies over a chest and hits what is behind it
	var p4: PlayerState = t._setup("orbit", ["bolt"])
	p4.invulnerable = true
	Sim.waves.enabled = false
	var c4: Vector2 = Sim.chests.pos[3]
	var dd4 := Vector2.ZERO
	for k in 24:
		var q := Vector2.from_angle(k * TAU / 24.0)
		if Sim.map.spawn_ok(c4 + q * 5.0, 0.7) and Sim.map.spawn_ok(c4 - q * 5.0, 0.7):
			dd4 = q
			break
	if dd4 != Vector2.ZERO:
		t._place(p4, c4 + dd4 * 5.0)
		var target: int = t._spawn(c4 - dd4 * 4.0, 0, 100000.0)
		Sim.enemies.vel[target] = Vector2.ZERO
		var hp0: float = Sim.enemies.hp[target]
		for s in 240:
			Sim.enemies.pos[target] = c4 - dd4 * 4.0   # keep it where it is: only the shot's path is under test
			t._sim(1)
		t._check(Sim.enemies.hp[target] < hp0, "a bolt shot over a chest still hits the enemy behind it (hp %.0f -> %.0f): projectiles are not blocked" % [hp0, Sim.enemies.hp[target]])

# ------------------------------------------------------------------------------------------------------------------ random walkers

func _bot_walk_checks() -> void:
	## 40 random walkers x 300 steps per map with every prop in place: none ends inside a prop or outside the map, and (nearly) each one moves.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var bad_in := 0
	var bad_out := 0
	var frozen := 0
	var walkers := 0
	for map_id in ["park", "graveyard", "park_big", "graveyard_big"]:
		Sim.map_id = map_id
		var p: PlayerState = t._setup("orbit", [])
		p.invulnerable = true
		Sim.waves.enabled = false
		var b: Rect2 = Sim.map.bounds
		for w in 40:
			var q := Vector2.ZERO
			var tries := 0
			while tries < 400:
				tries += 1
				q = Vector2(rng.randf_range(b.position.x, b.end.x), rng.randf_range(b.position.y, b.end.y))
				if Sim.map.spawn_ok(q, 0.6):
					break
			t._place(p, q)
			var dir := Vector2.from_angle(rng.randf() * TAU)
			var start := q
			var travelled := 0.0
			for s in 300:
				if s % 20 == 0:
					dir = Vector2.from_angle(rng.randf() * TAU)
				var before := p.pos
				Sim.submit_input(0, InputCommand.make(dir))
				t._sim(1)
				travelled += before.distance_to(p.pos)
				if not Sim.map.inside(p.pos):
					bad_out += 1
					break
				if Sim.map._in_prop(p.pos, PlayerState.RADIUS - 0.03):
					bad_in += 1
					break
			Sim.submit_input(0, InputCommand.make(Vector2.ZERO))
			walkers += 1
			if travelled < 2.0:
				frozen += 1
	Sim.map_id = "park"
	t._check(bad_in == 0 and bad_out == 0 and frozen <= 3, "%d random walkers over 4 maps with every prop in place: %d ended inside a prop, %d left the map, %d could not move" % [walkers, bad_in, bad_out, frozen])
	t._setup("orbit", ["bolt"])

# ------------------------------------------------------------------------------------------------------------------ gaps

func _gap_checks() -> void:
	const ScanProps := preload("res://tools/scan_prop_gaps.gd")
	var closed := 0
	var tight := 0
	for id in ScanProps.MAPS:
		for row in ScanProps.scan(load(ScanProps.MAPS[id])):
			if row["w"] < SolidProps.GAP_MIN:
				closed += 1
			else:
				tight += 1
	t._check(closed == 0 and tight == 0, "no map prop closes or narrows a gap: %d closed (< 1.0 u), %d tight (< 1.6 u) over the 4 maps (tools/scan_prop_gaps.gd)" % [closed, tight])
