class_name HazardRenderer
extends Node3D
## Draws Sim.hazards (core/hazard_manager.gd): ground telegraphs, beams, puddles (one decal MultiMesh with
## hazard_decal.gdshader), glowing orbs and lobbed globs / meteors (the Vfx enemy-orb MultiMesh), the King's rock walls
## (one rock MultiMesh), and the Warden aura rings. Reads only; the bursts themselves are played from the sim's
## hazard_fired event by vfx_director. Everything hostile is warm (red / orange / magenta / gold).

const DECAL_SHADER := preload("res://scenes/shaders/hazard_decal.gdshader")
const STRIDE := 16          # 12 transform floats + 4 custom data floats
const Y := 0.075
const ORB_CAP := 160
const COL_ORB := Color(1.0, 0.3, 0.12)
const COL_GLOB := Color(0.92, 0.3, 0.85)
const COL_METEOR := Color(1.0, 0.58, 0.14)

var _decal_mm: MultiMesh
var _decal_cap := 0
var _decal_buf := PackedFloat32Array()
var _orbs: MultiMeshInstance3D
var _orb_buf := PackedFloat32Array()
var _rock_mm: MultiMesh
var _rock_buf := PackedFloat32Array()
const ROCK_CAP := 32

func _ready() -> void:
	_decal_mm = MultiMesh.new()
	_decal_mm.transform_format = MultiMesh.TRANSFORM_3D
	_decal_mm.use_custom_data = true
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	_decal_mm.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = DECAL_SHADER
	mat.render_priority = 60   # telegraphs draw after every other transparent effect: they always read on top
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _decal_mm
	mmi.material_override = mat
	mmi.custom_aabb = AABB(Vector3(-90, -1, -90), Vector3(180, 6, 180))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_grow_decals(64)

	_orbs = Vfx.make_enemy_orb_multimesh(ORB_CAP)
	add_child(_orbs)
	_orb_buf.resize(ORB_CAP * Vfx.MM_STRIDE)

	_rock_mm = MultiMesh.new()
	_rock_mm.transform_format = MultiMesh.TRANSFORM_3D
	_rock_mm.use_colors = true
	_rock_mm.mesh = ParkProps.boulder()   # the park's own boulder, stretched into a standing stone
	_rock_mm.instance_count = ROCK_CAP
	_rock_buf.resize(ROCK_CAP * STRIDE)
	var rmat := StandardMaterial3D.new()
	rmat.vertex_color_use_as_albedo = true
	rmat.vertex_color_is_srgb = true
	rmat.metallic_specular = 0.25
	rmat.roughness = 1.0
	var rmi := MultiMeshInstance3D.new()
	rmi.multimesh = _rock_mm
	rmi.material_override = rmat
	rmi.custom_aabb = AABB(Vector3(-90, -1, -90), Vector3(180, 8, 180))
	add_child(rmi)

func _grow_decals(cap: int) -> void:
	_decal_cap = cap
	_decal_mm.instance_count = cap
	_decal_buf.resize(cap * STRIDE)

func _process(_delta: float) -> void:
	var hz := Sim.hazards
	if hz == null:
		return
	var f := Sim.interp_fraction()
	var dt := Sim.tick_dt
	var wardens := _warden_count()
	var need := hz.count + wardens
	if need > _decal_cap:
		_grow_decals(maxi(need, _decal_cap * 2))
	var nd := 0
	var no := 0
	for i in hz.count:
		var kd: int = hz.kind[i]
		var fl: int = hz.flags[i]
		var age: float = hz.age[i] + (f * dt if not Sim.paused and not Sim.paused_for_levelup else 0.0)
		var p: Vector2 = hz.pos[i]
		var st: int = hz.style[i]
		match kd:
			HazardManager.Kind.CIRCLE:
				var prog := clampf(age / hz.delay[i], 0.0, 1.0)
				var d := hz.radius[i] * 2.0 + 0.12
				nd = _put_decal(nd, p, Vector2(d, d), Vector2.ZERO, 0.0, prog, st, 1.0, true)
				if (fl & HazardManager.F_ORB) != 0 and no < ORB_CAP:
					var sz := lerpf(0.5, 1.15, prog) * (1.0 + 0.1 * sin(prog * 38.0))
					Vfx.write_bolt(_orb_buf, no, Vector3(p.x, 0.55 + sz * 0.3, p.y), Vector2(0, 1), COL_ORB, sz, 0.9, float(i) * 0.37)
					no += 1
				elif (fl & HazardManager.F_MORTAR) != 0 and no < ORB_CAP:
					var from: Vector2 = hz.src[i]
					var q := from.lerp(p, prog)
					var h := 0.6 + 3.4 * sin(prog * PI)
					var v := (p - from)
					Vfx.write_bolt(_orb_buf, no, Vector3(q.x, h, q.y), v.normalized(), COL_GLOB, 0.6, 1.0, float(i) * 0.37)
					no += 1
				elif (fl & HazardManager.F_SKY) != 0 and no < ORB_CAP:
					var u := prog * prog
					var q := p + Vector2(-5.0, -5.0) * (1.0 - u)
					var h := 0.5 + 15.0 * (1.0 - u)
					Vfx.write_bolt(_orb_buf, no, Vector3(q.x, h, q.y), Vector2(1, 1).normalized(), COL_METEOR, 0.95, 1.0, float(i) * 0.37, 2.5)
					no += 1
			HazardManager.Kind.ZONE:
				var life: float = hz.delay[i]
				var amul := clampf(age / 0.25, 0.0, 1.0) * clampf((life - age) / 0.7, 0.0, 1.0)
				var d := hz.radius[i] * 2.0 + 0.1
				nd = _put_decal(nd, p, Vector2(d, d), Vector2.ZERO, 1.0, 0.0, st, amul, true)
			HazardManager.Kind.LINE:
				var dir: Vector2 = hz.dir[i]
				var ln: float = hz.length[i]
				var w: float = hz.radius[i] * 2.0
				if (fl & HazardManager.F_FIRED) != 0:
					var fade := clampf(1.0 - (age - hz.delay[i]) / HazardManager.LINGER, 0.0, 1.0)
					nd = _put_decal(nd, p, Vector2(w * (1.0 + 0.6 * (1.0 - fade)), ln), dir, 2.0, fade, st, 1.0, false)
				else:
					var prog := clampf(age / hz.delay[i], 0.0, 1.0)
					nd = _put_decal(nd, p, Vector2(w, ln), dir, 2.0, prog, st, 0.0, false)
	# Warden aura rings
	if wardens > 0:
		var em := Sim.enemies
		for i in em.count:
			if em._t_behavior[em.type[i]] == EnemyDef.Behavior.WARDEN and em.hp[i] > 0.0:
				var r := em.defs[em.type[i]].aura_radius
				var q := em.prev_pos[i].lerp(em.pos[i], f)
				nd = _put_decal(nd, q, Vector2(r * 2.0, r * 2.0), Vector2.ZERO, 3.0, 0.0, 4, 1.0, true)
	_decal_mm.visible_instance_count = nd
	if nd > 0:
		_decal_mm.buffer = _decal_buf
	_orbs.multimesh.visible_instance_count = no
	if no > 0:
		_orbs.multimesh.buffer = _orb_buf
	_draw_rocks(hz)

func _warden_count() -> int:
	var em := Sim.enemies
	var n := 0
	for i in em.count:
		if em._t_behavior[em.type[i]] == EnemyDef.Behavior.WARDEN:
			n += 1
	return n

## Writes one decal instance. `flat` = a square (circle / zone / ring) else a line: size = (width, length) along `dir`.
func _put_decal(idx: int, p: Vector2, size: Vector2, dir: Vector2, kind: float, prog: float, style: int, extra: float,
		flat: bool) -> int:
	var o := idx * STRIDE
	var b := _decal_buf
	if flat:
		b[o] = size.x;  b[o + 1] = 0.0; b[o + 2] = 0.0;    b[o + 3] = p.x
		b[o + 4] = 0.0; b[o + 5] = 1.0; b[o + 6] = 0.0;    b[o + 7] = Y
		b[o + 8] = 0.0; b[o + 9] = 0.0; b[o + 10] = size.y; b[o + 11] = p.y
	else:
		var mid := p + dir * (size.y * 0.5)
		var px := -dir.y * size.x     # local x axis: perpendicular to the line, scaled to the width
		var pz := dir.x * size.x
		b[o] = px;      b[o + 1] = 0.0; b[o + 2] = dir.x * size.y; b[o + 3] = mid.x
		b[o + 4] = 0.0; b[o + 5] = 1.0; b[o + 6] = 0.0;            b[o + 7] = Y
		b[o + 8] = pz;  b[o + 9] = 0.0; b[o + 10] = dir.y * size.y; b[o + 11] = mid.y
	b[o + 12] = kind; b[o + 13] = prog; b[o + 14] = float(style)
	b[o + 15] = extra if kind != 2.0 else (1.0 if extra == 1.0 else 0.0)
	return idx + 1

# ---- rock walls ---------------------------------------------------------------------------------------------------

func _draw_rocks(hz: HazardManager) -> void:
	var n := mini(hz.rock_count, ROCK_CAP)
	for i in n:
		var age: float = hz.rock_age[i]
		var life: float = hz.rock_life[i]
		var rise := clampf(age / 0.3, 0.0, 1.0)
		rise = 1.0 - pow(1.0 - rise, 3.0)
		var sink := clampf((life - age) / 0.7, 0.0, 1.0)
		var s: float = hz.rock_r[i] / 0.8
		var h := 1.5 * rise
		var yaw := float(i) * 1.9
		var c := cos(yaw)
		var sn := sin(yaw)
		var o := i * STRIDE
		var y0 := -1.4 * h * (1.0 - sink)
		_rock_buf[o] = c * s;   _rock_buf[o + 1] = 0.0; _rock_buf[o + 2] = sn * s;  _rock_buf[o + 3] = hz.rock_pos[i].x
		_rock_buf[o + 4] = 0.0; _rock_buf[o + 5] = maxf(h, 0.01); _rock_buf[o + 6] = 0.0; _rock_buf[o + 7] = y0
		_rock_buf[o + 8] = -sn * s; _rock_buf[o + 9] = 0.0; _rock_buf[o + 10] = c * s; _rock_buf[o + 11] = hz.rock_pos[i].y
		var shade := 0.85 + 0.3 * fposmod(float(i) * 0.37, 1.0)
		_rock_buf[o + 12] = shade; _rock_buf[o + 13] = shade; _rock_buf[o + 14] = shade; _rock_buf[o + 15] = 1.0
	_rock_mm.visible_instance_count = n
	if n > 0:
		_rock_mm.buffer = _rock_buf
