shader_type spatial;
// Lawn: apple green with faceted patches (skewed triangle grid in world space), no textures.
render_mode specular_disabled;

uniform vec3 lawn_a : source_color = vec3(0.569, 0.788, 0.341);
uniform vec3 lawn_b : source_color = vec3(0.482, 0.722, 0.31);
uniform float cell = 3.6;

varying vec3 wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 g = wpos.xz / cell;
	vec2 gi = floor(g);
	vec2 gf = fract(g);
	float tri = step(1.0, gf.x + gf.y);
	float h = hash21(gi + tri * vec2(17.3, 5.1));
	// Larger-scale drift so whole regions lean lighter or deeper.
	float big = hash21(floor(wpos.xz / 14.0));
	vec3 col = mix(lawn_a, lawn_b, clamp(h * 0.85 + (big - 0.5) * 0.5, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
