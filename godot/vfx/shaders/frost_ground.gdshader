shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Brief crystalline frost tint on the ground (PlaneMesh 2x2 scaled by radius). Uncovered as the nova front passes.
uniform float t = 0.0;
uniform float grow = 0.6;
uniform vec4 tint : source_color = vec4(0.6, 0.9, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float seed = 0.0;

vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float g = clamp(t / max(grow, 0.001), 0.0, 1.0);
	float e = 1.0 - pow(1.0 - g, 3.0);
	float R = 0.9 * e;
	float edge_noise = (vnoise(uv * 9.0 + seed) - 0.5) * 0.12;
	float mask = smoothstep(R + edge_noise, R + edge_noise - 0.05, r);
	// voronoi cells
	vec2 q = uv * 4.5 + seed;
	vec2 ip = floor(q), fp = fract(q);
	float f1 = 8.0, f2 = 8.0; vec2 id = vec2(0.0);
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 b = vec2(float(i), float(j));
		vec2 c = h2(ip + b);
		float dd = length(b + c - fp);
		if (dd < f1) { f2 = f1; f1 = dd; id = ip + b; } else if (dd < f2) { f2 = dd; }
	}
	float line = smoothstep(0.06, 0.0, f2 - f1);
	float cell = hash(id);
	mask *= smoothstep(0.08, 0.4, r);   // keep the centre clear
	float life = 1.0 - smoothstep(0.15, 0.75, t);
	// Frosted blue ground (sheet 03 "frost scuff"): a translucent #447ACE-ish tint darkening the grass,
	// with faint ice cracks, NOT a pale additive wash. premul alpha: ALBEDO = colour * ALPHA.
	vec3 base = vec3(0.058, 0.195, 0.62);          // #447ACE in linear
	float rim = smoothstep(R - 0.25, R, r) * mask;
	float cov = mask * (0.6 + 0.4 * cell);
	float a = cov * 0.08 * life * min(intensity, 1.3);
	vec3 col = base * a + tint.rgb * tint.rgb * (line * mask * 0.09 + rim * 0.08) * life;
	ALBEDO = col;
	ALPHA = a;
}
