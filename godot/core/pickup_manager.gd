class_name PickupManager
extends RefCounted
## Everything lying on the ground, as structure-of-arrays: XP gems, gold coins, the four power pickups (food, magnet,
## bomb, freeze) and elite chests. All but chests lock on and fly to the nearest player inside their magnet radius;
## chests are opened by walking onto them. `collected` fires once per pickup with its kind, value and the player who got it.

signal collected(kind: int, value: int, pos: Vector2, player_id: int)

const KIND_XP := 0
const KIND_GOLD := 1
const KIND_FOOD := 2
const KIND_MAGNET := 3
const KIND_BOMB := 4
const KIND_FREEZE := 5
const KIND_CHEST := 6
const KIND_NAMES := ["xp", "gold", "food", "magnet", "bomb", "freeze", "chest"]
const COLLECT_RADIUS := 0.6
const CHEST_RADIUS := 1.3   # a chest opens when its nearest player is this close

var count := 0
var pos := PackedVector2Array()
var prev_pos := PackedVector2Array()
var value := PackedInt32Array()
var kind := PackedByteArray()
var fly := PackedFloat32Array()   # 0 = idle, > 0 = flying, current speed
var uid := PackedInt32Array()     # stable id (network replication: a client tracks pickups by it)
var vac := PackedByteArray()      # 1 = an XP gem a magnet pickup pulled in (host: Sim holds level-ups until the last one lands)
var surge_left := 0               # XP gems pulled in by a magnet that are still on the ground
var _next_uid := 1

var _max_gems: int
var _fly_speed: float

func _init(max_gems: int, fly_speed: float, capacity: int = 256) -> void:
	_max_gems = max_gems
	_fly_speed = fly_speed
	_resize(capacity)

func _resize(cap: int) -> void:
	pos.resize(cap); prev_pos.resize(cap); value.resize(cap); fly.resize(cap); kind.resize(cap); uid.resize(cap); vac.resize(cap)

## Gems and coins at the cap merge into an existing one of the same kind (index from the drop RNG); the power
## pickups and chests always spawn.
func spawn(p: Vector2, v: int, rng: SimRng, k: int = KIND_XP) -> void:
	if count >= _max_gems and (k == KIND_XP or k == KIND_GOLD):
		for _try in 6:
			var j := rng.randi_range(0, count - 1)
			if kind[j] == k:
				value[j] += v
				return
		return
	if count == pos.size():
		_resize(count * 2)
	var i := count
	count += 1
	pos[i] = p; prev_pos[i] = p; value[i] = v; fly[i] = 0.0; kind[i] = k; vac[i] = 0
	uid[i] = _next_uid
	_next_uid += 1

func count_of(k: int) -> int:
	var n := 0
	for i in count:
		if kind[i] == k:
			n += 1
	return n

## Magnet pickup (2026-12-18): every XP gem on the map locks on to the nearest player. Gold, hearts, bombs, chests and the other
## pickups stay where they lie (the Gem Magnet tome's radius still draws them in as before).
func vacuum() -> void:
	for i in count:
		if kind[i] == KIND_XP:
			if vac[i] == 0:
				vac[i] = 1
				surge_left += 1
			if fly[i] == 0.0:
				fly[i] = 3.0

func tick(dt: float, players: Dictionary) -> void:
	var i := count - 1
	while i >= 0:
		var p := pos[i]
		prev_pos[i] = p
		# Nearest living player decides whether the pickup is magnetised.
		var target: PlayerState = null
		var bd := INF
		for id in players:
			var pl: PlayerState = players[id]
			if not pl.alive:
				continue
			var d := p.distance_squared_to(pl.pos)
			if d < bd:
				bd = d
				target = pl
		if target != null:
			if kind[i] == KIND_CHEST:
				if bd <= CHEST_RADIUS * CHEST_RADIUS:
					collected.emit(KIND_CHEST, value[i], p, target.id)
					_remove(i)
				i -= 1
				continue
			if fly[i] == 0.0 and bd <= target.magnet_radius * target.magnet_radius:
				fly[i] = 3.0
			if fly[i] > 0.0:
				fly[i] = minf(fly[i] + 30.0 * dt, _fly_speed)
				var step := fly[i] * dt
				if bd <= (COLLECT_RADIUS + step) * (COLLECT_RADIUS + step):
					collected.emit(kind[i], value[i], pos[i], target.id)
					_remove(i)
					i -= 1
					continue
				pos[i] = p + (target.pos - p) / sqrt(bd) * step
		i -= 1

func _remove(i: int) -> void:
	count -= 1
	var last := count
	pos[i] = pos[last]; prev_pos[i] = prev_pos[last]
	if vac[i] != 0:
		surge_left -= 1
	value[i] = value[last]; fly[i] = fly[last]; kind[i] = kind[last]; uid[i] = uid[last]; vac[i] = vac[last]
