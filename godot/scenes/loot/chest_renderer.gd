class_name ChestRenderer
extends Node3D
## The gold-cost chests standing on the map (Sim.chests): a wooden chest model, a floating price tag and a radial buy-hold
## ring on the ground. Closed chests show their price (gold when affordable, red when not) and fill the ring while a
## player stands on them; opened chests lie open and empty. Reads only.

const RING_SHADER := preload("res://scenes/loot/loot_ring.gdshader")
const THEME := preload("res://scenes/ui/chunky_theme.tres")
const GOLD := Color("#ffd23f")
const RED := Color("#ff6b6b")

class Spot:
	var root: Node3D
	var model: MeshInstance3D
	var ring: MeshInstance3D
	var ring_mat: ShaderMaterial
	var label: Label3D
	var was_open := false

var _spots: Array[Spot] = []
var _closed: ArrayMesh
var _open: ArrayMesh
var _built_for: ChestManager

func _ready() -> void:
	_closed = LootMeshes.chest(false, false)
	_open = LootMeshes.chest(false, true)
	_build()

func _build() -> void:
	for sp in _spots:
		sp.root.queue_free()
	_spots.clear()
	_built_for = Sim.chests
	var mat := LootMeshes.material()
	for i in Sim.chests.count:
		var sp := Spot.new()
		sp.root = Node3D.new()
		sp.root.position = Vector3(Sim.chests.pos[i].x, 0, Sim.chests.pos[i].y)
		sp.root.rotation.y = deg_to_rad(-15.0 + 30.0 * fposmod(i * 0.618, 1.0))
		add_child(sp.root)
		sp.model = MeshInstance3D.new()
		sp.model.mesh = _closed
		sp.model.material_override = mat
		sp.model.scale = Vector3.ONE * 1.35
		sp.root.add_child(sp.model)
		sp.ring = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.orientation = PlaneMesh.FACE_Y
		q.size = Vector2(3.4, 3.4)
		sp.ring.mesh = q
		sp.ring_mat = ShaderMaterial.new()
		sp.ring_mat.shader = RING_SHADER
		sp.ring_mat.set_shader_parameter("tint", Color(GOLD.r, GOLD.g, GOLD.b, 0.9))
		sp.ring_mat.set_shader_parameter("fill", 0.0)
		sp.ring_mat.set_shader_parameter("disc", 0.08)
		sp.ring.material_override = sp.ring_mat
		sp.ring.position.y = 0.06
		sp.ring.top_level = false
		sp.ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.root.add_child(sp.ring)
		sp.label = Label3D.new()
		sp.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.label.no_depth_test = true
		sp.label.shaded = false
		sp.label.fixed_size = false
		sp.label.pixel_size = 0.012
		sp.label.font_size = 64
		sp.label.outline_size = 22
		sp.label.outline_modulate = Color("#202340")
		sp.label.position = Vector3(0, 1.9, 0)
		sp.label.render_priority = 2
		if THEME.default_font:
			sp.label.font = THEME.default_font
		sp.root.add_child(sp.label)
		_spots.append(sp)

func _process(_delta: float) -> void:
	if Sim.chests != _built_for:
		_build() # new run
	var cm := Sim.chests
	var price := cm.cost()
	var afford := Sim.gold >= price
	var t := Time.get_ticks_msec() * 0.001
	for i in _spots.size():
		var sp := _spots[i]
		var open := cm.opened[i] != 0
		if open != sp.was_open or sp.model.mesh == null:
			sp.was_open = open
			sp.model.mesh = _open if open else _closed
		sp.ring.visible = not open
		sp.label.visible = not open
		if open:
			continue
		sp.label.text = "%d" % price
		sp.label.modulate = GOLD if afford else RED
		sp.label.position.y = 1.9 + 0.08 * sin(t * 2.0 + i)
		var fill := clampf(cm.hold[i] / cm.hold_time(), 0.0, 1.0)
		var near := cm.near_id[i] >= 0
		sp.ring_mat.set_shader_parameter("fill", fill if afford else 0.0)
		sp.ring_mat.set_shader_parameter("dim", 0.3 if near else 0.14)
		sp.ring_mat.set_shader_parameter("tint", Color(GOLD.r, GOLD.g, GOLD.b, 1.0) if afford else Color(RED.r, RED.g, RED.b, 0.7))
		sp.model.position.y = 0.02 * sin(t * 3.0 + i) * (1.0 if near else 0.0)
