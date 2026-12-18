class_name EventFx
extends Node3D
## Presentation of the 2026-12-18 enemy and map-event work. Reads sim signals only (so a client plays the host's events):
##   * enemy_burst   a splitter / brood cell cracking apart (a flash ring plus streaks of jelly and stone flung outward), the last
##                   segment of a centipede, and the treasure goblin's portal (a violet disc and ring with rising sparks)
##   * gold rush     a golden edge glow while it lasts, glints drifting up around the wizard, and a slim countdown pill
##   * goblin        a gold marker bobbing over it, and a screen-edge arrow with the seconds left while it is off screen
## One shard MultiMesh, one ring MultiMesh, one disc MultiMesh: nothing is allocated per effect.

const SHARD_CAP := 256
const RING_CAP := 48
const DISC_CAP := 8
const GOLD := Color(1.0, 0.82, 0.25)
const POINTER_RANGE := 120.0

class Shard extends RefCounted:
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var age := 0.0
	var life := 0.5
	var size := 0.12
	var grav := -14.0
	var col := Color.WHITE
	var streak := true   # drawn stretched along its velocity (a crack / chip); false: a tumbling cube

class RingFx extends RefCounted:
	var p := Vector3.ZERO
	var age := 0.0
	var life := 0.4
	var r0 := 0.3
	var r1 := 2.0
	var col := Color.WHITE

var _shards: Array = []
var _rings: Array = []
var _portals: Array = []   # [pos Vector2, age]
var _shard_mm: MultiMesh
var _ring_mm: MultiMesh
var _disc_mm: MultiMesh
var _layer: CanvasLayer
var _ui: Control
var _glow: TextureRect
var _rush_end := -1.0
var _rush_len := 20.0
var _gob_end := -1.0
var _gob_type := -2
var _ptr: Array = []            # [screen pos, angle, label]
var _mark: Array = []           # on-screen goblin: [screen pos]
var _glint_t := 0.0
var _t := 0.0

func _ready() -> void:
	_shard_mm = _make_mm(BoxMesh.new(), SHARD_CAP, true)
	(_shard_mm.mesh as BoxMesh).size = Vector3.ONE
	var torus := TorusMesh.new()
	torus.inner_radius = 0.43
	torus.outer_radius = 0.5
	torus.rings = 28
	torus.ring_segments = 6
	_ring_mm = _make_mm(torus, RING_CAP, false)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.5
	disc.height = 0.02
	disc.radial_segments = 28
	disc.rings = 1
	_disc_mm = _make_mm(disc, DISC_CAP, false)
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	_glow = TextureRect.new()
	_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.texture = _glow_texture()
	_glow.modulate.a = 0.0
	_layer.add_child(_glow)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	_layer.add_child(_ui)
	Sim.enemy_burst.connect(_on_burst)
	Sim.map_event_started.connect(_on_started)
	Sim.map_event_ended.connect(_on_ended)
	Sim.run_restarted.connect(_reset)

func _reset() -> void:
	_shards.clear()
	_rings.clear()
	_portals.clear()
	_rush_end = -1.0
	_gob_end = -1.0

func _make_mm(mesh: Mesh, cap: int, lit: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not lit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # shards pop as flat bright colours; the lighting would dull them
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.custom_aabb = AABB(Vector3(-200, -2, -200), Vector3(400, 12, 400))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mm

func _glow_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(GOLD.r, GOLD.g, GOLD.b, 0.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.5)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	return tex

# ---- events -------------------------------------------------------------------------------------------------------------

func _on_burst(pos: Vector2, kind: int, size: float) -> void:
	match kind:
		EnemyManager.BURST_SPLIT:
			_split_burst(pos, size)
		EnemyManager.BURST_CHAIN_END:
			_add_ring(pos, 0.3, 2.6, 0.45, Color(0.7, 0.95, 0.4, 0.9))
			for k in 14:
				_add_shard(pos, 1.2, Color(0.6, 0.85, 0.35) if k % 2 == 0 else Color(0.95, 0.6, 0.25), 3.0, 6.5)
		EnemyManager.BURST_PORTAL:
			_portals.append([pos, 0.0])

## The crack-apart: a bright flash ring, then streaks of jelly and chips flung out from the body; the offspring pop out through it.
func _split_burst(pos: Vector2, size: float) -> void:
	var sz := clampf(size, 0.6, 2.2)
	var cols: Array = [Color(0.95, 0.62, 0.42), Color(1.0, 0.85, 0.5), Color(0.85, 0.95, 0.7)]
	_add_ring(pos, 0.2 * sz, 1.0 * sz, 0.14, Color(1, 1, 1, 0.95))
	_add_ring(pos, 0.3 * sz, 2.4 * sz, 0.4, Color(cols[0].r, cols[0].g, cols[0].b, 0.85))
	for k in 14:
		_add_shard(pos, sz, cols[k % cols.size()], 3.2, 7.0)

func _add_ring(pos: Vector2, r0: float, r1: float, life: float, col: Color) -> void:
	if _rings.size() >= RING_CAP:
		_rings.pop_front()
	var r := RingFx.new()
	r.p = Vector3(pos.x, 0.12, pos.y)
	r.r0 = r0
	r.r1 = r1
	r.life = life
	r.col = col
	_rings.append(r)

func _add_shard(pos: Vector2, sz: float, col: Color, v_min: float, v_max: float) -> void:
	if _shards.size() >= SHARD_CAP:
		_shards.pop_front()
	var s := Shard.new()
	var a := randf() * TAU
	var sp := randf_range(v_min, v_max)
	s.p = Vector3(pos.x, 0.45 * sz, pos.y)
	s.v = Vector3(cos(a) * sp, randf_range(1.5, 4.0), sin(a) * sp)
	s.life = randf_range(0.4, 0.65)
	s.size = randf_range(0.09, 0.17) * clampf(sz, 0.7, 1.6)
	s.col = col
	_shards.append(s)

func _on_started(kind: int, _pos: Vector2, duration: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if kind == MapEventManager.Kind.GOLD_RUSH:
		_rush_end = now + duration
		_rush_len = duration
	else:
		_gob_end = now + duration

func _on_ended(kind: int, _pos: Vector2, _outcome: int) -> void:
	if kind == MapEventManager.Kind.GOLD_RUSH:
		_rush_end = -1.0
	else:
		_gob_end = -1.0

# ---- per frame -------------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	var dt := minf(delta, 0.05)
	_update_shards(dt)
	_update_rings(dt)
	_update_rush(dt)
	_update_goblin_ui()

func _update_shards(dt: float) -> void:
	var n := 0
	var i := 0
	while i < _shards.size():
		var s: Shard = _shards[i]
		s.age += dt
		if s.age >= s.life:
			_shards.remove_at(i)
			continue
		s.v.y += s.grav * dt
		s.p += s.v * dt
		if s.p.y < 0.04 and s.grav < 0.0:
			s.p.y = 0.04
			s.v = Vector3(s.v.x * 0.4, 0.0, s.v.z * 0.4)
		var u := s.age / s.life
		var k := (1.0 - u * u) * s.size
		var fwd := s.v.normalized() if s.v.length() > 0.2 else Vector3(0.0, 0.0, 1.0)
		var up := Vector3.UP if absf(fwd.y) < 0.95 else Vector3.RIGHT
		var basis := Basis.looking_at(fwd, up)
		var len := k * (3.2 if s.streak and s.v.length() > 1.5 else 1.0)
		basis = basis.scaled(Vector3(k, k, len))
		if n < SHARD_CAP:   # a burst can push the list past the pool; the extras are simply not drawn
			_shard_mm.set_instance_transform(n, Transform3D(basis, s.p))
			_shard_mm.set_instance_color(n, Color(s.col.r, s.col.g, s.col.b, 1.0))
			n += 1
		i += 1
	_shard_mm.visible_instance_count = n

func _update_rings(dt: float) -> void:
	var n := 0
	var i := 0
	while i < _rings.size():
		var r: RingFx = _rings[i]
		r.age += dt
		if r.age >= r.life:
			_rings.remove_at(i)
			continue
		var u := r.age / r.life
		var rad := lerpf(r.r0, r.r1, 1.0 - (1.0 - u) * (1.0 - u))
		_ring_mm.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(rad * 2.0, 1.0, rad * 2.0)), r.p))
		_ring_mm.set_instance_color(n, Color(r.col.r, r.col.g, r.col.b, r.col.a * (1.0 - u)))
		n += 1
		i += 1
	# portals: a violet disc and two rings that open, hold and close over PORTAL_TIME, with sparks rising out of it
	var d := 0
	var j := 0
	while j < _portals.size():
		var pt: Array = _portals[j]
		pt[1] += dt
		var age: float = pt[1]
		if age >= EnemyManager.PORTAL_TIME + 0.15:
			_portals.remove_at(j)
			continue
		var u := clampf(age / (EnemyManager.PORTAL_TIME + 0.15), 0.0, 1.0)
		var open := sin(minf(u * 1.35, 1.0) * PI * 0.5) * (1.0 - smoothstep(0.8, 1.0, u))
		var pos: Vector2 = pt[0]
		if d < DISC_CAP:
			_disc_mm.set_instance_transform(d, Transform3D(Basis.from_scale(Vector3(2.6 * open, 1.0, 2.6 * open)), Vector3(pos.x, 0.07, pos.y)))
			_disc_mm.set_instance_color(d, Color(0.42, 0.18, 0.7, 0.7 * open))
			d += 1
		if n + 2 <= RING_CAP:
			for q in 2:
				var rr := (1.35 + 0.22 * q + 0.05 * sin(_t * 12.0 + q)) * open
				_ring_mm.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(rr * 2.0, 1.0, rr * 2.0)), Vector3(pos.x, 0.1 + 0.01 * q, pos.y)))
				_ring_mm.set_instance_color(n, Color(1.0, 0.82, 0.3, 0.9 * open) if q == 0 else Color(0.8, 0.55, 1.0, 0.8 * open))
				n += 1
		if open > 0.3 and randf() < 0.8:
			var s := Shard.new()
			var a := randf() * TAU
			var rad := randf_range(0.2, 1.1)
			s.p = Vector3(pos.x + cos(a) * rad, 0.15, pos.y + sin(a) * rad)
			s.v = Vector3(0.0, randf_range(2.0, 4.5), 0.0)
			s.grav = 0.0
			s.life = 0.55
			s.size = 0.11
			s.streak = true
			s.col = GOLD if randf() < 0.5 else Color(0.85, 0.6, 1.0)
			_shards.append(s)
		j += 1
	_ring_mm.visible_instance_count = n
	_disc_mm.visible_instance_count = d

func _update_rush(dt: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var left := _rush_end - now
	var a := 0.0
	if _rush_end > 0.0 and left > 0.0:
		a = clampf(minf((_rush_len - left) / 0.6, left / 1.2), 0.0, 1.0) * (0.8 + 0.2 * sin(_t * 5.0))
		# glints drifting up around the wizard
		_glint_t -= dt
		var p: PlayerState = Sim.players.get(Sim.local_player_id)
		if _glint_t <= 0.0 and p != null:
			_glint_t = 0.05
			var s := Shard.new()
			var ang := randf() * TAU
			var rad := randf_range(2.5, 11.0)
			s.p = Vector3(p.pos.x + cos(ang) * rad, randf_range(0.2, 1.4), p.pos.y + sin(ang) * rad * 0.8)
			s.v = Vector3(0.0, randf_range(0.8, 1.8), 0.0)
			s.grav = 0.0
			s.life = randf_range(0.7, 1.2)
			s.size = randf_range(0.1, 0.17)
			s.streak = false
			s.col = GOLD if randf() < 0.7 else Color(1.0, 0.97, 0.7)
			_shards.append(s)
	_glow.modulate.a = a

# ---- goblin marker and edge pointer -------------------------------------------------------------------------------------

func _goblin_type() -> int:
	if _gob_type == -2:
		_gob_type = -1
		for k in Sim.enemies.defs.size():
			if Sim.enemies.defs[k].behavior == EnemyDef.Behavior.GOBLIN:
				_gob_type = k
				break
	return _gob_type

func _update_goblin_ui() -> void:
	_ptr.clear()
	_mark.clear()
	var gt := _goblin_type()
	var cam := get_viewport().get_camera_3d()
	var em := Sim.enemies
	if gt < 0 or cam == null or em == null or Sim.run_state != Sim.RunState.RUNNING:
		_ui.queue_redraw()
		return
	var vp := get_viewport().get_visible_rect().size
	var pl: PlayerState = Sim.players.get(Sim.local_player_id)
	for i in em.count:
		if em.type[i] != gt or em.hp[i] <= 0.0:
			continue
		var p := em.pos[i]
		var world := Vector3(p.x, 1.0, p.y)
		var behind := cam.is_position_behind(world)
		var sp := cam.unproject_position(world)
		if not behind and sp.x > 8.0 and sp.x < vp.x - 8.0 and sp.y > 150.0 and sp.y < vp.y - 8.0:
			_mark.append(cam.unproject_position(Vector3(p.x, 1.9, p.y)))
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
		var left := ceili(maxf(_gob_end - Time.get_ticks_msec() / 1000.0, 0.0))
		var dist := roundi(pl.pos.distance_to(p)) if pl != null else 0
		_ptr.append([ctr + dir * kk, dir.angle(), "%d m   %d s" % [dist, left] if _gob_end > 0.0 else "%d m" % dist])
	_ui.queue_redraw()

func _draw_ui() -> void:
	var font := _ui.get_theme_default_font()
	for pt in _ptr:
		var pos: Vector2 = pt[0]
		var f := Vector2.from_angle(pt[1])
		var r := Vector2(-f.y, f.x)
		var tip := pos + f * 14.0
		var pts := PackedVector2Array([tip, pos - f * 8.0 + r * 11.0, pos - f * 3.0, pos - f * 8.0 - r * 11.0])
		var sh := PackedVector2Array()
		for q in pts:
			sh.append(q + Vector2(1, 2))
		_ui.draw_colored_polygon(sh, Color(0, 0, 0, 0.35))
		_ui.draw_colored_polygon(pts, GOLD)
		_ui.draw_circle(pos - f * 15.0, 3.8, GOLD)
		if font != null:
			var txt: String = pt[2]
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var tp := pos - f * 30.0 - Vector2(w * 0.5, -5.0)
			_ui.draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.8))
			_ui.draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
	for m in _mark:
		var p: Vector2 = m[0] if m is Array else m
		var bob := sin(_t * 6.0) * 4.0
		var c := p + Vector2(0.0, -6.0 + bob)
		var pts := PackedVector2Array([c + Vector2(0, 11), c + Vector2(-9, -3), c + Vector2(9, -3)])
		var sh := PackedVector2Array()
		for q in pts:
			sh.append(q + Vector2(1, 2))
		_ui.draw_colored_polygon(sh, Color(0, 0, 0, 0.35))
		_ui.draw_colored_polygon(pts, GOLD)
