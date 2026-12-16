shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Ribbon on an XZ ring (see vfx_meshes.gd ribbon_arc). UV.x = 0 at the head, 1 at the tail end; UV.y = across.
uniform vec4 tint : source_color = vec4(0.8, 0.5, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float fade_pow = 1.6;     // tail falloff
uniform float base_alpha = 0.0;   // constant brightness (faint full circle)
void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float edge = smoothstep(1.0, 0.1, across);
	float inv = clamp(1.0 - UV.x, 0.0001, 1.0);
	float a = pow(inv, fade_pow) * (1.0 - base_alpha) + base_alpha;
	float shimmer = 0.85 + 0.15 * sin(UV.x * 40.0 - TIME * 6.0);
	vec3 c = mix(tint.rgb, vec3(1.0), pow(inv, 6.0) * 0.5);
	ALBEDO = c * edge * a * shimmer * intensity;
}
