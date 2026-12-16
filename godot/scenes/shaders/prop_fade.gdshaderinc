// Shared body of the map-prop shaders (prop_fade.gdshader / prop_fade_ds.gdshader): the same look as the old
// StandardMaterial3D (sRGB vertex colour x MultiMesh instance colour, rough, low specular) plus camera occlusion
// handling. Fragments that sit in a cylinder around the camera -> local player sight line, and nearer to the camera
// than the player, are dithered away (screen-door), so a boulder or chapel wall between the camera and your wizard
// turns see-through instead of hiding him. Global uniforms are set every frame by CameraRig (see OcclusionFade).
global uniform vec3 occ_pos;   // the local wizard's torso (world); far below the map when off
global uniform vec3 occ_cam;   // the main camera (world)

varying vec3 wpos;
varying vec4 vcol;

vec3 srgb_to_lin(vec3 c) {
	return mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vcol = vec4(srgb_to_lin(COLOR.rgb), COLOR.a);
}

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

void fragment() {
	vec3 to_p = occ_pos - occ_cam;
	float L = length(to_p);
	vec3 dir = to_p / max(L, 0.001);
	vec3 rel = wpos - occ_cam;
	float t = dot(rel, dir);
	float d = length(rel - dir * t);
	// near the sight line (d < 1.3 full, gone at 3.0) and clearly in front of the wizard (not the props he stands next to)
	float cover = (1.0 - smoothstep(1.3, 3.0, d)) * smoothstep(L - 0.6, L - 2.2, t) * step(0.5, wpos.y);
	float keep = 1.0 - 0.88 * cover;
	if (keep < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = vcol.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.25;
}
