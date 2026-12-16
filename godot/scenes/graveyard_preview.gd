extends Node3D
## Standalone Graveyard preview (not wired into the game): loads content/maps/graveyard.tres, the GraveyardMap visuals,
## the real CameraRig and the Grounded look, plus a static wizard and enemy meshes for scale.
## Run: godot --path godot --position -10000,-10000 res://scenes/graveyard_preview.tscn -- --view=play --shot=res://shots/graveyard_play.png
## --view = overview | play | fog | chapel | crypt   --crowd=<n> static enemies around the spawn (FPS test)   --fps  prints FPS then quits
## --debug-map shows the F3 overlay.

const MAP_PATH := "res://content/maps/graveyard.tres"
var _args := {}
var rig: CameraRig
var _wizard: Node3D

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var def := load(MAP_PATH) as MapDef
	Sim.map = MapCollision.for_def(def)
	_build_environment()
	var map := GraveyardMap.new()
	map.name = "GraveyardMap"
	add_child(map)
	rig = CameraRig.new()
	add_child(rig)
	var view: String = _args.get("view", "play")
	_wizard = (load("res://models/wizard_volt.tscn") as PackedScene).instantiate()
	_wizard.position = Vector3(def.spawn.x, 0, def.spawn.y)
	_wizard.rotation_degrees.y = 180.0
	add_child(_wizard)
	_enemies(def, int(_args.get("crowd", 22 if view != "overview" else 0)), view)
	LookPresets.apply(self, "grounded")
	await get_tree().process_frame
	await get_tree().process_frame
	_frame(view, def)
	if _args.has("fps"):
		await _measure()
	elif _args.has("shot"):
		for i in 45:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path: String = _args["shot"]
		if path.begins_with("res://"):
			path = ProjectSettings.globalize_path(path)
		img.save_png(path)
		print("saved ", path)
		get_tree().quit()

func _frame(view: String, def: MapDef) -> void:
	var pos := Vector3(def.spawn.x, 0, def.spawn.y)
	match view:
		"overview":
			rig.enter_overview()
			var we := get_node("WorldEnvironment") as WorldEnvironment
			we.environment.fog_enabled = false   # 175 units up the distance fog would wash the whole map out
			return
		"play":
			pass
		"fog":
			pos = Vector3(-34, 0, 36)
			_wizard.position = Vector3(-30, 0, 36)
			rig.camera.position.z = 17.0
		"chapel":
			pos = Vector3(0, 0, -6)
			rig.camera.position.z = 24.0
			rig.rotation_degrees.x = -42.0
		"crypt":
			pos = Vector3(-19, 0, -40)
			_wizard.position = Vector3(-15, 0, -36)
			rig.camera.position.z = 15.0
		"gate":
			pos = Vector3(0, 0, -45)
			_wizard.position = Vector3(0, 0, -41)
			rig.camera.position.z = 14.0
	rig.global_position = pos

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = Environment.new()
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)

func _enemies(def: MapDef, count: int, view: String) -> void:
	if count <= 0:
		return
	var mat: Material = load("res://models/model_vc.tres")
	var types := ["imp", "ghoul", "brute", "caster", "charger"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var centre := _wizard.position
	if view == "fog":
		centre = Vector3(-30, 0, 36)
	for t in types:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = load("res://models/%s.mesh.res" % t)
		var n := count / types.size()
		mm.instance_count = n
		for i in n:
			var ang := rng.randf() * TAU
			var r := 2.5 + sqrt(rng.randf()) * (7.0 if count < 100 else 24.0)
			var p := Vector2(centre.x, centre.z) + Vector2.from_angle(ang) * r
			if not Sim.map.spawn_ok(p, 0.6):
				p = Vector2(centre.x, centre.z) + Vector2.from_angle(ang) * (r + 1.0)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, ang + PI), Vector3(p.x, 0, p.y)))
			mm.set_instance_color(i, Color(1, 1, 1, 1))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.custom_aabb = AABB(Vector3(-80, -2, -80), Vector3(160, 14, 160))
		add_child(mmi)

func _measure() -> void:
	for i in 90:
		await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	var f0 := Engine.get_frames_drawn()
	while Time.get_ticks_msec() - t0 < 4000:
		await get_tree().process_frame
	var fps := (Engine.get_frames_drawn() - f0) * 1000.0 / (Time.get_ticks_msec() - t0)
	print("FPS view=%s crowd=%s: %.1f" % [_args.get("view", "play"), _args.get("crowd", "default"), fps])
	get_tree().quit()
