extends Node
## godot --headless --path . res://tests/start_gate_test.tscn
## The co-op start gate without a network: the host-side logic (net/start_gate.gd) and what Sim does with it
## (drop_hold / release_hold / park_late / late_ready).

var fails := 0

func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _ready() -> void:
	await get_tree().process_frame
	_logic_checks()
	_sim_checks()
	_late_checks()
	print("STARTGATE TEST ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails > 0 else 0)

func _step_gate(g: StartGate, secs: float, slots: Array) -> bool:
	var opened := false
	for i in int(secs * 60.0):
		if g.step(1.0 / 60.0, slots):
			opened = true
	return opened

func _logic_checks() -> void:
	var g := StartGate.new()
	var slots := [0, 1, 2]
	g.set_state(0, StartGate.St.READY)
	g.set_state(1, StartGate.St.LOADED)
	_check(g.state_of(2) == StartGate.St.LOADING and g.waiting_on(slots) == [1, 2], "gate: a machine that never reported is LOADING; two are still waited for")
	g.set_state(1, StartGate.St.LOADING)
	_check(g.state_of(1) == StartGate.St.LOADED, "gate: a state is only ever raised (a late duplicate cannot lower it)")
	_check(not _step_gate(g, 30.0, slots) and g.phase == StartGate.Phase.WAIT, "gate: still waiting after 30 s while a machine is not ready (cap is %d s)" % int(StartGate.CAP_S))
	g.set_state(1, StartGate.St.READY)
	g.set_state(2, StartGate.St.READY)
	_step_gate(g, 0.1, slots)
	_check(g.phase == StartGate.Phase.COUNT and g.opened_reason == "all ready", "gate: everybody ready starts the countdown")
	_check(not _step_gate(g, StartGate.COUNT_S - 0.2, slots) and g.phase == StartGate.Phase.COUNT, "gate: the countdown is %.0f s" % StartGate.COUNT_S)
	_check(_step_gate(g, 0.5, slots) and g.phase == StartGate.Phase.GO and g.late.is_empty(), "gate: it opens when the countdown ends, nobody late")

	g = StartGate.new()
	g.set_state(0, StartGate.St.READY)
	g.set_state(1, StartGate.St.READY)
	g.set_state(2, StartGate.St.LOADED)
	_step_gate(g, StartGate.CAP_S + 0.1, slots)
	_check(g.phase == StartGate.Phase.COUNT and g.opened_reason == "timeout", "gate: at the cap it counts down without the slow machine")
	_check(_step_gate(g, StartGate.COUNT_S + 0.1, slots) and g.late == [2], "gate: the slow machine is late (%s)" % str(g.late))

	g = StartGate.new()
	g.set_state(0, StartGate.St.READY)
	g.set_state(1, StartGate.St.READY)
	_step_gate(g, 5.0, slots)
	_check(g.phase == StartGate.Phase.WAIT, "gate: a machine that never reported holds the others")
	g.set_state(2, StartGate.St.LOADED)
	_step_gate(g, 1.0, [0, 1])   # machine 2 left (no longer in the list)
	_check(g.phase == StartGate.Phase.COUNT, "gate: a machine that left stops being waited for")
	g = StartGate.new()
	_step_gate(g, 0.1, [0])
	_check(g.phase == StartGate.Phase.COUNT and g.opened_reason == "everyone else left" and g.count_left < StartGate.COUNT_S, "gate: everyone else left, a short count only")

	g = StartGate.new()
	g.cap_s = 4.0
	g.set_state(0, StartGate.St.READY)
	_step_gate(g, 4.1, [0, 1])
	_check(g.phase == StartGate.Phase.COUNT and g.cap_left() == 0.0, "gate: the cap can be shortened for tests (--net-gate-cap)")

## One physics step, answering any level-up the landing kills caused (the sim would sit frozen on it).
func _tick() -> void:
	Sim._physics_process(Sim.tick_dt)
	for id in Sim.players:
		if not Sim.head_for(id).is_empty():
			Sim.auto_resolve(id)

func _fresh(n: int) -> Array:
	Sim.drop_enabled = true
	Sim.player_joins.clear()
	Sim.start_run(5151)
	Sim.drop_hold = true
	var out := []
	for i in n:
		out.append(Sim.add_player(i, "orbit"))
	return out

func _sim_checks() -> void:
	var ps := _fresh(3)
	_check(Sim.enemies.count == 0, "hold: no opening crowd spawns while the gate is closed (%d enemies)" % Sim.enemies.count)
	var drops := []
	var slams := []
	var d_cb := func(id, _p, d): drops.append([id, d, Sim.tick])
	var s_cb := func(p, _r): slams.append(p)
	Sim.player_drop.connect(d_cb)
	Sim.landing_slam.connect(s_cb)
	var drop0: float = ps[0].drop_left
	for k in 300:
		Sim._physics_process(Sim.tick_dt)
	_check(Sim.tick == 0 and Sim.enemies.count == 0 and drops.is_empty(), "hold: 5 s of physics steps change nothing (tick %d, %d enemies, %d drops)" % [Sim.tick, Sim.enemies.count, drops.size()])
	_check(ps[0].drop_left == drop0 and ps[1].drop_left == drop0, "hold: nobody started falling (all %.2f s)" % drop0)
	_check(ps[0].drop_left == ps[2].drop_left, "hold: every wizard lands on the same tick (no stagger, %.2f s)" % drop0)
	var run_t0 := Sim.run_time()
	Sim.release_hold(3)
	_check(Sim.enemies.count >= 18, "release: the opening crowd appears when the gate opens (%d)" % Sim.enemies.count)
	var guard := 0
	while slams.size() < 3 and guard < 200:
		_tick()
		guard += 1
	_check(drops.size() == 3 and drops[0][2] == drops[1][2] and drops[1][2] == drops[2][2], "release: all three player_drop events on the same tick (%s)" % str(drops.map(func(d): return d[2])))
	_check(slams.size() == 3, "release: three landing slams (%d)" % slams.size())
	_check(run_t0 == 0.0 and Sim.tick <= 3, "release: the run clock started at the landing (tick %d)" % Sim.tick)
	Sim.player_drop.disconnect(d_cb)
	Sim.landing_slam.disconnect(s_cb)

	# a wizard who left during the wait lowers the scaling count
	ps = _fresh(3)
	Sim.release_hold(2)
	_check(Sim.run_players == 2 and Sim.waves.coop_n == 2, "release: one wizard left during the wait, co-op scaling counts 2 (%d)" % Sim.run_players)
	Sim.drop_hold = false

func _late_checks() -> void:
	var ps := _fresh(2)
	Sim.release_hold(2)
	Sim.park_late(1)
	var late: PlayerState = ps[1]
	_check(late.late_state == 1 and late.drop_left >= Sim.LATE_PARK_S - 1.0, "late: a parked wizard waits with a very long drop")
	var slams := []
	var drops := []
	var s_cb := func(p, _r): slams.append([p, Sim.tick])
	var d_cb := func(id, _p, d): drops.append([id, d, Sim.tick])
	Sim.landing_slam.connect(s_cb)
	Sim.player_drop.connect(d_cb)
	for k in 200:
		_tick()
	_check(ps[0].drop_left == 0.0 and Sim.tick > 50, "late: the others land and the run clock runs without the parked wizard (tick %d)" % Sim.tick)
	var hp0 := late.hp
	for k in 300:
		_tick()
	_check(late.hp == hp0 and late.alive, "late: a parked wizard cannot be hurt (%.0f hp)" % late.hp)
	_check(late.late_state == 1 and slams.size() == 1, "late: still parked, only the first wizard has slammed down (%d slams)" % slams.size())
	var tick_before := Sim.tick
	Sim.late_ready(1)
	_check(late.late_state == 2 and late.drop_left > 1.4, "late: when its machine is ready the wizard gets its own drop (%.2f s)" % late.drop_left)
	var guard := 0
	while late.late_state != 0 and guard < 200:
		_tick()
		guard += 1
	_check(late.late_state == 0 and late.drop_left == 0.0, "late: it lands")
	_check(slams.size() == 2 and slams[1][1] > tick_before, "late: its own slam comes later, in the running sim (tick %d)" % slams[1][1])
	_check(drops.any(func(d): return d[0] == 1 and d[1] < 2.0 and d[2] >= tick_before), "late: its own player_drop event went out (with the real fall time)")
	Sim.landing_slam.disconnect(s_cb)
	Sim.player_drop.disconnect(d_cb)
