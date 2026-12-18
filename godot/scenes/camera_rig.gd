class_name CameraRig
extends Node3D
## Isometric-ish perspective camera that smoothly follows a sim player.

@export var player_id: int = 0
@export var pitch_deg := 50.0
@export var distance := 22.0
@export var fov := 40.0
@export var follow_rate := 6.0
## Dev: --overview raises the camera to a fixed high top-down view of the whole map.
var overview := false
const EDGE_MARGIN := 3.0   # the pivot stops this far inside the walkable edge so the view never drifts into the forest
var camera: Camera3D
## Screen shake: add_trauma() raises it (0..1); the shake strength is trauma squared and it fades out by itself.
var trauma := 0.0
const SHAKE_DECAY := 1.7
const SHAKE_OFFSET := Vector2(0.55, 0.4)   # peak camera shift (world units) at full trauma
const SHAKE_ROLL := 0.025                   # peak roll (radians)

func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = fov
	camera.current = true
	add_child(camera)
	rotation_degrees = Vector3(-pitch_deg, 0, 0)
	camera.position = Vector3(0, 0, distance)
	_snap()

func _target() -> Vector3:
	var p: PlayerState = Sim.players.get(player_id)
	if p == null:
		return global_position
	var f := Sim.interp_fraction()
	var pos := p.prev_pos.lerp(p.pos, f)
	if Sim.map:
		var b := Sim.map.bounds.grow(-EDGE_MARGIN)
		pos = pos.clamp(b.position, b.end)
	# Offset the pivot so the pivot looks at the player on the ground.
	return Vector3(pos.x, 0, pos.y)

func _snap() -> void:
	set_deferred("global_position", _target())

## Fixed top-down camera over the map centre, high enough to show all of it (dev screenshots).
func enter_overview() -> void:
	overview = true
	rotation_degrees = Vector3(-90, 0, 0)
	camera.position = Vector3(0, 0, 0)
	camera.fov = 40.0
	camera.far = 600.0
	var centre := Vector3(0.5, 175, 0.5)
	if Sim.map and Sim.map.def.boss_arena.z > 0.0:   # big maps: centre on the walkable area, high enough to fit it
		var b := Sim.map.bounds
		var c := b.get_center()
		centre = Vector3(c.x, maxf(b.size.x, b.size.y) / (2.0 * tan(deg_to_rad(camera.fov * 0.5))) * 1.06, c.y)
		camera.far = centre.y * 2.0
	set_deferred("global_position", centre) # after _snap's deferred move

func add_trauma(amount: float) -> void:
	if GameSettings.screen_shake and not overview:
		trauma = minf(1.0, trauma + amount)

func _process(delta: float) -> void:
	if overview:
		return
	_shake(delta)
	global_position = global_position.lerp(_target(), 1.0 - exp(-follow_rate * delta))
	_update_occlusion()

## Tells the prop shaders where the camera and this machine's wizard are (they fade whatever stands between).
func _update_occlusion() -> void:
	var p: PlayerState = Sim.players.get(player_id)
	if p == null or camera == null:
		return
	var pos := p.prev_pos.lerp(p.pos, Sim.interp_fraction())
	OcclusionFade.set_target(camera.global_position, Vector3(pos.x, 0.9, pos.y))

func _exit_tree() -> void:
	OcclusionFade.clear()

func _shake(delta: float) -> void:
	if trauma <= 0.0:
		if camera.h_offset != 0.0 or camera.v_offset != 0.0:
			camera.h_offset = 0.0
			camera.v_offset = 0.0
			camera.rotation.z = 0.0
		return
	trauma = maxf(0.0, trauma - SHAKE_DECAY * delta)
	var s := trauma * trauma
	var t := Time.get_ticks_msec() * 0.001
	camera.h_offset = SHAKE_OFFSET.x * s * (sin(t * 47.0) + 0.5 * sin(t * 83.0 + 1.0))
	camera.v_offset = SHAKE_OFFSET.y * s * (sin(t * 53.0 + 2.0) + 0.5 * sin(t * 97.0))
	camera.rotation.z = SHAKE_ROLL * s * sin(t * 41.0 + 0.7)
