class_name MetaDefs
extends RefCounted
## Meta progression data (one const table): the 12 permanent upgrades and the wizard unlock conditions.
## Pure data + pure math, no state. State (wallet, ranks, progress, save file) lives in core/meta_progress.gd
## (autoload "Meta"); the sim applies ranks to a wizard in Sim._apply_meta.

## Display order of the shop grid (6 columns x 2 rows) and the legend colours.
const CATS := {
	"body": {"name": "BODY", "c1": Color("#ff6b8a"), "c2": Color("#b8325a")},
	"power": {"name": "POWER", "c1": Color("#ffa94d"), "c2": Color("#c46a12")},
	"tricks": {"name": "TRICKS", "c1": Color("#53ecff"), "c2": Color("#2f7fbf")},
}

## id, name, cat, icon (assets/icons/<icon>.png) or glyph, label (shop tile caption), costs (gold per rank, one entry
## per rank), per (effect per rank), unit ("%" shows as +N%, "-%" as -N%, "" as +N flat, "revive" is a lookup).
const UPGRADES: Array[Dictionary] = [
	{"id": "hp", "name": "Max HP", "cat": "body", "icon": "heart", "label": "Max health", "costs": [100, 200, 350, 550, 800], "per": 10.0, "unit": "%"},
	{"id": "armor", "name": "Armor", "cat": "body", "icon": "tome_armor", "label": "Flat damage reduction", "costs": [150, 300, 500, 800], "per": 1.0, "unit": ""},
	{"id": "speed", "name": "Move Speed", "cat": "body", "icon": "swift_boots", "label": "Walk speed", "costs": [100, 200, 350, 550], "per": 4.0, "unit": "%"},
	{"id": "revive", "name": "Revive", "cat": "body", "glyph": "✚", "label": "Come back once you fall", "costs": [800, 2000, 4500], "per": 0.0, "unit": "revive"},
	{"id": "damage", "name": "Damage", "cat": "power", "icon": "tome_damage", "label": "All spell damage", "costs": [150, 300, 500, 800, 1200], "per": 5.0, "unit": "%"},
	{"id": "cooldown", "name": "Cooldown", "cat": "power", "icon": "hourglass", "label": "Faster casting", "costs": [200, 400, 650, 1000, 1500], "per": 3.0, "unit": "-%"},
	{"id": "luck", "name": "Luck", "cat": "power", "icon": "tome_luck", "label": "Rarer cards, bigger chests", "costs": [150, 300, 500, 800], "per": 5.0, "unit": "%"},
	{"id": "xp", "name": "XP Gain", "cat": "power", "icon": "tome_xp", "label": "Level up faster", "costs": [120, 240, 400, 650], "per": 5.0, "unit": "%"},
	{"id": "magnet", "name": "Pickup Range", "cat": "tricks", "icon": "gem_magnet", "label": "Gem magnet radius", "costs": [80, 160, 280, 440], "per": 15.0, "unit": "%"},
	{"id": "reroll", "name": "Reroll", "cat": "tricks", "glyph": "↻", "label": "Rerolls per run", "costs": [250, 500, 900], "per": 1.0, "unit": ""},
	{"id": "banish", "name": "Banish", "cat": "tricks", "glyph": "⊘", "label": "Banishes per run", "costs": [250, 500, 900], "per": 1.0, "unit": ""},
	{"id": "skip", "name": "Skip", "cat": "tricks", "glyph": "⏭", "label": "Skips per run", "costs": [200, 400, 700], "per": 1.0, "unit": ""},
]

## Revive ranks: [extra revive cores, share of max HP they restore]. The free base core (50%) stays; these come after it.
const REVIVE := [[0, 0.0], [1, 0.3], [1, 0.5], [2, 0.5]]
const REVIVE_TEXT := ["None", "1x @ 30% HP", "1x @ 50% HP", "2x @ 50% HP"]

## Wizard unlocks. Orbit and Kiln are free (not listed). `kind` picks the progress counter in Meta.progress:
## survive_time (best seconds survived with `wizard`), boss (kills of `boss`), fusions (most fusions in one run),
## evolutions (distinct spells evolved, cumulative).
const UNLOCKS := {
	"rime": {"kind": "survive_time", "wizard": "orbit", "need": 600, "text": "Survive 10:00 with Orbit"},
	"clover": {"kind": "boss", "boss": "Brute King", "need": 1, "text": "Defeat the Brute King"},
	"volt": {"kind": "fusions", "need": 3, "text": "Fuse 3 spells in one run"},
	"dusk": {"kind": "evolutions", "need": 3, "text": "Evolve 3 different spells"},
}

static func get_upgrade(id: String) -> Dictionary:
	for u in UPGRADES:
		if u.id == id:
			return u
	return {}

static func max_rank(id: String) -> int:
	return (get_upgrade(id).get("costs", []) as Array).size()

## Gold for the next rank (rank = ranks already owned); -1 when maxed.
static func cost_of(id: String, rank: int) -> int:
	var c: Array = get_upgrade(id).get("costs", [])
	return int(c[rank]) if rank >= 0 and rank < c.size() else -1

## Gold spent on `rank` ranks of `id` (what a refund gives back).
static func spent_on(id: String, rank: int) -> int:
	var t := 0
	for i in mini(rank, max_rank(id)):
		t += cost_of(id, i)
	return t

## Total effect of `rank` ranks as a number (percent points / flat count), used by the sim.
static func total(id: String, rank: int) -> float:
	return float(get_upgrade(id).get("per", 0.0)) * clampi(rank, 0, max_rank(id))

## Shop text of the effect at `rank` ("+30%", "-6%", "+2", "1x @ 30% HP").
static func effect_text(id: String, rank: int) -> String:
	var u := get_upgrade(id)
	rank = clampi(rank, 0, max_rank(id))
	match String(u.get("unit", "")):
		"revive":
			return REVIVE_TEXT[rank]
		"%":
			return "+%d%%" % roundi(total(id, rank)) if rank > 0 else "0%"
		"-%":
			return "-%d%%" % roundi(total(id, rank)) if rank > 0 else "0%"
		_:
			return "+%d" % roundi(total(id, rank)) if rank > 0 else "0"

## Cleans a ranks dictionary (from a save file or the network): known ids only, ints clamped to 0..max, zeros dropped.
static func sanitize(d: Variant) -> Dictionary:
	var out := {}
	if not d is Dictionary:
		return out
	for k in d:
		var id := str(k)
		var v: Variant = d[k]
		if (v is int or v is float) and not get_upgrade(id).is_empty():
			var r := clampi(int(v), 0, max_rank(id))
			if r > 0:
				out[id] = r
	return out

static func total_spent(ranks: Dictionary) -> int:
	var t := 0
	for id in ranks:
		t += spent_on(id, int(ranks[id]))
	return t

static func total_ranks() -> int:
	var t := 0
	for u in UPGRADES:
		t += (u.costs as Array).size()
	return t
