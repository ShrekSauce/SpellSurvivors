class_name ShrineRenderer
extends Node3D
## The charge shrines (stone ring with a floating teal crystal and a ground ring that fills while you stand in it) and
## the curse shrines (dark purple obelisks with orbiting shards). Spent charge shrines go dormant: dim crystal, no ring.
## Reads Sim.shrines only.

const RING_SHADER := preload("res://scenes/loot/loot_ring.gdshader")
const TEAL := Color("#4de0c0")
const PURPLE := Color("#b06cff")

class Spot:
	var root: Node3D
	var crystal: MeshInstance3D
	var shards: Array[MeshInstance3D] = []
	var ring: MeshInstance3D
	var ring_mat: ShaderMaterial
	var light: OmniLight3D

var _spots: Array[Spot] = []
var _built_for: ShrineManager
var _glow_mat: StandardMaterial3D
var _dull_mat: StandardMaterial3D
var _stone_mat: StandardMaterial3D
var _curse_glow: StandardMaterial3D

func _ready() -> void:
	_stone_mat = LootMeshes.material()
	_glow_mat = LootMeshes.material(1.0)
	_glow_mat.emission = Color(0.1, 0.75, 0.62)
	_dull_mat = LootMeshes.material(0.0)
	_dull_mat.albedo_color = Color(0.45, 0.5, 0.55)
	_curse_glow = LootMeshes.material(1.0)
	_curse_glow.emission = Color(0.55, 0.2, 0.9)
	_build()

func _build() -> void:
	for sp in _spots:
		sp.root.queue_free()
	_spots.clear()
	_built_for = Sim.shrines
	if Sim.shrines == null:
		return
	var stone := LootMeshes.shrine_stone()
	var crystal := LootMeshes.shrine_crystal()
	var obelisk := LootMeshes.obelisk()
	var shard := LootMeshes.obelisk_shard()
	for i in Sim.shrines.count:
		var sm := Sim.shrines
		var curse := sm.kind[i] == ShrineManager.Kind.CURSE
		var sp := Spot.new()
		sp.root = Node3D.new()
		sp.root.position = Vector3(sm.pos[i].x, 0, sm.pos[i].y)
		sp.root.rotation.y = fposmod(i * 1.7, TAU)
		add_child(sp.root)
		var body := MeshInstance3D.new()
		body.mesh = obelisk if curse else stone
		body.material_override = _stone_mat
		body.scale = Vector3.ONE * (0.62 if curse else 1.5)
		sp.root.add_child(body)
		if curse:
			for k in 3:
				var s := MeshInstance3D.new()
				s.mesh = shard
				s.material_override = _curse_glow
				s.scale = Vector3.ONE * 1.2
				sp.root.add_child(s)
				sp.shards.append(s)
		else:
			sp.crystal = MeshInstance3D.new()
			sp.crystal.mesh = crystal
			sp.crystal.material_override = _glow_mat
			sp.crystal.scale = Vector3.ONE * 1.5
			sp.root.add_child(sp.crystal)
		sp.ring = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.orientation = PlaneMesh.FACE_Y
		var r := sm.radius(i)
		q.size = Vector2(r * 2.0, r * 2.0)
		sp.ring.mesh = q
		sp.ring_mat = ShaderMaterial.new()
		sp.ring_mat.shader = RING_SHADER
		sp.ring_mat.set_shader_parameter("inner", 0.455)
		sp.ring_mat.set_shader_parameter("outer", 0.5)
		sp.ring_mat.set_shader_parameter("disc", 0.07)
		var c := PURPLE if curse else TEAL
		sp.ring_mat.set_shader_parameter("tint", Color(c.r, c.g, c.b, 1.0))
		sp.ring_mat.set_shader_parameter("fill", 0.0)
		sp.ring.material_override = sp.ring_mat
		sp.ring.position.y = 0.06
		sp.ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.root.add_child(sp.ring)
		_spots.append(sp)

func _process(_delta: float) -> void:
	if Sim.shrines != _built_for:
		_build()
	var sm := Sim.shrines
	if sm == null:
		return
	var t := Time.get_ticks_msec() * 0.001
	for i in _spots.size():
		var sp := _spots[i]
		var used := sm.used[i] != 0
		var near := sm.near_id[i] >= 0
		var prog := sm.progress(i)
		if sp.crystal != null:
			sp.crystal.material_override = _dull_mat if used else _glow_mat
			sp.crystal.position.y = (1.0 if used else 1.7 + 0.12 * sin(t * 2.0 + i) + 0.25 * prog)
			sp.crystal.rotation.y = t * (0.0 if used else 0.9 + 2.5 * prog)
			sp.crystal.rotation.z = 0.0 if used else 0.0
		for k in sp.shards.size():
			var a := t * 1.1 + TAU * k / 3.0 + i
			var y := 1.9 + 0.2 * sin(t * 2.0 + k)
			sp.shards[k].position = Vector3(cos(a) * 0.8, y, sin(a) * 0.8)
			sp.shards[k].rotation.y = -a
			sp.shards[k].visible = not used
		sp.ring.visible = not used
		if not used:
			sp.ring_mat.set_shader_parameter("fill", prog)
			sp.ring_mat.set_shader_parameter("dim", 0.6 if near else 0.38)
