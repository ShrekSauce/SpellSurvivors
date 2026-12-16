extends Node3D
## VFX showcase / verification scene. Nothing here touches the game's Sim.
##   godot --path godot res://vfx/vfx_showcase.tscn -- [--fx=all|bolt|orbit|nova|death|levelup|dash]
##          [--shot=<png>] [--time=S] [--stress] [--level=N]
const VfxScript := preload("res://vfx/vfx_library.gd")

var vfx: Node3D
var cam: Camera3D
var pivot: Node3D
var fx := "all"
var shot := ""
var shot_time := -1.0
var level := 3
var stress := false
var t := 0.0
var stations := {}      # name -> {pos: Vector3, period: float, events: Array, idx: int, last: float}
var _bolt_mmi: MultiMeshInstance3D
var _orb_mmi: MultiMeshInstance3D
var _bolt_buf := PackedFloat32Array()
var _orb_buf := PackedFloat32Array()
var _bolts: Array = []
var _dummy_mat: StandardMaterial3D
var _enemy_nodes := {}   # name -> Array[Node3D]
var _wizard_nodes := {}
var _orbit := {}
var _dash := {}
var _stress_enemies: MultiMeshInstance3D

const DEFAULT_TIMES := {"bolt": 0.62, "orbit": 1.2, "nova": 0.3, "death": 0.5, "levelup": 0.45, "dash": 0.22, "all": 0.6}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fx="): fx = a.substr(5)
		elif a.begins_with("--shot="): shot = a.substr(7)
		elif a.begins_with("--time="): shot_time = float(a.substr(7))
		elif a.begins_with("--level="): level = int(a.substr(8))
		elif a == "--stress": stress = true
	if shot_time < 0.0:
		shot_time = DEFAULT_TIMES.get(fx, 0.6)
	_build_env()
	_build_ground()
	vfx = VfxScript.new()
	vfx.name = "Vfx"
	add_child(vfx)
	_dummy_mat = StandardMaterial3D.new()
	_dummy_mat.albedo_color = Color(0.58, 0.43, 0.57)
	_dummy_mat.roughness = 1.0
	_bolt_mmi = vfx.make_bolt_multimesh(512)
	_orb_mmi = vfx.make_enemy_orb_multimesh(256)
	add_child(_bolt_mmi)
	add_child(_orb_mmi)
	_bolt_buf.resize(512 * VfxScript.MM_STRIDE)
	_orb_buf.resize(256 * VfxScript.MM_STRIDE)
	_build_cam()
	if stress:
		_setup_stress()
		return
	var layout := {"bolt": Vector3(-14, 0, -6), "orbit": Vector3(0, 0, -6), "nova": Vector3(14, 0, -6),
		"death": Vector3(-14, 0, 8), "levelup": Vector3(0, 0, 8), "dash": Vector3(14, 0, 8)}
	for n in layout:
		if fx == "all" or fx == n:
			var pos: Vector3 = layout[n] if fx == "all" else Vector3.ZERO
			call("_station_" + n, pos)
	if fx != "all":
		cam.position.z = 17.0
	else:
		cam.position.z = 40.0
		pivot.position = Vector3(0, 0, 1)

func _build_env() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.4, 0.75)
	sky_mat.sky_horizon_color = Color(0.85, 0.75, 0.8)
	sky_mat.ground_horizon_color = Color(0.7, 0.65, 0.7)
	sky_mat.ground_bottom_color = Color(0.3, 0.3, 0.4)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.7, 0.8)
	env.fog_density = 0.008
	env.fog_sky_affect = 0.4
	env.ssao_enabled = true
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)

func _build_ground() -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	mi.mesh = plane
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.36, 0.55, 0.3)
	m.roughness = 1.0
	mi.material_override = m
	add_child(mi)

func _build_cam() -> void:
	pivot = Node3D.new()
	pivot.rotation_degrees = Vector3(-50, 0, 0)
	add_child(pivot)
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.current = true
	cam.position = Vector3(0, 0, 22)
	pivot.add_child(cam)

# ---------------------------------------------------------------- dummies

func _enemy(pos: Vector3, scale := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = 0.4
	c.height = 1.3
	mi.mesh = c
	mi.material_override = _dummy_mat
	mi.position = pos + Vector3(0, 0.65 * scale, 0)
	mi.scale = Vector3.ONE * scale
	add_child(mi)
	return mi

func _wizard(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	var body := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.1
	cone.bottom_radius = 0.5
	cone.height = 1.2
	cone.radial_segments = 6
	body.mesh = cone
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.46, 0.33, 0.85)
	body.material_override = mat
	body.position.y = 0.6
	n.add_child(body)
	var head := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.3
	sp.height = 0.6
	sp.radial_segments = 6
	sp.rings = 3
	head.mesh = sp
	head.position.y = 1.4
	head.material_override = mat
	n.add_child(head)
	var hat := MeshInstance3D.new()
	var hc := CylinderMesh.new()
	hc.top_radius = 0.0
	hc.bottom_radius = 0.38
	hc.height = 0.7
	hc.radial_segments = 6
	hat.mesh = hc
	hat.position.y = 1.85
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.21, 0.33, 0.68)
	hat.material_override = hm
	n.add_child(hat)
	add_child(n)
	return n

func _station(n: String, pos: Vector3, period: float, events: Array) -> void:
	stations[n] = {"pos": pos, "period": period, "events": events, "idx": 0, "last": 0.0}
	if fx == "all":
		var l := Label3D.new()
		l.text = n
		l.position = pos + Vector3(0, 0.1, 5.5)
		l.rotation_degrees.x = -50
		l.font_size = 64
		l.pixel_size = 0.02
		l.modulate = Color(1, 1, 1, 0.8)
		add_child(l)

# ---------------------------------------------------------------- stations

func _station_bolt(pos: Vector3) -> void:
	var w := _wizard(pos + Vector3(-5, 0, 0))
	_wizard_nodes["bolt"] = w
	for z in [-2.0, 0.0, 2.0, 4.0]:
		_enemy(pos + Vector3(5, 0, z))
	var ev := []
	# lanes: [time, z, level]
	for lane in [[0.0, -2.0, 1], [0.12, 0.0, 3], [0.24, 2.0, 5], [0.44, 4.0, 3]]:
		var tm: float = lane[0]
		var z: float = lane[1]
		var lv: int = lane[2]
		ev.append([tm, func():
			var from := Vector2(pos.x - 5.0 + 0.8, pos.z + z)
			vfx.play("bolt_muzzle", Vector3(from.x, 1.0, from.y), {"dir": Vector2(1, 0), "level": lv})
			_bolts.append({"p": from, "d": Vector2(1, 0), "v": 16.0, "lv": lv, "end": pos.x + 5.0 - 0.5, "hostile": false})
		])
	# hostile orbs coming back along a separate lane
	ev.append([0.1, func():
		_bolts.append({"p": Vector2(pos.x + 5.0 - 0.6, pos.z + 5.6), "d": Vector2(-1, 0), "v": 7.0, "lv": 1, "end": pos.x - 5.0, "hostile": true})
	])
	ev.append([0.4, func():
		_bolts.append({"p": Vector2(pos.x + 5.0 - 0.6, pos.z + 5.6), "d": Vector2(-1, 0), "v": 7.0, "lv": 1, "end": pos.x - 5.0, "hostile": true})
	])
	_station("bolt", pos, 1.5, ev)

func _station_orbit(pos: Vector3) -> void:
	var w := _wizard(pos)
	var r := 2.6
	var n := 4
	var shards := []
	var colr := VfxScript.COL_ORBIT
	for k in n:
		var sh: Node3D = vfx.make_orbit_shard(colr, 0.55 * 1.3)
		add_child(sh)
		var tr: Node3D = vfx.make_orbit_trail(r, colr, 1.0, 0.16)
		tr.position = pos + Vector3(0, 1.0, 0)
		add_child(tr)
		shards.append([sh, tr])
	var circle: Node3D = vfx.make_orbit_trail(r, colr, TAU, 0.05, true)
	circle.position = pos + Vector3(0, 1.0, 0)
	add_child(circle)
	for i in 5:
		var a := 0.5 + i * 1.25
		_enemy(pos + Vector3(cos(a), 0, sin(a)) * (r + 0.1))
		_orbit.get_or_add("enemies", []).append(a)
	_orbit["shards"] = shards
	_orbit["pos"] = pos
	_orbit["r"] = r
	_orbit["n"] = n
	_orbit["prev"] = 0.0
	_station("orbit", pos, 100.0, [])

func _station_nova(pos: Vector3) -> void:
	_wizard(pos)
	for i in 14:
		var a := i * 2.4
		var d := 1.5 + fmod(i * 1.37, 3.2)
		_enemy(pos + Vector3(cos(a), 0, sin(a)) * d)
	_station("nova", pos, 1.8, [[0.0, func(): vfx.play("nova_cast", pos, {"radius": 5.0 * (1.0 + 0.12 * (level - 1)), "level": level})]])

func _station_death(pos: Vector3) -> void:
	var list := []
	var cols := [Color(0.58, 0.43, 0.57), Color(0.58, 0.43, 0.57), Color(0.32, 0.28, 0.38), Color(0.52, 0.2, 0.34), Color(0.58, 0.43, 0.57)]
	var ev := []
	for i in 5:
		var e := _enemy(pos + Vector3(-6 + i * 3.0, 0, 0), 1.0 + (0.3 if i == 2 else 0.0))
		list.append(e)
		var p := e.position
		var ii := i
		var col: Color = cols[i]
		ev.append([0.2 + i * 0.1, func():
			e.visible = false
			vfx.play("death_poof", Vector3(p.x, 0.6, p.z), {"color": col, "size": 1.0 + (0.5 if ii == 2 else 0.0)})
			vfx.play("xp_twinkle", Vector3(p.x + 0.4, 0.45, p.z + 1.6), {})
		])
	for i in 3:
		var gem := MeshInstance3D.new()
		var gm := SphereMesh.new()
		gm.radius = 0.2
		gm.height = 0.4
		gm.radial_segments = 4
		gm.rings = 2
		gem.mesh = gm
		var m := StandardMaterial3D.new()
		m.albedo_color = VfxScript.COL_XP
		m.emission_enabled = true
		m.emission = VfxScript.COL_XP * 0.6
		gem.material_override = m
		gem.position = pos + Vector3(-5 + i * 4.0, 0.35, 3.0)
		add_child(gem)
		ev.append([0.0, func(): vfx.play("xp_twinkle", gem.position + Vector3(0, 0.1, 0), {})])
		ev.append([0.9, func(): vfx.play("xp_pickup", gem.position + Vector3(0, 0.3, 0), {})])
	_enemy_nodes["death"] = list
	_station("death", pos, 1.6, ev)

func _station_levelup(pos: Vector3) -> void:
	_wizard(pos)
	_station("levelup", pos, 2.2, [[0.1, func(): vfx.play("level_up", pos, {"level": 1})]])

func _station_dash(pos: Vector3) -> void:
	var w := _wizard(pos + Vector3(-6, 0, 0))
	var trail: Node3D = vfx.make_dash_trail()
	w.add_child(trail)
	trail.set_dir(Vector2(1, 0))
	_dash = {"w": w, "trail": trail, "x0": pos.x - 6, "x1": pos.x + 6}
	_station("dash", pos, 1.6, [[0.1, func():
		trail.set_active(true)
		vfx.play("dash_burst", w.position + Vector3(0, 0.5, 0), {"dir": Vector2(1, 0)})
	], [0.55, func(): trail.set_active(false)]])

# ---------------------------------------------------------------- loop

func _process(delta: float) -> void:
	if stress:
		_stress_tick(delta)
		return
	t += delta
	for n in stations:
		_run_station(stations[n])
	_update_bolts(delta)
	_update_orbit()
	_update_dash()
	if shot != "" and t >= shot_time:
		_save_and_quit()

func _run_station(s: Dictionary) -> void:
	var ct := fmod(t, s.period)
	if ct < s.last: # wrapped
		s.idx = 0
		for e in s.events:
			e.resize(2)
	s.last = ct
	for e in s.events:
		if e.size() == 2 and ct >= e[0]:
			e.append(true)
			e[1].call()
	# station-specific resets
	if s == stations.get("death") and ct < 0.05:
		for e in _enemy_nodes.get("death", []):
			e.visible = true

func _update_bolts(delta: float) -> void:
	var bi := 0
	var oi := 0
	var i := _bolts.size() - 1
	while i >= 0:
		var b: Dictionary = _bolts[i]
		b.p += b.d * b.v * delta
		var done: bool = (b.p.x >= b.end) if b.d.x > 0 else (b.p.x <= b.end)
		if done:
			if b.hostile:
				vfx.play("enemy_orb_burst", Vector3(b.p.x, 0.9, b.p.y), {})
			else:
				vfx.play("bolt_hit", Vector3(b.p.x, 1.0, b.p.y), {"level": b.lv, "color": VfxScript.COL_BOLT})
			_bolts[i] = _bolts[_bolts.size() - 1]
			_bolts.pop_back()
		i -= 1
	for b in _bolts:
		if b.hostile:
			VfxScript.write_bolt(_orb_buf, oi, Vector3(b.p.x, 0.9, b.p.y), b.d, VfxScript.COL_ENEMY, 0.5, 1.0, fmod(oi * 0.37, 1.0))
			oi += 1
		else:
			var lv := VfxScript.bolt_level(b.lv)
			VfxScript.write_bolt(_bolt_buf, bi, Vector3(b.p.x, 1.0, b.p.y), b.d, VfxScript.COL_BOLT, lv.size, lv.intensity, fmod(bi * 0.61, 1.0), lv.tail_mul)
			bi += 1
	_bolt_mmi.multimesh.buffer = _bolt_buf
	_bolt_mmi.multimesh.visible_instance_count = bi
	_orb_mmi.multimesh.buffer = _orb_buf
	_orb_mmi.multimesh.visible_instance_count = oi

func _update_orbit() -> void:
	if _orbit.is_empty():
		return
	var pos: Vector3 = _orbit.pos
	var r: float = _orbit.r
	var n: int = _orbit.n
	var base := t * 3.2
	var k := 0
	for sh in _orbit.shards:
		var a := base + k * TAU / n
		sh[0].position = pos + Vector3(cos(a), 1.0, sin(a)) * Vector3(r, 1, r)
		sh[1].rotation.y = -a
		k += 1
	# hit sparkles when a shard crosses an enemy angle
	for ea in _orbit.enemies:
		for kk in n:
			var a0 := fmod(_orbit.prev + kk * TAU / n, TAU)
			var a1 := fmod(base + kk * TAU / n, TAU)
			var e := fmod(ea, TAU)
			if (a0 <= e and a1 > e) or (a1 < a0 and (e >= a0 or e < a1)):
				vfx.play("orbit_hit", pos + Vector3(cos(e), 1.0, sin(e)) * Vector3(r, 1, r), {"level": level})
	_orbit.prev = base

func _update_dash() -> void:
	if _dash.is_empty():
		return
	var ct := fmod(t, 1.6)
	var p := clampf((ct - 0.1) / 0.4, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - p, 2.0)
	var w: Node3D = _dash.w
	w.position.x = lerpf(_dash.x0, _dash.x1, e) if ct < 1.0 else _dash.x0
	if ct < 0.1:
		w.position.x = _dash.x0

func _save_and_quit() -> void:
	set_process(false)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(shot.get_base_dir())
	img.save_png(shot)
	print("SHOT saved ", shot)
	get_tree().quit()

# ---------------------------------------------------------------- stress

var _st_t := 0.0
var _st_burst_acc := 0.0
var _st_frames := 0
var _st_time := 0.0
var _st_worst := 0.0
var _st_rng := RandomNumberGenerator.new()
var _st_nova_acc := 0.0

func _setup_stress() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_st_rng.seed = 7
	pivot.position = Vector3.ZERO
	cam.position.z = 22
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var c := CapsuleMesh.new()
	c.radius = 0.4
	c.height = 1.3
	mm.mesh = c
	mm.instance_count = 500
	for i in 500:
		var a := _st_rng.randf() * TAU
		var d := 2.0 + _st_rng.randf() * 22.0
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(cos(a) * d, 0.65, sin(a) * d)))
	_stress_enemies = MultiMeshInstance3D.new()
	_stress_enemies.multimesh = mm
	_stress_enemies.material_override = _dummy_mat
	add_child(_stress_enemies)
	_wizard(Vector3.ZERO)
	for i in 200:
		_bolts.append(_stress_bolt(true))

func _stress_bolt(hostile: bool) -> Dictionary:
	var a := _st_rng.randf() * TAU
	var d := Vector2.from_angle(a)
	var p := d * _st_rng.randf_range(1.0, 12.0)
	return {"p": p, "d": d, "v": _st_rng.randf_range(10, 18), "lv": 1 + _st_rng.randi() % 5, "hostile": false, "end": 1e9}

func _stress_tick(delta: float) -> void:
	_st_t += delta
	# 200 bolts + 80 enemy orbs in flight, respawned when they leave
	var bi := 0
	for i in _bolts.size():
		var b: Dictionary = _bolts[i]
		b.p += b.d * b.v * delta
		if b.p.length() > 28.0:
			_bolts[i] = _stress_bolt(false)
			b = _bolts[i]
			b.p = b.d * 1.0
		var lv := VfxScript.bolt_level(b.lv)
		VfxScript.write_bolt(_bolt_buf, bi, Vector3(b.p.x, 1.0, b.p.y), b.d, VfxScript.COL_BOLT, lv.size, lv.intensity, fmod(bi * 0.61, 1.0), lv.tail_mul)
		bi += 1
	_bolt_mmi.multimesh.buffer = _bolt_buf
	_bolt_mmi.multimesh.visible_instance_count = bi
	for i in 80:
		var a := TAU * i / 80.0 + _st_t * 0.3
		var p := Vector2.from_angle(a) * (6.0 + 8.0 * fmod(i * 0.37 + _st_t * 0.2, 1.0))
		VfxScript.write_bolt(_orb_buf, i, Vector3(p.x, 0.9, p.y), Vector2.from_angle(a + 3.0), VfxScript.COL_ENEMY, 0.5, 1.0, fmod(i * 0.37, 1.0))
	_orb_mmi.multimesh.buffer = _orb_buf
	_orb_mmi.multimesh.visible_instance_count = 80
	# 20 bursts/s mixed + a nova per second
	_st_burst_acc += delta * 20.0
	var names := ["bolt_hit", "death_poof", "orbit_hit", "bolt_muzzle", "enemy_orb_burst", "xp_pickup"]
	while _st_burst_acc >= 1.0:
		_st_burst_acc -= 1.0
		var p := Vector3(_st_rng.randf_range(-10, 10), 1.0, _st_rng.randf_range(-6, 8))
		vfx.play(names[_st_rng.randi() % names.size()], p, {"dir": Vector2.from_angle(_st_rng.randf() * TAU)})
	_st_nova_acc += delta
	if _st_nova_acc >= 1.0:
		_st_nova_acc = 0.0
		vfx.play("nova_cast", Vector3(_st_rng.randf_range(-4, 4), 0, _st_rng.randf_range(-3, 3)), {"radius": 5.0})
		vfx.play("level_up", Vector3.ZERO, {})
	# measure after a 2 s warm-up
	if _st_t > 2.0:
		_st_frames += 1
		_st_time += delta
		_st_worst = maxf(_st_worst, delta)
	if _st_t > 8.0:
		print("STRESS fps avg=%.1f  worst_frame_ms=%.1f  active_fx=%d bolts=%d orbs=80 enemies=500" % [_st_frames / _st_time, _st_worst * 1000.0, vfx.active_count(), bi])
		if shot != "":
			set_process(false)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()
