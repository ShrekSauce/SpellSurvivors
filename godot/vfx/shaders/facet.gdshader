shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, fog_disabled;
// Flat-shaded toon facets, unlit (stable under any light). Use on crystals, sparks, chunks, puffs.
// Works on a MeshInstance3D or as a GPUParticles3D draw pass (particle COLOR multiplies albedo and alpha).
uniform vec4 base : source_color = vec4(1.0);
uniform float contrast = 0.55;       // facet light/dark difference
uniform float emission = 0.0;        // added HDR glow in COLOR tint
uniform vec4 rim_color : source_color = vec4(1.0);
uniform float rim_amount = 0.0;
uniform float rim_power = 2.5;
uniform float spin = 0.0;            // rad/s about Y
uniform float tumble = 0.0;          // random-axis tumble, rad/s
uniform float pulse = 0.0;           // emission pulse amount
uniform vec3 light_dir = vec3(-0.35, 0.85, 0.4);
varying vec3 wn;

mat3 rot(vec3 axis, float ang) {
	axis = normalize(axis);
	float s = sin(ang), c = cos(ang), oc = 1.0 - c;
	return mat3(
		vec3(oc*axis.x*axis.x + c, oc*axis.x*axis.y + axis.z*s, oc*axis.z*axis.x - axis.y*s),
		vec3(oc*axis.x*axis.y - axis.z*s, oc*axis.y*axis.y + c, oc*axis.y*axis.z + axis.x*s),
		vec3(oc*axis.z*axis.x + axis.y*s, oc*axis.y*axis.z - axis.x*s, oc*axis.z*axis.z + c));
}
float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void vertex() {
	if (spin != 0.0) {
		mat3 R = rot(vec3(0.0, 1.0, 0.0), TIME * spin);
		VERTEX = R * VERTEX; NORMAL = R * NORMAL;
	}
	if (tumble != 0.0) {
		float id = float(INSTANCE_ID);
		vec3 ax = vec3(h1(id + 1.0) - 0.5, h1(id + 2.0) - 0.5, h1(id + 3.0) - 0.5) + vec3(0.01);
		mat3 R = rot(ax, TIME * tumble * (0.6 + h1(id)) + id * 2.1);
		VERTEX = R * VERTEX; NORMAL = R * NORMAL;
	}
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float lit = dot(wn, normalize(light_dir)) * 0.5 + 0.5;
	lit = floor(lit * 3.0 + 0.5) / 3.0;
	float shade = mix(1.0 - contrast, 1.0, lit);
	vec3 n = normalize(NORMAL);
	float fres = pow(1.0 - abs(dot(n, normalize(VIEW))), rim_power);
	vec3 tint = COLOR.rgb * base.rgb;
	vec3 c = tint * shade;
	c += rim_color.rgb * fres * rim_amount;
	c += tint * emission * (1.0 + pulse * sin(TIME * 6.0));
	ALBEDO = c;
	ALPHA = COLOR.a * base.a;
}
