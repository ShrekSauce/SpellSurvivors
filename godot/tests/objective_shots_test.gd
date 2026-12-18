extends Node
## Rendered dev tool (not exported): godot --path . --position -10000,-10000 --audio-driver Dummy res://tests/objective_shots_test.tscn -- --map=park --out=shots/objectives2/park_ [--only=rifts] [--clearing=2]
## Plays each of the five newer objectives through start, mid, success and fail on the given map and saves a screenshot of each moment.

var out := "shots/objectives2/"
var clearing := 2
var only := ""
var won := 0
var lost := ""
var main_node: Node

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(name: String) -> void:
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s%s.png" % [out, name])
	print("SHOT ", name)

func _pl() -> PlayerState:
	return Sim.players[0]

func _place(p: Vector2) -> void:
	_pl().pos = p
	_pl().prev_pos = p

## Waits up to `secs` of real time for cond; keeps the sim running.
func _until(cond: Callable, secs: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()

## Stands the wizard on `target` (a Callable returning a Vector2) every tick for `secs`, or until stop() is true.
func _stand(target: Callable, secs: float, stop := Callable()) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		_place(target.call())
		if stop.is_valid() and stop.call():
			return
		await get_tree().physics_frame

func _reset() -> void:
	var om := Sim.objectives
	if om.state != ObjectiveManager.State.NONE:
		om._end(false, "cancelled")
	Sim.enemies.clear()
	Sim.hazards.clear()
	_pl().hp = _pl().max_hp
	await _frames(5)

func _begin(kind: int, near := true) -> void:
	await _reset()
	won = 0
	lost = ""
	var om := Sim.objectives
	om.start(kind, Sim.run_time(), Sim.players, clearing)
	_place(om.center + (Vector2(0, 7.5) if near else Vector2(0, 45.0)))
	await _frames(4)

## Answers whatever the sim waits on (level-up, chest, pick) so the shots never show a card screen.
func _process(_delta: float) -> void:
	var guard := 0
	while Sim.paused_for_levelup and guard < 40:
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

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7)
		elif a.begins_with("--clearing="):
			clearing = int(a.substr(11))
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	main_node = load("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	await _frames(30)
	Sim.waves.enabled = false
	_pl().drop_left = 0.0
	_pl().invulnerable = true
	Sim.objective_succeeded.connect(func(_k, _p): won += 1)
	Sim.objective_failed.connect(func(_k, _p, why): lost = why)
	Sim.pick_offered.connect(func(pid, _k, _c): Sim.pick_card.call_deferred(pid, 0))   # close the reward pick at once
	await _frames(30)
	for k in ["light", "rifts", "orb", "shards", "braziers"]:
		if only == "" or only == k:
			await call("_run_" + k)
	await _reset()
	print("OBJECTIVE SHOTS done")
	get_tree().quit()

# ---------------------------------------------------------------- the five objectives

func _run_light() -> void:
	var om := Sim.objectives
	await _begin(ObjectiveManager.Kind.LIGHT)
	await _wait(0.6)
	await _shot("light_start")
	_place(om.center)
	await _stand(func(): return om.center, 2.5)
	om.aux = ObjectiveManager._path_length(om.pts) * 0.45
	await _stand(func(): return om.center, 1.2)
	await _shot("light_mid")
	om.aux = ObjectiveManager._path_length(om.pts) - 1.5
	await _stand(func(): return om.center, 3.0, func(): return won > 0)
	await _wait(0.5)
	await _shot("light_success")
	await _begin(ObjectiveManager.Kind.LIGHT)
	_place(om.center)
	await _stand(func(): return om.center, 1.0)
	_place(om.center + Vector2(26, 0))
	await _wait(3.2)
	await _shot("light_dark")
	await _until(func(): return lost != "", 6.0)
	await _wait(0.5)
	await _shot("light_fail")

func _run_rifts() -> void:
	var om := Sim.objectives
	await _begin(ObjectiveManager.Kind.RIFTS, false)
	await _wait(0.6)
	await _shot("rifts_waiting")
	_place(om.center + Vector2(0, 5))
	await _wait(1.6)
	await _shot("rifts_start")
	for i in 2:
		var at: Vector2 = om.pts[i]
		await _stand(func(): return at, 4.0, func(): return om.pt_val[i] >= 1.0)
	var third: Vector2 = om.pts[2]
	await _stand(func(): return third, 1.6)
	await _shot("rifts_mid")
	for i in range(2, om.total_n):
		var at2: Vector2 = om.pts[i]
		await _stand(func(): return at2, 5.0, func(): return om.pt_val[i] >= 1.0)
		if i == om.total_n - 1:
			await _wait(0.15)
	await _wait(0.45)
	await _shot("rifts_success")
	await _begin(ObjectiveManager.Kind.RIFTS)
	await _wait(1.0)
	om.time_left = 0.6
	await _until(func(): return lost != "", 3.0)
	await _wait(0.5)
	await _shot("rifts_fail")

func _run_orb() -> void:
	var om := Sim.objectives
	await _begin(ObjectiveManager.Kind.ORB)
	await _wait(0.8)
	await _shot("orb_start")
	_place(om.pts[0])
	await _until(func(): return om.carrier == 0, 2.0)
	var from: Vector2 = om.pts[0]
	var ped: Vector2 = om.pts[1]
	await _stand(func(): return from.lerp(ped, 0.5), 1.2)
	await _shot("orb_mid")
	Sim.enemies.hurt_player(_pl(), 1.0, 0, _pl().pos + Vector2(1.5, 0.0))
	await _wait(0.25)
	await _shot("orb_dropped")
	await _wait(1.4)
	_place(om.pts[0])
	await _until(func(): return om.carrier == 0, 2.0)
	await _stand(func(): return ped + Vector2(0, 5), 1.0)
	await _stand(func(): return ped, 2.0, func(): return won > 0)
	await _wait(0.25)
	await _shot("orb_success")
	await _begin(ObjectiveManager.Kind.ORB)
	await _wait(0.8)
	om.time_left = 0.6
	await _until(func(): return lost != "", 3.0)
	await _wait(0.5)
	await _shot("orb_fail")

func _run_shards() -> void:
	var om := Sim.objectives
	await _begin(ObjectiveManager.Kind.SHARDS)
	await _wait(1.2)
	await _shot("shards_start")
	for i in 4:
		var at: Vector2 = om.pts[0]
		_place(at)
		await _frames(4)
	await _wait(0.2)
	await _shot("shards_mid")
	while om.state == ObjectiveManager.State.ACTIVE and not om.pts.is_empty():
		_place(om.pts[0])
		await _frames(3)
		if om.pts.size() == 1:
			await _frames(1)
	await _wait(0.45)
	await _shot("shards_success")
	await _begin(ObjectiveManager.Kind.SHARDS)
	await _wait(1.0)
	om.time_left = 0.6
	await _until(func(): return lost != "", 3.0)
	await _wait(0.5)
	await _shot("shards_fail")

func _run_braziers() -> void:
	var om := Sim.objectives
	await _begin(ObjectiveManager.Kind.BRAZIERS)
	_place(om.center + Vector2(0, 2.0))   # in the middle of the ring: all of it is on screen, clear of the banner
	await _wait(0.4)
	await _until(func(): return ObjectiveManager.flash_step(om.seq_t, om.total_n) == 0, 3.0)
	await _wait(0.12)
	await _shot("braziers_flash1")
	await _until(func(): return ObjectiveManager.flash_step(om.seq_t, om.total_n) == 2, 3.0)
	await _wait(0.12)
	await _shot("braziers_flash3")
	await _until(func(): return om.seq_t < 0.0, 6.0)
	await _frames(3)
	for i in 2:
		var at: Vector2 = om.pts[om.order[i]]
		await _stand(func(): return at, 1.5, func(): return om.done_n > i)
	await _wait(0.3)
	await _shot("braziers_mid")
	var wrong := 0
	for i in om.total_n:
		if om.pt_val[i] < 1.0 and i != om.order[om.done_n]:
			wrong = i
			break
	var wp: Vector2 = om.pts[wrong]
	await _stand(func(): return wp, 1.5, func(): return om.done_n == 0)
	_place(om.center + Vector2(0, 9))
	await _wait(0.3)
	await _shot("braziers_reset")
	await _until(func(): return ObjectiveManager.flash_step(om.seq_t, om.total_n) == 0, 3.0)
	await _wait(0.12)
	await _shot("braziers_reflash")
	await _until(func(): return om.seq_t < 0.0, 6.0)
	await _frames(3)
	for i in om.total_n:
		var at2: Vector2 = om.pts[om.order[i]]
		await _stand(func(): return at2, 2.0, func(): return om.done_n > i)
	await _wait(0.5)
	await _shot("braziers_success")
	await _begin(ObjectiveManager.Kind.BRAZIERS)
	await _wait(1.0)
	om.time_left = 0.6
	await _until(func(): return lost != "", 3.0)
	await _wait(0.5)
	await _shot("braziers_fail")
