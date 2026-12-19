class_name LevelUpPicker
extends CanvasLayer
## Shows the active Sim level-up as three cards. The sim is already paused
## (Sim.paused_for_levelup); this only displays and sends the choice back via
## Sim.apply_card. Mouse, keyboard (arrows/Enter, 1-3) and gamepad (D-pad/A) work.
## Under the cards: REROLL (R), SKIP (X) and BANISH (B, removes the highlighted card from the pool for the run).
## WASD: A/D move between the cards, W/S hop between the cards and these buttons, Space takes (core/kbd_nav.gd).
## Gamepad: D-pad / left stick walk the cards, A takes, X = reroll, Y = skip, right bumper = banish the highlighted card.
## Out of free rerolls / banishes, the button shows a gold price and buys one from the team's gold (Sim.reroll_price / banish_price).
## Every fusion the wizard qualifies for is an extra card beside the normal hand: 4+ cards shrink to fit the width (8+ use two rows).
## "+N MORE" beside the title counts the level-ups still queued behind this one; they open back to back.

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const INPUT_GRACE_MS := 350 # ignore picks right after showing, so mashing keys can't skip it
const GOLD := Color("#ffd23f")
const SIDE_MARGIN := 40.0    # a bigger hand keeps this much space at the screen edges
const ROW2_FROM := 8         # this many cards or more: two rows
const STAGE_RIGHT := 34.0    # spell previews on: the stage's distance from the right edge
const STAGE_GAP := 24.0      # ... and the gap between the cards and the stage
const ROW_GAP := 12.0
const STAGE_CARD_MAX := 0.75 # ... cards never grow past this scale next to the stage (a 3-card hand: about 235 x 320)

var _root: Control
var _row: HBoxContainer
var _row2: HBoxContainer       # second row of a very big hand (7+ cards)
var _more: PanelContainer      # "+N MORE" pill beside the title
var _more_label: Label
var _gold_label: Label         # team gold under the buttons (what a bought reroll / banish spends)
var _bar: HBoxContainer
var _per_row := 99
var _card_scale := 1.0
var _title: Label
var _subtitle: HintLine
var _cards: Array[CardView] = []
var _player_id := 0
var _level := 1
var _buttons: Dictionary = {}   # "reroll" | "skip" | "banish" -> Button
var _focus_idx := 0             # the card the mouse / keyboard highlights (what BANISH targets)
var _shown_at := 0
var _locked := false            # a pick was sent: ignore input until the next hand shows (a network pick is not instant)
var _stage: PreviewStage        # spell previews (Settings > Spell previews): the fixed stage right of the cards (scenes/ui/preview_stage.gd)
var _stage_on := false          # this hand has the stage: previews are on and at least one card has a clip. Fixed for the hand, focus never changes it
var _entries: Array = []        # per card: what the stage shows when that card is focused

func _ready() -> void:
	layer = 10
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(10 / 255.0, 12 / 255.0, 30 / 255.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	_title = Label.new()
	_title.text = "LEVEL UP"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.anchor_right = 1.0
	_title.anchor_top = 0.05
	_title.anchor_bottom = 0.05
	_title.grow_vertical = Control.GROW_DIRECTION_END
	_title.add_theme_font_size_override("font_size", 64)
	_title.add_theme_color_override("font_color", Color.WHITE)
	_title.add_theme_color_override("font_shadow_color", NAVY)
	_title.add_theme_constant_override("shadow_offset_y", 5)
	_title.add_theme_color_override("font_outline_color", Color(0.33, 0.93, 1.0, 0.22)) # faint cyan glow
	_title.add_theme_constant_override("outline_size", 16)
	_title.resized.connect(func(): _title.pivot_offset = _title.size / 2.0)
	_root.add_child(_title)

	_subtitle = HintLine.new().setup("", "", "", 22)   # follows the device in use: keys, pad glyphs or touch text
	_subtitle.anchor_right = 1.0
	_subtitle.anchor_top = 0.165
	_subtitle.anchor_bottom = 0.165
	_root.add_child(_subtitle)

	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 28)
	_row.anchor_right = 1.0
	_row.anchor_top = 0.26
	_row.anchor_bottom = 0.26
	_row.offset_bottom = CardView.CARD_SIZE.y
	_root.add_child(_row)

	_row2 = HBoxContainer.new()
	_row2.alignment = BoxContainer.ALIGNMENT_CENTER
	_row2.anchor_right = 1.0
	_row2.anchor_top = 0.26
	_row2.anchor_bottom = 0.26
	_root.add_child(_row2)

	_stage = PreviewStage.new()   # local UI only: reads the focused card, never the sim, so it cannot touch the co-op pick timer
	_stage.visible = false
	_root.add_child(_stage)

	_more = PanelContainer.new()
	_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more.anchor_left = 0.5
	_more.anchor_right = 0.5
	_more.anchor_top = 0.05
	_more.anchor_bottom = 0.05
	_more.offset_top = 24.0
	_more.offset_left = 190.0    # right of the "LEVEL UP" title (about 280 px wide, centred)
	_more.offset_right = 190.0
	_more.add_theme_stylebox_override("panel", _pill(NAVY, GOLD, 3, true, 18))
	_more_label = Label.new()
	_more_label.add_theme_font_size_override("font_size", 26)
	_more_label.add_theme_color_override("font_color", GOLD)
	_more_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_more.add_child(_more_label)
	_more.visible = false
	_root.add_child(_more)

	var bar := HBoxContainer.new()
	_bar = bar
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 18)
	bar.anchor_right = 1.0
	bar.anchor_top = 0.26
	bar.anchor_bottom = 0.26
	bar.offset_top = CardView.CARD_SIZE.y + 26.0
	bar.offset_bottom = CardView.CARD_SIZE.y + 80.0
	_root.add_child(bar)
	for spec in [["reroll", "REROLL", "R", Color("#53ecff"), "{X}"], ["skip", "SKIP", "X", Color("#ffc27a"), "{Y}"],
			["banish", "BANISH", "B", Color("#ff7a9c"), "{RB}"]]:
		var b := _make_action_button(spec[0], spec[1], spec[2], spec[3], spec[4])
		b.pressed.connect(_on_action.bind(spec[0]))
		bar.add_child(b)
		_buttons[spec[0]] = b
		b.set_meta("label", spec[1])
		b.set_meta("key", spec[2])
		b.set_meta("accent", spec[3])
	_buttons["banish"].tooltip_text = "Remove the highlighted card from the pool for the rest of the run"
	_gold_label = Label.new()
	_gold_label.anchor_left = 0.5   # at the right end of the button row
	_gold_label.anchor_right = 0.5
	_gold_label.anchor_top = 0.26
	_gold_label.anchor_bottom = 0.26
	_gold_label.offset_left = 402.0
	_gold_label.offset_right = 402.0
	_gold_label.offset_top = CardView.CARD_SIZE.y + 38.0
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_gold_label.add_theme_font_size_override("font_size", 18)
	_gold_label.add_theme_color_override("font_color", GOLD)
	_gold_label.add_theme_color_override("font_outline_color", NAVY)
	_gold_label.add_theme_constant_override("outline_size", 6)
	_gold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_gold_label)

	Sim.level_up.connect(_on_level_up)
	Sim.cards_changed.connect(_on_cards_changed)
	Sim.levelups_cleared.connect(_on_cleared)
	Sim.chest_opened.connect(func(p, _i, _s): if p == Sim.local_player_id: _force_hide.call_deferred())   # a queued chest took over the pause
	Sim.pick_offered.connect(func(p, _k, _c): if p == Sim.local_player_id: _force_hide.call_deferred())   # ... or a shrine / augment pick
	Sim.pending_changed.connect(_on_cleared)   # co-op: our pick went through while teammates still choose
	if Sim.paused_for_levelup and not Sim.current_levelup(Sim.local_player_id).is_empty():
		var cur := Sim.current_levelup(Sim.local_player_id)
		_show(cur["player_id"], cur["level"], cur["cards"])

func _exit_tree() -> void:
	if Sim.level_up.is_connected(_on_level_up):
		Sim.level_up.disconnect(_on_level_up)
	if Sim.cards_changed.is_connected(_on_cards_changed):
		Sim.cards_changed.disconnect(_on_cards_changed)
	if Sim.levelups_cleared.is_connected(_on_cleared):
		Sim.levelups_cleared.disconnect(_on_cleared)
	if Sim.pending_changed.is_connected(_on_cleared):
		Sim.pending_changed.disconnect(_on_cleared)

func _on_level_up(pid: int, lvl: int, cards: Array) -> void:
	if pid == Sim.local_player_id:
		_show.call_deferred(pid, lvl, cards)

func _on_cards_changed(pid: int, lvl: int, cards: Array) -> void:
	if pid == Sim.local_player_id:
		_show.call_deferred(pid, lvl, cards, true)

func _on_cleared() -> void:
	_hide.call_deferred()

func _show(player_id: int, level: int, cards: Array, redraw := false) -> void:
	_player_id = player_id
	_locked = false
	_level = level
	if "--mixhand" in OS.get_cmdline_user_args():
		cards = _dev_mixed_hand() # dev only: display a spell upgrade, a passive and a new spell
	for c in _cards:
		c.queue_free()
	_cards.clear()
	if not redraw:
		KbdNav.arm()   # a WASD / Space still held from walking or the last pick must be released and pressed again
	_entries.clear()
	for c in cards:
		_entries.append(_stage_entry(c))
	_stage_on = GameSettings.spell_previews and _entries.any(func(e): return e["clip"] != "")
	_layout_rows(cards.size())
	for i in cards.size():
		var cv := CardView.new()
		(_row if i < _per_row else _row2).add_child(cv)
		cv.setup(i, cards[i], Sim.card_visual(cards[i]), _card_scale)
		cv.picked.connect(_on_picked)
		cv.focus_entered.connect(func():
			_focus_idx = i
			Sim.pick_highlight[_player_id] = i
			_stage_show(i))
		cv.pop_in(0.1 + i * 0.09)
		_cards.append(cv)
	var who := "%s  ·  " % Net.name_of(player_id) if Sim.players.size() > 1 else ""
	_subtitle.set_texts(who + "A/D choose  ·  Space select  ·  R reroll  ·  X skip  ·  B banish this card",
		who + "{DPAD_H} choose  ·  {A} select  ·  {X} reroll  ·  {Y} skip  ·  {RB} banish",
		who + "Tap a card to select it, tap it again to take it")
	visible = true
	var more := Sim.more_levelups(player_id)
	_more.visible = more > 0
	_more_label.text = "+%d MORE" % more
	_shown_at = Time.get_ticks_msec()
	if not redraw:
		_title.scale = Vector2.ONE * 0.5
		create_tween().tween_property(_title, "scale", Vector2.ONE, 0.3) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if TouchMode.enabled():
		_focus_idx = -1   # nothing selected yet: a mis-tap can never take a card (first tap selects, second picks)
		Sim.pick_highlight[_player_id] = mini(1, _cards.size() - 1)
		_stage_show(-1)
	else:
		_focus_idx = mini(1, _cards.size() - 1)
		Sim.pick_highlight[_player_id] = _focus_idx
		if not _cards.is_empty():
			_cards[_focus_idx].grab_focus()
	_refresh_buttons()

## Sizes and places the card rows for a hand of `n` cards: up to 3 at full size (as always), more shrink to fit the width
## (a gap of 28 shrinks with them), 8 or more go into two rows. The rows stay centred where the 3-card row sits.
func _layout_rows(n: int) -> void:
	_stage.visible = _stage_on
	if _stage_on:
		_layout_stage(n)
		return
	_row.offset_left = 0.0   # back to the full-width, centred rows
	_row.offset_right = 0.0
	_row2.offset_left = 0.0
	_row2.offset_right = 0.0
	var w := _root.size.x if _root.size.x > 0.0 else 1280.0
	var cw := CardView.CARD_SIZE.x
	var ch := CardView.CARD_SIZE.y
	var rows := 2 if n >= ROW2_FROM else 1
	_per_row = n if rows == 1 else ceili(n / 2.0)
	var s := 1.0
	if n > 3:
		var avail := w - SIDE_MARGIN * 2.0
		s = minf(1.0, avail / (_per_row * cw + (_per_row - 1) * 28.0))   # the 28 px gap shrinks with the cards
		if rows == 2:
			s = minf(s, 440.0 / (2.0 * ch + 12.0))
	_card_scale = s
	var gap := 28.0 if n <= 3 else clampf(28.0 * s, 8.0, 28.0)
	_row.add_theme_constant_override("separation", int(gap))
	_row2.add_theme_constant_override("separation", int(gap))
	var slot_h := ch * s
	var block_h := slot_h * rows + (12.0 if rows == 2 else 0.0)
	var top := (ch - block_h) / 2.0 if rows == 1 else -ch * 0.07   # one row: centred on the 3-card position; two rows: start a little higher
	_row.offset_top = top
	_row.offset_bottom = top + slot_h
	_row2.offset_top = top + slot_h + 12.0
	_row2.offset_bottom = _row2.offset_top + slot_h
	_row2.visible = rows == 2

## Spell previews on (design B, "fixed stage", art/ui_mockups/pv_B.html): the stage takes the right of the screen and the cards share the rest
## to its left, as large as fit: one row of up to 4, otherwise two rows (the first one the longer). Everything is measured from the
## screen size, the hand and the fixed place of the REROLL / SKIP / BANISH row, so the layout is the same whichever card has the focus.
func _layout_stage(n: int) -> void:
	var w := _root.size.x if _root.size.x > 0.0 else 1280.0
	var h := _root.size.y if _root.size.y > 0.0 else 720.0
	var cw := CardView.CARD_SIZE.x
	var ch := CardView.CARD_SIZE.y
	var stage_w := minf(438.0 if n <= 3 else 375.0, w * 0.36)
	var x0 := SIDE_MARGIN
	var x1 := w - STAGE_RIGHT - stage_w - STAGE_GAP
	var y0 := h * 0.165 + 56.0     # below the hint line (a lifted card rises 12 px)
	var y1 := h * 0.26 + ch + 20.0   # above the button row (it starts 26 px under the 3-card row)
	var s := 0.0
	var rows := 1
	for r in ([1, 2] if n >= 2 else [1]):
		var per := ceili(n / float(r))
		var fit := minf((x1 - x0) / (per * cw + (per - 1) * 28.0), ((y1 - y0) - (r - 1) * ROW_GAP) / (r * ch))
		fit = minf(fit, STAGE_CARD_MAX)
		if fit > s + 0.02:   # a second row only when it is clearly bigger
			s = fit
			rows = r
	_per_row = ceili(n / float(rows))
	_card_scale = s
	var gap := clampf(28.0 * s, 8.0, 28.0)
	_row.add_theme_constant_override("separation", int(gap))
	_row2.add_theme_constant_override("separation", int(gap))
	var slot_h := ch * s
	var block_h := slot_h * rows + (ROW_GAP if rows == 2 else 0.0)
	var mid := (y0 + y1) / 2.0 - 6.0
	var top := mid - block_h / 2.0 - h * 0.26   # the rows hang from 26 % of the height
	for row in [_row, _row2]:
		row.offset_left = x0
		row.offset_right = x1 - w
	_row.offset_top = top
	_row.offset_bottom = top + slot_h
	_row2.offset_top = top + slot_h + ROW_GAP
	_row2.offset_bottom = _row2.offset_top + slot_h
	_row2.visible = rows == 2
	_stage.fit(stage_w)
	var st_y := clampf(mid - _stage.size.y / 2.0, y0 - 8.0, y1 - _stage.size.y + 8.0)
	_stage.position = Vector2(w - STAGE_RIGHT - stage_w, st_y)

## What the stage shows when card `i` is focused: its clip and the one-line description for a spell with a recording; anything else
## (a tome, a boost, a fusion or evolution, a spell without a clip) its icon, name and text on the dim blank film.
func _stage_entry(card: Dictionary) -> Dictionary:
	var e := {"name": String(card["name"]), "line": String(card["desc"]), "clip": "", "icon": Sim.card_visual(card), "hint": ""}
	var t := String(card["type"])
	if t == "spell_new" or t == "spell_level" or t == "fusion" or t == "evolution":   # a fusion or evolution gets its clip as soon as one is recorded
		var id := String(card["id"])
		var d := Sim.spell_def(id)
		var about := String(card["desc"])   # what the spell does (an upgrade card's own text is only numbers)
		if t == "spell_new" or t == "spell_level":
			about = d.describe_new() if d != null else about
		var clip_line := String(SpellClipIndex.CLIPS[id].get("line", "")) if SpellPreview.has_clip(id) else ""
		if SpellPreview.has_clip(id):
			e["clip"] = id
			e["line"] = clip_line if clip_line != "" else about
		else:
			e["line"] = about
			e["hint"] = "No preview yet"
	return e

## Points the stage at card `i` (-1: nothing chosen yet on a touch screen).
func _stage_show(i: int) -> void:
	if not _stage_on:
		return
	if i < 0 or i >= _entries.size():
		var first: Dictionary = (_entries[0] as Dictionary).duplicate() if not _entries.is_empty() else {}
		first["name"] = "Choose a card"
		first["line"] = "Tap a card to select it."
		first["clip"] = ""
		first["hint"] = "Tap a card to see it in action"
		first["icon"] = {}
		_stage.show_entry(first)
		return
	_stage.show_entry(_entries[i])

## For tests and screenshots: what the stage is doing. {"on": the hand has a stage, "clip": the spell id on it ("" = blank),
## "playing": the footage is on screen}.
func preview_info() -> Dictionary:
	return {"on": _stage_on and visible, "clip": _stage.shown_clip() if _stage_on else "", "playing": _stage_on and _stage.is_playing()}

## Keyboard focus map: A/D (left/right) walk the cards (through the second row too), W/S hop between the rows and the charge buttons.
func _wire_focus() -> void:
	var n := _cards.size()
	var live: Array[Button] = []
	for k in ["reroll", "skip", "banish"]:
		if not (_buttons[k] as Button).disabled:
			live.append(_buttons[k])
	var per := mini(_per_row, n)
	for i in n:
		var c := _cards[i]
		c.focus_neighbor_left = _cards[maxi(i - 1, 0)].get_path()
		c.focus_neighbor_right = _cards[mini(i + 1, n - 1)].get_path()
		if i >= per and per > 0:   # second row: up goes to the card above
			c.focus_neighbor_top = _cards[i - per].get_path()
			c.focus_neighbor_bottom = (live[mini(i - per, live.size() - 1)] if not live.is_empty() else c).get_path()
		else:
			c.focus_neighbor_top = c.get_path()
			if i + per < n:
				c.focus_neighbor_bottom = _cards[i + per].get_path()
			else:
				c.focus_neighbor_bottom = (live[mini(i, live.size() - 1)] if not live.is_empty() else c).get_path()
	for j in live.size():
		var b := live[j]
		b.focus_neighbor_left = live[maxi(j - 1, 0)].get_path()
		b.focus_neighbor_right = live[mini(j + 1, live.size() - 1)].get_path()
		b.focus_neighbor_bottom = b.get_path()
		b.focus_neighbor_top = _cards[clampi(_focus_idx if _focus_idx >= 0 else 0, 0, n - 1)].get_path() if n > 0 else b.get_path()

## Dev (--mixhand): fixed mixed hand for screenshots. Display only; picks still go to the sim.
func _dev_mixed_hand() -> Array:
	return [
		{"type": "spell_level", "id": "bolt", "name": "Magic Bolt", "desc": "Damage 10 -> 14, Cooldown 0.7s -> 0.6s",
			"level": 3, "max_level": 5, "rarity": "rare"},
		{"type": "stat", "id": "move_speed", "name": "Swift Boots", "desc": "+10% move speed",
			"level": 2, "max_level": 5, "rarity": "common"},
		{"type": "spell_new", "id": "orbit", "name": "Arcane Orbit", "desc": "3 shards circle you, hitting for 9 damage.",
			"level": 1, "max_level": 5, "rarity": "epic"},
	]

func _force_hide() -> void:
	visible = false
	_more.visible = false
	_stage.clear()
	for c in _cards:
		c.queue_free()
	_cards.clear()

func _hide() -> void:
	if not Sim.current_levelup(Sim.local_player_id).is_empty():
		return # the next queued level-up already took over
	visible = false
	_more.visible = false
	_stage.clear()
	for c in _cards:
		c.queue_free()
	_cards.clear()

func _on_picked(index: int) -> void:
	if _locked or Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS:
		return
	_locked = true
	var offer: Dictionary = Sim.current_levelup(_player_id)
	var ok := Sim.apply_card(_player_id, index)   # sent first: the sim / co-op teammates never wait for the animation
	if ok and not offer.is_empty() and index < _cards.size():
		_play_pick_fx(index, offer["cards"][index])

## Select animation (scenes/ui/pick_fx.gd): the picked card flies to its HUD slot, the rest fade. Cards leave this panel.
func _play_pick_fx(index: int, card: Dictionary) -> void:
	if PickFx.skip():
		return
	var chosen: Control = _cards[index]
	var others: Array = _cards.filter(func(c): return c != chosen)
	_cards.clear()
	PickFx.play(self, chosen, others, card)

## A charge button in the Faceted gem style: dark navy pill, coloured outline, a small glyph, the key hint and a count badge.
func _make_action_button(id: String, label: String, key: String, accent: Color, pad_key := "") -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(244, 64 if TouchMode.enabled() else 54)
	b.focus_mode = Control.FOCUS_ALL # W/S (or up/down) from the cards reaches these; the focus look is the hover look, brighter
	b.add_theme_stylebox_override("normal", _pill(NAVY, accent, 3))
	b.add_theme_stylebox_override("hover", _pill(Color("#2d3262"), accent.lightened(0.25), 4))
	b.add_theme_stylebox_override("pressed", _pill(Color("#161934"), accent, 3))
	b.add_theme_stylebox_override("disabled", _pill(Color("#1a1d38"), accent.darkened(0.55), 3, false))
	b.add_theme_stylebox_override("focus", _pill(Color("#3a4080"), accent.lightened(0.6), 5))
	var g := Glyph.new()
	g.kind = id
	g.color = accent
	g.position = Vector2(18, 13)
	g.size = Vector2(28, 28)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(g)
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 56
	line.offset_right = -52
	line.add_theme_constant_override("separation", 8)
	line.alignment = BoxContainer.ALIGNMENT_BEGIN
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.name = "Caption"
	l.text = label
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 21)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(l)
	var hint := HintLine.new().setup(key, pad_key if pad_key != "" else key, "", 17 if pad_key != "" else 14)   # "R" on a keyboard, the pad button on a pad
	hint.align = HORIZONTAL_ALIGNMENT_LEFT
	hint.outline_size = 0
	hint.color = accent.lerp(Color.WHITE, 0.3)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if pad_key != "":
		hint.modulate.a = 0.9
	line.add_child(hint)
	b.add_child(line)
	var badge := PanelContainer.new()
	badge.name = "Badge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.anchor_left = 1.0
	badge.anchor_right = 1.0
	badge.offset_left = -50
	badge.offset_right = -10
	badge.offset_top = 13
	badge.offset_bottom = 41
	badge.add_theme_stylebox_override("panel", _pill(accent, NAVY, 2, false, 12))
	var bl := Label.new()
	bl.name = "Count"
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bl.add_theme_font_size_override("font_size", 16)
	bl.add_theme_color_override("font_color", NAVY)
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(bl)
	b.add_child(badge)
	return b

static func _pill(bg: Color, edge: Color, border: int, shadow := true, radius := 27) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(border)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.4)
		sb.shadow_size = 0
		sb.shadow_offset = Vector2(0, 4)
	return sb

## Small drawn icons for the three charge buttons: circular arrows, a skip arrow, a banned circle.
class Glyph extends Control:
	var kind := "reroll"
	var color := Color.WHITE
	func _draw() -> void:
		var c := size / 2.0
		match kind:
			"reroll":
				draw_arc(c, 10.0, deg_to_rad(-60.0), deg_to_rad(210.0), 24, color, 3.5)
				var tip := c + Vector2.from_angle(deg_to_rad(210.0)) * 10.0
				draw_colored_polygon(PackedVector2Array([tip + Vector2(-6, -2), tip + Vector2(4, -6), tip + Vector2(3, 5)]), color)
			"skip":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -9), c + Vector2(0, 0), c + Vector2(-11, 9)]), color)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-1, -9), c + Vector2(10, 0), c + Vector2(-1, 9)]), color)
			_:
				draw_arc(c, 10.5, 0.0, TAU, 28, color, 3.5)
				draw_line(c + Vector2(-7.5, 7.5), c + Vector2(7.5, -7.5), color, 3.5)

## Button captions carry the charges left in the badge; a spent charge greys the button out. Reroll and banish with no charge
## left show their gold price instead (gold badge) and stay usable while the team gold covers it.
func _refresh_buttons() -> void:
	var pl: PlayerState = Sim.players.get(_player_id)
	if pl == null:
		return
	var left := {"reroll": pl.rerolls_left, "skip": pl.skips_left, "banish": pl.banishes_left}
	var price := {"reroll": Sim.reroll_price(pl) if Sim.PROGRESSION.reroll_buy_cost > 0 else 0,
		"banish": Sim.banish_price(pl) if Sim.PROGRESSION.banish_buy_cost > 0 else 0}
	var buying := false
	for k in _buttons:
		var b: Button = _buttons[k]
		var badge := b.get_node("Badge") as PanelContainer
		var count := b.get_node("Badge/Count") as Label
		var accent: Color = b.get_meta("accent")
		var pay: bool = left[k] <= 0 and price.get(k, 0) > 0
		if pay:
			buying = true
			count.text = "%sg" % _thousands(price[k])
			b.disabled = Sim.gold < price[k]
			badge.add_theme_stylebox_override("panel", _pill(GOLD if not b.disabled else GOLD.darkened(0.45), NAVY, 2, false, 12))
			badge.offset_left = -(22.0 + 10.0 * count.text.length())
			b.tooltip_text = "No free %s left: buy one for %d gold (team gold %d)" % [k, price[k], Sim.gold]
		else:
			count.text = "x%d" % left[k]
			b.disabled = left[k] <= 0
			badge.add_theme_stylebox_override("panel", _pill(accent, NAVY, 2, false, 12))
			badge.offset_left = -50.0
			if k != "banish":
				b.tooltip_text = ""
		b.modulate.a = 0.5 if b.disabled else 1.0
	_gold_label.text = "Gold  %s" % _thousands(Sim.gold)
	_gold_label.visible = buying or Sim.gold > 0
	_wire_focus()

static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

func _on_action(what: String) -> void:
	if _locked or Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS:
		return
	if (_buttons[what] as Button).disabled:
		return
	_locked = Sim.net_client   # a network client waits for the host's new hand before the next action
	match what:
		"reroll":
			Audio.ui("reroll")
			Sim.reroll(_player_id)
		"skip":
			Audio.ui("skip")
			Sim.skip(_player_id)
		"banish":
			if _focus_idx < 0:   # touch: tap a card first, then BANISH
				_subtitle.set_texts("Tap the card you want to banish first")
				_locked = false
				return
			Audio.ui("banish")
			Sim.banish(_player_id, _focus_idx)
	if visible:
		_refresh_buttons.call_deferred()

func _input(event: InputEvent) -> void:
	if visible and event is InputEventJoypadButton and event.pressed:
		var act: String = {JOY_BUTTON_X: "reroll", JOY_BUTTON_Y: "skip", JOY_BUTTON_RIGHT_SHOULDER: "banish"}.get(event.button_index, "")
		if act != "":
			get_viewport().set_input_as_handled()
			_on_action(act)
		return
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_R, KEY_X, KEY_B:
			get_viewport().set_input_as_handled()
			_on_action({KEY_R: "reroll", KEY_X: "skip", KEY_B: "banish"}[event.keycode])
			return
	var i: int = event.keycode - KEY_1
	if i >= 0 and i < _cards.size():
		get_viewport().set_input_as_handled()
		_on_picked(i)
