shader_type spatial;
// Graveyard ground (no textures). mode 0: twilight teal grass with faceted patches, sparse moss and a few dirt scuffs.
// mode 1: flush cobble road, lit lilac-grey stones with dark joints. Kept teal / low-violet so purple enemies read.
render_mode specular_disabled;

uniform int mode = 0;
uniform vec3 grass_a : source_color = vec3(0.220, 0.396, 0.380);   // #386561
uniform vec3 grass_b : source_color = vec3(0.263, 0.447, 0.420);
uniform vec3 moss : source_color = vec3(0.337, 0.522, 0.474);      // #568579
uniform vec3 dirt : source_color = vec3(0.396, 0.325, 0.416);      // #65536A
uniform vec3 cobble_lit : source_color = vec3(0.60, 0.57, 0.66);   // #9891B5 pulled toward grey
uniform vec3 cobble_dark : source_color = vec3(0.33, 0.30, 0.43); // #53496F
uniform float cell = 3.6;
uniform bool wide = false;   // big maps: sin-free hash for the flagstones (GPU sin() loses precision far from the origin)

varying vec3 wpos;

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

vec2 hash22(vec2 p) {
	if (wide) {
		vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
		p3 += dot(p3, p3.yzx + 33.33);
		return fract((p3.xx + p3.yz) * p3.zy);
	}
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Voronoi with exact distance to the nearest cell border: returns (border distance, id.x, id.y).
vec3 voronoi(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + 0.1 + 0.8 * hash22(n + g) - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
			}
		}
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 r = g + 0.1 + 0.8 * hash22(n + g) - f;
			vec2 dd = r - mr;
			if (dot(dd, dd) > 0.00001) {
				md = min(md, dot(0.5 * (mr + r), normalize(dd)));
			}
		}
	}
	return vec3(md, n + mg);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col;
	if (mode == 0) {
		vec2 g = wpos.xz / cell;
		vec2 gi = floor(g);
		vec2 gf = fract(g);
		float tri = step(1.0, gf.x + gf.y);
		float h = hash21(gi + tri * vec2(17.3, 5.1));
		float big = vnoise(wpos.xz / 11.0);
		col = mix(grass_a, grass_b, clamp(h * 0.8 + (big - 0.5) * 0.5, 0.0, 1.0));
		float mo = smoothstep(0.62, 0.78, vnoise(wpos.xz * 0.21 + 4.0));
		col = mix(col, moss, mo * 0.55);
		float dr = smoothstep(0.74, 0.84, vnoise(wpos.xz * 0.33 + 31.0));
		col = mix(col, dirt, dr * 0.5);
	} else if (mode == 2) {
		// bog bed (big graveyard): dark peat, a few sunken green slime pools; no specular so it never reads as water / concrete
		vec2 w = wpos.xz;
		float n1 = vnoise(w * 0.35);
		float n2 = vnoise(w * 1.3 + 17.0);
		float n3 = vnoise(w * 0.09 + 5.0);
		col = mix(vec3(0.044, 0.033, 0.028), vec3(0.082, 0.060, 0.044), n1);   // linear (sRGB ~ #34302f .. #493f3a)
		col = mix(col, vec3(0.028, 0.050, 0.042), smoothstep(0.52, 0.78, n3) * 0.7);
		col *= 0.84 + 0.32 * n2;
	} else {
		// worn flagstones: a Voronoi layout (every stone a different polygon), the cell size and the whole grid's
		// rotation drift slowly with position, so no two stretches of road repeat. Gaps vary in width per stone,
		// some stones are mossy, sunken (darker) or missing (bare earth).
		vec2 w = wpos.xz;
		// (wide: constant cell size / orientation; the position-dependent rotation and scale below shear the cells in
		// proportion to the distance from the origin, which is fine inside the small maps but streaks far out on a big one)
		float drift = wide ? 0.5 : vnoise(w * 0.045 + 3.0);
		float ang = wide ? 0.35 : (vnoise(w * 0.03 + 11.0) - 0.5) * 1.6;
		mat2 rot = mat2(vec2(cos(ang), -sin(ang)), vec2(sin(ang), cos(ang)));
		float size = 1.45 * (0.7 + 0.75 * drift);
		vec2 q = (rot * w) / size;
		q += (vec2(vnoise(w * 0.9), vnoise(w * 0.9 + 7.0)) - 0.5) * 0.12;   // wobbly edges
		vec3 vr = voronoi(q);
		float edge = vr.x * size;                       // metres to the nearest gap line
		float h = hash21(vr.yz + 3.7);
		float h2 = hash21(vr.yz + 19.1);
		float gw = 0.03 + 0.07 * h2;                      // gap half-width differs per stone
		float gap = 1.0 - smoothstep(gw, gw + 0.045, edge);
		float stone_tone = 0.8 + 0.32 * h;
		col = cobble_lit * stone_tone;
		col = mix(col, cobble_dark, smoothstep(0.82, 1.0, h2) * 0.35);          // a few sunken, darker slabs
		col *= 0.86 + 0.14 * smoothstep(0.0, 0.3, edge);                       // chipped, slightly darker rims
		float m_cell = step(0.8, hash21(vr.yz + 41.0));                        // mossy stones
		float m_noise = smoothstep(0.55, 0.85, vnoise(w * 0.55 + 9.0));
		float mossy = clamp(m_cell * 0.55 + m_noise * 0.45, 0.0, 1.0);
		mossy *= 0.5 + 0.5 * (1.0 - smoothstep(0.0, 0.5, edge));               // moss creeps in from the gaps
		col = mix(col, moss * 0.9, mossy * 0.6);
		vec3 joint = mix(cobble_dark * 0.55, moss * 0.55, clamp(m_noise + 0.25 * h, 0.0, 1.0));
		col = mix(col, joint, gap * 0.92);
		float missing = step(0.955, hash21(vr.yz + 77.0));                    // a stone gone: bare earth
		col = mix(col, dirt * 0.8, missing * (1.0 - gap * 0.5));
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
