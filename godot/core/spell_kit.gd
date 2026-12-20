class_name SpellKit
extends RefCounted
## Composed fusions and evolutions (docs/FUSION_MATRIX.md, "How to add a fusion").
##
## A composed spell is an ordinary SpellDef whose `kind` is the DELIVERY (the leading parent's behaviour: a bolt, a bouncing ball,
## a lob, a ring of shards, a ward, a trap ...) and whose `kit` Dictionary says what happens at the delivery's HOOKS:
##   "cast"   once per cast, at the wizard (ctx: dir)                       every kind (a nova pulse, a thorn line, a chain cast ...)
##   "hit"    every enemy the delivery hits (ctx: target, dmg)               projectiles, ring shards, slaps, glaives, beams, each chain
##            hop (ctx n = hop), each thorn spike that erupts (no target)
##   "bounce" a bouncing shot hops from foe to foe (ctx: from, to, n)        RICOCHET kind and kit balls
##   "end"    where the delivery ends: a shot dies, a bomb / lob / trap / slap lands, a glaive is caught, a chain's last hop
##            (ctx: n = bounces made)
##   "turn"   a glaive turns for home
##   "tick"   persistent deliveries (ward, ring, trail), every tick of their own timer (trail: at the newest patch)
##   "travel" a flying kit shot, every `every_s` seconds of flight; a trail, every patch it lays
## Each hook holds one PAYLOAD (a Dictionary) or an Array of them. A payload is {"do": <op>, ...numbers}; the ops are the reusable
## parts (OPS below). Optional "mods" tune the delivery itself (MODS). Everything stays deterministic (no RNG: throttles are counters)
## and host-side: every visual is an existing presentation event (fx_event, chain_arc, thorn_spike, fireball_land, bolt_cast) or a
## projectile / lob that is already in the co-op snapshot, so a client needs no new net code.
##
## Payload numbers (all optional):
##   power  damage multiplier of the hook's base damage (the projectile's current damage, else damage_at(level))   default 1
##   r      radius in metres (x Area tome)            n  count (+ Projectiles tome where it makes sense)          every  fire on every Nth trigger
##   fx     "chill" | "burn" | "stun" | "root"        fx_time  seconds (x Duration tome)    fx_power  chill amount (0.4) / burn share of damage per s
##   delay  seconds before it goes off                 time     how long it lasts (x Duration tome)               look  VFX shape (kit_<look> fx event)
##   knock  shove strength (knockback limits apply)    speed / life / bounces / range / spread   op specific, see each op
##   aim    "nearest": a hook with no foe of its own (tick, travel, a lob's end) takes the nearest one within `range` (default 6)
##          as its target (for status, stick, slap, mark "on": "target", relay ...)

## PLUG-IN OPS: every script in core/kit_ops/ adds parts without touching this file (so several people can add fusions at once).
## A plug-in `extends RefCounted`, declares `const OPS := ["name", ...]` and implements
##   func run(kit, op: String, p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, a: Dictionary) -> void
## where `a` holds the payload numbers already scaled by the tomes: dmg, r, fx, fx_time, fx_power, dur, look, depth, target, plus the
## hook's ctx under "ctx". Optional: func tick(kit, dt: float) and func clear(). It reaches the sim through kit._ss / kit._em / kit._pm.
const PLUGIN_DIR := "res://core/kit_ops"
const OPS := ["burst", "status", "split", "ricochet", "lob", "mark", "chain", "spikes", "strip", "stick", "slap", "bomb", "relay",
	"pull", "knock", "zone"]
const HOOKS := ["cast", "hit", "bounce", "end", "turn", "tick", "travel"]
## mods: grow (per bounce: damage x(1+g), size x(1+g/2), capped x3), speedup (per bounce, capped x2), fuse (fixed shot lifetime in s: bounces
## do not extend it), bounces (override of the shot's bounce count), hops (glaive: re-aims at a new foe this many times before it turns),
## replace_end (true: the delivery's own end effect is skipped, the "end" payload replaces it), shard_cd (ring: a shard's "hit" payload
## re-arms after this many seconds), tick_s (ward / ring: seconds between "tick" payloads; default the spell's own tick).
const MODS := ["grow", "speedup", "fuse", "bounces", "hops", "replace_end", "shard_cd", "tick_s"]

const FX := {"": 0, "none": 0, "burn": 1, "chill": 2, "stun": 3, "root": 4}
const MAX_RAYS := 48
const MAX_STRIPS := 96
const STRIP_TICK := 0.35
const RAY_TICK := 0.12
const MAX_DEPTH := 4     # payloads that spawn deliveries carrying payloads stop nesting here

## A short line of damage between two points: host only, drawn from the "kit_ray" fx event.
class Ray extends RefCounted:
	var from := Vector2.ZERO
	var dir := Vector2.RIGHT
	var length := 1.0
	var half := 0.4
	var left := 0.3
	var tick := 0.0
	var dmg := 0.0
	var owner := 0
	var src := ""

## A strip of stinging ground between two points: host only, drawn as trail patches.
class Strip extends RefCounted:
	var from := Vector2.ZERO
	var dir := Vector2.RIGHT
	var length := 1.0
	var half := 0.4
	var left := 2.0
	var tick := 0.0
	var dmg := 0.0
	var owner := 0
	var src := ""
	var fx := 0
	var fx_time := 0.0
	var fx_power := 0.0

var rays: Array[Ray] = []
var strips: Array[Strip] = []
var _ss   # SpellSystem (untyped: the two scripts reference each other)
var _em: EnemyManager
var _pm: ProjectileManager
var _counters := {}      # "owner|spell|hook|op" -> triggers so far (the `every` throttle)
var _travel := {}        # spell id -> true when its def has a "travel" hook (scanned lazily)
## Tests set this to a Dictionary: "spell id|op" -> payloads run (tests/fusion_kit_test.gd checks every part of a recipe fires).
var debug_counts = null
var plugins: Array = []      # core/kit_ops/*.gd instances, sorted by file name (deterministic)
var _plug := {}              # op name -> plug-in instance

func _init(ss, em: EnemyManager, pm: ProjectileManager) -> void:
	_ss = ss
	_em = em
	_pm = pm
	pm.kit_hit.connect(_on_proj_hit)
	pm.kit_bounced.connect(_on_proj_bounce)
	pm.kit_end.connect(_on_proj_end)
	for f in plugin_files():
		var pi = load(PLUGIN_DIR + "/" + f).new()
		plugins.append(pi)
		for op in pi.OPS:
			_plug[op] = pi

## The plug-in scripts, sorted (exports list .gd files under their source names).
static func plugin_files() -> Array:
	var out: Array = []
	for f in ResourceLoader.list_directory(PLUGIN_DIR):
		if f.ends_with(".gd"):
			out.append(f)
	out.sort()
	return out

## Every op name a recipe may use: the built-in parts plus the plug-ins'.
func op_names() -> Array:
	return OPS + _plug.keys()

static func has(d: SpellDef, hook: String) -> bool:
	return not d.kit.is_empty() and d.kit.has(hook)

static func mod(d: SpellDef, key: String, default = 0.0):
	if d.kit.is_empty():
		return default
	var m: Dictionary = d.kit.get("mods", {})
	return m.get(key, default)

func clear() -> void:
	rays.clear()
	strips.clear()
	_counters.clear()
	for pi in plugins:
		if pi.has_method("clear"):
			pi.clear()

# ------------------------------------------------------------------------------------------ hooks

## Runs the payloads of `hook` for spell def `d` (owner = player id) at `at`.
func run(hook: String, d: SpellDef, level: int, owner: int, at: Vector2, ctx := {}) -> void:
	if d.kit.is_empty() or not d.kit.has(hook):
		return
	if int(ctx.get("depth", 0)) > MAX_DEPTH:
		return
	var pl: PlayerState = _ss._players.get(owner)
	var spec = d.kit[hook]
	if spec is Array:
		for p in spec:
			_do(p, hook, d, level, owner, pl, at, ctx)
	elif spec is Dictionary:
		_do(spec, hook, d, level, owner, pl, at, ctx)

## The spell instance that fired a kit shot (null once it was fused away while the shot was still flying: no payload then).
func _inst_of(owner: int, spell_id: String) -> SpellInstance:
	var pl: PlayerState = _ss._players.get(owner)
	return pl.find_spell(spell_id) if pl else null

func _on_proj_hit(i: int, j: int) -> void:
	var sp := _inst_of(_pm.owner[i], _pm.src[i])
	if sp == null:
		return
	run("hit", sp.def, sp.level, _pm.owner[i], _em.pos[j],
		{"target": j, "dmg": _pm.damage[i], "n": _pm.kit_n[i], "dir": _pm.vel[i].normalized(), "child": _pm.level[i] >= ProjectileManager.CHILD_LEVEL})

func _on_proj_bounce(i: int, from: Vector2, to: Vector2) -> void:
	var sp := _inst_of(_pm.owner[i], _pm.src[i])
	if sp == null:
		return
	var d := sp.def
	_pm.kit_n[i] += 1
	var g := float(mod(d, "grow", 0.0))
	if g > 0.0 and _pm.kit_n[i] <= 8:
		_pm.damage[i] *= 1.0 + g
		_pm.radius[i] = minf(_pm.radius[i] * (1.0 + g * 0.5), 3.0)
		if _pm.level[i] < 60:
			_pm.level[i] += 2   # the level byte is the drawn size (in the snapshot): a growing shot visibly grows on every client
	var su := float(mod(d, "speedup", 0.0))
	if su > 0.0 and _pm.vel[i].length() < 40.0:
		_pm.vel[i] *= 1.0 + su
	run("bounce", d, sp.level, _pm.owner[i], from,
		{"from": from, "to": to, "n": _pm.kit_n[i], "dmg": _pm.damage[i], "dir": (to - from).normalized()})

func _on_proj_end(i: int) -> void:
	if _pm.level[i] >= ProjectileManager.CHILD_LEVEL:
		return
	var sp := _inst_of(_pm.owner[i], _pm.src[i])
	if sp == null:
		return
	run("end", sp.def, sp.level, _pm.owner[i], _pm.pos[i], {"n": _pm.kit_n[i], "dmg": _pm.damage[i], "dir": _pm.vel[i].normalized()})

## The fused projectile bits for a spell that has kit hooks on its shots (SpellSystem._shoot), and its fixed fuse.
static func shot_bits(d: SpellDef) -> int:
	if d.kit.is_empty():
		return 0
	for h in ["hit", "bounce", "end", "travel"]:
		if d.kit.has(h):
			return ProjectileManager.F_KIT
	return ProjectileManager.F_KIT if d.kit.has("mods") else 0

# ------------------------------------------------------------------------------------------ per tick

func tick(dt: float) -> void:
	if not rays.is_empty():
		_tick_rays(dt)
	if not strips.is_empty():
		_tick_strips(dt)
	if _pm.count > 0:
		_tick_travel(dt)
	for pi in plugins:
		if pi.has_method("tick"):
			pi.tick(self, dt)

func _tick_rays(dt: float) -> void:
	var k := rays.size() - 1
	while k >= 0:
		var r := rays[k]
		r.left -= dt
		r.tick -= dt
		if r.tick <= 0.0:
			r.tick = RAY_TICK
			_em.blast_line(r.from, r.dir, r.length, r.half, r.dmg, r.owner, r.src)
		if r.left <= 0.0:
			rays.remove_at(k)
		k -= 1

func _tick_strips(dt: float) -> void:
	var k := strips.size() - 1
	while k >= 0:
		var s := strips[k]
		s.left -= dt
		s.tick -= dt
		if s.tick <= 0.0:
			s.tick = STRIP_TICK
			_em.blast_line(s.from, s.dir, s.length, s.half, s.dmg, s.owner, s.src)
			if s.fx != 0:
				var mid := s.from + s.dir * s.length * 0.5
				_em.blast(mid, s.length * 0.5 + s.half, 0.0, s.owner, s.src, s.fx, s.fx_time, s.fx_power)
		if s.left <= 0.0:
			strips.remove_at(k)
		k -= 1

## "travel" payloads of flying kit shots, every `every_s` seconds of their flight.
func _tick_travel(dt: float) -> void:
	for i in range(_pm.count - 1, -1, -1):
		if (_pm.aug[i] & ProjectileManager.F_KIT) == 0 or _pm.level[i] >= ProjectileManager.CHILD_LEVEL:
			continue
		var sid := _pm.src[i]
		if _travel.has(sid) and not _travel[sid]:
			continue
		var sp := _inst_of(_pm.owner[i], sid)
		if sp == null:
			continue
		var d := sp.def
		if not _travel.has(sid):
			_travel[sid] = d.kit.has("travel")
			if not _travel[sid]:
				continue
		var spec = d.kit["travel"]
		var iv := float((spec[0] if spec is Array else spec).get("every_s", 0.25))
		var a := _pm.age[i]
		if floori(a / iv) > floori((a - dt) / iv):
			run("travel", d, sp.level, _pm.owner[i], _pm.pos[i], {"dmg": _pm.damage[i], "dir": _pm.vel[i].normalized()})

# ------------------------------------------------------------------------------------------ the parts

func _throttled(p: Dictionary, hook: String, d: SpellDef, owner: int) -> bool:
	var every := int(p.get("every", 1))
	if every <= 1:
		return false
	var key := "%d|%s|%s|%s" % [owner, d.id, hook, p.get("do", "")]
	var c := int(_counters.get(key, 0)) + 1
	_counters[key] = c
	return c % every != 0

func _do(p: Dictionary, hook: String, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, ctx: Dictionary) -> void:
	if _throttled(p, hook, d, owner):
		return
	var area := pl.area_mult if pl else 1.0
	var dur := pl.duration_mult if pl else 1.0
	var base: float = ctx.get("dmg", d.damage_at(level))
	var dmg := base * float(p.get("power", 1.0))
	var r := float(p.get("r", 1.5)) * area
	var fx: int = FX.get(String(p.get("fx", "")), 0)
	var fx_time := float(p.get("fx_time", 1.0)) * dur
	var fx_power := float(p.get("fx_power", 0.4))
	if fx == EnemyManager.FX_BURN:   # burn ticks bypass damage_enemy: the damage tome is applied here
		fx_power = dmg * float(p.get("fx_power", 0.5)) * (pl.damage_mult if pl else 1.0)
	elif fx == EnemyManager.FX_SLOW and pl:
		fx_time *= pl.chill_mult
	if debug_counts != null:
		var key := d.id + "|" + String(p.get("do", ""))
		debug_counts[key] = int(debug_counts.get(key, 0)) + 1
	var target: int = ctx.get("target", -1)
	if target < 0 and String(p.get("aim", "")) == "nearest":   # a hook with no foe of its own (tick, travel, end of a lob): the nearest
		target = _em.nearest(at, float(p.get("range", 6.0)))
		if target >= 0:
			ctx = ctx.duplicate()
			ctx["target"] = target
	var look := "kit_" + String(p.get("look", "burst"))
	var depth := int(ctx.get("depth", 0))
	match String(p.get("do", "")):
		"burst":
			_em.blast(at, r, dmg, owner, d.id, fx, fx_time, fx_power)
			if p.has("knock"):
				_em.knockback(at, r, float(p["knock"]))
			_ss.fx_event.emit(look, at, ctx.get("dir", Vector2.ZERO), r, float(p.get("time", 0.4)), d.id, level)
		"status":
			if target >= 0 and target < _em.count and _em.hp[target] > 0.0:
				_em.apply_fx(target, fx, fx_time, fx_power, owner)
		"knock":
			_em.knockback(at, r, float(p.get("knock", 3.0)))
		"pull":
			_em.knockback(at, r, -float(p.get("knock", 3.0)))
			_ss.fx_event.emit("kit_pull", at, Vector2.ZERO, r, float(p.get("time", 0.5)), d.id, level)
		"zone":
			_ss._add_zone(pl, d, level, at, r, float(p.get("time", 2.0)) * dur, dmg, fx, fx_time, fx_power, String(p.get("style", "mist")))
		"split":
			_split(p, d, level, owner, pl, at, dmg, ctx)
		"ricochet":
			_ricochet(p, d, level, owner, pl, at, dmg, ctx)
		"lob":
			_lob(p, d, level, owner, pl, at, dmg, r, fx, fx_time, fx_power, ctx)
		"mark":
			var spot := at
			if String(p.get("on", "")) == "target" and target >= 0:
				spot = _em.pos[target]
			var delay := float(p.get("delay", 0.8)) + float(p.get("stagger", 0.0)) * int(ctx.get("n", 0))
			_ss.fx_event.emit("mark", spot, Vector2.ZERO, r, delay, d.id, level)
			var o := owner
			_ss._later(delay, func():
				_em.blast(spot, r, dmg, o, d.id, fx, fx_time, fx_power)
				_ss.fx_event.emit("mark_pop", spot, Vector2.ZERO, r, 0.4, d.id, level))
		"chain":
			_chain(p, d, level, owner, pl, at, dmg, fx_time, ctx)
		"spikes":
			_spikes(p, d, level, owner, pl, at, dmg, r, fx_time, ctx)
		"strip":
			_strip(p, d, owner, at, dmg, r, fx, fx_time, fx_power, dur, ctx, level)
		"stick":
			if target >= 0 and _ss.time_bombs.size() < SpellSystem.TIME_BOMB_CAP:
				var b := SpellSystem.TimeBomb.new()
				b.uid = _em.uid[target]
				b.pos = _em.pos[target]
				b.left = float(p.get("delay", 1.5))
				b.radius = r
				b.dmg = dmg
				b.owner = owner
				b.def = d
				b.level = level
				_ss.time_bombs.append(b)
				_ss.fx_event.emit("timebomb_stick", b.pos, Vector2.ZERO, r, b.left, d.id, level)
		"slap":
			_slap(p, d, level, owner, pl, at, dmg, ctx)
		"bomb":
			_bomb(p, d, level, owner, pl, at, dmg, r, depth)
		"relay":
			_relay(p, d, level, owner, pl, at, dmg, dur, ctx)
		var other:
			if _plug.has(other):
				_plug[other].run(self, other, p, d, level, owner, pl, at, {"dmg": dmg, "r": r, "fx": fx, "fx_time": fx_time,
					"fx_power": fx_power, "dur": dur, "look": look, "depth": depth, "target": target, "ctx": ctx, "hook": hook})
			else:
				push_warning("SpellKit: unknown op %s in %s" % [other, d.id])

## Child shots: n small bolts from `at`, aimed at the nearest foes (not the one just hit) or fanned out (aim "radial").
func _split(p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, dmg: float, ctx: Dictionary) -> void:
	var n := int(p.get("n", 2)) + (pl.bonus_projectiles if pl and p.get("tome", false) else 0)
	var spd := float(p.get("speed", 17.0)) * (pl.proj_speed_mult if pl else 1.0)
	var life := float(p.get("life", 0.7))
	var size := float(p.get("size", 0.3)) * (pl.area_mult if pl else 1.0)
	var pierce := int(p.get("pierce", 0))
	var target: int = ctx.get("target", -1)
	var dirs: Array[Vector2] = []
	if String(p.get("aim", "nearest")) == "radial":
		var a0: float = (ctx.get("dir", Vector2.RIGHT) as Vector2).angle()
		for k in n:
			dirs.append(Vector2.from_angle(a0 + k * TAU / n))
	else:
		var near := _em.nearest_k(at, float(p.get("range", 8.0)), n + 1)
		for t in near:
			if t == target or dirs.size() >= n:
				continue
			var v := _em.pos[t] - at
			if v.length() > 0.05:
				dirs.append(v.normalized())
	for v in dirs:
		_pm.spawn(at, v * spd, dmg, size, pierce, life, owner, d.id, level + ProjectileManager.CHILD_LEVEL, 0, 0.0)

## Bouncing balls from `at` toward the nearest foes (not the one just hit). kit: true lets them carry the spell's own hooks.
func _ricochet(p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, dmg: float, ctx: Dictionary) -> void:
	var n := int(p.get("n", 1))
	var spd := float(p.get("speed", 14.0)) * (pl.proj_speed_mult if pl else 1.0)
	var target: int = ctx.get("target", -1) if p.get("skip", true) else -1   # skip: false = the ball may start on the foe at `at`
	var near := _em.nearest_k(at, float(p.get("range", 7.0)), n + 1)
	var bits := ProjectileManager.F_BOUNCE | (ProjectileManager.F_KIT if p.get("kit", false) else 0)
	var shot := 0
	for t in near:
		if t == target or shot >= n:
			continue
		var v := _em.pos[t] - at
		if v.length() < 0.05:
			continue
		_pm.spawn(at, v.normalized() * spd, dmg, float(p.get("size", 0.45)) * (pl.area_mult if pl else 1.0), int(p.get("bounces", 3)),
			float(p.get("life", 0.9)), owner, d.id, level, bits, 0.0)
		if target >= 0:
			_pm.hit_a[_pm.count - 1] = _em.uid[target]
		shot += 1
	if shot > 0:
		_ss.bolt_cast.emit(at, (_em.pos[near[0]] - at).normalized() if not near.is_empty() else Vector2.RIGHT, d.id, level)

## Small fireballs from `at`: aim "foes" (the nearest foes within range, default) or "ring" (evenly around `at`, `spread` m out).
func _lob(p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, dmg: float, r: float,
		fx: int, fx_time: float, fx_power: float, ctx: Dictionary) -> void:
	var n := int(p.get("n", 2))
	var spots: Array[Vector2] = []
	if String(p.get("aim", "foes")) == "ring":
		var sp := float(p.get("spread", 2.5)) * (pl.area_mult if pl else 1.0)
		var a0 := at.x * 1.7 + at.y   # deterministic, varies per spot
		for k in n:
			spots.append(at + Vector2.from_angle(a0 + k * TAU / n) * sp * (0.75 + 0.25 * (k % 2)))
	else:
		var target: int = ctx.get("target", -1)
		for t in _em.nearest_k(at, float(p.get("range", 6.0)), n + 1):
			if t != target and spots.size() < n:
				spots.append(_em.pos[t])
	var spd := float(p.get("speed", 9.0))
	for k in spots.size():
		var l := SpellSystem.Lob.new()
		l.from = at
		l.to = spots[k]
		l.flight = clampf(at.distance_to(spots[k]) / spd, 0.3, 1.0) + 0.05 * k
		l.owner = owner
		l.def = d
		l.level = level
		l.radius = r
		l.dmg = dmg
		l.pool_time = float(p.get("pool", 0.0)) * (pl.duration_mult if pl else 1.0)
		l.burn_time = fx_time
		l.burn_dps = fx_power
		l.kit_fx = fx
		l.pl = pl
		l.style = "kit"
		l.sky = bool(p.get("sky", false))
		if l.sky:
			l.from = l.to + Vector2(4.0, 4.0)
		_ss.lobs.append(l)

## Lightning from `at`: n jumps (+ per_bounce x bounces made), nearest unvisited foe each time, damage falling off per jump.
func _chain(p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, dmg: float, fx_time: float, ctx: Dictionary) -> void:
	var n := int(p.get("n", 2)) + int(float(p.get("per_bounce", 0.0)) * int(ctx.get("n", 0)))
	var reach := float(p.get("range", 4.0)) * (pl.area_mult if pl else 1.0)
	var visited: Array = []
	var target: int = ctx.get("target", -1)
	if target >= 0:
		visited.append(target)
	var from := at
	var stun := float(p.get("fx_time", 0.25)) * (pl.duration_mult if pl else 1.0)
	for k in n:
		var t := _em.nearest(from, reach, visited)
		if t < 0:
			break
		visited.append(t)
		_em.hit_enemy(t, dmg, owner, d.id, EnemyManager.FX_STUN, stun)
		_ss.chain_arc.emit(from, _em.pos[t], d.id, level)
		from = _em.pos[t]
		dmg *= float(p.get("falloff", 0.9))

## Thorn spikes: layout "here" (one at `at`), "ring" (n around `at`, spread m out) or "line" (n along ctx dir). They root for fx_time.
func _spikes(p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, dmg: float, r: float, fx_time: float, ctx: Dictionary) -> void:
	var n := int(p.get("n", 1))
	var layout := String(p.get("layout", "here"))
	var spread := float(p.get("spread", 1.6)) * (pl.area_mult if pl else 1.0)
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var log: Array = []
	for k in n:
		var spot := at
		if layout == "ring":
			spot = at + Vector2.from_angle(k * TAU / n + at.x) * spread
		elif layout == "line":
			spot = at + dir * spread * (k + 1)
		var s := SpellSystem.Spike.new()
		s.pos = spot
		s.delay = float(p.get("delay", 0.05)) + 0.06 * k
		s.owner = owner
		s.def = d
		s.level = level
		s.hit_log = log
		s.radius = r
		s.root_time = fx_time if String(p.get("fx", "root")) == "root" else 0.0
		s.dmg = dmg
		_ss.spikes.append(s)

func _strip(p: Dictionary, d: SpellDef, owner: int, at: Vector2, dmg: float, r: float, fx: int, fx_time: float, fx_power: float,
		dur: float, ctx: Dictionary, level: int) -> void:
	var a: Vector2 = ctx.get("from", at)
	var b: Vector2 = ctx.get("to", at)
	var v := b - a
	var len := v.length()
	if len < 0.3:
		return
	if strips.size() >= MAX_STRIPS:
		strips.remove_at(0)
	var s := Strip.new()
	s.from = a
	s.dir = v / len
	s.length = len
	s.half = r
	s.left = float(p.get("time", 2.5)) * dur
	s.dmg = dmg
	s.owner = owner
	s.src = d.id
	s.fx = fx
	s.fx_time = fx_time
	s.fx_power = fx_power
	strips.append(s)
	var steps := maxi(1, int(len / 0.9))
	for k in steps + 1:   # the trail renderer's ground patches along the strip
		_ss.fx_event.emit("trail_seg", a + v * (float(k) / steps), Vector2.ZERO, r, s.left, d.id, level)

## A tentacle rises at `at` (beside a foe) and slaps toward the nearest foe (not the one at its root) or along ctx dir.
func _slap(p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, dmg: float, ctx: Dictionary) -> void:
	var reach := float(p.get("reach", 3.0)) * (pl.area_mult if pl else 1.0)
	var half := float(p.get("arc", 0.7))
	var target: int = ctx.get("target", -1)
	var dir: Vector2 = ctx.get("dir", Vector2.RIGHT)
	var t := _em.nearest(at, reach + 1.0, [target] if target >= 0 else [])
	if t >= 0 and _em.pos[t].distance_to(at) > 0.1:
		dir = (_em.pos[t] - at).normalized()
	var base := at - dir * 0.8
	var delay := SpellSystem.SLAP_DELAY
	var knock := float(p.get("knock", 3.0))
	_ss.fx_event.emit("tentacle", base, dir * half, reach, delay, d.id, level)
	_ss._later(delay, func(): _em.blast_arc(base, dir, reach, half, dmg, owner, d.id, knock))

## A mega bomb thrown from `at` to the biggest crowd within range (not on top of `at`); hops: it bounces on to the next crowd.
func _bomb(p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, dmg: float, r: float, depth: int) -> void:
	var to := _em.densest(at, float(p.get("range", 9.0)), r * 0.8, [at], r * 0.9)
	if to == Vector2.INF:
		return
	var flight := clampf(at.distance_to(to) / float(p.get("speed", 9.0)), 0.6, 1.4)
	_ss.fx_event.emit("bomb_throw", at, to - at, r, flight, d.id, level)
	var hops := int(p.get("hops", 0))
	var fall := float(p.get("falloff", 0.75))
	var o := owner
	var p2 := p.duplicate()
	p2["hops"] = hops - 1
	p2["r"] = float(p.get("r", 1.5)) * float(p.get("shrink", 0.85))
	_ss._later(flight, func():
		_em.blast(to, r, dmg, o, d.id)
		_ss.fx_event.emit("bomb_blast", to, Vector2.ZERO, r, 0.9, d.id, level)
		if hops > 0 and depth < MAX_DEPTH:
			_bomb(p2, d, level, o, pl, to, dmg * fall, r * float(p.get("shrink", 0.85)), depth + 1))

## A bent beam: from `at` (or ctx from) to the nearest foe, then on to the next foe and the next (n segments), each a lingering ray.
func _relay(p: Dictionary, d: SpellDef, level: int, owner: int, pl: PlayerState, at: Vector2, dmg: float, dur: float, ctx: Dictionary) -> void:
	var n := int(p.get("n", 3)) + (pl.bonus_projectiles if pl and p.get("tome", true) else 0)
	var from: Vector2 = at
	var visited: Array = []
	var first: int = ctx.get("target", -1)
	if first >= 0:
		visited.append(first)
		from = _em.pos[first]
	var reach := float(p.get("range", 7.0)) * (pl.area_mult if pl else 1.0)
	var half := float(p.get("r", 0.35)) * (pl.area_mult if pl else 1.0)
	var time := float(p.get("time", 0.35)) * dur
	for k in n:
		var t := _em.nearest(from, reach, visited)
		if t < 0:
			break
		visited.append(t)
		var to := _em.pos[t]
		var v := to - from
		var len := v.length() + 0.6
		if rays.size() >= MAX_RAYS:
			rays.remove_at(0)
		var ray := Ray.new()
		ray.from = from
		ray.dir = v.normalized() if v.length() > 0.01 else Vector2.RIGHT
		ray.length = len
		ray.half = half
		ray.left = time
		ray.dmg = dmg
		ray.owner = owner
		ray.src = d.id
		rays.append(ray)
		_ss.fx_event.emit("kit_ray", from, ray.dir * len, half, time, d.id, level)
		from = to
		dmg *= float(p.get("falloff", 0.9))
