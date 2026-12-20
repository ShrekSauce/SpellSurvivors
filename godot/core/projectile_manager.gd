class_name ProjectileManager
extends RefCounted
## Spell projectiles as structure-of-arrays. Hits go through the enemy manager's
## spatial hash. Swap-removed immediately (nothing holds projectile indices).

var count := 0
var pos := PackedVector2Array()
var prev_pos := PackedVector2Array()
var vel := PackedVector2Array()
var life := PackedFloat32Array()
var damage := PackedFloat32Array()
var radius := PackedFloat32Array()
var pierce := PackedInt32Array()      # extra enemies it can still pass through
var hit_a := PackedInt32Array()       # uids of the last two enemies hit (no double hits)
var hit_b := PackedInt32Array()
var owner := PackedInt32Array()       # player id that fired it
var src := PackedStringArray()        # spell id, for damage stats
var level := PackedInt32Array()       # spell level at cast time (presentation scale)
var aug := PackedByteArray()          # augment bits (F_*)
var aug_r := PackedFloat32Array()     # blast radius for F_BLAST
## Fusion kit (core/spell_kit.gd): hits / bounces made, seconds alive, and a fixed lifetime (> 0: bounces never extend it).
var kit_n := PackedInt32Array()
var age := PackedFloat32Array()
var fuse := PackedFloat32Array()

const F_SPLIT := 1     # splits into two small shots on its first hit
const F_BLAST := 2     # a small blast where it ends
const F_HOMING := 4    # steers toward the nearest enemy
const F_CHILD := 8     # already a split-off (never splits again)
const F_SHATTER := 16  # Shatter Shot: bursts into a frost nova on every hit
const F_SEED := 32     # Seed Shot: plants a thorn bush where it ends
const F_BOUNCE := 64   # Ricochet: `pierce` counts bounces; every hit turns the shot toward the next foe (within BOUNCE_RANGE)
const F_KIT := 128     # a composed fusion's projectile: hits, bounces and its end are reported to SpellKit (kit_* signals)
const BOUNCE_RANGE := 7.0
## `level` at or above this marks a kit child shot (drawn small, in the second parent's colour); the real level is level - CHILD_LEVEL.
const CHILD_LEVEL := 100

## Presentation event: a projectile damaged an enemy (pos, spell id, spell level).
signal hit(pos: Vector2, spell_id: String, level: int)
## A blast augment went off (pos, radius, spell id).
signal blasted(pos: Vector2, radius: float, spell_id: String)
## Fused-spell projectile effects, turned into zones / blasts by SpellSystem: (pos, damage, owner, spell id, level).
signal shattered(pos: Vector2, dmg: float, owner: int, spell_id: String, level: int)
signal seeded(pos: Vector2, owner: int, spell_id: String, level: int)
## Ricochet: a shot hopped from one foe to the next: (from, to, spell id, level).
signal bounced(from: Vector2, to: Vector2, spell_id: String, level: int)
## Fusion kit hooks (F_KIT shots only), handled synchronously by SpellKit: projectile index i, enemy index j.
signal kit_hit(i: int, j: int)
signal kit_bounced(i: int, from: Vector2, to: Vector2)
signal kit_end(i: int)

var _enemies: EnemyManager
var _arena_half: float

func _init(enemies: EnemyManager, arena_half: float, capacity: int = 256) -> void:
	_enemies = enemies
	_arena_half = arena_half
	_resize(capacity)

func _resize(cap: int) -> void:
	pos.resize(cap); prev_pos.resize(cap); vel.resize(cap); life.resize(cap)
	damage.resize(cap); radius.resize(cap); pierce.resize(cap)
	hit_a.resize(cap); hit_b.resize(cap); owner.resize(cap); src.resize(cap); level.resize(cap)
	aug.resize(cap); aug_r.resize(cap)
	kit_n.resize(cap); age.resize(cap); fuse.resize(cap)

func spawn(p: Vector2, v: Vector2, dmg: float, r: float, p_pierce: int, lifetime: float,
		p_owner: int = -1, p_src: String = "", p_level: int = 1, p_aug := 0, p_aug_r := 0.0) -> void:
	if count == pos.size():
		_resize(count * 2)
	var i := count
	count += 1
	pos[i] = p; prev_pos[i] = p; vel[i] = v
	life[i] = lifetime; damage[i] = dmg; radius[i] = r; pierce[i] = p_pierce
	hit_a[i] = 0; hit_b[i] = 0; owner[i] = p_owner; src[i] = p_src; level[i] = p_level
	aug[i] = p_aug; aug_r[i] = p_aug_r
	kit_n[i] = 0; age[i] = 0.0; fuse[i] = 0.0

func tick(dt: float) -> void:
	var i := count - 1
	while i >= 0:
		var p := pos[i]
		prev_pos[i] = p
		if (aug[i] & F_HOMING) != 0:
			_steer(i, dt)
		p += vel[i] * dt
		pos[i] = p
		life[i] -= dt
		age[i] += dt
		var out := absf(p.x) > _arena_half + 2.0 or absf(p.y) > _arena_half + 2.0
		var dead := life[i] <= 0.0 or out
		if not dead:
			var j := _enemies.find_overlap(p, radius[i], hit_a[i], hit_b[i])
			if j >= 0:
				_enemies.damage_enemy(j, damage[i], owner[i], src[i])
				hit.emit(_enemies.pos[j], src[i], level[i] % CHILD_LEVEL)
				if (aug[i] & F_KIT) != 0:
					kit_hit.emit(i, j)
				if (aug[i] & F_SHATTER) != 0:
					shattered.emit(_enemies.pos[j], damage[i], owner[i], src[i], level[i])
				if (aug[i] & F_SPLIT) != 0 and (aug[i] & F_CHILD) == 0:
					_split(i, _enemies.uid[j])
					aug[i] = aug[i] & ~F_SPLIT
				hit_b[i] = hit_a[i]
				hit_a[i] = _enemies.uid[j]
				pierce[i] -= 1
				dead = pierce[i] < 0
				if (aug[i] & F_BOUNCE) != 0 and not dead:
					dead = not _bounce(i, j)
		if dead:
			if (aug[i] & F_KIT) != 0 and not out:
				kit_end.emit(i)
			if (aug[i] & F_SEED) != 0 and not out:
				seeded.emit(pos[i], owner[i], src[i], level[i])
			if (aug[i] & F_BLAST) != 0 and not out:
				_enemies.blast(pos[i], aug_r[i], damage[i] * Augments.BLAST_DAMAGE, owner[i], src[i])
				blasted.emit(pos[i], aug_r[i], src[i])
			_remove(i)
		i -= 1

## Ricochet: aim the shot at the nearest foe it has not just hit (range BOUNCE_RANGE) and give it a little more life.
## Returns false when nothing is in reach (the shot ends).
func _bounce(i: int, hit_j: int) -> bool:
	var from := _enemies.pos[hit_j]
	var near := _enemies.nearest_k(from, BOUNCE_RANGE, 3)
	for t in near:
		var u := _enemies.uid[t]
		if t == hit_j or u == hit_a[i] or u == hit_b[i]:
			continue
		var to := _enemies.pos[t]
		var speed := vel[i].length()
		vel[i] = (to - from).normalized() * speed
		pos[i] = from   # leave from the foe's centre so the hop is short and readable
		prev_pos[i] = from
		if fuse[i] <= 0.0:   # a kit shot with a fixed fuse (mods "fuse") keeps its lifetime
			life[i] = maxf(life[i], (from.distance_to(to) + 2.0) / maxf(speed, 1.0))
		bounced.emit(from, to, src[i], level[i] % CHILD_LEVEL)
		if (aug[i] & F_KIT) != 0:
			kit_bounced.emit(i, from, to)
		return true
	return false

## Homing: turn the velocity toward the nearest enemy (not the one just hit) at a limited rate.
func _steer(i: int, dt: float) -> void:
	var j := _enemies.nearest(pos[i], Augments.HOMING_RANGE)
	if j < 0 or _enemies.uid[j] == hit_a[i] or _enemies.uid[j] == hit_b[i]:
		return
	var v := vel[i]
	var want := (_enemies.pos[j] - pos[i]).angle()
	var cur := v.angle()
	var step := clampf(angle_difference(cur, want), -Augments.HOMING_TURN * dt, Augments.HOMING_TURN * dt)
	vel[i] = v.rotated(step)

## Split augment: two small shots fan out from the hit, skipping the enemy that was hit.
func _split(i: int, hit_uid: int) -> void:
	var v := vel[i]
	var at := pos[i]
	var dmg := damage[i] * Augments.SPLIT_DAMAGE
	var r := radius[i] * Augments.SPLIT_RADIUS
	var bits: int = (aug[i] & F_BLAST) | F_CHILD
	var br := aug_r[i]
	for k in Augments.SPLIT_COUNT:
		var a := Augments.SPLIT_ANGLE * (1.0 if k % 2 == 0 else -1.0)
		spawn(at, v.rotated(a), dmg, r, 0, Augments.SPLIT_LIFE, owner[i], src[i], level[i], bits, br)
		hit_a[count - 1] = hit_uid

func _remove(i: int) -> void:
	count -= 1
	var last := count
	pos[i] = pos[last]; prev_pos[i] = prev_pos[last]; vel[i] = vel[last]
	life[i] = life[last]; damage[i] = damage[last]; radius[i] = radius[last]
	pierce[i] = pierce[last]; hit_a[i] = hit_a[last]; hit_b[i] = hit_b[last]
	owner[i] = owner[last]; src[i] = src[last]; level[i] = level[last]
	aug[i] = aug[last]; aug_r[i] = aug_r[last]
	kit_n[i] = kit_n[last]; age[i] = age[last]; fuse[i] = fuse[last]
