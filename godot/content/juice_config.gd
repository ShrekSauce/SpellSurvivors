class_name JuiceConfig
extends Resource
## Presentation tuning for the camera shake (HUD and co-op pass, 2026-12-18). The user got nauseous from the old shake: the default
## is half of what it was, the Settings slider runs 0..100% of the OLD full strength, and stacked sources can never exceed the cap.

## Default of the Settings slider (0..1 of the old full shake). Saves that had the old on / off toggle: on -> this, off -> 0.
@export var shake_default := 0.5
## The most trauma (0..1, the shake is trauma squared) all sources together can ever add up to, however many stack
## (landing slams of a whole co-op team, a bomb, a boss phase, a fusion on the same frame).
@export var shake_trauma_cap := 0.75
@export var shake_offset := Vector2(0.55, 0.4)   # camera shift (world units) at full strength and full trauma
@export var shake_roll := 0.025                   # peak roll (radians) at full strength and full trauma
@export var shake_decay := 1.7                    # trauma lost per second
