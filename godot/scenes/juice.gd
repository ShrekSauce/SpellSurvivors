class_name Juice
extends Node
## Game-feel layer, presentation only: hit-stop and screen shake driven by sim events. It never touches sim state.
##
## Hit-stop: on big events (elite kill, boss hit, player hurt, second wind) Engine.time_scale drops to ~0 for 2-4 rendered
## frames. The sim ticks at a fixed step counted in ticks, so slowing the clock only delays ticks and can't change what
## they compute (determinism holds); the sim, renderers and tweens all pause together for those frames. It is skipped
## when time is already scaled (the dev --time-scale flag) and when GameSettings.hit_stop is off.
## Shake: CameraRig.add_trauma (GameSettings.shake_strength, capped by JuiceConfig.shake_trauma_cap).

const STOP_SCALE := 0.02
const HURT_STOP_GAP := 0.4      # real seconds between hit-stops of the same kind
const BOSS_STOP_GAP := 0.6

var rig: CameraRig
var local_player: int:   # the wizard this machine controls (co-op: not always 0)
	get: return Sim.local_player_id
var _frames_left := 0
var _saved_scale := 1.0
var _stopped := false
var _next_ok := {}              # kind -> real time (s) the next hit-stop of that kind may fire

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Sim.player_hurt.connect(_on_hurt)
	Sim.enemy_died.connect(_on_died)
	Sim.boss_hit.connect(_on_boss_hit)
	Sim.bomb_blast.connect(func(_p, _r): shake(0.75); stop("bomb", 3, 0.0))
	Sim.second_wind.connect(func(pid, _p): if pid == local_player: shake(1.0); stop("wind", 4, 0.0))
	Sim.fireball_land.connect(func(_p, radius, _t, _s, _l): if radius >= 3.0: shake(0.25))
	Sim.spell_fused.connect(func(_a, _b, _c, _d): shake(0.5))
	Sim.spell_evolved.connect(func(_a, _b, _c, _d): shake(0.5))
	Sim.landing_slam.connect(func(_p, _r): shake(0.6))
	Sim.boss_phase.connect(func(_ph, _p): shake(0.8); stop("boss_phase", 3, 0.0))
	Sim.boss_defeated.connect(func(_p): shake(1.0); stop("boss_dead", 5, 0.0))
	Sim.hazard_fired.connect(_on_hazard)

func _exit_tree() -> void:
	_release()

func shake(amount: float) -> void:
	if rig != null:
		rig.add_trauma(amount)

## Freezes the game clock for `frames` rendered frames (once per `gap` real seconds per `kind`).
func stop(kind: String, frames: int, gap: float) -> void:
	if not GameSettings.hit_stop or _stopped or Engine.time_scale != 1.0 or Sim.paused:
		return
	var now := Time.get_ticks_msec() * 0.001
	if now < _next_ok.get(kind, 0.0):
		return
	_next_ok[kind] = now + gap
	_saved_scale = Engine.time_scale
	Engine.time_scale = STOP_SCALE
	_frames_left = frames
	_stopped = true

func _release() -> void:
	if _stopped:
		Engine.time_scale = _saved_scale
		_stopped = false

func _process(_delta: float) -> void:
	if _stopped:
		_frames_left -= 1
		if _frames_left <= 0:
			_release()

func _on_hurt(player_id: int, amount: float, _dir: Vector2) -> void:
	if player_id != local_player:
		return
	shake(clampf(0.28 + amount * 0.012, 0.28, 0.6))
	stop("hurt", 2, HURT_STOP_GAP)

func _on_died(pos: Vector2, _type: int, elite: bool) -> void:
	if not elite:
		return
	var p: PlayerState = Sim.players.get(local_player)
	if p != null and p.pos.distance_squared_to(pos) < 26.0 * 26.0:
		shake(0.3)
		stop("elite", 3, 0.0)

func _on_boss_hit(pos: Vector2, _amount: float, crit: bool) -> void:
	var p: PlayerState = Sim.players.get(local_player)
	if p == null or p.pos.distance_squared_to(pos) > 26.0 * 26.0:
		return
	if crit:   # a boss takes hits constantly: only crits get the freeze
		stop("boss", 2, BOSS_STOP_GAP)
		shake(0.12)

## Big circle bursts (the King's slam, meteors landing close) shake the camera a little.
func _on_hazard(kind: int, pos: Vector2, radius: float, style: int, _dir: Vector2, _len: float) -> void:
	if kind != HazardManager.Kind.CIRCLE or radius < 1.7 or style != HazardManager.Style.BOSS and style != HazardManager.Style.FIRE:
		return
	var p: PlayerState = Sim.players.get(local_player)
	if p != null and p.pos.distance_squared_to(pos) < 14.0 * 14.0:
		shake(0.22 + 0.05 * radius)
