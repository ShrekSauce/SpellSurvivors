class_name PickPanel
extends CanvasLayer
## The shrine blessing / augment picker (phase 5). Same look as the level-up cards (CardView), without the reroll /
## skip / banish charges: you take one of three. The sim is already paused (Sim.paused_for_levelup); this only shows
## Sim.pick_offered and answers with Sim.pick_card. Mouse, 1-3, arrows + Enter.

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const TEAL := Color("#4de0c0")
const GOLD := Color("#ffd23f")
const INPUT_GRACE_MS := 350

var _root: Control
var _row: HBoxContainer
var _title: Label
var _subtitle: Label
var _cards: Array[CardView] = []
var _player_id := 0
var _shown_at := 0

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
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.anchor_right = 1.0
	_title.anchor_top = 0.05
	_title.anchor_bottom = 0.05
	_title.grow_vertical = Control.GROW_DIRECTION_END
	_title.add_theme_font_size_override("font_size", 64)
	_title.add_theme_color_override("font_shadow_color", NAVY)
	_title.add_theme_constant_override("shadow_offset_y", 5)
	_title.add_theme_constant_override("outline_size", 16)
	_title.resized.connect(func(): _title.pivot_offset = _title.size / 2.0)
	_root.add_child(_title)
	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 22)
	_subtitle.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_subtitle.add_theme_color_override("font_outline_color", NAVY)
	_subtitle.add_theme_constant_override("outline_size", 6)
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
	Sim.pick_offered.connect(_on_offered)
	Sim.pick_taken.connect(func(p, _k, _c): if p == Sim.local_player_id: _hide.call_deferred())
	Sim.levelups_cleared.connect(func(): _hide.call_deferred())
	Sim.pending_changed.connect(func(): _hide.call_deferred())   # co-op: our pick went through while teammates still choose
	Sim.level_up.connect(func(p, _l, _c): if p == Sim.local_player_id: _force_hide.call_deferred())   # a queued level-up took over the pause
	Sim.chest_opened.connect(func(p, _i, _s): if p == Sim.local_player_id: _force_hide.call_deferred())
	if Sim.paused_for_levelup and not Sim.current_pick(Sim.local_player_id).is_empty():
		var cur := Sim.current_pick(Sim.local_player_id)
		_show(cur["player_id"], cur["pick"], cur["cards"])

func _exit_tree() -> void:
	if Sim.pick_offered.is_connected(_on_offered):
		Sim.pick_offered.disconnect(_on_offered)

func _on_offered(pid: int, kind: String, cards: Array) -> void:
	if pid == Sim.local_player_id:
		_show.call_deferred(pid, kind, cards)

func _show(player_id: int, kind: String, cards: Array) -> void:
	_player_id = player_id
	for c in _cards:
		c.queue_free()
	_cards.clear()
	KbdNav.arm()   # a WASD / Space still held from walking must be released and pressed again
	var shrine := kind == "shrine"
	_title.text = "SHRINE BLESSING" if shrine else "AUGMENT"
	var col := TEAL if shrine else GOLD
	_title.add_theme_color_override("font_color", col)
	_title.add_theme_color_override("font_outline_color", Color(col, 0.25))
	for i in cards.size():
		var cv := CardView.new()
		_row.add_child(cv)
		cv.setup(i, cards[i], Sim.card_visual(cards[i]))
		cv.picked.connect(_on_picked)
		cv.focus_entered.connect(func(): Sim.pick_highlight[_player_id] = i)
		cv.pop_in(0.1 + i * 0.09)
		_cards.append(cv)
	for i in _cards.size():
		_cards[i].focus_neighbor_left = _cards[maxi(i - 1, 0)].get_path()
		_cards[i].focus_neighbor_right = _cards[mini(i + 1, _cards.size() - 1)].get_path()
		_cards[i].focus_neighbor_top = _cards[i].get_path()
		_cards[i].focus_neighbor_bottom = _cards[i].get_path()
	_subtitle.text = ("%s  ·  " % Net.name_of(player_id) if Sim.players.size() > 1 else "") \
		+ ("A permanent boost for this run" if shrine else "Objective complete: an augment for one of your spells") \
		+ ("  ·  tap a card, tap again to take it" if TouchMode.enabled() else "  ·  A/D choose  ·  Space select  ·  1 / 2 / 3")
	visible = true
	_shown_at = Time.get_ticks_msec()
	_title.scale = Vector2.ONE * 0.5
	create_tween().tween_property(_title, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if not _cards.is_empty() and not TouchMode.enabled():
		_cards[mini(1, _cards.size() - 1)].grab_focus()

func _force_hide() -> void:
	if not Sim.current_pick(Sim.local_player_id).is_empty():
		return
	visible = false
	for c in _cards:
		c.queue_free()
	_cards.clear()

func _hide() -> void:
	if not Sim.current_pick(Sim.local_player_id).is_empty():
		return
	visible = false
	for c in _cards:
		c.queue_free()
	_cards.clear()

func _on_picked(index: int) -> void:
	if Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS:
		return
	_shown_at = Time.get_ticks_msec() + 100000   # once: a network pick is not instant (the next _show resets it)
	var offer: Dictionary = Sim.current_pick(_player_id)
	var ok := Sim.pick_card(_player_id, index)
	if ok and not offer.is_empty() and index < _cards.size() and not PickFx.skip():
		var chosen: Control = _cards[index]
		var others: Array = _cards.filter(func(c): return c != chosen)
		_cards.clear()
		PickFx.play(self, chosen, others, offer["cards"][index])

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var i: int = event.keycode - KEY_1
	if i >= 0 and i < _cards.size():
		get_viewport().set_input_as_handled()
		_on_picked(i)
