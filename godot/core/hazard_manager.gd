class_name HazardManager
extends RefCounted
## Enemy hazards (phase 4): everything dangerous that is not an enemy body. Sim entities in structure-of-arrays,
## host-authoritative, no nodes. Presentation reads the arrays (scenes/hazard_renderer.gd) and the events below.
##
## Kinds:
##   CIRCLE  a ground circle that fills for `delay` seconds, then bursts (slam, meteor, eruption, mortar glob, bloater
##           blast). Optionally hurts enemies too and leaves a poison puddle (a ZONE) where it lands.
##   LINE    a ground line (beam / charge path): the telegraph, optionally tracking the target until a lock time, then
##           a hit along it. `marker` lines draw only (the boss charge deals its damage with its body).
##   ZONE    a persistent damaging area (poison or fire puddle): hurts players standing in it every ZONE_TICK.
## Rocks are short-lived static blockers (the Brute King's charge walls) pushed into MapCollision's dynamic list.
##
## Fairness: the player walks at PlayerState speed. A circle's delay is never shorter than the time to walk out of it
## (radius / speed + a reaction margin), and a tracking line locks early enough to sidestep, so every hazard can be
## escaped on foot. The check lives in `fair_delay`, so content can't break it by accident.

signal fired(kind: int, pos: Vector2, radius: float, style: int, dir: Vector2, length: float)
signal rock_spawned(pos: Vector2, radius: float)
signal rock_gone(pos: Vector2, radius: float)

enum Kind { CIRCLE, LINE, ZONE }
## Presentation palette. All hostile = warm.
enum Style { DANGER, POISON, FIRE, BOSS }

const F_ENEMIES := 1     # circle: also hurts enemies
const F_MORTAR := 2      # circle: a glob lobbed from `src`
const F_SKY := 4         # circle: falls from the sky (meteor)
const F_MARKER := 8      # no damage: a telegraph only
const F_ORB := 16        # circle: a glowing orb pulses at the centre (bloater corpse, volatile orb)
const F_FIRED := 32      # already went off (a line lingers to draw its beam)

const MAX := 320
const MAX_ROCKS := 24
const ZONE_TICK := 0.5
const LINGER := 0.35     # a fired line stays this long (the beam flash)
const FAIR_MARGIN := 0.15

var count := 0
var kind := PackedByteArray()
var style := PackedByteArray()
var flags := PackedInt32Array()
var pos := PackedVector2Array()        # circle / zone centre, line origin
var src := PackedVector2Array()        # mortar origin
var dir := PackedVector2Array()        # line direction (unit)
var length := PackedFloat32Array()     # line length
var radius := PackedFloat32Array()     # circle / zone radius, line half width
var delay := PackedFloat32Array()      # telegraph time (circle, line); zone life
var age := PackedFloat32Array()
var dmg := PackedFloat32Array()        # damage to players (zone: per second)
var enemy_dmg := PackedFloat32Array()  # damage to enemies on a circle burst
var src_type := PackedInt32Array()     # enemy type that made it ("killed by")
var owner := PackedInt32Array()        # player credited for enemy kills (bloater explosion), -1 none
var track := PackedFloat32Array()      # line: turn rate toward the target (rad/s) until `lock` seconds before it fires
var lock := PackedFloat32Array()
var puddle_t := PackedFloat32Array()   # circle: leaves a zone of this life (0 = none)
var puddle_r := PackedFloat32Array()
var puddle_dps := PackedFloat32Array()
var tick_t := PackedFloat32Array()     # zone: time to the next damage tick

# Rocks
var rock_pos := PackedVector2Array()
var rock_r := PackedFloat32Array()
var rock_age := PackedFloat32Array()
var rock_life := PackedFloat32Array()
var rock_count := 0

var player_speed := 2.3625   # set by Sim (PlayerState.CONFIG.move_speed): the speed the fairness rule uses
var enemies: EnemyManager
var map: MapCollision

func _init(p_enemies: EnemyManager, p_map: MapCollision) -> void:
	enemies = p_enemies
	map = p_map
	_resize(128)
	rock_pos.resize(MAX_ROCKS); rock_r.resize(MAX_ROCKS); rock_age.resize(MAX_ROCKS); rock_life.resize(MAX_ROCKS)

func _resize(cap: int) -> void:
	kind.resize(cap); style.resize(cap); flags.resize(cap); pos.resize(cap); src.resize(cap); dir.resize(cap)
	length.resize(cap); radius.resize(cap); delay.resize(cap); age.resize(cap); dmg.resize(cap)
	enemy_dmg.resize(cap); src_type.resize(cap); owner.resize(cap); track.resize(cap); lock.resize(cap)
	puddle_t.resize(cap); puddle_r.resize(cap); puddle_dps.resize(cap); tick_t.resize(cap)

## The shortest telegraph that still lets a walking player leave a circle of radius `r`. `clearance` is how far from
## the centre the player can already be (a bloater's body keeps them at least ~0.8 away).
func fair_delay(r: float, clearance := 0.0) -> float:
	return maxf(0.0, r - clearance) / player_speed + FAIR_MARGIN

func _alloc() -> int:
	if count >= MAX:
		return -1
	if count == pos.size():
		_resize(count * 2)
	var i := count
	count += 1
	age[i] = 0.0; flags[i] = 0; src[i] = Vector2.INF; owner[i] = -1; src_type[i] = -1
	enemy_dmg[i] = 0.0; track[i] = 0.0; lock[i] = 0.0; puddle_t[i] = 0.0; puddle_r[i] = 0.0; puddle_dps[i] = 0.0
	dir[i] = Vector2.ZERO; length[i] = 0.0; dmg[i] = 0.0; tick_t[i] = 0.0
	return i

## A circle telegraph that bursts after `p_delay` (raised to the fair minimum). Returns its index or -1 (pool full).
func spawn_circle(p: Vector2, r: float, p_delay: float, damage: float, p_style: int = Style.DANGER,
		p_src_type := -1, p_flags := 0, p_enemy_dmg := 0.0, p_owner := -1, clearance := 0.0) -> int:
	var i := _alloc()
	if i < 0:
		return -1
	kind[i] = Kind.CIRCLE
	style[i] = p_style
	flags[i] = p_flags | (F_ENEMIES if p_enemy_dmg > 0.0 else 0)
	pos[i] = p
	radius[i] = r
	delay[i] = maxf(p_delay, fair_delay(r, clearance))
	dmg[i] = damage
	enemy_dmg[i] = p_enemy_dmg
	src_type[i] = p_src_type
	owner[i] = p_owner
	return i

## A mortar glob: lobbed from `from`, lands on `p` after `p_delay`, bursts, and optionally leaves a puddle.
func spawn_mortar(from: Vector2, p: Vector2, r: float, p_delay: float, damage: float, p_src_type: int,
		puddle_time := 0.0, puddle_dps_ := 0.0, puddle_radius := 0.0) -> int:
	var i := spawn_circle(p, r, p_delay, damage, Style.POISON, p_src_type, F_MORTAR)
	if i >= 0:
		src[i] = from
		puddle_t[i] = puddle_time
		puddle_r[i] = puddle_radius if puddle_radius > 0.0 else r
		puddle_dps[i] = puddle_dps_
	return i

## A line telegraph from `from` along `d`, firing after `p_delay`. While `track_rate` > 0 it swings toward the target
## (set `target` each tick via aim_line; it is the nearest player's position here) until `lock_t` seconds before firing.
func spawn_line(from: Vector2, d: Vector2, len_: float, half_width: float, p_delay: float, damage: float,
		p_style: int = Style.DANGER, p_src_type := -1, track_rate := 0.0, lock_t := 0.5, marker := false) -> int:
	var i := _alloc()
	if i < 0:
		return -1
	kind[i] = Kind.LINE
	style[i] = p_style
	flags[i] = F_MARKER if marker else 0
	pos[i] = from
	dir[i] = d.normalized()
	length[i] = len_
	radius[i] = half_width
	var min_side := half_width / player_speed + FAIR_MARGIN   # time to step out of the beam's width
	delay[i] = maxf(p_delay, min_side + 0.2)
	dmg[i] = damage
	src_type[i] = p_src_type
	track[i] = track_rate
	lock[i] = maxf(lock_t, min_side)
	return i

## A persistent damaging zone for `life` seconds (`dps` damage per second to players inside).
func spawn_zone(p: Vector2, r: float, life: float, dps: float, p_style: int = Style.POISON, p_src_type := -1) -> int:
	var i := _alloc()
	if i < 0:
		return -1
	kind[i] = Kind.ZONE
	style[i] = p_style
	pos[i] = p
	radius[i] = r
	delay[i] = life
	dmg[i] = dps
	src_type[i] = p_src_type
	tick_t[i] = ZONE_TICK * 0.5
	return i

func spawn_rock(p: Vector2, r: float, life: float) -> void:
	if rock_count >= MAX_ROCKS:
		return
	var i := rock_count
	rock_count += 1
	rock_pos[i] = p; rock_r[i] = r; rock_age[i] = 0.0; rock_life[i] = life
	_push_rocks()
	rock_spawned.emit(p, r)

func tick(dt: float, players: Dictionary) -> void:
	if enemies.freeze_t > 0.0:
		return   # the freeze pickup stops every telegraph too
	_tick_rocks(dt)
	var i := count - 1
	while i >= 0:
		if _step(i, dt, players):
			_remove(i)
		i -= 1

## Advances one hazard; true when it is finished.
func _step(i: int, dt: float, players: Dictionary) -> bool:
	age[i] += dt
	match kind[i]:
		Kind.CIRCLE:
			if age[i] >= delay[i]:
				_burst(i, players)
				return true
		Kind.LINE:
			if (flags[i] & F_FIRED) != 0:
				return age[i] >= delay[i] + LINGER
			if track[i] > 0.0 and age[i] < delay[i] - lock[i]:
				var tp := _nearest_player(pos[i], players)
				if tp != Vector2.INF:
					var want := (tp - pos[i]).angle()
					var cur := dir[i].angle()
					var step := track[i] * dt
					dir[i] = Vector2.from_angle(cur + clampf(angle_difference(cur, want), -step, step))
			if age[i] >= delay[i]:
				flags[i] |= F_FIRED
				_fire_line(i, players)
		Kind.ZONE:
			if age[i] >= delay[i]:
				return true
			tick_t[i] -= dt
			if tick_t[i] <= 0.0:
				tick_t[i] += ZONE_TICK
				_zone_hit(i, players)
	return false

func _nearest_player(from: Vector2, players: Dictionary) -> Vector2:
	var best := Vector2.INF
	var bd := INF
	for id in players:
		var pl: PlayerState = players[id]
		if not pl.alive:
			continue
		var d := from.distance_squared_to(pl.pos)
		if d < bd:
			bd = d
			best = pl.pos
	return best

func _can_hurt(pl: PlayerState) -> bool:
	return pl.alive and not pl.invulnerable and pl.wind_invuln <= 0.0

func _burst(i: int, players: Dictionary) -> void:
	var p := pos[i]
	var r := radius[i]
	if (flags[i] & F_MARKER) == 0:
		for id in players:
			var pl: PlayerState = players[id]
			if _can_hurt(pl) and pl.pos.distance_squared_to(p) <= r * r:
				enemies.hurt_player(pl, enemies.ranged(dmg[i], src_type[i]), src_type[i], p)
	if (flags[i] & F_ENEMIES) != 0:
		enemies.hazard_blast(p, r, enemy_dmg[i], owner[i])
	if puddle_t[i] > 0.0:
		spawn_zone(p, puddle_r[i], puddle_t[i], puddle_dps[i], Style.POISON, src_type[i])
	fired.emit(Kind.CIRCLE, p, r, style[i], Vector2.ZERO, 0.0)

func _fire_line(i: int, players: Dictionary) -> void:
	var d := dir[i]
	if (flags[i] & F_MARKER) == 0:
		for id in players:
			var pl: PlayerState = players[id]
			if not _can_hurt(pl):
				continue
			var rel := pl.pos - pos[i]
			var along := rel.dot(d)
			if along >= 0.0 and along <= length[i] and absf(rel.cross(d)) <= radius[i]:
				enemies.hurt_player(pl, enemies.ranged(dmg[i], src_type[i]), src_type[i], pos[i])
	fired.emit(Kind.LINE, pos[i], radius[i], style[i], d, length[i])

func _zone_hit(i: int, players: Dictionary) -> void:
	var r := radius[i]
	for id in players:
		var pl: PlayerState = players[id]
		if _can_hurt(pl) and pl.pos.distance_squared_to(pos[i]) <= r * r:
			enemies.hurt_player(pl, enemies.ranged(dmg[i] * ZONE_TICK, src_type[i]), src_type[i], pos[i], true)

func _remove(i: int) -> void:
	count -= 1
	var l := count
	if i == l:
		return
	kind[i] = kind[l]; style[i] = style[l]; flags[i] = flags[l]; pos[i] = pos[l]; src[i] = src[l]
	dir[i] = dir[l]; length[i] = length[l]; radius[i] = radius[l]; delay[i] = delay[l]; age[i] = age[l]
	dmg[i] = dmg[l]; enemy_dmg[i] = enemy_dmg[l]; src_type[i] = src_type[l]; owner[i] = owner[l]
	track[i] = track[l]; lock[i] = lock[l]; puddle_t[i] = puddle_t[l]; puddle_r[i] = puddle_r[l]
	puddle_dps[i] = puddle_dps[l]; tick_t[i] = tick_t[l]

func _tick_rocks(dt: float) -> void:
	var changed := false
	var i := rock_count - 1
	while i >= 0:
		rock_age[i] += dt
		if rock_age[i] >= rock_life[i]:
			rock_gone.emit(rock_pos[i], rock_r[i])
			rock_count -= 1
			var l := rock_count
			rock_pos[i] = rock_pos[l]; rock_r[i] = rock_r[l]; rock_age[i] = rock_age[l]; rock_life[i] = rock_life[l]
			changed = true
		i -= 1
	if changed:
		_push_rocks()

func _push_rocks() -> void:
	if map == null:
		return
	var a := PackedFloat32Array()
	for i in rock_count:
		a.append_array(PackedFloat32Array([rock_pos[i].x, rock_pos[i].y, rock_r[i]]))
	map.set_dynamic(a)

## Removes everything (a new run / victory).
func clear() -> void:
	count = 0
	rock_count = 0
	_push_rocks()

## Number of live hazards of one kind (dev / tests).
func count_kind(k: int) -> int:
	var n := 0
	for i in count:
		if kind[i] == k:
			n += 1
	return n
