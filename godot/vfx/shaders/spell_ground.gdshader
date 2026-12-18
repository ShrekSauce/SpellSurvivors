shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Ground markings of the 2026-12-18 base spells, one MultiMesh (SpellFx). A PlaneMesh 2x2 scaled to the effect radius.
// Per instance: COLOR.rgb = tint, CUSTOM.x = progress / life 0..1, CUSTOM.y = kind, CUSTOM.z = seed or phase, CUSTOM.w = extra.
//   kind 0 trail patch (ember rune ground)     kind 1 trap plate (w = arming 0..1, >= 1 armed)
//   kind 2 delayed-blast mark (converging ring) kind 3 mega-bomb target (dashed ring, hatch, bullseye)
//   kind 4 garlic ward (rune ring + hexagram; z = rotation phase, w = pulse 0..1)
//   kind 5 shockwave ring                       kind 6 soft blob shadow        kind 7 scorch mark

varying vec2 uvp;
varying vec4 vcol;
varying vec4 vcus;

float hash11(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float hash21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}
float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}
float stroke(float d, float w) { return smoothstep(w, w * 0.35, d); }
vec2 rot(vec2 p, float a) { float c = cos(a), s = sin(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }
float tri(vec2 p, float R, float a) {
	vec2 q = rot(p, a);
	vec2 v0 = vec2(0.0, R), v1 = vec2(-0.866 * R, -0.5 * R), v2 = vec2(0.866 * R, -0.5 * R);
	return min(seg(q, v0, v1), min(seg(q, v1, v2), seg(q, v2, v0)));
}
// one rune: stem, crossbar and a random branch, in a cell where x is along the ring and y points outward
float glyph(vec2 q, float id) {
	float d = seg(q, vec2(0.0, -0.9), vec2(0.0, 0.9));
	float h = hash11(id * 3.7);
	d = min(d, seg(q, vec2(-0.6, -0.1 + h * 0.6), vec2(0.6, 0.3 - h * 0.5)));
	if (h < 0.34) d = min(d, seg(q, vec2(0.0, 0.25), vec2(0.7, 0.9)));
	else if (h < 0.67) d = min(d, seg(q, vec2(-0.65, 0.85), vec2(0.0, 0.1)));
	else d = min(d, seg(q, vec2(0.0, -0.9), vec2(0.6, -0.35)));
	if (hash11(id * 9.1) > 0.5) d = min(d, seg(q, vec2(-0.5, 0.6), vec2(0.5, 0.6)));
	return d;
}

void vertex() {
	uvp = VERTEX.xz;
	vcol = COLOR;
	vcus = INSTANCE_CUSTOM;
}

void fragment() {
	float u = vcus.x;
	int kind = int(vcus.y + 0.5);
	float r = length(uvp);
	float ang = atan(uvp.y, uvp.x);
	vec3 tint = vcol.rgb;
	// pastel tints wash out on the grass once blended: push them toward full saturation
	tint = clamp(mix(vec3(dot(tint, vec3(0.33))), tint, 1.5) * 0.9, 0.0, 1.0);
	vec3 col = vec3(0.0);
	float cov = 0.0;

	if (kind == 0) {   // ---- trail patch: a glowing rune-ember carpet that flickers and fades
		float seed = vcus.z;
		float wob = vnoise(vec2(ang * 2.5 + seed * 7.0, TIME * 1.1)) - 0.5;
		float R = 0.8 + wob * 0.22;
		float mask = smoothstep(R, R - 0.24, r);
		float flame = vnoise(uvp * 3.0 + vec2(TIME * 0.5, -TIME * 1.8) + seed * 13.0) * 1.2
			+ vnoise(uvp * 6.0 + vec2(-TIME, -TIME * 2.4)) * 0.5;
		float life = smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.62, 1.0, u));
		float core = 1.0 - smoothstep(0.0, 0.75, r);
		float a = mask * (0.62 + 0.38 * clamp(flame, 0.0, 1.0) * core) * life;
		vec3 hot = mix(tint, vec3(1.0, 0.85, 0.3), 0.55);
		col = mix(tint * 0.75, hot, clamp(flame * core * 1.5, 0.0, 1.0));
		float rim = smoothstep(R - 0.3, R - 0.04, r) * mask;
		col += tint * rim * 0.45;
		// a small spinning rune mark at the heart
		vec2 q = rot(uvp, TIME * 0.8 + seed * 6.0) / 0.34;
		float g = stroke(glyph(q, floor(seed * 9.0)), 0.16) * step(r, 0.36) * life;
		col += hot * g * 0.0;
		a = clamp(a + g * 0.0, 0.0, 1.0);
		col *= a;
		cov = a;
	} else if (kind == 1) {   // ---- trap plate with a sigil; dim while arming, pulsing when armed
		float arm = vcus.w;
		bool armed = arm >= 1.0;
		float plate = smoothstep(0.44, 0.40, r);
		float ring = stroke(abs(r - 0.42), 0.022);
		vec2 p = uvp / 0.42;
		float sg = min(tri(p, 0.72, 0.0), abs(length(p) - 0.28));
		float sigil = stroke(sg, 0.075);
		float pulse = armed ? 0.7 + 0.3 * sin(TIME * 6.0 + vcus.z * 6.0) : 0.22 + 0.25 * arm;
		float blast = armed ? stroke(abs(r - 0.97), 0.014) * (0.35 + 0.25 * sin(TIME * 3.0)) : 0.0;
		float fade = 1.0 - smoothstep(0.9, 1.0, u);
		col = vec3(0.05, 0.07, 0.03) * plate * 0.9 + tint * (ring * pulse * 1.2 + sigil * pulse * 1.5 * step(r, 0.45) + blast);
		cov = clamp(plate * 0.72 + ring * 0.8 * pulse + sigil * 0.8 * step(r, 0.45) * pulse + blast * 0.7, 0.0, 1.0) * fade;
		col *= fade;
	} else if (kind == 2) {   // ---- delayed-blast mark: outer ring, converging ring, ticks, a fill that brightens
		float outer = stroke(abs(r - 0.96), 0.045);
		float conv = stroke(abs(r - mix(0.92, 0.1, u * u)), 0.035 + 0.02 * u);
		float ticks = (stroke(abs(uvp.x), 0.03) + stroke(abs(uvp.y), 0.03)) * step(0.7, r) * step(r, 1.0);
		float fill = smoothstep(0.96, 0.9, r) * (0.16 + 0.38 * u * u);
		float flash = smoothstep(0.8, 1.0, u) * smoothstep(0.96, 0.8, r) * 0.55;
		float fadein = smoothstep(0.0, 0.08, u);
		col = tint * (outer * 1.1 + conv * 1.4 + ticks * 0.9 + fill) + vec3(flash);
		cov = clamp(outer * 0.9 + conv + ticks * 0.8 + fill + flash, 0.0, 1.0) * fadein;
		col *= fadein;
	} else if (kind == 3) {   // ---- mega-bomb target: heavy ring, rotating dashes, hatch fill, bullseye
		float outer = stroke(abs(r - 0.96), 0.045);
		float dashes = step(0.5, fract(ang / 6.2831853 * 28.0 + TIME * 0.45)) * stroke(abs(r - 0.84), 0.022);
		float hatch = step(fract((uvp.x + uvp.y) * 7.0 - TIME * 0.7), 0.34) * smoothstep(0.95, 0.9, r);
		float conv = stroke(abs(r - mix(0.9, 0.12, u)), 0.03);
		float bull = stroke(abs(r - 0.1), 0.02) + stroke(seg(uvp, vec2(-0.2, 0.0), vec2(0.2, 0.0)), 0.02) + stroke(seg(uvp, vec2(0.0, -0.2), vec2(0.0, 0.2)), 0.02);
		float fill = smoothstep(0.96, 0.9, r) * (0.05 + 0.18 * u);
		float flash = smoothstep(0.85, 1.0, u) * smoothstep(0.96, 0.8, r) * 0.5;
		float fadein = smoothstep(0.0, 0.06, u);
		col = tint * (outer * 1.2 + dashes * 1.0 + hatch * (0.20 + 0.25 * u) + conv * 1.3 + bull + fill) + vec3(flash);
		cov = clamp(outer + dashes * 0.9 + hatch * (0.16 + 0.2 * u) + conv + bull * 0.8 + fill + flash, 0.0, 1.0) * fadein;
		col *= fadein;
	} else if (kind == 4) {   // ---- garlic ward: a ring of runes, a faint hexagram, a pale disc; flares when it ticks
		float t = vcus.z;
		float pulse = vcus.w;
		vec3 green = vec3(0.62, 0.9, 0.42);
		float disc = smoothstep(1.0, 0.9, r) * (0.13 + 0.14 * pulse) * (0.45 + 0.55 * smoothstep(0.15, 0.95, r));
		float edge = stroke(abs(r - 0.955), 0.032 + 0.012 * pulse);
		float edge2 = stroke(abs(r - 0.80), 0.010);
		float N = 12.0;
		float cellw = 6.2831853 / N;
		float a2 = ang + t * 0.22;
		float cell = floor(a2 / cellw);
		float fa = fract(a2 / cellw) - 0.5;
		float arc = cellw * 0.8775;
		vec2 q = vec2(fa * arc / 0.085, (r - 0.8775) / 0.0675);
		float gl = stroke(glyph(q, cell), 0.17) * step(abs(q.x), 1.25) * step(abs(q.y), 1.25);
		vec2 p = rot(uvp, -t * 0.13);
		float star = stroke(min(tri(p, 0.62, 0.0), tri(p, 0.62, 3.14159)), 0.011) * smoothstep(0.7, 0.62, r);
		float boost = 0.8 + 0.7 * pulse;
		col = vcol.rgb * (gl * 1.25 + edge * 1.0 + edge2 * 0.55 + star * 0.5) * boost + green * (edge * 0.55 + disc * 1.0 + gl * 0.2);
		cov = clamp((gl * 0.95 + edge * 0.9 + edge2 * 0.5 + star * 0.45) * boost + disc, 0.0, 1.0);
	} else if (kind == 5) {   // ---- shockwave
		float e = 1.0 - pow(1.0 - u, 3.0);
		float R = mix(0.12, 1.0, e);
		float w = 0.13 * (1.0 - u) + 0.02;
		float band = stroke(abs(r - R), w);
		float fill = smoothstep(R, R * 0.4, r) * pow(1.0 - u, 2.0) * 0.35;
		float fade = 1.0 - smoothstep(0.55, 1.0, u);
		col = (mix(tint, vec3(1.0), 0.45) * band * 1.2 + tint * fill) * fade;
		cov = clamp(band * 0.9 + fill, 0.0, 1.0) * fade;
	} else if (kind == 6) {   // ---- blob shadow
		cov = smoothstep(1.0, 0.1, r) * 0.38;
		col = vec3(0.0);
	} else {   // ---- scorch: a dark mark that cools; embers glow at the rim at first
		float wob = vnoise(vec2(ang * 3.0 + vcus.z * 11.0, 1.0)) - 0.5;
		float R = 0.82 + wob * 0.2;
		float mask = smoothstep(R, R - 0.3, r);
		float a = mask * 0.42 * (1.0 - smoothstep(0.4, 1.0, u));
		float glow = smoothstep(R - 0.3, R - 0.05, r) * mask * (1.0 - smoothstep(0.0, 0.5, u));
		col = tint * glow * 0.8;
		cov = clamp(a + glow * 0.4, 0.0, 1.0);
	}
	ALBEDO = col;
	ALPHA = cov;
}
