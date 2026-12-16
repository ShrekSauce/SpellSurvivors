class_name WizardDef
extends Resource
## Data for one playable wizard: identity, presentation and what it starts with.
## Network-ready: only the `id` string travels in a player's join data; every peer resolves it here.

const DEFAULT_ID := "orbit"
const FALLBACK_SPELL := "bolt"   # used when starting_spell_id names an unknown spell
## Select-screen order (also the 1-6 keyboard shortcuts).
const PATHS: Array[String] = [
	"res://content/wizards/orbit.tres",
	"res://content/wizards/kiln.tres",
	"res://content/wizards/rime.tres",
	"res://content/wizards/clover.tres",
	"res://content/wizards/volt.tres",
	"res://content/wizards/dusk.tres",
]

@export var id := "orbit"
@export var display_name := "Orbit"
@export var element := "ARCANE"             # tag shown on the select card
@export var accent_color := Color("#53ecff") # element colour: card glow + tag
@export var model_scene: PackedScene         # res://models/wizard_*.tscn (feet at origin, faces -Z)
@export var starting_spell_id := "bolt"      # SpellDef id; falls back to FALLBACK_SPELL when missing
@export var passive_id := ""                 # see SpellSystem / Sim.add_player for the implemented ones
@export var passive_text := ""               # "+1 bolt projectile"
@export_multiline var description := ""
@export var spell_label := ""                # e.g. "Magic Bolt" (shown on the card even if the spell isn't built yet)

static var _cache: Array[WizardDef] = []

static func all() -> Array[WizardDef]:
	if _cache.is_empty():
		for p in PATHS:
			_cache.append(load(p) as WizardDef)
	return _cache

## Resolves an id to its def; unknown ids give the default wizard (never null).
static func by_id(wizard_id: String) -> WizardDef:
	for w in all():
		if w.id == wizard_id:
			return w
	return all()[0]

static func has_id(wizard_id: String) -> bool:
	for w in all():
		if w.id == wizard_id:
			return true
	return false
