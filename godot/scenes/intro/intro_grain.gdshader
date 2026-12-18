shader_type canvas_item;
// LOW / Mobile fallback of intro_post: no screen read, just an alpha vignette and light grain over the picture.
uniform float amt = 1.0;
uniform float t = 0.0;
uniform float vig = 0.55;
uniform float grain = 0.05;
void fragment() {
	vec2 d = UV - 0.5;
	float r2 = dot(d, d);
	float v = vig * amt * smoothstep(0.12, 0.95, r2 * 2.2);
	float n = fract(sin(dot(UV * vec2(1731.0, 977.0) + t * 61.0, vec2(12.9898, 78.233))) * 43758.5453);
	float g = (n - 0.5) * grain * amt;
	COLOR = vec4(vec3(max(g, 0.0)), 0.0) + vec4(0.0, 0.0, 0.02, v + max(-g, 0.0));
}
