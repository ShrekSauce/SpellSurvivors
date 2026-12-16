shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Burning ground pool on a PlaneMesh 2x2 (scale the mesh by the world radius). t = life 0..1.
// A flat scorched-orange disc with flickering flame licks; fades in fast and out over the last third.
uniform float t = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.5, 0.12, 1.0);
uniform float intensity = 1.0;
uniform float warm = 1.0; // 1 = flames (orange shading); 0 = the tint only (mist, frost fields)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float ang = atan(uv.y, uv.x);
	// ragged rim: slow wobble plus flame tongues that lick outward and flicker
	float wob = vnoise(vec2(ang * 2.2, TIME * 1.3)) - 0.5;
	float tongues = vnoise(vec2(ang * 5.0, -TIME * 3.0)) - 0.5;
	float R = 0.8 + wob * 0.18 + tongues * 0.16;
	float mask = smoothstep(R, R - 0.14, r);
	float life = smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.65, 1.0, t));
	float flame = clamp(vnoise(uv * 3.2 + vec2(TIME * 0.6, -TIME * 2.2)) * 1.25
		+ vnoise(uv * 6.0 + vec2(-TIME, -TIME * 3.0)) * 0.5 - 0.2, 0.0, 1.0);
	float core = 1.0 - smoothstep(0.0, 0.75, r);
	float a = mask * (0.62 + 0.3 * flame) * life;
	a *= mix(0.22, 1.0, warm);   // cold zones (mist / frost / ice fields) are a faint tint, not an opaque disc: the battlefield stays readable
	vec3 deep = tint.rgb * mix(vec3(0.75), vec3(0.9, 0.38, 0.1), warm);
	vec3 hot = mix(tint.rgb, mix(vec3(1.0), vec3(1.0, 0.85, 0.35), warm), 0.7);
	vec3 col = mix(deep, hot, clamp(flame * core * 1.6, 0.0, 1.0));
	float edge = smoothstep(R - 0.3, R - 0.05, r) * mask;
	col = mix(col, tint.rgb * mix(vec3(1.0), vec3(1.0, 0.25, 0.05), warm), edge * 0.5);
	ALBEDO = col * a * intensity * 1.1;
	ALPHA = a;
}
