shader_type canvas_item;
// Full-screen grade: vignette, film grain, colour quantisation, shadow/highlight split tone.
// Single texture read, no loops: well under 0.3 ms at 1080p.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float vignette : hint_range(0.0, 1.0) = 0.3;
uniform float vignette_softness : hint_range(0.1, 1.5) = 0.8;
uniform float grain : hint_range(0.0, 0.2) = 0.03;
uniform float quantize_levels = 0.0; // 0 = off, else colour steps per channel
uniform float quantize_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec3 shadow_tint : source_color = vec3(0.5);
uniform vec3 highlight_tint : source_color = vec3(0.5);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.0;
uniform float edge_darken : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	// Split tone: cool shadows / warm highlights (0.5 = neutral).
	vec3 tone = mix(shadow_tint, highlight_tint, smoothstep(0.1, 0.8, luma));
	c = mix(c, c * (tone * 2.0), tint_strength);
	// Colour quantisation (posterised, painterly) blended so it never bands hard.
	if (quantize_levels > 0.5) {
		vec3 q = floor(c * quantize_levels + 0.5) / quantize_levels;
		c = mix(c, q, quantize_mix);
	}
	// Vignette; elliptical so wide screens darken evenly.
	vec2 d = (SCREEN_UV - 0.5) * vec2(1.0, 0.85);
	float v = smoothstep(0.25, 0.25 + vignette_softness, length(d) * 1.4);
	c *= 1.0 - v * vignette;
	// Darker edges: extra crush on the outermost ring.
	float e = smoothstep(0.55, 0.85, length(d) * 1.4);
	c *= 1.0 - e * edge_darken;
	// Film grain, strongest in midtones.
	float g = hash(SCREEN_UV * vec2(1280.0, 720.0) + fract(TIME) * 17.0) - 0.5;
	c += g * grain * (1.0 - abs(luma - 0.5));
	COLOR = vec4(c, 1.0);
}
