shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Spirit beam: a straight ray along -Z made of two crossing quads (UV.x across 0..1, UV.y along 0..1).
// t = 0..1 beam life: it flares in fast, holds, then thins out.
uniform float t = 0.0;
uniform vec4 tint : source_color = vec4(0.95, 0.55, 1.0, 1.0);
uniform float intensity = 1.0;

void fragment() {
	float across = clamp(abs(UV.x * 2.0 - 1.0), 0.0, 1.0); // clamp: pow() of a negative is NaN (dark dashes)
	float core = pow(1.0 - across, 0.9);
	float hot = pow(1.0 - across, 5.0);
	float env = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.55, 1.0, t));
	float along = 1.0 - smoothstep(0.7, 1.0, UV.y);                // fades out at the far end
	float flow = 0.8 + 0.2 * sin(UV.y * 28.0 - TIME * 38.0);        // energy streaming outward
	vec3 col = tint.rgb * core + mix(tint.rgb, vec3(1.0), 0.55) * hot * 0.5;
	ALBEDO = col * flow * env * along * intensity * 1.5;
	ALPHA = core * env;
}
