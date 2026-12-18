shader_type canvas_item;
// Shop tile background (mockup art/ui_mockups/shop_A.html .tile): rounded card with a 150deg hard-stop band
// (category colour 0-20%, darker shade 20-38%, navy beyond), 2px category border, 3px ink ring, optional glow,
// and a navy (or gold) category strip along the top. The quad is the tile plus `pad` px on every side.

uniform vec4 c1 : source_color = vec4(1.0, 0.42, 0.54, 1.0);
uniform vec4 c2 : source_color = vec4(0.72, 0.2, 0.35, 1.0);
uniform vec4 edge_col : source_color = vec4(1.0, 0.42, 0.54, 1.0);
uniform vec4 navy : source_color = vec4(0.125, 0.137, 0.251, 1.0);
uniform vec4 strip : source_color = vec4(0.125, 0.137, 0.251, 1.0);
uniform vec4 glow : source_color = vec4(1.0, 0.82, 0.25, 1.0);
uniform float glow_amt = 0.0;
uniform vec2 rect_size = vec2(224.0, 284.0);
uniform float pad = 14.0;
uniform float radius = 16.0;
uniform float sat = 1.0;
uniform float ring = 3.0;
uniform float edge = 2.0;
uniform float strip_h = 20.0;

float rr(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 px = UV * rect_size;
	vec2 c = rect_size * 0.5;
	vec2 inner = rect_size - 2.0 * pad;
	float d = rr(px - c, inner * 0.5, radius);
	vec2 dir = vec2(0.5, 0.8660254);
	float len = abs(inner.x * dir.x) + abs(inner.y * dir.y);
	float t = 0.5 + dot(px - c, dir) / len;
	vec3 col = t < 0.2 ? c1.rgb : (t < 0.38 ? c2.rgb : navy.rgb);
	float g = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(g), col, sat);
	float py = px.y - pad;
	if (py >= edge && py < edge + strip_h) {
		col = strip.rgb;
	}
	float inside = 1.0 - smoothstep(-0.5, 0.5, d);
	float band = smoothstep(-edge - 0.5, -edge + 0.5, d);
	vec3 body = mix(col, edge_col.rgb, band);
	float ring_a = (1.0 - smoothstep(ring - 0.5, ring + 0.5, d)) * (1.0 - inside);
	float glow_a = glow_amt * (1.0 - smoothstep(ring, pad, d)) * 0.6 * (1.0 - inside);
	vec4 o = vec4(glow.rgb, glow_a);
	o = vec4(mix(o.rgb, navy.rgb, ring_a), max(o.a, ring_a));
	o = vec4(mix(o.rgb, body, inside), max(o.a, inside));
	COLOR = o;
}
