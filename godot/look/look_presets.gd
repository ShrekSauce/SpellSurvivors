class_name LookPresets
extends RefCounted
## Colour-grading presets. Each returns an Environment plus sun/post settings.
## apply(root, name) swaps the arena's WorldEnvironment/sun and adds the post layer.

const POST_SHADER := preload("res://look/look_post.gdshader")

static func names() -> Array:
	return ["current", "grounded", "dusk", "storybook"]

## Returns {env: Environment, sun: Dictionary, post: Dictionary}; env null for "current".
static func make(look: String) -> Dictionary:
	match look:
		"grounded": return _grounded()
		"dusk": return _dusk()
		"storybook": return _storybook()
	return {}

static func _base_env(top: Color, horizon: Color, ground: Color, ambient: float) -> Environment:
	var m := ProceduralSkyMaterial.new()
	m.sky_top_color = top
	m.sky_horizon_color = horizon
	m.ground_horizon_color = horizon.darkened(0.1)
	m.ground_bottom_color = ground
	var sky := Sky.new()
	sky.sky_material = m
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = ambient
	e.ssao_enabled = RenderingServer.get_current_rendering_method() == "forward_plus" # Mobile renderer has no SSAO
	e.ssil_enabled = false
	e.glow_enabled = true
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.adjustment_enabled = true
	return e

static func _grounded() -> Dictionary:
	var e := _base_env(Color(0.22, 0.32, 0.5), Color(0.6, 0.58, 0.58), Color(0.2, 0.2, 0.25), 0.42)
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 0.85
	e.tonemap_white = 6.0
	e.fog_enabled = true
	e.fog_light_color = Color(0.55, 0.55, 0.58)
	e.fog_density = 0.003
	e.fog_sky_affect = 0.2
	e.ssao_radius = 2.0
	e.ssao_intensity = 3.5
	e.ssao_power = 1.8
	e.glow_intensity = 0.6
	e.glow_strength = 1.0
	e.glow_hdr_threshold = 0.9
	e.adjustment_brightness = 0.96
	e.adjustment_contrast = 1.12
	e.adjustment_saturation = 0.92
	return {env = e,
		sun = {rot = Vector3(-52, -35, 0), color = Color(1.0, 0.95, 0.86), energy = 1.15, blur = 1.2},
		post = {vignette = 0.12, grain = 0.0}}

static func _dusk() -> Dictionary:
	var e := _base_env(Color(0.14, 0.17, 0.32), Color(0.78, 0.5, 0.36), Color(0.12, 0.12, 0.2), 0.6)
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 0.95
	e.tonemap_white = 5.0
	e.ambient_light_color = Color(0.5, 0.58, 0.9) # cool shadow fill
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.fog_enabled = true
	e.fog_light_color = Color(0.45, 0.38, 0.42)
	e.fog_density = 0.004
	e.fog_sky_affect = 0.3
	e.ssao_radius = 2.4
	e.ssao_intensity = 3.0
	e.ssao_power = 1.9
	e.glow_intensity = 0.8
	e.glow_hdr_threshold = 0.8
	e.adjustment_brightness = 0.95
	e.adjustment_contrast = 1.15
	e.adjustment_saturation = 1.0
	return {env = e,
		sun = {rot = Vector3(-30, -55, 0), color = Color(1.0, 0.7, 0.42), energy = 2.0, blur = 1.0},
		post = {vignette = 0.3, grain = 0.012,
			shadow_tint = Color(0.42, 0.5, 0.62), highlight_tint = Color(0.56, 0.5, 0.42), tint_strength = 0.6}}

static func _storybook() -> Dictionary:
	var e := _base_env(Color(0.2, 0.22, 0.36), Color(0.62, 0.52, 0.48), Color(0.14, 0.12, 0.18), 0.35)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 0.75
	e.fog_enabled = true
	e.fog_light_color = Color(0.35, 0.32, 0.38)
	e.fog_density = 0.005
	e.fog_sky_affect = 0.3
	e.ssao_radius = 2.2
	e.ssao_intensity = 4.5
	e.ssao_power = 2.0
	e.glow_intensity = 0.5
	e.glow_hdr_threshold = 1.0
	e.adjustment_brightness = 0.95
	e.adjustment_contrast = 1.3
	e.adjustment_saturation = 0.88
	return {env = e,
		sun = {rot = Vector3(-45, -40, 0), color = Color(1.0, 0.9, 0.75), energy = 1.4, blur = 0.4},
		post = {vignette = 0.45, vignette_softness = 0.7, edge_darken = 0.35, grain = 0.045,
			quantize_levels = 7.0, quantize_mix = 0.55,
			shadow_tint = Color(0.45, 0.48, 0.58), highlight_tint = Color(0.56, 0.5, 0.42), tint_strength = 0.5}}

## Swap environment/sun under `root` (an arena or main node) and add the post layer.
static func apply(root: Node, look: String) -> void:
	var p := make(look)
	if p.is_empty():
		return
	var we := _find(root, "WorldEnvironment") as WorldEnvironment
	if we:
		we.environment = p.env
	var sun := _find(root, "DirectionalLight3D") as DirectionalLight3D
	if sun:
		sun.rotation_degrees = p.sun.rot
		sun.light_color = p.sun.color
		sun.light_energy = p.sun.energy
		sun.shadow_blur = p.sun.blur
	var layer := CanvasLayer.new()
	layer.layer = 1 # above 3D, below HUD (HUD layer default 0 would be under it; see README)
	layer.name = "LookPost"
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = POST_SHADER
	for k in p.post:
		mat.set_shader_parameter(k, p.post[k])
	rect.material = mat
	layer.add_child(rect)
	root.add_child(layer)

static func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null
