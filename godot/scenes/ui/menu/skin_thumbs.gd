class_name SkinThumbs
extends Node
## Small portrait of every wizard skin for the Wardrobe grid. One offscreen SubViewport renders each model once
## (default skins included) into an ImageTexture; the textures live in a static cache for the whole session, so the
## 24 renders happen the first time the Wardrobe opens and never again. Headless runs (no renderer) get no textures.
## Locked skins are drawn as silhouettes by the tile (a near-black modulate over the transparent portrait).

signal rendered(wizard_id: String, skin_id: String)

const SIZE := 192

static var cache: Dictionary = {}   # "wizard/skin" -> Texture2D

var _vp: SubViewport
var _spin: Node3D
var _busy := false

static func key(wizard_id: String, skin_id: String) -> String:
	return "%s/%s" % [wizard_id, skin_id]

static func texture(wizard_id: String, skin_id: String) -> Texture2D:
	return cache.get(key(wizard_id, skin_id))

func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.85)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.1
	_vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 150, 0)
	rim.light_color = Color(0.7, 0.85, 1.0)
	rim.light_energy = 0.5
	_vp.add_child(rim)
	_spin = Node3D.new()
	_spin.rotation.y = PI + 0.6   # 3/4 view facing the camera, like the wizard cards
	_vp.add_child(_spin)
	var cam := Camera3D.new()
	cam.fov = 30.0
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.62, 3.0), Vector3(0, 0.55, 0))

## Renders every missing portrait (one per frame or two). Safe to call again while it runs.
func fill() -> void:
	if _busy or DisplayServer.get_name() == "headless":
		return
	_busy = true
	for w in WizardDef.all():
		var ids: Array = [SkinDefs.DEFAULT]
		for s in SkinDefs.for_wizard(w.id):
			ids.append(s.id)
		for sid in ids:
			if cache.has(key(w.id, sid)):
				continue
			await _render(w.id, sid)
			if not is_inside_tree():
				return
	_busy = false

func _render(wizard_id: String, skin_id: String) -> void:
	var model := SkinDefs.scene_for(wizard_id, skin_id).instantiate() as Node3D
	_spin.add_child(model)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if is_inside_tree():
		var img := _vp.get_texture().get_image()
		if img != null and not img.is_empty():
			cache[key(wizard_id, skin_id)] = ImageTexture.create_from_image(img)
			rendered.emit(wizard_id, skin_id)
	model.queue_free()
