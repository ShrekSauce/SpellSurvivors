shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Level-up column of light on an open cylinder (radius 1, height 1, origin at the bottom).
uniform float t = 0.0;
uniform vec4 tint : source_color = vec4(0.6, 0.95, 1.0, 1.0);
uniform float intensity = 1.0;
varying float vy;

void vertex() {
	float rise = smoothstep(0.0, 0.18, t);
	float narrow = 1.0 - smoothstep(0.35, 1.0, t) * 0.85;
	VERTEX.xz *= narrow * (0.8 + 0.2 * (1.0 - VERTEX.y));
	VERTEX.y = (VERTEX.y + 0.5) * rise;
	vy = VERTEX.y;
}

void fragment() {
	float y = clamp(vy, 0.0, 1.0);
	float vert = pow(1.0 - y, 0.8) * smoothstep(0.0, 0.04, y);
	float stripes = 0.55 + 0.45 * sin(UV.x * 6.2831 * 4.0 + y * 3.0 - TIME * 3.0);
	float scroll = 0.7 + 0.3 * sin(y * 18.0 - TIME * 14.0);
	float fade = 1.0 - smoothstep(0.45, 1.0, t);
	float core = vert * (0.35 + 0.65 * stripes) * scroll;
	// Saturated mint all the way up; only a thin hint of white at the very base.
	vec3 c = mix(tint.rgb, vec3(0.85, 1.0, 0.95), 0.16 * (1.0 - y) * (1.0 - y));
	ALBEDO = c * c * core * fade * intensity * 0.9;
}
