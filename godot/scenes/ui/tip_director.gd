class_name TipDirector
extends CanvasLayer
## First-run tip cards (core/tips.gd has the texts and the "seen" flags). One small HUD-style card, lower centre, one
## sentence and an icon: appears the first time something becomes relevant, fades after SHOW_TIME s or on a key / click /
## tap, never repeats. Tips wait while any overlay is up (pause, level-up, chest, shrine pick, end screen), so a card never
## covers a pick screen; they show to THIS machine's wizard only (Sim.local_player_id).
## Off for dev / test runs (Meta.suppressed: any game flag, bots, netbot) and headless; `--tips` forces it on in a dev run
## and `--tips-demo=id[,id]` shows those cards right away without remembering them (screenshots).

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const SHOW_TIME := 6.0
const GAP := 0.9            # seconds between two cards
const POLL := 0.2
const NEAR_CHEST := 7.0
const NEAR_SHRINE := 8.0
const STATS_AFTER := 120.0
const MOVE_KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]

var _root: Control
var _card: PanelContainer
var _icon: TextureRect
var _label: Label
var _active := false
var _demo: Array = []
var _is_demo := false
var _demo_at := 0.8
var _pending: Dictionary = {}      # tip id -> true, waiting for a free moment
var _showing := ""
var _shown_for := 0.0
var _gap_left := 0.5
var _poll_t := 0.0
var _move_from := Vector2.INF
var _tween: Tween

static func wanted() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var args := OS.get_cmdline_user_args()
	if "--tips" in args:
		return true
	for a in args:
		if a.begins_with("--tips-demo="):
			return true
	return Tips.enabled() and not Meta.suppressed

func _ready() -> void:
	layer = 4
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tips-demo="):
			_demo = Array(a.substr(12).split(",", false))
			_is_demo = true
	_active = wanted() and (Tips.enabled() or not _demo.is_empty() or "--tips" in OS.get_cmdline_user_args())
	if not _active:
		set_process(false)
		set_process_input(false)
		return
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	TouchMode.apply_safe(_root)
	_card = make_card()
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 1.0
	_card.anchor_bottom = 1.0
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.offset_bottom = -(96.0 if TouchMode.enabled() else 40.0)
	_card.modulate.a = 0.0
	_card.visible = false
	_root.add_child(_card)
	_icon = _card.get_meta("icon")
	_label = _card.get_meta("label")
	Sim.claim_telegraph.connect(func(p, _pos): if p == Sim.local_player_id: _want("claim"))
	Sim.xp_collected.connect(func(_p, _a, _b): _want("gems"))
	Sim.level_up.connect(_on_level_up)
	Sim.chest_opened.connect(func(p, _i, _s): if p == Sim.local_player_id: _want("chest"))
	Sim.objective_started.connect(func(_k, _p): _want("objective"))
	Sim.player_downed.connect(func(p, _pos): if p != Sim.local_player_id: _want("revive"))
	Sim.run_ended.connect(func(_s): _hide(true))
	Sim.run_restarted.connect(func():
		_pending.clear()
		_hide(true))

## A tip card (HudPill panel: icon + one wrapped sentence), also used by the main menu. meta "icon" / "label" hold the nodes.
static func make_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.theme = THEME
	card.theme_type_variation = "HudPill"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(44, 44)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var label := Label.new()
	label.theme_type_variation = "HudLabel"
	label.add_theme_font_size_override("font_size", 20)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(540, 0)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	card.set_meta("icon", icon)
	card.set_meta("label", label)
	return card

static func fill_card(card: PanelContainer, id: String) -> void:
	var d: Dictionary = Tips.DEFS.get(id, {})
	var tex := load("res://assets/icons/%s.png" % d.get("icon", "magic_bolt")) as Texture2D
	(card.get_meta("icon") as TextureRect).texture = tex
	(card.get_meta("label") as Label).text = Tips.text_for(id)

# ---------------------------------------------------------------- triggers

func _want(id: String) -> void:
	if _active and not _is_demo and not Tips.seen(id):
		_pending[id] = true

func _on_level_up(p: int, _lvl: int, cards: Array) -> void:
	if p != Sim.local_player_id:
		return
	_want("pick")   # shown after this pick closes (the pick screen is full)
	for c in cards:
		if c.get("type", "") == "fusion":
			_want("fuse_offer")
		elif c.get("type", "") == "evolution":
			_want("evolve")

func _poll() -> void:
	var pl: PlayerState = Sim.players.get(Sim.local_player_id)
	if pl == null or pl.drop_left > 0.0 or not pl.alive:
		return
	var t := Sim.run_time()
	if t > 1.2:
		_want("move")
	if t > STATS_AFTER:
		_want("stats")
	for s in pl.spells:
		if s.level >= s.def.max_level:
			_want("fuse")
			for e in Sim.PROGRESSION.evolution_pool:
				if e.evolves_from == s.def.id:
					_want("evolve")
	for i in Sim.chests.count:
		if Sim.chests.opened[i] == 0 and Sim.chests.pos[i].distance_to(pl.pos) < NEAR_CHEST:
			_want("chest")
	for i in Sim.shrines.count:
		if Sim.shrines.used[i] == 0 and Sim.shrines.pos[i].distance_to(pl.pos) < NEAR_SHRINE:
			_want("shrine" if Sim.shrines.kind[i] == ShrineManager.Kind.CHARGE else "curse_shrine")

func _blocked() -> bool:
	return Sim.paused or Sim.paused_for_levelup or Sim.run_state != Sim.RunState.RUNNING or get_tree().paused

# ---------------------------------------------------------------- showing

func _process(delta: float) -> void:
	if not _active:
		return
	if not _is_demo:
		_poll_t -= delta
		if _poll_t <= 0.0:
			_poll_t = POLL
			if not _blocked():
				_poll()
	elif _showing == "" and not _demo.is_empty():
		_demo_at -= delta
		if _demo_at <= 0.0:
			_present(_demo.pop_front())
	if _showing != "":
		_card.visible = _is_demo or not _blocked()
		if not _blocked():
			_shown_for += delta
			var pl: PlayerState = Sim.players.get(Sim.local_player_id)
			if _showing == "move" and pl != null and _shown_for > 2.5 and _move_from != Vector2.INF and pl.pos.distance_to(_move_from) > 5.0:
				_hide(false)   # they walked: the tip did its job
			elif _shown_for >= SHOW_TIME:
				_hide(false)
		return
	_gap_left -= delta
	if _gap_left > 0.0 or _pending.is_empty() or _blocked():
		return
	var best := ""
	var best_i := 999
	for id in _pending:
		var i := Tips.ORDER.find(id)
		if i >= 0 and i < best_i:
			best = id
			best_i = i
	if best != "":
		_pending.erase(best)
		if not Tips.seen(best):
			_present(best)

func _present(id: String) -> void:
	_showing = id
	_shown_for = 0.0
	var pl: PlayerState = Sim.players.get(Sim.local_player_id)
	_move_from = pl.pos if pl != null else Vector2.INF
	fill_card(_card, id)
	_card.visible = true
	_card.reset_size()
	if not _is_demo:
		Tips.mark(id)
	if _tween:
		_tween.kill()
	_card.modulate.a = 0.0
	_card.pivot_offset = _card.size / 2.0
	_card.scale = Vector2(0.92, 0.92)
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_card, "modulate:a", 1.0, 0.25)
	_tween.tween_property(_card, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _hide(instant: bool) -> void:
	if _card == null or _showing == "":
		return
	_showing = ""
	_gap_left = GAP
	if _tween:
		_tween.kill()
	if instant:
		_card.modulate.a = 0.0
		_card.visible = false
		return
	_tween = create_tween()
	_tween.tween_property(_card, "modulate:a", 0.0, 0.3)
	_tween.tween_callback(func(): if _showing == "": _card.visible = false)

## A key / click / tap / pad button dismisses the card. Never consumed (the game still sees it), movement keys do not count.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		Tips.pad_active = true
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch:
		Tips.pad_active = false
	if _showing == "" or _shown_for < 0.6 or _is_demo:
		return
	var press := false
	if event is InputEventKey:
		press = event.pressed and not event.echo and not MOVE_KEYS.has(event.physical_keycode) and not MOVE_KEYS.has(event.keycode)
	elif event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventJoypadButton:
		press = event.is_pressed()
	if press:
		_hide(false)

# ---------------------------------------------------------------- main menu: the shop tip

## After the first finished run the menu shows the "spend your gold in the SHOP" card once (Meta.lifetime counts banked runs).
## `parent` is a full-rect menu Control: the card inherits its visibility, so it waits out the opening cutscene by itself.
static func menu_tip(parent: Control) -> void:
	var demo := OS.get_cmdline_user_args().has("--tips-demo=shop")
	if not demo and (not wanted() or Meta.suppressed or Meta.lifetime.get("runs", 0) < 1 or Tips.seen("shop")):
		return
	if demo and DisplayServer.get_name() == "headless":
		return
	var mt := MenuTip.new()
	mt.demo = demo
	parent.add_child(mt)

class MenuTip extends Control:
	var demo := false
	var _card: PanelContainer
	var _t := 0.0
	var _shown := false

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card = TipDirector.make_card()
		TipDirector.fill_card(_card, "shop")
		_card.anchor_left = 0.5
		_card.anchor_right = 0.5
		_card.anchor_top = 1.0
		_card.anchor_bottom = 1.0
		_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_card.offset_bottom = -(60.0 if TouchMode.enabled() else 14.0)
		_card.modulate.a = 0.0
		add_child(_card)

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or get_parent().modulate.a < 0.99:
			return
		_t += delta
		if not _shown and _t > 0.6:
			_shown = true
			if not demo:
				Tips.mark("shop")
			_card.pivot_offset = _card.size / 2.0
			create_tween().tween_property(_card, "modulate:a", 1.0, 0.3)
		elif _shown and _t > 0.6 + SHOW_TIME:
			_shown = false
			set_process(false)
			var tw := create_tween()
			tw.tween_property(_card, "modulate:a", 0.0, 0.3)
			tw.tween_callback(queue_free)

	func _input(event: InputEvent) -> void:
		if _shown and _t > 2.0 and not demo and (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventJoypadButton \
				or (event is InputEventKey and event.pressed and not event.echo)) and event.is_pressed():
			_shown = false
			set_process(false)
			var tw := create_tween()
			tw.tween_property(_card, "modulate:a", 0.0, 0.3)
			tw.tween_callback(queue_free)
