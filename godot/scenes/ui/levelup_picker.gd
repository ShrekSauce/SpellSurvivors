class_name LevelUpPicker
extends CanvasLayer
## Shows the active Sim level-up as three cards. The sim is already paused
## (Sim.paused_for_levelup); this only displays and sends the choice back via
## Sim.apply_card. Mouse, keyboard (arrows/Enter, 1-3) and gamepad (D-pad/A) work.
## Under the cards: REROLL (R), SKIP (X) and BANISH (B, removes the highlighted card from the pool for the run).
## WASD: A/D move between the cards, W/S hop between the cards and these buttons, Space takes (core/kbd_nav.gd).
## Gamepad: D-pad / left stick walk the cards, A takes, X = reroll, Y = skip, right bumper = banish the highlighted card.

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const INPUT_GRACE_MS := 350 # ignore picks right after showing, so mashing keys can't skip it

var _root: Control
var _row: HBoxContainer
var _title: Label
var _subtitle: HintLine
var _cards: Array[CardView] = []
var _player_id := 0
var _level := 1
var _buttons: Dictionary = {}   # "reroll" | "skip" | "banish" -> Button
var _focus_idx := 0             # the card the mouse / keyboard highlights (what BANISH targets)
var _shown_at := 0
var _locked := false            # a pick was sent: ignore input until the next hand shows (a network pick is not instant)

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

	var bar := HBoxContainer.new()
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
	_buttons["banish"].tooltip_text = "Remove the highlighted card from the pool for the rest of the run"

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
	for i in cards.size():
		var cv := CardView.new()
		_row.add_child(cv)
		cv.setup(i, cards[i], Sim.card_visual(cards[i]))
		cv.picked.connect(_on_picked)
		cv.focus_entered.connect(func():
			_focus_idx = i
			Sim.pick_highlight[_player_id] = i)
		cv.pop_in(0.1 + i * 0.09)
		_cards.append(cv)
	var who := "%s  ·  " % Net.name_of(player_id) if Sim.players.size() > 1 else ""
	_subtitle.set_texts(who + "A/D choose  ·  Space select  ·  R reroll  ·  X skip  ·  B banish this card",
		who + "{DPAD_H} choose  ·  {A} select  ·  {X} reroll  ·  {Y} skip  ·  {RB} banish",
		who + "Tap a card to select it, tap it again to take it")
	visible = true
	_shown_at = Time.get_ticks_msec()
	if not redraw:
		_title.scale = Vector2.ONE * 0.5
		create_tween().tween_property(_title, "scale", Vector2.ONE, 0.3) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if TouchMode.enabled():
		_focus_idx = -1   # nothing selected yet: a mis-tap can never take a card (first tap selects, second picks)
		Sim.pick_highlight[_player_id] = mini(1, _cards.size() - 1)
	else:
		_focus_idx = mini(1, _cards.size() - 1)
		Sim.pick_highlight[_player_id] = _focus_idx
		if not _cards.is_empty():
			_cards[_focus_idx].grab_focus()
	_refresh_buttons()

## Keyboard focus map: A/D (left/right) walk the cards, W/S hop between the cards and the charge buttons.
func _wire_focus() -> void:
	var n := _cards.size()
	var live: Array[Button] = []
	for k in ["reroll", "skip", "banish"]:
		if not (_buttons[k] as Button).disabled:
			live.append(_buttons[k])
	for i in n:
		var c := _cards[i]
		c.focus_neighbor_left = _cards[maxi(i - 1, 0)].get_path()
		c.focus_neighbor_right = _cards[mini(i + 1, n - 1)].get_path()
		c.focus_neighbor_top = c.get_path()
		c.focus_neighbor_bottom = (live[mini(i, live.size() - 1)] if not live.is_empty() else c).get_path()
	for j in live.size():
		var b := live[j]
		b.focus_neighbor_left = live[maxi(j - 1, 0)].get_path()
		b.focus_neighbor_right = live[mini(j + 1, live.size() - 1)].get_path()
		b.focus_neighbor_bottom = b.get_path()
		b.focus_neighbor_top = _cards[clampi(_focus_idx, 0, n - 1)].get_path() if n > 0 else b.get_path()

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
	for c in _cards:
		c.queue_free()
	_cards.clear()

func _hide() -> void:
	if not Sim.current_levelup(Sim.local_player_id).is_empty():
		return # the next queued level-up already took over
	visible = false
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
	b.custom_minimum_size = Vector2(214, 64 if TouchMode.enabled() else 54)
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

## Button captions carry the charges left in the badge; a spent charge greys the button out.
func _refresh_buttons() -> void:
	var pl: PlayerState = Sim.players.get(_player_id)
	if pl == null:
		return
	var left := {"reroll": pl.rerolls_left, "skip": pl.skips_left, "banish": pl.banishes_left}
	for k in _buttons:
		var b: Button = _buttons[k]
		(b.get_node("Badge/Count") as Label).text = "x%d" % left[k]
		b.disabled = left[k] <= 0
		b.modulate.a = 0.5 if b.disabled else 1.0
	_wire_focus()

func _on_action(what: String) -> void:
	if _locked or Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS:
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
