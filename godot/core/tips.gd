class_name Tips
extends RefCounted
## First-run tip cards: the tip table, the "seen" flags and the on/off switch. State lives in GameSettings
## (settings.cfg, section [tips]); the card itself is scenes/ui/tip_card.gd and the triggers are scenes/ui/tip_director.gd.
## Wording follows the input device (keyboard / pad / touch); a tip is shown once, ever (until "Reset tips").

## id -> {icon: assets/icons/<icon>.png, kb / pad / touch: text (pad and touch fall back to kb)}
const DEFS := {
	"move": {"icon": "swift_boots", "kb": "Move with WASD. Your spells fire on their own.",
		"pad": "Move with the left stick. Your spells fire on their own.", "touch": "Drag the left side of the screen to move. Your spells fire on their own."},
	"claim": {"icon": "hourglass", "kb": "Don't stand still. Staying in one spot calls down a strike.", "pad": "Don't stand still. Staying in one spot calls down a strike.",
		"touch": "Don't stand still. Staying in one spot calls down a strike."},
	"gems": {"icon": "tome_xp", "kb": "Pick up the blue gems. A full XP bar means a level-up: choose a spell or upgrade.",
		"pad": "Pick up the blue gems. A full XP bar means a level-up: choose with the D-pad and press A."},
	"chest": {"icon": "gem_magnet", "kb": "Stand on a chest to buy it with run gold. Prices rise with each one.",
		"pad": "Stand on a chest to buy it with run gold. Prices rise with each one. A collects a card, Y takes them all."},
	"shrine": {"icon": "heart", "kb": "Stand inside a shrine until it fills to pick a permanent buff."},
	"curse_shrine": {"icon": "tome_curse", "kb": "A cursed shrine pays out now, but enemies get tougher for the rest of the run."},
	"objective": {"icon": "tome_area", "kb": "Something is stirring. Look for a glowing ring in a clearing, then finish its task for a spell augment."},
	"fuse": {"icon": "fusion_arc_bolt", "kb": "Two max-level spells can fuse into one stronger spell."},
	"fuse_offer": {"icon": "fusion_arc_bolt", "kb": "A fusion card merges two max-level spells into one. The two spells are used up."},
	"evolve": {"icon": "evo_cataclysm", "kb": "A max-level spell can evolve into something bigger."},
	"pick": {"icon": "magic_bolt", "kb": "Reroll swaps the cards, Skip takes bonus XP, Banish removes a card for the run.",
		"pad": "X rerolls the cards, Y skips for bonus XP, the right bumper banishes the highlighted card for the run.", "touch": "Reroll swaps the cards, Skip takes bonus XP, Banish removes a card for the run."},
	"stats": {"icon": "tome_damage", "kb": "Hold Tab to see damage per spell. Tap it twice to pin the panel.",
		"pad": "Hold Back (the small left button) to see damage per spell. Tap it twice to pin the panel.", "touch": "Tap your spell icons at the top left to pin the stats panel."},
	"revive": {"icon": "heart", "kb": "A teammate fell. Stand in their glowing circle to bring them back; more helpers fill it faster. Each fall costs a shared life: mind the heart counter."},
	"shop": {"icon": "tome_luck", "kb": "Your run gold is banked. Spend it in the SHOP."},
}

## Display order (and queue priority) of tips that are waiting at the same time: lower index first.
const ORDER := ["move", "claim", "pick", "revive", "gems", "chest", "shrine", "curse_shrine", "objective", "fuse", "fuse_offer", "evolve", "stats", "shop"]

static func enabled() -> bool:
	return GameSettings.tips_enabled

static func seen(id: String) -> bool:
	return GameSettings.tips_seen.has(id)

static func mark(id: String) -> void:
	if not GameSettings.tips_seen.has(id):
		GameSettings.tips_seen.append(id)
		if not Meta.suppressed:   # a dev / test run remembers nothing on disk (`--tips` forces the cards on for screenshots)
			GameSettings.save_settings()

static func reset() -> void:
	GameSettings.tips_seen = []
	GameSettings.save_settings()

## The text of tip `id` for the current input device.
static func text_for(id: String) -> String:
	var d: Dictionary = DEFS.get(id, {})
	if TouchMode.enabled():
		return str(d.get("touch", d.get("kb", "")))
	if Pad.active:
		return str(d.get("pad", d.get("kb", "")))
	return str(d.get("kb", ""))

