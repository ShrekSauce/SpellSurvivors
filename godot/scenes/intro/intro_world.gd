class_name IntroWorld
extends Node3D
## The 3D set of the opening cutscene (scenes/intro/intro.gd drives it): the park at night, Orbit, the grass, the
## ring of red eyes, the camera. Everything is a pure function of the timeline `update(r, w, dt)`:
##   r = real timeline seconds (0..7), w = world time (slows down in beat 3), dt = world dt for the wizard rig.
## Beats: 1 grass-level push-in (0-2.5), 2 crane + eyes (2.5-4.5), 3 hero close-up + charge (4.5-5.8), 4 blast.
## Renderer tiers: Forward+/HIGH gets volumetric fog, glow and DOF; Mobile / LOW gets depth + height fog, additive
## sprites standing in for bloom, and no DOF. Nothing here needs a Forward+-only feature to look right.

const SH := "res://scenes/intro/"
const P := Vector3(6.0, 0.0, 24.0)       # where the wizard stands (a clearing of the park, dry ground)
const WIZ_SCALE := 1.5
const B2 := 2.5
const B3 := 4.5
const B4 := 5.5
const BLAST := 5.5                        # the staff fires; the white-out starts 0.38 s later so the hit is seen
const CHARGE_T0 := 4.55                   # the staff starts charging
const CHARGE_LEN := 0.95
const FRONT_R := 30.6                     # the shockwave front: radius F(t) = FRONT_R * (1 - (1 - t / FRONT_T)^3), see intro_*.gdshader
const FRONT_T := 0.42
const IDLE_SEED := 20261217               # the wizard rig idles identically on every launch
const MOON_DIR := Vector3(0.12, 0.3, -1.0)

var low := false
var forward_plus := true
var camera: Camera3D
var env: Environment
var attrs: CameraAttributesPractical
var wiz: Node3D
var anim: WizardAnim
var crystal_pos := Vector3.ZERO           # world position of the staff crystal (updated each frame)
var shake_trauma := 0.0                   # extra trauma from the owner (logo slam)

var _staff: MeshInstance3D
var _hand_r: Node3D
var _hand_l: Node3D
var _hat: Node3D
var _body: MeshInstance3D
var _staff_mat: ShaderMaterial
var _staff_rest: Transform3D
var _hand_r_rest: Transform3D
var _hand_l_rest: Transform3D
var _crystal_local := Vector3(0, 1, 0)
var _crystal_light: OmniLight3D
var _crystal_glow: MeshInstance3D
var _crystal_halo: MeshInstance3D
var _moon_light: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _glow_mats: Array[ShaderMaterial] = []
var _grass_mat: ShaderMaterial
var _eye_mat: ShaderMaterial
var _body_mats: Array[ShaderMaterial] = []
var _suck_mat: ShaderMaterial
var _fly_mat: ShaderMaterial
var _fly_mi: MeshInstance3D
var _ring_mi: MeshInstance3D
var _ring_mat: ShaderMaterial
var _burst_mi: MeshInstance3D
var _burst_mat: ShaderMaterial
var _enemy_count := 0
var _eye_count := 0
var _rng := RandomNumberGenerator.new()
var _eye_times := PackedFloat32Array()    # for the audio ticks
var _off: PackedStringArray = []
var _cloth: Array[Dictionary] = []        # secondary-motion cloth: hem tails, back mantle, hat-brim tips (see _build_cloth)
var _cloth_mat: ShaderMaterial

func _ready() -> void:
	low = GraphicsPreset.low()
	forward_plus = RenderingServer.get_current_rendering_method() == "forward_plus"
	for a in OS.get_cmdline_user_args():   # dev: --intro-off=vol,glow,grass,dof,enemies,post turns pieces off for look-dev
		if a.begins_with("--intro-off="):
			_off = a.substr(12).split(",")

# ------------------------------------------------------------------------------------------------ build

func build() -> void:
	_rng.seed = 20261217
	_build_environment()
	_build_lights()
	var park := ParkMap.new()
	add_child(park)
	_clear_props(park)
	_build_wizard()
	if not "grass" in _off:
		_build_grass()
	if not "enemies" in _off:
		_build_enemies()
	_build_sky()
	_build_particles()
	_build_blast()
	camera = Camera3D.new()
	camera.far = 700.0
	camera.near = 0.04
	camera.attributes = attrs
	add_child(camera)
	camera.current = true
	update(0.0, 0.0, 0.0)

func eye_times() -> PackedFloat32Array:
	return _eye_times

## Draws one frame of every material once so nothing compiles during the flash (called before the clock starts
## and again by the owner while the screen is still black).
func warm() -> void:
	for t in [0.0, B3 + 0.5, BLAST + 0.1]:
		update(t, t, 0.0)

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.008, 0.02, 0.06)
	sky_mat.sky_horizon_color = Color(0.05, 0.09, 0.2)
	sky_mat.ground_horizon_color = Color(0.03, 0.06, 0.12)
	sky_mat.ground_bottom_color = Color(0.01, 0.02, 0.04)
	sky_mat.sky_curve = 0.18
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.25, 0.44)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	# fog: depth fog + a low mist hugging the ground; volumetric light shafts only on Forward+ / HIGH
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.08, 0.17)
	env.fog_light_energy = 1.0
	env.fog_density = 0.028
	env.fog_sky_affect = 0.55
	env.fog_height = 1.0
	env.fog_height_density = 0.35
	if forward_plus and not low and not "vol" in _off:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.009
		env.volumetric_fog_albedo = Color(0.2, 0.28, 0.52)
		env.volumetric_fog_emission = Color(0.004, 0.008, 0.02)
		env.volumetric_fog_length = 48.0
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_detail_spread = 2.0
		env.volumetric_fog_ambient_inject = 0.4
	# glow (real bloom where it exists; the additive sprites carry the look elsewhere)
	if not low and not "glow" in _off:
		env.glow_enabled = true
		env.glow_intensity = 0.8
		env.glow_strength = 1.0
		env.glow_bloom = 0.06
		env.glow_hdr_threshold = 1.15
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		env.set_glow_level(3, 0.8)
		env.set_glow_level(5, 0.6)
	# grade: teal-blue shadows, slightly warmer highlights, crushed blacks
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.86
	env.adjustment_contrast = 1.14
	env.adjustment_saturation = 0.72
	env.adjustment_color_correction = _grade_lut()
	attrs = CameraAttributesPractical.new()
	if forward_plus and not low and not "dof" in _off:
		attrs.dof_blur_far_enabled = true
		attrs.dof_blur_near_enabled = true
		attrs.dof_blur_amount = 0.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _grade_lut() -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	g.colors = PackedColorArray([Color(0.0, 0.01, 0.04), Color(0.2, 0.3, 0.45), Color(0.62, 0.7, 0.8), Color(1.0, 0.96, 0.9)])
	var tex := GradientTexture1D.new()
	tex.gradient = g
	tex.width = 256
	return tex

func _build_lights() -> void:
	_moon_light = DirectionalLight3D.new()
	_moon_light.rotation_degrees = Vector3(-24, 172, 0)   # shines towards +Z: from behind the wizard (towards the first camera)
	_moon_light.light_color = Color(0.58, 0.7, 1.0)
	_moon_light.light_energy = 1.7
	_moon_light.shadow_enabled = true
	_moon_light.shadow_blur = 1.5
	_moon_light.directional_shadow_max_distance = 40.0
	_moon_light.light_volumetric_fog_energy = 1.0
	GraphicsPreset.tune_sun(_moon_light)
	add_child(_moon_light)
	_fill_light = DirectionalLight3D.new()                 # cold front fill so the wizard's back / front still read
	_fill_light.rotation_degrees = Vector3(-18, -12, 0)
	_fill_light.light_color = Color(0.78, 0.5, 1.0)
	_fill_light.light_energy = 0.36
	_fill_light.shadow_enabled = false
	_fill_light.light_volumetric_fog_energy = 0.0
	add_child(_fill_light)
	_crystal_light = OmniLight3D.new()
	_crystal_light.light_color = Color(0.35, 0.9, 1.0)
	_crystal_light.omni_range = 9.0
	_crystal_light.light_energy = 1.4
	_crystal_light.omni_attenuation = 1.4
	_crystal_light.shadow_enabled = false
	_crystal_light.light_volumetric_fog_energy = 1.0
	add_child(_crystal_light)

func _glow_mat(tint: Color, energy: float, shape := 0, mode := 0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH + "intro_glow.gdshader")
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("shape", shape)
	m.set_shader_parameter("mode", mode)
	_glow_mats.append(m)
	return m

func _quad(size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	return q

## Drops park props (trees, rocks, tufts) that would stand in the camera's way in beat 1 and the hero shot.
func _clear_props(park: Node3D) -> void:
	var lane := [P + Vector3(0.75, 0, 11.0), P + Vector3(0.5, 0, 8.0), P + Vector3(0.2, 0, 4.7)]
	for mmi in park.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := (mmi as MultiMeshInstance3D).multimesh
		if mm == null or mm.transform_format != MultiMesh.TRANSFORM_3D:
			continue
		var gt := (mmi as MultiMeshInstance3D).global_transform
		for i in mm.instance_count:
			var xf := mm.get_instance_transform(i)
			var wp := gt * xf.origin
			var kill := false
			for q in lane:
				if Vector2(wp.x - q.x, wp.z - q.z).length() < 4.0:
					kill = true
					break
			if Vector2(wp.x - P.x, wp.z - P.z).length() < 4.5:
				kill = true
			if kill:
				xf.basis = Basis.from_scale(Vector3.ONE * 0.0001)
				mm.set_instance_transform(i, xf)

func _build_wizard() -> void:
	var scene: PackedScene = load("res://models/wizard_orbit.tscn")
	wiz = scene.instantiate()
	wiz.scale = Vector3.ONE * WIZ_SCALE
	wiz.position = P
	add_child(wiz)
	anim = WizardAnim.new(wiz)
	anim.showoff_every = 1000.0
	anim.seed_idle(IDLE_SEED)
	_staff = wiz.find_child("Staff", true, false) as MeshInstance3D
	_hand_r = wiz.find_child("HandR", true, false)
	_hand_l = wiz.find_child("HandL", true, false)
	_hat = wiz.find_child("Hat", true, false)
	_body = wiz.find_child("Body", true, false) as MeshInstance3D
	_staff_rest = _staff.transform
	_hand_r_rest = _hand_r.transform
	_hand_l_rest = _hand_l.transform
	var aabb := _staff.mesh.get_aabb()
	_crystal_local = Vector3(aabb.get_center().x, aabb.end.y - 0.09, aabb.get_center().z)
	for mi in wiz.find_children("*", "MeshInstance3D", true, false):   # own materials so the crystal can charge
		var m := (mi as MeshInstance3D).get_active_material(0)
		if m is ShaderMaterial:
			var d := (m as ShaderMaterial).duplicate() as ShaderMaterial
			(mi as MeshInstance3D).set_surface_override_material(0, d)
			if mi == _staff:
				_staff_mat = d
	_build_cloth()
	# crystal bloom stand-ins: a soft glow and a wide halo (additive; the real glow adds to it where available)
	_crystal_glow = MeshInstance3D.new()
	_crystal_glow.mesh = _quad(0.9)
	_crystal_glow.material_override = _glow_mat(Color(0.4, 0.95, 1.0), 1.4)
	_crystal_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crystal_glow)
	_crystal_halo = MeshInstance3D.new()
	_crystal_halo.mesh = _quad(3.2)
	_crystal_halo.material_override = _glow_mat(Color(0.25, 0.7, 1.0), 0.35)
	_crystal_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crystal_halo)

# ---- cloth: a few jointed strips (hem tails, a back mantle, hat-brim tips) that lift and flutter with the charge ----
# Each strip is a chain of 1-3 links; a link is a small double-sided tapered quad hanging from its pivot (-Y). The
# pivot's local +X points away from the wizard, so rotation.z swings the tip outwards / upwards. All angles are pure
# functions of the timeline (the charge delayed per strip gives the ripple), so the cutscene stays deterministic.

func _cloth_link(length: float, w0: float, w1: float, c0: Color, c1: Color) -> ArrayMesh:
	var v := PackedVector3Array([Vector3(0, 0, -w0 * 0.5), Vector3(0, 0, w0 * 0.5), Vector3(0, -length, w1 * 0.5), Vector3(0, -length, -w1 * 0.5)])
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for side in 2:
		var n := Vector3(1, 0, 0) if side == 0 else Vector3(-1, 0, 0)
		var base := verts.size()
		for i in 4:
			verts.append(v[i])
			cols.append(c0 if i < 2 else c1)
			nrm.append(n)
			uv.append(Vector2.ZERO)
		if side == 0:
			idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
		else:
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## One strip: `parent` gets a pivot at `pos`, yawed so local +X points along `radial` (angle in the ground plane).
func _cloth_strip(parent: Node3D, kind: String, pos: Vector3, radial: float, links: int, length: float, w0: float, w1: float, c0: Color, c1: Color, delay: float, ph: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = -radial
	parent.add_child(root)
	var chain: Array[Node3D] = []
	var cur: Node3D = root
	for j in links:
		var lk := Node3D.new()
		lk.position = Vector3(0, -length if j > 0 else 0.0, 0)
		cur.add_child(lk)
		var mi := MeshInstance3D.new()
		var t0 := float(j) / links
		var t1 := float(j + 1) / links
		mi.mesh = _cloth_link(length, lerpf(w0, w1, t0), lerpf(w0, w1, t1), c0.lerp(c1, t0), c0.lerp(c1, t1))
		mi.material_override = _cloth_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lk.add_child(mi)
		chain.append(lk)
		cur = lk
	root.visible = false
	_cloth.append({"root": root, "links": chain, "kind": kind, "delay": delay, "ph": ph})

func _build_cloth() -> void:
	if "cloth" in _off:
		return
	_cloth_mat = _body.get_surface_override_material(0) as ShaderMaterial
	var rig: Node3D = _body.get_parent()
	var purple := Color("#7654D8")
	var blue := Color("#3653AC")
	var navy := Color("#2a3c8c")
	var n_hem := 7 if low else 11
	for k in n_hem:   # hem tails: the skirt lifts in an updraft
		var th := TAU * (float(k) + 0.5) / n_hem
		_cloth_strip(rig, "hem", Vector3(cos(th) * 0.3, 0.21, sin(th) * 0.255), th, 2, 0.14, 0.17, 0.1, purple.lightened(0.05), blue, 0.03 + 0.05 * fmod(k * 0.37, 1.0), fmod(k * 0.61, 1.0))
	var n_man := 6 if low else 9
	for k in n_man:   # mantle: a cloak around the shoulders (open at the front, -Z): the part the hero close-up can see
		var th := deg_to_rad(lerpf(-60.0, 240.0, float(k) / (n_man - 1)))   # sweeps round the back; 270 deg (the face) stays free
		_cloth_strip(rig, "mantle", Vector3(cos(th) * 0.19, 0.45, sin(th) * 0.165), th, 3, 0.13, 0.2, 0.13, purple.lightened(0.06), navy, 0.0 + 0.03 * fmod(k * 0.7, 1.0), fmod(k * 0.43 + 0.2, 1.0))
	var brim := Node3D.new()   # follows the hat; its tilt matches the hat mesh (baked 16 degrees)
	brim.position = Vector3(0, 0.0, 0.02)
	brim.rotation_degrees = Vector3(-16, 0, 0)
	_hat.add_child(brim)
	var n_brim := 8 if low else 14
	for k in n_brim:   # brim edge: small flaps that ripple
		var th := TAU * (float(k) + 0.5) / n_brim
		_cloth_strip(brim, "brim", Vector3(cos(th) * 0.35, -0.02, sin(th) * 0.35), th, 1, 0.07, 0.11, 0.08, blue.lightened(0.04), blue, 0.0 + 0.03 * fmod(k * 0.7, 1.0), fmod(k * 0.53 + 0.1, 1.0))

func _update_cloth(r: float, w: float) -> void:
	var shock := exp(-(r - BLAST) * 4.5) if r >= BLAST else 0.0
	for s in _cloth:
		var cd := smoother((r - CHARGE_T0 - float(s["delay"])) / CHARGE_LEN) if r < BLAST else 1.0
		var root: Node3D = s["root"]
		root.visible = cd > 0.004
		if not root.visible:
			continue
		var kind: String = s["kind"]
		var ph: float = s["ph"]
		root.scale = Vector3.ONE * clampf(cd * 5.0, 0.0, 1.0)
		var links: Array = s["links"]
		for j in links.size():
			var fl := sin(w * (7.0 + ph * 3.0) + ph * TAU + j * 1.1) * (0.03 + 0.16 * cd) * (1.0 + 0.5 * j)
			var a := 0.0
			match kind:
				"hem":
					a = (0.34 + 1.0 * cd + 0.5 * shock) if j == 0 else (0.1 + 0.65 * cd + 0.4 * shock)
				"mantle":
					a = (0.22 + 1.1 * cd + 0.5 * shock) if j == 0 else (0.1 + 0.7 * cd + 0.4 * shock)
					fl *= 1.4
				_:
					a = PI * 0.5 - 0.1 + 0.1 * cd + 0.3 * shock
					fl *= 1.2
			(links[j] as Node3D).rotation.z = a + fl

func _blade_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	var segs := 3
	for i in segs + 1:
		var h := float(i) / segs
		var w := 0.028 * (1.0 - h) * (1.0 - h * 0.15)
		v.append(Vector3(-w, h, h * h * 0.12))
		v.append(Vector3(w, h, h * h * 0.12))
	v.append(Vector3(0, 1.08, 0.14))
	for i in segs:
		var a := i * 2
		idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	var top := (segs + 1) * 2
	idx.append_array([segs * 2, segs * 2 + 1, top])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _build_grass() -> void:
	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = load(SH + "intro_grass.gdshader")
	_grass_mat.set_shader_parameter("moon_dir", MOON_DIR)
	_grass_mat.set_shader_parameter("center", P)
	var n := 650 if low else 2600
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _blade_mesh()
	mm.instance_count = n
	for i in n:
		var corridor := i < int(n * 0.3)   # the camera's path through the grass in beat 1 is the thickest
		var pos: Vector3
		if corridor:
			var z := _rng.randf_range(1.4, 11.5)
			var camx := lerpf(0.2, 0.75, clampf((z - 4.7) / 6.3, 0.0, 1.0))   # the camera's lane stays clear
			var side := -1.0 if _rng.randf() < 0.5 else 1.0
			pos = P + Vector3(camx + side * _rng.randf_range(0.5, 2.4), 0.0, z)
		else:
			var a := _rng.randf() * TAU
			var r := 1.0 + 9.0 * sqrt(_rng.randf())
			pos = P + Vector3(cos(a) * r, 0.0, sin(a) * r)
		var d := Vector2(pos.x - P.x, pos.z - P.z).length()
		var h := _rng.randf_range(0.4, 1.25) * (0.65 if d < 1.6 else 1.0)
		if _in_camera_lane(pos):
			h *= 0.22   # short grass where the camera travels (no bald patch, no blade in the lens)
		if d < 0.9:
			pos += Vector3(1.4, 0, 1.0)
		var wdt := _rng.randf_range(0.8, 1.5)
		var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis.from_scale(Vector3(wdt, h, wdt))
		b = b * Basis(Vector3.RIGHT, _rng.randf_range(-0.12, 0.12))
		mm.set_instance_transform(i, Transform3D(b, pos))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _grass_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 4.0
	add_child(mmi)

## The grass stays clear of where the camera travels (so blades frame the shot instead of smothering the lens).
func _in_camera_lane(pos: Vector3) -> bool:
	var q := pos - P
	var az := rad_to_deg(atan2(q.x, q.z))
	var rad := Vector2(q.x, q.z).length()
	# beat 1: the push-in lane (x ~ 0.2..0.75 off the wizard's axis, z 4.5..12) and the line of sight to the wizard
	if q.z > 3.5 and q.z < 12.5 and absf(q.x - lerpf(0.2, 0.75, clampf((q.z - 4.7) / 6.3, 0.0, 1.0))) < 0.75:
		return true
	# beat 2: the first part of the crane
	if az > -26.0 and az < 8.0 and rad > 3.6 and rad < 6.2:
		return true
	# beat 3: the hero close-up
	if az > 10.0 and az < 50.0 and rad > 1.2 and rad < 4.6:
		return true
	return false

func _build_sky() -> void:
	# the moon (behind the wizard, up and to the right) and a dome of stars
	var moon := MeshInstance3D.new()
	moon.mesh = _quad(72.0)
	moon.material_override = _glow_mat(Color(0.8, 0.9, 1.0), 1.5, 1)
	moon.position = P + Vector3(46.0, 118.0, -330.0)
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moon.extra_cull_margin = 1000.0
	add_child(moon)
	var n := 70 if low else 190
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _quad(1.0)
	mm.instance_count = n
	for i in n:
		var az := _rng.randf() * TAU
		var el := deg_to_rad(_rng.randf_range(8.0, 78.0))
		var dir := Vector3(cos(el) * sin(az), sin(el), -cos(el) * cos(az))
		var xf := Transform3D(Basis.from_scale(Vector3.ONE * _rng.randf_range(1.2, 3.4)), P + dir * 420.0)
		mm.set_instance_transform(i, xf)
		mm.set_instance_custom_data(i, Color(_rng.randf(), 1.0, 0.0, 0.0))
	var mat := _glow_mat(Color(0.75, 0.85, 1.0), 1.1, 2, 1)
	mat.set_shader_parameter("blink", 0.7)
	mat.set_shader_parameter("energy", 1.0)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 1000.0
	add_child(mmi)

func _point_field(n: int, mat: ShaderMaterial, size: float, sphere_r: float, center: Vector3, drift: float, y_lo: float, y_hi: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _quad(1.0)
	mm.instance_count = n
	for i in n:
		var p := center + Vector3(_rng.randf_range(-1, 1) * sphere_r, 0, _rng.randf_range(-1, 1) * sphere_r)
		p.y = _rng.randf_range(y_lo, y_hi)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		mm.set_instance_custom_data(i, Color(_rng.randf(), size * _rng.randf_range(0.6, 1.5), drift * _rng.randf_range(0.5, 1.3), 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 60.0
	add_child(mmi)
	return mmi

func _build_particles() -> void:
	# fireflies and dust motes drifting through the whole set
	var ff := _glow_mat(Color(0.75, 1.0, 0.55), 2.2, 0, 1)
	ff.set_shader_parameter("blink", 1.0)
	_point_field(26 if low else 70, ff, 0.17, 9.0, P + Vector3(0, 0, 3.5), 1.0, 0.3, 2.6)
	var dust := _glow_mat(Color(0.6, 0.75, 1.0), 0.5, 0, 1)
	dust.set_shader_parameter("blink", 0.2)
	_point_field(60 if low else 190, dust, 0.045, 7.0, P + Vector3(0, 0, 3.0), 0.8, 0.1, 4.2)
	# the charge: motes spiralling into the crystal
	_suck_mat = _glow_mat(Color(0.5, 0.95, 1.0), 2.6, 0, 2)
	_suck_mat.set_shader_parameter("k", 0.0)
	var n := 70 if low else 190
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _quad(1.0)
	mm.instance_count = n
	for i in n:
		var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 1.0), _rng.randf_range(-1, 1)).normalized()
		var rad := _rng.randf_range(1.0, 3.6)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, dir * rad))
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf_range(0.03, 0.095), _rng.randf(), _rng.randf() * 0.85))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _suck_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 60.0
	add_child(mmi)

func _build_blast() -> void:
	# the staff fires: a white-hot core that blooms, and the shockwave ring on the ground (vfx/shaders)
	_burst_mat = _glow_mat(Color(0.8, 0.97, 1.0), 0.0)
	_burst_mi = MeshInstance3D.new()
	_burst_mi.mesh = _quad(1.0)
	_burst_mi.material_override = _burst_mat
	_burst_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_burst_mi.visible = false
	add_child(_burst_mi)
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = load("res://vfx/shaders/shockwave_ring.gdshader")
	_ring_mat.set_shader_parameter("tint", Color(0.75, 0.95, 1.0, 1.0))
	_ring_mat.set_shader_parameter("intensity", 2.2)
	_ring_mat.set_shader_parameter("thick", 0.1)
	_ring_mat.set_shader_parameter("wash", 0.22)
	_ring_mi = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2, 2)
	_ring_mi.mesh = pm
	_ring_mi.material_override = _ring_mat
	_ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_mi.visible = false
	_ring_mi.position = P + Vector3(0, 0.12, 0)
	add_child(_ring_mi)

func _build_enemies() -> void:
	var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://models/manifest.json"))
	var types := ["ghoul", "imp", "brute", "bloater", "caster", "hexer", "charger", "spitter"]
	var n := 150 if low else 430
	var list: Array = []
	for i in n:
		var a := _rng.randf() * TAU
		var rad := 6.2 + 16.0 * pow(_rng.randf(), 0.95)
		if absf(angle_difference(a, PI / 2.0)) < 0.7 and rad < 15.0:
			rad = 15.0 + _rng.randf() * 7.0   # the camera starts inside the ring on the south side: keep its lane free of bodies
		var ty: int = _rng.randi() % types.size()
		if types[ty] == "brute" and _rng.randf() < 0.5:
			ty = 0
		# rank: eyes light up first in the arc ahead of the camera (north, towards +X), then everywhere else
		var arc := absf(angle_difference(a, -PI / 2.0 + 0.5)) / PI
		list.append({"a": a, "r": rad, "ty": ty, "rank": arc + _rng.randf() * 0.55,
			"s": _rng.randf_range(0.9, 1.25), "rnd": _rng.randf()})
	list.sort_custom(func(x, y): return x["rank"] < y["rank"])
	var per_type: Array = []
	for i in types.size():
		per_type.append([])
	_eye_times.resize(n)
	for i in n:
		var e: Dictionary = list[i]
		# eye-open times: a slow few, then dozens, then a flood (F(t) ~ ((t - 2.6) / 2.6)^2.4)
		var q: float = (float(i) + _rng.randf()) / n
		var t_on := 2.6 + 1.85 * pow(q, 1.0 / 2.2)
		e["on"] = t_on
		_eye_times[i] = t_on
		per_type[e["ty"]].append(e)
	# eyes: one MultiMesh, two dots per instance
	var eye_mesh := ArrayMesh.new()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for k in 2:
		var cx := -0.15 if k == 0 else 0.15
		var base := verts.size()
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			verts.append(Vector3(cx + c.x * 0.11, c.y * 0.11, 0.0))
			uvs.append(Vector2((c.x + 1.0) * 0.5, 1.0 - (c.y + 1.0) * 0.5))
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	eye_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var eyes := MultiMesh.new()
	eyes.transform_format = MultiMesh.TRANSFORM_3D
	eyes.use_custom_data = true
	eyes.mesh = eye_mesh
	eyes.instance_count = n
	_eye_mat = ShaderMaterial.new()
	_eye_mat.shader = load(SH + "intro_eyes.gdshader")
	_eye_mat.set_shader_parameter("center", P)
	_eye_mat.set_shader_parameter("energy", 3.8 if low else 3.2)   # no bloom on LOW: the eyes carry it themselves
	var body_shader: Shader = load(SH + "intro_enemy.gdshader")
	var ei := 0
	for ty in types.size():
		var arr_e: Array = per_type[ty]
		if arr_e.is_empty():
			continue
		var model: String = types[ty]
		var height := float(manifest.get(model, {}).get("height", 1.2))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = load("res://models/%s.mesh.res" % model)
		mm.instance_count = arr_e.size()
		for j in arr_e.size():
			var e: Dictionary = arr_e[j]
			var pos := P + Vector3(cos(e["a"]) * e["r"], 0.0, sin(e["a"]) * e["r"])
			var yaw := atan2(-(P.x - pos.x), -(P.z - pos.z)) + _rng.randf_range(-0.35, 0.35)   # forward (-Z) towards the wizard
			var sc: float = e["s"]
			var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * sc), pos)
			mm.set_instance_transform(j, xf)
			mm.set_instance_custom_data(j, Color(e["on"], e["rnd"], 0, 0))
			var fwd := -xf.basis.z.normalized()
			var eye_xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * sc * (0.9 + height * 0.35)),
				pos + Vector3(0, height * sc * 0.78, 0) + fwd * 0.26 * sc)
			eyes.set_instance_transform(ei, eye_xf)
			eyes.set_instance_custom_data(ei, Color(e["on"], e["rnd"], 0, 0))
			ei += 1
		var bm := ShaderMaterial.new()
		bm.shader = body_shader
		bm.set_shader_parameter("center", P)
		bm.set_shader_parameter("moon_dir", MOON_DIR)
		bm.set_shader_parameter("rim_k", 1.2 if low else 1.5)
		_body_mats.append(bm)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = bm
		mmi.extra_cull_margin = 30.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	eyes.visible_instance_count = ei
	_eye_count = ei
	_enemy_count = n
	var emi := MultiMeshInstance3D.new()
	emi.multimesh = eyes
	emi.material_override = _eye_mat
	emi.extra_cull_margin = 40.0
	emi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emi)

# ------------------------------------------------------------------------------------------------ timeline

static func smoother(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)

static func ease_out(x: float, p := 3.0) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), p)

## World-time speed: 1, dips to ~0.2 for the hero beat ("time briefly slows"), snaps back as the staff fires.
static func speed_at(r: float) -> float:
	if r < B3:
		return 1.0
	var down := smoother((r - B3) / 0.22)
	var up := smoother((r - (BLAST - 0.25)) / 0.26)
	return lerpf(lerpf(1.0, 0.2, down), 1.0, up)

func _orbit(a_deg: float, rad: float, h: float) -> Vector3:
	var a := deg_to_rad(a_deg)
	return P + Vector3(sin(a) * rad, h, cos(a) * rad)

func _cam_pose(r: float) -> Dictionary:
	var pos: Vector3
	var look: Vector3
	var fov: float
	var roll := 0.0
	var focus: float
	if r < B2:
		var u := r / B2
		var s := lerpf(u, smoother(u), 0.55)
		pos = P + Vector3(lerpf(0.75, 0.2, s), lerpf(0.3, 0.52, s), lerpf(11.0, 4.7, s))
		look = P + Vector3(lerpf(0.1, 0.0, s), lerpf(1.35, 1.3, s), 0.0)
		fov = lerpf(40.0, 34.0, s)
		roll = lerpf(0.02, 0.0, s)
		focus = pos.distance_to(P + Vector3(0, 1.2, 0))
	elif r < B3:
		var u := smoother((r - B2) / (B3 - B2))
		var h := lerpf(0.52, 6.2, pow(u, 1.35))
		pos = _orbit(lerpf(2.5, -118.0, u), lerpf(4.75, 11.0, u), h)
		look = P + Vector3(lerpf(0.0, -0.5, u), lerpf(1.3, 1.1, u), 0.0)
		fov = lerpf(34.0, 52.0, u)
		roll = lerpf(0.0, -0.05, u) * sin(u * PI)
		focus = pos.distance_to(P + Vector3(0, 1.2, 0))
	else:
		var u := ease_out((r - B3) / 1.3, 1.6)
		var k := ease_out((r - BLAST) / 0.4, 2.0) if r >= BLAST else 0.0   # the blast: the camera rises and backs off, the ground shows
		pos = _orbit(lerpf(34.0, 26.0, u) - 10.0 * k, lerpf(4.0, 3.1, u) + 1.4 * k, lerpf(0.42, 0.6, u) + 0.9 * k)
		look = P + Vector3(lerpf(0.25, 0.1, u), lerpf(1.05, 1.35, u) - 0.45 * k, 0.0)
		fov = lerpf(38.0, 30.0, u) + 7.0 * k
		roll = lerpf(0.055, 0.02, u)
		focus = pos.distance_to(P + Vector3(0, 1.0, 0))
	return {"pos": pos, "look": look, "fov": fov, "roll": roll, "focus": focus}

func _shake(r: float) -> Vector3:
	# rumble builds through beat 2, a held tremor in beat 3, a spike on the blast; returns (x, y, roll)
	var amp := 0.0
	if r >= B2 and r < B3:
		amp = 0.004 + 0.022 * pow((r - B2) / (B3 - B2), 2.0)
	elif r >= B3 and r < BLAST:
		amp = 0.006 + 0.012 * (r - B3) / 1.3
	var spike := exp(-(r - BLAST) * 7.0) * 0.5 if r >= BLAST else 0.0
	amp += spike + shake_trauma * 0.35
	var f := r * 31.0
	return Vector3(sin(f * 1.0) + sin(f * 2.3 + 1.0) * 0.5, sin(f * 1.3 + 2.0) + sin(f * 2.9) * 0.5, sin(f * 0.7 + 4.0)) * amp

func update(r: float, w: float, dt: float) -> void:
	if camera == null:
		return
	_update_camera(r)
	_update_wizard(r, w, dt)
	_update_fx(r, w)

func _update_camera(r: float) -> void:
	var c := _cam_pose(r)
	var sh := _shake(r)
	var pos: Vector3 = c["pos"]
	camera.position = pos + Vector3(sh.x, sh.y, 0.0) * 0.5
	var fwd: Vector3 = (c["look"] - pos).normalized()
	var up := Vector3.UP.rotated(fwd, float(c["roll"]) + sh.z * 0.35)
	camera.look_at_from_position(camera.position, c["look"], up)
	camera.fov = c["fov"]
	if attrs.dof_blur_far_enabled:
		var f: float = c["focus"]
		var close := r >= B3
		attrs.dof_blur_far_distance = f + (1.2 if close else 2.2)
		attrs.dof_blur_far_transition = 2.5 if close else 7.0
		attrs.dof_blur_near_distance = maxf(f - (0.7 if close else 1.6), 0.05)
		attrs.dof_blur_near_transition = 1.2 if close else 2.4
		attrs.dof_blur_amount = 0.07 if close else (0.14 if r < B2 else 0.09)

func _update_wizard(r: float, w: float, dt: float) -> void:
	var charge := smoother((r - CHARGE_T0) / CHARGE_LEN)
	if r >= BLAST:
		charge = 1.0
	var yaw := 0.0
	if r < B3:
		yaw = -smoother((r - 3.0) / 1.5) * 1.9 + sin(r * 0.9) * 0.03
	else:
		var u := ease_out((r - B3) / 1.3, 1.6)
		yaw = PI + deg_to_rad(lerpf(34.0, 22.0, u)) - 0.55
	wiz.rotation.y = yaw
	anim.update(dt, 0.0)
	# the raise: staff and hands lift and lean as the crystal charges; robe flares, the wizard rises off the ground
	var c := charge
	_staff.transform = Transform3D(_staff_rest.basis * Basis.from_euler(Vector3(-0.28 * c, 0, -0.05 * c)),
		_staff.transform.origin + Vector3(0.0, 0.3 * c, -0.14 * c))
	_hand_r.transform.origin += Vector3(0.0, 0.3 * c, -0.14 * c)
	_hand_l.transform.origin += Vector3(0.0, 0.14 * c, -0.1 * c)
	var hov := 0.22 * c * c + sin(w * 3.0) * 0.012 * c
	wiz.position = P + Vector3(0, hov, 0)
	wiz.rotation.z = sin(w * 34.0) * 0.012 * c
	if _body:
		_body.scale = Vector3(1.0 + 0.05 * c + sin(w * 6.0) * 0.012 * c, 1.0 + 0.03 * c, 1.0 + 0.05 * c)   # the cloth does the flaring
	if _hat:
		_hat.rotation.z = sin(w * 5.0) * 0.06 * c
	if _staff_mat:
		_staff_mat.set_shader_parameter("emission_energy", 0.9 + 6.0 * c * c)
	crystal_pos = _staff.global_transform * _crystal_local
	_update_cloth(r, w)

func _update_fx(r: float, w: float) -> void:
	var charge := smoother((r - CHARGE_T0) / CHARGE_LEN) if r < BLAST else 1.0
	var pulse := 1.0 + 0.06 * sin(w * 9.0) + 0.04 * sin(w * 23.0)
	# crystal: light + sprites (the whole bloom on LOW)
	var flick := 1.0 + 0.1 * sin(r * 41.0) * (0.3 + charge)
	_crystal_light.position = crystal_pos
	var after := 0.0
	if r >= BLAST:
		after = exp(-(r - BLAST) * 5.0)
	_crystal_light.light_energy = (1.1 + 5.5 * charge * charge) * pulse * flick + after * 28.0
	_crystal_light.omni_range = 8.0 + 8.0 * charge + after * 18.0
	_crystal_glow.position = crystal_pos
	_crystal_halo.position = crystal_pos
	_crystal_glow.mesh.size = Vector2.ONE * (0.5 + 0.9 * charge) * pulse
	_crystal_halo.mesh.size = Vector2.ONE * (2.6 + 2.2 * charge)
	var gm: ShaderMaterial = _crystal_glow.material_override
	gm.set_shader_parameter("energy", (0.9 + 2.6 * charge) * pulse * (0.6 if not low else 1.0) + (0.0 if not low else 0.3))
	var hm: ShaderMaterial = _crystal_halo.material_override
	hm.set_shader_parameter("energy", 0.2 + 0.28 * charge)
	# time uniforms
	for m in _glow_mats:
		m.set_shader_parameter("t", w)
	if _grass_mat:
		_grass_mat.set_shader_parameter("t", w)
		_grass_mat.set_shader_parameter("wind", 1.0 + 2.2 * charge)
	_suck_mat.set_shader_parameter("target", crystal_pos)
	_suck_mat.set_shader_parameter("k", charge if r < BLAST else 0.0)
	if _eye_mat:
		_eye_mat.set_shader_parameter("t", r)
	# the blast
	var bt := r - BLAST   # seconds since the staff fired (the shaders turn it into a travelling front)
	if _eye_mat:
		_eye_mat.set_shader_parameter("bt", bt)
	if _grass_mat:
		_grass_mat.set_shader_parameter("bt", bt)
	for m in _body_mats:
		m.set_shader_parameter("bt", bt)
		m.set_shader_parameter("t", r)
	_burst_mi.visible = bt >= 0.0 and bt < 0.4
	if _burst_mi.visible:
		_burst_mi.position = crystal_pos
		_burst_mi.mesh.size = Vector2.ONE * (1.2 + 4.5 * ease_out(bt / 0.3, 2.0))
		_burst_mat.set_shader_parameter("energy", 2.4 * (1.0 - smoother(bt / 0.3)))
	_ring_mi.visible = bt >= 0.0 and bt < 0.55
	if _ring_mi.visible:
		_ring_mi.scale = Vector3.ONE * (FRONT_R / 0.9)   # the shader's front stops at 0.9 of the plane radius
		_ring_mat.set_shader_parameter("t", bt / (FRONT_T / 0.7))   # grow 0.7 -> the front reaches its end at FRONT_T
		_ring_mat.set_shader_parameter("grow", 0.7)
	# moonlight dims a touch under the blast, then the world is white anyway
	_moon_light.light_energy = 1.7 + after * 2.0
