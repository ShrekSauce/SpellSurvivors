class_name EnemyProjectileRenderer
extends Node3D
## Draws Sim.enemy_projectiles with the Vfx library's hostile-orb MultiMesh shader (one MultiMesh, the
## halo is part of the shader). The impact burst comes from the sim's enemy_proj_hit event. Reads only.

const HEIGHT := 0.9
const ORB_SIZE := 0.5

var _orbs: MultiMeshInstance3D
var _cap := 256
var _buf := PackedFloat32Array()

func _ready() -> void:
	_orbs = Vfx.make_enemy_orb_multimesh(_cap)
	add_child(_orbs)
	_buf.resize(_cap * Vfx.MM_STRIDE)

func _process(_delta: float) -> void:
	var pm := Sim.enemy_projectiles
	var n := pm.count
	if n > _cap:
		_cap = maxi(n, _cap * 2)
		_orbs.multimesh.instance_count = _cap
		_buf.resize(_cap * Vfx.MM_STRIDE)
	var f := Sim.interp_fraction()
	for i in n:
		var p := pm.prev_pos[i].lerp(pm.pos[i], f)
		Vfx.write_bolt(_buf, i, Vector3(p.x, HEIGHT, p.y), pm.vel[i], Vfx.COL_ENEMY, ORB_SIZE, 1.0, fposmod(i * 0.37, 1.0))
	_orbs.multimesh.buffer = _buf
	_orbs.multimesh.visible_instance_count = n
