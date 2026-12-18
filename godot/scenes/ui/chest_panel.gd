class_name ChestPanel
extends CanvasLayer
## The chest reveal. Shown while the sim is paused on a chest (Sim.chest_opened): the rewards (already applied by the sim)
## pop in as cards in the level-up card style, with a TAKE button. A click, Enter, Space or the button closes it via
## Sim.close_chest. Chest cards: 1 / 3 / 5 items; gold shows as a coin card.
## Before the cards, 1 / 3 / 5 slot reels (LootReel) spin and land on the sim's already decided items (pure presentation,
## nothing is rolled from the sim): rarer loot spins longer, with a near-miss tease and a bigger fanfare. A tap / click /
## Enter / Space / E skips to the result. Bots, headless runs and a chest that is already closed skip the reels.
## Dev flags: --reel-force=0..3 (fake the tier), --reel-shots=<res path prefix> (screenshots through the animation, then quit).

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const GOLD := Color("#ffd23f")
const INPUT_GRACE_MS := 450
const SCALE_FOR := {1: 1.0, 2: 1.0, 3: 0.92, 4: 0.8, 5: 0.7}

enum Phase { NONE, REEL, LAND, RESULT }
## Spin time of the first reel by tier (common, rare, epic, legendary), the extra delay per further reel, the extra crawl of the last reel.
const SPIN_BASE := [1.3, 1.6, 1.9, 2.2]
const SPIN_STAGGER := 0.22
const ANTICIPATE := [0.0, 0.3, 0.5, 0.8]
const LAND_HOLD := [0.6, 0.8, 1.0, 1.3]   # how long the landed reels stay before the cards appear
const AUTO_TAKE_S := 7.0                   # the cards take themselves after this long
const SKIP_GRACE_MS := 250
const TIER_TITLES := ["TREASURE", "RARE FIND", "EPIC FIND", "LEGENDARY FIND"]
const REEL_W := {1: 240.0, 3: 220.0, 5: 186.0}
const REEL_GAP := {1: 0.0, 3: 30.0, 5: 16.0}

var _root: Control
var _stage: Control
var _title: Label
var _subtitle: Label
var _hint: Label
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

	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 22)
	_subtitle.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_subtitle.add_theme_color_override("font_outline_color", NAVY)
	_subtitle.add_theme_constant_override("outline_size", 6)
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

	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 24 if TouchMode.enabled() else 20)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_hint.add_theme_color_override("font_outline_color", NAVY)
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.anchor_right = 1.0
	_hint.anchor_top = 0.93
	_hint.anchor_bottom = 0.93
	_hint.text = "Tap to skip" if TouchMode.enabled() else "Click or press Space to skip"
	_stage.add_child(_hint)

	_fx = LootFx.new()
	_stage.add_child(_fx)

	_take = LiftButton.new().setup("TAKE ALL", "ChunkyButton", Vector2(200, 52), 22)   # secondary: the cards are collected one by one
	_take.anchor_left = 0.5
	_take.anchor_right = 0.5
	_take.anchor_top = 0.92
	_take.anchor_bottom = 0.92
	_take.offset_left = -100
	_take.offset_right = 100
	_take.offset_top = -52
	_take.offset_bottom = 0
	_take.pressed.connect(_do_take)
	_take.modulate.a = 0.9
	_stage.add_child(_take)

	Sim.chest_opened.connect(_on_chest_opened)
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
	# closed from outside (auto timer of a co-op pick, a resume): whatever is left collects itself, quickly
	if _phase == Phase.RESULT and not _entries.is_empty() and not PickFx.skip():
		_close_sent = true
		_collect_all(true)
		return
	if _phase == Phase.RESULT and _flying > 0:
		return   # the last cards are still flying; _flight_done tears down
	_teardown()

func _teardown() -> void:
	visible = false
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
	if DisplayServer.get_name() == "headless":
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
	_hl = null
	_dim.color.a = 0.62
	_fx_back.clear()
	var n := items.size()
	_subtitle.text = "%s  ·  %s" % ["Gold chest" if source == "map" else "Elite chest", "%d upgrade%s" % [n, "" if n == 1 else "s"]]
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
	match str(it.get("type", "")):
		"evolution": return 3
		"fusion": return 2
		"spell_level": return 1 if int(it.get("level", 1)) >= int(it.get("max_level", 99)) else 0
	return 0

static func chest_tier(items: Array) -> int:
	var t := 0
	for it in items:
		t = maxi(t, item_tier(it))
	if items.size() >= 5:
		t = maxi(t, 1)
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
	var col: Color = LootReel.TIER_COLORS[_tier]
	var mid := Vector2(640.0, 360.0)
	_title.text = TIER_TITLES[_tier]
	Audio.reel_fanfare(_tier)
	_title.add_theme_color_override("font_color", col)
	_title.scale = Vector2.ONE * 0.6
	create_tween().tween_property(_title, "scale", Vector2.ONE * (1.0 + 0.08 * _tier), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _tier >= 1:
		_fx.ring(mid, col, 420.0, 0.7)
		_fx.burst(mid, col, 30 + 16 * _tier, 520.0, _tier >= 3)
		_add_shake(8.0 + 4.0 * _tier)
	if strong:
		_fx_back.set_rays(true, col)
		_fx.burst(Vector2(340.0, 300.0), col, 24, 380.0, _tier >= 3)
		_fx.burst(Vector2(940.0, 300.0), col, 24, 380.0, _tier >= 3)
	if _tier >= 3:
		_fx.coins(240.0, 1040.0, 18)
		Audio.coin_shower()
	for it in _items:
		if it["type"] == "gold" and _tier < 3:
			_fx.coins(240.0, 1040.0, 22)
			Audio.coin_shower()
			break

func _add_shake(px: float) -> void:
	if GameSettings.screen_shake:
		_shake = maxf(_shake, px)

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
			if _result_t >= AUTO_TAKE_S and not _entries.is_empty():
				_shown_at = 0
				_do_take()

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

## Cards + TAKE. `from_reels`: the reels fade out while the cards pop in.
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
	var gap := 14.0 if n >= 5 else 24.0
	var cw := CardView.CARD_SIZE.x * sc
	var total := n * cw + (n - 1) * gap
	var view_w := 1280.0
	var x0 := (view_w - total) / 2.0
	for c in _cards:
		c.queue_free()
	_cards.clear()
	_entries.clear()
	for i in n:
		var slot: Control
		if items[i]["type"] == "gold":
			slot = _gold_card(items[i], sc)
		else:
			var cv := CardView.new()
			cv.size = CardView.CARD_SIZE
			cv.setup(i, items[i], Sim.card_visual(items[i]))
			cv.scale = Vector2.ONE * sc
			cv.pop_in(0.15 + i * 0.12)
			slot = cv
		slot.position = Vector2(x0 + i * (cw + gap), 0)
		_row.add_child(slot)
		_cards.append(slot)
		var e := {"ctrl": slot, "item": items[i], "idx": i, "taken": false, "sc": sc}
		_entries.append(e)
		_add_click_catcher(e)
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
	_subtitle.text = "%s  ·  %s" % ["Gold chest" if _source == "map" else "Elite chest",
		"%d left  ·  %s" % [left, "tap each item" if TouchMode.enabled() else "click each item (A / D + Space, Enter = all)"] if left > 0 else "all collected"]

## A transparent catcher over a card: the first click on it collects that card (the card's own click / focus handling
## is bypassed, so a touch tap is one tap, not select + pick).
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
		catcher.mouse_entered.connect(func(): _set_hl(e))
	ctrl.add_child(catcher)
	e["catcher"] = catcher

func _set_hl(e) -> void:
	if _hl == e:
		return
	if _hl != null and not _hl["taken"] and _hl["ctrl"] is CardView:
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

## Starts one card's collect animation. The card leaves `_entries` at once, so it can never be collected twice.
func _collect(e: Dictionary, dur: float) -> void:
	if e["taken"]:
		return
	e["taken"] = true
	_entries.erase(e)
	if _hl == e:
		_hl = null
	if e.has("catcher"):
		(e["catcher"] as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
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

## The remaining cards slide to the middle.
func _recentre() -> void:
	var n := _entries.size()
	if n == 0:
		return
	var sc: float = _entries[0]["sc"]
	var gap := 14.0 if _items.size() >= 5 else 24.0
	var cw := CardView.CARD_SIZE.x * sc
	var x0 := (1280.0 - (n * cw + (n - 1) * gap)) / 2.0
	for i in n:
		var c: Control = _entries[i]["ctrl"]
		if is_instance_valid(c):
			create_tween().tween_property(c, "position:x", x0 + i * (cw + gap), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## All remaining cards in a left-to-right cascade (`fast`: the panel is being closed from outside).
func _collect_all(fast := false) -> void:
	if _phase != Phase.RESULT:
		return
	var step := 0.05 if fast else 0.12
	var dur := 0.2 if fast else 0.34
	var k := 0
	for e in _entries.duplicate():
		if k == 0:
			_collect(e, dur)
		else:
			get_tree().create_timer(step * k).timeout.connect(func(): if _phase == Phase.RESULT and not e["taken"]: _collect(e, dur))
		k += 1
	if k == 0:
		_after_collect()
	# watchdog: whatever happens to the tweens, the chest closes
	get_tree().create_timer(step * k + dur + 0.9).timeout.connect(_force_close)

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

## TAKE ALL button / Enter / E / the auto timer.
func _do_take() -> void:
	if not visible or _phase != Phase.RESULT or Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS:
		return
	_shown_at = Time.get_ticks_msec() + 100000   # one cascade only (the next _show resets it)
	_collect_all()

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
	var all_keys := event is InputEventKey and (event as InputEventKey).keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_E]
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
