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
## Screen shake: add_trauma() raises it, the shake strength is trauma squared and it fades out by itself. Tuning is in
## content/juice_config.tres (the cap on stacked sources, offsets, decay); the player's own strength is GameSettings.shake_strength.
var trauma := 0.0
const JUICE := preload("res://content/juice_config.tres")

func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = fov
	camera.current = true
	add_child(camera)
	rotation_degrees = Vector3(-pitch_deg, 0, 0)
	camera.position = Vector3(0, 0, distance)
	_snap()

var _spectate_id := -1
## The wizard this machine's camera is on right now (the HUD says "watching <name>" while it is a teammate).
static var following := -1

## The wizard the camera follows: this machine's own, or while it lies downed in co-op the nearest living teammate (kept until that
## one goes down too, so the view does not flick between two wizards). Alone, or with nobody left standing, it stays on its own.
func follow_id() -> int:
	var me: PlayerState = Sim.players.get(player_id)
	following = player_id
	if me == null or me.alive or not me.downed:
		_spectate_id = -1
		return player_id
	var cur: PlayerState = Sim.players.get(_spectate_id)
	if cur != null and cur.alive and _spectate_id != player_id:
		following = _spectate_id
		return _spectate_id
	_spectate_id = -1
	var best := INF
	for id in Sim.players:
		var o: PlayerState = Sim.players[id]
		if id != player_id and o.alive and o.pos.distance_squared_to(me.pos) < best:
			best = o.pos.distance_squared_to(me.pos)
			_spectate_id = id
	following = _spectate_id if _spectate_id >= 0 else player_id
	return following

func _target() -> Vector3:
	var p: PlayerState = Sim.players.get(follow_id())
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
	if GameSettings.shake_strength > 0.0 and not overview:
		trauma = minf(JUICE.shake_trauma_cap, trauma + amount)   # every source adds up, but never past the cap

func _process(delta: float) -> void:
	if overview:
		return
	_shake(delta)
	global_position = global_position.lerp(_target(), 1.0 - exp(-follow_rate * delta))
	_update_occlusion()

## Tells the prop shaders where the camera and this machine's wizard are (they fade whatever stands between).
func _update_occlusion() -> void:
	var p: PlayerState = Sim.players.get(follow_id())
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
	trauma = maxf(0.0, trauma - JUICE.shake_decay * delta)
	var s := trauma * trauma * GameSettings.shake_strength
	var t := Time.get_ticks_msec() * 0.001
	camera.h_offset = JUICE.shake_offset.x * s * (sin(t * 47.0) + 0.5 * sin(t * 83.0 + 1.0))
	camera.v_offset = JUICE.shake_offset.y * s * (sin(t * 53.0 + 2.0) + 0.5 * sin(t * 97.0))
	camera.rotation.z = JUICE.shake_roll * s * sin(t * 41.0 + 0.7)
