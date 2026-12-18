extends Node3D
## Staging viewer for the procedural models (NOT wired into the game).
## Run: godot --path godot res://models/model_viewer.tscn -- --shot=res://shots/x.png --view=lineup
## --view = lineup | gameplay | enemies | wizards | <model name> (e.g. imp, wizard_orbit, elite_imp)
## Optional: --yaw=<deg> model yaw (default 150 = 3/4 view facing the camera), --pitch=<deg> camera pitch (default 50),
## --zoom=<factor> multiplies camera distance (use <1 to get closer)
## --dist=<units> absolute camera distance for a single-model view (22 = game camera); --close frames a model tightly

const P4 := ["ghoul", "bloater", "spitter", "splitter_small", "splitter", "burrower", "hexer", "totem", "warden", "brute", "brute_king", "hollow_sexton"]
const P4_X := [-7.2, -5.7, -4.2, -3.0, -2.0, -0.4, 1.4, 3.0, 4.7, 6.8, 9.2, 13.0]
const WIZARDS := ["orbit", "kiln", "rime", "clover", "volt", "dusk"]
const ENEMIES := ["imp", "ghoul", "brute", "caster", "charger", "brute_boss"]
const HEIGHTS := {"wizard_orbit": 1.0, "wizard_kiln": 1.1, "wizard_rime": 1.25, "wizard_clover": 1.0, "wizard_volt": 1.1, "wizard_dusk": 1.3, "imp": 0.65, "ghoul": 0.85, "brute": 1.6, "caster": 1.0, "charger": 0.8, "brute_boss": 2.9, "bloater": 1.0, "spitter": 0.75, "hexer": 1.5, "splitter": 0.8, "splitter_small": 0.45, "warden": 1.9, "burrower": 0.8, "totem": 1.8, "brute_king": 3.6, "hollow_sexton": 4.5}

var _args := {}
var _yaw := 150.0
var _pos := {}      # model name -> world position
var _cam: Camera3D
var _nodes := {}    # name -> Array[Node3D]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_yaw = float(_args.get("yaw", 150.0))
	_build_environment()
	_build_ground()
	_build_lineup()
	if _args.get("view", "") == "p4" or (_args.get("view", "") in P4 and not ENEMIES.has(_args.get("view", ""))):
		_build_p4()
	_build_camera(_args.get("view", "lineup"))
	_solo(_args.get("view", "lineup"))
	if _args.has("strip"):
		# --anim --strip=<png> [--frames=6 --gap=0.13]: tiles N frames (crop of the enemy rows) into one image.
		var n := int(_args.get("frames", 6))
		var gap := float(_args.get("gap", 0.13))
		var tiles: Array[Image] = []
		for i in 6:
			await get_tree().process_frame
		for i in n:
			var im := get_viewport().get_texture().get_image()
			tiles.append(im)
			await get_tree().create_timer(gap).timeout
		var w := tiles[0].get_width()
		var hh := tiles[0].get_height()
		var out := Image.create(w, hh * n, false, tiles[0].get_format())
		for i in n:
			out.blit_rect(tiles[i], Rect2i(0, 0, w, hh), Vector2i(0, hh * i))
		var sp: String = _args["strip"]
		if sp.begins_with("res://"):
			sp = ProjectSettings.globalize_path(sp)
		out.save_png(sp)
		get_tree().quit()
	elif _args.has("shot"):
		for i in 10:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path: String = _args["shot"]
		if path.begins_with("res://"):
			path = ProjectSettings.globalize_path(path)
		img.save_png(path)
		print("saved ", path)
		get_tree().quit()

func _build_lineup() -> void:
	var mat: Material = load("res://models/model_vc.tres")
	var elite_mat: Material = load("res://models/model_vc_elite.tres")
	# Row A (z=+2.2): wizards.
	for i in WIZARDS.size():
		var n: String = "wizard_" + WIZARDS[i]
		var w: Node3D = load("res://models/%s.tscn" % n).instantiate()
		w.position = Vector3(-3.5 + i * 1.4, 0, 2.2)
		w.rotation_degrees.y = _yaw
		add_child(w)
		_pos[n] = w.position
		_reg(n, w)
	# Row B (z=-0.4): normal enemies as MultiMeshInstance3D (same path the game uses).
	var xs := {"imp": -4.0, "ghoul": -2.6, "brute": -0.6, "caster": 1.2, "charger": 2.9, "brute_boss": 5.6}
	for n in ENEMIES:
		var p := Vector3(xs[n], 0, -0.4 if n != "brute_boss" else -1.0)
		_reg(n, _add_enemy(n, p, mat, Color(1, 1, 1, 1)))
		_pos[n] = p
	# Row C (z=-3.2): hit flash + elites (rim material + crown).
	_reg("flash_imp", _add_enemy("imp", Vector3(-4.0, 0, -3.2), mat, Color(1, 1, 1, 0.0)))
	_pos["flash_imp"] = Vector3(-4.0, 0, -3.2)
	_reg("flash_ghoul", _add_enemy("ghoul", Vector3(-2.6, 0, -3.2), mat, Color(1, 1, 1, 0.6)))
	_pos["flash_ghoul"] = Vector3(-2.6, 0, -3.2)
	var ex := -1.0
	for n in ["imp", "ghoul", "caster", "charger"]:
		var p := Vector3(ex, 0, -3.2)
		_reg("elite_" + n, _add_enemy(n, p, elite_mat, Color(1, 1, 1, 1)))
		_reg("elite_" + n, _add_crown(n, p, mat))
		_pos["elite_" + n] = p
		ex += 1.4

func _build_p4() -> void:
	# Phase-4 enemies in one row (z=0) with the existing ghoul and brute for scale; hides the default rows.
	for k in _nodes:
		for nd in _nodes[k]:
			nd.visible = false
	var mat: Material = load("res://models/model_vc.tres")
	for i in P4.size():
		var p := Vector3(P4_X[i], 0, 0)
		if not ENEMIES.has(P4[i]):
			_reg(P4[i], _add_enemy(P4[i], p, mat, Color(1, 1, 1, 1)))
			_pos[P4[i]] = p
			if P4[i] == "hollow_sexton":   # the soul-wisps are separate meshes (EnemyRenderer orbits them): show them at a fixed moment
				var wm := MultiMesh.new()
				wm.transform_format = MultiMesh.TRANSFORM_3D
				wm.use_colors = true
				wm.mesh = load("res://models/hollow_sexton_wisp.mesh.res")
				wm.instance_count = EnemyAnim.SEXTON_WISPS
				var clk := float(_args.get("wclock", 0.9))
				for wk in EnemyAnim.SEXTON_WISPS:
					var wx := EnemyAnim.sexton_wisp(wk, clk)
					wm.set_instance_transform(wk, Transform3D(wx.basis, wx.origin + p))
					wm.set_instance_color(wk, Color.WHITE)
				var wmi := MultiMeshInstance3D.new()
				wmi.multimesh = wm
				wmi.material_override = mat
				add_child(wmi)
				_reg(P4[i], wmi)
		else:
			_add_enemy(P4[i], p, mat, Color(1, 1, 1, 1))

func _add_enemy(n: String, p: Vector3, mat: Material, tint: Color) -> Node3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = load("res://models/%s.mesh.res" % n)
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, deg_to_rad(_yaw)), p))
	mm.set_instance_color(0, tint)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = EnemyAnim.material_for(n, mat) if _args.has("anim") else mat
	add_child(mmi)
	return mmi

func _add_crown(n: String, p: Vector3, mat: Material) -> Node3D:
	var man = JSON.parse_string(FileAccess.get_file_as_string("res://models/manifest.json"))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = load("res://models/elite_crown.mesh.res")
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.IDENTITY, p + Vector3(0, man[n]["crown_y"], 0)))
	mm.set_instance_color(0, Color(1, 1, 1, 1))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	return mmi

func _solo(view: String) -> void:
	# A close-up of one model hides the rest of the lineup.
	if not _nodes.has(view):
		return
	for k in _nodes:
		for nd in _nodes[k]:
			nd.visible = (k == view)

func _reg(key: String, nd: Node3D) -> void:
	if not _nodes.has(key):
		_nodes[key] = []
	_nodes[key].append(nd)

func _build_camera(view: String) -> void:
	# Same rig as scenes/camera_rig.gd: pivot pitched -50 deg, camera `distance` behind it.
	var pivot := Node3D.new()
	pivot.rotation_degrees = Vector3(-float(_args.get("pitch", 50.0)), 0, 0)
	add_child(pivot)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.current = true
	pivot.add_child(_cam)
	var target := Vector3(0.6, 0.4, 0.0)
	var dist := 13.5
	match view:
		"lineup":
			target = Vector3(0.7, 0.3, -0.9)
			dist = 10.5
		"gameplay":
			# Game camera distance (22): everything small, as seen while playing.
			target = Vector3(0.6, 0, -0.6)
			dist = 22.0
		"p4":
			target = Vector3(2.0, 0.9, 0.0)
			dist = 17.0
		"wizards":
			target = Vector3(0.0, 0.5, 2.2)
			dist = 6.4
		"enemies":
			target = Vector3(0.6, 0.5, -0.4)
			dist = 11.0
		"elites":
			target = Vector3(0.3, 0.4, -3.2)
			dist = 7.5
		_:
			if _pos.has(view):
				var h: float = HEIGHTS.get(view.trim_prefix("elite_").trim_prefix("flash_"), 1.0)
				target = _pos[view] + Vector3(0, h * 0.45, 0)
				dist = clampf(h * 3.2 + 1.5, 3.0, 12.0) if not view.begins_with("wizard_") else 3.6
				if _args.has("close"):
					target = _pos[view] + Vector3(0, h * 0.5, 0)
					dist = h * 1.9 * float(_args["close"])
				if _args.has("dist"):
					dist = float(_args["dist"])
	pivot.position = target
	_cam.position = Vector3(0, 0, dist * float(_args.get("zoom", 1.0)))

func _build_environment() -> void:
	# Neutral, slightly warm daylight (between the washed original viewer lighting and the moody
	# look/look_presets.gd "grounded" grade) so baked palette colours read close to the model sheets.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.4, 0.5, 0.7)
	sky_mat.sky_horizon_color = Color(0.6, 0.58, 0.58)
	sky_mat.ground_horizon_color = Color(0.6, 0.58, 0.58).darkened(0.1)
	sky_mat.ground_bottom_color = Color(0.2, 0.2, 0.25)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.9
	env.fog_enabled = not _args.has("nofog")
	env.fog_light_color = Color(0.55, 0.55, 0.58)
	env.fog_density = 0.003
	env.fog_sky_affect = 0.2
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 2.0
	env.ssao_power = 1.8
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 0.9
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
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
