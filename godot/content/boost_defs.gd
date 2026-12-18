class_name BoostDefs
extends RefCounted
## Basic boosts (2026-12-18): slotless endless stat cards that fill level-up hand slots nothing else could fill.
## Amounts live in ProgressionConfig (boost_ids / boost_amounts); this table is the names, card text and which tome art to borrow.

## id -> {name, fmt (card text with %s for the number), scale (amount * scale is shown), art (a tome id whose icon the card uses)}
const TABLE := {
	"max_hp": {"name": "Sturdy Robes", "fmt": "+%s max HP", "scale": 1.0, "art": "max_hp"},
	"move_speed": {"name": "Light Step", "fmt": "+%s%% move speed", "scale": 100.0, "art": "move_speed"},
	"damage": {"name": "Sharp Focus", "fmt": "+%s%% spell damage", "scale": 100.0, "art": "damage"},
	"regen": {"name": "Deep Breath", "fmt": "Heal +%s%% of max HP every 10s", "scale": 1000.0, "art": "regen"},
	"magnet": {"name": "Long Reach", "fmt": "+%s%% pickup radius", "scale": 100.0, "art": "magnet"},
	"armor": {"name": "Thick Hem", "fmt": "-%s damage taken (min 1)", "scale": 1.0, "art": "armor"},
}

static func card_id(boost_id: String) -> String:
	return "boost_" + boost_id

static func is_boost_id(card_id_: String) -> bool:
	return card_id_.begins_with("boost_")

static func boost_of(card_id_: String) -> String:
	return card_id_.trim_prefix("boost_")

static func describe(boost_id: String, amount: float) -> String:
	var t: Dictionary = TABLE[boost_id]
	return String(t["fmt"]) % StatCardDef.num(amount * float(t["scale"]))
