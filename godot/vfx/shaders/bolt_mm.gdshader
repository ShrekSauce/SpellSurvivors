shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Player bolt for MultiMesh: pointed crystal comet with a forked taper trail (VFX sheet 01).
// Mesh: PlaneMesh 2x2. Per instance:
//  basis Z axis = travel direction (ground plane), origin = world position
//  COLOR.rgb = spell tint (body), COLOR.a = intensity (1 = normal)
//  CUSTOM.x = size (world units, ~0.38), CUSTOM.y = phase (0..1 random), CUSTOM.z = tail multiplier (1)
uniform float tail_len = 4.2;
varying vec2 lp;
varying vec4 vcol;
varying vec4 vcus;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 dir = normalize(MODEL_MATRIX[2].xyz);
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - center);
	vec3 side = normalize(cross(dir, to_cam));
	float s = INSTANCE_CUSTOM.x;
	float tail = tail_len * max(INSTANCE_CUSTOM.z, 0.1);
	float x = VERTEX.x * 1.5;
	float y = mix(-tail, 1.7, VERTEX.z * 0.5 + 0.5);
	lp = vec2(x, y);
	vcol = COLOR;
	vcus = INSTANCE_CUSTOM;
	vec3 wpos = center + dir * y * s + side * x * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wpos, 1.0);
}

float strip(vec2 p, float cx, float w0, float u, float len) {
	// tapering strip centred on x=cx that fades out at u=len
	float w = w0 * (1.0 - smoothstep(0.0, len, u));
	return smoothstep(w, w * 0.15, abs(p.x - cx)) * (1.0 - smoothstep(len * 0.4, len, u));
}

void fragment() {
	vec2 p = lp;
	float tail = tail_len * max(vcus.z, 0.1);
	float ph = vcus.y * 6.2831;
	vec3 tint = vcol.rgb;
	float inten = vcol.a;
	vec3 pale = mix(tint, vec3(1.0), 0.82);
	vec3 deep = tint * vec3(0.42, 0.52, 0.85);
	float u = clamp(-p.y / tail, 0.0, 1.0);
	float behind = step(p.y, 0.1);
	// forked taper: centre strip + two forks that diverge behind the point
	float flick = 0.88 + 0.12 * sin(p.y * 4.0 - TIME * 28.0 + ph);
	float centre = strip(p, 0.0, 0.46, u, 1.0) * behind;
	float fork = (strip(p, 0.34 + 0.55 * u, 0.2, u, 0.8) + strip(p, -0.34 - 0.55 * u, 0.2, u, 0.8)) * behind;
	vec3 col = tint * (centre * 0.85 + fork * 1.0) * flick;
	col += pale * centre * pow(1.0 - u, 4.0) * 0.5;
	float cov = clamp((centre + fork) * 0.0, 0.0, 1.0);
	// soft halo
	float halo = exp(-(p.x * p.x * 1.4 + (p.y - 0.1) * (p.y - 0.1) * 0.5) * 1.4);
	col += tint * halo * 0.22;
	// pointed faceted crystal head
	float k = abs(p.x) / 0.5 + (p.y > 0.0 ? p.y / 1.5 : -p.y / 0.7);
	if (k < 1.0) {
		float facet = (p.x > 0.0 ? 1.0 : 0.0) * 0.5 + (p.y > 0.0 ? 0.5 : 0.0);
		vec3 base = mix(deep, tint, 0.35 + 0.65 * facet);
		float inner = abs(p.x) / 0.22 + (p.y > 0.1 ? (p.y - 0.1) / 0.75 : (0.1 - p.y) / 0.4);
		base = mix(base, pale, step(inner, 1.0));
		float edge = smoothstep(0.78, 1.0, k);
		base = mix(base, tint * 1.15, edge * 0.6);
		col = col * 0.25 + base * 1.15;
		cov = 1.0;
	}
	ALBEDO = col * 0.8 * inten;
	ALPHA = cov;
}
