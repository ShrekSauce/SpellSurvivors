extends Node3D
## Spell Survivors VFX library. Meant to become an autoload named `Vfx` (do not give this script a class_name).
##
##   Vfx.play("bolt_hit", Vector2(3, 4), {"color": def.color, "level": 3})   # sim ground pos or Vector3
##
## One-shot effects are pooled (all nodes are built up front, play() only resets and restarts them).
## Looping/long things (MultiMesh bolts, orbit shards, dash trail) come from the make_* factories.
## Nothing here reads Sim: callers pass positions/colours, so clients can play host events.
##
## Common params (all optional):
##   color: Color      tint (default per effect)
##   size: float       overall scale multiplier
##   intensity: float  brightness + particle count (1 = normal)
##   level: int        spell level 1..N; scales size by +12%/level and intensity by +16%/level
##   dir: Vector2      facing in sim space (muzzle/dash)
##   radius: float     ground radius (nova, rings)
##   height: float     y offset (default per effect)

const Meshes := preload("res://vfx/vfx_meshes.gd")
const SH := "res://vfx/shaders/"

# ---- Palette: player spells are cool and bright, enemies are orange-red ----
# Hex values from art/concepts/vfx/VFX_GUIDE.md (base / glow)
const COL_BOLT := Color("53ECFF")      # glow E5FFFF, dark 3653AC
const COL_ORBIT := Color("BA96FF")     # glow F6EEFF, dark 7654D8
const COL_NOVA := Color("75DFFF")      # glow E5FFFF, dark 447ACE
const COL_XP := Color("62FFD6")        # glow F2FFEF, dark 148E87 (xp + level up)
const COL_DASH := Color("699FFF")      # glow D9EEFF, dark 3642A6
const COL_BLINK := Color("8EA2FF")     # blink puffs: periwinkle with a cream flash
const COL_DODGE := Color("D8C8FF")     # dodge puff: pale lilac
const COL_ENEMY := Color("FF5235")     # hot FFA650, dark 892D39
const COL_FIRE := Color("FF8A2A")      # fireball: blast, pool, embers
const COL_SHOCK := Color("FFE95A")     # chain spark arcs
const COL_THORN := Color("7CE05A")     # thornline spikes
const COL_DEATH := Color("B9A7C7")     # glow FFF1D5, chunks 52445F

## Camera pitch used to tilt "camera facing" rings. Match CameraRig.pitch_deg.
var cam_pitch_deg := 50.0

class Slot extends RefCounted:
	var root: Node3D
	var parts: Array[GPUParticles3D] = []
	var pms: Array[ParticleProcessMaterial] = []
	var mults: Array[Color] = []
	var anim_mi: Array[MeshInstance3D] = []
	var anim_mat: Array[ShaderMaterial] = []
	var anim_delay: Array[float] = []
	var anim_dur: Array[float] = []
	var anim_scale: Array[Vector3] = []   # x = radius factor (xz), y = size factor (height), z = unused
	var anim_tilt: Array[bool] = []       # tilt to face the camera
	var anim_tint_mult: Array[Color] = []
	var dur := 0.5
	var radius := 1.0
	var height := 0.5
	var age := 0.0
	var active := false
	var default_color := Color.WHITE
	var on_play: Callable
	var no_root_scale := false   # radius-driven effects (nova): size comes from params.radius only
	var fixed: Array[bool] = []   # part ignores the play() tint (uses its own mult)
	var crystals := PackedInt32Array()   # particle indices that are chunky white crystals: cut harder in a crowd
	var var_dur := false          # play() may pass `dur` (zones): the slot and its first animated quad last that long

## 0..1: how crowded the screen is (VfxDirector sets it from the enemy count). Player VFX thin out as it rises so the
## late-game white crystal wall never hides enemies and telegraphs: fewer particles, lower alpha.
var crowd := 0.0
const CROWD_RATIO_CUT := 0.5     # at crowd 1 particle counts are halved ...
const CROWD_CRYSTAL_CUT := 0.55  # ... crystals lose another 55% ...
const CROWD_ALPHA_CUT := 0.4     # ... and everything is 40% more transparent
const TELEGRAPH_NEAR := 3.0      # player VFX within this far of a hostile telegraph / zone are dimmed
const TELEGRAPH_ALPHA := 0.45
const TELEGRAPH_RATIO := 0.6

var _pools := {}      # name -> Array[Slot]
var _cursor := {}     # name -> int
var _active: Array[Slot] = []
var _build := {}      # name -> Callable(Slot)
var _counts := {}     # name -> pool size

# shared resources
var _quad: QuadMesh
var _plane: PlaneMesh
var _spark: ArrayMesh
var _chunk: ArrayMesh
var _puff: ArrayMesh
var _crystal: ArrayMesh
var _m_dot: ShaderMaterial
var _m_star: ShaderMaterial
var _m_burst: ShaderMaterial
var _wedge: ArrayMesh
var _m_flare: ShaderMaterial
var _m_spark: ShaderMaterial
var _m_ice: ShaderMaterial
var _m_chunk: ShaderMaterial
var _m_puff: ShaderMaterial
var _m_ghost: ShaderMaterial
var _sh_ring: Shader
var _sh_frost: Shader
var _sh_column: Shader
var _sh_facet: Shader
var _sh_glow: Shader
var _sh_trail: Shader
var _sh_pool: Shader
var _sh_beam: Shader
var _beam_mesh: ArrayMesh
var _beams: Array = []          # Beam pool (see play_beam)
var _beam_cursor := 0
var _sh_ray: Shader
var _ray_mesh: ArrayMesh
var _glaive_mesh: ArrayMesh

# ------------------------------------------------------------------ setup

func _ready() -> void:
	_make_shared()
	_register()
	for n in _build:
		var arr: Array[Slot] = []
		for i in _counts[n]:
			arr.append(_build[n].call())
		_pools[n] = arr
		_cursor[n] = 0
	_make_beams()
	# warm every pooled effect once off-screen so shader pipelines compile before gameplay
	for n in _pools:
		play(n, Vector3(0, -50, 0), {})
	play_beam(Vector2(0, 0), Vector2(0, 1), {"height": -50.0})

func _make_shared() -> void:
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	_plane = PlaneMesh.new()
	_plane.size = Vector2(2, 2)
	_spark = Meshes.spark()
	_chunk = Meshes.chunk()
	_puff = Meshes.puff()
	_crystal = Meshes.crystal(5, 0.3)
	_sh_ring = load(SH + "shockwave_ring.gdshader")
	_sh_frost = load(SH + "frost_ground.gdshader")
	_sh_column = load(SH + "light_column.gdshader")
	_sh_facet = load(SH + "facet.gdshader")
	_sh_glow = load(SH + "glow_particle.gdshader")
	_sh_trail = load(SH + "orbit_trail.gdshader")
	_sh_pool = load(SH + "fire_pool.gdshader")
	_sh_beam = load(SH + "arc_beam.gdshader")
	_sh_ray = load(SH + "spirit_beam.gdshader")
	_m_dot = _glow_mat(0, 0.9)
	_m_star = _glow_mat(1, 0.9)
	_m_flare = _glow_mat(2, 0.9)
	_m_burst = _glow_mat(3, 0.8)
	_wedge = Meshes.wedge(5, 0.2)
	_m_spark = _facet_mat({"contrast": 0.25, "emission": 0.9, "rim_amount": 0.4, "rim_power": 1.5})
	_m_ice = _facet_mat({"contrast": 0.55, "emission": 0.15, "rim_amount": 0.7, "rim_power": 2.2, "rim_color": Color(0.8, 0.95, 1)})
	_m_chunk = _facet_mat({"contrast": 0.6, "emission": 0.0, "tumble": 9.0})
	_m_puff = _facet_mat({"contrast": 0.42, "emission": 0.0, "rim_amount": 0.18, "rim_power": 2.0, "rim_color": Color(1, 0.95, 1)})
	_m_ghost = ShaderMaterial.new()
	_m_ghost.shader = load(SH + "ghost.gdshader")

func _glow_mat(shape: int, hdr: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _sh_glow
	m.set_shader_parameter("shape", shape)
	m.set_shader_parameter("hdr", hdr)
	return m

func _facet_mat(p: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _sh_facet
	for k in p:
		m.set_shader_parameter(k, p[k])
	return m

# ------------------------------------------------------------------ small builders

func _curve(pts: Array) -> CurveTexture:
	var c := Curve.new()
	for p in pts:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t

## Colour ramp for a particle: array of [offset, Color].
func _ramp(stops: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for s in stops:
		offs.append(s[0])
		cols.append(s[1])
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

const FADE := [[0.0, Color(1, 1, 1, 1)], [0.55, Color(1, 1, 1, 0.85)], [1.0, Color(1, 1, 1, 0.0)]]
const POP := [Vector2(0, 0.0), Vector2(0.18, 1.0), Vector2(1, 0.0)]
const BLOB := [Vector2(0, 0.35), Vector2(0.3, 1.0), Vector2(0.75, 0.9), Vector2(1, 0.0)]
const SHRINK := [Vector2(0, 1.0), Vector2(0.65, 0.9), Vector2(1, 0.0)]

func _pm() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.color_ramp = _ramp(FADE)
	return pm

func _new_slot(dur: float, radius := 1.0, height := 0.5, color := Color.WHITE) -> Slot:
	var s := Slot.new()
	s.root = Node3D.new()
	s.root.visible = false
	s.dur = dur
	s.radius = radius
	s.height = height
	s.default_color = color
	add_child(s.root)
	return s

func _emit(s: Slot, amount: int, life: float, mesh: Mesh, mat: Material, pm: ParticleProcessMaterial,
		mult := Color.WHITE, explosiveness := 1.0, offset := Vector3.ZERO, local := true) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = GraphicsPreset.vfx_amount(amount)
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = explosiveness
	p.emitting = false
	p.local_coords = local
	p.fixed_fps = 0
	p.interpolate = false
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.material_override = mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 14, 24))
	p.position = offset
	s.root.add_child(p)
	s.parts.append(p)
	s.pms.append(pm)
	s.mults.append(mult)
	s.fixed.append(false)
	return p

func _anim(s: Slot, mat: ShaderMaterial, dur: float, delay := 0.0, scale := Vector3(1, 1, 1),
		tilt := false, y := 0.0, tint_mult := Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = y
	if tilt:
		mi.rotation_degrees.x = 90.0 - cam_pitch_deg
	mi.visible = false
	s.root.add_child(mi)
	s.anim_mi.append(mi)
	s.anim_mat.append(mat)
	s.anim_delay.append(delay)
	s.anim_dur.append(dur)
	s.anim_scale.append(scale)
	s.anim_tilt.append(tilt)
	s.anim_tint_mult.append(tint_mult)
	return mi

func _ring_mat(p: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _sh_ring
	for k in p:
		m.set_shader_parameter(k, p[k])
	return m

# ------------------------------------------------------------------ effect definitions

func _reg(name: String, count: int, builder: Callable) -> void:
	_build[name] = builder
	_counts[name] = count

func _register() -> void:
	_reg("bolt_muzzle", 16, _b_muzzle)
	_reg("bolt_hit", 32, _b_hit)
	_reg("orbit_hit", 24, _b_orbit_hit)
	_reg("orbit_seed", 6, _b_orbit_seed)
	_reg("nova_cast", 6, _b_nova)
	_reg("hit_tick", 32, _b_hit_tick)
	_reg("death_poof", 28, _b_death)
	_reg("xp_twinkle", 16, _b_twinkle)
	_reg("xp_pickup", 16, _b_pickup)
	_reg("level_up", 4, _b_levelup)
	_reg("dash_burst", 6, _b_dash_burst)
	_reg("dash_land", 6, _b_dash_land)
	_reg("blink_out", 6, _b_blink_out)
	_reg("blink_in", 6, _b_blink_in)
	_reg("dodge_puff", 8, _b_dodge_puff)
	_reg("enemy_orb_burst", 24, _b_orb_burst)
	_reg("landing_slam", 2, _b_slam)
	_reg("fire_blast", 10, _b_fire_blast)
	_reg("fire_pool", 6, _b_fire_pool)
	_reg("thorn_spike", 24, _b_thorn)
	_reg("zone_pool", 10, _b_zone)
	_reg("strike", 12, _b_strike)
	_reg("fused_burst", 2, _b_fused)
	_reg("evolve_burst", 2, _b_evolve)

func _sparks(s: Slot, n: int, life: float, vmin: float, vmax: float, spread: float, dir: Vector3, size: float,
		damp := 8.0, grav := Vector3.ZERO, mult := Color.WHITE, mesh: Mesh = null, mat: Material = null) -> GPUParticles3D:
	var pm := _pm()
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.damping_min = damp * 0.7
	pm.damping_max = damp * 1.3
	pm.gravity = grav
	pm.particle_flag_align_y = true
	pm.scale_min = size * 0.7
	pm.scale_max = size * 1.3
	pm.scale_curve = _curve(SHRINK)
	return _emit(s, n, life, mesh if mesh else _spark, mat if mat else _m_spark, pm, mult)

## Faceted chips (small crystals) thrown out of a point.
func _chips(s: Slot, n: int, life: float, vmin: float, vmax: float, size: float, mult := Color.WHITE,
		mat: Material = null, grav := Vector3(0, -9, 0), mesh: Mesh = null) -> GPUParticles3D:
	var pm := _pm()
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.8, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0.0)]])
	pm.direction = Vector3(0, 0.5, 0)
	pm.spread = 150.0
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.damping_min = 2.0
	pm.damping_max = 3.5
	pm.gravity = grav
	pm.scale_min = size * 0.7
	pm.scale_max = size * 1.3
	pm.scale_curve = _curve(SHRINK)
	var p := _emit(s, n, life, mesh if mesh else _crystal, mat if mat else _m_ice, pm, mult)
	return p

func _flash(s: Slot, mat: Material, life: float, size: float, mult := Color.WHITE, offset := Vector3.ZERO) -> GPUParticles3D:
	var pm := _pm()
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = size
	pm.scale_max = size
	pm.scale_curve = _curve(POP)
	return _emit(s, 1, life, _quad, mat, pm, mult, 1.0, offset)

func _fixed(s: Slot) -> void:
	s.fixed[s.fixed.size() - 1] = true

## Upright ice wedges around/over a spot. Used by nova (ring), dash launch/land.
func _wedges(s: Slot, n: int, life: float, size_min: float, size_max: float, delay_frac := 0.0) -> GPUParticles3D:
	var pm := _pm()
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.8, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0.0)]])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_height = 0.0
	pm.emission_ring_radius = 1.0
	pm.emission_ring_inner_radius = 0.9
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 0.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = size_min
	pm.scale_max = size_max
	pm.scale_curve = _curve([Vector2(0, 0.0), Vector2(delay_frac, 0.0), Vector2(delay_frac + 0.15, 1.0), Vector2(0.8, 1.0), Vector2(1, 0.0)])
	return _emit(s, n, life, _wedge, _m_ice, pm, Color(0.62, 0.85, 1.0))

func _b_muzzle() -> Slot:
	var s := _new_slot(0.35, 1.0, 1.0, COL_BOLT)
	_flash(s, _m_star, 0.12, 1.1, Color(1, 1, 1), Vector3(0, 0, -0.1))      # 0 ms staff spark
	_flash(s, _m_burst, 0.2, 1.9, Color(1, 1, 1), Vector3(0, 0, -0.45))     # 45 ms cast flash
	_sparks(s, 8, 0.22, 7.0, 13.0, 24.0, Vector3(0, 0, -1), 0.5, 7.0)
	_chips(s, 5, 0.3, 2.0, 5.5, 0.22, Color(1, 1, 1), null, Vector3.ZERO)
	return s

func _b_hit() -> Slot:
	var s := _new_slot(0.55, 1.0, 1.0, COL_BOLT)
	_flash(s, _m_burst, 0.26, 2.6)                                          # 220 ms angular impact star
	_flash(s, _m_flare, 0.14, 1.8, Color(0.9, 1, 1))
	_sparks(s, 8, 0.3, 4.0, 9.0, 180.0, Vector3(0, 0.3, 0), 0.5, 5.5, Vector3(0, -5, 0))
	_chips(s, 8, 0.42, 2.5, 7.0, 0.26)                                      # 310 ms fading chips
	_anim(s, _ring_mat({"thick": 0.14, "grow": 0.7}), 0.3, 0.0, Vector3(0.9, 1, 1), true)
	return s

func _b_hit_tick() -> Slot:
	# a plain "enemy was hit" tick: ivory flash + three flicks, no ring (cheap, play it often)
	var s := _new_slot(0.22, 1.0, 0.9, Color(1.0, 0.945, 0.835))
	_flash(s, _m_burst, 0.14, 1.9)
	_sparks(s, 4, 0.16, 3.0, 6.0, 160.0, Vector3(0, 0.4, 0), 0.35, 7.0)
	return s

func _b_orbit_hit() -> Slot:
	var s := _new_slot(0.5, 1.0, 1.0, COL_ORBIT)
	_flash(s, _m_star, 0.3, 2.0)                                            # 460 ms contact sparkle
	_chips(s, 5, 0.4, 1.5, 4.0, 0.18, Color(1, 1, 1), null, Vector3(0, -2, 0), _spark)
	var pm := _pm()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 70.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.3
	pm.scale_max = 0.55
	pm.scale_curve = _curve(POP)
	_emit(s, 4, 0.45, _quad, _m_star, pm, Color.WHITE, 0.6)
	return s

func _b_orbit_seed() -> Slot:
	# the cast mark at the wizard's feet when the spell appears / is levelled
	var s := _new_slot(0.7, 1.4, 0.0, COL_ORBIT)
	_anim(s, _ring_mat({"teeth": 1.0, "teeth_n": 4.0, "thick": 0.07, "grow": 0.4, "solid": 0.0}), 0.7, 0.0, Vector3(1, 1, 1), false, 0.06)
	_anim(s, _ring_mat({"thick": 0.05, "grow": 0.4, "solid": 0.0, "seed": 1.0}), 0.6, 0.05, Vector3(0.6, 1, 1), false, 0.07)
	_flash(s, _m_star, 0.4, 1.3, Color(1, 1, 1), Vector3(0, 0.3, 0))
	return s

func _b_nova() -> Slot:
	var s := _new_slot(1.15, 5.0, 0.0, COL_NOVA)
	# thin glowing front, expanding for 0.4 s of its 0.75 s life
	_anim(s, _ring_mat({"teeth": 0.5, "teeth_n": 36.0, "wash": 0.0, "thick": 0.07, "solid": 0.0, "grow": 0.53}), 0.75, 0.0, Vector3(1, 1, 1), false, 0.1)
	_anim(s, _ring_mat({"thick": 0.03, "grow": 0.45, "solid": 0.0, "seed": 3.0}), 0.6, 0.0, Vector3(1, 1, 1), false, 0.12, Color(1, 1, 1))
	var fm := ShaderMaterial.new()
	fm.shader = _sh_frost
	fm.set_shader_parameter("grow", 0.36)
	_anim(s, fm, 1.1, 0.02, Vector3(1, 1, 1), false, 0.05)
	_flash(s, _m_burst, 0.2, 3.0, Color(1, 1, 1), Vector3(0, 0.6, 0))      # small chill ring/core at the wizard
	# 1: outward ice shards (velocity/emission set in on_play from the radius)
	var pm := _pm()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_height = 0.0
	pm.emission_ring_radius = 0.6
	pm.emission_ring_inner_radius = 0.2
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 28.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 4.5
	pm.damping_min = 4.5
	pm.damping_max = 5.5
	pm.gravity = Vector3(0, -10, 0)
	pm.particle_flag_align_y = true
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	pm.scale_curve = _curve([Vector2(0, 0.2), Vector2(0.15, 1.0), Vector2(0.7, 0.85), Vector2(1, 0.0)])
	_emit(s, 16, 0.6, _crystal, _m_ice, pm, Color(0.9, 1.0, 1.0))
	# 2: frost glitter
	var pm2 := _pm()
	pm2.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm2.emission_ring_axis = Vector3(0, 1, 0)
	pm2.emission_ring_height = 0.0
	pm2.emission_ring_radius = 4.0
	pm2.emission_ring_inner_radius = 0.5
	pm2.direction = Vector3(0, 1, 0)
	pm2.spread = 30.0
	pm2.initial_velocity_min = 0.3
	pm2.initial_velocity_max = 1.4
	pm2.gravity = Vector3.ZERO
	pm2.scale_min = 0.22
	pm2.scale_max = 0.45
	pm2.scale_curve = _curve(POP)
	_emit(s, 26, 0.8, _quad, _m_star, pm2, Color(0.9, 1, 1), 0.45, Vector3(0, 0.15, 0))
	# 3: big upright ice wedges crowning the ring: invisible until the front arrives (scale curve delay)
	_wedges(s, 18, 0.75, 1.1, 2.0, 0.35)
	s.crystals = PackedInt32Array([1, 3])   # the ice shards and the crown of big wedges
	s.on_play = _nova_play
	s.no_root_scale = true
	return s

func _nova_play(s: Slot, radius: float, _p: Dictionary) -> void:
	var shards := s.pms[1]
	shards.emission_ring_radius = radius * 0.22
	shards.emission_ring_inner_radius = radius * 0.05
	var v := radius * 4.2
	shards.initial_velocity_min = v * 0.6
	shards.initial_velocity_max = v * 1.0
	shards.radial_velocity_min = radius * 1.6
	shards.radial_velocity_max = radius * 2.6
	var glit := s.pms[2]
	glit.emission_ring_radius = radius * 0.9
	glit.emission_ring_inner_radius = radius * 0.15
	var wed := s.pms[3]
	wed.emission_ring_radius = radius * 0.97
	wed.emission_ring_inner_radius = radius * 0.93

func _b_death() -> Slot:
	var s := _new_slot(0.8, 1.0, 0.6, Color(0.55, 0.38, 0.53))
	_flash(s, _m_burst, 0.16, 2.4, Color(1.0, 0.945, 0.835), Vector3(0, 0.3, 0))   # ivory hit tick / flash
	# scalloped lavender toon puff: overlapping chunky flat-shaded blobs that pop out then shrink
	var pm := _pm()
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.85, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0.0)]])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3
	pm.direction = Vector3(0, 0.25, 0)
	pm.spread = 110.0
	pm.initial_velocity_min = 1.4
	pm.initial_velocity_max = 3.0
	pm.damping_min = 3.5
	pm.damping_max = 4.5
	pm.gravity = Vector3(0, 0.5, 0)
	pm.scale_min = 1.0
	pm.scale_max = 1.6
	pm.scale_curve = _curve(BLOB)
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	_emit(s, 12, 0.5, _puff, _m_puff, pm, Color(0.725 * 1.1, 0.655 * 1.1, 0.78 * 1.1))
	_fixed(s)
	# faceted plum chunks (enemy colour) that fly and fall
	var pm2 := _pm()
	pm2.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.85, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0.0)]])
	pm2.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm2.emission_sphere_radius = 0.2
	pm2.direction = Vector3(0, 1, 0)
	pm2.spread = 60.0
	pm2.initial_velocity_min = 3.5
	pm2.initial_velocity_max = 7.5
	pm2.gravity = Vector3(0, -20, 0)
	pm2.scale_min = 0.3
	pm2.scale_max = 0.55
	pm2.scale_curve = _curve([Vector2(0, 1.0), Vector2(0.8, 1.0), Vector2(1, 0.0)])
	_emit(s, 8, 0.65, _chunk, _m_chunk, pm2, Color(1.1, 1.0, 1.15))
	# ivory flicks
	_sparks(s, 4, 0.3, 3.0, 6.5, 100.0, Vector3(0, 1, 0), 0.4, 4.0, Vector3(0, -8, 0), Color(1.0, 0.945, 0.835))
	_fixed(s)
	# scalloped ground shock
	_anim(s, _ring_mat({"thick": 0.1, "grow": 0.8, "solid": 0.55, "teeth": 1.0, "teeth_n": 9.0}), 0.4, 0.0, Vector3(1.2, 1, 1), false, -0.45, Color(0.725, 0.655, 0.78))
	return s

func _b_twinkle() -> Slot:
	var s := _new_slot(0.55, 1.0, 0.45, COL_XP)
	_flash(s, _m_star, 0.5, 1.0)
	_flash(s, _m_dot, 0.3, 0.6, Color(1, 1, 1))
	return s

func _b_pickup() -> Slot:
	var s := _new_slot(0.6, 1.0, 0.6, COL_XP)
	_flash(s, _m_burst, 0.3, 2.6, Color(1, 1, 1))                        # 160 ms absorption star
	_flash(s, _m_flare, 0.2, 1.2)
	var pm := _pm()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 60.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 3.5
	pm.damping_min = 2.0
	pm.damping_max = 3.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.3
	pm.scale_max = 0.5
	pm.scale_curve = _curve(POP)
	_emit(s, 5, 0.5, _quad, _m_star, pm, Color.WHITE)
	_anim(s, _ring_mat({"thick": 0.14, "grow": 0.8}), 0.3, 0.0, Vector3(0.45, 1, 1), true)
	return s

func _b_levelup() -> Slot:
	var s := _new_slot(1.5, 3.2, 0.0, COL_XP)
	var cm := ShaderMaterial.new()
	cm.shader = _sh_column
	var col := _anim(s, cm, 1.2, 0.0, Vector3(0.1, 6.0, 0.1), false, 0.0)
	col.mesh = _column_mesh()
	_anim(s, _ring_mat({"thick": 0.09, "grow": 0.5, "solid": 0.0}), 0.9, 0.0, Vector3(1, 1, 1), false, 0.1)
	_anim(s, _ring_mat({"thick": 0.05, "grow": 0.5, "solid": 0.0, "seed": 2.0}), 0.8, 0.16, Vector3(0.7, 1, 1), false, 0.12, Color(1, 1, 1))
	_flash(s, _m_burst, 0.3, 2.6, Color(0.7, 1.0, 0.9), Vector3(0, 0.6, 0))
	# fading upward diamonds (facets) + sparkle motes
	var pm := _pm()
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.7, Color(1, 1, 1, 0.9)], [1.0, Color(1, 1, 1, 0.0)]])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_radius = 1.4
	pm.emission_ring_inner_radius = 0.3
	pm.emission_ring_height = 0.0
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 8.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 6.5
	pm.damping_min = 0.5
	pm.damping_max = 1.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.25
	pm.scale_max = 0.5
	pm.scale_curve = _curve(POP)
	_emit(s, 12, 1.0, _crystal, _m_ice, pm, Color(0.9, 1, 0.95), 0.5)
	var pm2 := _pm()
	pm2.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm2.emission_ring_axis = Vector3(0, 1, 0)
	pm2.emission_ring_radius = 1.0
	pm2.emission_ring_inner_radius = 0.1
	pm2.emission_ring_height = 0.0
	pm2.direction = Vector3(0, 1, 0)
	pm2.spread = 12.0
	pm2.initial_velocity_min = 2.0
	pm2.initial_velocity_max = 6.0
	pm2.gravity = Vector3.ZERO
	pm2.scale_min = 0.25
	pm2.scale_max = 0.5
	pm2.scale_curve = _curve(POP)
	_emit(s, 14, 1.0, _quad, _m_star, pm2, Color(1, 1, 1), 0.5)
	return s

func _column_mesh() -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = 1.0
	m.bottom_radius = 1.0
	m.height = 1.0
	m.radial_segments = 8
	m.rings = 1
	m.cap_top = false
	m.cap_bottom = false
	return m

func _b_dash_burst() -> Slot:
	# launch: push + burst. dir = travel direction; sparks shoot out backwards (local +Z)
	var s := _new_slot(0.4, 1.0, 0.5, COL_DASH)
	_flash(s, _m_flare, 0.14, 1.8)
	_anim(s, _ring_mat({"thick": 0.12, "grow": 0.8}), 0.32, 0.0, Vector3(0.9, 1, 1), false, 0.08)
	_sparks(s, 10, 0.26, 5.0, 10.0, 22.0, Vector3(0, 0.05, 1), 0.6, 6.0)
	_wedges(s, 5, 0.3, 0.7, 1.1, 0.0)
	s.on_play = _dash_play
	return s

func _b_dash_land() -> Slot:
	var s := _new_slot(0.4, 1.0, 0.0, COL_DASH)
	_anim(s, _ring_mat({"thick": 0.11, "grow": 0.7}), 0.35, 0.0, Vector3(1, 1, 1), false, 0.06)
	_wedges(s, 6, 0.32, 0.6, 1.0, 0.0)
	_sparks(s, 4, 0.22, 2.0, 4.5, 80.0, Vector3(0, 1, 0), 0.4, 5.0)
	s.on_play = _dash_play
	return s

## A scalloped toon puff of soft blobs thrown outward (the death-poof look, tinted): shared by the blink and dodge cues.
func _toon_puff(s: Slot, n: int, life: float, tint: Color, rad: float, vmin: float, vmax: float, up := 0.25) -> void:
	var pm := _pm()
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.8, Color(1, 1, 1, 0.9)], [1.0, Color(1, 1, 1, 0.0)]])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = rad
	pm.direction = Vector3(0, up, 0)
	pm.spread = 110.0
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.damping_min = 3.5
	pm.damping_max = 4.5
	pm.gravity = Vector3(0, 0.5, 0)
	pm.scale_min = 0.7
	pm.scale_max = 1.2
	pm.scale_curve = _curve(BLOB)
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	_emit(s, n, life, _puff, _m_puff, pm, tint)
	_fixed(s)

## Blink, where the wizard vanished: a cream flash, a periwinkle puff and a ring that closes in on the spot.
func _b_blink_out() -> Slot:
	var s := _new_slot(0.5, 1.2, 0.5, COL_BLINK)
	_flash(s, _m_flare, 0.18, 3.2, Color(1.0, 0.95, 0.85), Vector3(0, 0.5, 0))
	_toon_puff(s, 10, 0.4, Color(0.8, 0.86, 1.4), 0.35, 1.4, 2.8)
	_anim(s, _ring_mat({"thick": 0.1, "grow": 0.6}), 0.34, 0.0, Vector3(1, 1, 1), false, 0.05, Color(0.65, 0.72, 1.0) * 1.3)
	_sparks(s, 8, 0.3, 2.0, 5.0, 100.0, Vector3(0, 1, 0), 0.4, 5.0, Vector3.ZERO, Color(1.0, 0.95, 0.85))
	s.on_play = _dash_play
	return s

## Blink, where the wizard landed: a bigger ring pushed outward, a puff and a few sparks thrown up.
func _b_blink_in() -> Slot:
	var s := _new_slot(0.5, 1.4, 0.5, COL_BLINK)
	_flash(s, _m_flare, 0.16, 3.0, Color(0.9, 0.95, 1.0), Vector3(0, 0.5, 0))
	_toon_puff(s, 12, 0.45, Color(0.85, 0.9, 1.4), 0.45, 1.8, 3.6)
	_anim(s, _ring_mat({"thick": 0.12, "grow": 0.95}), 0.4, 0.0, Vector3(1, 1, 1), false, 0.06, Color(0.75, 0.82, 1.0) * 1.3)
	_sparks(s, 8, 0.32, 3.0, 6.5, 70.0, Vector3(0, 1, 0), 0.4, 5.0, Vector3(0, -6, 0), Color(1.0, 0.95, 0.85))
	s.on_play = _dash_play
	return s

## Dodge: a small pale lilac puff and a thin ring at the wizard's feet (no text).
func _b_dodge_puff() -> Slot:
	var s := _new_slot(0.4, 0.9, 0.4, COL_DODGE)
	_toon_puff(s, 6, 0.32, Color(0.86, 0.8, 1.15), 0.28, 1.0, 2.2)
	_anim(s, _ring_mat({"thick": 0.07, "grow": 0.7}), 0.28, 0.0, Vector3(0.9, 1, 1), false, 0.04, Color(0.85, 0.8, 1.0) * 1.2)
	_sparks(s, 4, 0.24, 2.0, 4.0, 80.0, Vector3(0, 1, 0), 0.3, 5.0, Vector3.ZERO, Color(1.0, 0.97, 1.0))
	return s

func _dash_play(s: Slot, radius: float, _p: Dictionary) -> void:
	for pm in s.pms:
		if pm.emission_shape == ParticleProcessMaterial.EMISSION_SHAPE_RING:
			pm.emission_ring_radius = radius * 0.6
			pm.emission_ring_inner_radius = radius * 0.4

## The run-start landing slam: a heavy cream shock ring, a cyan echo, a dust ring, flung turf chunks and
## crystal wedges around the rim. Size comes from `radius` only (the sim's landing_radius).
func _b_slam() -> Slot:
	var s := _new_slot(1.1, 5.0, 0.0, Color(1.0, 0.945, 0.835))
	s.no_root_scale = true
	_flash(s, _m_burst, 0.24, 4.2, Color(1, 1, 1), Vector3(0, 0.5, 0))
	_anim(s, _ring_mat({"teeth": 0.4, "teeth_n": 28.0, "wash": 0.5, "thick": 0.09, "solid": 0.0, "grow": 0.5}), 0.65, 0.0, Vector3(1, 1, 1), false, 0.1)
	_anim(s, _ring_mat({"thick": 0.04, "grow": 0.42, "solid": 0.0, "seed": 2.0}), 0.55, 0.06, Vector3(0.72, 1, 1), false, 0.12, Color(0.33, 0.93, 1.0) * 1.4)
	# dust ring: puffs thrown outward along the ground
	var pm := _pm()
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.7, Color(1, 1, 1, 0.9)], [1.0, Color(1, 1, 1, 0.0)]])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_height = 0.0
	pm.emission_ring_radius = 1.0
	pm.emission_ring_inner_radius = 0.3
	pm.direction = Vector3(0, 0.15, 0)
	pm.spread = 180.0
	pm.flatness = 0.85
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 9.0
	pm.damping_min = 3.0
	pm.damping_max = 4.0
	pm.gravity = Vector3(0, 0.8, 0)
	pm.scale_min = 1.1
	pm.scale_max = 2.0
	pm.scale_curve = _curve(BLOB)
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	_emit(s, 16, 0.8, _puff, _m_puff, pm, Color(0.85, 0.82, 0.76))
	_fixed(s)
	# turf / stone chunks flung up and out
	var pm2 := _pm()
	pm2.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.85, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0.0)]])
	pm2.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm2.emission_ring_axis = Vector3(0, 1, 0)
	pm2.emission_ring_height = 0.0
	pm2.emission_ring_radius = 1.0
	pm2.emission_ring_inner_radius = 0.2
	pm2.direction = Vector3(0, 1, 0)
	pm2.spread = 55.0
	pm2.initial_velocity_min = 5.0
	pm2.initial_velocity_max = 10.0
	pm2.gravity = Vector3(0, -22, 0)
	pm2.scale_min = 0.3
	pm2.scale_max = 0.6
	pm2.scale_curve = _curve([Vector2(0, 1.0), Vector2(0.8, 1.0), Vector2(1, 0.0)])
	_emit(s, 14, 0.75, _chunk, _m_chunk, pm2, Color(0.75, 0.7, 0.6))
	_fixed(s)
	_wedges(s, 12, 0.8, 0.7, 1.3, 0.25)
	s.on_play = _slam_play
	return s

func _slam_play(s: Slot, radius: float, _p: Dictionary) -> void:
	var dust := s.pms[1] # parts: 0 flash, 1 dust, 2 chunks, 3 wedges
	dust.emission_ring_radius = radius * 0.35
	dust.emission_ring_inner_radius = radius * 0.1
	dust.initial_velocity_min = radius * 0.9
	dust.initial_velocity_max = radius * 1.9
	var chunks := s.pms[2]
	chunks.emission_ring_radius = radius * 0.3
	chunks.emission_ring_inner_radius = radius * 0.05
	chunks.radial_velocity_min = radius * 0.4
	chunks.radial_velocity_max = radius * 1.1
	var wed := s.pms[3]
	wed.emission_ring_radius = radius * 0.97
	wed.emission_ring_inner_radius = radius * 0.93

func _b_orb_burst() -> Slot:
	var s := _new_slot(0.65, 1.0, 0.9, COL_ENEMY)
	_flash(s, _m_burst, 0.26, 3.4, Color(1.0, 0.65, 0.31))                 # jagged red impact
	_flash(s, _m_burst, 0.2, 2.0, Color(1.0, 0.9, 0.6))
	_fixed(s)
	_chips(s, 9, 0.4, 2.0, 6.5, 0.24, Color(1.0, 0.6, 0.3), _m_spark, Vector3(0, -7, 0), _chunk)  # ember chips
	_fixed(s)
	# dissolving embers drifting up
	var pm := _pm()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 50.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.18
	pm.scale_max = 0.34
	pm.scale_curve = _curve(POP)
	_emit(s, 8, 0.6, _quad, _m_dot, pm, Color(1.0, 0.65, 0.31), 0.5)
	_fixed(s)
	# dark-red claw ground mark (hostile, opaque-ish; the player's rings are always bright additive cyan/violet)
	_anim(s, _ring_mat({"thick": 0.1, "grow": 0.7, "solid": 0.9, "teeth": 1.0, "teeth_n": 7.0}), 0.45, 0.0, Vector3(1.0, 1, 1), false, -0.84, Color(0.537, 0.176, 0.224) * 2.0)
	return s

# ------------------------------------------------------------------ fire / lightning / nature effects

## Scales every particle node of a slot with the radius param (default radius = the slot's own).
func _scale_parts(s: Slot, radius: float, _p: Dictionary) -> void:
	var k := clampf(radius / s.radius, 0.5, 2.5)
	for part in s.parts:
		part.scale = Vector3.ONE * k

## Fireball impact: hot flash, expanding ring, ember sparks and scorched chips. radius = blast radius.
func _b_fire_blast() -> Slot:
	var s := _new_slot(0.8, 2.0, 0.3, COL_FIRE)
	_flash(s, _m_burst, 0.3, 4.2, Color(1.0, 0.85, 0.55), Vector3(0, 0.6, 0))
	_fixed(s)
	_flash(s, _m_flare, 0.22, 3.0, Color(1.0, 0.95, 0.8), Vector3(0, 0.5, 0))
	_fixed(s)
	_sparks(s, 14, 0.5, 3.0, 8.0, 70.0, Vector3(0, 1, 0), 0.5, 3.0, Vector3(0, -6, 0))
	_chips(s, 7, 0.5, 2.5, 6.5, 0.3, Color(1.0, 0.6, 0.3), _m_spark, Vector3(0, -9, 0), _chunk)
	_fixed(s)
	_anim(s, _ring_mat({"thick": 0.14, "grow": 0.4, "solid": 0.0, "wash": 0.5}), 0.55, 0.0, Vector3(1, 1, 1), false, 0.1)
	_anim(s, _ring_mat({"thick": 0.05, "grow": 0.35, "solid": 0.0, "seed": 2.0}), 0.45, 0.0, Vector3(0.8, 1, 1), false, 0.12, Color(1, 1, 1))
	s.on_play = _scale_parts
	s.no_root_scale = true
	return s

## Burning pool: a flickering ground disc plus rising embers for the whole duration (dur is set per play).
func _b_fire_pool() -> Slot:
	var s := _new_slot(2.2, 2.0, 0.05, COL_FIRE)
	var pmat := ShaderMaterial.new()
	pmat.shader = _sh_pool
	_anim(s, pmat, 2.0, 0.0, Vector3(1, 1, 1), false, 0.06)
	var pm := _pm()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_height = 0.0
	pm.emission_ring_radius = 1.6
	pm.emission_ring_inner_radius = 0.0
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 20.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.25
	pm.scale_max = 0.5
	pm.scale_curve = _curve(POP)
	var em := _emit(s, 18, 0.8, _quad, _m_star, pm, Color(1.0, 0.65, 0.3), 0.0, Vector3(0, 0.1, 0))
	em.one_shot = false
	_fixed(s)
	s.on_play = _scale_parts
	s.no_root_scale = true
	return s

## A lingering ground zone (steam mist, frost field, ice spikes, vine fire): a tinted disc plus drifting motes.
## Pass `dur` (seconds) and `radius`; the colour comes from the spell.
func _b_zone() -> Slot:
	var s := _new_slot(3.0, 2.0, 0.05, Color(0.8, 0.9, 1.0))
	var pmat := ShaderMaterial.new()
	pmat.shader = _sh_pool
	pmat.set_shader_parameter("warm", 0.0)
	_anim(s, pmat, 3.0, 0.0, Vector3(1, 1, 1), false, 0.06)
	var pm := _pm()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_height = 0.0
	pm.emission_ring_radius = 1.6
	pm.emission_ring_inner_radius = 0.0
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.2
	pm.scale_max = 0.45
	pm.scale_curve = _curve(POP)
	var em := _emit(s, 12, 1.0, _quad, _m_star, pm, Color(1, 1, 1), 0.0, Vector3(0, 0.1, 0))
	em.one_shot = false
	s.on_play = _scale_parts
	s.no_root_scale = true
	s.var_dur = true
	return s

## Lightning bolt from the sky onto one spot: a bright vertical column, a flash and a few sparks.
func _b_strike() -> Slot:
	var s := _new_slot(0.45, 1.0, 0.0, COL_SHOCK)
	var cm := ShaderMaterial.new()
	cm.shader = _sh_column
	var col := _anim(s, cm, 0.35, 0.0, Vector3(0.12, 7.0, 0.12), false, 0.0)
	col.mesh = _column_mesh()
	_flash(s, _m_burst, 0.25, 2.4, Color(1, 1, 0.85), Vector3(0, 0.5, 0))
	_sparks(s, 8, 0.35, 2.0, 5.5, 70.0, Vector3(0, 1, 0), 0.35, 3.0, Vector3(0, -6, 0))
	_anim(s, _ring_mat({"thick": 0.12, "grow": 0.5, "solid": 0.0}), 0.3, 0.0, Vector3(0.5, 1, 1), false, 0.1)
	return s

## FUSED!: a tall gold column, three staggered rings, a huge flash and a fountain of gold crystals and stars.
func _b_fused() -> Slot:
	var s := _new_slot(2.2, 4.0, 0.0, Color(1.0, 0.82, 0.25))
	var cm := ShaderMaterial.new()
	cm.shader = _sh_column
	var col := _anim(s, cm, 1.6, 0.0, Vector3(0.22, 10.0, 0.22), false, 0.0)
	col.mesh = _column_mesh()
	_anim(s, _ring_mat({"thick": 0.12, "grow": 0.6, "solid": 0.0}), 1.1, 0.0, Vector3(1.7, 1, 1), false, 0.1)
	_anim(s, _ring_mat({"thick": 0.07, "grow": 0.5, "solid": 0.0, "seed": 2.0}), 1.0, 0.2, Vector3(1.2, 1, 1), false, 0.12, Color(1, 1, 1))
	_anim(s, _ring_mat({"thick": 0.05, "grow": 0.5, "solid": 0.0, "seed": 4.0}), 0.9, 0.4, Vector3(0.8, 1, 1), false, 0.14, Color(1, 0.9, 0.6))
	_flash(s, _m_burst, 0.6, 7.0, Color(1.0, 0.92, 0.6), Vector3(0, 0.9, 0))
	_flash(s, _m_flare, 0.4, 5.0, Color(1, 1, 1), Vector3(0, 0.9, 0))
	_fixed(s)
	_sparks(s, 26, 0.9, 4.0, 11.0, 80.0, Vector3(0, 1, 0), 0.6, 3.0, Vector3(0, -8, 0))
	var pm := _pm()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_radius = 1.6
	pm.emission_ring_inner_radius = 0.3
	pm.emission_ring_height = 0.0
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 14.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 9.0
	pm.damping_min = 0.6
	pm.damping_max = 1.2
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.3
	pm.scale_max = 0.7
	pm.scale_curve = _curve(POP)
	_emit(s, 22, 1.4, _crystal, _m_ice, pm, Color(1.0, 0.9, 0.5), 0.5)
	_fixed(s)
	var pm2 := _pm()
	pm2.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm2.emission_ring_axis = Vector3(0, 1, 0)
	pm2.emission_ring_radius = 1.2
	pm2.emission_ring_inner_radius = 0.1
	pm2.emission_ring_height = 0.0
	pm2.direction = Vector3(0, 1, 0)
	pm2.spread = 20.0
	pm2.initial_velocity_min = 2.0
	pm2.initial_velocity_max = 8.0
	pm2.gravity = Vector3.ZERO
	pm2.scale_min = 0.3
	pm2.scale_max = 0.7
	pm2.scale_curve = _curve(POP)
	_emit(s, 24, 1.4, _quad, _m_star, pm2, Color(1, 1, 1), 0.5)
	s.on_play = _scale_parts
	s.no_root_scale = true
	return s

## EVOLVED!: like FUSED! but prismatic: white core, cyan / magenta / yellow rings, and a ring of rising stars.
func _b_evolve() -> Slot:
	var s := _new_slot(2.2, 4.0, 0.0, Color(1, 1, 1))
	var cm := ShaderMaterial.new()
	cm.shader = _sh_column
	var col := _anim(s, cm, 1.6, 0.0, Vector3(0.2, 10.0, 0.2), false, 0.0)
	col.mesh = _column_mesh()
	_anim(s, _ring_mat({"thick": 0.12, "grow": 0.6, "solid": 0.0}), 1.1, 0.0, Vector3(1.7, 1, 1), false, 0.1, Color(0.5, 1.0, 1.0))
	_anim(s, _ring_mat({"thick": 0.09, "grow": 0.5, "solid": 0.0, "seed": 2.0}), 1.0, 0.18, Vector3(1.3, 1, 1), false, 0.12, Color(1.0, 0.5, 1.0))
	_anim(s, _ring_mat({"thick": 0.07, "grow": 0.5, "solid": 0.0, "seed": 4.0}), 0.9, 0.36, Vector3(0.9, 1, 1), false, 0.14, Color(1.0, 1.0, 0.5))
	_flash(s, _m_burst, 0.6, 7.5, Color(1, 1, 1), Vector3(0, 0.9, 0))
	_flash(s, _m_flare, 0.4, 5.5, Color(1, 1, 1), Vector3(0, 0.9, 0))
	_sparks(s, 20, 0.9, 4.0, 10.0, 80.0, Vector3(0, 1, 0), 0.5, 3.0, Vector3(0, -8, 0))
	var pm2 := _pm()
	pm2.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm2.emission_ring_axis = Vector3(0, 1, 0)
	pm2.emission_ring_radius = 1.6
	pm2.emission_ring_inner_radius = 0.2
	pm2.emission_ring_height = 0.0
	pm2.direction = Vector3(0, 1, 0)
	pm2.spread = 10.0
	pm2.initial_velocity_min = 3.0
	pm2.initial_velocity_max = 9.0
	pm2.gravity = Vector3.ZERO
	pm2.scale_min = 0.35
	pm2.scale_max = 0.8
	pm2.scale_curve = _curve(POP)
	_emit(s, 28, 1.5, _quad, _m_star, pm2, Color(1, 1, 1), 0.4)
	s.on_play = _scale_parts
	s.no_root_scale = true
	return s

## One thorn spike erupting from the ground: a few upright green cones and flying dirt.
func _b_thorn() -> Slot:
	var s := _new_slot(0.75, 0.8, 0.0, COL_THORN)
	var pm := _pm()
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 1)], [0.85, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0.0)]])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 0.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.8
	pm.scale_max = 1.35
	pm.scale_curve = _curve([Vector2(0, 0.0), Vector2(0.12, 1.0), Vector2(0.65, 1.0), Vector2(1, 0.0)])
	_emit(s, 4, 0.7, _wedge, _m_ice, pm, Color(0.28, 0.8, 0.2))
	_fixed(s)
	_chips(s, 6, 0.4, 1.5, 3.8, 0.2, Color(0.6, 0.42, 0.25), _m_chunk, Vector3(0, -10, 0), _chunk)
	_fixed(s)
	_anim(s, _ring_mat({"thick": 0.12, "grow": 0.5, "solid": 0.0}), 0.35, 0.0, Vector3(0.7, 1, 1), false, 0.08)
	return s

class Beam extends RefCounted:
	var mi: MeshInstance3D
	var mat: ShaderMaterial
	var age := 99.0
	var dur := 0.2

## Two crossing zig-zag ribbons along -Z, 1 long (scale z for the length). UV.x across, UV.y along.
func _make_beam_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 8
	var jitter := [0.0, 0.14, -0.1, 0.16, -0.13, 0.1, -0.12, 0.08, 0.0]
	var w := 0.11
	for ribbon in 2:
		for k in segs:
			var z0 := -float(k) / segs
			var z1 := -float(k + 1) / segs
			var o0: float = jitter[k] if ribbon == 0 else jitter[(k + 4) % 9]
			var o1: float = jitter[k + 1] if ribbon == 0 else jitter[(k + 5) % 9]
			if k == 0:
				o0 = 0.0
			if k == segs - 1:
				o1 = 0.0
			var a := Vector3(0, 0, 0)
			var b := Vector3(0, 0, 0)
			var c := Vector3(0, 0, 0)
			var d := Vector3(0, 0, 0)
			if ribbon == 0: # flat ribbon: width along X, zig-zag along X
				a = Vector3(o0 - w, 0, z0); b = Vector3(o0 + w, 0, z0)
				c = Vector3(o1 - w, 0, z1); d = Vector3(o1 + w, 0, z1)
			else:           # upright ribbon: width along Y, zig-zag along Y
				a = Vector3(0, o0 - w, z0); b = Vector3(0, o0 + w, z0)
				c = Vector3(0, o1 - w, z1); d = Vector3(0, o1 + w, z1)
			var v0 := float(k) / segs
			var v1 := float(k + 1) / segs
			for q in [[a, 0.0, v0], [b, 1.0, v0], [c, 0.0, v1], [b, 1.0, v0], [d, 1.0, v1], [c, 0.0, v1]]:
				st.set_uv(Vector2(q[1], q[2]))
				st.add_vertex(q[0])
	return st.commit()

func _make_beams() -> void:
	_beam_mesh = _make_beam_mesh()
	for i in 20:
		var b := Beam.new()
		b.mat = ShaderMaterial.new()
		b.mat.shader = _sh_beam
		b.mi = MeshInstance3D.new()
		b.mi.mesh = _beam_mesh
		b.mi.material_override = b.mat
		b.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.mi.visible = false
		add_child(b.mi)
		_beams.append(b)

## Plays a lightning link from `from` to `to` (sim ground positions). Params: color, height, dur, intensity.
## Pooled (oldest is recycled), no allocation. Returns false if the link is degenerate.
func play_beam(from: Vector2, to: Vector2, params: Dictionary = {}) -> bool:
	var d := to - from
	var dist := d.length()
	if dist < 0.05:
		return false
	var b: Beam = _beams[_beam_cursor]
	_beam_cursor = (_beam_cursor + 1) % _beams.size()
	var h: float = params.get("height", 1.1)
	b.mi.position = Vector3(from.x, h, from.y)
	b.mi.rotation = Vector3(0, atan2(-d.x, -d.y), 0)
	b.mi.scale = Vector3(1, 1, dist)
	b.dur = params.get("dur", 0.22)
	b.age = 0.0
	b.mat.set_shader_parameter("tint", params.get("color", COL_SHOCK))
	b.mat.set_shader_parameter("intensity", params.get("intensity", 1.0))
	b.mat.set_shader_parameter("t", 0.0)
	b.mi.visible = true
	return true

func _update_beams(delta: float) -> void:
	for b in _beams:
		if b.age > b.dur:
			continue
		b.age += delta
		if b.age >= b.dur:
			b.mi.visible = false
		else:
			b.mat.set_shader_parameter("t", b.age / b.dur)

# ------------------------------------------------------------------ playback

## Play a pooled one-shot effect. `position` is a sim Vector2 (ground) or a world Vector3.
## Returns true if it started (false for unknown names).
func play(effect: String, position: Variant, params: Dictionary = {}) -> bool:
	var pool: Array = _pools.get(effect, [])
	if pool.is_empty():
		return false
	var s: Slot = null
	var n := pool.size()
	var c: int = _cursor[effect]
	for k in n:
		var cand: Slot = pool[(c + k) % n]
		if not cand.active:
			s = cand
			_cursor[effect] = (c + k + 1) % n
			break
	if s == null: # all busy: steal the oldest (round robin)
		s = pool[c]
		_cursor[effect] = (c + 1) % n
	_start(s, position, params)
	return true

func _start(s: Slot, position: Variant, p: Dictionary) -> void:
	var lvl: int = p.get("level", 1)
	var size: float = p.get("size", 1.0) * (1.0 + 0.2 * (lvl - 1))
	var inten: float = p.get("intensity", 1.0) * (1.0 + 0.2 * (lvl - 1))
	var tint: Color = p.get("color", s.default_color)
	var pos3: Vector3
	if position is Vector2:
		pos3 = Vector3(position.x, p.get("height", s.height), position.y)
	else:
		pos3 = position
		if p.has("height"):
			pos3.y = p["height"]
	var root := s.root
	root.position = pos3
	var d: Variant = p.get("dir", null)
	if d is Vector2 and d != Vector2.ZERO:
		root.rotation = Vector3(0, atan2(-d.x, -d.y), 0)
	else:
		root.rotation = Vector3.ZERO
	root.scale = Vector3.ONE if s.no_root_scale else Vector3.ONE * size
	var radius: float = p.get("radius", s.radius)
	if s.on_play.is_valid():
		s.on_play.call(s, radius, p)
	var ratio := clampf(0.5 * inten + 0.1, 0.25, 1.0)
	var alpha := 1.0 - CROWD_ALPHA_CUT * crowd
	var cut := 1.0 - CROWD_RATIO_CUT * crowd
	if position is Vector2 and not p.get("hostile", false) and _near_telegraph(position):
		alpha *= TELEGRAPH_ALPHA
		cut *= TELEGRAPH_RATIO
	ratio *= cut
	var rgb_scale := Color(inten, inten, inten, alpha)
	root.visible = true
	for i in s.parts.size():
		var pm := s.pms[i]
		pm.color = (s.mults[i] if s.fixed[i] else tint * s.mults[i]) * rgb_scale
		var part := s.parts[i]
		part.amount_ratio = clampf(ratio * (1.0 - CROWD_CRYSTAL_CUT * crowd if i in s.crystals else 1.0), 0.06, 1.0)
		part.restart()
		part.emitting = true
	for i in s.anim_mi.size():
		var mat := s.anim_mat[i]
		mat.set_shader_parameter("tint", tint * s.anim_tint_mult[i])
		mat.set_shader_parameter("intensity", inten * alpha)
		mat.set_shader_parameter("t", 0.0)
		var sc := s.anim_scale[i]
		var rr := radius * sc.x / 0.9
		s.anim_mi[i].scale = Vector3(rr, sc.y if sc.y != 1.0 else 1.0, rr)
		if s.anim_delay[i] > 0.0:
			s.anim_mi[i].visible = false
		else:
			s.anim_mi[i].visible = true
	if s.var_dur:
		var dd: float = p.get("dur", 3.0)
		s.dur = dd
		s.anim_dur[0] = dd
	s.age = 0.0
	if not s.active:
		s.active = true
		_active.append(s)

## True when `at` (sim ground position) is within TELEGRAPH_NEAR of a hostile telegraph, zone or line.
func _near_telegraph(at: Vector2) -> bool:
	var hz := Sim.hazards
	if hz == null:
		return false
	for i in hz.count:
		var r: float = hz.radius[i] + TELEGRAPH_NEAR
		if hz.kind[i] == HazardManager.Kind.LINE:
			var d: Vector2 = hz.dir[i]
			var t := clampf((at - hz.pos[i]).dot(d), 0.0, hz.length[i])
			if at.distance_squared_to(hz.pos[i] + d * t) < r * r:
				return true
		elif at.distance_squared_to(hz.pos[i]) < r * r:
			return true
	return false

func _process(delta: float) -> void:
	_update_beams(delta)
	var i := _active.size() - 1
	while i >= 0:
		var s: Slot = _active[i]
		s.age += delta
		for a in s.anim_mi.size():
			var t := (s.age - s.anim_delay[a]) / s.anim_dur[a]
			var mi := s.anim_mi[a]
			if t < 0.0 or t > 1.0:
				mi.visible = false
			else:
				mi.visible = true
				s.anim_mat[a].set_shader_parameter("t", t)
		if s.age >= s.dur:
			s.active = false
			s.root.visible = false
			for p in s.parts:
				p.emitting = false
			_active[i] = _active[_active.size() - 1]
			_active.pop_back()
		i -= 1

## Number of pooled effects currently playing (for debug/stress).
func active_count() -> int:
	return _active.size()

## Helper: scaling hooks for a spell level -> params dictionary.
static func level_params(level: int, color: Color) -> Dictionary:
	return {"level": level, "color": color}

# ------------------------------------------------------------------ MultiMesh projectile factories

const MM_STRIDE := 20 # 12 transform + 4 color + 4 custom floats

## MultiMeshInstance3D for player bolts. Fill with write_bolt(). Colour per instance.
func make_bolt_multimesh(capacity := 256) -> MultiMeshInstance3D:
	return _make_mm("bolt_mm.gdshader", capacity)

## MultiMeshInstance3D for hostile orbs (same buffer layout as bolts).
func make_enemy_orb_multimesh(capacity := 256) -> MultiMeshInstance3D:
	return _make_mm("enemy_orb_mm.gdshader", capacity)

func _make_mm(shader: String, capacity: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _plane
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	var mat := ShaderMaterial.new()
	mat.shader = load(SH + shader)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.custom_aabb = AABB(Vector3(-60, -2, -60), Vector3(120, 8, 120))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi

## Writes instance `i` into a PackedFloat32Array laid out for MM_STRIDE floats per instance.
## pos: world position (y = height), dir: sim-space travel direction (Vector2, any length),
## size ~0.25 (player bolt) / 0.3 (orb), intensity 1 = normal, phase random 0..1, tail_mul stretches the trail.
static func write_bolt(buf: PackedFloat32Array, i: int, pos: Vector3, dir: Vector2, color: Color,
		size := 0.38, intensity := 1.0, phase := 0.0, tail_mul := 1.0) -> void:
	var l := dir.length()
	var dx := 0.0
	var dz := 1.0
	if l > 0.0001:
		dx = dir.x / l
		dz = dir.y / l
	var o := i * MM_STRIDE
	# basis X = (dz,0,-dx), Y = up, Z = (dx,0,dz)
	buf[o] = dz;  buf[o + 1] = 0.0; buf[o + 2] = dx;  buf[o + 3] = pos.x
	buf[o + 4] = 0.0; buf[o + 5] = 1.0; buf[o + 6] = 0.0; buf[o + 7] = pos.y
	buf[o + 8] = -dx; buf[o + 9] = 0.0; buf[o + 10] = dz; buf[o + 11] = pos.z
	buf[o + 12] = color.r; buf[o + 13] = color.g; buf[o + 14] = color.b; buf[o + 15] = intensity
	buf[o + 16] = size; buf[o + 17] = phase; buf[o + 18] = tail_mul; buf[o + 19] = 0.0

## Per-level helper for bolt appearance: returns {size, intensity, tail_mul}.
static func bolt_level(level: int) -> Dictionary:
	return {"size": 0.38 * (1.0 + 0.12 * (level - 1)), "intensity": 1.0 + 0.1 * (level - 1), "tail_mul": 1.0 + 0.18 * (level - 1)}

# ------------------------------------------------------------------ persistent pieces

## Faceted glowing crystal shard with halo, for Arcane Orbit. Add it where the sim shard is.
## `size` is the shard's radius in world units (def.radius_at(level)).
func make_orbit_shard(color := COL_ORBIT, size := 0.55) -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = Meshes.crystal2(6, 0.3)
	var m := ShaderMaterial.new()
	m.shader = _sh_facet
	m.set_shader_parameter("base", color * 0.8)
	m.set_shader_parameter("contrast", 0.75)
	m.set_shader_parameter("emission", 0.12)
	m.set_shader_parameter("pulse", 0.35)
	m.set_shader_parameter("rim_amount", 0.35)
	m.set_shader_parameter("rim_power", 2.0)
	m.set_shader_parameter("rim_color", Color(color.r * 0.3 + 0.7, color.g * 0.3 + 0.7, color.b * 0.3 + 0.7))
	m.set_shader_parameter("spin", 2.6)
	mi.material_override = m
	mi.scale = Vector3.ONE * size * 1.6
	mi.rotation_degrees = Vector3(0, 0, 28) # floating, tilted double-ended crystal
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var glow := MeshInstance3D.new()
	glow.mesh = _quad
	var gm := ShaderMaterial.new()
	gm.shader = _sh_glow
	gm.set_shader_parameter("shape", 0)
	gm.set_shader_parameter("hdr", 0.45)
	gm.set_shader_parameter("tint", color)
	glow.material_override = gm
	glow.scale = Vector3.ONE * size * 3.4
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow)
	return root

## Orbit trail ribbon centred on the orbit pivot (the player). `radius` = orbit distance.
## `shard_angle` rotation: set trail.rotation.y = -angle (sim angle a puts the shard at (cos a, sin a) in x/z).
## arc: radians of tail behind the shard. arc >= TAU gives the faint full circle.
func make_orbit_trail(radius: float, color := COL_ORBIT, arc := 1.1, width := 0.2, full_circle := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Meshes.ribbon_arc(TAU if full_circle else arc, width / maxf(radius, 0.1) * 1.0, 48 if full_circle else 24)
	var m := ShaderMaterial.new()
	m.shader = _sh_trail
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("intensity", 0.22 if full_circle else 1.2)
	m.set_shader_parameter("fade_pow", 0.0 if full_circle else 1.7)
	m.set_shader_parameter("base_alpha", 1.0 if full_circle else 0.0)
	mi.material_override = m
	mi.scale = Vector3(radius, 1.0, radius)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## A straight glowing ray (Spirit Beam) as a persistent node: drive it every frame with place_ray().
func make_ray(color := Color(0.95, 0.55, 1.0)) -> MeshInstance3D:
	if _ray_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for upright in 1: # one flat quad: a crossed upright one makes depth edges the look post-process outlines
			var a := Vector3(-0.5, 0, 0)
			var b := -a
			for q in [[a, 0.0, 0.0], [b, 1.0, 0.0], [a + Vector3(0, 0, -1), 0.0, 1.0],
					[b, 1.0, 0.0], [b + Vector3(0, 0, -1), 1.0, 1.0], [a + Vector3(0, 0, -1), 0.0, 1.0]]:
				st.set_uv(Vector2(q[1], q[2]))
				st.add_vertex(q[0])
		_ray_mesh = st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = _ray_mesh
	var m := ShaderMaterial.new()
	m.shader = _sh_ray
	m.set_shader_parameter("tint", color)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	return mi

## Positions a make_ray() node: from a sim ground point along `dir` (sim Vector2), `t` = beam life 0..1.
func place_ray(mi: MeshInstance3D, from: Vector2, dir: Vector2, length: float, width: float, t: float,
		intensity := 1.0, height := 1.0) -> void:
	mi.position = Vector3(from.x, height, from.y)
	mi.rotation = Vector3(0, atan2(-dir.x, -dir.y), 0)
	var pinch := 0.6 + 0.4 * sin(clampf(t * 3.0, 0.0, 1.0) * PI * 0.5)
	mi.scale = Vector3(width * 2.3 * pinch, width * 2.3 * pinch, length)
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("t", t)
	m.set_shader_parameter("intensity", intensity)
	mi.visible = true

## Spinning crescent blade (Moon Glaive) lying flat; `size` = blade radius in world units. Spin it with rotation.y.
func make_glaive(color := Color(0.88, 0.93, 1.0), size := 0.75) -> Node3D:
	if _glaive_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 14
		var span := deg_to_rad(150.0)
		for k in segs:
			var pts := []
			for e in 2:
				var th := -span + 2.0 * span * float(k + e) / segs
				var inner := 1.0 - 0.62 * cos(th / span * PI * 0.5)
				pts.append([Vector3(cos(th), 0, sin(th)), Vector3(cos(th), 0, sin(th)) * inner])
			var o0: Vector3 = pts[0][0]; var i0: Vector3 = pts[0][1]
			var o1: Vector3 = pts[1][0]; var i1: Vector3 = pts[1][1]
			for q in [[o0, 1.0], [o1, 1.0], [i0, 0.0], [o1, 1.0], [i1, 0.0], [i0, 0.0]]:
				st.set_color(Color(1, 1, 1, 1).lerp(Color(0.55, 0.65, 0.85, 1), 1.0 - q[1]))
				st.add_vertex(q[0])
		_glaive_mesh = st.commit()
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _glaive_mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	mi.material_override = m
	mi.scale = Vector3.ONE * size * 0.85
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var glow := MeshInstance3D.new()
	glow.mesh = _quad
	var gm := ShaderMaterial.new()
	gm.shader = _sh_glow
	gm.set_shader_parameter("shape", 0)
	gm.set_shader_parameter("hdr", 0.4)
	gm.set_shader_parameter("tint", color)
	glow.material_override = gm
	glow.scale = Vector3.ONE * size * 2.4
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow)
	return root

## A soft glowing orb (Wisp Familiar): billboard glow plus a bright core. `size` ~0.5.
func make_wisp(color := Color(0.4, 1.0, 0.8), size := 0.5) -> Node3D:
	var root := Node3D.new()
	for layer in 2:
		var q := MeshInstance3D.new()
		q.mesh = _quad
		var gm := ShaderMaterial.new()
		gm.shader = _sh_glow
		gm.set_shader_parameter("shape", 0)
		gm.set_shader_parameter("hdr", 0.8 if layer == 0 else 1.0)
		gm.set_shader_parameter("tint", color if layer == 0 else color.lerp(Color.WHITE, 0.5))
		q.material_override = gm
		q.scale = Vector3.ONE * size * (3.4 if layer == 0 else 1.5)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(q)
	return root

## Wizard dash afterimage + speed streaks. Parent it to the player view (or anywhere) and call
## set_active(true/false) while dashing; set_dir(Vector2) to orient the streaks.
func make_dash_trail(color := COL_DASH) -> Node3D:
	var t := DashTrail.new()
	var pm := ParticleProcessMaterial.new()
	pm.color = color * Color(0.7, 0.7, 0.8, 0.8)
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0.9)], [1.0, Color(1, 1, 1, 0.0)]])
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.0
	pm.scale_min = 1.0
	pm.scale_max = 1.0
	pm.scale_curve = _curve([Vector2(0, 1.0), Vector2(1, 0.8)])
	var ghosts := GPUParticles3D.new()
	ghosts.amount = GraphicsPreset.vfx_amount(10)
	ghosts.lifetime = 0.34
	ghosts.local_coords = false
	ghosts.emitting = false
	ghosts.process_material = pm
	ghosts.draw_pass_1 = Meshes.wizard_ghost()
	ghosts.material_override = _m_ghost
	ghosts.visibility_aabb = AABB(Vector3(-20, -4, -20), Vector3(40, 10, 40))
	ghosts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.add_child(ghosts)
	var pm2 := ParticleProcessMaterial.new()
	pm2.color = color * Color(1.6, 1.6, 1.6, 1)
	pm2.color_ramp = _ramp(FADE)
	pm2.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm2.emission_box_extents = Vector3(0.45, 0.7, 0.1)
	pm2.direction = Vector3(0, 0, 1)
	pm2.spread = 5.0
	pm2.initial_velocity_min = 4.0
	pm2.initial_velocity_max = 9.0
	pm2.damping_min = 3.0
	pm2.damping_max = 5.0
	pm2.gravity = Vector3.ZERO
	pm2.particle_flag_align_y = true
	pm2.scale_min = 0.9
	pm2.scale_max = 1.8
	pm2.scale_curve = _curve(SHRINK)
	var streaks := GPUParticles3D.new()
	streaks.amount = GraphicsPreset.vfx_amount(18)
	streaks.lifetime = 0.28
	streaks.local_coords = false
	streaks.emitting = false
	streaks.process_material = pm2
	streaks.draw_pass_1 = _spark
	streaks.material_override = _m_spark
	streaks.position = Vector3(0, 0.9, 0)
	streaks.visibility_aabb = AABB(Vector3(-20, -4, -20), Vector3(40, 10, 40))
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.add_child(streaks)
	t.ghosts = ghosts
	t.streaks = streaks
	return t

class DashTrail extends Node3D:
	var ghosts: GPUParticles3D
	var streaks: GPUParticles3D
	func set_active(on: bool) -> void:
		ghosts.emitting = on
		streaks.emitting = on
	## Sim-space travel direction; the streaks shoot out behind it.
	func set_dir(d: Vector2) -> void:
		if d != Vector2.ZERO:
			rotation.y = atan2(-d.x, -d.y)
