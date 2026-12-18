shader_type spatial;
render_mode cull_back, specular_disabled;
// Enemy silhouettes for the opening cutscene: near-black, lit only by a cold rim that grows as their eyes open.
// Per-instance custom data: x = time the eyes open, y = random.
uniform float t = 0.0;
uniform vec3 center = vec3(0.0);
uniform float bt = -1.0;           // seconds since the staff fired (negative before)
// The blast front is a fast ring: radius F(t) = 30.6 * (1 - (1 - t / 0.42)^3); this is its inverse (when it reaches distance d).
float hit_time(float d) {
	float x = clamp(1.0 - d / 30.6, 0.0, 1.0);
	return 0.42 * (1.0 - pow(x, 1.0 / 3.0));
}
uniform vec3 rim_col : source_color = vec3(0.25, 0.42, 1.0);
uniform vec3 moon_dir = vec3(0.0, 0.35, -1.0);   // towards the moon (world space)
uniform float rim_k = 1.5;
varying vec3 v_base;
varying float v_vis;

void vertex() {
	vec4 cu = INSTANCE_CUSTOM;
	v_base = COLOR.rgb;
	v_vis = smoothstep(0.0, 0.9, t - cu.x);
	if (bt > 0.0) {
		vec3 c = MODEL_MATRIX[3].xyz;
		vec3 dir = c - center;
		dir.y = 0.0;
		float dd = length(dir);
		dir = dir / max(dd, 0.01);
		float lt = bt - hit_time(dd);          // time since the wave front passed this body
		if (lt > 0.0) {
			float s2 = dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
			mat3 to_model = transpose(mat3(MODEL_MATRIX));
			// tumble: the body tips over away from the blast around its middle
			vec3 am = normalize(to_model * normalize(cross(vec3(0.0, 1.0, 0.0), dir) + vec3(0.0001)));
			float ang = lt * (5.0 + cu.y * 5.0);
			float cs = cos(ang);
			float sn = sin(ang);
			vec3 v = VERTEX - vec3(0.0, 0.5, 0.0);
			v = v * cs + cross(am, v) * sn + am * dot(am, v) * (1.0 - cs);
			VERTEX = v + vec3(0.0, 0.5, 0.0);
			// thrown: a fast shove outwards and a hop that falls back
			float push = (1.0 - exp(-lt * 5.0)) * (7.0 + cu.y * 6.0);
			float hop = max(0.0, (4.0 + cu.y * 3.0) * lt - 7.0 * lt * lt);
			vec3 off = dir * push + vec3(0.0, hop, 0.0);
			VERTEX += to_model * off / s2;
		}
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
	EMISSION = rim_col * fres * (0.2 + 1.1 * moon * moon) * rim_k * v_vis * (1.0 - smoothstep(0.1, 0.45, bt));
}
