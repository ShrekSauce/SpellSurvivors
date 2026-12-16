shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Lightning link: zig-zag ribbons (mesh from the Vfx library, UV.x across, UV.y along). t = life 0..1.
uniform float t = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.92, 0.35, 1.0);
uniform float intensity = 1.0;

void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.0, 1.0, across);
	float fade = 1.0 - smoothstep(0.25, 1.0, t);
	float flick = 0.75 + 0.25 * sin(TIME * 90.0 + UV.y * 25.0);
	vec3 col = tint.rgb * core + vec3(1.0) * pow(core, 4.0);
	ALBEDO = col * fade * flick * intensity * 1.6;
	ALPHA = core * fade;
}
