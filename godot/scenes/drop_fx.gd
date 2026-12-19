class_name DropFx
extends Node3D
## Run-start drop presentation (presentation only; the sim owns the timing, see Sim._drop_phase): a landing marker on the
## ground (warning ring at the blast radius, a warm disc that grows to fill it, a dark shadow that shrinks as the wizard
## falls), a light streak down the sky, and the impact itself (shockwave, flash, camera shake and zoom punch, hit-stop).
## PlayerView draws the falling wizard. Audio goes through the Audio autoload, guarded (a missing cue is silent).

const RING := preload("res://scenes/loot/loot_ring.gdshader")
const WARM := Color(1.0, 0.55, 0.18)
const COOL := Color(0.75, 0.95, 1.0)
const STREAK_H := 14.0

var rig: CameraRig
var juice: Juice
var _drops: Array = []   # {id, pos, left, total, ring, disc, shadow, streak}
var _waves: Array = []   # expanding shockwave rings {node, mat, t}
var _flash: ColorRect
var _fov_t := 0.0

func _ready() -> void:
	add_to_group("drop_fx")
	Sim.player_drop.connect(_on_drop)
	Sim.landing_slam.connect(_on_land)
	var cl := CanvasLayer.new()
	cl.layer = 3
	add_child(cl)
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	cl.add_child(_flash)

func _quad(col: Color, disc: float, inner: float, outer: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2.ONE
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = RING
	m.set_shader_parameter("disc", disc)
	m.set_shader_parameter("inner", inner)
	m.set_shader_parameter("outer", outer)
	m.set_shader_parameter("tint", col)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## Co-op start gate: draws the marker, shadow and streak once for a blink at `pos` (quietly), so their shaders / pipelines are
## built while the "Waiting for players" screen is up and not during the real drop (a slow machine hitches on first use).
func warm_up(pos: Vector2) -> void:
	_on_drop(-99, pos, 0.2, true)

func _on_drop(id: int, pos: Vector2, delay: float, quiet := false) -> void:
	if delay > 60.0:
		return   # a parked late wizard (Sim.LATE_PARK_S): no marker until its own drop starts
	var d := {"id": id, "pos": pos, "left": delay, "total": delay}
	d["ring"] = _quad(Color(WARM, 0.9), 0.0, 0.465, 0.5)
	d["disc"] = _quad(Color(WARM, 0.5), 0.55, 0.5, 0.5)
	d["shadow"] = _quad(Color(0, 0, 0, 0.55), 0.9, 0.5, 0.5)
	var s := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.12
	c.bottom_radius = 0.55
	c.height = STREAK_H
	s.mesh = c
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.albedo_color = Color(COOL, 0.55)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.material_override = sm
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.visible = false
	add_child(s)
	d["streak"] = s
	_drops.append(d)
	if not quiet:
		_cue("land_whoosh", pos)

func _process(delta: float) -> void:
	var i := _drops.size() - 1
	while i >= 0:
		var d: Dictionary = _drops[i]
		d["left"] -= delta
		_update_drop(d)
		if d["left"] <= -0.3:
			_free_drop(d)
			_drops.remove_at(i)
		i -= 1
	var w := _waves.size() - 1
	while w >= 0:
		var e: Dictionary = _waves[w]
		e["t"] += delta
		var u: float = clampf(e["t"] / 0.4, 0.0, 1.0)
		var node: MeshInstance3D = e["node"]
		var r: float = e["r"] * (1.0 - pow(1.0 - u, 3.0))
		node.scale = Vector3(r * 2.0, 1.0, r * 2.0)
		(node.material_override as ShaderMaterial).set_shader_parameter("tint", Color(COOL, 0.9 * (1.0 - u)))
		if u >= 1.0:
			node.queue_free()
			_waves.remove_at(w)
		w -= 1
	if _flash.color.a > 0.0:
		_flash.color.a = maxf(0.0, _flash.color.a - delta * 4.5)
	if _fov_t > 0.0 and rig != null and rig.camera != null:
		_fov_t = maxf(0.0, _fov_t - delta)
		var k := _fov_t / 0.4
		rig.camera.fov = rig.fov - 5.0 * k * k

func _update_drop(d: Dictionary) -> void:
	var pos: Vector2 = d["pos"]
	var left: float = d["left"]
	var total: float = d["total"]
	var wait := total - Sim.DROP_FALL
	var prog := clampf(1.0 - (left - Sim.DROP_FALL) / maxf(wait, 0.01), 0.0, 1.0)   # 0..1 over the wait, then 1
	var fall := clampf(left / Sim.DROP_FALL, 0.0, 1.0)                                # 1 at fall start .. 0 at impact
	var live := left > 0.0
	var ring: MeshInstance3D = d["ring"]
	var disc: MeshInstance3D = d["disc"]
	var shadow: MeshInstance3D = d["shadow"]
	var streak: MeshInstance3D = d["streak"]
	var r := Sim.LANDING_RADIUS
	ring.position = Vector3(pos.x, 0.07, pos.y)
	ring.scale = Vector3(r * 2.0, 1.0, r * 2.0)
	var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.016)
	(ring.material_override as ShaderMaterial).set_shader_parameter("tint", Color(WARM, (0.35 + 0.55 * prog) * (pulse if live else 0.0)))
	disc.position = Vector3(pos.x, 0.065, pos.y)
	var dr := r * 2.0 * (0.15 + 0.85 * prog * prog)
	disc.scale = Vector3(dr, 1.0, dr)
	(disc.material_override as ShaderMaterial).set_shader_parameter("tint", Color(WARM, (0.18 + 0.32 * prog) if live else 0.0))
	shadow.position = Vector3(pos.x, 0.075, pos.y)
	var sr := lerpf(1.4, 3.4, fall) if left < Sim.DROP_FALL else 3.4
	shadow.scale = Vector3(sr, 1.0, sr)
	(shadow.material_override as ShaderMaterial).set_shader_parameter("tint", Color(0, 0, 0, (0.25 + 0.4 * (1.0 - fall)) if live else 0.0))
	streak.visible = live and left < Sim.DROP_FALL
	if streak.visible:
		var h := PlayerView.DROP_H * fall * fall
		streak.position = Vector3(pos.x, h + STREAK_H * 0.5, pos.y)

func _free_drop(d: Dictionary) -> void:
	for k in ["ring", "disc", "shadow", "streak"]:
		(d[k] as Node).queue_free()

func _on_land(pos: Vector2, radius: float) -> void:
	for d in _drops:
		if (d["pos"] as Vector2).distance_to(pos) < 0.5:
			d["left"] = minf(d["left"], 0.0)
	var node := _quad(Color(COOL, 0.9), 0.0, 0.4, 0.5)
	node.position = Vector3(pos.x, 0.09, pos.y)
	_waves.append({"node": node, "t": 0.0, "r": radius * 1.15})
	_flash.color = Color(1, 1, 1, 0.55)
	if rig != null:
		rig.add_trauma(1.0)
	_fov_t = 0.4
	if juice != null:
		juice.stop("landing", 4, 0.0)
	_cue("bomb", pos, 0.75)

## Audio cue through the autoload, guarded: a cue that has no sound file yet is simply silent.
func _cue(id: String, pos: Vector2, pitch := 1.0) -> void:
	if Engine.has_singleton("Audio") or get_tree().root.has_node("Audio"):
		var a := get_tree().root.get_node_or_null("Audio")
		if a != null and a.has_method("has_sound") and a.has_sound(id):
			a.play(id, pos, pitch)
