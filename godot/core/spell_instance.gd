class_name SpellInstance
extends RefCounted
## One spell owned by one player: the def, its level and its runtime state.

var def: SpellDef
var level := 1
var cd_left := 0.0
var angle := 0.0       # orbit: rotation of shard 0
var prev_angle := 0.0  # for render interpolation
var aux := 0.0         # ability timer (fused / evolved spells: next extra effect)
var aux2 := 0			   # ability counter (volleys, casts)
var anchor := Vector2.INF          # Trail: where the last patch was dropped (INF = standing still)
var items: Array = []              # runtime objects of continuous spells (Trail patches): host sim only, never networked
var augments: Array[String] = []   # up to Augments.MAX_PER_SPELL augment ids (phase 5)

func _init(p_def: SpellDef) -> void:
	def = p_def
	cd_left = 0.5 # short delay before the first cast
