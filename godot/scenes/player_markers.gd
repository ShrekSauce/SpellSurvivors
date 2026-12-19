class_name PlayerMarkers
extends Node3D
## Co-op player identity in the world (M2): a ring in the slot colour under every wizard, a nameplate over teammates,
## and for a downed wizard the revive circle on the ground (slot-colour rim, red inside, a green fill that grows with the
## revive bar, the percentage at its near edge) and the screen-edge teammate arrows. Only added in co-op (and with the dev flag
## --bot-players); reads Sim and Net, writes nothing.

const RING_Y := 0.05
const NAME_Y := 2.75
## Screen-edge arrows to teammates who are off screen (HUD and co-op pass, 2026-12-18): colour, name, distance; dimmed while down.
const ARROW_SIDE := 70.0        # the arrows sit this far inside the left / right edge
const ARROW_TOP := 235.0        # ... below the HUD rows and the top-right teammate pills
const ARROW_BOTTOM := 90.0      # ... above the hint line
const ARROW_DIM := 0.42         # alpha of a downed or dead teammate's arrow

var _arrow_layer: CanvasLayer
var _arrow_ctl: Control
var _arrow_data: Array = []     # [{pos, ang, col, name, dist, dim}]

class Marker extends RefCounted:
	var ring: MeshInstance3D
	var label: Label3D
	var area: MeshInstance3D
	var area_mat: StandardMaterial3D
	var rim: MeshInstance3D
	var fill: MeshInstance3D
	var fill_mat: StandardMaterial3D
	var status: Label3D

var _markers: Dictionary = {}   # player id -> Marker

func _ready() -> void:
	_arrow_layer = CanvasLayer.new()
	_arrow_layer.layer = 4
	add_child(_arrow_layer)
	_arrow_ctl = Control.new()
	_arrow_ctl.theme = load("res://scenes/ui/chunky_theme.tres")
	_arrow_ctl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrow_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow_ctl.draw.connect(_draw_arrows)
	_arrow_layer.add_child(_arrow_ctl)

## Where the edge arrow for something at screen point `sp` goes: {} when it is on screen (no arrow), else {pos, ang}: the point on the
## inset rectangle in the direction of the target (flipped when the target is behind the camera) and the angle it points at.
## Pure (no nodes), so tests can check it.
static func edge_arrow(vp: Vector2, sp: Vector2, behind: bool) -> Dictionary:
	if not behind and sp.x > 8.0 and sp.x < vp.x - 8.0 and sp.y > 190.0 and sp.y < vp.y - 8.0:
		return {}
	var dir := sp - vp * 0.5
	if behind:
		dir = -dir
	if dir.length() < 1.0:
		dir = Vector2.UP
	var ctr := Vector2(vp.x * 0.5, (ARROW_TOP + vp.y - ARROW_BOTTOM) * 0.5)
	var k := minf((vp.x * 0.5 - ARROW_SIDE) / maxf(absf(dir.x), 0.001), ((vp.y - ARROW_TOP - ARROW_BOTTOM) * 0.5) / maxf(absf(dir.y), 0.001))
	return {"pos": ctr + dir * k, "ang": dir.angle()}

## The teammates an arrow can be drawn for, seen from wizard `from_id`: [{id, name, dist, dim, col}], nearest first. Everyone but the local
## player (a downed or dead wizard is listed too, dimmed). Pure sim reads, so tests can check it.
static func teammate_list(from_id: int, local_id: int) -> Array:
	var me: PlayerState = Sim.players.get(from_id)
	var out: Array = []
	if me == null:
		return out
	for id in Sim.players:
		if id == local_id:
			continue
		var o: PlayerState = Sim.players[id]
		if Net.gate_late.has(id) or o.late_state == 1:
			continue   # still loading (co-op start gate): no arrow to a wizard who is not in the world yet
		out.append({"id": id, "name": Net.name_of(id), "dist": me.pos.distance_to(o.pos), "dim": not o.alive, "col": Net.color_of(id)})
	out.sort_custom(func(a, b): return a["dist"] < b["dist"])
	return out

func _update_arrows() -> void:
	_arrow_data.clear()
	var cam := get_viewport().get_camera_3d()
	if cam != null and Sim.run_state == Sim.RunState.RUNNING:
		var vp := get_viewport().get_visible_rect().size
		var f := Sim.interp_fraction()
		var viewer := CameraRig.following if Sim.players.has(CameraRig.following) else Sim.local_player_id
		for t in teammate_list(viewer, Sim.local_player_id):
			var o: PlayerState = Sim.players[t["id"]]
			var p := o.prev_pos.lerp(o.pos, f)
			var world := Vector3(p.x, 1.0, p.y)
			var a := edge_arrow(vp, cam.unproject_position(world), cam.is_position_behind(world))
			if a.is_empty():
				continue
			a["col"] = t["col"]
			a["name"] = t["name"]
			a["dist"] = t["dist"]
			a["dim"] = t["dim"]
			_arrow_data.append(a)
	_arrow_ctl.queue_redraw()

func _draw_arrows() -> void:
	var font := _arrow_ctl.get_theme_font("font", "Label")
	for a in _arrow_data:
		var alpha := ARROW_DIM if a["dim"] else 1.0
		var col: Color = a["col"]
		col.a = alpha
		var pos: Vector2 = a["pos"]
		var fwd := Vector2.from_angle(a["ang"])
		var side := fwd.orthogonal()
		var tip := pos + fwd * 22.0
		var pts := PackedVector2Array([tip, pos - fwd * 12.0 + side * 17.0, pos - fwd * 5.0, pos - fwd * 12.0 - side * 17.0])
		var shadow := PackedVector2Array()
		for q in pts:
			shadow.append(q + Vector2(0, 3))
		_arrow_ctl.draw_colored_polygon(shadow, Color(0, 0, 0, 0.35 * alpha))
		_arrow_ctl.draw_colored_polygon(pts, col)
		_arrow_ctl.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.125, 0.137, 0.25, alpha), 3.0)
		var text := "%s  %d m" % [a["name"], roundi(a["dist"])]
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var centre: Vector2 = pos - fwd * 30.0   # the text sits behind the arrow; on the side edges it is pushed clear by half its own width
		centre.x -= fwd.x * (tw * 0.5 + 8.0)
		var tpos: Vector2 = centre + Vector2(-tw * 0.5, 6.0)
		tpos.x = clampf(tpos.x, 8.0, _arrow_ctl.size.x - tw - 8.0)
		_arrow_ctl.draw_string_outline(font, tpos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0.125, 0.137, 0.25, alpha))
		_arrow_ctl.draw_string(font, tpos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)

func _process(_delta: float) -> void:
	var f := Sim.interp_fraction()
	for id in Sim.players:
		var pl: PlayerState = Sim.players[id]
		var m: Marker = _markers.get(id)
		if m == null:
			m = _make(id)
			_markers[id] = m
		var p := pl.prev_pos.lerp(pl.pos, f)
		var at := Vector3(p.x, 0, p.y)
		var dead := not pl.alive and not pl.downed
		var waiting := Net.gate_phase != StartGate.Phase.GO or Net.gate_late.has(id) or pl.late_state == 1   # co-op start gate: no tags over a wizard who is not in the world yet
		m.ring.visible = not dead and not waiting
		m.ring.position = at + Vector3(0, RING_Y, 0)
		m.label.visible = (id != Sim.local_player_id or pl.downed) and not waiting
		m.label.position = at + Vector3(0, NAME_Y if pl.alive else 1.4, 0)
		var nm := Net.name_of(id)
		if m.label.text != nm:
			m.label.text = nm
		m.label.modulate.a = _tag_alpha(at + Vector3(0, NAME_Y, 0)) if m.label.visible and pl.alive else 1.0
		var down := pl.downed and pl.bleed_left <= 0.0   # the circle shows until the bar is full (then the landing marker takes over)
		m.area.visible = down
		m.rim.visible = down
		m.fill.visible = down and pl.revive_progress > 0.0
		m.status.visible = down or dead
		if down:
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
			var helped := Sim.revive_helpers(pl) > 0
			m.area.position = at + Vector3(0, 0.04, 0)
			m.area_mat.albedo_color = Color(1.0, 0.25, 0.2, 0.16 + 0.1 * pulse) if not helped else Color(1.0, 0.6, 0.25, 0.24)
			m.rim.position = at + Vector3(0, 0.06, 0)
			m.rim.scale = Vector3(1.0 + 0.03 * pulse, 0.1, 1.0 + 0.03 * pulse)
			var fr := clampf(pl.revive_progress, 0.0, 1.0)
			m.fill.position = at + Vector3(0, 0.05, 0)
			m.fill.scale = Vector3(maxf(fr, 0.02), 1.0, maxf(fr, 0.02))   # grows from the middle out to the rim
			m.status.position = at + Vector3(0, 0.25, float(PlayerState.CONFIG.coop_revive_radius) + 0.7)   # on the ground at the circle's near edge: clear of the name tags
			m.status.text = "%d%%" % roundi(fr * 100.0) if fr > 0.0 else "Needs a hand"
			m.status.modulate = Color("#b8ffc6") if helped and fr > 0.0 else Color("#ffb08a")
		elif dead:
			m.status.position = at + Vector3(0, 1.6, 0)
			m.status.text = "DEAD"
			m.status.modulate = Color("#c9c9d9")
	_update_arrows()
	for id in _markers.keys():
		if not Sim.players.has(id):
			var m: Marker = _markers[id]
			for n in [m.ring, m.label, m.area, m.rim, m.fill, m.status]:
				n.queue_free()
			_markers.erase(id)

## Name tags of teammates fade (not vanish) when they sit near the middle of the screen, where your own wizard and the
## fight are, so they do not pile onto the action.
func _tag_alpha(world: Vector3) -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(world):
		return 1.0
	var vp := get_viewport().get_visible_rect().size
	var d := (cam.unproject_position(world) - vp * 0.5).length() / maxf(vp.y, 1.0)
	return lerpf(0.35, 1.0, clampf((d - 0.08) / 0.17, 0.0, 1.0))

func _make(id: int) -> Marker:
	var m := Marker.new()
	var col := Net.color_of(id)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.62
	torus.outer_radius = 0.78
	torus.rings = 32
	torus.ring_segments = 6
	m.ring = MeshInstance3D.new()
	m.ring.mesh = torus
	m.ring.scale = Vector3(1.0, 0.12, 1.0)
	m.ring.material_override = _unshaded(Color(col, 0.85))
	m.ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m.ring)
	m.label = _label(Net.name_of(id), col, 44)
	add_child(m.label)
	var rr: float = PlayerState.CONFIG.coop_revive_radius
	var disc := CylinderMesh.new()
	disc.top_radius = rr
	disc.bottom_radius = rr
	disc.height = 0.02
	m.area_mat = _unshaded(Color(1, 0.3, 0.2, 0.25))
	m.area = MeshInstance3D.new()
	m.area.mesh = disc
	m.area.material_override = m.area_mat
	m.area.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m.area)
	var rim := TorusMesh.new()
	rim.inner_radius = rr - 0.09
	rim.outer_radius = rr
	rim.rings = 48
	rim.ring_segments = 4
	m.rim = MeshInstance3D.new()
	m.rim.mesh = rim
	m.rim.scale = Vector3(1.0, 0.1, 1.0)
	m.rim.material_override = _unshaded(Color(col, 0.95))
	m.rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m.rim)
	var disc2 := CylinderMesh.new()
	disc2.top_radius = rr
	disc2.bottom_radius = rr
	disc2.height = 0.02
	m.fill_mat = _unshaded(Color(0.4, 1.0, 0.5, 0.45))
	m.fill = MeshInstance3D.new()
	m.fill.mesh = disc2
	m.fill.material_override = m.fill_mat
	m.fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m.fill)
	m.status = _label("", Color.WHITE, 46)
	add_child(m.status)
	return m

func _unshaded(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = c
	mat.no_depth_test = false
	return mat

func _label(text: String, col: Color, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.shaded = false
	l.double_sided = true
	l.pixel_size = 0.008
	l.font_size = size
	l.outline_size = 16
	l.outline_modulate = Color("#202340")
	l.modulate = col
	l.render_priority = 2
	var theme: Theme = load("res://scenes/ui/chunky_theme.tres")
	if theme and theme.default_font:
		l.font = theme.default_font
	return l
