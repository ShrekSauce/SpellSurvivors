class_name PlayerView
extends Node3D
## Renders a PlayerState from Sim with the player's wizard model (models/wizard_*.tscn, picked through
## the WizardDef id in the player's sim state). Reads only; never writes sim state.
## Tick interpolation, facing, hurt flash (instance shader uniform "flash"), and the procedural character
## animation (WizardAnim): state is derived from PlayerState plus the sim's cast / level-up events.

const DROP_H := 24.0       # height the wizard falls from at the run start (DropFx draws the streak)
const MODEL_SCALE := 1.4   # the baked wizards are ~1.1 m tall: read poorly next to 1.6 m brutes from the game camera

@export var player_id: int = 0
var _body: Node3D          # wraps the model
var _model: Node3D
var _anim: WizardAnim
var _meshes: Array[GeometryInstance3D] = []
var _trail: Node3D
var _prev_hurt := 0.0
var _was_dashing := false
var _flash := -1.0
var _drop_seen := false    # a client has had this wizard's player_drop or landing (until then the wizard stays hidden at the run start)
var _drop_left := 0.0      # run-start drop: seconds until impact (own clock, set by Sim.player_drop)
var _squash := 0.0

func _ready() -> void:
	_body = Node3D.new()
	add_child(_body)
	_build_model()
	Sim.bolt_cast.connect(_on_bolt_cast)
	Sim.nova_cast.connect(_on_nova_cast)
	Sim.player_leveled.connect(_on_player_leveled)
	Sim.player_hurt.connect(_on_player_hurt)
	Sim.player_drop.connect(_on_player_drop)
	Sim.landing_slam.connect(_on_landing_slam)

func _build_model() -> void:
	var p: PlayerState = Sim.players.get(player_id)
	var wiz := WizardDef.by_id(p.wizard_id if p else GameSettings.wizard)
	var skin := p.skin_id if p else Meta.skin_of(wiz.id)   # cosmetic, from the join data (co-op: the roster)
	_model = SkinDefs.scene_for(wiz.id, skin).instantiate()
	_model.scale = Vector3.ONE * MODEL_SCALE
	_body.add_child(_model)
	_anim = WizardAnim.new(_model)
	SkinFx.setup(_anim, skin)
	for n in _model.find_children("*", "GeometryInstance3D", true, false):
		_meshes.append(n)
	_trail = Vfx.make_dash_trail(wiz.accent_color.lerp(Vfx.COL_DASH, 0.5))
	_trail.top_level = true # world-space: set_dir() takes the sim direction, so it must not inherit our yaw
	add_child(_trail)

func _process(delta: float) -> void:
	var p: PlayerState = Sim.players.get(player_id)
	if p == null:
		return
	var paused := Sim.paused_for_levelup
	if not paused:
		# Interpolate between last two ticks for smooth rendering.
		var f := Sim.interp_fraction()
		var pos := p.prev_pos.lerp(p.pos, f)
		position = Vector3(pos.x, 0, pos.y)
		_trail.global_position = global_position
		var fl := clampf(p.hurt_flash / PlayerState.HURT_FLASH_TIME, 0.0, 1.0) * 0.85
		if p.wind_invuln > 0.0:   # second wind: a cyan-white shimmer for the invulnerable seconds
			fl = maxf(fl, 0.35 + 0.35 * sin(Time.get_ticks_msec() * 0.025))
		_set_flash(fl)
	if _drop_phase(p, delta):
		return
	if not p.alive:
		if not _anim.dead:
			_anim.play_death()
		_trail.set_active(false)
		_anim.update(delta)
		return
	if _anim.dead:
		_anim.revive()
	if not paused:
		rotation.y = lerp_angle(rotation.y, p.facing, 1.0 - exp(-18.0 * delta))
		_prev_hurt = p.hurt_flash
		var dashing := p.is_dashing()
		if dashing and not _was_dashing:
			_anim.play_dash(_to_local(p.dash_dir))
		elif not dashing and _was_dashing:
			_anim.end_dash()
		_was_dashing = dashing
		_trail.set_active(dashing)
		if dashing:
			_trail.set_dir(p.dash_dir)
	# step rate follows the real speed (a wizard pushing against a wall barely steps)
	_anim.update(delta, 0.0, p.vel.length() if p.moving and not _was_dashing else 0.0)

func _on_player_drop(id: int, _pos: Vector2, delay: float) -> void:
	if id == player_id:
		_drop_left = delay
		_drop_seen = true

func _on_landing_slam(pos: Vector2, _r: float) -> void:
	var p: PlayerState = Sim.players.get(player_id)
	if p != null and p.pos.distance_to(pos) < 0.5:
		_drop_left = 0.0
		_drop_seen = true
		_squash = 1.0

## Run-start drop: hidden until the fall starts, then falls fast and squashes on impact. True while the wizard is in the air.
func _drop_phase(p: PlayerState, delta: float) -> bool:
	# A client builds its arena before the host's drop event reaches it: until then the wizard is not shown standing there.
	var pre_drop: bool = Sim.net_client and (Sim.tick == 0 or Net.gate_late_me) and not _drop_seen and p.drop_left > 0.0
	var locked := p.drop_left > 0.0 if not Sim.net_client else (_drop_left > 0.0 or Sim.drop_locked(player_id) or pre_drop)
	if not Sim.net_client and p.drop_left <= 0.0:
		_drop_left = 0.0
	if locked:
		if _drop_left > 0.0:
			_drop_left = maxf(0.0, _drop_left - delta)
		var fall := Sim.DROP_FALL
		_body.visible = _drop_left > 0.0 and _drop_left < fall
		var u := clampf(_drop_left / fall, 0.0, 1.0)
		_body.position.y = DROP_H * u * u
		_body.scale = Vector3(1.0 - 0.25 * u, 1.0 + 0.6 * u, 1.0 - 0.25 * u)
		_trail.set_active(false)
		return true
	_body.visible = true
	if _squash > 0.0:
		_squash = maxf(0.0, _squash - delta * 4.0)
		_body.scale = Vector3(1.0 + 0.3 * _squash, 1.0 - 0.45 * _squash, 1.0 + 0.3 * _squash)
		_body.position.y = 0.0
	elif _body.position.y != 0.0 or _body.scale != Vector3.ONE:
		_body.position.y = 0.0
		_body.scale = Vector3.ONE
	return false

## Sim-space direction -> the model's local XZ (forward = (0, -1)).
func _to_local(d: Vector2) -> Vector2:
	var l := global_transform.basis.inverse() * Vector3(d.x, 0.0, d.y)
	return Vector2(l.x, l.z)

func _near_me(pos: Vector2) -> bool:
	var p: PlayerState = Sim.players.get(player_id)
	return p != null and p.alive and pos.distance_squared_to(p.pos) < 4.0

func _on_bolt_cast(pos: Vector2, dir: Vector2, _spell_id: String, _level: int) -> void:
	if _near_me(pos):
		_anim.play_cast(_to_local(dir))

func _on_nova_cast(pos: Vector2, _radius: float, _spell_id: String, _level: int) -> void:
	if _near_me(pos):
		_anim.play_cast(Vector2.ZERO)

func _on_player_leveled(id: int, _pos: Vector2) -> void:
	if id == player_id:
		_anim.play_levelup()
## The flinch tilts along the blow: Sim.player_hurt carries the direction it travelled (sim space).
func _on_player_hurt(id: int, _amount: float, from_dir: Vector2) -> void:
	if id == player_id:
		_anim.play_hurt(_to_local(from_dir) if from_dir != Vector2.ZERO else Vector2.ZERO)

# Hurt flash through the model material's per-instance uniform (white pulse, see model_vc.gdshader).
func _set_flash(x: float) -> void:
	if is_equal_approx(x, _flash):
		return
	_flash = x
	for m in _meshes:
		m.set_instance_shader_parameter("flash", x)
