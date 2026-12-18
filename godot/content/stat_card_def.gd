class_name StatCardDef
extends Resource
## A tome (passive) level-up card. `id` selects the effect in Sim.apply_card. Tomes take one of the 4 tome
## slots and level 1..max_level (each pick = one level; rarity multiplies the amount). Tomes go to Lv 10 (Dash / Blink stay at 5).

@export var id := "move_speed"          # see Sim.apply_card for every id
@export var display_name := "Stat"
@export var amount := 0.1               # fractional boost, or flat for max_hp / armor
@export var desc_format := "+%d%% move speed"
@export var display_scale := 100.0      # amount * this is shown in desc_format
@export var max_level := 10
@export var color := Color.WHITE
@export var icon: Texture2D             # real art; falls back to icon_shape
@export var icon_shape := "boots"       # placeholder glyph, see IconView
## Second number of a two-part tome (crit: chance is `amount`, crit damage is `amount2`). 0 = unused.
@export var amount2 := 0.0
@export var display_scale2 := 100.0
## Step tomes (projectiles): the integer bonus only grows on these levels; other levels give `amount`.
@export var step_levels := PackedInt32Array()
@export var step_desc := "+1 projectile on every spell"

## Rarer offers: relative chance of being drawn into a hand (1 = like every other card). Dash and Blink use 0.5.
@export var offer_weight := 1.0
## "" = the card rolls its rarity like every tome (the rarity multiplies `amount`). Otherwise the card is always this rarity
## and the multiplier is 1 (ability tomes: the card colour says "rare", the levels carry the progression).
@export var fixed_rarity := ""
## A tome that cannot be held together with this one (Dash <-> Blink): once owned, the other is never offered.
@export var excludes := ""
## Per-level card text for tomes whose levels change several numbers (index = level - 1); empty = `desc_format`.
@export var level_descs := PackedStringArray()

## Card text; `mult` is the rarity multiplier on the amount, `level` the level this pick reaches.
func describe(mult := 1.0, level := 1) -> String:
	if level >= 1 and level <= level_descs.size():
		return level_descs[level - 1]
	if not step_levels.is_empty() and step_levels.has(level):
		return step_desc
	if amount2 != 0.0:
		return fill(desc_format, [amount * mult * display_scale, amount2 * mult * display_scale2])
	return fill(desc_format, [amount * mult * display_scale])

## A card number: whole numbers stay whole, small ones keep one or two decimals ("6.5", "0.65"), never trailing zeros.
static func num(v: float) -> String:
	if absf(v - roundf(v)) < 0.05:
		return str(roundi(v))
	var s := ("%.2f" % v) if absf(v) < 1.0 else ("%.1f" % v)
	while s.ends_with("0"):
		s = s.substr(0, s.length() - 1)
	return s.trim_suffix(".")

## `fmt` with its %d fields filled in order by `vals` (through num(), so 6.5 shows as 6.5 and not 6).
static func fill(fmt: String, vals: Array) -> String:
	var out := ""
	var k := 0
	var i := 0
	while i < fmt.length():
		if fmt[i] == "%" and i + 1 < fmt.length() and fmt[i + 1] == "d":
			out += num(vals[mini(k, vals.size() - 1)])
			k += 1
			i += 2
		elif fmt[i] == "%" and i + 1 < fmt.length() and fmt[i + 1] == "%":
			out += "%"
			i += 2
		else:
			out += fmt[i]
			i += 1
	return out

## Integer bonus of a step tome at `level` (how many step levels are <= level).
func steps_at(level: int) -> int:
	var n := 0
	for s in step_levels:
		if s <= level:
			n += 1
	return n
