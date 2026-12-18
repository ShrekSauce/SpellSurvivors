class_name AltarRenderer
extends Node3D
## The summoning altars (core/altar_manager.gd): a stone dais with glowing pillars and a floating crystal. Elite altars are
## ember orange, champion altars are bigger and violet-gold. A ground ring fills while you channel, the crystal spins up
## and the ring pulses during the summon (the red warning circle itself is a normal hazard marker), and a spent altar goes
## grey with a slow ring that refills as its cooldown runs down. Small screen-edge pointers show ready altars that are
## off screen (own CanvasLayer, no HUD edits). Presentation only; reads Sim.altars.

const RING_SHADER := preload("res://scenes/loot/loot_ring.gdshader")
const EMBER := Color("#ff8a3d")
const VIOLET := Color("#c070ff")
const GREY := Color("#7a7f88")
const POINTER_RANGE := 60.0
const MAX_POINTERS := 4

class Spot:
	var root: Node3D
	var crystal: MeshInstance3D
	var tops: Array[MeshInstance3D] = []
	var ring: MeshInstance3D
	var ring_mat: ShaderMaterial
	var glow_mat: StandardMaterial3D
	var champ := false

var _spots: Array[Spot] = []
var _built_for: AltarManager
var _stone_mat: StandardMaterial3D
var _dull_mat: StandardMaterial3D
var _layer: CanvasLayer
var _arrows: Control
var _ptrs: Array = []   # [screen pos, angle, color]

func _ready() -> void:
	_stone_mat = LootMeshes.material()
	_stone_mat.albedo_color = Color(0.36, 0.34, 0.37)
	_dull_mat = LootMeshes.material(0.0)
	_dull_mat.albedo_color = Color(0.4, 0.42, 0.46)
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	_arrows = Control.new()
	_arrows.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrows.draw.connect(_draw_pointers)
	_layer.add_child(_arrows)
	_build()

func _tint(champ: bool) -> Color:
	return VIOLET if champ else EMBER

func _build() -> void:
	for sp in _spots:
		sp.root.queue_free()
	_spots.clear()
	_built_for = Sim.altars
	if Sim.altars == null:
		return
	var crystal := LootMeshes.shrine_crystal()
	for i in Sim.altars.count:
		var am := Sim.altars
		var champ := am.tier[i] == AltarManager.Tier.CHAMPION
		var c := _tint(champ)
		var sp := Spot.new()
		sp.champ = champ
		sp.root = Node3D.new()
		sp.root.position = Vector3(am.pos[i].x, 0, am.pos[i].y)
		sp.root.rotation.y = fposmod(i * 1.3, TAU)
		add_child(sp.root)
		var r := am.radius(i)
		var base := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = r * 0.62
		cyl.bottom_radius = r * 0.72
		cyl.height = 0.3
		cyl.radial_segments = 10
		cyl.rings = 1
		base.mesh = cyl
		base.material_override = _stone_mat
		base.position.y = 0.15
		sp.root.add_child(base)
		sp.glow_mat = LootMeshes.material(1.0)
		sp.glow_mat.emission = Color(c.r * 0.7, c.g * 0.5, c.b * 0.5)
		sp.glow_mat.albedo_color = c
		var n := 6 if champ else 4
		var ph := 2.4 if champ else 1.5
		for k in n:
			var a := TAU * k / n + 0.4
			var pillar := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = Vector3(0.5, ph, 0.5) * (1.2 if champ else 1.0)
			pillar.mesh = bx
			pillar.material_override = _stone_mat
			pillar.position = Vector3(cos(a) * r * 0.78, ph * 0.5, sin(a) * r * 0.78)
			pillar.rotation.y = -a
			sp.root.add_child(pillar)
			var top := MeshInstance3D.new()
			var tb := BoxMesh.new()
			tb.size = Vector3(0.32, 0.32, 0.32)
			top.mesh = tb
			top.material_override = sp.glow_mat
			top.position = Vector3(pillar.position.x, ph + 0.25, pillar.position.z)
			top.rotation = Vector3(0.6, 0.0, 0.6)
			sp.root.add_child(top)
			sp.tops.append(top)
		sp.crystal = MeshInstance3D.new()
		sp.crystal.mesh = crystal
		sp.crystal.material_override = sp.glow_mat
		sp.crystal.scale = Vector3.ONE * (2.3 if champ else 1.5)
		sp.root.add_child(sp.crystal)
		sp.ring = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.orientation = PlaneMesh.FACE_Y
		q.size = Vector2(r * 2.0, r * 2.0)
		sp.ring.mesh = q
		sp.ring_mat = ShaderMaterial.new()
		sp.ring_mat.shader = RING_SHADER
		sp.ring_mat.set_shader_parameter("inner", 0.455)
		sp.ring_mat.set_shader_parameter("outer", 0.5)
		sp.ring_mat.set_shader_parameter("disc", 0.06)
		sp.ring_mat.set_shader_parameter("tint", Color(c.r, c.g, c.b, 1.0))
		sp.ring_mat.set_shader_parameter("fill", 0.0)
		sp.ring.material_override = sp.ring_mat
		sp.ring.position.y = 0.34
		sp.ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.root.add_child(sp.ring)
		_spots.append(sp)

func _process(_delta: float) -> void:
	if Sim.altars != _built_for:
		_build()
	var am := Sim.altars
	if am == null:
		return
	var t := Time.get_ticks_msec() * 0.001
	for i in _spots.size():
		var sp := _spots[i]
		var st: int = am.state[i]
		var prog := am.progress(i)
		var c := _tint(sp.champ)
		var h := 1.0 if not sp.champ else 1.5
		match st:
			AltarManager.State.DORMANT:
				sp.crystal.material_override = _dull_mat
				sp.crystal.position.y = 0.9 * h
				sp.crystal.rotation.y = t * 0.2
				for tp in sp.tops:
					tp.material_override = _dull_mat
				sp.ring_mat.set_shader_parameter("tint", Color(GREY.r, GREY.g, GREY.b, 1.0))
				sp.ring_mat.set_shader_parameter("fill", 1.0 - am.cooldown_left_frac(i))
				sp.ring_mat.set_shader_parameter("dim", 0.1)
			AltarManager.State.SUMMONING:
				sp.crystal.material_override = sp.glow_mat
				sp.crystal.position.y = (2.0 + 0.2 * sin(t * 9.0)) * h
				sp.crystal.rotation.y = t * 7.0
				for tp in sp.tops:
					tp.material_override = sp.glow_mat
				var pulse := 0.5 + 0.5 * sin(t * 14.0)
				sp.ring_mat.set_shader_parameter("tint", Color(1.0, 0.35 + 0.4 * pulse, 0.25, 1.0))
				sp.ring_mat.set_shader_parameter("fill", 1.0)
				sp.ring_mat.set_shader_parameter("dim", 0.9)
			_:
				sp.crystal.material_override = sp.glow_mat
				sp.crystal.position.y = (1.8 + 0.12 * sin(t * 2.0 + i) + 0.4 * prog) * h
				sp.crystal.rotation.y = t * (0.7 + 4.0 * prog)
				for tp in sp.tops:
					tp.material_override = sp.glow_mat
				sp.ring_mat.set_shader_parameter("tint", Color(c.r, c.g, c.b, 1.0))
				sp.ring_mat.set_shader_parameter("fill", prog)
				sp.ring_mat.set_shader_parameter("dim", 0.6 if am.near_id[i] >= 0 else 0.38)
	_update_pointers()

# ---- screen-edge pointers for ready altars that are off screen --------------------------------------------------

func _update_pointers() -> void:
	_ptrs.clear()
	var am := Sim.altars
	var p: PlayerState = Sim.players.get(Sim.local_player_id)
	var cam := get_viewport().get_camera_3d()
	if am == null or p == null or cam == null or Sim.run_state != Sim.RunState.RUNNING:
		_arrows.queue_redraw()
		return
	var vp := get_viewport().get_visible_rect().size
	var cand: Array = []
	for i in am.count:
		if am.state[i] != AltarManager.State.READY:
			continue
		var d := p.pos.distance_to(am.pos[i])
		if d <= POINTER_RANGE:
			cand.append([d, i])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	for k in mini(cand.size(), MAX_POINTERS):
		var i: int = cand[k][1]
		var world := Vector3(am.pos[i].x, 1.0, am.pos[i].y)
		var behind := cam.is_position_behind(world)
		var sp := cam.unproject_position(world)
		if not behind and sp.x > 8.0 and sp.x < vp.x - 8.0 and sp.y > 190.0 and sp.y < vp.y - 8.0:
			continue
		var dir := sp - vp * 0.5
		if behind:
			dir = -dir
		if dir.length() < 1.0:
			dir = Vector2.UP
		var m_top := 215.0
		var m_bot := 80.0
		var mx := 70.0
		var ctr := Vector2(vp.x * 0.5, (m_top + vp.y - m_bot) * 0.5)
		var kk := minf((vp.x * 0.5 - mx) / maxf(absf(dir.x), 0.001), ((vp.y - m_top - m_bot) * 0.5) / maxf(absf(dir.y), 0.001))
		_ptrs.append([ctr + dir * kk, dir.angle(), _tint(am.tier[i] == AltarManager.Tier.CHAMPION), am.tier[i] == AltarManager.Tier.CHAMPION])
	_arrows.queue_redraw()

func _draw_pointers() -> void:
	for pt in _ptrs:
		var pos: Vector2 = pt[0]
		var f := Vector2.from_angle(pt[1])
		var r := Vector2(-f.y, f.x)
		var s := 1.25 if pt[3] else 1.0
		var tip := pos + f * 13.0 * s
		var pts := PackedVector2Array([tip, pos - f * 7.0 * s + r * 10.0 * s, pos - f * 3.0 * s, pos - f * 7.0 * s - r * 10.0 * s])
		var sh := PackedVector2Array()
		for q in pts:
			sh.append(q + Vector2(1, 2))
		_arrows.draw_colored_polygon(sh, Color(0, 0, 0, 0.35))
		_arrows.draw_colored_polygon(pts, pt[2])
		_arrows.draw_circle(pos - f * 14.0 * s, 3.5 * s, pt[2])
