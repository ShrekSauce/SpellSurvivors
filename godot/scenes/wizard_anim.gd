class_name WizardAnim
extends RefCounted
## Procedural character animation for the baked wizard scenes (models/wizard_*.tscn).
## The models are static meshes split into parts (Body, Hat, Staff, ...) whose node origins are the pivots.
## We reparent the parts under one internal "AnimPivot" (so callers may keep moving/rotating the model root
## themselves) and every frame pose that pivot (lean, squash and stretch, hop, yaw) plus each part
## (rest * delta) from a small set of layered state values and critically-underdamped springs:
##
##   locomotion  idle <-> walk crossfade by smoothed speed; step phase follows speed / STRIDE so feet never skate
##   overlays    cast (additive, ~0.2 s), hurt flinch (spring kick), dash (anticipation, stretch, landing),
##               level-up hop + hat spin, idle fidgets, menu show-off flourish
##   death       a timed sequence (stagger, headwear / staff fly off ballistically, collapse, settle) < 1.3 s
##   secondary   head gear / tools / tails follow the body through their own springs (lag, overshoot)
##
## It is presentation only: drive it with set speed + events (play_cast, play_hurt, ...). PlayerView feeds it
## from PlayerState and the sim's event signals, so a network client can do the same from replicated data.
## Rules from the model notes: never reset a part's baked rotation (Orbit's Hat is tilted), so every animated
## transform is `rest * delta`; Orbit's hands stay within ~0.07 of their rest position.

enum State { IDLE, WALK, DASH, LEVELUP, DEAD }

const STRIDE := 1.4            # metres of travel per step (one hop); step rate = speed / STRIDE
const MAX_CADENCE := 4.2       # steps per second cap
const REF_SPEED := 4.5         # walk speed the amplitudes are tuned for
const CAST_HOLD := 0.07        # s the cast pose is held after the last cast event
const DEATH_TIME := 1.2        # whole death sequence (the end screen appears at 1.3 s)
const GROUND := 0.05           # model-space height at which flung parts rest

const HEAD_GAIN := {"Hat": 1.5, "Helmet": 1.0, "Hood": 1.1, "Beret": 1.4, "Spikes": 0.8, "Helm": 1.0, "Crescent": 1.2}
const TOOLS := ["Staff", "Crystal", "Seed"]
const TAILS := {"Scarf": 1.7, "Flame": 1.4}

## Parts that fly off in the death sequence: start time, launch velocity (model units/s), spin (rad/s),
## resting euler once landed.
const FLY := {
	"orbit": {
		"Hat": {"t": 0.12, "v": Vector3(0.7, 2.7, 0.9), "spin": Vector3(2.0, 3.0, -9.0), "lay": Vector3(0, 0.0, 1.42)},
		"Staff": {"t": 0.3, "v": Vector3(1.1, 1.3, -0.3), "spin": Vector3(0, 0, -3.5), "lay": Vector3(0, 0.6, 1.5)},
	},
	"kiln": {
		"Helmet": {"t": 0.12, "v": Vector3(-0.7, 2.5, 0.9), "spin": Vector3(2.0, -2.0, 8.0), "lay": Vector3(0, 0.0, -1.2)},
		"Flame": {"t": 0.12, "v": Vector3(-0.2, 3.0, 0.2), "spin": Vector3(0, 0, 4.0), "lay": Vector3(0, 0, 0), "shrink": 0.9},
	},
	"rime": {
		"Hood": {"t": 0.12, "v": Vector3(0.6, 2.3, 0.8), "spin": Vector3(3.0, 2.0, -8.0), "lay": Vector3(0, 0.0, 1.3)},
		"Spikes": {"t": 0.12, "v": Vector3(-0.9, 2.7, 0.3), "spin": Vector3(0, 4.0, 6.0), "lay": Vector3(0, 0.0, -1.35)},
	},
	"clover": {
		"Beret": {"t": 0.12, "v": Vector3(-0.8, 2.6, 0.8), "spin": Vector3(0, 8.0, 7.0), "lay": Vector3(0.0, 0.0, -0.25)},
	},
	"volt": {
		"Helm": {"t": 0.12, "v": Vector3(0.7, 2.5, 0.9), "spin": Vector3(2.0, 3.0, -8.0), "lay": Vector3(0, 0.0, 1.3)},
		"WingL": {"t": 0.1, "v": Vector3(-1.4, 2.2, 0.3), "spin": Vector3(0, 3.0, 7.0), "lay": Vector3(0, 0.0, -1.45)},
		"WingR": {"t": 0.1, "v": Vector3(1.4, 2.4, 0.5), "spin": Vector3(0, -3.0, -7.0), "lay": Vector3(0, 0.0, 1.45)},
	},
	"dusk": {
		"Crescent": {"t": 0.12, "v": Vector3(-0.8, 2.8, 0.6), "spin": Vector3(1.0, 5.0, 6.0), "lay": Vector3(1.3, 0.0, 0.2)},
		"Hood": {"t": 0.2, "v": Vector3(0.5, 2.0, 0.7), "spin": Vector3(2.0, 2.0, -6.0), "lay": Vector3(0, 0.0, 1.3)},
	},
}

class Part extends RefCounted:
	var node: Node3D
	var rest: Transform3D
	var rot := Vector3.ZERO
	var pos := Vector3.ZERO
	var scl := Vector3.ONE

class Spring extends RefCounted:
	var x := Vector4.ZERO
	var v := Vector4.ZERO
	var k := 100.0
	var c := 8.0
	func _init(k_: float, c_: float) -> void:
		k = k_
		c = c_
	func step(target: Vector4, dt: float) -> void:
		var n := maxi(1, ceili(dt / 0.006))
		var h := dt / n
		for i in n:
			v += ((target - x) * k - v * c) * h
			x += v * h
	func kick(impulse: Vector4) -> void:
		v += impulse
	func reset() -> void:
		x = Vector4.ZERO
		v = Vector4.ZERO

class Fly extends RefCounted:
	var name := ""
	var cfg: Dictionary
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var ang := Vector3.ZERO
	var spin := Vector3.ZERO
	var launched := false
	var landed := 0.0
	var scale := 1.0

## Menu / select screens: seconds between show-off flourishes while idle (0 = never).
var showoff_every := 0.0
## Skin FX (scenes/skin_fx.gd): part name -> radians per second of constant spin about the part's own Y axis.
var spins: Dictionary = {}
var _spin_ang := {}
var state: int = State.IDLE

var _pivot: Node3D
var _parts := {}
var _kind := "orbit"
var _t := 0.0
var _rng := RandomNumberGenerator.new()

# locomotion
var _spd_t := 0.0
var _spd := 0.0
var _ww := 0.0         # walk weight 0..1
var _ph := 0.0         # step phase, advances PI per step
# overlays
var _dashing := false
var _dw := 0.0         # dash weight
var _ddir := Vector2(0, -1)
var _cast_t := 0.0
var _c := 0.0
var _cdir := Vector2(0, -1)
var _cdir_s := Vector2(0, -1)
var _cburst := 0.0     # 1 when the last cast had no direction (nova): arms/crystal burst instead of a thrust
var _lu := -1.0        # level-up / show-off timer (-1 = off)
var _lu_show := false
var _lu_landed := false
var _fid_cd := 3.0
var _fid_kind := -1
var _fid_t := 0.0
var _fid_last := -1
var _so_cd := 0.0
# springs, Vector4(pitch, roll, y, yaw)
var _lean := Spring.new(240.0, 17.0)
var _hurt := Spring.new(260.0, 11.0)
var _sqs := Spring.new(420.0, 19.0)    # .x = squash(-)/stretch(+)
var _cs := Spring.new(650.0, 27.0)     # .x = cast pose with a little overshoot
var _head := Spring.new(150.0, 6.0)
var _tool := Spring.new(95.0, 5.5)
var _tail := Spring.new(60.0, 3.6)
var _hurt_side := 1.0
# death
var _dead := false
var _td := 0.0
var _d_landed := false
var _flies: Array[Fly] = []
var _skip := {}

var dead: bool:
	get: return _dead

func _init(root: Node3D) -> void:
	_rng.randomize()
	_t = _rng.randf() * 20.0
	_fid_cd = _rng.randf_range(2.0, 5.0)
	_pivot = Node3D.new()
	_pivot.name = "AnimPivot"
	root.add_child(_pivot)
	for c in root.get_children():
		if c == _pivot or not (c is Node3D):
			continue
		var is_part: bool = c is MeshInstance3D or c.name in HEAD_GAIN or c.name in TAILS
		if not is_part:
			continue
		c.owner = null
		c.reparent(_pivot, false)
	for c in _pivot.get_children():
		var p := Part.new()
		p.node = c
		p.rest = c.transform
		_parts[String(c.name)] = p
	if _parts.has("Crescent"):
		_kind = "dusk"
	elif _parts.has("WingL"):
		_kind = "volt"
	elif _parts.has("Hat"):
		_kind = "orbit"
	elif _parts.has("Helmet"):
		_kind = "kiln"
	elif _parts.has("Hood"):
		_kind = "rime"
	elif _parts.has("Beret"):
		_kind = "clover"
	_so_cd = showoff_every * 0.6

# ------------------------------------------------------------------------------------------ events (public API)

## Move speed in m/s (world), set every frame; step rate follows it.
## Makes the idle fidgets reproducible (the opening cutscene must look the same on every launch).
func seed_idle(seed_value: int) -> void:
	_rng.seed = seed_value
	_t = 7.0
	_fid_cd = 3.5

func set_speed(v: float) -> void:
	_spd_t = maxf(v, 0.0)

## Dash start. `dir` is the dash direction in the model's local XZ plane (x, z); forward is (0, -1).
func play_dash(dir: Vector2 = Vector2(0, -1)) -> void:
	if _dead:
		return
	_dashing = true
	if dir.length_squared() > 0.01:
		_ddir = dir.normalized()
	_sqs.x.x = -0.22        # anticipation squash, springs up into the stretch
	_sqs.v.x = 0.0

func end_dash() -> void:
	if _dashing and not _dead:
		_sqs.x.x = -0.3     # landing squash, the spring bounces it back out
		_sqs.v.x = 0.0
		_hurt.kick(Vector4(-2.5, 0, 0, 0))
	_dashing = false

## Quick staff / hand thrust and a lean toward `dir` (local XZ). A zero dir is a radial burst (nova).
func play_cast(dir: Vector2 = Vector2.ZERO) -> void:
	if _dead:
		return
	_cast_t = CAST_HOLD
	if dir.length_squared() > 0.01:
		_cdir = dir.normalized()
		_cburst = 0.0
	else:
		_cburst = 1.0

## Flinch: knockback tilt and a squash.
## `blow` (local XZ, forward = (0, -1)) is the direction the hit travelled: a blow from the front (travelling backward,
## +y) tilts the wizard back, one from the right (travelling -x) rolls them left. Zero = the old alternating flinch.
func play_hurt(blow: Vector2 = Vector2.ZERO) -> void:
	if _dead:
		return
	_hurt_side = -_hurt_side
	if blow.length_squared() > 0.01:
		var b := blow.normalized()
		_hurt.kick(Vector4(7.5 * b.y, -5.0 * b.x, 0.0, -3.0 * b.x))
	else:
		_hurt.kick(Vector4(7.0, _hurt_side * 4.5, 0.0, _hurt_side * 3.0))
	_sqs.kick(Vector4(-3.5, 0, 0, 0))

func play_levelup(show_off: bool = false) -> void:
	if _dead or _lu >= 0.0:
		return
	_lu = 0.0
	_lu_show = show_off
	_lu_landed = false

## Menu flourish: spin, hop, staff twirl.
func play_showoff() -> void:
	play_levelup(true)

func play_death() -> void:
	if _dead:
		return
	_dead = true
	_td = 0.0
	_d_landed = false
	_dashing = false
	_lu = -1.0
	state = State.DEAD
	_flies.clear()
	var cfg: Dictionary = FLY.get(_kind, {})
	for n in cfg:
		if not _parts.has(n):
			continue
		var f := Fly.new()
		f.name = n
		f.cfg = cfg[n]
		f.pos = (_parts[n] as Part).rest.origin
		_flies.append(f)
	_hurt.kick(Vector4(8.0, 3.0, 0, 2.0))
	_sqs.kick(Vector4(-4.0, 0, 0, 0))

func revive() -> void:
	_dead = false
	_flies.clear()
	_skip.clear()
	for s in [_lean, _hurt, _sqs, _cs, _head, _tool, _tail]:
		s.reset()
	_cast_t = 0.0
	_c = 0.0
	_lu = -1.0
	_dashing = false
	state = State.IDLE
	reset()

## Restores every part to its rest pose.
func reset() -> void:
	_pivot.transform = Transform3D.IDENTITY
	for n in _parts:
		var p: Part = _parts[n]
		p.node.transform = p.rest

## `walk`: 0 idle .. 1 walking (legacy; used when no speed is set). Call every frame.
func update(delta: float, walk: float = 0.0, speed: float = -1.0) -> void:
	delta = minf(delta, 0.05)
	if speed >= 0.0:
		_spd_t = speed
	elif walk > 0.0 or _spd_t == 0.0:
		_spd_t = walk * REF_SPEED
	_t += delta
	for n in _parts:
		var p: Part = _parts[n]
		p.rot = Vector3.ZERO
		p.pos = Vector3.ZERO
		p.scl = Vector3.ONE
	if _dead:
		_step_dead(delta)
	else:
		_step_alive(delta)
	for n in spins:
		_spin_ang[n] = fmod(float(_spin_ang.get(n, 0.0)) + float(spins[n]) * delta, TAU)
		_r(n, Vector3(0.0, _spin_ang[n], 0.0))
	_apply()

# ------------------------------------------------------------------------------------------------- helpers

func _has(n: String) -> bool:
	return _parts.has(n)

func _r(n: String, v: Vector3) -> void:
	if _parts.has(n):
		(_parts[n] as Part).rot += v

func _p(n: String, v: Vector3) -> void:
	if _parts.has(n):
		(_parts[n] as Part).pos += v

func _s(n: String, v: Vector3) -> void:
	if _parts.has(n):
		(_parts[n] as Part).scl *= v

func _ss(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)

func _apply() -> void:
	for n in _parts:
		if _skip.has(n):
			continue
		var p: Part = _parts[n]
		var b := p.rest.basis * Basis.from_euler(p.rot) * Basis.from_scale(p.scl)
		p.node.transform = Transform3D(b, p.rest.origin + p.pos)

func _set_pivot(pitch: float, yaw: float, roll: float, y: float, sq: float) -> void:
	var sy := 1.0 + sq
	var sxz := 1.0 / sqrt(maxf(sy, 0.2))
	var b := Basis.from_euler(Vector3(pitch, yaw, roll)) * Basis.from_scale(Vector3(sxz, sy, sxz))
	_pivot.transform = Transform3D(b, Vector3(0, y, 0))

# ------------------------------------------------------------------------------------------------ alive

func _step_alive(dt: float) -> void:
	# --- inputs, smoothed (these are the crossfades)
	_spd = lerpf(_spd, _spd_t, 1.0 - exp(-9.0 * dt))
	var ww_t := 0.0 if _dashing else clampf(_spd / 0.9, 0.0, 1.0)
	_ww = lerpf(_ww, ww_t, 1.0 - exp(-10.0 * dt))
	_dw = move_toward(_dw, 1.0 if _dashing else 0.0, dt * 14.0)
	var cadence := minf(_spd / STRIDE, MAX_CADENCE)
	_ph += cadence * PI * dt
	var amp := _ww * clampf(_spd / REF_SPEED, 0.6, 1.25)
	var sph := sin(_ph)
	var hop := absf(sph)
	var idle := 1.0 - _ww

	_cast_t = maxf(0.0, _cast_t - dt)
	var casting := _cast_t > 0.0
	_c = move_toward(_c, 1.0 if casting else 0.0, dt * (16.0 if casting else 9.0))
	_cdir_s = _cdir_s.lerp(_cdir, 1.0 - exp(-22.0 * dt)).normalized()
	_cs.step(Vector4(_c, 0, 0, 0), dt)
	var cs := _cs.x.x
	var cdir_m := 1.0 - _cburst

	# --- state label (for debugging / tests)
	if _lu >= 0.0:
		state = State.LEVELUP
	elif _dashing:
		state = State.DASH
	elif _ww > 0.3:
		state = State.WALK
	else:
		state = State.IDLE

	# --- level-up / show-off hop
	var lu_y := 0.0
	var lu_sq := 0.0
	var lu_yaw := 0.0
	var lu_arms := 0.0
	var lu_hat := 0.0
	var lu_t := 0.0
	if _lu >= 0.0:
		_lu += dt
		var dur := 1.05 if _lu_show else 0.78
		var crouch := 0.13
		var air := 0.46 if _lu_show else 0.42
		if _lu < crouch:
			lu_sq = -0.3 * sin(_lu / crouch * PI * 0.5)
		elif _lu < crouch + air:
			var u := (_lu - crouch) / air
			lu_y = (0.5 if _lu_show else 0.4) * 4.0 * u * (1.0 - u)
			lu_sq = -0.3 * maxf(0.0, 1.0 - u * 7.0) + 0.17 * sin(u * PI)
		else:
			if not _lu_landed:
				_lu_landed = true
				_sqs.x.x = -0.3
				_sqs.v.x = 0.0
				_hurt.kick(Vector4(-3.0, 0, 0, 0))
		lu_t = clampf((_lu - 0.1) / (0.62 if _lu_show else 0.5), 0.0, 1.0)
		lu_hat = 1.0 - pow(1.0 - lu_t, 3.0)       # ease-out spin
		lu_arms = _ss(0.05, 0.25, _lu) - _ss(0.5, 0.75, _lu)
		if _lu_show:
			lu_yaw = TAU * _ss(0.1, 0.7, _lu)
		if _lu >= dur:
			_lu = -1.0

	# --- idle fidgets / menu show-off (only while standing around)
	var calm := _ww < 0.05 and _lu < 0.0 and not _dashing and _c < 0.05
	var fid_e := 0.0
	var fid_u := 0.0
	var fid_yaw := 0.0
	if calm:
		if _fid_kind < 0:
			_fid_cd -= dt
			if _fid_cd <= 0.0:
				var k := _rng.randi() % 3
				if k == _fid_last:
					k = (k + 1) % 3
				_fid_last = k
				_fid_kind = k
				_fid_t = 0.0
		if showoff_every > 0.0 and _fid_kind < 0:
			_so_cd -= dt
			if _so_cd <= 0.0:
				_so_cd = showoff_every
				play_showoff()
	elif _fid_kind >= 0 and _ww > 0.2:
		_fid_kind = -1
		_fid_cd = _rng.randf_range(3.0, 6.0)
	if _fid_kind >= 0:
		var dur := [1.0, 1.9, 1.3][_fid_kind] as float
		_fid_t += dt
		fid_u = clampf(_fid_t / dur, 0.0, 1.0)
		match _fid_kind:
			0: fid_e = _ss(0.0, 0.25, fid_u) - _ss(0.72, 1.0, fid_u)                         # tip
			1: fid_yaw = 0.75 * (_ss(0.0, 0.18, fid_u) - _ss(0.3, 0.46, fid_u)) \
				- 0.75 * (_ss(0.46, 0.64, fid_u) - _ss(0.8, 1.0, fid_u))                # look around
			2: fid_e = sin(fid_u * PI)                                                   # per-wizard trick
		if _fid_t >= dur:
			_fid_kind = -1
			_fid_cd = _rng.randf_range(3.5, 7.0)

	# --- lean target (pitch, roll, -, yaw) and the springs
	var tp := (-0.16 if _kind == "dusk" else -0.07) * amp
	var tr := 0.0
	var ty := fid_yaw
	tp += _ddir.y * 0.62 * _dw
	tr += -_ddir.x * 0.62 * _dw
	tp += _cdir_s.y * 0.24 * cs * cdir_m - 0.03 * cs * _cburst
	tr += -_cdir_s.x * 0.24 * cs * cdir_m
	ty += atan2(-_cdir_s.x, -_cdir_s.y) * 0.45 * cs * cdir_m
	if _fid_kind == 0:
		tp += -0.13 * fid_e
	_lean.step(Vector4(tp, tr, 0.0, ty), dt)
	_hurt.step(Vector4.ZERO, dt)
	var sq_t := 0.22 * _dw + 0.05 * cs + 0.04 * cs * _cburst + lu_sq
	_sqs.step(Vector4(sq_t, 0, 0, 0), dt)

	var pitch := _lean.x.x + _hurt.x.x
	# Dusk has no feet: it glides (small roll, smooth bob, no waddle hop or squash). Volt's static hop is a fidget.
	var glide := _kind == "dusk"
	var roll := _lean.x.y + _hurt.x.y + (0.03 if glide else 0.11) * sph * amp
	var yaw := _lean.x.w + _hurt.x.w * 0.5 + lu_yaw
	var y := 0.055 * hop * amp + 0.035 * _dw + lu_y + maxf(0.0, _hurt.x.z)
	var sq := _sqs.x.x + 0.05 * (2.0 * hop - 1.0) * amp + 0.028 * sin(_t * 2.7) * idle
	if glide:
		y = 0.02 + 0.03 * sin(_t * 1.9) * (0.4 + 0.6 * idle) + 0.03 * amp * sin(_ph * 2.0 - 1.0) \
			+ 0.035 * _dw + lu_y + maxf(0.0, _hurt.x.z)
		sq = _sqs.x.x + 0.012 * sin(_t * 2.3) * idle
	elif _kind == "volt" and _fid_kind == 2:
		y += 0.1 * absf(sin(fid_u * TAU))          # little static hops (two of them)
		sq += 0.05 * (absf(sin(fid_u * TAU)) - 0.5) * fid_e
	_set_pivot(pitch, yaw, roll, y, sq)

	# --- secondary motion: springs chase the body's pose; parts show the difference
	var eff := Vector4(pitch, roll, y + sq * 0.6, yaw - lu_yaw)
	_head.step(eff, dt)
	_tool.step(eff, dt)
	_tail.step(eff, dt)
	var dh := _head.x - eff
	var dtl := _tool.x - eff
	var dtail := _tail.x - eff

	for n in HEAD_GAIN:
		var g: float = HEAD_GAIN[n]
		var ph := float(n.length()) * 0.7
		_r(n, Vector3(dh.x * g, dh.w * g, dh.y * g))
		_p(n, Vector3(0, dh.z * 0.9 * g, 0))
		_r(n, Vector3(0.05 * sin(_t * 1.7 + ph), 0.0, 0.06 * sin(_t * 1.3 + ph)) * (1.0 - 0.5 * _ww))
		_p(n, Vector3(0, 0.01 * sin(_t * 2.7 - 0.6), 0) * idle)
	for n in TAILS:
		var g: float = TAILS[n]
		_r(n, Vector3(dtail.x * g, 0.0, dtail.y * g))
	# head gear tricks: fidget tip and level-up spin
	for n in ["Hat", "Helmet", "Hood", "Beret", "Helm"]:
		if _has(n):
			if _fid_kind == 0:
				_r(n, Vector3(-0.55 * fid_e, 0.0, 0.18 * sin(fid_u * 22.0) * fid_e))
				_p(n, Vector3(0, 0.07 * fid_e, -0.02 * fid_e))
			_r(n, Vector3(0, TAU * lu_hat, 0))
			_p(n, Vector3(0, 0.1 * sin(lu_t * PI), 0))
			if _fid_kind == 1:
				_r(n, Vector3(0, -fid_yaw * 0.35, 0))
	for n in TOOLS:
		if _has(n):
			_r(n, Vector3(dtl.x * 1.1, 0.0, dtl.y * 1.1))
			_p(n, Vector3(0, dtl.z * 0.7, 0))

	_pose_wizard(sph, amp, idle, cs, lu_arms, lu_t, fid_e, fid_u)

## Per-wizard character on top of the shared body/overlap motion.
func _pose_wizard(sph: float, amp: float, idle: float, cs: float, lu_arms: float, lu_t: float,
		fid_e: float, fid_u: float) -> void:
	var cth := Vector3(_cdir_s.x, 0.0, _cdir_s.y) * (1.0 - _cburst)  # local thrust direction
	var swing := sph * amp
	var dw := _dw
	match _kind:
		"volt":
			# Arms swing like Kiln's; the lightning wings flap with the stride, crackle (fast jitter plus random
			# bursts) and flare on cast / level-up; the static hop fidget makes them go wild.
			var raise := lu_arms * 2.6 + (cs * _cburst) * 1.8
			var swing_a := 0.5 * swing + 0.06 * sin(_t * 1.9) * idle
			_r("ArmL", Vector3(swing_a - 0.8 * dw + 0.7 * cs * (1.0 - _cburst) + raise, 0, -0.1 * dw - 0.3 * raise))
			_r("ArmR", Vector3(-swing_a - 0.8 * dw + 1.2 * cs * (1.0 - _cburst) + raise, 0, 0.1 * dw + 0.3 * raise))
			_r("ArmL", Vector3(0, 0, -0.05 * sin(_t * 1.5 + 1.0)) * idle)
			_r("ArmR", Vector3(0, 0, 0.05 * sin(_t * 1.5 + 2.0)) * idle)
			if _fid_kind == 0:
				_r("ArmR", Vector3(2.4 * fid_e, 0, 0.2 * fid_e))
			var burst := pow(maxf(0.0, sin(_t * 7.3) * sin(_t * 3.1 + 1.0)), 3.0)
			var wild := fid_e if _fid_kind == 2 else 0.0
			var flap := 0.07 * sin(_t * 2.3) + 0.13 * sph * amp + 0.3 * cs + 0.45 * lu_arms + 0.1 * dw \
				+ 0.1 * burst * sin(_t * 31.0) + 0.3 * wild * sin(fid_u * TAU * 5.0)
			var jit := (0.05 * sin(_t * 37.0) + 0.035 * sin(_t * 53.0 + 1.0)) * (1.0 + 0.6 * burst + 3.0 * wild)
			_r("WingR", Vector3(0, -0.5 * dw, flap))
			_r("WingL", Vector3(0, 0.5 * dw, -flap))
			var grow := 1.0 + 0.3 * cs + 0.2 * lu_arms + 0.18 * wild + 0.12 * burst
			_s("WingR", Vector3(grow * (1.0 + jit), grow * (1.0 - jit * 0.7), 1.0))
			_s("WingL", Vector3(grow * (1.0 - jit), grow * (1.0 + jit * 0.7), 1.0))
			_r("WingL", Vector3(0, 0, 0.04 * sin(_t * 43.0 + 2.0) * (burst + wild)))
			_r("WingR", Vector3(0, 0, 0.04 * sin(_t * 47.0) * (burst + wild)))
			_s("Gem", Vector3.ONE * (1.0 + 0.1 * sin(_t * 2.6) + 0.3 * cs + 0.2 * wild))
		"dusk":
			# Footless glide. The crescent rocks (roll) and slowly turns; it whips round on cast, spins up on
			# level-up and does a full lifted spin for the fidget. Fists float, trailing behind when gliding.
			var rock := 0.13 * sin(_t * 1.3) * (0.6 + 0.4 * idle) + 0.12 * sph * amp
			_r("Crescent", Vector3(0.04 * sin(_t * 1.1 + 1.0), 0.35 * sin(_t * 0.8) + 1.5 * cs, rock))
			_r("Crescent", Vector3(0, TAU * 1.5 * (lu_t * lu_t * (3.0 - 2.0 * lu_t)) if _lu >= 0.0 else 0.0, 0))
			_p("Crescent", Vector3(0, 0.02 * sin(_t * 2.0 + 0.5), 0) + Vector3(0, 0.1 * lu_arms, 0))
			_s("Crescent", Vector3.ONE * (1.0 + 0.04 * sin(_t * 2.6) + 0.18 * cs))
			if _fid_kind == 2:
				_r("Crescent", Vector3(0, TAU * 2.0 * _ss(0.05, 0.95, fid_u), 0.25 * fid_e))
				_p("Crescent", Vector3(0, 0.07 * fid_e, 0))
				_s("Crescent", Vector3.ONE * (1.0 + 0.12 * fid_e))
			_p("HandL", Vector3(0, 0.03 * sin(_t * 1.7 + 1.0), 0) * (0.5 + 0.5 * idle) + Vector3(0, 0.0, 0.07) * amp
				+ cth * 0.07 * cs + Vector3(0, 0.06 * lu_arms, 0.03 * dw))
			_p("HandR", Vector3(0, 0.03 * sin(_t * 1.7 + 3.4), 0) * (0.5 + 0.5 * idle) + Vector3(0, 0.0, 0.07) * amp
				+ cth * 0.14 * cs + Vector3(0, 0.06 * lu_arms, 0.03 * dw))
			_s("Gem", Vector3.ONE * (1.0 + 0.1 * sin(_t * 2.6) + 0.3 * cs))
		"orbit":
			# Staff: floats in the grip, swings with the stride, thrusts on cast.
			_p("Staff", Vector3(0, 0.025 * sin(_t * 1.9 + 2.0), 0) * idle + Vector3(0, 0.02 * absf(sph), 0.05 * sph) * amp)
			_r("Staff", Vector3(0.06 * sin(_t * 1.5), 0, 0.09 * sin(_t * 1.2 + 1.0)) * idle + Vector3(-0.12 * sph, 0, 0.1 * sph) * amp)
			_p("Staff", cth * 0.15 * cs + Vector3(0, 0.03 * cs + 0.12 * lu_arms, 0.1 * dw))
			_r("Staff", Vector3(cth.z * 0.65, 0.0, -cth.x * 0.65) * cs + Vector3(0.5 * dw, 0, 0.0))
			_r("Staff", Vector3(0, 0, -0.5 * lu_arms))
			# Hands: bob with the arm swing, push on cast; stay within ~0.07 of rest.
			_p("HandR", Vector3(0, 0.03 * sin(_t * 1.9 + 2.2), 0) * idle + Vector3(0, 0.02 * absf(sph), 0.04 * sph) * amp
				+ cth * 0.06 * cs + Vector3(0, 0.05 * lu_arms, 0.04 * dw))
			_p("HandL", Vector3(0, 0.03 * sin(_t * 1.9 + 5.3), 0) * idle + Vector3(0, 0.02 * absf(sph), -0.04 * sph) * amp
				+ cth * 0.04 * cs + Vector3(0, 0.05 * lu_arms, 0.04 * dw))
			if _fid_kind == 2:     # twirl the staff
				_r("Staff", Vector3(0, TAU * 2.0 * _ss(0.1, 0.9, fid_u), 0))
				_p("Staff", Vector3(0, 0.06 * fid_e, 0))
				_p("HandR", Vector3(0, 0.04 * fid_e, 0))
			if _lu_show and _lu >= 0.0:
				_r("Staff", Vector3(0, TAU * 1.5 * _ss(0.1, 0.7, _lu), 0))
		"kiln":
			var raise := lu_arms * 2.6 + (cs * _cburst) * 1.8
			var swing_a := 0.6 * swing + 0.07 * sin(_t * 1.9) * idle
			_r("ArmL", Vector3(swing_a - 0.9 * dw + 0.7 * cs * (1.0 - _cburst) + raise, 0, -0.1 * dw - 0.3 * raise))
			_r("ArmR", Vector3(-swing_a - 0.9 * dw + 1.15 * cs * (1.0 - _cburst) + raise, 0, 0.1 * dw + 0.3 * raise))
			_r("ArmL", Vector3(0, 0, -0.06 * sin(_t * 1.5 + 1.0)) * idle)
			_r("ArmR", Vector3(0, 0, 0.06 * sin(_t * 1.5 + 2.0)) * idle)
			if _fid_kind == 2:     # flame whoosh
				_s("Flame", Vector3(1.0, 1.0, 1.0) * (1.0 + 0.55 * fid_e))
				_p("Flame", Vector3(0, 0.05 * fid_e, 0))
			if _fid_kind == 0:     # hand up to the helmet
				_r("ArmR", Vector3(2.4 * fid_e, 0, 0.2 * fid_e))
			# flame flicker: fast layered sines, scaled by cast and walk
			var fl := 1.0 + 0.1 * sin(_t * 17.0) + 0.06 * sin(_t * 29.0 + 1.0) + 0.04 * sin(_t * 41.0)
			var fx := 1.0 - 0.05 * sin(_t * 17.0 + 0.5)
			_s("Flame", Vector3(fx, fl, fx) * (1.0 + 0.35 * cs + 0.12 * dw))
			_r("Flame", Vector3(0.0, 0.0, 0.1 * sin(_t * 11.0) + 0.05 * sin(_t * 23.0)))
			_p("Flame", Vector3(0, 0.02 * sin(_t * 2.1), 0))
		"rime":
			# Crystal hovers (slow bob + small circle + spin), pops forward on cast.
			var a := _t * 1.1
			_p("Crystal", Vector3(0.035 * cos(a), 0.05 * sin(_t * 1.8) + 0.04, 0.035 * sin(a)) * (0.5 + 0.5 * idle))
			_p("Crystal", Vector3(0, 0.03 * absf(sph), 0) * amp)
			_r("Crystal", Vector3(0, _t * 0.9 + 6.0 * cs, 0.1 * sin(_t * 1.4)))
			_p("Crystal", cth * 0.2 * cs + Vector3(0, 0.1 * cs * _cburst + 0.18 * lu_arms, 0.0))
			_s("Crystal", Vector3.ONE * (1.0 + 0.04 * sin(_t * 2.6) + 0.45 * cs + 0.25 * lu_arms))
			if _fid_kind == 2:
				_r("Crystal", Vector3(0, TAU * 3.0 * _ss(0.0, 1.0, fid_u), 0))
				_p("Crystal", Vector3(0, 0.14 * fid_e, 0.0))
				_s("Crystal", Vector3.ONE * (1.0 + 0.3 * fid_e))
			if _lu_show and _lu >= 0.0:
				_r("Crystal", Vector3(0, TAU * 2.0 * _ss(0.1, 0.8, _lu), 0))
		"clover":
			_p("Seed", Vector3(0.0, 0.045 * sin(_t * 1.7 + 0.6) + 0.03, 0.0) * (0.5 + 0.5 * idle))
			_p("Seed", Vector3(0, 0.035 * absf(sph), 0) * amp)
			_r("Seed", Vector3(0, _t * 0.8 + 5.0 * cs, 0.12 * sin(_t * 1.3)))
			_p("Seed", cth * 0.2 * cs + Vector3(0, 0.1 * cs * _cburst + 0.18 * lu_arms, 0))
			_s("Seed", Vector3.ONE * (1.0 + 0.05 * sin(_t * 2.4) + 0.45 * cs + 0.25 * lu_arms))
			if _fid_kind == 2:     # toss the seed and catch it
				_p("Seed", Vector3(0, 0.5 * 4.0 * fid_u * (1.0 - fid_u), 0))
				_r("Seed", Vector3(0, TAU * 2.0 * fid_u, 0))
			# Scarf streams back while walking, flutters
			_r("Scarf", Vector3(-0.3 * amp - 0.1 * dw + 0.03 * sin(_t * 3.0), 0.0, 0.0))
			_r("Scarf", Vector3(0.08 * sin(_t * 13.0 + 1.0) * amp, 0.15 * sin(_t * 9.0) * amp, 0.12 * sin(_t * 11.0) * amp))
			_p("Scarf", Vector3(0, 0, 0.012) * sin(_t * 1.7) * idle)

# ------------------------------------------------------------------------------------------------- death

func _step_dead(dt: float) -> void:
	_td += dt
	var t := _td
	_ww = lerpf(_ww, 0.0, 1.0 - exp(-10.0 * dt))
	_hurt.step(Vector4.ZERO, dt)
	var stag := 1.0 - _ss(0.0, 0.5, t)
	# fall: slow start, accelerating (gravity), lands around t = 0.8, small bounce, settle
	var k := clampf((t - 0.3) / 0.5, 0.0, 1.0)
	var ease := k * k
	if k >= 1.0 and not _d_landed:
		_d_landed = true
		_sqs.v.x -= 5.0
		_hurt.kick(Vector4(0, 0, 2.2, 0))
	var tb := maxf(0.0, t - 0.8)
	var bounce := 0.17 * exp(-tb * 7.0) * absf(sin(tb * 15.0))
	var pitch := 0.38 * _ss(0.0, 0.25, t) * (1.0 - 0.6 * ease) + _hurt.x.x * 0.5
	var roll := (PI * 0.5) * ease - bounce + 0.2 * sin(t * 21.0) * stag * (1.0 - ease) + _hurt.x.y * 0.4
	var yaw := 0.4 * sin(t * 9.0) * stag + _hurt.x.w * 0.5
	var y := 0.07 * sin(clampf(t / 0.3, 0.0, 1.0) * PI) + 0.2 * ease + maxf(0.0, _hurt.x.z) * 0.5
	_sqs.step(Vector4(0.08 * (1.0 - _ss(0.0, 0.3, t)) - 0.06 * _ss(0.85, 1.1, t), 0, 0, 0), dt)
	var sq := _sqs.x.x
	_set_pivot(pitch, yaw, roll, y, sq)

	# parts that are not flying: limp, flopping arms, floaters drop to the ground
	var flail := sin(clampf(t / 0.45, 0.0, 1.0) * PI)
	_r("ArmL", Vector3(2.0 * flail + 0.2 * ease, 0, -0.5 * flail))
	_r("ArmR", Vector3(2.2 * flail + 0.2 * ease, 0, 0.5 * flail))
	_p("HandL", Vector3(0, 0.05 * flail, 0))
	_p("HandR", Vector3(0, 0.05 * flail, 0))
	var drop := _ss(0.25, 0.8, t)
	for n in ["Crystal", "Seed"]:
		if _has(n):
			var pr: Part = _parts[n]
			_p(n, Vector3(0, -(pr.rest.origin.y - 0.14) * drop, 0))
			_r(n, Vector3(0, t * 2.0 * (1.0 - drop), 0))
	if _has("Scarf"):
		_r("Scarf", Vector3(-0.3 * flail, 0, 0.3 * sin(t * 10.0) * stag))
	# flung parts: ballistic in the (unposed) model space, converted back through the pivot transform
	var inv := _pivot.transform.affine_inverse()
	_skip.clear()
	for f in _flies:
		var p: Part = _parts[f.name]
		var c: Dictionary = f.cfg
		if not f.launched:
			if t < float(c["t"]):
				continue
			f.launched = true
			f.vel = c["v"]
			f.spin = c["spin"]
		var h := dt / 3.0
		for i in 3:
			f.vel.y -= 11.0 * h
			f.pos += f.vel * h
			f.ang += f.spin * h
			if f.pos.y < GROUND and f.vel.y < 0.0:
				f.pos.y = GROUND
				f.vel.y *= -0.38
				f.vel.x *= 0.6
				f.vel.z *= 0.6
				f.spin *= 0.5
				f.landed += 0.2
		var settle := clampf(f.landed - 0.15, 0.0, 1.0)
		if f.vel.length() < 0.6 and f.pos.y <= GROUND + 0.01:
			f.spin = Vector3.ZERO
			f.landed = 1.0
			settle = 1.0
		var lay: Vector3 = c["lay"]
		var ang := f.ang.lerp(lay, settle) if settle > 0.0 else f.ang
		if c.has("shrink"):
			f.scale = maxf(0.0, 1.0 - (t - float(c["t"])) / float(c["shrink"]))
		var tf := Transform3D(p.rest.basis * Basis.from_euler(ang) * Basis.from_scale(Vector3.ONE * maxf(f.scale, 0.001)), f.pos)
		p.node.transform = inv * tf
		_skip[f.name] = true
