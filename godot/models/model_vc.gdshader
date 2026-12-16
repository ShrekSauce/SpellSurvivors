shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;
// Vertex-colour material for the procedural low-poly models.
//  - Vertex COLOR holds the sRGB hex palette colours (baked by tools/build_models.gd).
//  - UV.x is an emission mask (0 = matte, 1 = glowing accent such as eyes, flame, V fissure).
//  - MultiMesh instance colour: leave white (1,1,1,1) for the natural look. It multiplies the
//    vertex colour; instance ALPHA drives the hit flash: alpha = 1.0 - flash (0 alpha = full white).
//  - MeshInstance3D users can drive the flash with set_instance_shader_parameter("flash", 0..1).
//  - rim_strength > 0 adds a fresnel rim in rim_color (elite state, see model_vc_elite.tres).
uniform float emission_energy = 0.4;
uniform vec3 rim_color : source_color = vec3(1.0, 0.275, 0.675);
uniform float rim_strength = 0.0;
instance uniform float flash : hint_range(0.0, 1.0) = 0.0;

// Walk animation (vertex only; all amplitudes default to 0 = static, so crowns/wizards are unaffected).
// Per-type values live in models/enemy_anim.gd. Phase = TIME * step_hz + hash(INSTANCE_ID).
uniform float step_hz = 0.0;       // full gait cycles (left+right step) per second
uniform float waddle_amp = 0.0;    // roll around the forward axis, radians, pivot at the feet
uniform float bob_amp = 0.0;       // hop height per step, model units
uniform float squash_amp = 0.0;    // landing squash (fraction of height)
uniform float lag_amp = 0.0;       // upper body sway lag, fraction of height
uniform float lean_amp = 0.0;      // fore/aft nod of the upper body per step, fraction of height
uniform float float_mix : hint_range(0.0, 1.0) = 0.0; // 1 = hover (smooth bob, no landings)
uniform float body_h = 1.0;        // model height, normalises vertex height

varying vec4 v_col;
varying float v_emit;

void vertex() {
	v_col = COLOR;
	v_emit = UV.x;
	if (step_hz > 0.0) {
		float id = float(INSTANCE_ID);
		float ph = TIME * step_hz * 6.2831853 + fract(sin(id * 12.9898) * 43758.5453) * 6.2831853;
		float sw = sin(ph);
		float hop = mix(abs(sw), 0.5 + 0.5 * sw, float_mix);       // 0 on the ground, 1 at the peak of a hop
		float land = pow(1.0 - abs(sw), 5.0) * (1.0 - float_mix);   // 1 at touchdown, quickly fades
		float h = clamp(VERTEX.y / body_h, 0.0, 1.5);
		// Squash on landing, slight stretch in the air; volume roughly preserved.
		float sy = 1.0 - squash_amp * land + squash_amp * 0.35 * hop * (1.0 - float_mix);
		float sxz = 1.0 / sqrt(max(sy, 0.3));
		vec3 v = VERTEX;
		v.y *= sy;
		v.xz *= sxz;
		// Upper body lags the roll: the top sways late and a touch further than the feet.
		float lagged = sin(ph - 0.9);
		v.x += lag_amp * body_h * h * h * (lagged - sw * 0.5);
		// Nod forward (-Z) as the body drops into each step.
		v.z -= lean_amp * body_h * h * h * (1.0 - 2.0 * hop);
		// Roll around Z (forward axis), pivot at feet.
		float a = waddle_amp * sw;
		float ca = cos(a);
		float sa = sin(a);
		v.xy = vec2(v.x * ca - v.y * sa, v.x * sa + v.y * ca);
		v.y += bob_amp * hop;
		VERTEX = v;
		NORMAL = vec3(NORMAL.x * ca - NORMAL.y * sa, NORMAL.x * sa + NORMAL.y * ca, NORMAL.z);
	}
}

vec3 srgb_to_lin(vec3 c) {
	vec3 s = step(vec3(0.04045), c);
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), s);
}

void fragment() {
	float f = clamp(max(flash, 1.0 - v_col.a), 0.0, 1.0);
	vec3 lin = srgb_to_lin(clamp(v_col.rgb, 0.0, 1.0));
	ALBEDO = mix(lin, vec3(1.0), f);
	ROUGHNESS = 1.0;
	EMISSION = lin * v_emit * emission_energy + vec3(f * 0.5);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2) * rim_strength;
	EMISSION += rim_color * rim * 1.6;
}
