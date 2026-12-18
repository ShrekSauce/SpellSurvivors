class_name EnemyRenderer
extends Node3D
## Draws Sim.enemies from the baked low-poly models (res://models/*.mesh.res), one MultiMesh per
## "layer": every enemy type has a normal layer, an elite layer (elite rim material) and a boss layer
## (the Brute uses the dedicated brute_boss mesh). One extra MultiMesh holds the floating elite crowns.
## Reads only. Instance data is written straight into flat float buffers each frame.
##
## Model conventions (models/manifest.json, tools/build_models.gd): origin at the feet, forward -Z,
## instance colour white, hit flash carried in the colour ALPHA (alpha = 1 - flash).

const STRIDE := 16 # 3x4 transform + RGBA colour
const MODEL_DIR := "res://models/"
const MATERIAL := preload("res://models/model_vc.tres")
const MATERIAL_ELITE := preload("res://models/model_vc_elite.tres")
const ELITE_SCALE := 1.3       # elites are drawn this much bigger than their normal model
const TELEGRAPH_GROW := 0.35   # charger scale-up during its telegraph
const LINE_Y := 0.06
const NO_HEADING_LIMIT := 1.0e8
const DIRT_MAX := 160
const DIRT_LIFE := 1.1
const TINT_DIRT := Color(0.42, 0.30, 0.2)
# Status tints written to the instance colour RGB (white = none). Priority: shock > root > burn > chill.
const TINT_SHOCK := Color(1.0, 0.95, 0.25)
const TINT_ROOT := Color(0.45, 1.0, 0.4)
const TINT_BURN := Color(1.0, 0.5, 0.2)
const TINT_CHILL := Color(0.5, 0.85, 1.0)
const TINT_FROZEN := Color(0.55, 0.8, 1.0)

class Layer extends RefCounted:
	var mm: MultiMesh
	var cap := 0
	var count := 0
	var buf := PackedFloat32Array()
	var scale := 1.0     # model scale for this layer
	var crown_y := 1.0   # crown height at scale 1 (manifest crown_y)
	var crown_scale := 1.5

var _layers: Array[Layer] = []   # index = type * 3 + kind (0 normal, 1 elite, 2 boss)
var _crowns: Layer
var _wisps: Layer          # the Hollow Sexton's orbiting soul-wisps (EnemyAnim.sexton_wisp), 3 per Sexton
var _sexton_type := -1
var _behavior := PackedInt32Array()
var _tele_time := PackedFloat32Array()
var _charge_len := PackedFloat32Array()
var _tints: Array[Color] = []     # per-type instance tint (EnemyDef.tint)
var _dirt_mm: MultiMesh   # burrower dirt trail (flat brown puffs along its underground path)
var _dirt_buf := PackedFloat32Array()
var _dirt_pos := PackedVector2Array()
var _dirt_born := PackedFloat32Array()
var _dirt_next := 0
var _dirt_acc := 0.0
var _line_mm: MultiMesh   # charger ground lines (flat, translucent)
var _line_cap := 0
var _line_buf := PackedFloat32Array()

func _ready() -> void:
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(MODEL_DIR + "manifest.json"))
	for d in Sim.enemies.defs:
		var model := d.model_name()
		_tints.append(d.tint)
		var crown_y := float(manifest.get(model, {}).get("crown_y", 1.0))
		_behavior.append(d.behavior)
		_tele_time.append(maxf(d.telegraph_time, 0.01))
		_charge_len.append(d.charge_speed * d.charge_time)
		if model == "hollow_sexton":
			_sexton_type = _tints.size() - 1
		var mesh: Mesh = load(MODEL_DIR + model + ".mesh.res")
		var mat_n: Material = EnemyAnim.material_for(model, MATERIAL)   # per-type walk animation
		var mat_e: Material = EnemyAnim.material_for(model, MATERIAL_ELITE)
		var normal := _make_layer(mesh, mat_n, d.model_scale, crown_y)
		var elite := _make_layer(mesh, mat_e, ELITE_SCALE * d.model_scale, crown_y)
		var boss: Layer
		if model == "brute":
			# Dedicated boss mesh, already baked big: scale 1 (do not scale it again).
			boss = _make_layer(load(MODEL_DIR + "brute_boss.mesh.res"), EnemyAnim.material_for("brute_boss", MATERIAL_ELITE), 1.0,
				float(manifest.get("brute_boss", {}).get("crown_y", crown_y)))
		elif d.final_boss:
			boss = _make_layer(mesh, mat_e, 1.0, crown_y)   # the King's mesh is already baked boss-sized
		else:
			boss = _make_layer(mesh, mat_e, ELITE_SCALE * d.boss_scale_mult, crown_y)
		boss.crown_scale = 2.2
		_layers.append(normal)
		_layers.append(elite)
		_layers.append(boss)
	_crowns = _make_layer(load(MODEL_DIR + "elite_crown.mesh.res"), MATERIAL, 1.0, 0.0, false)
	_wisps = _make_layer(load(MODEL_DIR + "hollow_sexton_wisp.mesh.res"), MATERIAL, 1.0, 0.0, false)   # emissive via the UV mask: no glow needed
	_line_mm = MultiMesh.new()
	_line_mm.transform_format = MultiMesh.TRANSFORM_3D
	_line_mm.use_colors = true
	var quad := BoxMesh.new()
	quad.size = Vector3(1.0, 0.02, 1.0)
	_line_mm.mesh = quad
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var line_mmi := MultiMeshInstance3D.new()
	line_mmi.multimesh = _line_mm
	line_mmi.material_override = lm
	line_mmi.custom_aabb = AABB(Vector3(-40, -1, -40), Vector3(80, 6, 80))
	line_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line_mmi)
	# Dirt trail of burrowing enemies: flat brown boxes, alpha fades with age.
	_dirt_mm = MultiMesh.new()
	_dirt_mm.transform_format = MultiMesh.TRANSFORM_3D
	_dirt_mm.use_colors = true
	var dirt_box := BoxMesh.new()
	dirt_box.size = Vector3(1.0, 0.16, 1.0)
	_dirt_mm.mesh = dirt_box
	_dirt_mm.instance_count = DIRT_MAX + 16
	_dirt_buf.resize((DIRT_MAX + 16) * STRIDE)
	_dirt_pos.resize(DIRT_MAX)
	_dirt_born.resize(DIRT_MAX)
	for k in DIRT_MAX:
		_dirt_born[k] = -100.0
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.vertex_color_use_as_albedo = true
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var dirt_mmi := MultiMeshInstance3D.new()
	dirt_mmi.multimesh = _dirt_mm
	dirt_mmi.material_override = dm
	dirt_mmi.custom_aabb = AABB(Vector3(-40, -1, -40), Vector3(80, 4, 80))
	dirt_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dirt_mmi)

func _make_layer(mesh: Mesh, mat: Material, scl: float, crown_y: float, shadow := true) -> Layer:
	var l := Layer.new()
	l.scale = scl
	l.crown_y = crown_y
	l.mm = MultiMesh.new()
	l.mm.transform_format = MultiMesh.TRANSFORM_3D
	l.mm.use_colors = true
	l.mm.mesh = mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = l.mm
	mmi.material_override = mat
	mmi.custom_aabb = AABB(Vector3(-40, -1, -40), Vector3(80, 8, 80))
	if not shadow:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return l

func _process(_delta: float) -> void:
	var em := Sim.enemies
	var n := em.count
	var types := em.type
	var elites := em.elite
	var pos := em.pos
	var prev := em.prev_pos
	var vel := em.vel
	var flash := em.flash
	var state := em.state
	var dirs := em.dir
	var heading := em.heading
	var burn_t := em.burn_t
	var slow_t := em.slow_t
	var stun_t := em.stun_t
	var root_t := em.root_t
	var f := Sim.interp_fraction()
	var frozen := em.freeze_t > 0.0   # freeze pickup: everything is tinted ice blue
	var clock := Sim.tick * Sim.tick_dt

	# Pass 1: count per layer and grow the buffers.
	for l in _layers:
		l.count = 0
	_crowns.count = 0
	_wisps.count = 0
	for i in n:
		var k := elites[i]
		_layers[types[i] * 3 + k].count += 1
		if k != 0:
			_crowns.count += 1
		if types[i] == _sexton_type:
			_wisps.count += EnemyAnim.SEXTON_WISPS
	for l in _layers:
		_grow(l)
	_grow(_crowns)
	_grow(_wisps)

	# Pass 2: write (count doubles as the write cursor).
	for l in _layers:
		l.count = 0
	_crowns.count = 0
	_wisps.count = 0
	var lines := 0
	var ug: Array[Vector2] = []   # burrowers underground this frame (dirt trail heads)
	for i in n:
		var t := types[i]
		var kind := elites[i]
		var l: Layer = _layers[t * 3 + kind]
		var o := l.count * STRIDE
		l.count += 1
		var p := prev[i].lerp(pos[i], f)
		var charger := _behavior[t] == EnemyDef.Behavior.CHARGER
		# Face the heading (model forward is -Z): yaw sin = -dir.x, cos = -dir.y in sim space.
		var sn := 0.0
		var cs := 1.0
		var h := heading[i]
		if charger and state[i] != EnemyManager.ST_APPROACH and dirs[i] != Vector2.ZERO:
			sn = -dirs[i].x   # locked charge direction while telegraphing / charging / recovering
			cs = -dirs[i].y
		elif h < NO_HEADING_LIMIT:
			sn = -cos(h)
			cs = -sin(h)
		else:
			var v := vel[i]
			var vl := v.length_squared()
			if vl > 0.0001:
				var inv := 1.0 / sqrt(vl)
				sn = -v.x * inv
				cs = -v.y * inv
		var s := l.scale
		if kind == 1 and (em.mods[i] & EnemyManager.MOD_CHAMPION) != 0:
			s *= 1.4   # altar champion
		var glow := 0.0
		var yo := 0.0
		var bh := _behavior[t]
		var st := state[i]
		if st == EnemyManager.ST_POP:
			# A split offspring flung outward: a little hop and a white flash as it leaves the cracked parent.
			var u := 1.0 - clampf(em.timer[i] / EnemyManager.POP_TIME, 0.0, 1.0)
			yo = sin(u * PI) * 0.6 * s
			glow = maxf(glow, (1.0 - u) * 0.55)
		elif st == EnemyManager.ST_PORTAL:
			# The treasure goblin stepping into its portal: spinning and shrinking away.
			var u := clampf(em.timer[i] / EnemyManager.PORTAL_TIME, 0.0, 1.0)
			s *= maxf(u, 0.02)
			var pa := clock * 16.0
			sn = sin(pa)
			cs = cos(pa)
			glow = maxf(glow, 0.25 * (1.0 - u))
		if bh == EnemyDef.Behavior.BURROWER and (state[i] == EnemyManager.ST_BURROW or state[i] == EnemyManager.ST_ERUPT):
			s = 0.0001   # underground: only the dirt shows
			ug.append(p)
		elif bh != EnemyDef.Behavior.CHARGER and (state[i] == EnemyManager.ST_TELEGRAPH or state[i] == EnemyManager.ST_ROAR) \
				and bh != EnemyDef.Behavior.CHASE and bh != EnemyDef.Behavior.CASTER:
			# Wind-up of a special (hexer line, spitter lob, totem pulse, King attack): a throbbing glow on the body.
			glow = 0.12 + 0.2 * (0.5 + 0.5 * sin(clock * 20.0))
		if charger and state[i] == EnemyManager.ST_TELEGRAPH:
			# Telegraph: scale-up + a pulsing white flash + a ground line along the locked charge path.
			var prog := 1.0 - clampf(em.timer[i] / _tele_time[t], 0.0, 1.0)
			s *= 1.0 + TELEGRAPH_GROW * prog
			glow = (0.15 + 0.45 * (0.5 + 0.5 * sin(prog * 30.0))) * (0.4 + 0.6 * prog)
			lines = _put_line(lines, p, dirs[i], _charge_len[t], 0.9, 0.25 + 0.6 * prog)
		var fl := flash[i]
		if fl > 0.0:
			glow = maxf(glow, minf(fl / EnemyManager.FLASH_TIME * 1.5, 1.0) * 0.8) # peak 0.8 keeps the silhouette readable in a crowd
		var b := l.buf
		b[o] = cs * s;  b[o + 1] = 0.0; b[o + 2] = sn * s; b[o + 3] = p.x
		b[o + 4] = 0.0; b[o + 5] = s;   b[o + 6] = 0.0;    b[o + 7] = yo
		b[o + 8] = -sn * s; b[o + 9] = 0.0; b[o + 10] = cs * s; b[o + 11] = p.y
		var tint := _tints[t]
		if frozen:
			tint = TINT_FROZEN
		elif stun_t[i] > 0.0:
			tint = TINT_SHOCK
		elif root_t[i] > 0.0:
			tint = TINT_ROOT
		elif burn_t[i] > 0.0:
			tint = TINT_BURN
		elif slow_t[i] > 0.0:
			tint = TINT_CHILL
		b[o + 12] = tint.r; b[o + 13] = tint.g; b[o + 14] = tint.b; b[o + 15] = 1.0 - glow
		if t == _sexton_type:
			for wk in EnemyAnim.SEXTON_WISPS:
				var wx := EnemyAnim.sexton_wisp(wk, clock + fposmod(em.uid[i] * 0.37, 6.0))
				var wo := _wisps.count * STRIDE
				_wisps.count += 1
				var wb := _wisps.buf
				var wo3 := wx.origin + Vector3(p.x, 0.0, p.y)
				wb[wo] = wx.basis.x.x; wb[wo + 1] = wx.basis.y.x; wb[wo + 2] = wx.basis.z.x; wb[wo + 3] = wo3.x
				wb[wo + 4] = wx.basis.x.y; wb[wo + 5] = wx.basis.y.y; wb[wo + 6] = wx.basis.z.y; wb[wo + 7] = wo3.y
				wb[wo + 8] = wx.basis.x.z; wb[wo + 9] = wx.basis.y.z; wb[wo + 10] = wx.basis.z.z; wb[wo + 11] = wo3.z
				wb[wo + 12] = 1.0; wb[wo + 13] = 1.0; wb[wo + 14] = 1.0; wb[wo + 15] = 1.0
		if kind != 0:
			# Floating crown above the head, slowly spinning and bobbing.
			var co := _crowns.count * STRIDE
			_crowns.count += 1
			var a := clock * 1.6 + fposmod(em.uid[i] * 2.399963, TAU)
			var cc := cos(a) * l.crown_scale
			var ss := sin(a) * l.crown_scale
			var cy := l.crown_y * s + 0.04 + sin(clock * 2.4 + a) * 0.04
			var cb := _crowns.buf
			cb[co] = cc;  cb[co + 1] = 0.0; cb[co + 2] = ss; cb[co + 3] = p.x
			cb[co + 4] = 0.0; cb[co + 5] = l.crown_scale; cb[co + 6] = 0.0; cb[co + 7] = cy
			cb[co + 8] = -ss; cb[co + 9] = 0.0; cb[co + 10] = cc; cb[co + 11] = p.y
			cb[co + 12] = 1.0; cb[co + 13] = 1.0; cb[co + 14] = 1.0; cb[co + 15] = 1.0

	_line_mm.visible_instance_count = lines
	if lines > 0:
		_line_mm.buffer = _line_buf
	_update_dirt(ug, clock, _delta)
	for l in _layers:
		_commit(l)
	_commit(_crowns)
	_commit(_wisps)

# Instance counts are final after pass 2: upload.
func _commit(l: Layer) -> void:
	if l.cap > 0:
		l.mm.buffer = l.buf
		l.mm.visible_instance_count = l.count

# Grows the layer's capacity (doubling) so buffers only reallocate occasionally.
func _grow(l: Layer) -> void:
	if l.count > l.cap:
		l.cap = maxi(64, maxi(l.count, l.cap * 2))
		l.mm.instance_count = l.cap
		l.buf.resize(l.cap * STRIDE)

# Appends one ground line (a thin box from p along d) to the line buffer; returns the new count.
func _put_line(idx: int, p: Vector2, d: Vector2, length: float, width: float, alpha: float) -> int:
	if idx >= _line_cap:
		_line_cap = maxi(32, _line_cap * 2)
		_line_mm.instance_count = _line_cap
		_line_buf.resize(_line_cap * STRIDE)
	var o := idx * STRIDE
	var mid := p + d * (length * 0.5)
	var sn := -d.x
	var cs := -d.y
	_line_buf[o] = cs * width;  _line_buf[o + 1] = 0.0; _line_buf[o + 2] = sn * length; _line_buf[o + 3] = mid.x
	_line_buf[o + 4] = 0.0;     _line_buf[o + 5] = 1.0; _line_buf[o + 6] = 0.0;         _line_buf[o + 7] = LINE_Y
	_line_buf[o + 8] = -sn * width; _line_buf[o + 9] = 0.0; _line_buf[o + 10] = cs * length; _line_buf[o + 11] = mid.y
	var c := Color(1.0, 0.25, 0.1).srgb_to_linear()
	_line_buf[o + 12] = c.r; _line_buf[o + 13] = c.g; _line_buf[o + 14] = c.b; _line_buf[o + 15] = alpha
	return idx + 1

## Dirt puffs: new ones behind every underground burrower a few times a second, drawn fading, plus a mound at each head.
func _update_dirt(heads: Array[Vector2], clock: float, delta: float) -> void:
	_dirt_acc += delta
	if _dirt_acc >= 0.07 and not heads.is_empty():
		_dirt_acc = 0.0
		for h in heads:
			_dirt_pos[_dirt_next] = h
			_dirt_born[_dirt_next] = clock
			_dirt_next = (_dirt_next + 1) % DIRT_MAX
	var n := 0
	var col := TINT_DIRT.srgb_to_linear()
	for k in DIRT_MAX:
		var age := clock - _dirt_born[k]
		if age < 0.0 or age >= DIRT_LIFE:
			continue
		var u := age / DIRT_LIFE
		n = _put_dirt(n, _dirt_pos[k], 0.8 - 0.35 * u, 0.55 * (1.0 - u), col, k * 1.7)
	for h in heads:
		n = _put_dirt(n, h, 1.25 + 0.1 * sin(clock * 14.0), 1.0, col, clock * 0.5)
	_dirt_mm.visible_instance_count = n
	if n > 0:
		_dirt_mm.buffer = _dirt_buf

func _put_dirt(idx: int, p: Vector2, size: float, alpha: float, col: Color, ang: float) -> int:
	if idx >= DIRT_MAX + 16:
		return idx
	var o := idx * STRIDE
	var c := cos(ang) * size
	var sn := sin(ang) * size
	_dirt_buf[o] = c;   _dirt_buf[o + 1] = 0.0;  _dirt_buf[o + 2] = sn;  _dirt_buf[o + 3] = p.x
	_dirt_buf[o + 4] = 0.0; _dirt_buf[o + 5] = 1.0; _dirt_buf[o + 6] = 0.0; _dirt_buf[o + 7] = 0.08
	_dirt_buf[o + 8] = -sn; _dirt_buf[o + 9] = 0.0; _dirt_buf[o + 10] = c; _dirt_buf[o + 11] = p.y
	_dirt_buf[o + 12] = col.r; _dirt_buf[o + 13] = col.g; _dirt_buf[o + 14] = col.b; _dirt_buf[o + 15] = alpha
	return idx + 1
