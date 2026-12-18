class_name SkinDefs
extends RefCounted
## The 18 wizard skins (3 per wizard) and their achievements. One const table: the Wardrobe screen, the save
## (core/meta_progress.gd), the end screen, the net roster and the tests all read it.
##
## A skin id is "<wizard>_<slug>" (the same id the model generator uses: models/skin_<id>.tscn). The default skin is
## the empty string "" everywhere (saves, the net roster, PlayerState.skin_id): it means the wizard's own model_scene.
## `scene_for()` is the one place that turns (wizard, skin) into a scene and it always falls back to the default.
##
## Achievements (per wizard; progress is the best value so far across runs, saved in the meta profile):
##   kind        what is measured (the run value is computed by `run_values`)
##   win         wins as that wizard                                     need 1
##   echoes      Arcane Echo triggers in one run                         need 200
##   evo_win     evolved spells held in a WON run                        need 3
##   burning     enemies of this player burning at the same moment       need 40
##   no_fire     seconds survived before picking a fire spell            need 600 (10:00)
##   chilled     enemies chilled at the same moment                      need 60
##   half_win    1 for a won run that never dropped below 50% health     need 1
##   healed      health healed in one run                                need HEAL_NEED
##   boss_clean  1 for killing the boss without taking damage meanwhile  need 1
##   quickstep   seconds of Quickstep active in one run                  need 60
##   chain       enemies struck by one Chain Spark cast                  need CHAIN_NEED
##   glaive      enemies hit by one Moon Glaive throw                    need 30
##   maps        different required maps (park, graveyard) won as Dusk  need 2
## "Fire spell" (birthday_candle): any fire-family spell in the loadout other than the plain starting Fireball, i.e. a
## Fireball evolution or a fusion that has Fireball as a parent, found by `is_fire_spell`.

const DEFAULT := ""
const HEAL_NEED := 2000   # asked for 5,000; skilled bots heal 600-750 a run (1,000-1,600 with 5 Mending Moss), so 5,000 is out of reach
const CHAIN_NEED := 100
const REQUIRED_MAPS: Array[String] = ["park", "graveyard"]

## order = Wardrobe row order (row 0 of the screen is always the default skin).
const SKINS: Array[Dictionary] = [
	{"id": "orbit_librarian", "wizard": "orbit", "name": "Librarian", "look": "Cardigan, book-stack hat, quill staff",
		"kind": "win", "need": 1, "text": "Win a run as Orbit"},
	{"id": "orbit_stargazer", "wizard": "orbit", "name": "Stargazer", "look": "Deep blue robe, constellations, telescope staff",
		"kind": "echoes", "need": 200, "text": "Trigger Arcane Echo 200 times in one run"},
	{"id": "orbit_clockmaker", "wizard": "orbit", "name": "Clockmaker", "look": "Brass gears, orbiting pocket watch",
		"kind": "evo_win", "need": 3, "text": "Win with 3 evolved spells"},
	{"id": "kiln_blacksmith", "wizard": "kiln", "name": "Blacksmith", "look": "Leather apron, tongs, soot marks",
		"kind": "win", "need": 1, "text": "Win a run as Kiln"},
	{"id": "kiln_volcano_heart", "wizard": "kiln", "name": "Volcano Heart", "look": "Cracked black rock robe, lava seams",
		"kind": "burning", "need": 40, "text": "Have 40 enemies burning at once"},
	{"id": "kiln_birthday_candle", "wizard": "kiln", "name": "Birthday Candle", "look": "Striped wax robe, lit wick on the hat",
		"kind": "no_fire", "need": 600, "text": "Survive 10:00 without picking a fire spell"},
	{"id": "rime_snowed_in", "wizard": "rime", "name": "Snowed In", "look": "Huge scarf, earmuffs, icicle staff",
		"kind": "win", "need": 1, "text": "Win a run as Rime"},
	{"id": "rime_glacier_king", "wizard": "rime", "name": "Glacier King", "look": "Robe carved from ice, frozen crown",
		"kind": "chilled", "need": 60, "text": "Have 60 enemies chilled at once"},
	{"id": "rime_hot_cocoa", "wizard": "rime", "name": "Hot Cocoa", "look": "Cosy sweater, steaming mug staff",
		"kind": "half_win", "need": 1, "text": "Win a run without dropping below half health"},
	{"id": "clover_gardener", "wizard": "clover", "name": "Gardener", "look": "Straw hat, watering can, muddy boots",
		"kind": "win", "need": 1, "text": "Win a run as Clover"},
	{"id": "clover_mushroom_cap", "wizard": "clover", "name": "Mushroom Cap", "look": "Giant toadstool hat, mossy cloak",
		"kind": "healed", "need": HEAL_NEED, "text": "Heal 2,000 health in one run"},
	{"id": "clover_scarecrow", "wizard": "clover", "name": "Scarecrow", "look": "Patchwork robe, crow on the shoulder",
		"kind": "boss_clean", "need": 1, "text": "Kill the boss without being hit during the fight"},
	{"id": "volt_courier", "wizard": "volt", "name": "Courier", "look": "Running gear, satchel, bolt cap",
		"kind": "win", "need": 1, "text": "Win a run as Volt"},
	{"id": "volt_thundercloud", "wizard": "volt", "name": "Thundercloud", "look": "Dark cloud robe, rain off the hem",
		"kind": "quickstep", "need": 60, "text": "Keep Quickstep active 60 s in total in one run"},
	{"id": "volt_tin_rod", "wizard": "volt", "name": "Tin Rod", "look": "Dented armour, lightning rod helmet",
		"kind": "chain", "need": CHAIN_NEED, "text": "Kill 100 enemies with a single chain cast"},
	{"id": "dusk_night_owl", "wizard": "dusk", "name": "Night Owl", "look": "Feathered cloak, big round glasses",
		"kind": "win", "need": 1, "text": "Win a run as Dusk"},
	{"id": "dusk_eclipse", "wizard": "dusk", "name": "Eclipse", "look": "Black robe, burning gold rim, dark-sun halo",
		"kind": "glaive", "need": 30, "text": "Hit 30 enemies with one glaive throw"},
	{"id": "dusk_sleepwalker", "wizard": "dusk", "name": "Sleepwalker", "look": "Nightgown, nightcap, pillow under one arm",
		"kind": "maps", "need": 2, "text": "Win a run on every map"},
]

static var _by_id: Dictionary = {}

static func all() -> Array[Dictionary]:
	return SKINS

static func count() -> int:
	return SKINS.size()

## The def of a skin id ({} for "" / unknown).
static func by_id(skin_id: String) -> Dictionary:
	if _by_id.is_empty():
		for s in SKINS:
			_by_id[s.id] = s
	return _by_id.get(skin_id, {})

static func has_id(skin_id: String) -> bool:
	return not by_id(skin_id).is_empty()

## The three skins of one wizard, in row order.
static func for_wizard(wizard_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in SKINS:
		if s.wizard == wizard_id:
			out.append(s)
	return out

## `skin_id` if it is a real skin of `wizard_id`, else the default "". Net / save sanitising goes through this.
static func clean(wizard_id: String, skin_id: String) -> String:
	var d := by_id(skin_id)
	return skin_id if not d.is_empty() and d.wizard == wizard_id else DEFAULT

static func scene_path(skin_id: String) -> String:
	return "res://models/skin_%s.tscn" % skin_id

## The model scene for a wizard wearing `skin_id`; the wizard's own model when the skin is "", unknown, belongs to
## another wizard or its scene is missing. Never null.
static func scene_for(wizard_id: String, skin_id: String) -> PackedScene:
	var s := clean(wizard_id, skin_id)
	if s != DEFAULT:
		var path := scene_path(s)
		if ResourceLoader.exists(path):
			var scene := load(path) as PackedScene
			if scene != null:
				return scene
	return WizardDef.by_id(wizard_id).model_scene

## Display name ("Default" for the default skin).
static func display_name(skin_id: String) -> String:
	var d := by_id(skin_id)
	return "Default" if d.is_empty() else String(d.name)

## True for a fire-family spell (what "picking a fire spell" means for the Birthday Candle): the Fireball line.
static func is_fire_spell(def: SpellDef) -> bool:
	return def.kind == SpellDef.Kind.FIREBALL or def.evolves_from == "fireball" or def.fusion_parents.has("fireball")

## Best value of each of `wizard_id`'s skin achievements in one finished run: {skin id: number}.
## `mine` = this player's entry of the run summary's per_player (PlayerStats.to_dict + wizard), `summary` the run
## summary (state, time, boss_killed). `maps` (kind "maps") is NOT here: Meta tracks the won maps across runs.
static func run_values(wizard_id: String, mine: Dictionary, summary: Dictionary) -> Dictionary:
	var out := {}
	var won := int(summary.get("state", 0)) == 1   # Sim.RunState.VICTORY
	var died := float(mine.get("died_at", -1.0))
	var survived := died if died >= 0.0 else float(summary.get("time", 0.0))
	for s in for_wizard(wizard_id):
		var v := 0.0
		match String(s.kind):
			"win":
				v = 1.0 if won else 0.0
			"echoes":
				v = float(mine.get("echoes", 0))
			"evo_win":
				v = float((mine.get("evolved", []) as Array).size()) if won else 0.0
			"burning":
				v = float(mine.get("max_burning", 0))
			"no_fire":
				var fp := float(mine.get("fire_pick_t", -1.0))
				v = fp if fp >= 0.0 else survived
			"chilled":
				v = float(mine.get("max_chilled", 0))
			"half_win":
				v = 1.0 if won and float(mine.get("min_hp_frac", 1.0)) >= 0.5 else 0.0
			"healed":
				v = float(mine.get("healed", 0.0))
			"boss_clean":
				v = 1.0 if won and summary.get("boss_killed", false) and int(mine.get("boss_hits", 0)) == 0 else 0.0
			"quickstep":
				v = float(mine.get("quickstep_t", 0.0))
			"chain":
				v = float(mine.get("chain_best", 0))
			"glaive":
				v = float(mine.get("glaive_best", 0))
		out[s.id] = v
	return out
