class_name ChestPanel
extends CanvasLayer
## The chest reveal. Shown while the sim is paused on a chest (Sim.chest_opened): the rewards (already applied by the sim)
## pop in as cards in the level-up card style, with a TAKE button. A click, Enter, Space or the button closes it via
## Sim.close_chest. Chest cards: 1-5 items (one is the norm, see ProgressionConfig.chest_weights); gold shows as a coin card.
## Loot and blocking pass (2026-12-18): every card has a REROLL and a DISCARD button (Sim.chest_reroll / chest_discard: the sim takes the item
## back and replays the rest of the chest, this panel only shows it), and TAKE ALL can never be lost: pressed while the reels spin, during the
## reveal or while a reroll is running it is remembered and carried out the moment the cards can be taken.
## Before the cards, slot reels (LootReel) spin and land on the sim's already decided items (pure presentation,
## nothing is rolled from the sim): rarer loot spins longer, with a near-miss tease and a bigger fanfare. A tap / click /
## Enter / Space / E skips to the result. Bots, headless runs and a chest that is already closed skip the reels.
## Dev flags: --reel-force=0..3 (fake the tier), --reel-shots=<res path prefix> (screenshots through the animation, then quit).

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const GOLD := Color("#ffd23f")
const INPUT_GRACE_MS := 450
const SCALE_FOR := {1: 0.94, 2: 0.94, 3: 0.88, 4: 0.8, 5: 0.7}
const ACTION_H := 46.0                     # the REROLL / DISCARD buttons under each card
const ROLL_WAIT_S := 3.0                   # a reroll the host has not answered after this long is given up (the card comes back)
const MULTI_TITLES := ["", "", "DOUBLE TREASURE", "TRIPLE TREASURE", "QUADRUPLE TREASURE", "JACKPOT"]

enum Phase { NONE, REEL, LAND, RESULT }
## Spin time of the first reel by tier (common, rare, epic, legendary), the extra delay per further reel, the extra crawl of the last reel.
const SPIN_BASE := [1.3, 1.6, 1.9, 2.2]
const SPIN_STAGGER := 0.22
const ANTICIPATE := [0.0, 0.3, 0.5, 0.8]
const LAND_HOLD := [0.6, 0.8, 1.0, 1.3]   # how long the landed reels stay before the cards appear
const AUTO_TAKE_S := 14.0                  # the cards take themselves after this long without a click (every reroll / discard restarts it)
const SKIP_GRACE_MS := 250
const TIER_TITLES := ["TREASURE", "RARE FIND", "EPIC FIND", "LEGENDARY FIND"]
const REEL_W := {1: 240.0, 2: 230.0, 3: 220.0, 4: 200.0, 5: 186.0}
const REEL_GAP := {1: 0.0, 2: 44.0, 3: 30.0, 4: 22.0, 5: 16.0}
## Dev / tests: play the reels even without a window (headless runs normally skip them).
static var dev_reels := false

var _root: Control
var _stage: Control
var _title: Label
var _subtitle: HintLine
var _hint: HintLine
var _row: Control
var _take: LiftButton
var _player_id := 0
var _shown_at := 0
var _cards: Array[Control] = []
var _entries: Array = []          # result cards still to collect: {ctrl, item, idx, taken}
var _flying := 0                  # collect animations in flight
var _close_sent := false
var _last_click_ms := 0
var _hl = null                    # highlighted entry (A / D / hover), Space collects it
var _hl_mouse := false            # the highlight comes from the mouse resting on a card (it goes when the mouse leaves)
var _want_all := false            # TAKE ALL was asked for before it could run: done as soon as the cards are takeable
var _sc := 1.0                    # card scale of this chest's result view
var _gap := 24.0                  # gap between result cards
var collected_log: Array = []     # uids of the cards that reached the HUD in this chest (tests read it)
var _taken_uids := {}             # uid -> true for the cards already collected (a chest change must not bring them back)
var _serial := 0                  # bumps on every _show / teardown: timers and tweens of an earlier chest check it and do nothing
var _dim: ColorRect

var _phase := Phase.NONE
var _items: Array = []
var _source := ""
var _tier := 0
var _reels: Array[LootReel] = []
var _reel_row: Control
var _fx: LootFx
var _fx_back: LootFx
var _phase_ms := 0
var _landed_n := 0
var _land_t := 0.0
var _result_t := 0.0
var _shake := 0.0
var _force_tier := -1
var _shots_prefix := ""
var _rng := RandomNumberGenerator.new()   # presentation only: filler icons and particles never touch the sim's streams

func _ready() -> void:
	layer = 10
	visible = false
	set_process(false)
	_rng.randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--reel-force="):
			_force_tier = clampi(int(a.substr(13)), 0, 3)
		elif a.begins_with("--reel-shots="):
			_shots_prefix = a.substr(13)
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	_dim = dim
	dim.color = Color(10 / 255.0, 12 / 255.0, 30 / 255.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_bg_input)
	_root.add_child(dim)

	_fx_back = LootFx.new()   # light rays behind everything
	_root.add_child(_fx_back)
	# everything that shakes lives in the stage (the dim stays put, so no edges show)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_stage)

	_title = Label.new()
	_title.text = "TREASURE"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.anchor_right = 1.0
	_title.anchor_top = 0.04
	_title.anchor_bottom = 0.04
	_title.grow_vertical = Control.GROW_DIRECTION_END
	_title.add_theme_font_size_override("font_size", 64)
	_title.add_theme_color_override("font_color", GOLD)
	_title.add_theme_color_override("font_shadow_color", NAVY)
	_title.add_theme_constant_override("shadow_offset_y", 5)
	_title.add_theme_color_override("font_outline_color", Color(1.0, 0.82, 0.25, 0.25))
	_title.add_theme_constant_override("outline_size", 16)
	_title.resized.connect(func(): _title.pivot_offset = _title.size / 2.0)
	_stage.add_child(_title)

	_subtitle = HintLine.new().setup("", "", "", 22)   # text plus (on a pad) button glyphs, follows the device in use
	_subtitle.anchor_right = 1.0
	_subtitle.anchor_top = 0.155
	_subtitle.anchor_bottom = 0.155
	_stage.add_child(_subtitle)

	_reel_row = Control.new()
	_reel_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_reel_row)

	_row = Control.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.anchor_right = 1.0
	_row.anchor_top = 0.235
	_row.anchor_bottom = 0.235
	_stage.add_child(_row)

	_hint = HintLine.new().setup("Click or press Space to skip", "Press {A} to skip", "Tap to skip", 24 if TouchMode.enabled() else 20)
	_hint.color = Color(1, 1, 1, 0.75)
	_hint.anchor_right = 1.0
	_hint.anchor_top = 0.93
	_hint.anchor_bottom = 0.93
	_stage.add_child(_hint)

	_fx = LootFx.new()
	_stage.add_child(_fx)

	_take = LiftButton.new().setup("TAKE ALL", "ChunkyButton", Vector2(200, 52), 22)   # secondary: the cards are collected one by one
	_take.anchor_left = 0.5
	_take.anchor_right = 0.5
	_take.anchor_top = 0.975
	_take.anchor_bottom = 0.975
	_take.offset_left = -100
	_take.offset_right = 100
	_take.offset_top = -52
	_take.offset_bottom = 0
	_take.pressed.connect(_do_take)
	_take.modulate.a = 0.9
	_stage.add_child(_take)

	Sim.chest_opened.connect(_on_chest_opened)
	Sim.chest_changed.connect(_on_chest_changed)
	Sim.levelups_cleared.connect(_on_cleared)
	Sim.level_up.connect(func(p, _l, _c): if p == Sim.local_player_id: _hide_now.call_deferred())   # a queued level-up took over the pause
	Sim.pick_offered.connect(func(p, _k, _c): if p == Sim.local_player_id: _hide_now.call_deferred())
	Sim.pending_changed.connect(_on_cleared)   # co-op: our chest closed while teammates still choose
	if not Sim.current_chest(Sim.local_player_id).is_empty():
		var c := Sim.current_chest(Sim.local_player_id)
		_show(c["player_id"], c["items"], c["source"])

func _exit_tree() -> void:
	if Sim.chest_opened.is_connected(_on_chest_opened):
		Sim.chest_opened.disconnect(_on_chest_opened)
	if Sim.chest_changed.is_connected(_on_chest_changed):
		Sim.chest_changed.disconnect(_on_chest_changed)
	if Sim.levelups_cleared.is_connected(_on_cleared):
		Sim.levelups_cleared.disconnect(_on_cleared)
	if Sim.pending_changed.is_connected(_on_cleared):
		Sim.pending_changed.disconnect(_on_cleared)

func _on_chest_opened(pid: int, items: Array, source: String) -> void:
	if pid == Sim.local_player_id:
		_show.call_deferred(pid, items, source)

func _on_cleared() -> void:
	if visible and Sim.current_chest(Sim.local_player_id).is_empty():
		_hide.call_deferred()

func _hide_now() -> void:
	_teardown()

func _hide() -> void:
	if not Sim.current_chest(Sim.local_player_id).is_empty():
		return
	# closed from outside (auto timer of a co-op pick, a resume): whatever is left collects itself, quickly. A chest closed while its reels still
	# spin shows its cards for a moment first: the items were already granted, the player should still see what they got.
	var fx := dev_reels or not PickFx.skip()
	if (_phase == Phase.REEL or _phase == Phase.LAND) and fx:
		_close_sent = true
		_reveal(false)
		_shown_at = 0
		_collect_all(true)
		return
	if _phase == Phase.RESULT and not _entries.is_empty() and fx:
		_close_sent = true
		_collect_all(true)
		return
	if _phase == Phase.RESULT and _flying > 0:
		return   # the last cards are still flying; _flight_done tears down
	_teardown()

func _teardown() -> void:
	_serial += 1
	visible = false
	_want_all = false
	_phase = Phase.NONE
	_entries.clear()
	_flying = 0
	_hl = null
	_dim.color.a = 0.62
	_clear_reels()
	_fx.clear()
	_fx_back.clear()
	_stage.position = Vector2.ZERO
	for c in _cards:
		c.queue_free()
	_cards.clear()
	set_process(false)

func _clear_reels() -> void:
	for c in _reel_row.get_children():
		c.queue_free()
	_reels.clear()

## Bots and headless runs close the chest straight away: no reels, no animation.
func _instant() -> bool:
	if DisplayServer.get_name() == "headless" and not dev_reels:
		return true
	for a in OS.get_cmdline_user_args():
		if a == "--bot" or a.begins_with("--bot=") or a.begins_with("--bot-") or a == "--autopick" or a == "--autopick-owned" \
				or a == "--netbot" or a.begins_with("--netbot"):
			return true
	return false

func _show(player_id: int, items: Array, source: String) -> void:
	_player_id = player_id
	_items = items
	_source = source
	_clear_reels()
	for c in _cards:
		c.queue_free()
	_cards.clear()
	_fx.clear()
	_entries.clear()
	_flying = 0
	_close_sent = false
	_want_all = false
	_serial += 1
	_taken_uids.clear()
	collected_log.clear()
	_hl = null
	_hl_mouse = false
	_dim.color.a = 0.62
	_fx_back.clear()
	var n := items.size()
	_subtitle.set_texts("%s  ·  %s" % ["Gold chest" if source == "map" else "Elite chest", "%d upgrade%s" % [n, "" if n == 1 else "s"]])
	_tier = _force_tier if _force_tier >= 0 else chest_tier(items)
	_title.text = "TREASURE"
	_title.add_theme_color_override("font_color", GOLD)
	_title.scale = Vector2.ONE
	KbdNav.arm()   # a held Space / Enter must be released and pressed again before it skips or takes
	visible = true
	if Sim.current_chest(player_id).is_empty() and _shots_prefix == "":
		visible = false   # already closed again (bot, other peer): nothing to show
		return
	if _instant() or not REEL_W.has(n):
		_reveal(false)
		return
	_start_reels()
	if _shots_prefix != "":
		_dev_shots()

# ---------------------------------------------------------------------------------------------------------------------
# Tier / filler pool (presentation only)

## 0 common, 1 rare, 2 epic (fusion), 3 legendary (evolution). A 5-item chest is at least rare. Gold, tomes and
## ordinary spell levels are common; a spell level that maxes the spell is rare.
static func item_tier(it: Dictionary) -> int:
	return Sim.chest_item_tier(it)

## The chest's tier: its best item, and a big haul is never plain (3 or more items: at least rare, 5: at least epic).
static func chest_tier(items: Array) -> int:
	var t := 0
	for it in items:
		t = maxi(t, item_tier(it))
	if items.size() >= 3:
		t = maxi(t, 1)
	if items.size() >= 5:
		t = maxi(t, 2)
	return t

## Cell specs from the real loot pool: every spell / fusion / evolution / tome of the game, plus coins.
func _filler_pool() -> Array:
	var out: Array = []
	var pr = Sim.PROGRESSION
	for d in pr.spell_pool:
		out.append(_spec({"type": "spell_new", "id": d.id}))
	for d in pr.fusion_pool:
		out.append(_spec({"type": "fusion", "id": d.id}))
	for d in pr.evolution_pool:
		out.append(_spec({"type": "evolution", "id": d.id}))
	for d in pr.stat_cards:
		out.append(_spec({"type": "stat", "id": d.id}))
	return out

func _spec(card: Dictionary) -> Dictionary:
	var vis: Dictionary = Sim.card_visual(card)
	return {"card": card, "visual": vis, "gold": false}

func _gold_spec() -> Dictionary:
	return {"card": {"type": "gold", "id": "gold"}, "visual": {"shape": "coin", "color": GOLD, "texture": null}, "gold": true}

func _prize_spec(it: Dictionary) -> Dictionary:
	if it["type"] == "gold":
		return _gold_spec()
	return _spec(it)

# ---------------------------------------------------------------------------------------------------------------------
# Reels

func _start_reels() -> void:
	_phase = Phase.REEL
	_phase_ms = Time.get_ticks_msec()
	_landed_n = 0
	_land_t = 0.0
	_shown_at = Time.get_ticks_msec() + 100000
	_take.visible = false
	_hint.visible = true
	_row.visible = false
	_reel_row.visible = true
	_reel_row.modulate.a = 1.0
	var n := _items.size()
	var w: float = REEL_W[n]
	var gap: float = REEL_GAP[n]
	var wsz := LootReel.window_size(w)
	var total := n * w + (n - 1) * gap
	var x0 := (1280.0 - total) / 2.0
	var top := maxf(150.0, 372.0 - (wsz.y + 56.0) / 2.0)
	var pool := _filler_pool()
	var rare_pool := pool.filter(func(s): return s["card"]["type"] in ["fusion", "evolution"])
	for i in n:
		var it: Dictionary = _items[i]
		var steps := 12 + 5 * _tier + 2 * i
		var specs: Array = []
		var last_id := ""
		for j in steps:
			var s: Dictionary = _gold_spec() if _rng.randf() < 0.1 else pool[_rng.randi_range(0, pool.size() - 1)]
			var sid: String = str(s["card"]["id"])
			if sid == last_id:
				s = pool[(pool.find(s) + 1) % pool.size()] if not s["gold"] else pool[0]
				sid = str(s["card"]["id"])
			last_id = sid
			specs.append(s)
		# near-miss tease: the cell that slides away just before the prize looks precious, so does the one above it
		if _tier >= 1 and not rare_pool.is_empty():
			specs[steps - 1] = rare_pool[_rng.randi_range(0, rare_pool.size() - 1)]
		specs.append(_prize_spec(it))
		var above: Dictionary = rare_pool[_rng.randi_range(0, rare_pool.size() - 1)] if (_tier >= 2 and not rare_pool.is_empty()) \
			else pool[_rng.randi_range(0, pool.size() - 1)]
		var last := i == n - 1
		var r := LootReel.new().setup(w, it, _tier if (last and _tier >= 1) else (_force_tier if _force_tier >= 0 else item_tier(it)), specs, above)
		r.position = Vector2(x0 + i * (w + gap), top)
		r.spin_time = SPIN_BASE[_tier] + 0.12 * i
		r.ease_pow = 2.3
		if last and _tier >= 1:
			r.anticipate = true
			r.spin_time += ANTICIPATE[_tier]
			r.ease_pow = 3.3
		r.landed.connect(_on_reel_landed)
		r.ticked.connect(_on_reel_tick)
		_reel_row.add_child(r)
		_reels.append(r)
		r.start(0.15 + i * SPIN_STAGGER)
	_fx_back.rays_center = Vector2(640.0, top + wsz.y / 2.0)
	set_process(true)
	_title.scale = Vector2.ONE * 0.5
	create_tween().tween_property(_title, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_reel_tick(_reel: LootReel, speed: float) -> void:
	Audio.reel_tick(speed)

func _reel_center(r: LootReel) -> Vector2:
	return r.position + r.size / 2.0

func _on_reel_landed(r: LootReel) -> void:
	_landed_n += 1
	var tier_r := r.tier
	var col: Color = LootReel.TIER_COLORS[tier_r]
	var c := _reel_center(r)
	var strong := _tier >= 2
	Audio.reel_stop(tier_r)
	_fx.ring(c, col, 150.0 + 60.0 * tier_r)
	_fx.burst(c, col, 18 + 10 * tier_r, 330.0 + 70.0 * tier_r)
	_add_shake(4.0 + 2.0 * tier_r)
	if r.item["type"] == "gold":
		_fx.coins(c.x - 220.0, c.x + 220.0, 26)
	# name + level under the window
	var l := Label.new()
	var it: Dictionary = r.item
	if it["type"] == "gold":
		l.text = "+%d GOLD" % int(it["amount"])
	elif it["type"] in ["fusion", "evolution"] or it["type"] == "stat":
		l.text = str(it["name"])
	else:
		l.text = "%s  Lv %d" % [it["name"], int(it["level"])]
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(r.size.x + 20.0, 0.0)
	l.size = Vector2(r.size.x + 20.0, 48.0)
	l.position = Vector2(r.position.x - 10.0, r.position.y + r.size.y + 8.0)
	l.add_theme_font_size_override("font_size", 20 if _items.size() >= 5 else 24)
	l.add_theme_color_override("font_color", GOLD if it["type"] == "gold" else Color.WHITE)
	l.add_theme_color_override("font_outline_color", NAVY)
	l.add_theme_constant_override("outline_size", 7)
	l.modulate.a = 0.0
	l.scale = Vector2.ONE * 0.8
	l.pivot_offset = Vector2(l.size.x / 2.0, 0.0)
	_reel_row.add_child(l)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "modulate:a", 1.0, 0.15)
	tw.tween_property(l, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _landed_n >= _reels.size():
		_all_landed(strong)

func _all_landed(strong: bool) -> void:
	_phase = Phase.LAND
	_phase_ms = Time.get_ticks_msec()
	_land_t = 0.0
	_hint.visible = false
	var n := _items.size()
	var col: Color = LootReel.TIER_COLORS[_tier]
	var mid := Vector2(640.0, 360.0)
	_title.text = MULTI_TITLES[mini(n, MULTI_TITLES.size() - 1)] if n >= 2 else TIER_TITLES[_tier]
	Audio.reel_fanfare(_tier)
	if n >= 2:
		Audio.chest_multi(n)   # a haul of several items is an event of its own: a rising run of chimes under the fanfare
	_title.add_theme_color_override("font_color", col)
	_title.scale = Vector2.ONE * 0.6
	create_tween().tween_property(_title, "scale", Vector2.ONE * (1.0 + 0.08 * _tier + 0.05 * maxi(n - 1, 0)), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _tier >= 1 or n >= 2:
		_fx.ring(mid, col, 420.0 + 40.0 * maxi(n - 1, 0), 0.7)
		_fx.burst(mid, col, 30 + 16 * _tier + 14 * maxi(n - 1, 0), 520.0, _tier >= 3)
		_add_shake(8.0 + 4.0 * _tier + 2.5 * maxi(n - 1, 0))
	if n >= 2:   # extra rings, one per further item, staggered
		for k in n - 1:
			get_tree().create_timer(0.12 * (k + 1)).timeout.connect(func(): if _phase == Phase.LAND: _fx.ring(mid, col.lerp(Color.WHITE, 0.35), 300.0 + 90.0 * k, 0.6))
	if strong or n >= 3:
		_fx_back.set_rays(true, col)
		_fx.burst(Vector2(340.0, 300.0), col, 24, 380.0, _tier >= 3)
		_fx.burst(Vector2(940.0, 300.0), col, 24, 380.0, _tier >= 3)
	if _tier >= 3 or n >= 4:
		_fx.coins(240.0, 1040.0, 18)
		Audio.coin_shower()
	for it in _items:
		if it["type"] == "gold" and _tier < 3:
			_fx.coins(240.0, 1040.0, 22)
			Audio.coin_shower()
			break

func _add_shake(px: float) -> void:
	if GameSettings.shake_strength > 0.0:
		_shake = maxf(_shake, px * GameSettings.shake_strength)

func _process(delta: float) -> void:
	if _shake > 0.05:
		_stage.position = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _shake
		_shake = move_toward(_shake, 0.0, delta * 38.0 + _shake * delta * 6.0)
	else:
		_shake = 0.0
		_stage.position = Vector2.ZERO
	match _phase:
		Phase.LAND:
			_land_t += delta
			if _land_t >= LAND_HOLD[_tier]:
				_reveal(true)
		Phase.RESULT:
			_result_t += delta
			_tick_busy()
			if _result_t >= AUTO_TAKE_S and not _entries.is_empty() and not _want_all:
				_shown_at = 0
				_do_take()
			elif _want_all:
				_try_take_all()

## Skips whatever is running to the next stage.
func _advance() -> void:
	match _phase:
		Phase.REEL:
			var k := 0
			for r in _reels:
				if not r.is_done():
					r.skip(0.05 * k)
					k += 1
		Phase.LAND:
			_reveal(true)

func _reveal(from_reels: bool) -> void:
	_phase = Phase.RESULT
	_phase_ms = Time.get_ticks_msec()
	_result_t = 0.0
	_hint.visible = false
	_row.visible = true
	_take.visible = true
	if from_reels:
		var rr := _reel_row
		var tw := create_tween()
		tw.tween_property(rr, "modulate:a", 0.0, 0.18)
		tw.tween_callback(func(): if _phase == Phase.RESULT: rr.visible = false)
	else:
		_reel_row.visible = false
	_fx_back.set_rays(false)
	var items := _items
	var n := items.size()
	var sc: float = SCALE_FOR.get(n, 0.7)
	_sc = sc
	_gap = 14.0 if n >= 5 else 24.0
	for c in _cards:
		c.queue_free()
	_cards.clear()
	_entries.clear()
	for i in n:
		var e := _make_entry(items[i], sc, 0.15 + i * 0.12)
		e["ctrl"].position = Vector2(_slot_x(i, n, sc), 0)
		_row.add_child(e["ctrl"])
		_cards.append(e["ctrl"])
		_entries.append(e)
		_add_click_catcher(e)
		_add_actions(e)
	_layout_actions()
	_title.text = "COLLECT YOUR LOOT"
	_title.add_theme_color_override("font_color", LootReel.TIER_COLORS[_tier] if _tier > 0 else GOLD)
	_take.button.text = "TAKE ALL" if n > 1 else "TAKE"
	_update_header()
	_shown_at = Time.get_ticks_msec()
	if not from_reels:
		_title.scale = Vector2.ONE * 0.5
		create_tween().tween_property(_title, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	set_process(true)
	_hl = null
	_hl_mouse = false

func _make_entry(item: Dictionary, sc: float, pop_delay: float) -> Dictionary:
	return {"ctrl": _card_for(item, sc, pop_delay), "item": item, "uid": int(item.get("uid", 0)), "taken": false, "sc": sc, "busy": false}

## The card of one item at scale `sc`; `pop_delay` < 0 leaves the pop-in to the caller.
func _card_for(item: Dictionary, sc: float, pop_delay: float) -> Control:
	if item["type"] == "gold":
		return _gold_card(item, sc)
	var cv := CardView.new()
	cv.size = CardView.CARD_SIZE
	cv.setup(0, item, Sim.card_visual(item))
	cv.scale = Vector2.ONE * sc
	if pop_delay >= 0.0:
		cv.pop_in(pop_delay)
	return cv

## X of result slot `i` of `n` (the cards stay centred as some leave).
func _slot_x(i: int, n: int, sc: float) -> float:
	var cw := CardView.CARD_SIZE.x * sc
	return (1280.0 - (n * cw + (n - 1) * _gap)) / 2.0 + i * (cw + _gap)

## A coin card for a gold item, the same navy / gold-edge look as the spell cards.
func _gold_card(item: Dictionary, sc: float) -> Control:
	var c := Control.new()
	var sz := Vector2(CardView.CARD_SIZE.x, CardView.PASSIVE_SIZE.y)
	c.custom_minimum_size = sz
	c.size = sz
	c.scale = Vector2.ONE * sc
	c.position.y = (CardView.CARD_SIZE.y - sz.y) / 2.0 * sc
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = NAVY
	sb.set_corner_radius_all(26)
	sb.set_border_width_all(4)
	sb.border_color = GOLD
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 8)
	panel.add_theme_stylebox_override("panel", sb)
	c.add_child(panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 10)
	c.add_child(box)
	var coin := Control.new()
	coin.custom_minimum_size = Vector2(0, 90)
	coin.draw.connect(func():
		var ctr := Vector2(coin.size.x / 2.0, 45.0)
		coin.draw_circle(ctr, 42.0, Color("#c98f1a"))
		coin.draw_circle(ctr, 36.0, GOLD)
		coin.draw_circle(ctr, 26.0, Color("#ffe58a"))
		coin.draw_arc(ctr, 26.0, 0.0, TAU, 32, Color("#c98f1a"), 3.0))
	box.add_child(coin)
	var l := Label.new()
	l.text = "+%d GOLD" % int(item["amount"])
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 44)
	l.add_theme_color_override("font_color", GOLD)
	box.add_child(l)
	var l2 := Label.new()
	l2.text = "Nothing left to upgrade"
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l2.add_theme_font_size_override("font_size", 18)
	l2.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	box.add_child(l2)
	c.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(c, "modulate:a", 1.0, 0.25).set_delay(0.2)
	return c

# ---------------------------------------------------------------------------------------------------------------------
# Result: every card is collected on its own (click / tap / Space on the highlighted one). The sim already granted all
# items when the chest opened, so this is presentation: nothing can be lost. The chest closes after the last card.

func _update_header() -> void:
	var left := _entries.size()
	var head := "Gold chest" if _source == "map" else "Elite chest"
	if left > 0:
		_subtitle.set_texts("%s  ·  %d left  ·  click to take  ·  R reroll  ·  X discard  ·  Enter = all" % [head, left],   # short enough to clear the HUD slots at 1280 x 720
			"%d left  ·  {DPAD_H} choose  ·  {A} take  ·  {X} reroll  ·  {RB} discard  ·  {Y} all" % left,
			"%s  ·  %d left  ·  tap an item to take it" % [head, left])
	else:
		_subtitle.set_texts("%s  ·  all collected" % head)

func _add_click_catcher(e: Dictionary) -> void:
	var ctrl: Control = e["ctrl"]
	var catcher := Control.new()
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.size = ctrl.size
	catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			ctrl.accept_event()
			_collect_click(e))
	if not TouchMode.enabled():
		catcher.mouse_entered.connect(func():
			_set_hl(e)
			_hl_mouse = true)
		catcher.mouse_exited.connect(func():
			if _hl == e and _hl_mouse:   # a highlight the mouse made goes with the mouse: Space then takes everything again
				_set_hl(null))
	ctrl.add_child(catcher)
	e["catcher"] = catcher

func _set_hl(e) -> void:
	if _hl == e:
		return
	_hl_mouse = false
	if _hl != null and not _hl["taken"] and is_instance_valid(_hl["ctrl"]) and _hl["ctrl"] is CardView:
		(_hl["ctrl"] as CardView).release_focus()
	_hl = e
	if e != null and e["ctrl"] is CardView:
		(e["ctrl"] as CardView).grab_focus()

## A manual click / key: ignores the grace period right after the reveal and anything within 220 ms of the last
## collect (a fast double click, or a card sliding under the cursor, never takes two).
func _collect_click(e: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	if _phase != Phase.RESULT or e["taken"] or now - _shown_at < INPUT_GRACE_MS or now - _last_click_ms < 220:
		return
	_last_click_ms = now
	_collect(e, 0.38)

func _collect(e: Dictionary, dur: float) -> void:
	if e["taken"]:
		return
	e["taken"] = true
	_taken_uids[e["uid"]] = true
	_entries.erase(e)
	if _hl == e:
		_hl = null
	if e.has("catcher"):
		(e["catcher"] as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	if e.has("actions") and is_instance_valid(e["actions"]):
		(e["actions"] as Control).queue_free()
	if e.has("reel") and is_instance_valid(e["reel"]):
		(e["reel"] as Control).queue_free()
	_update_header()
	_recentre()
	Audio.ui("ui_confirm", 1.0 + 0.08 * (_items.size() - _entries.size()))
	if _dim.color.a > 0.3:
		create_tween().tween_property(_dim, "color:a", 0.3, 0.3)
	var item: Dictionary = e["item"]
	var ctrl: Control = e["ctrl"]
	if not is_instance_valid(ctrl):
		_after_collect()
		return
	ctrl.visible = true
	ctrl.modulate.a = 1.0
	_flying += 1
	var col: Color = GOLD if item["type"] == "gold" else (CardPalette.rarity(item)["color"] if item["type"] not in ["fusion", "evolution"] else GOLD)
	# pivot to the centre without moving the card
	var sc: float = e["sc"]
	var centre := ctrl.position + ctrl.size * sc / 2.0
	ctrl.pivot_offset = ctrl.size / 2.0
	ctrl.position = centre - ctrl.size / 2.0
	ctrl.release_focus()
	ctrl.z_index = 5
	var gc := ctrl.get_global_rect().get_center()
	_fx.ring(gc, col, 150.0, 0.35)
	_fx.burst(gc, col, 12, 300.0)
	var target := _target_for(item)
	var to_global: Vector2 = target["pos"] if target["pos"] != null else gc + Vector2(0, -160)
	var inv := _row.get_global_transform().affine_inverse()
	var to_local: Vector2 = inv * to_global
	var slot_ctrl: Control = target["slot"]
	var end_scale := 0.12
	if slot_ctrl != null:
		end_scale = clampf(slot_ctrl.size.x / ctrl.size.x, 0.08, 0.3)
	var tw := ctrl.create_tween()
	tw.tween_property(ctrl, "scale", Vector2.ONE * sc * 1.14, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): ctrl.modulate = Color(col.lerp(Color.WHITE, 0.5) * 1.6, 1.0))
	tw.set_parallel(true)
	tw.tween_property(ctrl, "position", to_local - ctrl.size / 2.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN).set_delay(0.08)
	tw.tween_property(ctrl, "scale", Vector2.ONE * end_scale, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN).set_delay(0.08)
	tw.tween_property(ctrl, "modulate", Color(1, 1, 1, 0.5), dur).set_delay(0.08)
	tw.chain().tween_callback(func(): _arrived(item, col, to_global, slot_ctrl))

func _arrived(item: Dictionary, col: Color, at: Vector2, slot: Control) -> void:
	_flying = maxi(0, _flying - 1)
	collected_log.append(int(item.get("uid", 0)))
	if _phase == Phase.NONE:
		return
	_fx.burst(at, col, 10 if slot != null else 22, 260.0)
	if slot != null and is_instance_valid(slot):
		PickFx.pop(slot)
	_fx_tag(item, at)
	_after_collect()

## "+1 level" / "NEW" / "+N gold" floating up from where the item landed.
func _fx_tag(item: Dictionary, at: Vector2) -> void:
	var t := ""
	match str(item["type"]):
		"gold": t = "+%d" % int(item["amount"])
		"fusion": t = "Fused"
		"evolution": t = "Evolved"
		"spell_level", "stat": t = "+1 level"
		_: t = "NEW"
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_color_override("font_outline_color", NAVY)
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(l)
	l.reset_size()
	l.position = at + Vector2(-l.size.x / 2.0, 14.0)
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 42.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.5)
	tw.chain().tween_callback(l.queue_free)

## Where an item ends up on the HUD: {pos (global, or null), slot (Control or null)}.
func _target_for(item: Dictionary) -> Dictionary:
	var hud: Hud = null
	var scene := get_tree().current_scene
	for n in (scene.get_children() if scene else []):
		if n is Hud:
			hud = n
	if hud == null:
		return {"pos": null, "slot": null}
	if item["type"] == "gold":
		var gl = hud.get("_gold_label")
		if gl is Control:
			return {"pos": (gl as Control).get_global_rect().get_center(), "slot": gl}
		return {"pos": null, "slot": null}
	var s := hud.slot_for_card(item)
	return {"pos": s.get_global_rect().get_center() if s != null else null, "slot": s}

func _recentre() -> void:
	var n := _entries.size()
	if n == 0:
		return
	var sc: float = _entries[0]["sc"]
	for i in n:
		var c: Control = _entries[i]["ctrl"]
		if is_instance_valid(c):
			create_tween().tween_property(c, "position:x", _slot_x(i, n, sc), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_layout_actions(true)

func _collect_all(fast := false) -> void:
	if _phase != Phase.RESULT:
		return
	var serial := _serial
	var step := 0.05 if fast else 0.12
	var dur := 0.2 if fast else 0.34
	var k := 0
	for e in _entries.duplicate():
		if k == 0:
			_collect(e, dur)
		else:
			get_tree().create_timer(step * k).timeout.connect(func(): if serial == _serial and _phase == Phase.RESULT and not e["taken"]: _collect(e, dur))
		k += 1
	if k == 0:
		_after_collect()
	# watchdog: whatever happens to the tweens, the chest closes (only this chest: a later one is not touched)
	get_tree().create_timer(step * k + dur + 0.9).timeout.connect(func(): if serial == _serial: _force_close())

func _after_collect() -> void:
	if _phase != Phase.RESULT:
		return
	if _entries.is_empty() and _flying <= 0:
		_force_close.call_deferred()

## Sends the close once (the sim already granted everything) and, if the sim had closed first, finishes the panel.
func _force_close() -> void:
	if _phase != Phase.RESULT:
		return
	for e in _entries.duplicate():
		_collect(e, 0.2)   # never leaves a card behind
	if not _entries.is_empty():
		return
	if not _close_sent:
		_close_sent = true
		Sim.close_chest(_player_id)
	if Sim.current_chest(_player_id).is_empty() and _flying <= 0:
		_teardown()

func _do_take() -> void:
	if not visible or _phase == Phase.NONE:
		return
	_want_all = true   # remembered: pressed while the reels spin, during the reveal or while a reroll runs, it still takes everything
	if _phase == Phase.REEL or _phase == Phase.LAND:
		_advance()
		return
	_try_take_all()

## Carries out a remembered TAKE ALL once the cards are takeable: result view, a moment after the reveal, no reroll running.
func _try_take_all() -> void:
	if not _want_all or _phase != Phase.RESULT:
		return
	if Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS or _any_busy():
		return
	_want_all = false
	_shown_at = Time.get_ticks_msec() + 100000   # one cascade only (the next _show resets it)
	_collect_all()

func _any_busy() -> bool:
	for e in _entries:
		if e.get("busy", false):
			return true
	return false

func _on_bg_input(_event: InputEvent) -> void:
	pass   # clicking the backdrop does nothing: only the cards and TAKE ALL collect

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _phase == Phase.REEL or _phase == Phase.LAND:
		# any tap / click / confirm key / pad button skips (movement keys do not: the player may still be walking)
		var skip := false
		if event is InputEventMouseButton:
			skip = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		elif event is InputEventScreenTouch:
			skip = event.pressed
		elif event is InputEventKey:
			skip = event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E]
		elif event is InputEventJoypadButton:
			skip = event.pressed
		if skip and _is_all_key(event):
			_want_all = true   # Enter / E / Y while the reels run: skip them, then take everything
		if skip and Time.get_ticks_msec() - _phase_ms >= SKIP_GRACE_MS:
			get_viewport().set_input_as_handled()
			_advance()
		elif skip:
			get_viewport().set_input_as_handled()
		return
	if _phase != Phase.RESULT or not event.is_pressed() or event.is_echo():
		return
	# keyboard / pad: A / D (ui_left / ui_right) move the highlight, Space / pad A collect it (all when none is
	# highlighted), Enter / E collect every card
	if event.is_action("ui_left") or event.is_action("ui_right"):
		if _entries.is_empty():
			return
		get_viewport().set_input_as_handled()
		var i := _entries.find(_hl)
		i = 0 if i < 0 and event.is_action("ui_right") else (_entries.size() - 1 if i < 0 else clampi(i + (1 if event.is_action("ui_right") else -1), 0, _entries.size() - 1))
		_set_hl(_entries[i])
		return
	if (event is InputEventKey and (event as InputEventKey).keycode == KEY_R) \
			or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_X):
		get_viewport().set_input_as_handled()
		_key_action("reroll")
		return
	if (event is InputEventKey and (event as InputEventKey).keycode == KEY_X) \
			or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_SHOULDER):
		get_viewport().set_input_as_handled()
		_key_action("discard")
		return
	var all_keys := _is_all_key(event)
	if all_keys:
		get_viewport().set_input_as_handled()
		_do_take()
	elif event.is_action("ui_accept") and not (event is InputEventMouseButton):
		get_viewport().set_input_as_handled()
		if _hl != null and not _hl["taken"]:
			_collect_click(_hl)
		else:
			_do_take()

## Dev: screenshots through the animation (spin, slowing, landed, result), then quit.
func _dev_shots() -> void:
	var t0 := Time.get_ticks_msec()
	var k := 0
	for t in [0.25, 0.8, 1.3, 1.9]:
		while (Time.get_ticks_msec() - t0) * 0.001 < t and _phase == Phase.REEL:
			await get_tree().process_frame
		if _phase != Phase.REEL:
			break
		await _save_shot(k)
		k += 1
	while _phase == Phase.REEL:
		await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout
	await _save_shot(k)   # just landed
	k += 1
	while _phase != Phase.RESULT:
		await get_tree().process_frame
	await get_tree().create_timer(1.1).timeout
	await _save_shot(k)   # the cards
	k += 1
	if _entries.size() > 1:
		_collect_click(_entries[1])   # one click: that card flies to its slot, the rest re-centre
		await get_tree().create_timer(0.3).timeout
		await _save_shot(k)
		k += 1
	_shown_at = 0
	_do_take()
	await get_tree().create_timer(0.38).timeout
	await _save_shot(k)   # the cascade in flight
	await get_tree().create_timer(1.5).timeout
	print("REELSHOT closed=", Sim.current_chest(_player_id).is_empty())
	get_tree().quit()

func _save_shot(k: int) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "res://%s_%02d.png" % [_shots_prefix, k]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path).get_base_dir())
	img.save_png(path)
	print("SHOT saved ", path)


## Enter / E / pad Y: take everything.
func _is_all_key(event: InputEvent) -> bool:
	return (event is InputEventKey and (event as InputEventKey).keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_E]) \
		or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y)

# ---------------------------------------------------------------------------------------------------------------------
# Reroll / discard (the sim does it, Sim.chest_reroll / chest_discard; this is the buttons, the mini reel and the cards that go)

## R / X / the pad's X and right bumper act on the highlighted card (or the only one). With several cards and none highlighted the first
## press just highlights the first card, so a stray key never rerolls something the player was not looking at.
func _key_action(kind: String) -> void:
	if _phase != Phase.RESULT or _entries.is_empty() or Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS:
		return
	var e = _hl
	if e == null or e["taken"]:
		if _entries.size() == 1:
			e = _entries[0]
		else:
			_set_hl(_entries[0])
			return
	if kind == "reroll":
		_reroll_entry(e)
	else:
		_discard_entry(e)

func _item_index(uid: int) -> int:
	for i in _items.size():
		if int(_items[i].get("uid", 0)) == uid:
			return i
	return -1

func _pill(bg: Color, border: Color, bw := 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(bw)
	sb.border_color = border
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb

func _action_button(accent: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 58.0 if TouchMode.enabled() else ACTION_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE   # the cards own the focus; R / X and the pad do the same as these buttons
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_stylebox_override("normal", _pill(NAVY, accent))
	b.add_theme_stylebox_override("hover", _pill(Color("#2d3262"), accent.lightened(0.25), 4))
	b.add_theme_stylebox_override("pressed", _pill(Color("#161934"), accent))
	b.add_theme_stylebox_override("disabled", _pill(Color("#1a1d38"), accent.darkened(0.55)))
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.4))
	return b

## The REROLL / DISCARD pair under a card (not for a coin card: nothing to roll or throw away).
func _add_actions(e: Dictionary) -> void:
	if e["item"]["type"] == "gold" or e.has("actions"):
		return
	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 8)
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rb := _action_button(Color("#53ecff"))
	var db := _action_button(Color("#ff7a9c"))
	rb.tooltip_text = "Replace this item with another (R)"
	db.tooltip_text = "Throw this item away for gold (X)"
	rb.pressed.connect(func(): _reroll_entry(e))
	db.pressed.connect(func(): _discard_entry(e))
	act.add_child(rb)
	act.add_child(db)
	_row.add_child(act)
	e["actions"] = act
	e["btn_reroll"] = rb
	e["btn_discard"] = db
	_refresh_action(e)

func _layout_actions(animate := false) -> void:
	var n := _entries.size()
	for i in n:
		var e: Dictionary = _entries[i]
		if not e.has("actions") or not is_instance_valid(e["actions"]):
			continue
		var act: Control = e["actions"]
		var sc: float = e["sc"]
		var cw := CardView.CARD_SIZE.x * sc
		act.size = Vector2(cw, TouchMode.enabled() and 58.0 or ACTION_H)
		var target := Vector2(_slot_x(i, n, sc), CardView.CARD_SIZE.y * sc + 6.0)
		if animate:
			create_tween().tween_property(act, "position", target, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			act.position = target

func _refresh_actions() -> void:
	for e in _entries:
		_refresh_action(e)

func _refresh_action(e: Dictionary) -> void:
	if not e.has("actions") or not is_instance_valid(e["actions"]):
		return
	var pl: PlayerState = Sim.players.get(Sim.local_player_id)
	var locked := _any_busy() or _phase != Phase.RESULT
	var rb: Button = e["btn_reroll"]
	var db: Button = e["btn_discard"]
	var rtext := "REROLL\nnone left"
	var can_roll := false
	if pl != null:
		if pl.rerolls_left > 0:
			rtext = "REROLL\n%d left" % pl.rerolls_left
			can_roll = true
		elif Sim.PROGRESSION.reroll_buy_cost > 0:
			var price := Sim.reroll_price(pl)
			rtext = "REROLL\n%d gold" % price
			can_roll = Sim.gold >= price
	if rb.text != rtext:
		rb.text = rtext
	rb.disabled = locked or not can_roll
	var tiers: PackedInt32Array = Sim.PROGRESSION.chest_discard_gold
	var amount: int = tiers[clampi(Sim.chest_item_tier(e["item"]), 0, tiers.size() - 1)]
	var dtext := "DISCARD\n+%d gold" % amount
	if db.text != dtext:
		db.text = dtext
	db.disabled = locked

func _reroll_entry(e: Dictionary) -> void:
	if _phase != Phase.RESULT or e["taken"] or _any_busy() or e["item"]["type"] == "gold":
		return
	var idx := _item_index(e["uid"])
	if idx < 0:
		return
	_result_t = 0.0
	e["busy"] = true
	e["waiting"] = true
	e["busy_since"] = Time.get_ticks_msec()
	(e["ctrl"] as Control).modulate.a = 0.5   # waiting for the host's answer (at once in solo / on the host)
	_refresh_actions()
	if not Sim.chest_reroll(_player_id, idx):
		_unbusy(e)
		_deny(e, "btn_reroll", "NOTHING\nELSE")

func _discard_entry(e: Dictionary) -> void:
	if _phase != Phase.RESULT or e["taken"] or _any_busy() or e["item"]["type"] == "gold":
		return
	var idx := _item_index(e["uid"])
	if idx < 0:
		return
	_result_t = 0.0
	e["busy"] = true
	e["waiting"] = true
	e["busy_since"] = Time.get_ticks_msec()
	_refresh_actions()
	if not Sim.chest_discard(_player_id, idx):
		_unbusy(e)

func _unbusy(e: Dictionary) -> void:
	e["busy"] = false
	e["waiting"] = false
	if is_instance_valid(e["ctrl"]) and not e.has("reel"):
		(e["ctrl"] as Control).modulate.a = 1.0
	_refresh_actions()

## A refused button blinks its text for a moment.
func _deny(e: Dictionary, key: String, text: String) -> void:
	if not e.has(key) or not is_instance_valid(e[key]):
		return
	var b: Button = e[key]
	b.text = text
	Audio.ui("ui_back")
	var serial := _serial
	get_tree().create_timer(0.9).timeout.connect(func(): if serial == _serial: _refresh_actions())

## Gives up on an answer that never came (a client whose host did not reply): the card is usable again.
func _tick_busy() -> void:
	var now := Time.get_ticks_msec()
	for e in _entries:
		if e.get("waiting", false) and now - int(e.get("busy_since", now)) > int(ROLL_WAIT_S * 1000.0):
			_unbusy(e)
	if Engine.get_process_frames() % 6 == 0:
		_refresh_actions()

## The chest's items changed on the sim (our own press, answered at once on the host / solo, or the host's reply on a client): cards that
## stay stay, a rerolled slot plays a short reel and gets its new card, a discarded card flies to the gold counter.
func _on_chest_changed(pid: int, items: Array, index: int, action: String) -> void:
	if pid != Sim.local_player_id or _phase == Phase.NONE or not visible:
		return
	var gone_tier := 0
	for it in _items:   # the discarded item's tier (its payout), read before the list is replaced
		if action == "discard" and not _uid_in(items, int(it.get("uid", 0))):
			gone_tier = Sim.chest_item_tier(it)
	_items = items
	if _phase != Phase.RESULT:
		return
	_result_t = 0.0
	_sync_entries(index, action, gone_tier)

func _uid_in(items: Array, uid: int) -> bool:
	for it in items:
		if int(it.get("uid", 0)) == uid:
			return true
	return false

func _sync_entries(index: int, action: String, gone_tier: int) -> void:
	var old := {}
	for e in _entries:
		old[e["uid"]] = e
	var fresh: Array = []
	var seen := {}
	var sc := _sc
	for i in _items.size():
		var it: Dictionary = _items[i]
		var uid := int(it.get("uid", 0))
		seen[uid] = true
		if _taken_uids.has(uid):
			continue
		if old.has(uid):
			var e: Dictionary = old[uid]
			if not _same_card(e["item"], it):
				_replace_card(e, it)   # same item, new numbers (a level shifted) or swapped for another: a fresh card
			else:
				e["item"] = it
			fresh.append(e)
		else:
			var ne := _make_entry(it, sc, -1.0)
			ne["ctrl"].position = Vector2(_slot_x(fresh.size(), maxi(_count_after(), 1), sc), 0)
			_row.add_child(ne["ctrl"])
			_cards.append(ne["ctrl"])
			_add_click_catcher(ne)
			_add_actions(ne)
			fresh.append(ne)
			if action == "reroll" and i == index:
				_play_reroll_reel(ne)
			else:
				_pop_card(ne)
	var hl_slot := -1   # the highlighted card was swapped / thrown away: the highlight moves to whatever now stands in its place
	if _hl != null and not seen.has(_hl["uid"]):
		hl_slot = _entries.find(_hl)
	for uid in old:
		if not seen.has(uid):
			_remove_entry(old[uid], action == "discard", gone_tier)
	_entries = fresh
	for e in _entries:   # positions for the new count
		e["busy"] = e.get("reel") != null and is_instance_valid(e.get("reel")) 
	_hl = _hl if (_hl != null and _entries.has(_hl)) else null
	if hl_slot >= 0 and not _entries.is_empty():
		_set_hl(_entries[clampi(index if action == "reroll" else hl_slot, 0, _entries.size() - 1)])
	_update_header()
	_recentre()
	_refresh_actions()
	if _entries.is_empty():
		_after_collect()

## How many cards will stand in the row after a sync (kept + new): the new cards are placed for that count.
func _count_after() -> int:
	var n := 0
	for it in _items:
		if not _taken_uids.has(int(it.get("uid", 0))):
			n += 1
	return n

func _same_card(a: Dictionary, b: Dictionary) -> bool:
	return str(a.get("type", "")) == str(b.get("type", "")) and str(a.get("id", "")) == str(b.get("id", "")) \
		and int(a.get("level", 0)) == int(b.get("level", 0)) and int(a.get("max_level", 0)) == int(b.get("max_level", 0)) \
		and str(a.get("rarity", "")) == str(b.get("rarity", ""))

## Same slot, different card: the old one goes, the new one pops in.
func _replace_card(e: Dictionary, it: Dictionary) -> void:
	var old: Control = e["ctrl"]
	var pos := old.position
	old.queue_free()
	_cards.erase(old)
	e["item"] = it
	e["ctrl"] = _card_for(it, e["sc"], 0.0)
	e["ctrl"].position = pos
	_row.add_child(e["ctrl"])
	_cards.append(e["ctrl"])
	_add_click_catcher(e)
	if it["type"] == "gold" and e.has("actions"):
		(e["actions"] as Control).queue_free()
		e.erase("actions")
	else:
		_add_actions(e)
	_refresh_action(e)

func _pop_card(e: Dictionary) -> void:
	var c: Control = e["ctrl"]
	if c is CardView:
		(c as CardView).pop_in(0.0)

## A short reel on the card's slot: spins to the new item, then the card pops in.
func _play_reroll_reel(e: Dictionary) -> void:
	var sc: float = e["sc"]
	var ctrl: Control = e["ctrl"]
	var cw := CardView.CARD_SIZE.x * sc
	var w := clampf(cw * 0.78, 150.0, 240.0)
	var wsz := LootReel.window_size(w)
	var item: Dictionary = e["item"]
	var tier := item_tier(item)
	var pool := _filler_pool()
	var specs: Array = []
	for j in 8:
		specs.append(_gold_spec() if _rng.randf() < 0.1 else pool[_rng.randi_range(0, pool.size() - 1)])
	specs.append(_prize_spec(item))
	var r := LootReel.new().setup(w, item, tier, specs, pool[_rng.randi_range(0, pool.size() - 1)])
	r.spin_time = 0.8
	r.ease_pow = 2.6
	r.position = Vector2(ctrl.position.x + (cw - w) / 2.0, (CardView.CARD_SIZE.y * sc - wsz.y) / 2.0)
	_row.add_child(r)
	e["reel"] = r
	e["busy"] = true
	e["waiting"] = false
	ctrl.visible = false
	r.ticked.connect(_on_reel_tick)
	r.landed.connect(func(rl: LootReel): _reroll_landed(e, rl))
	r.start(0.0)
	Audio.ui("ui_confirm", 1.3)

func _reroll_landed(e: Dictionary, rl: LootReel) -> void:
	var serial := _serial
	var col: Color = LootReel.TIER_COLORS[rl.tier]
	Audio.reel_stop(rl.tier)
	var c := _fx.get_global_transform().affine_inverse() * (rl.get_global_rect().get_center())
	_fx.ring(c, col, 150.0 + 50.0 * rl.tier)
	_fx.burst(c, col, 14 + 8 * rl.tier, 300.0 + 60.0 * rl.tier)
	get_tree().create_timer(0.28).timeout.connect(func():
		if serial != _serial:
			return
		if is_instance_valid(rl):
			rl.queue_free()
		e.erase("reel")
		e["busy"] = false
		if is_instance_valid(e["ctrl"]) and not e["taken"]:
			(e["ctrl"] as Control).visible = true
			_pop_card(e)
		_refresh_actions()
		_try_take_all())   # a TAKE ALL asked for during the reroll runs now

## A card that left the chest: discarded = it flies to the gold counter (and pays), rerolled = it fades away under the reel.
func _remove_entry(e: Dictionary, discarded: bool, tier: int) -> void:
	e["taken"] = true
	e["gone"] = true
	for k in ["catcher", "actions", "reel"]:
		if e.has(k) and is_instance_valid(e[k]):
			(e[k] as Control).queue_free()
	var ctrl: Control = e["ctrl"]
	if not is_instance_valid(ctrl):
		return
	_cards.erase(ctrl)
	ctrl.release_focus()
	if not discarded:
		var tw := ctrl.create_tween().set_parallel(true)
		tw.tween_property(ctrl, "modulate:a", 0.0, 0.18)
		tw.chain().tween_callback(ctrl.queue_free)
		return
	var amount: int = Sim.PROGRESSION.chest_discard_gold[clampi(tier, 0, Sim.PROGRESSION.chest_discard_gold.size() - 1)]
	var sc: float = e["sc"]
	var centre := ctrl.position + ctrl.size * sc / 2.0
	ctrl.pivot_offset = ctrl.size / 2.0
	ctrl.position = centre - ctrl.size / 2.0
	ctrl.z_index = 5
	_flying += 1
	var gc := ctrl.get_global_rect().get_center()
	_fx.burst(gc, Color("#ff7a9c"), 10, 260.0)
	var target := _target_for({"type": "gold"})
	var to_global: Vector2 = target["pos"] if target["pos"] != null else gc + Vector2(0, -160)
	var to_local: Vector2 = _row.get_global_transform().affine_inverse() * to_global
	var serial := _serial
	var tw2 := ctrl.create_tween().set_parallel(true)
	tw2.tween_property(ctrl, "position", to_local - ctrl.size / 2.0, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw2.tween_property(ctrl, "scale", Vector2.ONE * 0.1, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw2.tween_property(ctrl, "modulate", Color(1.0, 0.85, 0.4, 0.4), 0.4)
	tw2.chain().tween_callback(func():
		if is_instance_valid(ctrl):
			ctrl.queue_free()
		_flying = maxi(0, _flying - 1)
		if serial != _serial:
			return
		_fx.burst(to_global, GOLD, 10, 240.0)
		_fx_tag({"type": "gold", "amount": amount}, to_global)
		_after_collect())
	Audio.ui("ui_confirm", 0.8)
