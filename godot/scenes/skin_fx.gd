class_name SkinFx
extends RefCounted
## Small runtime effects of a few skins, on top of the baked skin scenes (models/skin_*.tscn). Presentation only.
## A skin's FX are constant spins of named parts, handed to its WizardAnim (`anim.spins`: part -> radians per second
## about the part's own Y axis; WizardAnim adds them to the pose every frame, so they ride along with the lean and hop).
## Call `SkinFx.setup(anim, skin_id)` after creating the WizardAnim of a model; unknown / default skins clear the spins.

## Clockmaker: the pocket watch is built around the wizard's centre (its node origin is on the body axis), so turning
## it about Y makes it orbit her.
const SPINS := {
	"orbit_clockmaker": {"Watch": 0.9},
}

static func setup(anim: WizardAnim, skin_id: String) -> void:
	if anim != null:
		anim.spins = (SPINS.get(skin_id, {}) as Dictionary).duplicate()
