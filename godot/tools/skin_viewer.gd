extends Node3D
## Renders the wizard skins built by tools/build_models_skins.gd (NOT part of the game, tools/* is export-excluded).
## Run (rendered, off-screen):
##   godot --path godot --position -10000,-10000 --audio-driver Dummy --resolution 1280x720 res://tools/skin_viewer.tscn -- --wizard=orbit
## Writes res://shots/skins/<wizard>_<slug>.png for each skin (front 3/4 | back 3/4 | in-game size next to the base wizard)
## and res://shots/skins/sheet_<wizard>.png (base + the 3 skins). Options: --wizard=all|<name>  --skin=<slug> (only that one)
## It also builds a WizardAnim on every skin scene and checks the detected wizard kind, then runs a few frames of every
## animation state to catch missing-part errors.

const SKINS := {
	"orbit": ["librarian", "stargazer", "clockmaker"],
	"kiln": ["blacksmith", "volcano_heart", "birthday_candle"],
	"rime": ["snowed_in", "glacier_king", "hot_cocoa"],
	"clover": ["gardener", "mushroom_cap", "scarecrow"],
	"volt": ["courier", "thundercloud", "tin_rod"],
	"dusk": ["night_owl", "eclipse", "sleepwalker"],
}
const OUT := "res://shots/skins/"
const CLOSE_CROP := Rect2i(400, 0, 480, 720)

var _args := {}
var _cam: Camera3D
var _pivot: Node3D
var _subject := Node3D.new()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_build_environment()
	_build_ground()
	_build_camera()
	add_child(_subject)
	var which: String = _args.get("wizard", "all")
	for w in SKINS:
		if which == "all" or which == w:
			await _do_wizard(w)
	get_tree().quit()

func _scene(name: String) -> Node3D:
	return (load("res://models/%s.tscn" % name) as PackedScene).instantiate()

func _clear() -> void:
	for c in _subject.get_children():
		c.queue_free()
		_subject.remove_child(c)

func _shot() -> Image:
	for i in 4:
		await get_tree().process_frame
	var im := get_viewport().get_texture().get_image()
	if im.get_size() != Vector2i(1280, 720):
		im.resize(1280, 720, Image.INTERPOLATE_LANCZOS)   # the window may not honour --resolution
	return im

## One model, close up. yaw 150 = 3/4 front, -30 = 3/4 back.
func _close(scene: String, yaw: float) -> Image:
	_clear()
	var w := _scene(scene)
	w.rotation_degrees.y = yaw
	_subject.add_child(w)
	_pivot.position = Vector3(0, 0.62, 0)
	_cam.position = Vector3(0, 0, 3.2)
	var im: Image = await _shot()
	if _args.has("raw"):
		im.save_png(ProjectSettings.globalize_path(OUT + "_raw.png"))
		print("viewport ", im.get_size())
	return im.get_region(CLOSE_CROP)

## Skin (left) and base (right) at the game camera distance, upscaled 3x nearest.
func _game(scene: String, base: String) -> Image:
	_clear()
	var a := _scene(scene)
	a.position = Vector3(-0.42, 0, 0)
	a.rotation_degrees.y = 150
	var b := _scene(base)
	b.position = Vector3(0.42, 0, 0)
	b.rotation_degrees.y = 150
	_subject.add_child(a)
	_subject.add_child(b)
	_pivot.position = Vector3(0, 0.35, 0)
	_cam.position = Vector3(0, 0, 22.0)
	var im: Image = await _shot()
	var c := Vector2i(im.get_width() / 2, im.get_height() / 2)
	var crop := im.get_region(Rect2i(c.x - 60, c.y - 48, 120, 70))
	crop.resize(120 * 3, 70 * 3, Image.INTERPOLATE_NEAREST)
	return crop

func _do_wizard(w: String) -> void:
	var base := "wizard_" + w
	var ids := []
	var fronts := {}
	var backs := {}
	var games := {}
	var order := [base]
	for slug in SKINS[w]:
		if _args.has("skin") and _args["skin"] != slug:
			continue
		order.append("skin_%s_%s" % [w, slug])
	for sc in order:
		fronts[sc] = await _close(sc, 150.0)
		backs[sc] = await _close(sc, -30.0)
		games[sc] = await _game(sc, base)
		_check(sc, w)
	# per-skin images
	for sc in order:
		if sc == base:
			continue
		var id: String = sc.trim_prefix("skin_")
		var im: Image = await _compose([sc], fronts, backs, games, 0)
		im.save_png(ProjectSettings.globalize_path(OUT + id + ".png"))
		print("saved ", id)
	if not _args.has("skin"):
		var im: Image = await _compose(order, fronts, backs, games, 1)
		im.save_png(ProjectSettings.globalize_path(OUT + "sheet_" + w + ".png"))
		print("saved sheet_", w)

## Lays the captured images out with labels in an offscreen SubViewport and returns the result.
## mode 0: one skin as a row (front | back | game size).  mode 1: contact sheet, one column per model.
func _compose(models: Array, fronts: Dictionary, backs: Dictionary, games: Dictionary, mode: int) -> Image:
	var sv := SubViewport.new()
	var cw := 360
	var ch := 540
	if mode == 0:
		sv.size = Vector2i(cw * 3, ch + 40)
	else:
		sv.size = Vector2i(cw * models.size(), 40 + ch + 210 + ch)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)
	var bg := ColorRect.new()
	bg.color = Color(0.17, 0.2, 0.27)
	bg.size = Vector2(sv.size)
	sv.add_child(bg)
	var tr := func(im: Image, pos: Vector2, size: Vector2) -> void:
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # must be set before the texture, or the min size wins
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.texture = ImageTexture.create_from_image(im)
		t.position = pos
		t.size = size
		sv.add_child(t)
	var lab := func(text: String, pos: Vector2) -> void:
		var l := Label.new()
		l.text = text
		l.position = pos
		l.add_theme_font_size_override("font_size", 22)
		l.add_theme_color_override("font_color", Color.WHITE)
		sv.add_child(l)
	if mode == 0:
		var m: String = models[0]
		lab.call(m.trim_prefix("skin_") + "  -  front 3/4", Vector2(8, 6))
		lab.call("back 3/4", Vector2(cw + 8, 6))
		lab.call("in-game size (skin | base), x3", Vector2(cw * 2 + 8, 6))
		tr.call(fronts[m], Vector2(0, 40), Vector2(cw, ch))
		tr.call(backs[m], Vector2(cw, 40), Vector2(cw, ch))
		tr.call(games[m], Vector2(cw * 2, 40 + 120), Vector2(cw, 210))
	else:
		for i in models.size():
			var m: String = models[i]
			lab.call(m.trim_prefix("skin_").trim_prefix("wizard_") if i > 0 else "BASE", Vector2(i * cw + 8, 6))
			tr.call(fronts[m], Vector2(i * cw, 40), Vector2(cw, ch))
			tr.call(games[m], Vector2(i * cw, 40 + ch), Vector2(cw, 210))
			tr.call(backs[m], Vector2(i * cw, 40 + ch + 210), Vector2(cw, ch))
	for i in 4:
		await get_tree().process_frame
	var im := sv.get_texture().get_image()
	sv.queue_free()
	return im

## Compatibility check against scenes/wizard_anim.gd (same part names, kind detection, no errors while animating).
func _check(scene: String, w: String) -> void:
	var node := _scene(scene)
	add_child(node)
	var anim := WizardAnim.new(node)
	var kind: String = anim._kind
	var parts := PackedStringArray()
	for n in anim._parts:
		parts.append(n)
	var base := _scene("wizard_" + w)
	var missing := PackedStringArray()
	for c in base.get_children():
		if node.get_node_or_null("AnimPivot/" + String(c.name)) == null:
			missing.append(String(c.name))
	print("check %s: kind=%s (want %s) missing=%s parts=%s" % [scene, kind, w, missing, parts])
	anim.update(0.016, 1.0, 4.0)
	anim.play_cast(Vector2(1, 0))
	for i in 10:
		anim.update(0.016, 1.0, 4.0)
	anim.play_dash()
	anim.update(0.016)
	anim.end_dash()
	anim.play_hurt(Vector2(0, 1))
	anim.play_levelup()
	for i in 30:
		anim.update(0.033)
	anim.play_death()
	for i in 40:
		anim.update(0.033)
	node.queue_free()
	base.free()

func _build_camera() -> void:
	_pivot = Node3D.new()
	_pivot.rotation_degrees = Vector3(-50, 0, 0)
	add_child(_pivot)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.current = true
	_pivot.add_child(_cam)

func _build_environment() -> void:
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
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 2.0
	env.ssao_power = 1.8
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 0.9
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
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
