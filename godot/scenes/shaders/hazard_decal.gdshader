shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Ground decal for every enemy hazard (one MultiMesh, instance custom data picks the look). Hostile = warm colours only.
//   INSTANCE_CUSTOM.x  kind: 0 circle telegraph, 1 persistent zone, 2 line (beam / charge path), 3 aura ring
//   INSTANCE_CUSTOM.y  progress 0..1 (circle / line fill; for a fired line the fade of the beam)
//   INSTANCE_CUSTOM.z  style: 0 danger red, 1 poison magenta, 2 fire orange, 3 boss crimson, 4 gold (warden aura)
//   INSTANCE_CUSTOM.w  zone: alpha multiplier (fade in / out); line: 1 once it has fired
// The quad is 1x1 and scaled to the hazard: circles / zones / rings are 2R x 2R, lines are width x length.

uniform vec3 c_danger : source_color = vec3(0.95, 0.07, 0.05);
uniform vec3 c_poison : source_color = vec3(0.8, 0.1, 0.78);
uniform vec3 c_fire : source_color = vec3(1.0, 0.4, 0.02);
uniform vec3 c_boss : source_color = vec3(0.9, 0.03, 0.12);
uniform vec3 c_gold : source_color = vec3(1.0, 0.72, 0.2);
uniform vec3 c_hot : source_color = vec3(1.0, 0.93, 0.7);

varying vec4 data;
varying vec2 qsize;

vec3 palette(float s) {
	if (s < 0.5) return c_danger;
	if (s < 1.5) return c_poison;
	if (s < 2.5) return c_fire;
	if (s < 3.5) return c_boss;
	return c_gold;
}

void vertex() {
	data = INSTANCE_CUSTOM;
	qsize = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
}

void fragment() {
	float kind = data.x;
	float prog = clamp(data.y, 0.0, 1.0);
	vec3 col = palette(data.z);
	float a = 0.0;
	vec3 outc = col;
	vec2 p = UV * 2.0 - 1.0;
	if (kind < 0.5) {
		// Circle telegraph: faint hazard area, a fill that grows from the centre, a bright rim that flares near the end.
		float d = length(p);
		float rim_w = 0.075 + 0.03 / max(qsize.x * 0.5, 0.5);
		float rim = smoothstep(1.0, 1.0 - rim_w, d) * smoothstep(1.0 - rim_w * 2.4, 1.0 - rim_w, d);
		float edge = 1.0 - smoothstep(0.985, 1.0, d);
		float area = edge * 0.3;
		float fill_r = prog;
		float fill = (1.0 - smoothstep(fill_r - 0.03, fill_r + 0.02, d)) * edge;
		float hatch = 0.75 + 0.25 * sin((p.x + p.y) * 16.0 + TIME * 6.0);
		float flare = prog * prog * prog;
		a = area + fill * (0.5 + 0.22 * hatch) + rim * (1.0 + 0.15 * sin(TIME * 12.0 * (0.4 + prog)));
		outc = mix(col, c_hot, flare * rim * 0.6 + fill * flare * 0.25);
		a = clamp(a, 0.0, 0.95);
	} else if (kind < 1.5) {
		// Persistent zone: a swirling puddle with a soft bright edge.
		float d = length(p);
		float ang = atan(p.y, p.x);
		float edge = 1.0 - smoothstep(0.9, 1.0, d);
		float swirl = 0.5 + 0.5 * sin(d * 11.0 - TIME * 2.6 + ang * 3.0);
		float swirl2 = 0.5 + 0.5 * sin(d * 7.0 + TIME * 1.7 - ang * 2.0);
		float rim = smoothstep(0.78, 0.93, d) * edge;
		a = edge * (0.45 + 0.25 * swirl * swirl2) + rim * 0.6;
		float flick = data.z > 1.5 && data.z < 2.5 ? 0.85 + 0.15 * sin(TIME * 17.0 + d * 9.0) : 1.0;
		outc = mix(col, c_hot, rim * 0.3 + swirl * swirl2 * 0.12) * flick;
		a = clamp(a * data.w, 0.0, 0.9);
	} else if (kind < 2.5) {
		// Line: translucent band with bright edges, moving chevrons and a fill that runs down it; once fired a hot beam.
		float ax = abs(p.x);
		float along = UV.y;
		float len = qsize.y;
		float wid = qsize.x;
		if (data.w > 0.5) {
			float fade = clamp(data.y, 0.0, 1.0);
			float core = 1.0 - smoothstep(0.0, 0.45, ax);
			float glow = 1.0 - smoothstep(0.2, 1.0, ax);
			a = (glow * 0.55 + core * 0.55) * fade;
			outc = mix(col, c_hot, core);
		} else {
			float edge_px = 0.12 / max(wid * 0.5, 0.35);
			float edge = smoothstep(1.0 - edge_px * 2.0, 1.0 - edge_px, ax) * (1.0 - smoothstep(1.0 - edge_px, 1.0, ax));
			float chev = 0.5 + 0.5 * sin((along * len - abs(p.x) * 1.4) * 5.0 - TIME * 8.0);
			float fillp = 1.0 - smoothstep(prog - 0.04, prog + 0.02, along);
			a = 0.3 + 0.12 * chev + edge * 0.9 + fillp * (0.32 + 0.12 * chev);
			float flare = prog * prog;
			outc = mix(col, c_hot, flare * (edge * 0.6 + fillp * 0.25));
			a = a * smoothstep(0.0, 0.04, along) * (1.0 - smoothstep(0.96, 1.0, along) * 0.5);
		}
		a = clamp(a, 0.0, 0.95);
	} else {
		// Aura ring: a thin bright circle with a faint inside.
		float d = length(p);
		float ring = smoothstep(0.96, 0.985, d) * (1.0 - smoothstep(0.985, 1.0, d));
		float inner = 1.0 - smoothstep(0.96, 1.0, d);
		a = inner * 0.05 + ring * 0.55 * (0.8 + 0.2 * sin(TIME * 3.0 + atan(p.y, p.x) * 6.0));
		a = clamp(a * data.w, 0.0, 0.8);
	}
	ALBEDO = outc;
	ALPHA = a;
}
