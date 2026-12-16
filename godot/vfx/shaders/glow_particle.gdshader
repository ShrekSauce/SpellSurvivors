shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Billboard additive sprite for GPUParticles3D (QuadMesh). shape: 0 soft dot, 1 four-point sparkle, 2 hard-core flare
uniform int shape = 0;
uniform float hdr = 1.5;
uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float v;
	if (shape == 0) {
		v = pow(clamp(1.0 - r, 0.0, 1.0), 1.8);
	} else if (shape == 1) {
		float cross_ = 1.3 * exp(-abs(p.x) * 18.0) * (1.0 - smoothstep(0.0, 1.0, abs(p.y))) + 1.3 * exp(-abs(p.y) * 18.0) * (1.0 - smoothstep(0.0, 1.0, abs(p.x)));
		float diag = 0.35 * (exp(-abs(p.x + p.y) * 10.0) + exp(-abs(p.x - p.y) * 10.0)) * (1.0 - smoothstep(0.0, 0.8, r));
		v = cross_ + diag + exp(-r * r * 45.0) * 1.0;
	} else if (shape == 3) {
		// angular impact star: jagged spikes, crisp edge
		float ang = atan(p.y, p.x + 1e-5);
		float sp = pow(abs(cos(ang * 4.0 + 0.3)) + 1e-4, 6.0) * 0.75 + pow(abs(sin(ang * 7.0 + 1.0)) + 1e-4, 10.0) * 0.4;
		float Lr = 0.2 + sp;
		v = (1.0 - smoothstep(Lr * 0.7, Lr, r)) * 1.1 + exp(-r * r * 14.0);
	} else {
		v = exp(-r * r * 6.0) * 0.8 + (1.0 - smoothstep(0.0, 0.35, r)) * 1.0;
	}
	vec3 c = mix(COLOR.rgb * tint.rgb, vec3(1.0), clamp(v - 0.7, 0.0, 1.0) * 0.6);
	ALBEDO = c * min(v, 1.1) * hdr * COLOR.a;
}
