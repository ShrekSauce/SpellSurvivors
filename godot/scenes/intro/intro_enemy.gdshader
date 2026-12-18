shader_type spatial;
render_mode cull_back, specular_disabled;
// Enemy silhouettes for the opening cutscene: near-black, lit only by a cold rim that grows as their eyes open.
// Per-instance custom data: x = time the eyes open, y = random.
uniform float t = 0.0;
uniform vec3 center = vec3(0.0);
uniform float blast = 0.0;
uniform vec3 rim_col : source_color = vec3(0.25, 0.42, 1.0);
uniform vec3 moon_dir = vec3(0.0, 0.35, -1.0);   // towards the moon (world space)
uniform float rim_k = 1.5;
varying vec3 v_base;
varying float v_vis;

void vertex() {
	vec4 cu = INSTANCE_CUSTOM;
	v_base = COLOR.rgb;
	v_vis = smoothstep(0.0, 0.9, t - cu.x);
	if (blast > 0.0) {
		vec3 c = MODEL_MATRIX[3].xyz;
		vec3 dir = c - center;
		dir.y = 0.0;
		dir = normalize(dir + vec3(0.001));
		float b = 1.0 - pow(1.0 - clamp(blast, 0.0, 1.0), 3.0);
		float s2 = dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
		vec3 off = dir * b * (10.0 + cu.y * 8.0) + vec3(0.0, b * (2.5 + cu.y * 3.0) * (1.0 - b * 0.4), 0.0);
		off += dir * VERTEX.y * b * 1.2 * s2;   // tops fly further: they tumble away
		VERTEX += transpose(mat3(MODEL_MATRIX)) * off / s2;
	}
}

vec3 srgb_to_lin(vec3 c) {
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	ALBEDO = srgb_to_lin(clamp(v_base, 0.0, 1.0)) * 0.12;
	ROUGHNESS = 1.0;
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float moon = clamp(dot(nw, normalize(moon_dir)) * 0.5 + 0.5, 0.0, 1.0);
	EMISSION = rim_col * fres * (0.2 + 1.1 * moon * moon) * rim_k * v_vis * (1.0 - smoothstep(0.2, 0.8, blast));
}
