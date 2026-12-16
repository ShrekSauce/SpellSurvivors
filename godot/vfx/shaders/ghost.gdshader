shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Afterimage silhouette: bright fresnel rim, translucent fill. Particle COLOR fades it.
uniform float rim_power = 1.6;
uniform float fill = 0.35;
void fragment() {
	float f = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), rim_power);
	ALBEDO = COLOR.rgb * (fill + f * 1.3) * COLOR.a;
}
