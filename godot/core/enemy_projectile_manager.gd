class_name EnemyProjectileManager
extends RefCounted
## Hostile projectiles (caster shots) as structure-of-arrays. They damage players
## on contact via EnemyManager.hurt_player. Swap-removed immediately.

const MAX := 512

var count := 0
var pos := PackedVector2Array()
var prev_pos := PackedVector2Array()
var vel := PackedVector2Array()
var life := PackedFloat32Array()
var damage := PackedFloat32Array()
var radius := PackedFloat32Array()
var src_type := PackedInt32Array()   # enemy type id that fired it (for "killed by")

## Presentation event: a hostile shot hit a player.
signal hit_player(pos: Vector2)

var _enemies: EnemyManager
var _arena_half: float

func _init(enemies: EnemyManager, arena_half: float, capacity: int = 128) -> void:
	_enemies = enemies
	_arena_half = arena_half
	_resize(capacity)

func _resize(cap: int) -> void:
	pos.resize(cap); prev_pos.resize(cap); vel.resize(cap); life.resize(cap)
	damage.resize(cap); radius.resize(cap); src_type.resize(cap)

func spawn(p: Vector2, v: Vector2, dmg: float, r: float, lifetime: float, p_type: int) -> void:
	if count >= MAX:
		return
	if count == pos.size():
		_resize(count * 2)
	var i := count
	count += 1
	pos[i] = p; prev_pos[i] = p; vel[i] = v
	life[i] = lifetime; damage[i] = dmg; radius[i] = r; src_type[i] = p_type

func tick(dt: float, players: Dictionary) -> void:
	var i := count - 1
	while i >= 0:
		var p := pos[i]
		prev_pos[i] = p
		p += vel[i] * dt
		pos[i] = p
		life[i] -= dt
		var dead := life[i] <= 0.0 or absf(p.x) > _arena_half + 2.0 or absf(p.y) > _arena_half + 2.0
		if not dead:
			for id in players:
				var pl: PlayerState = players[id]
				if not pl.alive or pl.invulnerable or pl.hurt_cd > 0.0:
					continue
				var hit_r := radius[i] + PlayerState.RADIUS
				if pl.pos.distance_squared_to(p) <= hit_r * hit_r:
					_enemies.hurt_player(pl, _enemies.ranged(damage[i], src_type[i]), src_type[i], p - vel[i] * 0.1) # shots pass through hurt i-frames
					hit_player.emit(p)
					dead = true
					break
		if dead:
			_remove(i)
		i -= 1

func _remove(i: int) -> void:
	count -= 1
	var last := count
	pos[i] = pos[last]; prev_pos[i] = prev_pos[last]; vel[i] = vel[last]
	life[i] = life[last]; damage[i] = damage[last]; radius[i] = radius[last]
	src_type[i] = src_type[last]
