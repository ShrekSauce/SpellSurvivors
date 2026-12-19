class_name Hud
extends CanvasLayer
## In-game HUD: XP bar, level pill, run timer, HP bar, and the loadout (4 spell + 4 tome slots as small
## icon boxes with their levels). F3 toggles a small dev overlay.

const THEME := preload("res://scenes/ui/chunky_theme.tres")

var local_player: int:   # the wizard this machine controls (co-op: not always 0)
	get: return Sim.local_player_id
var _root: Control
var _xp: ProgressBar
var _level: Label
var _timer: Label
var _hp: ProgressBar
var _dev: Label
var _hp_flash_box: StyleBoxFlat
var _spell_row: HBoxContainer
var _tome_row: HBoxContainer
var _loadout_sig := ""
var _glows: Array = []      # [Panel, hint] recipe glow rings around loadout slots, pulsed in _process
var _banner: RunBanner      # the single in-run text slot (fusions, objectives, boss, Shades...)
var _boss_seen := false
# objective banner texts live in ObjectiveManager.TEXT (per kind, the light is themed per map)
const BOSS_ARRIVAL := {"Brute King": "The Brute King wakes", "Hollow Sexton": "The Hollow Sexton rings his bell"}
const SLOT_BIG := 48.0
const SLOT_SMALL := 38.0
const GOLD := Color("#ffd23f")
const PRISM := Color("#9fe8ff")
var _gold_label: Label
var _gold_shown := -1
var _wind_shown := -1
var _wind_icon: Control     # the revive core: lit while the player still has their second wind
# Boss bar (phase 4): name, hp bar with the two phase thresholds, and one pip per phase.
const BOSS_RED := Color("#e0301f")
const BOSS_DARK := Color("#3a0f0f")
var _boss_panel: PanelContainer
var _boss_name: Label
var _boss_bar: ProgressBar
var _boss_pips: Control
var _boss_phase := 0
var _boss_shield := false
var _boss_fill_box: StyleBoxFlat
var _boss_shield_box: StyleBoxFlat

func _ready() -> void:
	layer = 1
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	TouchMode.apply_safe(_root)   # keep clear of notches / rounded corners

	_xp = _bar("XpBar")
	_xp.anchor_right = 1.0
	_xp.offset_bottom = 10

	var pill := PanelContainer.new()
	pill.theme_type_variation = "HudPill"
	pill.position = Vector2(20, 22)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level = _label("HudLabel")
	pill.add_child(_level)
	_root.add_child(pill)

	_timer = _label("HudMono")
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer.anchor_right = 1.0
	_timer.offset_top = 16
	_root.add_child(_timer)

	_hp = _bar("HpBar")
	_hp.anchor_left = 1.0
	_hp.anchor_right = 1.0
	_hp.offset_left = -240
	_hp.offset_right = -20
	_hp.offset_top = 26
	_hp.offset_bottom = 48

	_hp_flash_box = StyleBoxFlat.new()
	_hp_flash_box.bg_color = Color(1.0, 0.92, 0.92)
	_hp_flash_box.set_corner_radius_all(9)
	_hp.pivot_offset = Vector2(220, 11)

	# Gold (this run's chest money) and the second-wind core, under the HP bar.
	var gpill := PanelContainer.new()
	gpill.theme_type_variation = "HudPill"
	gpill.anchor_left = 1.0
	gpill.anchor_right = 1.0
	gpill.offset_right = -20
	gpill.offset_top = 58
	gpill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	gpill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grow := HBoxContainer.new()
	grow.add_theme_constant_override("separation", 8)
	grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gpill.add_child(grow)
	_wind_icon = Control.new()
	_wind_icon.custom_minimum_size = Vector2(26, 26)
	_wind_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wind_icon.tooltip_text = "Second wind"
	_wind_icon.draw.connect(_draw_core)
	grow.add_child(_wind_icon)
	var coin := Control.new()
	coin.custom_minimum_size = Vector2(26, 26)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin.draw.connect(func():
		coin.draw_circle(Vector2(13, 13), 12.0, Color("#222222"))
		coin.draw_circle(Vector2(13, 13), 10.0, GOLD)
		coin.draw_arc(Vector2(13, 13), 6.0, 0.0, TAU, 20, Color("#c98f1a"), 2.0))
	grow.add_child(coin)
	_gold_label = _label("HudLabel")
	_gold_label.text = "0"
	grow.add_child(_gold_label)
	_root.add_child(gpill)

	_build_boss_bar()
	_build_objective_ui()

	_spell_row = HBoxContainer.new()
	_spell_row.position = Vector2(20, 68)
	_spell_row.add_theme_constant_override("separation", 6)
	_spell_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_spell_row)
	_tome_row = HBoxContainer.new()
	_tome_row.position = Vector2(20, 68 + SLOT_BIG + 8)
	_tome_row.add_theme_constant_override("separation", 6)
	_tome_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_tome_row)
	var ability_chip := AbilityChip.new()   # Dash / Blink cooldown, right of the tome row; hides itself unless the tome is held
	ability_chip.position = Vector2(20 + Sim.PROGRESSION.tome_slots * (SLOT_SMALL + 6.0) + 4.0, 68 + SLOT_BIG + 8)
	_root.add_child(ability_chip)

	_banner = RunBanner.new()
	_root.add_child(_banner)
	Sim.run_restarted.connect(func(): _banner.clear(); _boss_seen = false)   # PLAY AGAIN keeps this HUD: nothing from the last run may linger
	Sim.spell_fused.connect(func(pid, _pos, id, _parents): if pid == local_player: _banner.show_text("Fused: " + Sim.spell_def(id).display_name, "A spell slot is free again", GOLD, "fuse", 2))
	Sim.spell_evolved.connect(func(pid, _pos, id, _from): if pid == local_player: _banner.show_text("Evolved: " + Sim.spell_def(id).display_name, "", PRISM, "evolve", 2))
	Sim.second_wind.connect(func(pid, _pos): if pid == local_player: _banner.show_text("Second wind", "Back on your feet", Color("#8ff3ff"), "core", 2))
	# An objective is not on the map until somebody finds it: the first banner only says to go and look (not where, not what),
	# the second names the task once a player has reached it. The timed hunt is found at once and skips the first.
	Sim.objective_started.connect(func(k, _pos): if k != ObjectiveManager.Kind.HUNT: _banner.show_text("Something is stirring", "Go and look for it", OBJ_GOLD, "eye", 1, 2.0))
	Sim.objective_engaged.connect(func(k, _pos): _banner.show_text(ObjectiveManager.banner_title(k, Sim.objectives.grave()), ObjectiveManager.banner_hint(k, Sim.objectives.grave()), OBJ_GOLD, "flag", 2, 2.0))
	Sim.objective_succeeded.connect(func(k, _pos): _banner.show_text(ObjectiveManager.banner_won(k, Sim.objectives.grave()), "Claim your reward", OBJ_TEAL, "check", 1))
	Sim.objective_failed.connect(func(k, _pos, reason): if reason != "cancelled": _banner.show_text(ObjectiveManager.banner_lost(k, reason, Sim.objectives.grave()), "", Color("#c9c9d9"), "cross", 1))
	Sim.curse_shrine_taken.connect(_on_curse_taken)
	Sim.pickup_collected.connect(_on_pickup_cue)
	Sim.gold_collected.connect(_on_gold_cue)
	Sim.map_event_started.connect(_on_map_event_started)
	Sim.map_event_ended.connect(_on_map_event_ended)
	Sim.endless_started.connect(func(): _banner.show_text("Endless", "Waves grow every minute; the run ends when you fall", Color("#c58bff"), "crown", 2, 2.6))
	Sim.final_pressure_started.connect(func(): _banner.show_text("The Shades are hunting you", "Fell the King, or run", Color("#ff5aa8"), "eye", 3, 2.2))

	_dev = _label("DevLabel")
	_dev.position = Vector2(20, 68 + SLOT_BIG + SLOT_SMALL + 24)
	_dev.visible = false
	_root.add_child(_dev)

const GOBLIN_TAUNTS := ["Too slow, wizards", "Catch me next time", "Nice try, pointy hats", "Better luck next run"]

func _on_map_event_started(k: int, _pos: Vector2, _dur: float) -> void:
	if k == MapEventManager.Kind.GOLD_RUSH:
		_banner.show_text("Gold rush", "Everything you fell sheds extra coin", GOLD, "core", 1, 2.2)
	else:
		_banner.show_text("A treasure goblin", "Run it down before it escapes", GOLD, "crown", 1, 2.2)

func _on_map_event_ended(k: int, pos: Vector2, outcome: int) -> void:
	if k != MapEventManager.Kind.TREASURE_GOBLIN:
		return
	if outcome == MapEventManager.Outcome.KILLED:
		_banner.show_text("The goblin falls", "A chest and a pile of gold", GOLD, "check", 1)
	else:
		_banner.show_text("The goblin escapes", "\"" + GOBLIN_TAUNTS[int(absf(pos.x + pos.y * 7.0)) % GOBLIN_TAUNTS.size()] + "\"", Color("#c9c9d9"), "cross", 1)

func _build_boss_bar() -> void:
	_boss_panel = PanelContainer.new()
	_boss_panel.theme_type_variation = "HudPill"
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_top = 50
	_boss_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_child(v)
	_boss_name = _label("HudLabel")
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name.add_theme_color_override("font_color", Color("#ffd9c9"))
	v.add_child(_boss_name)
	_boss_bar = ProgressBar.new()
	_boss_bar.custom_minimum_size = Vector2(420, 16)
	_boss_bar.show_percentage = false
	_boss_bar.max_value = 1.0
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = BOSS_DARK
	bg.border_color = Color("#222222")
	bg.set_border_width_all(3)
	bg.set_corner_radius_all(9)
	var fill := StyleBoxFlat.new()
	fill.bg_color = BOSS_RED
	fill.set_corner_radius_all(7)
	_boss_bar.add_theme_stylebox_override("background", bg)
	_boss_bar.add_theme_stylebox_override("fill", fill)
	_boss_fill_box = fill
	_boss_shield_box = fill.duplicate()
	_boss_shield_box.bg_color = Color("#8fb6d8")
	v.add_child(_boss_bar)
	_boss_pips = Control.new()
	_boss_pips.custom_minimum_size = Vector2(420, 14)
	_boss_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_pips.draw.connect(_draw_boss_pips)
	v.add_child(_boss_pips)
	# Phase thresholds drawn over the bar (at 66% and 33% of its width), on a child so they sit above the fill.
	var thr := Control.new()
	thr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	thr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thr.draw.connect(func():
		for k in range(1, EnemyManager.BOSS_PHASES):   # the gates between phases: a phase is an equal quarter of the bar
			var x: float = thr.size.x * (1.0 - float(k) / EnemyManager.BOSS_PHASES)
			thr.draw_line(Vector2(x, 2), Vector2(x, thr.size.y - 2), Color(0, 0, 0, 0.75), 3.0))
	_boss_bar.add_child(thr)
	_root.add_child(_boss_panel)

## One pip per boss phase under the bar: lit up to the current phase.
func _draw_boss_pips() -> void:
	var w := _boss_pips.size.x
	for k in EnemyManager.BOSS_PHASES:
		var c := Vector2(w * 0.5 + (k - (EnemyManager.BOSS_PHASES - 1) * 0.5) * 30.0, 7.0)
		var on := k <= _boss_phase
		_boss_pips.draw_circle(c, 7.0, Color("#222222"))
		_boss_pips.draw_circle(c, 5.0, BOSS_RED if on else Color(1, 1, 1, 0.16))
		if on and k == _boss_phase:
			_boss_pips.draw_circle(c, 2.2, Color("#ffe3c2"))

## One loadout slot: icon box + level badge. `def_icon` null = an empty slot outline.
func _slot(side: float, shape: String, color: Color, tex: Texture2D, text: String, maxed: bool, empty: bool,
		hint := "", tier := "base", augments: Array = []) -> Control:
	var w := Control.new()
	w.custom_minimum_size = Vector2(side, side)
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := PanelContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(9)
	sb.set_border_width_all(3)
	if empty:
		sb.bg_color = Color(0, 0, 0, 0.3)
		sb.border_color = Color(1, 1, 1, 0.22)
	else:
		sb.bg_color = Color.WHITE
		sb.border_color = GOLD if maxed else Color("#222222")
	sb.set_content_margin_all(3)
	box.add_theme_stylebox_override("panel", sb)
	if hint != "" and not empty:
		var ring := Panel.new()
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ring.offset_left = -5
		ring.offset_top = -5
		ring.offset_right = 5
		ring.offset_bottom = 5
		var rs := StyleBoxFlat.new()
		rs.bg_color = Color(0, 0, 0, 0)
		rs.set_corner_radius_all(12)
		rs.set_border_width_all(4)
		rs.border_color = GOLD if hint.begins_with("fusion") else PRISM
		ring.add_theme_stylebox_override("panel", rs)
		w.add_child(ring)
		_glows.append([rs, hint])
	if tier == "fusion":
		sb.border_color = GOLD
		sb.set_border_width_all(4)
	elif tier == "evolved":
		sb.border_color = PRISM
		sb.set_border_width_all(4)
	w.add_child(box)
	if not empty:
		var icon := IconView.new()
		icon.shape = shape
		icon.color = color
		icon.texture = tex
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(icon)
		var l := _label("HudLabel")
		l.text = text
		l.add_theme_font_size_override("font_size", 15)
		l.add_theme_constant_override("outline_size", 6)
		l.add_theme_color_override("font_color", GOLD if maxed else Color.WHITE)
		l.anchor_left = 1.0
		l.anchor_right = 1.0
		l.anchor_top = 1.0
		l.anchor_bottom = 1.0
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		l.offset_right = -3
		l.offset_bottom = 1
		w.add_child(l)
		if tier != "tome" and side >= SLOT_BIG:
			var pips := AugPips.new()
			pips.setup(augments, 16.0, "")
			pips.position = Vector2(1, side - 17)
			w.add_child(pips)
	return w

## The loadout slot box that holds `card`'s spell / tome (after the pick was applied), or null. Used by PickFx.
func slot_for_card(card: Dictionary) -> Control:
	var p: PlayerState = Sim.players.get(local_player)
	if p == null:
		return null
	var id := str(card.get("spell_id", card.get("id", "")))
	if card.get("type", "") == "stat":
		var i := p.tome_ids().find(card.get("id", ""))
		return _tome_row.get_child(i) as Control if i >= 0 and i < _tome_row.get_child_count() else null
	for k in p.spells.size():
		if p.spells[k].def.id == id and k < _spell_row.get_child_count():
			return _spell_row.get_child(k) as Control
	if card.get("type", "") in ["fusion", "evolution"] and not p.spells.is_empty():
		return _spell_row.get_child(p.spells.size() - 1) as Control
	return null

## Rebuilds the two icon rows when the loadout (ids / levels) changed.
func _update_loadout(p: PlayerState) -> void:
	var sig := ""
	for sp in p.spells:
		sig += "%s:%d:%s," % [sp.def.id, sp.level, ",".join(sp.augments)]
	sig += "|"
	var hints := Sim.recipe_hints(p)
	sig += str(hints) + "|"
	for id in p.tome_ids():
		sig += "%s:%d," % [id, p.stat_levels[id]]
	if sig == _loadout_sig:
		return
	_loadout_sig = sig
	for c in _spell_row.get_children():
		c.queue_free()
	for c in _tome_row.get_children():
		c.queue_free()
	_glows.clear()
	for k in Sim.PROGRESSION.spell_slots:
		if k < p.spells.size():
			var sp := p.spells[k]
			_spell_row.add_child(_slot(SLOT_BIG, sp.def.icon_shape, sp.def.color, sp.def.icon,
				str(sp.level), sp.level >= sp.def.max_level, false, hints.get(sp.def.id, ""), sp.def.tier(), sp.augments))
		else:
			_spell_row.add_child(_slot(SLOT_BIG, "", Color.WHITE, null, "", false, true))
	var tomes := p.tome_ids()
	for k in Sim.PROGRESSION.tome_slots:
		if k < tomes.size():
			var d := Sim.stat_def(tomes[k])
			var lv: int = p.stat_levels[tomes[k]]
			_tome_row.add_child(_slot(SLOT_SMALL, d.icon_shape, d.color, d.icon, str(lv), lv >= d.max_level, false,
				hints.get("tome:" + d.id, "")))
		else:
			_tome_row.add_child(_slot(SLOT_SMALL, "", Color.WHITE, null, "", false, true))

## The revive core icon: a gold diamond with a bright centre while the second wind is available, an empty outline after.
func _draw_core() -> void:
	var p: PlayerState = Sim.players.get(local_player)
	var has_core := p != null and p.second_wind_left > 0
	var c := Vector2(13, 13)
	var d := PackedVector2Array([c + Vector2(0, -12), c + Vector2(11, 0), c + Vector2(0, 12), c + Vector2(-11, 0)])
	_wind_icon.draw_colored_polygon(d, Color("#222222"))
	var inner := PackedVector2Array([c + Vector2(0, -9), c + Vector2(8, 0), c + Vector2(0, 9), c + Vector2(-8, 0)])
	_wind_icon.draw_colored_polygon(inner, Color("#8ff3ff") if has_core else Color(1, 1, 1, 0.12))
	if has_core:
		_wind_icon.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -4), c + Vector2(3, 0), c + Vector2(0, 4), c + Vector2(-3, 0)]), Color.WHITE)

func set_dev_visible(v: bool) -> void:
	_dev.visible = v

func _bar(variation: String) -> ProgressBar:
	var b := ProgressBar.new()
	b.theme_type_variation = variation
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(b)
	return b

func _label(variation: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		_dev.visible = not _dev.visible

## Co-op shared loot cues (2026-12-18): a heart, magnet or coin that a teammate picked up far from you pulses the matching bit of the HUD
## (no text). The chest and shrine picks announce themselves with their own pick screens.
const CUE_FAR := 10.0       # a pickup this far from your wizard (or taken by somebody else) counts as "not mine"
const CUE_TIME := 0.9
var _cue := {"hp": 0.0, "xp": 0.0, "gold": 0.0}

func _on_pickup_cue(kind: String, _pos: Vector2, pid: int) -> void:
	if pid == local_player or Sim.players.size() < 2:
		return
	if kind == "food" and Sim.PROGRESSION.coop_share_pickups:
		_cue["hp"] = CUE_TIME
	elif kind == "magnet":
		_cue["xp"] = CUE_TIME

func _on_gold_cue(pos: Vector2, _amount: int) -> void:
	var me: PlayerState = Sim.players.get(local_player)
	if me != null and Sim.players.size() > 1 and me.pos.distance_to(pos) > CUE_FAR:
		_cue["gold"] = CUE_TIME

func _on_curse_taken(_i: int, _pos: Vector2, pid: int, reward: String) -> void:
	var coop := Sim.players.size() > 1
	if not coop and pid != local_player:
		return
	var team := coop and (reward == "gold" or Sim.PROGRESSION.coop_share_chests)   # the curse is for everybody; so is its reward when shared
	var who := "Everyone found " if team else ("You found " if pid == local_player else "A teammate found ")
	_banner.show_text("The curse takes hold", "Tougher foes, richer loot. " + who + ("a chest" if reward == "chest" else "gold"), Color("#c58bff"), "curse", 1)

func _process(delta: float) -> void:
	_update_cues(delta)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.007)
	for g in _glows:   # ready recipes pulse, one-step-away ones glow softly
		var c: Color = g[0].border_color
		c.a = (0.45 + 0.55 * pulse) if not (g[1] as String).ends_with("_near") else 0.28
		g[0].border_color = c
	var pr := Sim.progress
	_xp.max_value = pr.xp_to_next
	_xp.value = pr.xp
	_level.text = "Lv %d" % pr.level
	var secs := int(Sim.tick * Sim.tick_dt)
	_timer.text = "%02d:%02d" % [secs / 60, secs % 60]
	if Sim.endless:   # past the boss: the clock keeps counting and the extra time is shown beside it
		var es := maxi(secs - int(Sim.endless_from), 0)
		_timer.text += "   +%d:%02d endless" % [es / 60, es % 60]
	var p: PlayerState = Sim.players.get(local_player)
	if Sim.gold != _gold_shown:
		_gold_shown = Sim.gold
		_gold_label.text = str(Sim.gold)
	if p:
		var wl: int = p.second_wind_left
		if wl != _wind_shown:
			_wind_shown = wl
			_wind_icon.queue_redraw()
		_update_loadout(p)
		_hp.max_value = p.max_hp
		_hp.value = p.hp
		# Hurt feedback: the fill flashes near-white and the bar pops slightly.
		var flash := p.hurt_flash / PlayerState.HURT_FLASH_TIME
		if flash > 0.0:
			_hp.add_theme_stylebox_override("fill", _hp_flash_box)
		else:
			_hp.remove_theme_stylebox_override("fill")
		_hp.scale = Vector2.ONE * (1.0 + 0.08 * flash)
	_update_objective()
	var bi := Sim.enemies.boss_info
	var show_boss := not bi.is_empty() and Sim.run_state == Sim.RunState.RUNNING
	_boss_panel.visible = show_boss
	if show_boss:
		var shielded: bool = bi.get("shield", false)
		_boss_name.text = String(bi.get("name", "Boss")).to_upper() + ("   SHIELDED" if shielded else "")
		_boss_bar.value = bi.get("frac", 1.0)
		if shielded != _boss_shield:   # a pale fill while no damage lands (between phases, or a phase's hit points are spent)
			_boss_shield = shielded
			if shielded:
				_boss_bar.add_theme_stylebox_override("fill", _boss_shield_box)
			else:
				_boss_bar.add_theme_stylebox_override("fill", _boss_fill_box)
		var ph: int = bi.get("phase", 0)
		if ph != _boss_phase:
			_boss_phase = ph
			_boss_pips.queue_redraw()
	if show_boss and not _boss_seen:
		Pad.rumble(0.35, 0.8, 0.6)   # a boss arrives (controller vibration setting)
		var bn := String(bi.get("name", ""))
		_banner.show_text("%s returns" % bn if Sim.endless else BOSS_ARRIVAL.get(bn, "%s arrives" % bn), "stronger than before" if Sim.endless else "", Color("#ff6a3d"), "bell" if bn == "Hollow Sexton" else "crown", 3, 2.2)
	_boss_seen = show_boss
	var slot_y := 50.0   # under the timer, or under the boss bar / objective panel when one is up
	if _boss_panel.visible:
		slot_y = _boss_panel.position.y + _boss_panel.size.y + 10.0
	elif _obj_panel.visible:
		slot_y = _obj_panel.position.y + _obj_panel.size.y + 10.0
	_banner.top_y = slot_y
	if _dev.visible:
		_dev.text = "FPS %d\nEnemies %d  Kills %d\nSim %.2f ms  tick %d" % [
			Engine.get_frames_per_second(), Sim.enemies.count, Sim.enemies.kills,
			Sim.tick_usec / 1000.0, Sim.tick]


func _update_cues(delta: float) -> void:
	for k in _cue:
		_cue[k] = maxf(0.0, _cue[k] - delta)
	var th: float = _cue["hp"] / CUE_TIME
	_hp.modulate = Color.WHITE.lerp(Color(0.65, 1.45, 0.8), th * th)
	var tx: float = _cue["xp"] / CUE_TIME
	_xp.modulate = Color.WHITE.lerp(Color(1.5, 1.5, 1.7), tx * tx)
	var tg: float = _cue["gold"] / CUE_TIME
	_gold_label.pivot_offset = _gold_label.size * 0.5
	_gold_label.scale = Vector2.ONE * (1.0 + 0.35 * tg)
	_gold_label.modulate = Color.WHITE.lerp(Color(1.4, 1.2, 0.5), tg)

# ---------------------------------------------------------------- team objective banner + pointer (phase 5)

const OBJ_GOLD := Color("#ffd23f")
const OBJ_TEAL := Color("#4de0c0")

var _obj_panel: PanelContainer
var _obj_name: Label
var _obj_detail: Label
var _obj_bar: ProgressBar
var _obj_arrow: Control
var _obj_arrow_dist: Label
var _obj_arrow_pos := Vector2.ZERO
var _obj_arrow_ang := 0.0

func _build_objective_ui() -> void:
	_obj_panel = PanelContainer.new()
	_obj_panel.theme_type_variation = "HudPill"
	_obj_panel.anchor_left = 0.5
	_obj_panel.anchor_right = 0.5
	_obj_panel.offset_top = 50
	_obj_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_obj_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_panel.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_panel.add_child(v)
	_obj_name = _label("HudLabel")
	_obj_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_obj_name.add_theme_color_override("font_color", OBJ_GOLD)
	v.add_child(_obj_name)
	_obj_detail = _label("HudLabel")
	_obj_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_obj_detail.add_theme_font_size_override("font_size", 16)
	_obj_detail.add_theme_color_override("font_color", Color("#e9fff9"))
	v.add_child(_obj_detail)
	_obj_bar = ProgressBar.new()
	_obj_bar.custom_minimum_size = Vector2(360, 12)
	_obj_bar.show_percentage = false
	_obj_bar.max_value = 1.0
	_obj_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	bg.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = OBJ_GOLD
	fill.set_corner_radius_all(6)
	_obj_bar.add_theme_stylebox_override("background", bg)
	_obj_bar.add_theme_stylebox_override("fill", fill)
	v.add_child(_obj_bar)
	_root.add_child(_obj_panel)
	_obj_arrow = Control.new()
	_obj_arrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_obj_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_arrow.draw.connect(_draw_obj_arrow)
	_obj_arrow.visible = false
	_root.add_child(_obj_arrow)
	_obj_arrow_dist = _label("HudLabel")
	_obj_arrow_dist.add_theme_font_size_override("font_size", 15)
	_obj_arrow_dist.add_theme_color_override("font_color", OBJ_GOLD)
	_obj_arrow_dist.visible = false
	_root.add_child(_obj_arrow_dist)

func _update_objective() -> void:
	var om := Sim.objectives
	var show := om != null and om.state != ObjectiveManager.State.NONE and Sim.run_state == Sim.RunState.RUNNING
	_obj_panel.visible = show
	if not show:
		_obj_arrow.visible = false
		_obj_arrow_dist.visible = false
		_boss_panel.offset_top = 50
		return
	var waiting := om.state == ObjectiveManager.State.WAITING
	_obj_name.text = "SOMETHING IS STIRRING" if waiting else om.kind_name().to_upper()   # the kind is a secret until somebody finds it
	_obj_detail.text = om.detail()
	_obj_bar.value = om.progress()
	_obj_bar.visible = not waiting
	# stack the boss bar under the banner when both are up
	_boss_panel.offset_top = 50 + _obj_panel.size.y + 6
	var p: PlayerState = Sim.players.get(local_player)
	var cam := get_viewport().get_camera_3d()
	if cam == null or p == null:
		return
	var vp := get_viewport().get_visible_rect().size
	_obj_arrows.clear()
	for t in om.pointer_targets(p.pos, local_player):   # one arrow per thing that is off screen (the shards, the rifts...)
		var tp: Vector2 = t[0]
		var world := Vector3(tp.x, 1.0, tp.y)
		var behind := cam.is_position_behind(world)
		var sp := cam.unproject_position(world)
		var margin := 64.0
		if not behind and sp.x > 8.0 and sp.x < vp.x - 8.0 and sp.y > 8.0 and sp.y < vp.y - 8.0:
			continue
		var c := vp * 0.5
		var d := sp - c
		if behind:
			d = -d
		if d.length() < 1.0:
			d = Vector2.UP
		var top := 170.0   # keep the arrow clear of the banner
		var ky := ((vp.y * 0.5 - margin) if d.y > 0.0 else (vp.y * 0.5 - top)) / maxf(absf(d.y), 0.001)
		var k := minf((vp.x * 0.5 - margin) / maxf(absf(d.x), 0.001), ky)
		_obj_arrows.append({"pos": c + d * k, "ang": d.angle(), "text": "%d m" % int(p.pos.distance_to(tp)),
			"col": OBJ_ARROW_COLORS.get(t[1], OBJ_GOLD), "big": t[1] == "main" or t[1] == "pedestal" or t[1] == "orb"})
	_obj_arrow.visible = not _obj_arrows.is_empty()
	_obj_arrow_dist.visible = false
	_obj_arrow.queue_redraw()

const OBJ_ARROW_COLORS := {"main": Color("#ffd23f"), "rift": Color("#c58bff"), "orb": Color("#f2b8ff"), "pedestal": Color("#4de0c0"), "shard": Color("#5ff0ff")}
var _obj_arrows: Array = []   # off-screen pointers this frame: {pos, ang, text, col, big}

func _draw_obj_arrow() -> void:
	var font := _obj_arrow.get_theme_font("font", "Label")
	for ar in _obj_arrows:
		var pos: Vector2 = ar.pos
		var f := Vector2.from_angle(ar.ang)
		var r := f.orthogonal()
		var sc := 1.0 if ar.big else 0.72
		var tip := pos + f * 26.0 * sc
		var pts := PackedVector2Array([tip, pos - f * 14.0 * sc + r * 20.0 * sc, pos - f * 6.0 * sc, pos - f * 14.0 * sc - r * 20.0 * sc])
		var shadow := PackedVector2Array()
		for q in pts:
			shadow.append(q + Vector2(0, 3))
		_obj_arrow.draw_colored_polygon(shadow, Color(0, 0, 0, 0.35))
		_obj_arrow.draw_colored_polygon(pts, ar.col)
		_obj_arrow.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color("#202340"), 3.0)
		var tw := font.get_string_size(ar.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var tpos: Vector2 = pos - f * (14.0 * sc + 14.0) + Vector2(-tw * 0.5, 6.0)
		_obj_arrow.draw_string_outline(font, tpos, ar.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color("#202340"))
		_obj_arrow.draw_string(font, tpos, ar.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ar.col)
