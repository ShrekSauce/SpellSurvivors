shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Hostile caster orb for MultiMesh (VFX sheet 07): faceted round orange-red body, hot core,
// four dark-red claw brackets that spin and wobble, additive ember halo. Never comet-shaped, never cyan.
//  basis Z axis = travel direction (unused visually), COLOR.rgb = body tint (default #FF5235), COLOR.a = intensity
//  CUSTOM.x = size (~0.3), CUSTOM.y = phase (0..1)
uniform vec3 hot_color : source_color = vec3(1.0, 0.65, 0.31);
uniform vec3 claw_color : source_color = vec3(0.537, 0.176, 0.224);
varying vec2 lp;
varying vec4 vcol;
varying vec4 vcus;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 dir = normalize(MODEL_MATRIX[2].xyz);
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - center);
	vec3 side = normalize(cross(dir, to_cam));
	vec3 up = normalize(cross(side, to_cam));
	float s = INSTANCE_CUSTOM.x;
	vec2 q = VERTEX.xz * 2.0;
	lp = q;
	vcol = COLOR;
	vcus = INSTANCE_CUSTOM;
	vec3 wpos = center + side * q.x * s + up * q.y * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wpos, 1.0);
}

void fragment() {
	vec2 p = lp;
	float ph = vcus.y * 6.2831;
	float t = TIME;
	float r = length(p);
	float a = atan(p.y, p.x);
	vec3 tint = vcol.rgb;
	float inten = vcol.a;
	// wobbling faceted body: 7-sided polygon with breathing radius
	float wob = 1.0 + 0.1 * sin(t * 9.0 + ph) + 0.06 * sin(a * 3.0 + t * 6.0 + ph);
	float sides = 7.0;
	float poly = cos(3.14159 / sides) / cos(mod(a + t * 0.8, 6.2831853 / sides) - 3.14159 / sides);
	float R = 0.78 * wob;
	float d = r / (R * poly);
	vec3 col = vec3(0.0);
	float alpha = 0.0;
	// additive ember halo
	col += hot_color * exp(-max(r - R, 0.0) * 2.8) * 0.4 * step(R * poly, r);
	if (d < 1.0) {
		float facet = floor(mod(a + t * 0.8, 6.2831853) / (6.2831853 / sides));
		float shade = 0.75 + 0.25 * fract(sin(facet * 37.1) * 43758.5);
		vec3 body = mix(tint * 0.95, hot_color, smoothstep(1.0, 0.0, d) * 0.6) * shade;
		body = mix(body, vec3(1.0, 0.93, 0.7), smoothstep(0.35, 0.0, d) * 0.9);
		body = mix(body, claw_color, smoothstep(0.82, 1.0, d) * 0.8);
		col = body * 1.15;
		alpha = 1.0;
	}
	// claw brackets: four curved crescent tips orbiting the body
	float ca = mod(a - t * 2.4 + ph, 1.5708) / 1.5708;   // 0..1 within each quadrant
	float cr = 0.98 + 0.07 * sin(t * 7.0 + ph);
	float arc = smoothstep(0.62, 0.0, ca) * smoothstep(0.0, 0.08, ca);
	float rw = mix(0.17, 0.02, ca);
	float claw = smoothstep(rw, rw * 0.4, abs(r - cr)) * arc;
	if (claw > 0.0) {
		col = mix(col, claw_color * 1.2, claw);
		alpha = max(alpha, claw);
	}
	ALBEDO = col * inten;
	ALPHA = alpha;
}
