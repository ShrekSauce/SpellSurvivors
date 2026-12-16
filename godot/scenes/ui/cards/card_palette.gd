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
	"wisp_familiar": {"c1": "#8fffd8", "c2": "#22937a", "edge": "#66ffcc"},  # teal
	"stat": {"c1": "#ffc27a", "c2": "#c46a2c", "edge": "#ffc27a"},   # warm orange/gold
}

const RARITY := {
	"common": {"label": "COMMON", "color": "#e0e0e0"},
	"rare": {"label": "RARE", "color": "#9ad0ff"},
	"epic": {"label": "EPIC", "color": "#d8b8ff"},
	"legendary": {"label": "LEGENDARY", "color": "#ffd23f"},
}

## {c1, c2, edge} for a card; unknown spells derive from the def colour.
static func element(card: Dictionary, visual: Dictionary) -> Dictionary:
	if card["type"] == "fusion":     # gold
		return {"c1": Color("#ffe27a"), "c2": Color("#b8790a"), "edge": Color("#ffd23f")}
	if card["type"] == "evolution":  # white / prismatic (the card face adds the rainbow border)
		return {"c1": Color("#ffffff"), "c2": Color("#7f8cff"), "edge": Color("#f4f6ff")}
	var key: String = "stat" if card["type"] == "stat" else str(card.get("spell_id", card["id"]))
	var e: Dictionary
	if ELEMENTS.has(key):
		e = ELEMENTS[key]
		return {"c1": Color(e["c1"]), "c2": Color(e["c2"]), "edge": Color(e["edge"])}
	var col: Color = visual["color"]
	return {"c1": col, "c2": col.darkened(0.4), "edge": col.lightened(0.2)}

static func rarity(card: Dictionary) -> Dictionary:
	var r: String = str(card.get("rarity", "common")).to_lower()
	var e: Dictionary = RARITY.get(r, RARITY["common"])
	return {"label": e["label"], "color": Color(e["color"])}
