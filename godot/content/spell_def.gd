class_name SpellDef
extends Resource
## Data for one spell. Per-level scaling is driven by the *_per_level fields.

## Kinds are stored by number in the .tres files: only ever append. WISP is retired (Traps took its slot, 2026-12-18) but stays so old files load.
enum Kind { BOLT, ORBIT, NOVA, FIREBALL, CHAIN, THORN, BEAM, GLAIVE, WISP, TENTACLE, GARLIC, TRAIL, BLASTS, MEGABOMB, TRAPS, RICOCHET, TIMEBOMB }

## Every spell levels 1..MAX_LEVEL; two spells at max level are the ingredients of a fusion (phase 6).
const MAX_LEVEL := 8

@export var id := "spell"
@export var display_name := "Spell"
@export var kind: Kind = Kind.BOLT
@export var color := Color.WHITE
@export var icon: Texture2D           # real art; falls back to icon_shape
@export var icon_shape := "bolt"       # placeholder glyph, see IconView
@export var max_level := 8
## False = the spell is never offered (card pool, chests): the one-switch way to take a spell out of the game (Time Bomb is a "maybe").
@export var enabled := true

@export_group("Base stats (level 1)")
@export var cooldown := 1.0
@export var damage := 10.0
@export var speed := 15.0         # bolt: units/s, orbit: radians/s
@export var count := 1            # bolts per cast / orbit shards
@export var radius := 0.4         # hit radius (nova: max ring radius)
@export var range := 12.0         # bolt: targeting range, orbit: distance from player
@export var pierce := 0           # extra enemies a bolt passes through
@export var duration := 1.0       # bolt: lifetime, nova: ring expand time
@export var hit_cooldown := 0.5   # orbit: seconds before the same enemy can be hit again

@export_group("Status & extras")
## Per-spell on-hit effect (no element system). status_power by kind:
##   NOVA: chill slow amount (0.4 = enemies move at 60%)   FIREBALL: burn damage per second at level 1 (scales with damage)
##   CHAIN / THORN: unused (shock = stun, root = root, for status_time seconds)
@export var status_time := 0.0
@export var status_power := 0.0
@export var pool_time := 0.0      # fireball: seconds the burning pool lasts
@export var falloff := 1.0        # chain: damage multiplier per jump
## Extra meaning of the base fields per kind:
##   FIREBALL: speed = lob speed, range = targeting range, radius = blast radius, count = fireballs per cast
##   CHAIN:    range = first-target range, radius = jump range, count = extra enemies it jumps to
##   THORN:    count = spikes per line, range = spacing between spikes, radius = spike radius, speed = eruption speed (units/s)
##   NOVA:     count = pulses per cast (extra pulses follow 0.35 s apart)
##   BEAM:     count = beams per cast, range = beam length, radius = beam half width, duration = beam time, damage = per tick (hit_cooldown = tick interval)
##   GLAIVE:   count = glaives per throw, range = outward distance, speed = flight speed, radius = blade radius, pierce unused (it hits everything on both legs)
##   TENTACLE: count = tentacles per slap (+1 per level), range = reach, radius = arc half-angle in radians, status_power = knockback, cooldown = slap interval
##   GARLIC:   a ward ring around you: radius = ring radius, hit_cooldown = tick interval, damage = per tick, status_power = push per tick, count = runes / cloves drawn
##   TRAIL:    leaves a patch every `range` units you walk: radius = patch radius, duration = seconds it lasts (duration_per_level adds), hit_cooldown = tick interval, damage = per tick
##   BLASTS:   count = marks per cast, range = how far it looks for foes, radius = blast radius, duration = fuse seconds, damage = blast, cooldown = interval
##   MEGABOMB: one huge bomb at the biggest crowd: damage / radius = blast, speed = lob speed, range = how far it looks, cooldown = long
##   TRAPS:    count = traps per drop, radius = burst radius, range = trigger radius, duration = seconds a trap lasts, pool_time = arming time, status_time = root on burst
##   RICOCHET: pierce = bounces (it hops to the next foe each time), range = hop reach, speed / radius / duration like a bolt
##   TIMEBOMB: sticks to a foe: duration = fuse seconds, radius / damage = the blast, count = bombs per cast, range = how far it looks
##   WISP:     count = wisps, range = how far a wisp sees, speed = wisp shot speed, radius = shot radius, duration = shot lifetime, cooldown = volley interval

@export_group("Fusion / evolution")
## Fused spell: the two BASE spell ids that were merged (both at max level). Evolved spell: `evolves_from` (base id) + `evolve_tome`.
## Fused spells level 1..5, evolved 1..3 (set max_level in the .tres). Neither is in the card pool: they come from FUSION / EVOLUTION cards.
@export var fusion_parents := PackedStringArray()
@export var evolves_from := ""
@export var evolve_tome := ""
## Behaviour id handled in SpellSystem (what makes the spell more than a stat stick), plus its numbers:
##   fx_count = how many (rays / arcs / strikes ...), fx_interval = seconds between triggers, fx_power = damage multiplier of the extra
##   effect (of damage_at), fx_radius = size of the extra effect. See SpellSystem for what each ability does with them.
@export var ability := ""
@export var fx_count := 0
@export var fx_interval := 0.0
@export var fx_power := 1.0
@export var fx_radius := 0.0
@export var blurb := ""               # one-line card text for the fused / evolved form
## Composed fusions / evolutions (core/spell_kit.gd, docs/FUSION_MATRIX.md): `kind` is the delivery, this says what happens at its
## hooks ("cast", "hit", "bounce", "end", "turn", "tick", "travel": a payload {"do": op, ...} or an Array of them) plus optional
## "mods" (grow, speedup, fuse, bounces, hops, replace_end, shard_cd). Empty for every hand-coded spell. Set `ability = "kit"`.
@export var kit: Dictionary = {}
@export_group("Look (projectile spells)")
@export var proj_size := 1.0          # multiplies the drawn size of this spell's projectiles (Ricochet draws a big ball)
@export var proj_tail := 1.0          # ... and the length of their tail

func is_fusion() -> bool:
	return not fusion_parents.is_empty()

func is_evolved() -> bool:
	return evolves_from != ""

## "base", "fusion" or "evolved".
func tier() -> String:
	return "fusion" if is_fusion() else ("evolved" if is_evolved() else "base")

@export_group("Per level")
@export var damage_per_level := 0.25   # +25% of base damage per level
@export var late_damage_per_level := 0.0 # extra +fraction of base damage for every level above 4 (buffs levels 5 to 8 of weak base spells)
@export var cooldown_per_level := 0.92 # cooldown multiplied by this per level
@export var radius_per_level := 0.0    # +fraction of base radius per level
@export var count_every := 0           # +1 count every N levels (0 = never)
@export var duration_per_level := 0.0  # +fraction of base duration per level (Trail patches last longer)
@export var pierce_every := 0          # +1 pierce every N levels (0 = never)
@export_group("Apex (max level bonus)")
## Extra on top of the per-level growth, only at max_level: the reward for finishing a spell.
@export var apex_count := 0
@export var apex_pierce := 0
@export var apex_radius := 0.0         # +fraction of base radius

func damage_at(level: int) -> float:
	return damage * (1.0 + damage_per_level * (level - 1) + late_damage_per_level * maxi(0, level - 4))

func cooldown_at(level: int) -> float:
	return cooldown * pow(cooldown_per_level, level - 1)

func duration_at(level: int) -> float:
	return duration * (1.0 + duration_per_level * (level - 1))

func radius_at(level: int) -> float:
	return radius * (1.0 + radius_per_level * (level - 1) + (apex_radius if level >= max_level else 0.0))

## Burn damage per second (fireball) at `level`: scales with the spell's damage.
func burn_dps_at(level: int) -> float:
	return status_power * damage_at(level) / maxf(damage, 0.001)

func count_at(level: int) -> int:
	return count + ((level - 1) / count_every if count_every > 0 else 0) + (apex_count if level >= max_level else 0)

func pierce_at(level: int) -> int:
	return pierce + ((level - 1) / pierce_every if pierce_every > 0 else 0) + (apex_pierce if level >= max_level else 0)

## Card text for taking the spell at level 1, built from the real stats.
func describe_new() -> String:
	if blurb != "":
		return blurb
	match kind:
		Kind.BOLT:
			return "Fires a bolt at the nearest foe: %d damage, pierces %d." % [roundi(damage), pierce]
		Kind.ORBIT:
			return "%d shards circle you, hitting for %d damage." % [count, roundi(damage)]
		Kind.FIREBALL:
			return "Lobs a fireball at the thickest crowd: %d damage in %.1fm, then burns for %d/s." % [
				roundi(damage), radius, roundi(burn_dps_at(1))]
		Kind.CHAIN:
			return "Zaps the nearest foe for %d, then jumps to %d more. Each hit shocks." % [roundi(damage), count]
		Kind.THORN:
			return "Spikes erupt along your path: %d damage and a %.1fs root (bosses less)." % [roundi(damage), status_time]
		Kind.BEAM:
			return "A piercing beam toward the thickest crowd: %d damage per pulse for %.1fs." % [roundi(damage), duration]
		Kind.GLAIVE:
			return "Hurls a moon blade that flies out and curves home, cutting through everything for %d damage each way." % roundi(damage)
		Kind.WISP:
			return "Summons %d wisp that drifts around you and shoots the nearest foe for %d damage." % [count, roundi(damage)]
		Kind.TENTACLE:
			return "A tentacle rises beside you and slaps the nearest foe for %d, shoving the crowd back. Every level adds a tentacle." % roundi(damage)
		Kind.GARLIC:
			return "A ward of runes and floating cloves circles you, hurting everything inside for %d every %.1fs." % [roundi(damage), hit_cooldown]
		Kind.TRAIL:
			return "Walk and the ground behind you burns for %.0fs: %d damage every %.1fs to anything standing in it." % [duration, roundi(damage), hit_cooldown]
		Kind.BLASTS:
			return "Marks %d spots under foes. After %.1fs each explodes for %d in %.1fm." % [count, duration, roundi(damage), radius]
		Kind.MEGABOMB:
			return "Lobs one huge, slow bomb at the biggest crowd every %.0fs: %d damage in %.1fm." % [cooldown, roundi(damage), radius]
		Kind.TRAPS:
			return "Drops a rune trap on the ground. It arms, then bursts for %d and roots whoever steps on it." % roundi(damage)
		Kind.RICOCHET:
			return "Throws a shot that bounces from foe to foe %d times, %d damage a hit." % [pierce, roundi(damage)]
		Kind.TIMEBOMB:
			return "Sticks a bomb to a foe. After %.1fs it blows up for %d in %.1fm." % [duration, roundi(damage), radius]
		_:
			return "A burst every %.1fs: %d damage within %.0fm, chilling foes for %.0fs." % [
				cooldown, roundi(damage), radius, status_time]

## Card text for going from level `from` to `to` (default from + 1): only what actually changes.
func describe_upgrade(from: int, p_to := -1) -> String:
	var to := p_to if p_to > from else from + 1
	var parts: Array[String] = []
	if to - from > 1:
		parts.append("Gains %d levels" % (to - from))
	# A line is only shown when its displayed before and after differ (no "Radius 0.7 -> 0.7").
	var dmg0 := "%d" % roundi(damage_at(from))
	var dmg1 := "%d" % roundi(damage_at(to))
	if dmg0 != dmg1:
		parts.append("Damage %s -> %s" % [dmg0, dmg1])
	if kind != Kind.ORBIT and kind != Kind.GARLIC and kind != Kind.TRAIL:
		var cd0 := "%.1fs" % cooldown_at(from)
		var cd1 := "%.1fs" % cooldown_at(to)
		if cd0 != cd1:
			parts.append("Cooldown %s -> %s" % [cd0, cd1])
	if count_at(to) > count_at(from):
		var unit := "bolt"
		match kind:
			Kind.ORBIT: unit = "shard"
			Kind.FIREBALL: unit = "fireball"
			Kind.CHAIN: unit = "jump"
			Kind.THORN: unit = "spike"
			Kind.BEAM: unit = "beam"
			Kind.GLAIVE: unit = "glaive"
			Kind.WISP: unit = "wisp"
			Kind.NOVA: unit = "pulse"
		parts.append("+%d %s" % [count_at(to) - count_at(from), unit])
	if pierce_at(to) > pierce_at(from):
		parts.append("+%d %s" % [pierce_at(to) - pierce_at(from), "bounce" if kind == Kind.RICOCHET else "pierce"])
	if kind == Kind.TRAIL and duration_at(to) - duration_at(from) > 0.04:
		parts.append("Lasts %.1fs -> %.1fs" % [duration_at(from), duration_at(to)])
	# (Fireball's burn scales with its damage, and thorn width is minor: both left off so a 4-level card still fits.)
	if kind == Kind.TENTACLE:   # radius is the arc half-angle in radians: show the full arc in degrees
		var a0 := roundi(rad_to_deg(radius_at(from) * 2.0))
		var a1 := roundi(rad_to_deg(radius_at(to) * 2.0))
		if a0 != a1:
			parts.append("Arc %d\u00b0 -> %d\u00b0" % [a0, a1])
	elif kind != Kind.BOLT and kind != Kind.CHAIN and kind != Kind.THORN and kind != Kind.RICOCHET and radius_at(to) - radius_at(from) > 0.01:
		var r0 := "%.1f" % radius_at(from)
		var r1 := "%.1f" % radius_at(to)
		if r0 != r1:
			parts.append("Radius %s -> %s" % [r0, r1])
	if parts.is_empty() or (parts.size() == 1 and to - from > 1):
		parts.append("Level %d -> %d" % [from, to])
	return ", ".join(parts)
