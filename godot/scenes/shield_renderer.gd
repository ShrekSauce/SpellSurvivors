class_name ShieldRenderer
extends Node3D
## Protective bubbles (presentation only): a big dome around every Warden (its aura), a small bubble on each enemy the
## aura currently covers, and a brighter one on Shielded elites until the shield pops. One MultiMesh of unit spheres
## with shield_bubble.gdshader (fresnel rim). Warm gold: it is hostile support, never a cool player colour.

const SHADER := preload("res://scenes/shaders/shield_bubble.gdshader")
const STRIDE := 16
const CAP := 512
const COL_AURA := Color(1.0, 0.72, 0.22, 0.55)
const COL_DOME := Color(1.0, 0.7, 0.2, 0.5)
const COL_SHIELD := Color(1.0, 0.55, 0.15, 0.95)

var _mm: MultiMesh
var _buf := PackedFloat32Array()

func _ready() -> void:
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 24
	sph.rings = 12
	_mm.mesh = sph
	_mm.instance_count = CAP
	_buf.resize(CAP * STRIDE)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = mat
	mmi.custom_aabb = AABB(Vector3(-90, -2, -90), Vector3(180, 12, 180))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _process(_delta: float) -> void:
	var em := Sim.enemies
	var f := Sim.interp_fraction()
	var n := 0
	for i in em.count:
		if em.hp[i] <= 0.0:
			continue
		var t := em.type[i]
		var is_warden := em._t_behavior[t] == EnemyDef.Behavior.WARDEN
		var aura := em.aura_t[i] > 0.0
		var shield := em.shield_hp[i] > 0.0
		if not (is_warden or aura or shield):
			continue
		if n >= CAP:
			break
		var p := em.prev_pos[i].lerp(em.pos[i], f)
		var d := em.defs[t]
		var r: float
		var y: float
		var col: Color
		if is_warden:
			r = d.aura_radius
			y = 0.0
			col = COL_DOME
		else:
			var big := 1.3 if em.elite[i] != 0 else 1.0
			r = (d.radius * 1.5 + 0.45) * big
			y = 0.55 * big
			col = COL_SHIELD if shield else COL_AURA
		_put(n, Vector3(p.x, y, p.y), r, col)
		n += 1
	_mm.visible_instance_count = n
	if n > 0:
		_mm.buffer = _buf

func _put(idx: int, p: Vector3, r: float, c: Color) -> void:
	var o := idx * STRIDE
	_buf[o] = r;   _buf[o + 1] = 0.0; _buf[o + 2] = 0.0; _buf[o + 3] = p.x
	_buf[o + 4] = 0.0; _buf[o + 5] = r; _buf[o + 6] = 0.0; _buf[o + 7] = p.y
	_buf[o + 8] = 0.0; _buf[o + 9] = 0.0; _buf[o + 10] = r; _buf[o + 11] = p.z
	_buf[o + 12] = c.r; _buf[o + 13] = c.g; _buf[o + 14] = c.b; _buf[o + 15] = c.a
