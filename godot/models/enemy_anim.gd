class_name EnemyAnim
extends RefCounted
## Per-type walk-animation parameters for model_vc.gdshader (vertex-only animation).
## material_for() returns a duplicate of `base` with the type's uniforms set; the renderer and the
## model viewer both use it, so every enemy type's MultiMesh gets its own gait.

# step_hz, waddle_amp (rad), bob_amp, squash_amp, lag_amp, lean_amp, float_mix, body_h
const PARAMS := {
	"ghoul":      {"step_hz": 1.1, "waddle_amp": 0.10, "bob_amp": 0.025, "squash_amp": 0.07, "lag_amp": 0.07, "lean_amp": 0.05, "body_h": 0.85},  # slow lurch
	"imp":        {"step_hz": 3.2, "waddle_amp": 0.14, "bob_amp": 0.07,  "squash_amp": 0.10, "lag_amp": 0.05, "lean_amp": 0.03, "body_h": 0.65},  # fast skitter
	"brute":      {"step_hz": 0.8, "waddle_amp": 0.07, "bob_amp": 0.04,  "squash_amp": 0.14, "lag_amp": 0.05, "lean_amp": 0.04, "body_h": 1.55},  # heavy stomp
	"brute_boss": {"step_hz": 0.6, "waddle_amp": 0.05, "bob_amp": 0.05,  "squash_amp": 0.12, "lag_amp": 0.04, "lean_amp": 0.03, "body_h": 2.65},
	"caster":     {"step_hz": 0.5, "waddle_amp": 0.04, "bob_amp": 0.10,  "squash_amp": 0.0,  "lag_amp": 0.04, "lean_amp": 0.0,  "float_mix": 1.0, "body_h": 1.05}, # hover
	"charger":    {"step_hz": 2.2, "waddle_amp": 0.08, "bob_amp": 0.05,  "squash_amp": 0.08, "lag_amp": 0.04, "lean_amp": 0.06, "body_h": 0.8},   # trot
	# phase 4
	"bloater":    {"step_hz": 0.9, "waddle_amp": 0.08, "bob_amp": 0.03,  "squash_amp": 0.16, "lag_amp": 0.06, "lean_amp": 0.02, "body_h": 1.0},   # wobbling sac
	"spitter":    {"step_hz": 1.4, "waddle_amp": 0.05, "bob_amp": 0.09,  "squash_amp": 0.18, "lag_amp": 0.03, "lean_amp": 0.05, "body_h": 0.75},  # toad hop
	"hexer":      {"step_hz": 0.45, "waddle_amp": 0.03, "bob_amp": 0.12, "squash_amp": 0.0,  "lag_amp": 0.05, "lean_amp": 0.0,  "float_mix": 1.0, "body_h": 1.45}, # hover
	"splitter":   {"step_hz": 1.3, "waddle_amp": 0.04, "bob_amp": 0.05,  "squash_amp": 0.20, "lag_amp": 0.05, "lean_amp": 0.02, "body_h": 0.8},   # jelly wobble
	"splitter_small": {"step_hz": 2.4, "waddle_amp": 0.05, "bob_amp": 0.05, "squash_amp": 0.20, "lag_amp": 0.05, "lean_amp": 0.03, "body_h": 0.45},
	"warden":     {"step_hz": 0.7, "waddle_amp": 0.04, "bob_amp": 0.03,  "squash_amp": 0.06, "lag_amp": 0.03, "lean_amp": 0.03, "body_h": 1.98},  # measured march
	"burrower":   {"step_hz": 1.6, "waddle_amp": 0.16, "bob_amp": 0.02,  "squash_amp": 0.05, "lag_amp": 0.14, "lean_amp": 0.08, "body_h": 0.8},   # slither
	"totem":      {},  # static
	"hollow_sexton": {"step_hz": 0.4, "waddle_amp": 0.02, "bob_amp": 0.10, "squash_amp": 0.0, "lag_amp": 0.05, "lean_amp": 0.02, "float_mix": 1.0, "body_h": 3.8},   # drifts
	# 2026-12-18: the Broodmother family, the centipede and the treasure goblin
	"broodmother": {"step_hz": 0.9, "waddle_amp": 0.05, "bob_amp": 0.03, "squash_amp": 0.18, "lag_amp": 0.05, "lean_amp": 0.02, "body_h": 1.2},   # heavy jelly wobble
	"brood_spawn": {"step_hz": 1.4, "waddle_amp": 0.05, "bob_amp": 0.04, "squash_amp": 0.2, "lag_amp": 0.05, "lean_amp": 0.02, "body_h": 0.76},
	"brood_mite":  {"step_hz": 2.6, "waddle_amp": 0.06, "bob_amp": 0.05, "squash_amp": 0.2, "lag_amp": 0.05, "lean_amp": 0.03, "body_h": 0.5},
	"centipede_head": {"step_hz": 2.0, "waddle_amp": 0.06, "bob_amp": 0.012, "squash_amp": 0.0, "lag_amp": 0.03, "lean_amp": 0.03, "body_h": 0.8},   # each segment has its own phase: the body ripples
	"centipede_body": {"step_hz": 2.0, "waddle_amp": 0.12, "bob_amp": 0.012, "squash_amp": 0.0, "lag_amp": 0.0, "lean_amp": 0.0, "body_h": 0.55},
	"centipede_tail": {"step_hz": 2.0, "waddle_amp": 0.12, "bob_amp": 0.012, "squash_amp": 0.0, "lag_amp": 0.0, "lean_amp": 0.0, "body_h": 0.55},
	"treasure_goblin": {"step_hz": 3.2, "waddle_amp": 0.12, "bob_amp": 0.06, "squash_amp": 0.1, "lag_amp": 0.05, "lean_amp": 0.05, "body_h": 1.1},   # scampers
	"brute_king": {"step_hz": 0.5, "waddle_amp": 0.04, "bob_amp": 0.05,  "squash_amp": 0.10, "lag_amp": 0.03, "lean_amp": 0.03, "body_h": 3.7},
}

## The Hollow Sexton's three soul-wisps are a separate small mesh (hollow_sexton_wisp) that orbits him instead of being baked
## into his body. Wisp k (0..2) at time `clock`: transform relative to the Sexton's feet (a slow weaving orbit, each at its own
## height, spinning on its own axis). Presentation only; the renderer and the model viewer share it.
const SEXTON_WISPS := 3
static func sexton_wisp(k: int, clock: float) -> Transform3D:
	var a := clock * 0.85 + k * TAU / 3.0
	var r := 2.15 + 0.18 * sin(clock * 1.3 + k * 2.1)
	var y := 1.15 + 0.95 * k + 0.28 * sin(clock * 1.7 + k * 2.4)
	var sc := 1.5 + 0.1 * sin(clock * 3.1 + k)
	return Transform3D(Basis(Vector3.UP, clock * 2.2 + k * 1.7) * Basis.from_scale(Vector3.ONE * sc), Vector3(sin(a) * r, y, cos(a) * r))

static func material_for(model: String, base: ShaderMaterial) -> ShaderMaterial:
	var m := base.duplicate() as ShaderMaterial
	var p: Dictionary = PARAMS.get(model, {})
	for k in p:
		m.set_shader_parameter(k, p[k])
	if model == "hollow_sexton" and float(m.get_shader_parameter("rim_strength")) > 0.0:
		m.set_shader_parameter("rim_color", Vector3(0.8, 0.55, 1.0))   # lilac rim on the boss layer instead of the pink elite glow (keeps the plum coat)
		m.set_shader_parameter("rim_strength", 0.3)
	if model == "treasure_goblin" and float(m.get_shader_parameter("rim_strength")) > 0.0:
		m.set_shader_parameter("rim_color", Vector3(1.0, 0.8, 0.25))   # a gold rim on the elite layer instead of the pink one
		m.set_shader_parameter("rim_strength", 0.55)
	return m
