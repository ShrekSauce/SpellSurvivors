shader_type canvas_item;
// Screen-edge flash: a coloured vignette whose strength is `amount` (0 = invisible). Red when the player is hurt, cyan-white on second wind.
uniform vec4 tint : source_color = vec4(0.9, 0.05, 0.05, 1.0);
uniform float amount = 0.0;
uniform float inner = 0.35;
void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(1.25, 1.0) * 2.0;
	float d = length(p);
	float v = smoothstep(inner, 1.45, d);
	COLOR = vec4(tint.rgb, v * amount * tint.a);
}
