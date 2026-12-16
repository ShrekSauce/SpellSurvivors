shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A translucent protective bubble: fresnel rim, faint hex shimmer. Warm gold (hostile support), per-instance colour.

uniform float rim_power = 2.2;
uniform float base_alpha = 0.06;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), rim_power);
	float shimmer = 0.5 + 0.5 * sin(wpos.y * 9.0 + wpos.x * 5.0 + TIME * 2.5) * sin(wpos.z * 6.0 - TIME * 1.7);
	ALBEDO = COLOR.rgb * (1.0 + 0.25 * shimmer);
	ALPHA = clamp((base_alpha + fres * 0.75) * COLOR.a, 0.0, 0.85);
}
