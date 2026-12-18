shader_type canvas_item;
// Film finish for the cutscene (HIGH graphics): chromatic aberration, vignette, grain and a soft contrast curve.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float amt = 1.0;
uniform float t = 0.0;
uniform float ca = 0.0018;
uniform float vig = 0.55;
uniform float grain = 0.055;
uniform float shock = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - 0.5;
	float r2 = dot(d, d);
	vec2 off = d * (ca * amt * (1.0 + r2 * 6.0) + shock * 0.012);
	vec3 c;
	c.r = texture(screen_tex, uv + off).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - off).b;
	float v = 1.0 - vig * amt * smoothstep(0.12, 0.95, r2 * 2.2);
	c *= v;
	float n = fract(sin(dot(uv * vec2(1731.0, 977.0) + t * 61.0, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	c += n * grain * amt * (1.0 - dot(c, vec3(0.333)) * 0.5);
	COLOR = vec4(c, 1.0);
}
