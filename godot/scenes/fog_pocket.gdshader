shader_type spatial;
// Fog pocket: translucent lavender, drifting, unlit, never writes depth (cheap, ground and units stay visible).
// wisp = false: the flat patch matching the slow zone (world-space noise, steady edge).
// wisp = true : small low quads (UV 0..1) that sway and fade at their rim; instance colour alpha scales opacity.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform bool wisp = false;
uniform vec3 fog_col : source_color = vec3(0.725, 0.690, 0.847); // #B9B0D8
uniform float strength = 0.17;
uniform float drift = 0.05;

varying vec3 wpos;
varying float v_ph;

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
	v_ph = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453) * 6.2831853;
	if (wisp) {
		VERTEX.x += sin(TIME * 0.25 + v_ph) * 0.35;
		VERTEX.z += cos(TIME * 0.2 + v_ph * 1.7) * 0.2;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float a;
	if (wisp) {
		vec2 q = UV * 2.0 - 1.0;
		float d = length(q * vec2(1.0, 1.6));
		float n = vnoise(UV * 3.0 + vec2(TIME * 0.05, v_ph));
		a = smoothstep(1.0, 0.25, d) * (0.5 + 0.7 * n) * COLOR.a;
	} else {
		float t = TIME * drift;
		float n = vnoise(wpos.xz * 0.28 + vec2(t, t * 0.6));
		float n2 = vnoise(wpos.xz * 0.7 - vec2(t * 1.4, 0.0) + 5.0);
		a = strength * (0.72 + 0.4 * n + 0.15 * n2);
	}
	ALBEDO = fog_col;
	ALPHA = clamp(a, 0.0, 0.5);
}
