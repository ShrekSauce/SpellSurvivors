shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A pair of glowing eyes per enemy (two billboard dots in one mesh). Per-instance custom data: x = time the eyes
// open, y = random. The instance basis' -Z is the enemy's facing: eyes only show to a camera in front of them.
uniform float t = 0.0;
uniform vec3 center = vec3(0.0);
uniform float bt = -1.0;           // seconds since the staff fired (negative before)
// The blast front is a fast ring: radius F(t) = 30.6 * (1 - (1 - t / 0.42)^3); this is its inverse (when it reaches distance d).
float hit_time(float d) {
	float x = clamp(1.0 - d / 30.6, 0.0, 1.0);
	return 0.42 * (1.0 - pow(x, 1.0 / 3.0));
}
uniform float energy = 3.0;
uniform vec3 col : source_color = vec3(1.0, 0.04, 0.02);
uniform float dist_fade = 0.03;
uniform float hide = 0.0;          // 1 = no eyes at all (after the blast)
varying float v_a;
varying float v_core;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float sz = length(MODEL_MATRIX[0].xyz);
	vec4 cu = INSTANCE_CUSTOM;
	vec3 fwd = -normalize(MODEL_MATRIX[2].xyz);
	vec3 dir = c - center;
	dir.y = 0.0;
	float dd = length(dir);
	dir /= max(dd, 0.01);
	float lt = bt > 0.0 ? max(bt - hit_time(dd), 0.0) : 0.0;   // time since the wave front passed (matches the bodies)
	float push = (1.0 - exp(-lt * 5.0)) * (7.0 + cu.y * 6.0);
	c += dir * push + vec3(0.0, max(0.0, (4.0 + cu.y * 3.0) * lt - 7.0 * lt * lt) + 0.0, 0.0);
	float on = t - cu.x;
	float a = smoothstep(0.0, 0.05, on);
	a *= on < 0.45 ? 0.45 + 0.55 * step(0.0, sin(on * 70.0 + cu.y * 40.0)) : 1.0;
	// a slow blink every few seconds
	float bp = fract(t / (3.2 + cu.y * 3.0) + cu.y * 7.0);
	a *= 1.0 - smoothstep(0.0, 0.02, bp) * (1.0 - smoothstep(0.02, 0.06, bp)) * step(0.5, fract(cu.y * 13.0));
	vec3 vdir = CAMERA_POSITION_WORLD - c;
	float d = length(vdir);
	a *= smoothstep(-0.15, 0.5, dot(fwd, vdir / max(d, 0.01)));
	a *= exp(-d * dist_fade) * (1.0 - hide) * (1.0 - smoothstep(0.0, 0.07, lt));   // the eyes snuff out as the wave hits
	v_a = a;
	v_core = 1.0;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	float s = sz * (1.1 + 0.5 * smoothstep(0.0, 0.3, on)) * (1.0 + d * 0.02);   // far eyes stay readable
	vec3 w = c + (right * VERTEX.x + up * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float g = pow(max(1.0 - d, 0.0), 2.2) * 0.8 + smoothstep(0.3, 0.0, d) * 1.2;
	vec3 hot = mix(col, vec3(1.0, 0.45, 0.2), smoothstep(0.3, 0.0, d));
	ALBEDO = hot * energy * g * v_a;
	ALPHA = 1.0;
}
