class_name ObjectiveRenderer
extends Node3D
## The team objective on the map (Sim.objectives): a gold ground ring with a tall beacon column, plus per-kind props:
## a teal fill ring for HOLD, a crystal with an HP ring for DEFEND, gold rings under each live totem for TOTEMS.
## Hidden while no objective is up. Reads only.

const RING_SHADER := preload("res://scenes/loot/loot_ring.gdshader")
const GOLD := Color("#ffd23f")
const TEAL := Color("#4de0c0")

var _root: Node3D
var _area: MeshInstance3D
var _area_mat: ShaderMaterial
var _fill: MeshInstance3D
var _fill_mat: ShaderMaterial
var _beam: MeshInstance3D
var _beam_mat: StandardMaterial3D
var _crystal: MeshInstance3D
var _plinth: MeshInstance3D
var _hp_ring: MeshInstance3D
var _hp_mat: ShaderMaterial
var _totem_rings: Array[MeshInstance3D] = []
var _totem_mat: ShaderMaterial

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

func _ready() -> void:
	_root = Node3D.new()
	_root.visible = false
	add_child(_root)
	var a := _ring(1.0, Color(GOLD.r, GOLD.g, GOLD.b, 0.95), 0.47, 0.5, 0.06)
	_area = a[0]
	_area_mat = a[1]
	_area.position.y = 0.05
	_root.add_child(_area)
	var f := _ring(1.0, Color(TEAL.r, TEAL.g, TEAL.b, 1.0), 0.40, 0.46, 0.0)
	_fill = f[0]
	_fill_mat = f[1]
	_fill.position.y = 0.07
	_root.add_child(_fill)
	_beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.5
	cyl.height = 26.0
	cyl.radial_segments = 12
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	_beam.mesh = cyl
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_mat.albedo_color = Color(1.0, 0.82, 0.25, 0.16)
	_beam_mat.no_depth_test = false
	_beam.material_override = _beam_mat
	_beam.position.y = 13.0
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(_beam)
	_plinth = MeshInstance3D.new()
	_plinth.mesh = LootMeshes.objective_plinth()
	_plinth.material_override = LootMeshes.material()
	_plinth.scale = Vector3.ONE * 1.6
	_root.add_child(_plinth)
	_crystal = MeshInstance3D.new()
	_crystal.mesh = LootMeshes.objective_crystal()
	var cm := LootMeshes.material(1.0)
	cm.emission = Color(0.1, 0.7, 0.58)
	_crystal.material_override = cm
	_crystal.scale = Vector3.ONE * 1.1
	_root.add_child(_crystal)
	var h := _ring(1.0, Color(TEAL.r, TEAL.g, TEAL.b, 1.0), 0.44, 0.5, 0.0)
	_hp_ring = h[0]
	_hp_mat = h[1]
	_hp_ring.position.y = 0.08
	_root.add_child(_hp_ring)
	_totem_mat = null
	add_child(ObjectiveProps.new())   # the five newer objectives draw their own props (scenes/loot/objective_props.gd)

func _totem_ring(i: int) -> MeshInstance3D:
	while _totem_rings.size() <= i:
		var r := _ring(3.0, Color(GOLD.r, GOLD.g, GOLD.b, 0.9), 0.4, 0.5, 0.08)
		var mi: MeshInstance3D = r[0]
		mi.top_level = true
		add_child(mi)
		_totem_rings.append(mi)
	return _totem_rings[i]

func _process(_delta: float) -> void:
	var om := Sim.objectives
	# the newer objectives only use the gold marker + beacon while waiting for somebody to come (the light draws its own circle)
	var newer := om != null and om.kind >= ObjectiveManager.Kind.LIGHT
	if om == null or om.state == ObjectiveManager.State.NONE or om.kind == ObjectiveManager.Kind.HUNT \
			or (newer and (om.state != ObjectiveManager.State.WAITING or om.kind == ObjectiveManager.Kind.LIGHT)):
		_root.visible = false
		for r in _totem_rings:
			r.visible = false
		return
	var t := Time.get_ticks_msec() * 0.001
	var k := om.kind
	var waiting := om.state == ObjectiveManager.State.WAITING
	_root.visible = true
	_root.position = Vector3(om.center.x, 0, om.center.y)
	var area_r := om.radius
	if k == ObjectiveManager.Kind.TOTEMS or k == ObjectiveManager.Kind.DEFEND or newer:
		area_r = ObjectiveManager.AREA_RADIUS
	var pulse := 1.0 + 0.02 * sin(t * 3.0)
	(_area.mesh as QuadMesh).size = Vector2.ONE * area_r * 2.0 * pulse
	_area_mat.set_shader_parameter("fill", 1.0)
	_area_mat.set_shader_parameter("tint", Color(GOLD.r, GOLD.g, GOLD.b, 0.55 + 0.25 * sin(t * 3.0) if waiting else 0.95))
	var hold := k == ObjectiveManager.Kind.HOLD
	_fill.visible = hold
	if hold:
		(_fill.mesh as QuadMesh).size = Vector2.ONE * area_r * 2.0
		_fill_mat.set_shader_parameter("fill", om.progress())
		_fill_mat.set_shader_parameter("dim", 0.18)
		_fill_mat.set_shader_parameter("tint", Color(TEAL.r, TEAL.g, TEAL.b, 1.0 if om.inside else 0.8))
	var defend := k == ObjectiveManager.Kind.DEFEND
	_crystal.visible = defend
	_plinth.visible = defend
	_hp_ring.visible = defend and not waiting
	if defend:
		_crystal.position.y = 1.7 + 0.1 * sin(t * 2.0)
		_crystal.rotation.y = t * 0.8
		var frac := clampf(om.crystal_hp / maxf(om.crystal_max, 1.0), 0.0, 1.0)
		(_hp_ring.mesh as QuadMesh).size = Vector2.ONE * ObjectiveManager.CRYSTAL_RADIUS * 3.2
		_hp_mat.set_shader_parameter("fill", frac)
		_hp_mat.set_shader_parameter("dim", 0.12)
		var c := TEAL.lerp(Color("#ff9f43"), 1.0 - frac)
		_hp_mat.set_shader_parameter("tint", Color(c.r, c.g, c.b, 1.0))
	_beam.visible = not waiting   # nothing marks an objective from afar until somebody has found it (the ring on the ground is all there is)
	_beam_mat.albedo_color = Color(1.0, 0.82, 0.25, 0.1)
	# totems
	var n := om.totem_pos.size() if k == ObjectiveManager.Kind.TOTEMS and not waiting else 0
	for i in maxi(n, _totem_rings.size()):
		var r := _totem_ring(i)
		r.visible = i < n
		if i < n:
			r.position = Vector3(om.totem_pos[i].x, 0.06, om.totem_pos[i].y)
			(r.mesh as QuadMesh).size = Vector2.ONE * (2.4 + 0.15 * sin(t * 4.0 + i))
