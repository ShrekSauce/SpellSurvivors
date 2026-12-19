class_name CardPalette
extends RefCounted
## Colours for the "Faceted gem" level-up cards.

const NAVY := Color("#202340")
const PIP_OFF := Color("#3a3f66")
const GREEN := Color("#8fe38a")

const ELEMENTS := {
	"bolt": {"c1": "#53ecff", "c2": "#2f7fbf", "edge": "#53ecff"},   # cyan
	"orbit": {"c1": "#c79bff", "c2": "#7654d8", "edge": "#d8b8ff"},  # violet
	"nova": {"c1": "#8fe6ff", "c2": "#447ace", "edge": "#75dfff"},   # ice blue
	"fireball": {"c1": "#ffb066", "c2": "#c4481c", "edge": "#ffa44a"},      # orange
	"chain_spark": {"c1": "#fff08a", "c2": "#c79a1a", "edge": "#ffe95a"},   # electric yellow
	"thornline": {"c1": "#9bec7a", "c2": "#3f8a3a", "edge": "#7ce05a"},     # leaf green
	"spirit_beam": {"c1": "#f6b0ff", "c2": "#9a3fc4", "edge": "#f08cff"},    # magenta
	"moon_glaive": {"c1": "#f0f6ff", "c2": "#6f86c8", "edge": "#dbe8ff"},    # moon silver
	"wisp_familiar": {"c1": "#8fffd8", "c2": "#22937a", "edge": "#66ffcc"},  # teal (retired)
	"tentacle_slap": {"c1": "#7ae8d6", "c2": "#1a8f80", "edge": "#2fc4b0"},   # sea teal
	"garlic": {"c1": "#fbf6dc", "c2": "#a8b46a", "edge": "#f3ecc6"},          # ivory and pale green
	"trail": {"c1": "#ffe08a", "c2": "#c48a1a", "edge": "#ffc83a"},           # amber gold
	"delayed_blasts": {"c1": "#b4bcff", "c2": "#3a45c4", "edge": "#6e7bff"},  # indigo
	"mega_bomb": {"c1": "#ffc27a", "c2": "#c4601c", "edge": "#ff9a2a"},       # hot amber
	"traps": {"c1": "#dcff7a", "c2": "#6f9a12", "edge": "#b8e02a"},           # chartreuse
	"ricochet": {"c1": "#ffb0d2", "c2": "#c4306e", "edge": "#ff6fae"},        # pink
	"time_bomb": {"c1": "#ff9aa8", "c2": "#a01834", "edge": "#ff3b5c"},       # crimson
	"stat": {"c1": "#ffc27a", "c2": "#c46a2c", "edge": "#ffc27a"},   # warm orange/gold
}

const RARITY := {
	"common": {"label": "COMMON", "color": "#d5dbea"},      # the four colours live in RarityDeco.COLORS (saturated: readable at a glance)
	"rare": {"label": "RARE", "color": "#3aa0ff"},
	"epic": {"label": "EPIC", "color": "#b05cff"},
	"legendary": {"label": "LEGENDARY", "color": "#ffb300"},
}

## {c1, c2, edge} for a card; unknown spells derive from the def colour.
static func element(card: Dictionary, visual: Dictionary) -> Dictionary:
	if card["type"] == "fusion":     # gold
		return {"c1": Color("#ffe27a"), "c2": Color("#b8790a"), "edge": Color("#ffd23f")}
	if card["type"] == "evolution":  # white / prismatic (the card face adds the rainbow border)
		return {"c1": Color("#ffffff"), "c2": Color("#7f8cff"), "edge": Color("#f4f6ff")}
	var key: String = "stat" if (card["type"] == "stat" or card["type"] == "boost") else str(card.get("spell_id", card["id"]))
	var e: Dictionary
	if ELEMENTS.has(key):
		e = ELEMENTS[key]
		return {"c1": Color(e["c1"]), "c2": Color(e["c2"]), "edge": Color(e["edge"])}
	var col: Color = visual["color"]
	return {"c1": col, "c2": col.darkened(0.4), "edge": col.lightened(0.2)}

static func rarity(card: Dictionary) -> Dictionary:
	var r: String = str(card.get("rarity", "common")).to_lower()
	var e: Dictionary = RARITY.get(r, RARITY["common"])
	if RarityDeco.legacy:
		return {"label": e["label"], "color": Color(LEGACY_COLORS.get(r, "#e0e0e0"))}
	return {"label": e["label"], "color": Color(e["color"])}

const LEGACY_COLORS := {"common": "#e0e0e0", "rare": "#9ad0ff", "epic": "#d8b8ff", "legendary": "#ffd23f"}   # before the loot pass (dev screenshots only)
