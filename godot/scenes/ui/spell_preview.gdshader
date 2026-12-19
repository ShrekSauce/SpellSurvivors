shader_type canvas_item;
// One frame of a spell clip's sprite sheet (art/previews/<id>.webp) inside a rounded, bordered frame (scenes/ui/spell_preview.gd).
// Drawn on a plain ColorRect: the sheet is a uniform, so the node needs no texture of its own.
uniform sampler2D sheet : filter_linear, repeat_disable;
uniform vec2 grid = vec2(8.0, 9.0);      // columns, rows of the sheet
uniform float frame = 0.0;                // frame index, row by row
uniform vec2 frame_px = vec2(320.0, 180.0);   // size of one sheet frame in pixels (for the half-texel inset)
uniform vec2 rect_px = vec2(320.0, 180.0);    // size of this node on screen
uniform float radius = 14.0;
uniform float border = 3.0;
uniform vec4 border_color : source_color = vec4(1.0);
uniform vec4 backdrop : source_color = vec4(0.05, 0.05, 0.09, 1.0);
uniform float loaded = 0.0;   // 0 while the sheet is still decoding on the worker thread
uniform float alpha = 1.0;    // fade in / out
uniform float pulse = 0.0;    // placeholder shimmer phase

float round_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 px = UV * rect_px;
	float d = round_box(px - rect_px * 0.5, rect_px * 0.5, radius);
	float shape = clamp(0.5 - d, 0.0, 1.0);                       // 1 px anti-aliased outline of the frame
	float ring = clamp(0.5 - (-d - border), 0.0, 1.0) * shape;    // the border: the outer `border` px
	vec3 col = backdrop.rgb + vec3(0.05) * (0.5 + 0.5 * sin(pulse + UV.x * 6.0 + UV.y * 3.0));
	if (loaded > 0.5) {
		vec2 cell = vec2(mod(frame, grid.x), floor(frame / grid.x));
		vec2 inset = vec2(0.5) / frame_px;   // never sample the neighbouring frame
		vec2 uv = (cell + clamp(UV, inset, vec2(1.0) - inset)) / grid;
		col = texture(sheet, uv).rgb;
	}
	col = mix(col, border_color.rgb, ring * border_color.a);
	// a soft inner shadow so the footage sits in the frame
	float edge = clamp(1.0 - (-d) / 18.0, 0.0, 1.0);
	col *= 1.0 - 0.28 * edge * edge * (1.0 - ring);
	COLOR = vec4(col, shape * alpha);
}
