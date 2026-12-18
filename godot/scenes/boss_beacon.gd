class_name BossBeacon
extends Node3D
## Big maps: marks the fixed boss arena (MapDef.boss_arena). While the boss is alive a tall red light column and a pulsing
## ground ring stand on the arena, and a screen-edge arrow (own CanvasLayer, no HUD edits) points at the arena - or at the
## boss once it has walked out of it. Added by Arena only when def.boss_arena.z > 0. Presentation only, reads the sim.

const RED := Color(1.0, 0.36, 0.3)
var _arena := Vector3.ZERO
var _col: MeshInstance3D
var _ring: MeshInstance3D
var _mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _layer: CanvasLayer
var _arrow: Control
var _label: Label
var _t := 0.0
var _target := Vector2.ZERO
var _ang := 0.0
var _pos := Vector2.ZERO
var _show_arrow := false

func _ready() -> void:
	_arena = Sim.map.def.boss_arena
	position = Vector3(_arena.x, 0, _arena.y)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX   # additive was invisible on the bright ground
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.albedo_color = Color(RED.r, RED.g, RED.b, 0.3)
	_mat.disable_receive_shadows = true
	_ring_mat = _mat.duplicate()
	_ring_mat.albedo_color = Color(1.0, 0.25, 0.2, 0.85)
	_col = MeshInstance3D.new()
	_col.mesh = BigProps.beacon_column()
	_col.scale = Vector3(2.2, 70.0, 2.2)
	_col.material_override = _mat
	_col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_col)
	_ring = MeshInstance3D.new()
	_ring.mesh = _make_ring()
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	_arrow = Control.new()
	_arrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	_layer.add_child(_arrow)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", RED)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("outline_size", 5)
	_layer.add_child(_label)
	_set_visible(false)

func _make_ring() -> ArrayMesh:
	var m := ParkProps.MeshB.new()
	m.facet = 0.0
	var n := 64
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		m.quad_out(p0 * _arena.z + Vector3(0, 0.08, 0), p1 * _arena.z + Vector3(0, 0.08, 0),
			p1 * (_arena.z - 1.3) + Vector3(0, 0.08, 0), p0 * (_arena.z - 1.3) + Vector3(0, 0.08, 0), Color.WHITE, Vector3(0, -1, 0))
	return m.build()

func _set_visible(on: bool) -> void:
	_col.visible = on
	_ring.visible = on
	_arrow.visible = on and _show_arrow
	_label.visible = on and _show_arrow

func _boss_pos() -> Vector2:
	var en := Sim.enemies
	var uid: int = en.boss_info.get("uid", -1)
	for i in en.count:
		if en.uid[i] == uid:
			return en.pos[i]
	return Vector2(_arena.x, _arena.y)

func _process(delta: float) -> void:
	_t += delta
	var alive := not Sim.enemies.boss_info.is_empty() and Sim.run_state == Sim.RunState.RUNNING
	var p: PlayerState = Sim.players.get(Sim.local_player_id)
	if not alive or p == null:
		_show_arrow = false
		_set_visible(false)
		return
	var bp := _boss_pos()
	var at_arena := bp.distance_to(Vector2(_arena.x, _arena.y)) < _arena.z + 8.0
	_target = Vector2(_arena.x, _arena.y) if at_arena else bp
	_mat.albedo_color.a = 0.17 + 0.06 * sin(_t * 3.0)
	_ring_mat.albedo_color.a = 0.75 + 0.15 * sin(_t * 3.0)
	_ring.scale = Vector3.ONE * (1.0 + 0.03 * sin(_t * 3.0))
	var pos := p.prev_pos.lerp(p.pos, Sim.interp_fraction())
	var d := pos.distance_to(_target)
	var cam := get_viewport().get_camera_3d()
	_show_arrow = false
	if cam != null:
		var world := Vector3(_target.x, 1.0, _target.y)
		var vp := get_viewport().get_visible_rect().size
		var behind := cam.is_position_behind(world)
		var sp := cam.unproject_position(world)
		var on_screen := not behind and sp.x > 8.0 and sp.x < vp.x - 8.0 and sp.y > 190.0 and sp.y < vp.y - 8.0
		if not on_screen:
			_show_arrow = true
			var c := vp * 0.5
			var dir := sp - c
			if behind:
				dir = -dir
			if dir.length() < 1.0:
				dir = Vector2.UP
			# Safe rectangle: clear of the HUD (boss bar on top, spell icons top-left, gold top-right).
			var mx := 90.0
			var m_top := 215.0
			var m_bot := 80.0
			var cy := (m_top + vp.y - m_bot) * 0.5
			var ctr := Vector2(vp.x * 0.5, cy)
			var k := minf((vp.x * 0.5 - mx) / maxf(absf(dir.x), 0.001), ((vp.y - m_top - m_bot) * 0.5) / maxf(absf(dir.y), 0.001))
			_pos = ctr + dir * k
			_ang = dir.angle()
			_label.text = "%s  %d m" % [String(Sim.enemies.boss_info.get("name", "Boss")), int(d)]
			var lw := _label.get_minimum_size().x
			_label.position = Vector2(clampf(_pos.x - lw * 0.5, 8.0, vp.x - lw - 8.0), clampf(_pos.y + 24.0, 8.0, vp.y - 30.0))
	_col.visible = true
	_ring.visible = true
	_col.visible = at_arena and pos.distance_to(Vector2(_arena.x, _arena.y)) > 13.0   # the column would wash out the screen from inside the arena
	_ring.visible = at_arena
	_arrow.visible = _show_arrow
	_label.visible = _show_arrow
	if _show_arrow:
		_arrow.queue_redraw()

func _draw_arrow() -> void:
	var f := Vector2.from_angle(_ang)
	var r := Vector2(-f.y, f.x)
	var tip := _pos + f * 26.0
	var pts := PackedVector2Array([tip, _pos - f * 14.0 + r * 20.0, _pos - f * 6.0, _pos - f * 14.0 - r * 20.0])
	var sh := PackedVector2Array()
	for q in pts:
		sh.append(q + Vector2(2, 3))
	_arrow.draw_colored_polygon(sh, Color(0, 0, 0, 0.35))
	_arrow.draw_colored_polygon(pts, RED)
