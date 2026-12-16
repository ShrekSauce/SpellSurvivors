shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Flat ground ring on a PlaneMesh 2x2 (scale the mesh by the world radius).
// t = life 0..1 (set per frame by the library), grow = fraction of life spent expanding.
uniform float t = 0.0;
uniform float grow = 1.0;
uniform vec4 tint : source_color = vec4(0.5, 0.85, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float thick = 0.1;
uniform float teeth = 0.0;       // 0 clean ring, 1 jagged ice teeth
uniform float teeth_n = 26.0;
uniform float wash = 0.0;        // filled trailing frost wash
uniform float solid = 0.0;       // 0 additive, 1 opaque-ish
uniform float seed = 0.0;
uniform float start_r = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float a = atan(uv.y, uv.x);
	float g = clamp(t / max(grow, 0.001), 0.0, 1.0);
	float e = 1.0 - pow(1.0 - g, 3.0);
	float R = mix(start_r, 0.9, e);
	float tri = abs(fract(a / 6.2831853 * teeth_n + seed) - 0.5) * 2.0;
	float jag = (tri - 0.5) * 2.0 * teeth * 0.07 + (vnoise(vec2(a * 3.0 + seed, t * 4.0)) - 0.5) * teeth * 0.04;
	float Rj = R + jag * (0.4 + e);
	float d = r - Rj;
	float th = thick * (1.0 - 0.55 * t);
	float band = d < 0.0 ? exp(d / th * 2.2) : smoothstep(0.012, 0.0, d);
	float fade = 1.0 - smoothstep(max(grow, 0.0) * 0.55, 1.0, t);
	fade *= smoothstep(0.0, 0.04, t + 0.02);
	// frost wash behind the front with radial streaks
	float w = 0.0;
	if (wash > 0.0 && d < 0.0) {
		float streak = vnoise(vec2(a * 9.0 + seed * 7.0, r * 14.0 - t * 10.0));
		w = smoothstep(0.0, -0.55, d) * (0.35 + 0.65 * streak) * wash;
		w *= 1.0 - smoothstep(0.0, 1.0, r / max(Rj, 0.01)) * 0.0;
	}
	vec3 hot = mix(tint.rgb, vec3(1.0), 0.4);
	vec3 col = hot * band * 1.1 + tint.rgb * w * 0.55 + tint.rgb * band * 0.4;
	float cov = clamp(band * 0.9 + w * 0.6, 0.0, 1.0);
	col *= intensity * fade;
	ALBEDO = col;
	ALPHA = cov * solid * fade;
}
