class_name ProgressionConfig
extends Resource
## XP curve, level-up card pool and stat-boost sizes.

@export_group("XP curve")
@export var base_xp := 10.0            # xp for level 1 -> 2
@export var xp_per_level := 9.0       # linear growth per level
@export var xp_power := 1.2          # curve exponent on (level - 1)
## Late steepening: above `late_xp_start` each level costs an extra late_xp_coef * (level - late_xp_start) ^ late_xp_power.
## Levels up to late_xp_start are exactly the old curve (a skilled bot was level ~80 at 15:00; the target is ~45-60).
@export var late_xp_start := 8
@export var late_xp_coef := 30.0
@export var late_xp_power := 2.5
## Pacing pass 2026-12-18: the whole curve (early and late part) is multiplied by this. Tuned with `tools/bot_batch.py` so a skilled
## wizard's first fusion becomes available around 9:00-11:00 (it was about 5:00; level 50 at 8:00, everything maxed by 5:00).
@export var xp_scale := 1.0

@export_group("Cards")
@export var cards_offered := 3
@export var starting_spells: Array[SpellDef] = []
@export var spell_pool: Array[SpellDef] = []
@export var stat_cards: Array[StatCardDef] = []

@export_group("Fusions and evolutions")
## Not in the card pool: they are offered as FUSION / EVOLUTION cards when the ingredients are ready (see Sim.special_cards).
@export var fusion_pool: Array[SpellDef] = []
@export var evolution_pool: Array[SpellDef] = []
## (fusion_odds is gone: every level-up shows EVERY fusion the wizard qualifies for as an extra card beside the normal hand.)
@export var fusion_level := 8          # parents must be at this level (their max)
@export var evolve_tome_level := 5     # the tome must be at this level (its max)

## Auto-discovery (2026-12-19, docs/FUSION_MATRIX.md): every SpellDef in res://content/fusions/ and res://content/evolutions/ joins
## fusion_pool / evolution_pool, so adding a fusion is ONE new .tres (no shared list to edit). The pools listed in the .tres keep
## their order and come first; discovered ones follow, sorted by file name. Skipped: `enabled = false`, and recipes whose parents
## are not in spell_pool (the retired Wisp Familiar's Ember Sprites / Wisp Choir). Idempotent; Sim calls it once at load.
const FUSION_DIR := "res://content/fusions/"
const EVOLUTION_DIR := "res://content/evolutions/"
var _discovered := false

func discover() -> void:
	if _discovered:
		return
	_discovered = true
	if OS.get_cmdline_user_args().has("--no-discovery"):   # balance A/B runs: the game as it was before composed fusions
		return
	var bases := {}
	for d in spell_pool:
		bases[d.id] = true
	var have := {}
	for d in fusion_pool + evolution_pool:
		have[d.id] = true
	for dir in [FUSION_DIR, EVOLUTION_DIR]:
		var files: Array = []
		for f in ResourceLoader.list_directory(dir):
			var name := String(f).trim_suffix(".remap")
			if name.ends_with(".tres") or name.ends_with(".res"):
				files.append(name)
		files.sort()
		for f in files:
			var d := load(dir + f) as SpellDef
			if d == null or have.has(d.id) or not d.enabled:
				continue
			if dir == FUSION_DIR:
				if d.fusion_parents.size() != 2 or not bases.has(d.fusion_parents[0]) or not bases.has(d.fusion_parents[1]):
					continue
				fusion_pool.append(d)
			else:
				if not bases.has(d.evolves_from):
					continue
				evolution_pool.append(d)
			have[d.id] = true

@export_group("Build layer")
@export var spell_slots := 4           # spells a wizard can hold (the starting spell counts)
@export var tome_slots := 4            # distinct tomes (passives) a wizard can hold
@export var reroll_charges := 2        # per run
@export var skip_charges := 1
@export var banish_charges := 1
@export var skip_xp_refund := 0.0      # XP handed back for skipping a level-up
## Gold sink (2026-12-18): out of charges, a level-up can still reroll / banish for gold from the shared team gold. The price of each
## wizard's n-th purchase is base * (1 + growth) ^ n (rounded). 0 base turns it off.
@export var reroll_buy_cost := 40
@export var reroll_buy_growth := 0.3
@export var banish_buy_cost := 75
@export var banish_buy_growth := 0.35
## Level-ups gained while a magnet's gems are still flying in are held back until the last gem lands (or this many seconds pass),
## then they open back to back with an "N more" counter.
@export var levelup_hold_max_s := 6.0
## Co-op: the 2nd, 3rd ... screen of a burst of level-ups (the wizard already answered one in a row) times out after this many seconds
## (the first screen of a burst keeps the full pick timer), so one slow wizard cannot hold the team for N x 20 s.
@export var burst_pick_timeout_s := 8.0
## Luck (tome stat, 0.15 per level) acts like this many extra "minutes played" on the rarity roll per 1.0 luck.
@export var luck_minutes_per_point := 20.0

@export_group("Basic boosts (endless, slotless)")
## Fill a card slot of a level-up hand that no normal card could fill (everything maxed / banished). No slot, no level cap, common rarity only.
## Parallel arrays (ids match content/boost_defs.gd); amounts: max HP flat, armor flat, the rest fractions.
@export var boost_ids := PackedStringArray(["max_hp", "move_speed", "damage", "regen", "magnet", "armor"])
@export var boost_amounts := PackedFloat32Array([8.0, 0.02, 0.03, 0.001, 0.06, 0.25])

@export_group("Rarity (upgrade cards)")
## Parallel arrays, one entry per tier (ids match CardPalette.RARITY).
@export var rarity_ids := PackedStringArray(["common", "rare", "epic", "legendary"])
@export var rarity_weights := PackedFloat32Array([70.0, 22.0, 7.0, 1.0])
@export var rarity_stat_mult := PackedFloat32Array([1.0, 1.5, 2.0, 3.0])   # stat cards: x the stat's amount
@export var rarity_spell_levels := PackedInt32Array([1, 2, 3, 4])          # spell upgrade cards: levels gained (capped at max level)
## Luck: tier i's weight is scaled by 1 + luck_per_minute * minutes_played * i, so higher tiers
## get gradually likelier over the run (about 50/32/15/3 % by 20:00 with 0.05).
@export var luck_per_minute := 0.05

@export_group("End of run")
@export var gold_per_kill := 0.05    # meta gold = kills * this + level * gold_per_level + minutes survived * gold_per_minute (+ win bonus)
@export var gold_per_level := 3.0
@export var gold_per_minute := 45.0   # the main driver: survival time (about 900 for a full 20 minutes)
@export var gold_kill_cap := 600       # kills alone can pay at most this much (a very strong build must not skip the whole shop)
@export var gold_win_bonus := 1000

@export_group("Loot")
@export var gold_drop_chance := 0.10      # per normal kill: one coin (x1 value 75%, x3 value 25%)
@export var gold_big_chance := 0.25
@export var elite_gold_coins := 5         # elites always drop a pile
@export var elite_gold_value := 4
@export var pickup_drop_chance := 0.004   # per normal kill: food / magnet / bomb / freeze
@export var pickup_weights := PackedFloat32Array([40.0, 20.0, 20.0, 20.0])
@export var early_pickup_mult := 1.0       # pickup_drop_chance multiplier while the run is younger than early_pickup_minutes
@export var early_pickup_minutes := 8.0
## Hearts (food) are rolled like any power pickup, then kept with this chance (2026-12-18 playtest: too many hearts; 0.4 = 40% of the old rate).
## Magnet, bomb and freeze keep their own rates. Sources: ordinary kills, elite kills, champion altar drops.
@export var food_drop_scale := 0.4
@export var elite_pickup_chance := 0.5    # an elite also drops one of the four pickups this often (plus its chest)
## Loot and blocking pass (2026-12-18): one item is the norm, every extra item is rarer. `chest_counts[i]` items with weight
## `weights[i]` (percent at 0 Luck; the table is normalised). Elite chests (an elite kill) keep a higher floor than bought map chests.
## The champion (5), treasure goblin (3) and curse shrine (3) chests have a fixed size (Sim.CHAMPION_CHEST_ITEMS and friends).
@export var chest_counts := PackedInt32Array([1, 2, 3, 4])            # items in a chest
@export var chest_weights := PackedFloat32Array([75.8, 18.0, 5.0, 1.2])     # elite chest odds at 0 Luck (24% hold 2+ items)
@export var chest_map_weights := PackedFloat32Array([84.3, 12.0, 3.0, 0.7]) # bought map chest odds at 0 Luck (about 12 / 3 / 0.7 %)
## Luck makes the bigger chests likelier: weight_i x (1 + luck x scale_i). Luck 1.0 = a Lv 10 Gambler Die; a co-op team rolls with its best Luck.
@export var chest_luck_scale := PackedFloat32Array([0.0, 1.5, 2.5, 3.5])
## Gold a discarded chest item pays, by item tier (common, rare, epic, legendary; see Sim.chest_item_tier).
@export var chest_discard_gold := PackedInt32Array([12, 20, 32, 50])
@export var chest_gold_fallback := 40     # gold given in place of an upgrade when nothing can be upgraded
@export var map_chest_cost := 25
@export var map_chest_growth := 0.25      # each map chest opened makes the next one this much dearer
@export var map_chest_hold := 0.6         # seconds standing on a chest to buy it
@export var map_chest_restock_s := 45.0   # a bought chest stands again after this long, at the next (higher) price
@export var food_heal := 0.30             # fraction of max HP
@export var freeze_time := 4.0
@export var bomb_radius := 24.0           # "on screen"
@export var bomb_elite_damage := 300.0    # normal enemies die, elites take this, bosses are immune
## Co-op shared loot (2026-12-18): what one wizard triggers, every wizard receives (solo is unaffected). Each switch turns one source back into
## "belongs to whoever touches it". Gold has no switch: run gold was always one team counter (Sim.gold), so every coin already pays the whole team.
@export var coop_share_chests := true     # map / elite / champion / goblin / curse-shrine chests: every wizard gets their own reel and rolls
@export var coop_share_shrines := true    # a charged blessing shrine: every wizard picks a blessing (a curse shrine's chest follows coop_share_chests)
@export var coop_share_pickups := true    # a heart heals everyone, a bomb goes off around every wizard (magnet and freeze were already team-wide)

@export_group("Second wind")
@export var second_wind_hp := 0.5
@export var second_wind_invuln := 2.0
@export var second_wind_radius := 10.0
@export var second_wind_damage := 250.0
@export var second_wind_knockback := 30.0
@export var second_wind_stun := 1.5

@export_group("Gems")
@export var max_gems := 800
@export var gem_fly_speed := 11.55

## Rarity tier index for `u` in [0, 1) at `minutes` of run time. `luck` is the player's Luck stat: it adds
## luck_minutes_per_point "minutes" per point, so the Luck tome shifts the roll on top of the time-based drift.
func roll_rarity(u: float, minutes: float, luck := 0.0) -> int:
	var m := minutes + luck * luck_minutes_per_point
	var total := 0.0
	for i in rarity_weights.size():
		total += rarity_weights[i] * (1.0 + luck_per_minute * m * i)
	var roll := u * total
	for i in rarity_weights.size():
		roll -= rarity_weights[i] * (1.0 + luck_per_minute * m * i)
		if roll < 0.0:
			return i
	return 0

func xp_to_next(level: int) -> float:
	var xp := base_xp + xp_per_level * pow(level - 1, xp_power)
	if level > late_xp_start:
		xp += late_xp_coef * pow(level - late_xp_start, late_xp_power)
	return maxf(1.0, roundf(xp * xp_scale))

## Meta gold of a run, split into its parts (what the end screen lists): kills, level, time survived, win bonus.
func gold_parts(kills: int, level: int, seconds: float = 0.0, won: bool = false) -> Dictionary:
	return {"kills": mini(int(kills * gold_per_kill), gold_kill_cap), "level": int(level * gold_per_level), "time": int(seconds / 60.0 * gold_per_minute),
		"win": gold_win_bonus if won else 0}

func gold_for(kills: int, level: int, seconds: float = 0.0, won: bool = false) -> int:
	var p := gold_parts(kills, level, seconds, won)
	return int(p["kills"]) + int(p["level"]) + int(p["time"]) + int(p["win"])
