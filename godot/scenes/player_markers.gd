class_name PlayerMarkers
extends Node3D
## Co-op player identity in the world (M2): a ring in the slot colour under every wizard, a nameplate over teammates,
## and for a downed wizard the revive circle (red, filling green while a teammate stands in it) with a bleed-out
## countdown. Only added in co-op; reads Sim and Net, writes nothing.

const RING_Y := 0.05
const NAME_Y := 2.75

class Marker extends RefCounted:
	var ring: MeshInstance3D
	var label: Label3D
	var area: MeshInstance3D
	var area_mat: StandardMaterial3D
	var fill: MeshInstance3D
	var fill_mat: StandardMaterial3D
	var status: Label3D

var _markers: Dictionary = {}   # player id -> Marker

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
		m.ring.visible = not dead
		m.ring.position = at + Vector3(0, RING_Y, 0)
		m.label.visible = id != Sim.local_player_id or pl.downed
		m.label.position = at + Vector3(0, NAME_Y if pl.alive else 1.4, 0)
		var nm := Net.name_of(id)
		if m.label.text != nm:
			m.label.text = nm
		m.label.modulate.a = _tag_alpha(at + Vector3(0, NAME_Y, 0)) if m.label.visible and pl.alive else 1.0
		var down := pl.downed
		m.area.visible = down
		m.fill.visible = down and pl.revive_progress > 0.0
		m.status.visible = down or dead
		if down:
			m.area.position = at + Vector3(0, 0.04, 0)
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
			m.area_mat.albedo_color = Color(1.0, 0.25, 0.2, 0.18 + 0.12 * pulse)
			var prog := clampf(pl.revive_progress / Sim.REVIVE_TIME, 0.0, 1.0)
			m.fill.position = at + Vector3(0, 0.06, 0)
			m.fill.scale = Vector3(prog, 1.0, prog)
			m.status.position = at + Vector3(0, 2.1, 0)
			if prog > 0.0:
				m.status.text = "REVIVING %s  %d%%" % [Net.name_of(id), roundi(prog * 100.0)]
				m.status.modulate = Color("#7dff9b")
			else:
				m.status.text = "DOWNED  %ds" % ceili(pl.bleed_left)
				m.status.modulate = Color("#ff6a5a")
		elif dead:
			m.status.position = at + Vector3(0, 1.6, 0)
			m.status.text = "DEAD"
			m.status.modulate = Color("#c9c9d9")
	for id in _markers.keys():
		if not Sim.players.has(id):
			var m: Marker = _markers[id]
			for n in [m.ring, m.label, m.area, m.fill, m.status]:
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
	var disc := CylinderMesh.new()
	disc.top_radius = Sim.REVIVE_RADIUS
	disc.bottom_radius = Sim.REVIVE_RADIUS
	disc.height = 0.02
	m.area_mat = _unshaded(Color(1, 0.3, 0.2, 0.25))
	m.area = MeshInstance3D.new()
	m.area.mesh = disc
	m.area.material_override = m.area_mat
	m.area.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m.area)
	var disc2 := CylinderMesh.new()
	disc2.top_radius = Sim.REVIVE_RADIUS
	disc2.bottom_radius = Sim.REVIVE_RADIUS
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
