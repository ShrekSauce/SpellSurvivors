class_name ChestPanel
extends CanvasLayer
## The chest reveal. Shown while the sim is paused on a chest (Sim.chest_opened): the rewards (already applied by the sim)
## pop in as cards in the level-up card style, with a TAKE button. A click, Enter, Space or the button closes it via
## Sim.close_chest. Chest cards: 1 / 3 / 5 items; gold shows as a coin card.

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const GOLD := Color("#ffd23f")
const INPUT_GRACE_MS := 450
const SCALE_FOR := {1: 1.0, 2: 1.0, 3: 0.92, 4: 0.8, 5: 0.7}

var _root: Control
var _title: Label
var _subtitle: Label
var _row: Control
var _take: LiftButton
var _player_id := 0
var _shown_at := 0
var _cards: Array[Control] = []

func _ready() -> void:
	layer = 10
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(10 / 255.0, 12 / 255.0, 30 / 255.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_bg_input)
	_root.add_child(dim)

	_title = Label.new()
	_title.text = "TREASURE!"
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
	_root.add_child(_title)

	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 22)
	_subtitle.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_subtitle.add_theme_color_override("font_outline_color", NAVY)
	_subtitle.add_theme_constant_override("outline_size", 6)
	_subtitle.anchor_right = 1.0
	_subtitle.anchor_top = 0.155
	_subtitle.anchor_bottom = 0.155
	_root.add_child(_subtitle)

	_row = Control.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.anchor_right = 1.0
	_row.anchor_top = 0.235
	_row.anchor_bottom = 0.235
	_root.add_child(_row)

	_take = LiftButton.new().setup("TAKE", "ChunkyButtonGo", Vector2(260, 60), 30)
	_take.anchor_left = 0.5
	_take.anchor_right = 0.5
	_take.anchor_top = 0.92
	_take.anchor_bottom = 0.92
	_take.offset_left = -130
	_take.offset_right = 130
	_take.offset_top = -60
	_take.offset_bottom = 0
	_take.pressed.connect(_do_take)
	_root.add_child(_take)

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
	visible = false
	for c in _cards:
		c.queue_free()
	_cards.clear()

func _hide() -> void:
	if not Sim.current_chest(Sim.local_player_id).is_empty():
		return
	visible = false
	for c in _cards:
		c.queue_free()
	_cards.clear()

func _show(player_id: int, items: Array, source: String) -> void:
	_player_id = player_id
	for c in _cards:
		c.queue_free()
	_cards.clear()
	var n := items.size()
	var sc: float = SCALE_FOR.get(n, 0.7)
	var gap := 14.0 if n >= 5 else 24.0
	var cw := CardView.CARD_SIZE.x * sc
	var total := n * cw + (n - 1) * gap
	var view_w := 1280.0
	var x0 := (view_w - total) / 2.0
	for i in n:
		var slot: Control
		if items[i]["type"] == "gold":
			slot = _gold_card(items[i], sc)
		else:
			var cv := CardView.new()
			cv.size = CardView.CARD_SIZE
			cv.setup(i, items[i], Sim.card_visual(items[i]))
			cv.scale = Vector2.ONE * sc
			cv.picked.connect(func(_i): _do_take())
			cv.pop_in(0.15 + i * 0.12)
			slot = cv
		slot.position = Vector2(x0 + i * (cw + gap), 0)
		_row.add_child(slot)
		_cards.append(slot)
	_subtitle.text = "%s  ·  %s  ·  click or press Enter to take" % [
		"Gold chest" if source == "map" else "Elite chest", "%d upgrade%s" % [n, "" if n == 1 else "s"]]
	visible = true
	_shown_at = Time.get_ticks_msec()
	_title.scale = Vector2.ONE * 0.5
	create_tween().tween_property(_title, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_take.button.grab_focus()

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

func _do_take() -> void:
	if not visible or Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS:
		return
	_shown_at = Time.get_ticks_msec() + 100000   # once: a network close is not instant (the next _show resets it)
	Sim.close_chest(_player_id)

func _on_bg_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_do_take()

func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E]:
		get_viewport().set_input_as_handled()
		_do_take()
