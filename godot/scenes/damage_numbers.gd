class_name DamageNumbers
extends Node3D
## Floating damage numbers from Sim.enemy_damaged, drawn with a fixed pool of 25 billboard Label3Ds (cheap at 600
## enemies). Hits landing close together within a short window are merged into one number (a nova on a crowd shows a few
## sums, not a hundred digits); crits are never merged and show bigger in yellow-orange with a "!". When the pool is full
## new normal hits are dropped (a crit takes the oldest slot). Off-screen hits are ignored. Toggle: GameSettings.damage_numbers.

## Late game (see crowd()): above CROWD_START enemies only crits and big hits (>= BIG_HIT_FRAC of a typical enemy's
## max HP) get a number, new numbers are rate limited, and they get smaller and shorter-lived. Numbers never sit
## exactly on top of each other: a new one is jittered and stacked upward over any number already there.
const POOL := 25               # high; GraphicsPreset.damage_pool() gives 12 on LOW
var _pool := POOL
const LIFE := 0.8
const LATE_LIFE := 0.5        # life at full crowd
const LATE_SIZE := 0.7        # size factor at full crowd
const CROWD_START := 100      # enemies alive: the filter below starts
const CROWD_FULL := 400
const BIG_HIT_FRAC := 0.6     # a "big hit" in a crowd: this share of a typical normal enemy's max HP at this time
const LATE_RATE := 14.0       # max new normal numbers per second in a crowd (crits ignore it)
const STACK_STEP := 0.55      # upward step when a spot is taken
const SPREAD := Vector2(0.8, 0.5)
const MERGE_WINDOW := 0.2     # a number younger than this absorbs nearby hits
const MERGE_DIST := 1.2
const CULL_DIST := 20.0       # only hits this close to the local player are shown
const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NORMAL := Color("#fff7e6")
const CRIT := Color("#ffb21f")
const BOSS_HIT := Color("#ffe27a")

var _labels: Array[Label3D] = []
var _age := PackedFloat32Array()
var _amount := PackedFloat32Array()
var _crit := PackedByteArray()
var _base := PackedVector3Array()
var _dirty := PackedByteArray()
var _pop := PackedFloat32Array()
var _active: Array[int] = []      # oldest first
var _free: Array[int] = []
var _rng := RandomNumberGenerator.new()
var _tokens := 4.0
var _life := PackedFloat32Array()
var local_player: int:   # the wizard this machine controls (co-op: not always 0)
	get: return Sim.local_player_id

func _ready() -> void:
	_rng.seed = 7
	_pool = GraphicsPreset.damage_pool()
	_age.resize(_pool); _amount.resize(_pool); _crit.resize(_pool); _base.resize(_pool); _dirty.resize(_pool); _pop.resize(_pool); _life.resize(_pool)
	for i in _pool:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.shaded = false
		l.double_sided = true
		l.pixel_size = 0.0105
		l.font_size = 60
		l.outline_size = 20
		l.outline_modulate = Color("#202340")
		l.render_priority = 3
		l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		if THEME.default_font:
			l.font = THEME.default_font
		l.visible = false
		add_child(l)
		_labels.append(l)
		_free.append(i)
	Sim.enemy_damaged.connect(_on_damaged)
	Sim.run_restarted.connect(_clear)

func _clear() -> void:
	for i in _active:
		_labels[i].visible = false
		_free.append(i)
	_active.clear()

## 0..1: how crowded it is (enemies alive).
static func crowd() -> float:
	return clampf((float(Sim.enemies.count) - CROWD_START) / float(CROWD_FULL - CROWD_START), 0.0, 1.0)

## Max HP of a typical normal enemy now (the first enemy type with the wave HP growth), for the "big hit" test.
static func typical_hp() -> float:
	return Sim.enemies.defs[0].max_hp * (1.0 + Sim.DEFAULT_WAVES.hp_growth_per_min * Sim.run_time() / 60.0)

func _on_damaged(pos: Vector2, amount: float, crit: bool, _spell: String, _owner: int) -> void:
	if not GameSettings.damage_numbers or amount < 0.5:
		return
	var late := crowd()
	if Sim.enemies.count > CROWD_START and not crit:
		if amount < typical_hp() * BIG_HIT_FRAC or _tokens < 1.0:
			return
		_tokens -= 1.0
	var pl: PlayerState = Sim.players.get(local_player)
	if pl != null and pos.distance_squared_to(pl.pos) > CULL_DIST * CULL_DIST:
		return
	if not crit:
		for k in range(_active.size() - 1, -1, -1):   # newest first: the likeliest merge target
			var i := _active[k]
			if _age[i] > MERGE_WINDOW:
				break
			if _crit[i] == 0 and Vector2(_base[i].x, _base[i].z).distance_squared_to(pos) < MERGE_DIST * MERGE_DIST:
				_amount[i] += amount
				_dirty[i] = 1
				_pop[i] = 1.0
				return
	var slot := -1
	if not _free.is_empty():
		slot = _free.pop_back()
	elif crit:
		slot = _active.pop_front()   # a crit bumps the oldest number
	else:
		return
	_age[slot] = 0.0
	_life[slot] = lerpf(LIFE, LATE_LIFE, late)
	_amount[slot] = amount
	_crit[slot] = 1 if crit else 0
	_dirty[slot] = 1
	_pop[slot] = 1.0
	var b := Vector3(pos.x + _rng.randf_range(-SPREAD.x, SPREAD.x), 1.7 if crit else 1.45, pos.y + _rng.randf_range(-SPREAD.y, SPREAD.y))
	for _try in 4:   # never exactly on top of another number: stack upward
		var taken := false
		for i in _active:
			if absf(_base[i].x - b.x) < 0.9 and absf(_base[i].z - b.z) < 0.9 and absf(_base[i].y + _age[i] * 1.4 - b.y) < 0.5:
				taken = true
				break
		if not taken:
			break
		b.y += STACK_STEP
	_base[slot] = b
	var l := _labels[slot]
	l.visible = true
	l.modulate = CRIT if crit else NORMAL
	_active.append(slot)

static func _fmt(a: float, crit: bool) -> String:
	var n := roundi(a)
	var s := str(n) if n < 10000 else "%.1fk" % (n / 1000.0)
	return s + "!" if crit else s

func _process(delta: float) -> void:
	_tokens = minf(4.0, _tokens + LATE_RATE * delta)
	if _active.is_empty() or Sim.paused or Sim.paused_for_levelup:
		return
	var late := crowd()
	var small := lerpf(1.0, LATE_SIZE, late)
	var k := 0
	while k < _active.size():
		var i := _active[k]
		_age[i] += delta
		var t := _age[i] / _life[i]
		if t >= 1.0:
			_labels[i].visible = false
			_free.append(i)
			_active.remove_at(k)
			continue
		var l := _labels[i]
		var crit := _crit[i] != 0
		if _dirty[i] != 0:
			_dirty[i] = 0
			l.text = _fmt(_amount[i], crit)
		_pop[i] = maxf(0.0, _pop[i] - delta * 7.0)
		var rise := 1.0 - (1.0 - t) * (1.0 - t)
		var size := 1.0 + clampf(log(maxf(_amount[i], 1.0) / 20.0) * 0.12, 0.0, 0.5)   # bigger hits read bigger
		if crit:
			size = 1.55 + 0.25 * _pop[i]
		else:
			size += 0.35 * _pop[i]
		l.position = _base[i] + Vector3(0, rise * 1.3, 0)
		l.scale = Vector3.ONE * size * small
		var a := 1.0 if t < 0.65 else 1.0 - (t - 0.65) / 0.35
		var c := l.modulate
		c.a = a
		l.modulate = c
		k += 1
