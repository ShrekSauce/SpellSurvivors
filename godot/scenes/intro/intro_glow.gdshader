shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Additive billboard sprites for the opening cutscene (scenes/intro/). Works on Forward+ and Mobile (no glow needed):
// it is the fake bloom for the staff crystal and the moon, and also all the little light particles.
//   shape 0 soft glow, 1 moon disc + halo, 2 hard star
//   mode  0 static sprite, 1 drift (fireflies / dust motes), 2 suck-in towards `target` (the charge)
// Per-instance custom data: x phase, y size multiplier, z drift radius / spiral delay, w charge threshold.
uniform vec4 tint : source_color = vec4(1.0);
uniform float energy = 1.0;
uniform int shape = 0;
uniform int mode = 0;
uniform float t = 0.0;
uniform float k = 1.0;
uniform vec3 target = vec3(0.0);
uniform float blink = 0.0;   // mode 1: how much the points pulse (fireflies 1, dust 0.15)
varying float v_a;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float sz = length(MODEL_MATRIX[0].xyz);
	vec4 cu = INSTANCE_CUSTOM;
	v_a = 1.0;
	if (mode == 1) {
		float ph = cu.x * 6.2831853;
		c += vec3(sin(t * 0.35 + ph) * 0.7 + sin(t * 0.9 + ph * 3.0) * 0.25,
			sin(t * 0.5 + ph * 2.0) * 0.4, cos(t * 0.3 + ph * 1.7) * 0.7) * cu.z;
		float pulse = 0.5 + 0.5 * sin(t * (1.2 + cu.y) + ph * 5.0);
		v_a = mix(1.0, pulse * pulse, blink);
	} else if (mode == 2) {
		float u = fract(t * (0.75 + 0.5 * fract(cu.x * 7.0)) + cu.x);
		float r = pow(1.0 - u, 1.6);
		vec3 o = c;
		float ang = (1.0 - r) * 3.2 * (cu.z - 0.5);
		float cs = cos(ang), sn = sin(ang);
		o = vec3(o.x * cs - o.z * sn, o.y, o.x * sn + o.z * cs);
		c = target + o * r;
		v_a = k * step(cu.w, k) * smoothstep(0.0, 0.1, u) * (1.0 - smoothstep(0.8, 1.0, u));
		sz *= mix(1.0, 0.35, u);
	}
	sz *= cu.y;
	if (cu.y == 0.0) {   // MultiMesh without custom data (single sprites)
		sz = length(MODEL_MATRIX[0].xyz);
	}
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 w = c + (right * VERTEX.x + up * VERTEX.y) * sz;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float g;
	if (shape == 1) {
		float disc = smoothstep(0.30, 0.285, d);
		float halo = exp(-max(d - 0.28, 0.0) * 7.0) * 0.55 + exp(-d * 2.2) * 0.18;
		g = disc * 1.4 + halo;
		g *= 1.0 - smoothstep(0.85, 1.0, d);
		float crater = smoothstep(0.08, 0.0, length(p - vec2(-0.08, 0.06))) * 0.14 + smoothstep(0.06, 0.0, length(p - vec2(0.1, -0.09))) * 0.1;
		g -= crater * disc;
	} else if (shape == 2) {
		g = pow(max(1.0 - d, 0.0), 4.0);
	} else {
		g = pow(max(1.0 - d, 0.0), 2.6) + smoothstep(0.22, 0.0, d) * 0.9;
	}
	ALBEDO = tint.rgb * energy * g * v_a * tint.a;
	ALPHA = 1.0;
}
