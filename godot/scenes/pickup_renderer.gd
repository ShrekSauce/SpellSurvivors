class_name PickupRenderer
extends Node3D
## Draws everything on the ground, one MultiMesh per kind: XP gems (faceted mint / gold diamonds), gold coins, the power
## pickups (food heart, magnet, bomb, freeze crystal, each over a coloured glow ring) and elite chests. Plus the occasional
## twinkle from the Vfx library. Pickup bursts come from the sim's events (VfxDirector). Reads only.

const STRIDE := 16 # transform + RGBA
const SMALL := Color(0.3, 0.9, 0.7)
const BIG := Color(1.0, 0.8, 0.2)
const Meshes := preload("res://vfx/vfx_meshes.gd")
const RING_SHADER := preload("res://scenes/loot/loot_ring.gdshader")
const TWINKLE_EVERY := 0.09   # seconds between random twinkles on a visible pickup
const KINDS := 7
## Glow-ring / twinkle colour per kind (xp and gold have no ring).
const RING_COL := [Color(0.3, 0.9, 0.7), Color(1.0, 0.82, 0.25), Color(1.0, 0.35, 0.45), Color(0.45, 0.6, 1.0),
	Color(1.0, 0.55, 0.15), Color(0.55, 0.9, 1.0), Color(1.0, 0.8, 0.3)]
## Model scale and hover height per kind.
const SCALE := [1.0, 1.1, 1.7, 1.6, 1.6, 1.6, 1.6]
const HOVER := [0.5, 0.6, 1.0, 0.45, 0.45, 0.4, 0.0]

var _mm: Array[MultiMesh] = []
var _cap: Array[int] = []
var _buf: Array[PackedFloat32Array] = []
var _n: Array[int] = []
var _halo: MultiMesh
var _halo_buf := PackedFloat32Array()
var _halo_cap := 0
var _small := SMALL.srgb_to_linear()
var _big := BIG.srgb_to_linear()
var _twinkle_t := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	var meshes: Array[Mesh] = [
		Meshes.lathe([Vector2(0, 0.5), Vector2(0.3, 0.05), Vector2(0, -0.4)], 4), # xp diamond, ~0.9 tall
		LootMeshes.coin(), LootMeshes.heart(), LootMeshes.magnet(), LootMeshes.bomb(), LootMeshes.ice(),
		LootMeshes.chest(true)]
	for k in KINDS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[k]
		var mat: StandardMaterial3D
		if k == PickupManager.KIND_XP:
			mat = StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			# solid look (playtest 2026-12-17: "a little less transparent"): the grey emission washed the gems out, so they
			# are unshaded now: same mesh, size and colours, fully opaque colour
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			mat = LootMeshes.material(0.35 if k == PickupManager.KIND_GOLD else 0.12)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.custom_aabb = AABB(Vector3(-60, -1, -60), Vector3(120, 6, 120))
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_mm.append(mm)
		_cap.append(0)
		_buf.append(PackedFloat32Array())
		_n.append(0)
	# glow rings under the power pickups and chests
	_halo = MultiMesh.new()
	_halo.transform_format = MultiMesh.TRANSFORM_3D
	_halo.use_colors = true
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2.ONE
	_halo.mesh = q
	var hm := ShaderMaterial.new()
	hm.shader = RING_SHADER
	hm.set_shader_parameter("disc", 0.22)
	hm.set_shader_parameter("inner", 0.4)
	hm.set_shader_parameter("outer", 0.5)
	var hmi := MultiMeshInstance3D.new()
	hmi.multimesh = _halo
	hmi.material_override = hm
	hmi.custom_aabb = AABB(Vector3(-60, -1, -60), Vector3(120, 6, 120))
	hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hmi)

func _process(delta: float) -> void:
	var pm := Sim.pickups
	var n := pm.count
	_twinkle_t -= delta
	if _twinkle_t <= 0.0 and n > 0 and not Sim.paused_for_levelup:
		_twinkle_t = TWINKLE_EVERY
		var g := _rng.randi() % n
		var k := pm.kind[g]
		var col: Color = RING_COL[k]
		Vfx.play("xp_twinkle", pm.prev_pos[g].lerp(pm.pos[g], Sim.interp_fraction()),
			{"color": col, "height": 0.45 + HOVER[k], "size": 1.4 if k >= PickupManager.KIND_FOOD else 1.0})
	# Pass 1: count per kind and grow the buffers.
	for k in KINDS:
		_n[k] = 0
	var kinds := pm.kind
	var halos := 0
	for i in n:
		var k := kinds[i]
		_n[k] += 1
		if k >= PickupManager.KIND_FOOD:
			halos += 1
	for k in KINDS:
		if _n[k] > _cap[k]:
			_cap[k] = maxi(64, maxi(_n[k], _cap[k] * 2))
			_mm[k].instance_count = _cap[k]
			_buf[k].resize(_cap[k] * STRIDE)
	if halos > _halo_cap:
		_halo_cap = maxi(16, maxi(halos, _halo_cap * 2))
		_halo.instance_count = _halo_cap
		_halo_buf.resize(_halo_cap * STRIDE)
	# Pass 2: write (_n doubles as the cursor).
	for k in KINDS:
		_n[k] = 0
	var f := Sim.interp_fraction()
	var t := Sim.tick * Sim.tick_dt * 3.0 # sim time, so it freezes while paused
	var pos := pm.pos
	var prev := pm.prev_pos
	var val := pm.value
	var hi := 0
	for i in n:
		var k := kinds[i]
		var p := prev[i].lerp(pos[i], f)
		var a := t + i * 0.7 # spin + bob, purely visual
		var c := cos(a)
		var s := sin(a)
		var sc: float = SCALE[k]
		var col := Color.WHITE
		var y: float = HOVER[k]
		if k == PickupManager.KIND_XP:
			var big := val[i] >= 5
			sc = 0.62 if big else 0.42
			col = _big if big else _small
			y += sin(a * 1.3) * 0.08
		elif k == PickupManager.KIND_GOLD:
			sc = 0.5 if val[i] < 3 else (0.62 if val[i] < 4 else 0.8)
			y += sin(a * 1.3) * 0.06
		elif k == PickupManager.KIND_CHEST:
			# a slow rocking wiggle, so it reads as "take me"; the front faces the camera (+Z)
			a = 0.25 + sin(t * 0.5 + i) * 0.18
			c = cos(a)
			s = sin(a)
			y += 0.03 + 0.03 * sin(t * 1.7 + i)
			if val[i] > 0:
				sc *= 1.6   # an altar champion's big chest
				col = Color(1.0, 0.85, 1.25)
				if val[i] == Sim.GOBLIN_CHEST_VALUE:
					col = Color(3.2, 2.5, 0.9)   # the treasure goblin's chest: warm gold, not the altar champion's violet
		else:
			a = sin(t * 0.7 + i * 1.3) * 0.45   # rock instead of spinning: the models stay readable from the camera
			c = cos(a)
			s = sin(a)
			y += sin(t * 1.3 + i) * 0.12
		var b := _buf[k]
		var o := _n[k] * STRIDE
		_n[k] += 1
		b[o] = c * sc;  b[o + 1] = 0.0; b[o + 2] = s * sc; b[o + 3] = p.x
		b[o + 4] = 0.0; b[o + 5] = sc;  b[o + 6] = 0.0;    b[o + 7] = y
		b[o + 8] = -s * sc; b[o + 9] = 0.0; b[o + 10] = c * sc; b[o + 11] = p.y
		b[o + 12] = col.r; b[o + 13] = col.g; b[o + 14] = col.b; b[o + 15] = 1.0
		if k >= PickupManager.KIND_FOOD:
			var rc: Color = RING_COL[k]
			var pulse := 0.75 + 0.25 * sin(t * 2.0 + i)
			var rs := (2.4 if k == PickupManager.KIND_CHEST else 1.9) * (0.9 + 0.1 * pulse) * (1.6 if k == PickupManager.KIND_CHEST and val[i] > 0 else 1.0)
			var ho := hi * STRIDE
			hi += 1
			_halo_buf[ho] = rs;  _halo_buf[ho + 1] = 0.0; _halo_buf[ho + 2] = 0.0;  _halo_buf[ho + 3] = p.x
			_halo_buf[ho + 4] = 0.0; _halo_buf[ho + 5] = 1.0; _halo_buf[ho + 6] = 0.0; _halo_buf[ho + 7] = 0.06
			_halo_buf[ho + 8] = 0.0; _halo_buf[ho + 9] = 0.0; _halo_buf[ho + 10] = rs; _halo_buf[ho + 11] = p.y
			_halo_buf[ho + 12] = rc.r; _halo_buf[ho + 13] = rc.g; _halo_buf[ho + 14] = rc.b; _halo_buf[ho + 15] = 0.55 + 0.4 * pulse
	for k in KINDS:
		if _cap[k] > 0:
			_mm[k].buffer = _buf[k]
			_mm[k].visible_instance_count = _n[k]
	if _halo_cap > 0:
		_halo.buffer = _halo_buf
		_halo.visible_instance_count = hi
