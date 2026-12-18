class_name Augments
extends RefCounted
## Augments (Spell Brigade style): mechanical modifiers a team objective hands out. A spell holds up to MAX_PER_SPELL.
## They are plain string ids stored in SpellInstance.augments, read by SpellSystem / ProjectileManager. No element system:
## every one changes HOW the spell behaves, not what it is made of.
##
## Not every augment fits every spell, so `applies()` decides what an offer may contain:
##   extra, rapid, bigger : every spell
##   echo                 : every spell that is cast on a cooldown (not the continuous orbit rings)
##   split, homing        : spells that fire ordinary projectiles (bolt, wisp, satellite battery shards)
##   pierce               : those too, and chains (+2 jumps)
##   blast                : projectiles, chains, glaives and beams (fireballs, novas and thorns already burst)

const MAX_PER_SPELL := 2
const IDS := ["extra", "split", "blast", "pierce", "homing", "echo", "bigger", "rapid"]

# ---- numbers (one place, so the card text and the sim agree)
const SPLIT_COUNT := 2         # children per split
const SPLIT_DAMAGE := 0.5      # child damage, x the parent's
const SPLIT_RADIUS := 0.6      # child hit radius, x the parent's
const SPLIT_LIFE := 0.55       # seconds a child flies
const SPLIT_ANGLE := 0.75      # radians either side of the parent's heading
const BLAST_DAMAGE := 0.6      # x the shot's damage
const BLAST_RADIUS := 1.8      # world units (x the Area tome)
const PIERCE_BONUS := 2
const HOMING_TURN := 5.0       # rad/s a homing shot can steer
const HOMING_RANGE := 9.0
const ECHO_DELAY := 0.5
const ECHO_POWER := 0.5
const BIGGER_AREA := 1.3
const BIGGER_SPEED := 0.9
const RAPID_COOLDOWN := 0.8

const NAMES := {"extra": "Extra Shot", "split": "Splitting", "blast": "Detonate", "pierce": "Piercing", "homing": "Homing",
	"echo": "Echo", "bigger": "Bigger", "rapid": "Rapid"}

const SHORT := {"extra": "+1", "split": "SPL", "blast": "BLT", "pierce": "PRC", "homing": "HOM", "echo": "ECH",
	"bigger": "BIG", "rapid": "RPD"}

## Pip / chip colour per augment (cool, friendly hues; none of them hostile red).
const COLORS := {"extra": Color("#ffd23f"), "split": Color("#8fe38a"), "blast": Color("#ffa95c"), "pierce": Color("#9ad0ff"),
	"homing": Color("#f6b0ff"), "echo": Color("#c79bff"), "bigger": Color("#4de0c0"), "rapid": Color("#fff08a")}

static func name_of(id: String) -> String:
	return NAMES.get(id, id)

static func color_of(id: String) -> Color:
	return COLORS.get(id, Color.WHITE)

## Card text, built from the numbers above.
static func describe(id: String) -> String:
	match id:
		"extra": return "+1 projectile / extra cast"
		"split": return "Shots split into %d small ones on hit (once)" % SPLIT_COUNT
		"blast": return "Small blast where it hits or ends"
		"pierce": return "+%d pierce (chains: +%d jumps)" % [PIERCE_BONUS, PIERCE_BONUS]
		"homing": return "Shots curve toward the nearest foe"
		"echo": return "Recasts at %d%% power after %.1fs" % [roundi(ECHO_POWER * 100.0), ECHO_DELAY]
		"bigger": return "+%d%% area, -%d%% speed" % [roundi((BIGGER_AREA - 1.0) * 100.0), roundi((1.0 - BIGGER_SPEED) * 100.0)]
		"rapid": return "-%d%% cooldown" % roundi((1.0 - RAPID_COOLDOWN) * 100.0)
	return ""

## Spells that are always on instead of cast on a cooldown: the Orbit ring, the Garlic ward, the Trail.
static func continuous(def: SpellDef) -> bool:
	return def.kind == SpellDef.Kind.ORBIT or def.kind == SpellDef.Kind.GARLIC or def.kind == SpellDef.Kind.TRAIL

## True if the spell fires ordinary projectiles (SpellSystem._fire_bolt / _fire_wisp / shard_fire).
static func shoots(def: SpellDef) -> bool:
	match def.kind:
		SpellDef.Kind.BOLT, SpellDef.Kind.RICOCHET:
			return true
		SpellDef.Kind.WISP:
			return def.ability != "ember_lob"   # Ember Sprites lob fireballs instead
		SpellDef.Kind.ORBIT:
			return def.ability == "shard_fire"  # Satellite Battery's shards shoot bolts
	return false

## Whether augment `id` does anything on spell `def` (offers only ever contain applicable ones).
static func applies(def: SpellDef, id: String) -> bool:
	match id:
		"rapid", "bigger":
			return true
		"extra":   # +1 projectile / tentacle / mark / trap ...: spells without a count (the rings) gain nothing from it
			return def.kind != SpellDef.Kind.GARLIC and def.kind != SpellDef.Kind.TRAIL   # (Orbit gains a shard)
		"echo":
			return not continuous(def)
		"split", "homing":
			return shoots(def)
		"pierce":
			return shoots(def) or def.kind == SpellDef.Kind.CHAIN
		"blast":
			return shoots(def) or def.kind == SpellDef.Kind.CHAIN or def.kind == SpellDef.Kind.GLAIVE \
				or def.kind == SpellDef.Kind.BEAM
	return false

## Augments that could still be added to `sp` (room left, applicable, not already on it).
static func options(sp: SpellInstance) -> Array:
	var out: Array = []
	if sp.augments.size() >= MAX_PER_SPELL:
		return out
	for id in IDS:
		if applies(sp.def, id) and not sp.augments.has(id):
			out.append(id)
	return out

## Up to MAX_PER_SPELL augments from `sources` that `def` can use, in order, no duplicates (fusion / evolution carry-over).
static func carry(sources: Array, def: SpellDef) -> Array[String]:
	var out: Array[String] = []
	for sp in sources:
		for id in sp.augments:
			if out.size() < MAX_PER_SPELL and not out.has(id) and applies(def, id):
				out.append(id)
	return out
