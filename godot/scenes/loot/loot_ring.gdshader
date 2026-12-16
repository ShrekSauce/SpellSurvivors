shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// A flat ground ring that can be swept like a radial progress bar (fill 0..1, clockwise from the top).
// Used as the glow ring under power pickups (fill 1) and as the buy-hold timer on map chests.
uniform float fill = 1.0;
uniform float inner = 0.36;
uniform float outer = 0.5;
uniform float disc = 0.0;                 // faint filled disc inside the ring
uniform float dim = 0.25;                 // alpha of the not-yet-filled part of the ring
uniform vec4 tint : source_color = vec4(1.0);
varying vec4 vcol;
void vertex() { vcol = COLOR; }
void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p);
	float ang = atan(p.x, -p.y);
	float t = (ang < 0.0 ? ang + 6.2831853 : ang) / 6.2831853;
	float ring = smoothstep(inner - 0.015, inner, r) * (1.0 - smoothstep(outer - 0.015, outer, r));
	float lit = t <= fill ? 1.0 : dim;
	float a = ring * lit + (1.0 - smoothstep(inner - 0.02, inner, r)) * disc;
	ALBEDO = tint.rgb * vcol.rgb;
	ALPHA = clamp(a, 0.0, 1.0) * tint.a * vcol.a;
}
