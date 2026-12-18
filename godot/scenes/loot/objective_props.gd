class_name ObjectiveProps
extends Node3D
## What the five newer objectives look like in the world (2026-12-18). Reads Sim.objectives only; the older gold ring and
## beacon at the clearing stay in ObjectiveRenderer, which adds this node.
##   LIGHT     a drifting circle of light with a tall beam (moonlight on the park, a floating lantern spirit on the
##             graveyard), a dotted path ahead of it and a marker where it ends; the ring's inner meter drains when nobody is in it
##   RIFTS     a dark jagged crack with a purple glow, a shaft of light, floating rocks and a ring that fills while you stand on it
##   ORB       a glowing orb (on the ground, or hovering over its carrier) and a stone dais with a beam where it has to go
##   SHARDS    spinning teal crystals with a thin beam, so they show from afar
##   BRAZIERS  iron fire bowls; the order flashes one after another (each in its own colour), lit ones keep burning

const RING_SHADER := preload("res://scenes/loot/loot_ring.gdshader")
const MOON := Color("#cfe6ff")
const LANTERN := Color("#a8ffcf")
const RIFT := Color("#c04bff")
const ORB_COL := Color("#f2b8ff")
const SHARD_COL := Color("#5ff0ff")
const GOLD := Color("#ffd23f")
const TEAL := Color("#4de0c0")
const BRAZIER_TINTS := [Color("#ff8a3d"), Color("#5fb8ff"), Color("#7dff6a"), Color("#ff5fa8"), Color("#c58bff")]
const DOTS := 22

var _light: Node3D
var _light_ring: Array
var _light_meter: Array
var _light_beam: MeshInstance3D
var _light_beam2: MeshInstance3D
var _light_beam_mat: StandardMaterial3D
var _light_beam2_mat: StandardMaterial3D
var _lantern: Node3D
var _lantern_core: MeshInstance3D
var _motes: Array[MeshInstance3D] = []
var _dots: Array[MeshInstance3D] = []
var _dot_mat: ShaderMaterial
var _end_ring: Array
var _end_pos := Vector3.ZERO
var _light_pos := Vector3.ZERO

var _rifts: Array = []       # [{root, crack, glow, shaft, rocks[], ring[], t_seal}]
var _orb: Node3D
var _orb_core: MeshInstance3D
var _orb_halo: MeshInstance3D
var _orb_ring: MeshInstance3D
var _orb_ground: Array
var _ped: Node3D
var _ped_beam: MeshInstance3D
var _ped_ring: Array
var _ped_glow: MeshInstance3D
var _shards: Array = []      # [{root, mesh, beam, ring}]
var _braz: Array = []        # [{root, flame, flame_mat, beam, ring, glow}]
var _pops: Array = []        # expanding rings from objective_beat
var _prev_lit: Array = []
var _shard_mat: StandardMaterial3D
var _t := 0.0

func _ring(size: float, tint: Color, inner: float, outer: float, disc := 0.0) -> Array:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2(size, size)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = RING_SHADER
	m.set_shader_parameter("inner", inner)
	m.set_shader_parameter("outer", outer)
	m.set_shader_parameter("disc", disc)
	m.set_shader_parameter("tint", tint)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return [mi, m]

func _glow(mesh: Mesh, col: Color, alpha: float, vertex := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := ObjectiveMeshes.glow_material(vertex)
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _lit(mesh: Mesh, emission: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = LootMeshes.material(emission)
	return mi

func _ready() -> void:
	_build_light()
	_build_orb()
	_ped = Node3D.new()
	_ped.visible = false
	add_child(_ped)
	var d := _lit(ObjectiveMeshes.dais(), 0.0)
	_ped.add_child(d)
	_ped_glow = _glow(_disc_mesh(0.8), TEAL, 0.55)
	_ped_glow.position.y = 0.88
	_ped.add_child(_ped_glow)
	_ped_beam = _glow(ObjectiveMeshes.beam(0.35, 1.0, 26.0), TEAL, 0.12)
	_ped_beam.position.y = 13.0
	_ped.add_child(_ped_beam)
	_ped_ring = _ring(ObjectiveManager.ORB_PEDESTAL_RADIUS * 2.0, Color(TEAL.r, TEAL.g, TEAL.b, 0.9), 0.44, 0.5, 0.08)
	_ped_ring[0].position.y = 0.06
	_ped.add_child(_ped_ring[0])
	Sim.objective_beat.connect(_on_beat)

func _disc_mesh(r: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = 0.02
	c.radial_segments = 8
	c.rings = 1
	return c

# ---------------------------------------------------------------- builders

func _build_light() -> void:
	_light = Node3D.new()
	_light.visible = false
	add_child(_light)
	_light_ring = _ring(1.0, Color(MOON.r, MOON.g, MOON.b, 0.9), 0.47, 0.5, 0.16)
	_light_ring[0].position.y = 0.05
	_light.add_child(_light_ring[0])
	_light_meter = _ring(1.0, Color(MOON.r, MOON.g, MOON.b, 1.0), 0.40, 0.45, 0.0)
	_light_meter[0].position.y = 0.07
	_light.add_child(_light_meter[0])
	_light_beam = _glow(ObjectiveMeshes.beam(1.6, 3.4, 26.0, 12), MOON, 0.09)
	_light_beam.position.y = 13.0
	_light_beam_mat = _light_beam.material_override
	_light.add_child(_light_beam)
	_light_beam2 = _glow(ObjectiveMeshes.beam(0.5, 1.1, 26.0, 8), MOON, 0.16)
	_light_beam2.position.y = 13.0
	_light_beam2_mat = _light_beam2.material_override
	_light.add_child(_light_beam2)
	_lantern = Node3D.new()
	var lm := _lit(ObjectiveMeshes.lantern(), 0.0)
	_lantern.add_child(lm)
	_lantern_core = _glow(ObjectiveMeshes.lantern_core(), LANTERN, 0.95)
	_lantern.add_child(_lantern_core)
	_lantern.scale = Vector3.ONE * 1.4
	_light.add_child(_lantern)
	for i in 12:
		var m := _glow(ObjectiveMeshes.mote(), MOON, 0.8)
		_light.add_child(m)
		_motes.append(m)
	var dd := _ring(1.0, Color(MOON.r, MOON.g, MOON.b, 0.7), 0.0, 0.3, 1.0)
	_dot_mat = dd[1]
	dd[0].free()
	for i in DOTS:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.orientation = PlaneMesh.FACE_Y
		q.size = Vector2(0.9, 0.9)
		mi.mesh = q
		mi.material_override = _dot_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_dots.append(mi)
	_end_ring = _ring(4.4, Color(MOON.r, MOON.g, MOON.b, 0.75), 0.42, 0.5, 0.1)
	_end_ring[0].top_level = true
	_end_ring[0].visible = false
	add_child(_end_ring[0])

func _build_orb() -> void:
	_orb = Node3D.new()
	_orb.visible = false
	add_child(_orb)
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 5
	_orb_core = MeshInstance3D.new()
	_orb_core.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ORB_COL
	mat.emission_enabled = true
	mat.emission = ORB_COL
	mat.emission_energy_multiplier = 1.6
	_orb_core.material_override = mat
	_orb_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb.add_child(_orb_core)
	var hm := SphereMesh.new()
	hm.radius = 0.95
	hm.height = 1.9
	hm.radial_segments = 10
	hm.rings = 5
	_orb_halo = _glow(hm, ORB_COL, 0.14)
	_orb.add_child(_orb_halo)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.72
	tm.outer_radius = 0.8
	tm.rings = 12
	tm.ring_segments = 4
	_orb_ring = _glow(tm, Color("#ffffff"), 0.7)
	_orb.add_child(_orb_ring)
	_orb_ground = _ring(ObjectiveManager.ORB_PICK * 2.4, Color(ORB_COL.r, ORB_COL.g, ORB_COL.b, 0.9), 0.4, 0.5, 0.12)
	_orb_ground[0].top_level = true
	add_child(_orb_ground[0])

func _make_rift(i: int) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var glow := _glow(ObjectiveMeshes.star(100 + i * 7, 9, 2.6, RIFT), RIFT, 0.7, true)
	glow.position.y = -0.005
	glow.mesh = ObjectiveMeshes.star(100 + i * 7, 9, 2.7, Color(0.62, 0.12, 1.0, 1.0))
	root.add_child(glow)
	var crack := MeshInstance3D.new()
	crack.mesh = ObjectiveMeshes.star(100 + i * 7, 9, 2.2, Color("#10061f"))
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.vertex_color_use_as_albedo = true
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	crack.material_override = cm
	crack.position.y = 0.012
	crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(crack)
	var shaft := _glow(ObjectiveMeshes.beam(0.25, 1.1, 9.0, 8), RIFT, 0.2)
	shaft.position.y = 4.5
	root.add_child(shaft)
	var rocks: Array = []
	for k in 3:
		var r := _lit(ObjectiveMeshes.rock(), 0.0)
		root.add_child(r)
		rocks.append(r)
	var ring := _ring(ObjectiveManager.RIFT_RADIUS * 2.2, Color(RIFT.r, RIFT.g, RIFT.b, 1.0), 0.44, 0.5, 0.0)
	ring[0].position.y = 0.08
	root.add_child(ring[0])
	return {"root": root, "crack": crack, "glow": glow, "shaft": shaft, "rocks": rocks, "ring": ring, "sealed_t": -1.0}

func _make_shard() -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var mesh := MeshInstance3D.new()
	mesh.mesh = ObjectiveMeshes.shard()
	if _shard_mat == null:
		_shard_mat = LootMeshes.material(1.0)
		_shard_mat.emission = Color(0.2, 0.75, 0.85)
	mesh.material_override = _shard_mat
	root.add_child(mesh)
	var beam := _glow(ObjectiveMeshes.beam(0.05, 0.18, 14.0, 6), SHARD_COL, 0.2)
	beam.position.y = 7.0
	root.add_child(beam)
	var ring := _ring(2.2, Color(SHARD_COL.r, SHARD_COL.g, SHARD_COL.b, 0.9), 0.4, 0.5, 0.18)
	ring[0].position.y = 0.06
	root.add_child(ring[0])
	return {"root": root, "mesh": mesh, "beam": beam, "ring": ring}

func _make_brazier(i: int) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var bowl := _lit(ObjectiveMeshes.brazier(), 0.0)
	root.add_child(bowl)
	var flame := _glow(ObjectiveMeshes.flame(), BRAZIER_TINTS[i % 5], 0.9)
	flame.position.y = 1.25
	root.add_child(flame)
	var beam := _glow(ObjectiveMeshes.beam(0.2, 0.55, 16.0, 8), BRAZIER_TINTS[i % 5], 0.0)
	beam.position.y = 9.0
	root.add_child(beam)
	var ring := _ring(3.4, Color(1, 1, 1, 0.0), 0.4, 0.5, 0.0)
	ring[0].position.y = 0.06
	root.add_child(ring[0])
	return {"root": root, "flame": flame, "beam": beam, "ring": ring}

# ---------------------------------------------------------------- frame

func _hide_all() -> void:
	_light.visible = false
	_orb.visible = false
	_orb_ground[0].visible = false
	_ped.visible = false
	for d in _dots:
		d.visible = false
	_end_ring[0].visible = false
	for r in _rifts:
		r.root.visible = false
	for s in _shards:
		s.root.visible = false
	for b in _braz:
		b.root.visible = false

func _process(delta: float) -> void:
	_t += delta
	_tick_pops(delta)
	var om := Sim.objectives
	if om == null or om.state == ObjectiveManager.State.NONE or om.kind < ObjectiveManager.Kind.LIGHT:
		_hide_all()
		return
	var active := om.state == ObjectiveManager.State.ACTIVE
	match om.kind:
		ObjectiveManager.Kind.LIGHT:
			_show_only(0)
			_update_light(om, active)
		ObjectiveManager.Kind.RIFTS:
			_show_only(1)
			_update_rifts(om, active, delta)
		ObjectiveManager.Kind.ORB:
			_show_only(2)
			_update_orb(om)
		ObjectiveManager.Kind.SHARDS:
			_show_only(3)
			_update_shards(om, active)
		ObjectiveManager.Kind.BRAZIERS:
			_show_only(4)
			_update_braziers(om, active, delta)

func _show_only(which: int) -> void:
	if which != 0:
		_light.visible = false
		for d in _dots:
			d.visible = false
		_end_ring[0].visible = false
	if which != 1:
		for r in _rifts:
			r.root.visible = false
	if which != 2:
		_orb.visible = false
		_orb_ground[0].visible = false
		_ped.visible = false
	if which != 3:
		for s in _shards:
			s.root.visible = false
	if which != 4:
		for b in _braz:
			b.root.visible = false

# ---- light

func _update_light(om: ObjectiveManager, active: bool) -> void:
	var grave := om.grave()
	var col := LANTERN if grave else MOON
	_light.visible = true
	_light.position = Vector3(om.center.x, 0.0, om.center.y)
	var r := ObjectiveManager.LIGHT_RADIUS
	var dark := active and not om.inside
	var pulse := 1.0 + 0.02 * sin(_t * 3.0)
	(_light_ring[0].mesh as QuadMesh).size = Vector2.ONE * r * 2.0 * pulse
	var ring_col := col if not dark else col.lerp(Color("#ff7a7a"), clampf(om.lost / ObjectiveManager.LIGHT_LOSS, 0.0, 1.0))
	_light_ring[1].set_shader_parameter("tint", Color(ring_col.r, ring_col.g, ring_col.b, 0.9 if active else 0.55 + 0.25 * sin(_t * 3.0)))
	_light_ring[1].set_shader_parameter("disc", 0.22 if not dark else 0.1)
	_light_meter[0].visible = active
	(_light_meter[0].mesh as QuadMesh).size = Vector2.ONE * r * 1.7
	_light_meter[1].set_shader_parameter("fill", clampf(1.0 - om.lost / ObjectiveManager.LIGHT_LOSS, 0.0, 1.0))
	_light_meter[1].set_shader_parameter("dim", 0.0)
	_light_meter[1].set_shader_parameter("tint", Color(ring_col.r, ring_col.g, ring_col.b, 1.0))
	var flick := 1.0 if not dark else 0.55 + 0.45 * sin(_t * 17.0)
	# beams: wide pale column of moonlight on the park, a thin glow column under the lantern spirit
	_light_beam.visible = true
	_light_beam.scale = Vector3(1.0, 1.0, 1.0) if not grave else Vector3(0.45, 0.28, 0.45)
	_light_beam.position.y = 13.0 if not grave else 3.6
	_light_beam2.scale = Vector3(1.0, 1.0, 1.0) if not grave else Vector3(0.6, 0.28, 0.6)
	_light_beam2.position.y = 13.0 if not grave else 3.6
	_light_beam_mat.albedo_color = Color(col.r, col.g, col.b, (0.09 if not grave else 0.12) * flick)
	_light_beam2_mat.albedo_color = Color(col.r, col.g, col.b, (0.16 if not grave else 0.2) * flick)
	_lantern.visible = grave
	if grave:
		_lantern.position.y = 2.2 + 0.18 * sin(_t * 1.7)
		_lantern.rotation.y = _t * 0.6
		(_lantern_core.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, (0.95 if not dark else 0.5) * (0.85 + 0.15 * sin(_t * 9.0)))
	for i in _motes.size():
		var u := fposmod(_t * 0.18 + i * 0.083, 1.0)
		var a := i * 2.399 + _t * 0.4
		var rr := r * (0.35 + 0.6 * fposmod(i * 0.37, 1.0))
		_motes[i].position = Vector3(cos(a) * rr, 0.3 + u * (3.8 if grave else 9.0), sin(a) * rr)
		_motes[i].rotation.y = _t + i
		(_motes[i].material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.85 * sin(u * PI) * flick)
	# path ahead: dots every 2.6 u from the light to the end, and a ring where it stops
	var path := om.pts
	if path.size() >= 2:
		var total := ObjectiveManager._path_length(path)
		var d0 := om.aux if active else 0.0
		var step := 2.6
		var n := 0
		var d := d0 + step
		while d < total - 1.2 and n < DOTS:
			var p := ObjectiveManager.path_point(path, d)
			var dot := _dots[n]
			dot.visible = true
			dot.position = Vector3(p.x, 0.06, p.y)
			dot.scale = Vector3.ONE * (0.55 + 0.25 * sin(_t * 3.0 - d * 0.5))
			n += 1
			d += step
		for k in range(n, DOTS):
			_dots[k].visible = false
		_dot_mat.set_shader_parameter("tint", Color(col.r, col.g, col.b, 0.75))
		var e := path[path.size() - 1]
		_end_ring[0].visible = true
		_end_ring[0].position = Vector3(e.x, 0.06, e.y)
		(_end_ring[0].mesh as QuadMesh).size = Vector2.ONE * (4.4 + 0.2 * sin(_t * 2.5))
		_end_ring[1].set_shader_parameter("tint", Color(col.r, col.g, col.b, 0.8))

# ---- rifts

func _update_rifts(om: ObjectiveManager, active: bool, delta: float) -> void:
	while _rifts.size() < om.pts.size():
		_rifts.append(_make_rift(_rifts.size()))
	for i in _rifts.size():
		var rf: Dictionary = _rifts[i]
		if i >= om.pts.size() or not active:
			rf.root.visible = false
			rf.sealed_t = -1.0
			continue
		var prog: float = om.pt_val[i] if i < om.pt_val.size() else 0.0
		var sealed := prog >= 1.0
		if sealed and rf.sealed_t < 0.0:
			rf.sealed_t = 0.0
		if not sealed:
			rf.sealed_t = -1.0
		if sealed:
			rf.sealed_t += delta
		var fade := 1.0 if not sealed else clampf(1.0 - rf.sealed_t / 0.9, 0.0, 1.0)
		rf.root.visible = fade > 0.0
		rf.root.position = Vector3(om.pts[i].x, 0.0, om.pts[i].y)
		rf.root.scale = Vector3(fade, 1.0, fade) if sealed else Vector3.ONE * (1.0 + 0.04 * sin(_t * 5.0 + i))
		var g: MeshInstance3D = rf.glow
		(g.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, (0.55 + 0.25 * sin(_t * 4.0 + i * 2.0)) * fade)
		(rf.shaft as MeshInstance3D).scale = Vector3(1.0, fade * (0.8 + 0.2 * sin(_t * 6.0 + i)), 1.0)
		var rocks: Array = rf.rocks
		for k in rocks.size():
			var a: float = _t * (0.8 + 0.2 * k) + k * TAU / 3.0 + i
			var rr: float = 1.6 + 0.4 * k
			var rock: MeshInstance3D = rocks[k]
			rock.position = Vector3(cos(a) * rr, 1.0 + 0.6 * sin(_t * 1.5 + k * 2.0 + i) + k * 0.5, sin(a) * rr)
			rock.rotation = Vector3(_t + k, _t * 0.7, k)
		var ringmat: ShaderMaterial = rf.ring[1]
		ringmat.set_shader_parameter("fill", maxf(prog, 0.001))
		ringmat.set_shader_parameter("dim", 0.5)
		var rc := RIFT.lerp(TEAL, prog)
		ringmat.set_shader_parameter("tint", Color(rc.r, rc.g, rc.b, 1.0))

# ---- orb

func _update_orb(om: ObjectiveManager) -> void:
	if om.pts.size() < 2:
		return
	var carried := om.carrier >= 0 and om.state == ObjectiveManager.State.ACTIVE
	_orb.visible = true
	var op := om.pts[0]
	var h := 1.1 + 0.15 * sin(_t * 2.2)
	if carried:
		var pl: PlayerState = Sim.players.get(om.carrier)
		if pl != null:
			op = pl.pos
		h = 2.9 + 0.12 * sin(_t * 3.0)
	_orb.position = Vector3(op.x, h, op.y)
	_orb.rotation.y = _t * 0.9
	var blink := 1.0
	if om.aux > 0.0:
		blink = 0.5 + 0.5 * sin(_t * 28.0)   # just dropped: it cannot be lifted yet
	(_orb_halo.material_override as StandardMaterial3D).albedo_color = Color(ORB_COL.r, ORB_COL.g, ORB_COL.b, 0.14 * blink + 0.04 * sin(_t * 5.0))
	_orb_ring.rotation = Vector3(_t * 1.3, 0.0, _t * 0.7)
	_orb_ground[0].visible = not carried
	_orb_ground[0].position = Vector3(op.x, 0.06, op.y)
	_orb_ground[1].set_shader_parameter("tint", Color(ORB_COL.r, ORB_COL.g, ORB_COL.b, (0.5 + 0.4 * sin(_t * 3.0)) * blink))
	_ped.visible = true
	_ped.position = Vector3(om.pts[1].x, 0.0, om.pts[1].y)
	var near := carried and om.pts[0].distance_to(om.pts[1]) < 8.0
	_ped_glow.scale = Vector3.ONE * (1.0 + 0.1 * sin(_t * 4.0)) * (1.25 if near else 1.0)
	(_ped_glow.material_override as StandardMaterial3D).albedo_color = Color(TEAL.r, TEAL.g, TEAL.b, 0.9 if near else 0.5)
	_ped_ring[1].set_shader_parameter("tint", Color(TEAL.r, TEAL.g, TEAL.b, 0.95 if near else 0.6))

# ---- shards

func _update_shards(om: ObjectiveManager, active: bool) -> void:
	while _shards.size() < om.pts.size():
		_shards.append(_make_shard())
	for i in _shards.size():
		var s: Dictionary = _shards[i]
		if i >= om.pts.size() or not active:
			s.root.visible = false
			continue
		s.root.visible = true
		s.root.position = Vector3(om.pts[i].x, 0.0, om.pts[i].y)
		(s.mesh as MeshInstance3D).position.y = 0.35 + 0.18 * sin(_t * 2.3 + i)
		(s.mesh as MeshInstance3D).rotation.y = _t * 1.1 + i
		s.ring[1].set_shader_parameter("tint", Color(SHARD_COL.r, SHARD_COL.g, SHARD_COL.b, 0.55 + 0.35 * sin(_t * 3.0 + i)))

# ---- braziers

func _update_braziers(om: ObjectiveManager, active: bool, delta: float) -> void:
	while _braz.size() < om.pts.size():
		_braz.append(_make_brazier(_braz.size()))
	var step := ObjectiveManager.flash_step(om.seq_t, om.total_n) if om.seq_t >= 0.0 else -1
	var flashing := -1
	if step >= 0 and step < om.order.size():
		flashing = om.order[step]
	for i in _braz.size():
		var b: Dictionary = _braz[i]
		if i >= om.pts.size():
			b.root.visible = false
			continue
		b.root.visible = true
		b.root.position = Vector3(om.pts[i].x, 0.0, om.pts[i].y)
		var tint: Color = BRAZIER_TINTS[i % 5]
		var lit: bool = om.pt_val[i] >= 1.0 if i < om.pt_val.size() else false
		var fl: MeshInstance3D = b.flame
		var beam: MeshInstance3D = b.beam
		var amp := 0.0     # flame size
		var alpha := 0.0
		var beam_a := 0.0
		if i == flashing:
			amp = 2.3
			alpha = 1.0
			beam_a = 0.6
		elif lit:
			amp = 1.0 + 0.12 * sin(_t * 11.0 + i * 3.0)
			alpha = 0.85
			beam_a = 0.1
		else:
			amp = 0.28 + 0.04 * sin(_t * 7.0 + i)
			alpha = 0.35
		if not active:
			amp = 0.3
			alpha = 0.3
		fl.scale = Vector3(amp, amp, amp)
		(fl.material_override as StandardMaterial3D).albedo_color = Color(tint.r, tint.g, tint.b, alpha)
		(beam.material_override as StandardMaterial3D).albedo_color = Color(tint.r, tint.g, tint.b, beam_a)
		var rm: ShaderMaterial = b.ring[1]
		rm.set_shader_parameter("tint", Color(tint.r, tint.g, tint.b, 0.9 if i == flashing else (0.5 if lit else 0.0)))

# ---------------------------------------------------------------- pops

func _on_beat(pos: Vector2, what: String, _idx: int) -> void:
	var col := Color.WHITE
	var size := 3.0
	match what:
		"seal":
			col = RIFT.lerp(Color.WHITE, 0.5)
			size = 7.0
		"lit":
			col = Color("#ffb347")
			size = 4.0
		"reset":
			col = Color("#9a9ab0")
			size = 8.0
		"pickup":
			col = ORB_COL
			size = 3.5
		"drop":
			col = Color("#ff6a6a")
			size = 3.5
		"shard":
			col = SHARD_COL
			size = 4.5
		"deliver":
			col = GOLD
			size = 9.0
		_:
			return
	var r := _ring(1.0, Color(col.r, col.g, col.b, 1.0), 0.42, 0.5, 0.0)
	var mi: MeshInstance3D = r[0]
	mi.top_level = true
	mi.position = Vector3(pos.x, 0.12, pos.y)
	add_child(mi)
	_pops.append({"mi": mi, "mat": r[1], "t": 0.0, "size": size, "col": col})

func _tick_pops(delta: float) -> void:
	var i := 0
	while i < _pops.size():
		var p: Dictionary = _pops[i]
		p.t += delta
		var u: float = p.t / 0.55
		if u >= 1.0:
			(p.mi as MeshInstance3D).queue_free()
			_pops.remove_at(i)
			continue
		(p.mi.mesh as QuadMesh).size = Vector2.ONE * lerpf(0.6, p.size, 1.0 - pow(1.0 - u, 2.0))
		var c: Color = p.col
		(p.mat as ShaderMaterial).set_shader_parameter("tint", Color(c.r, c.g, c.b, 1.0 - u))
		i += 1
