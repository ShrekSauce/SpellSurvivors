class_name GraphicsPreset
extends RefCounted
## Graphics quality: HIGH (desktop default) or LOW (Android default; settings: Graphics). Only rendering cost changes,
## never the sim: enemy counts, spawns and damage are identical. LOW = 0.75x 3D render scale (FSR1 on Forward+, bilinear on Mobile), no MSAA / SSAO / glow,
## one 2048 shadow cascade, ~60% VFX particles, thinner grass, 12 instead of 25 damage numbers, 60 fps cap.

const VFX_FACTOR := 0.6
const GRASS_KEEP := 2   # LOW keeps every 2nd tuft / flower

static func low() -> bool:
	return GameSettings.graphics_low

## Viewport scaling, shadow atlas and the fps cap. Safe to call again whenever the setting changes.
static func apply(vp: Viewport) -> void:
	if low():
		# FSR1 exists only in Forward+; the Mobile renderer (phones) gets plain bilinear upscaling
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if RenderingServer.get_current_rendering_method() == "forward_plus" \
			else Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 0.75
		vp.msaa_3d = Viewport.MSAA_DISABLED
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 1.0
		vp.msaa_3d = int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 2))
		RenderingServer.directional_shadow_atlas_set_size(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096)), true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	var cap := low() or TouchMode.is_phone()
	Engine.max_fps = 60 if cap and not "--uncapped" in OS.get_cmdline_user_args() else 0

## Post-look tweaks on the arena's Environment. SSAO only exists in Forward+ (the Mobile renderer warns and ignores it).
static func tune_env(env: Environment) -> void:
	if env == null:
		return
	if low() or RenderingServer.get_current_rendering_method() != "forward_plus":
		env.ssao_enabled = false
	if low():
		env.glow_enabled = false

static func tune_sun(sun: DirectionalLight3D) -> void:
	if sun == null:
		return
	if low():
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 55.0
		sun.shadow_blur = minf(sun.shadow_blur, 1.0)
	else:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS

static func vfx_amount(n: int) -> int:
	return maxi(1, roundi(n * VFX_FACTOR)) if low() else n

static func damage_pool() -> int:
	return 12 if low() else 25
