extends Node3D
## Contact sheet of the big graveyard's props (GraveyardBigProps.catalog()), on the teal graveyard ground under the game's
## look grade. Run: godot --path godot res://tools/graveyard_big_sheet.tscn -- --shot=res://shots/bigmap_grave_props.png [--cols=6 --dist=70 --only=shed]
## Not part of the game (tools/ is excluded from exports).

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var cols := int(args.get("cols", 6))
	var gap := float(args.get("gap", 11.0))
	var solid := OcclusionFade.prop_material(false)
	var solid_ds := OcclusionFade.prop_material(true)
	var glow := StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo = true
	glow.vertex_color_is_srgb = true
	glow.emission_enabled = true
	glow.emission = GraveyardProps.GLOW
	glow.emission_energy_multiplier = 2.4
	var ground := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(400, 400)
	ground.mesh = pl
	var gm := ShaderMaterial.new()
	gm.shader = load("res://scenes/graveyard_ground.gdshader")
	ground.material_override = gm
	add_child(ground)
	var cat := GraveyardBigProps.catalog()
	if args.has("only"):
		cat = cat.filter(func(e): return e[0] == args["only"])
	var rows := int(ceil(float(cat.size()) / cols))
	for i in cat.size():
		var e: Array = cat[i]
		var p := Vector3((i % cols - (cols - 1) * 0.5) * gap, 0, (i / cols - (rows - 1) * 0.5) * gap)
		var mi := MeshInstance3D.new()
		mi.mesh = e[1]
		mi.material_override = solid_ds if e[3] else solid
		mi.position = p
		var sc: float = {"ossuary_pit": 0.3, "island": 0.6, "bell_tower": 0.8}.get(e[0], 1.0)
		mi.scale = Vector3.ONE * sc
		add_child(mi)
		if e[2] != null:
			var g := MeshInstance3D.new()
			g.mesh = e[2]
			g.material_override = glow
			g.position = p
			g.scale = mi.scale
			add_child(g)
		var lb := Label3D.new()
		lb.text = e[0]
		lb.font_size = 56
		lb.pixel_size = 0.012
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.modulate = Color(1, 1, 1, 0.9)
		lb.position = p + Vector3(0, 0.3, gap * 0.45)
		add_child(lb)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#1f3436")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.85)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var cam := Camera3D.new()
	var dist := float(args.get("dist", 0.0))
	if dist <= 0.0:
		dist = maxf(cols, rows) * gap * 1.6
	cam.fov = 30.0
	cam.position = Vector3(0, dist * 0.82, dist * 0.57)
	cam.rotation_degrees = Vector3(-55, 0, 0)
	add_child(cam)
	cam.make_current()
	if args.has("shot"):
		for i in 12:
			await get_tree().process_frame
		var path: String = args["shot"]
		if path.begins_with("res://"):
			path = ProjectSettings.globalize_path(path)
		get_viewport().get_texture().get_image().save_png(path)
		print("saved ", path)
		get_tree().quit()
