class_name PickFx
extends CanvasLayer
## Select animation for the pick screens (level-up, shrine / augment). The pick is already sent to the sim when this
## starts; this only borrows the card controls from the closing panel: the chosen card punches + flashes in its
## rarity colour, then shrinks and flies to its HUD slot (which pops), the other cards fade and drop. ~0.35 s.
## Shared helper: PickFx.fly_to_slot() is reusable for the chest result cards.

const TOTAL := 0.36

var _fx_layer: LootFx

## True for runs that must not animate: headless, bots / autopick, any time-scale change.
static func skip() -> bool:
	if DisplayServer.get_name() == "headless" or not is_equal_approx(Engine.time_scale, 1.0):
		return true
	for a in OS.get_cmdline_user_args():
		if a == "--bot" or a.begins_with("--bot=") or a.begins_with("--bot-") or a == "--autopick" or a == "--autopick-owned" \
				or a == "--netbot" or a.begins_with("--netbot"):
			return true
	return false

## `host` is the closing panel (its parent gets the effect layer), `chosen` / `others` its CardViews, `card` the chosen
## card dictionary (finds the HUD slot). Cards are taken out of the panel, so the panel can hide at once.
static func play(host: Node, chosen: Control, others: Array, card: Dictionary) -> void:
	if skip() or chosen == null or not is_instance_valid(chosen) or host.get_parent() == null:
		return
	var fx := PickFx.new()
	fx.layer = 12
	host.get_parent().add_child(fx)
	fx._run(chosen, others, card)

func _run(chosen: Control, others: Array, card: Dictionary) -> void:
	var dim := ColorRect.new()
	dim.color = Color(10 / 255.0, 12 / 255.0, 30 / 255.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	create_tween().tween_property(dim, "color:a", 0.0, TOTAL * 0.8)
	_fx_layer = LootFx.new()
	add_child(_fx_layer)
	var col: Color = CardPalette.rarity(card)["color"]
	var tw := create_tween().set_parallel(true)
	for c in others:
		if not is_instance_valid(c):
			continue
		var r := _adopt(c)
		tw.tween_property(c, "position:y", r.position.y + 90.0, TOTAL * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(c, "modulate:a", 0.0, TOTAL * 0.7)
		tw.tween_property(c, "scale", Vector2.ONE * 0.9, TOTAL * 0.7)
	var rect := _adopt(chosen)
	var lit: Control = chosen.get("body") if chosen.get("body") != null else chosen   # the card art: it flashes white-hot
	_fx_layer.ring(rect.get_center(), col, 190.0, 0.4)
	_fx_layer.burst(rect.get_center(), col, 16, 380.0)
	var punch := create_tween().set_parallel(true)
	punch.tween_property(chosen, "scale", Vector2.ONE * 1.14, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	lit.modulate = col.lerp(Color.WHITE, 0.5) * 2.4
	punch.tween_property(lit, "modulate", Color.WHITE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	punch.tween_callback(func(): _fly(chosen, card, col)).set_delay(0.1)
	get_tree().create_timer(TOTAL + 0.9).timeout.connect(queue_free)

## Moves a card out of its panel into this layer, keeping its on-screen rectangle. Returns that rectangle.
func _adopt(c: Control) -> Rect2:
	var r := c.get_global_rect()
	if c.get_parent():
		c.get_parent().remove_child(c)
	add_child(c)
	c.release_focus()
	c.focus_mode = Control.FOCUS_NONE
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.pivot_offset = c.size / 2.0
	c.position = r.position
	return r

func _fly(c: Control, card: Dictionary, col: Color) -> void:
	if not is_instance_valid(c):
		return
	var slot := slot_for(card, get_tree())
	var from := c.position + c.size / 2.0
	var to := from + Vector2(0, -140)
	var end_scale := 0.12
	if slot != null:
		to = slot.get_global_rect().get_center()
		end_scale = clampf(slot.size.x / c.size.x, 0.08, 0.3)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(c, "position", to - c.size / 2.0, TOTAL - 0.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(c, "scale", Vector2.ONE * end_scale, TOTAL - 0.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(c, "modulate:a", 0.0 if slot == null else 0.5, TOTAL - 0.1).set_delay(0.12)
	tw.chain().tween_callback(func():
		c.visible = false
		_fx_layer.burst(to, col, 10 if slot != null else 26, 260.0 if slot != null else 420.0)
		var s := slot_for(card, get_tree())   # the HUD may have rebuilt its row since the flight started
		if s != null:
			pop(s))

## The HUD slot box a card ends up in (spell / tome row after the pick was applied), or null (no slot: sparkles instead).
static func slot_for(card: Dictionary, tree: SceneTree) -> Control:
	var hud: Hud = null
	for n in tree.current_scene.get_children() if tree.current_scene else []:
		if n is Hud:
			hud = n
	return hud.slot_for_card(card) if hud != null else null

## Small scale pop on a HUD slot.
static func pop(c: Control) -> void:
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * 1.4, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
