shader_type spatial;
// Shallow park water: flat jade teal, faceted tint, sparse broken-arc ripples (sheet 05).
// The pale mint shoreline is a separate wider polygon drawn just underneath this one.
render_mode cull_disabled, specular_schlick_ggx;

uniform vec3 deep_col : source_color = vec3(0.314, 0.722, 0.718);
uniform vec3 ripple_col : source_color = vec3(0.784, 0.933, 0.89);
uniform float ripple_strength = 0.3;
uniform float flow = 0.12;

varying vec3 wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x),
			mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Faceted tint: skewed triangle grid, like low-poly water.
	vec2 g = wpos.xz / 2.4;
	vec2 gi = floor(g);
	vec2 gf = fract(g);
	float tri = step(1.0, gf.x + gf.y);
	float facet = hash21(gi + tri * vec2(17.3, 5.1));
	vec3 col = deep_col * (0.95 + 0.1 * facet);
	// Ripples: thin contour lines of slow noise, broken up by a second mask.
	float t = TIME * flow;
	float n = vnoise(wpos.xz * 0.33 + vec2(t, t * 0.6));
	float ring = abs(fract(n * 5.0) - 0.5);
	float line = smoothstep(0.05, 0.0, ring);
	float mask = smoothstep(0.6, 0.78, vnoise(wpos.xz * 0.17 - vec2(t * 0.7, -t * 0.3) + 7.0));
	col = mix(col, ripple_col, line * mask * ripple_strength);
	ALBEDO = col;
	ROUGHNESS = 0.4;
	SPECULAR = 0.45;
}
