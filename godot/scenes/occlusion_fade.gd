class_name OcclusionFade
extends RefCounted
## Camera occlusion handling for map props. The prop shaders (scenes/shaders/prop_fade*.gdshader) dither away
## fragments that stand between the camera and the local wizard. This registers the two global shader parameters
## they read and offers the material factory the park and graveyard maps use.

const FAR := Vector3(0, -1000, 0)   # "off": nothing is within range of a sight line to a point 1 km underground

static var _added := false

static func ensure_globals() -> void:
	if _added:
		return
	_added = true   # (global_shader_parameter_get_list is editor-only, so remember it ourselves)
	RenderingServer.global_shader_parameter_add(&"occ_pos", RenderingServer.GLOBAL_VAR_TYPE_VEC3, FAR)
	RenderingServer.global_shader_parameter_add(&"occ_cam", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)

## The prop material (vertex colour look + occlusion fade). Must be called after ensure_globals().
static func prop_material(double_sided: bool) -> ShaderMaterial:
	ensure_globals()
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/shaders/prop_fade_ds.gdshader" if double_sided else "res://scenes/shaders/prop_fade.gdshader")
	return m

static func set_target(cam_pos: Vector3, player_torso: Vector3) -> void:
	RenderingServer.global_shader_parameter_set(&"occ_cam", cam_pos)
	RenderingServer.global_shader_parameter_set(&"occ_pos", player_torso)

static func clear() -> void:
	if _added:
		RenderingServer.global_shader_parameter_set(&"occ_pos", FAR)
