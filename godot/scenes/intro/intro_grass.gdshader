shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Tall night grass blades (MultiMesh of 7-vertex tapered strips, height 1 in model space). Sways in the wind,
// dark roots to moon-lit tips, a cold backlit glow on the tips so the foreground blades read against the fog.
uniform float t = 0.0;
uniform float wind = 1.0;
uniform vec3 root_col : source_color = vec3(0.01, 0.035, 0.05);
uniform vec3 tip_col : source_color = vec3(0.22, 0.5, 0.62);
uniform vec3 moon_dir = vec3(0.0, 0.35, -1.0);
varying float v_h;
varying float v_r;

void vertex() {
	float h = clamp(VERTEX.y, 0.0, 1.0);   // (never feed a possibly-negative varying to pow: NaN blooms to black dots)
	vec3 wp = MODEL_MATRIX[3].xyz;
	float ph = wp.x * 0.7 + wp.z * 0.45;
	float sway = sin(t * 1.5 * wind + ph) * 0.1 + sin(t * 2.7 * wind + ph * 1.9) * 0.04;
	float gust = sin(t * 0.6 + wp.z * 0.2) * 0.5 + 0.5;
	VERTEX.x += (sway * wind + gust * 0.06 * wind) * h * h * 1.6;
	VERTEX.z += sin(t * 1.9 * wind + ph * 1.3) * 0.05 * wind * h * h;
	v_h = max(h, 0.0);
	v_r = fract(sin(dot(wp.xz, vec2(12.9898, 78.233))) * 43758.5453);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float back = pow(clamp(dot(-vw, normalize(moon_dir)) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	vec3 base = mix(root_col, tip_col, pow(max(v_h, 0.0001), 1.3) * (0.55 + 0.6 * v_r));
	ALBEDO = base;
	ROUGHNESS = 1.0;
	EMISSION = tip_col * (v_h * v_h) * (0.12 + 0.5 * back) * 0.9;
}
