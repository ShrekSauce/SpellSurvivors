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
var _toast: Label           # "FUSED!" / "EVOLVED!" banner
const SLOT_BIG := 48.0
const SLOT_SMALL := 38.0
const GOLD := Color("#ffd23f")
const PRISM := Color("#9fe8ff")
var _gold_label: Label
var _gold_shown := -1
var _wind_shown := -1
var _wind_icon: Control     # the revive core: lit while the player still has their second wind
var _warn: PanelContainer   # "SURROUNDED!" pill, shown while an encircle ring is about to spawn
# Boss bar (phase 4): name, hp bar with the two phase thresholds, and one pip per phase.
const BOSS_RED := Color("#e0301f")
const BOSS_DARK := Color("#3a0f0f")
var _boss_panel: PanelContainer
var _boss_name: Label
var _boss_bar: ProgressBar
var _boss_pips: Control
var _boss_phase := 0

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

	_warn = PanelContainer.new()
	_warn.theme_type_variation = "TitlePillLose"
	_warn.anchor_left = 0.5
	_warn.anchor_right = 0.5
	_warn.anchor_top = 0.2
	_warn.anchor_bottom = 0.2
	_warn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_warn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warn.resized.connect(func(): _warn.pivot_offset = _warn.size / 2.0)
	var wl := _label("TitleLabelLose")
	wl.text = "SURROUNDED!"
	_warn.add_child(wl)
	_warn.visible = false
	_root.add_child(_warn)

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

	_toast = Label.new()
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.anchor_top = 0.3
	_toast.anchor_bottom = 0.3
	_toast.add_theme_font_size_override("font_size", 96)
	_toast.add_theme_color_override("font_outline_color", Color("#202340"))
	_toast.add_theme_constant_override("outline_size", 22)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_toast.resized.connect(func(): _toast.pivot_offset = _toast.size / 2.0)
	_root.add_child(_toast)
	Sim.spell_fused.connect(func(_pid, _pos, id, _parents): _show_toast("FUSED!", Sim.spell_def(id).display_name, GOLD))
	Sim.spell_evolved.connect(func(_pid, _pos, id, _from): _show_toast("EVOLVED!", Sim.spell_def(id).display_name, PRISM))
	Sim.second_wind.connect(func(pid, _pos): if pid == local_player: _show_toast("SECOND WIND", "", Color("#8ff3ff")))
	Sim.boss_phase.connect(func(ph, _pos): _show_toast("ENRAGED!" if ph >= 2 else "THE KING CHARGES", "", Color("#ff6a3d")))
	Sim.objective_started.connect(func(k, _pos): _show_toast("OBJECTIVE", ObjectiveManager.NAMES[k], OBJ_GOLD, 56))
	Sim.objective_succeeded.connect(func(_k, _pos): _show_toast("OBJECTIVE DONE!", "", OBJ_TEAL, 56))
	Sim.objective_failed.connect(func(_k, _pos, reason): _show_toast("OBJECTIVE FAILED", reason, Color("#c9c9d9"), 56))
	Sim.shrine_charged.connect(func(_i, _pos, pid): if pid == local_player: _show_toast("SHRINE CHARGED", "", OBJ_TEAL, 56))
	Sim.curse_shrine_taken.connect(func(_i, _pos, pid, reward): if pid == local_player: _show_toast("CURSED", reward, Color("#c58bff"), 56))
	Sim.final_pressure_started.connect(func(): _show_toast("THE SHADES COME", "kill the King or run", Color("#ff5aa8")))

	_dev = _label("DevLabel")
	_dev.position = Vector2(20, 68 + SLOT_BIG + SLOT_SMALL + 24)
	_dev.visible = false
	_root.add_child(_dev)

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
		for f in [EnemyManager.BOSS_PHASE_1, EnemyManager.BOSS_PHASE_2]:
			var x: float = thr.size.x * f
			thr.draw_line(Vector2(x, 2), Vector2(x, thr.size.y - 2), Color(0, 0, 0, 0.75), 3.0))
	_boss_bar.add_child(thr)
	_root.add_child(_boss_panel)

## Three pips under the bar: lit up to the current phase.
func _draw_boss_pips() -> void:
	var w := _boss_pips.size.x
	for k in 3:
		var c := Vector2(w * 0.5 + (k - 1) * 30.0, 7.0)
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

## Big banner for a fusion / evolution: pops in, holds, floats up and fades.
func _show_toast(title: String, spell_name: String, color: Color, size := 96) -> void:
	_toast.add_theme_font_size_override("font_size", size)
	_toast.text = "%s\n%s" % [title, spell_name] if spell_name != "" else title
	_toast.add_theme_color_override("font_color", color)
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast.position.y = 0.0
	_toast.scale = Vector2.ONE * 0.3
	var tw := create_tween()
	tw.tween_property(_toast, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.6)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): _toast.visible = false)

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

func _process(_delta: float) -> void:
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
		_boss_name.text = String(bi.get("name", "Boss")).to_upper()
		_boss_bar.value = bi.get("frac", 1.0)
		var ph: int = bi.get("phase", 0)
		if ph != _boss_phase:
			_boss_phase = ph
			_boss_pips.queue_redraw()
	var wl_left := Sim.waves.encircle_warn_left
	_warn.visible = wl_left > 0.0
	if _warn.visible:
		# Chunky pop: slams in, then throbs and wobbles until the ring spawns.
		var t := Sim.waves.encircle_warn_left
		var age := 1.5 - t
		var pop := 1.0 + 0.5 * maxf(0.0, 1.0 - age * 6.0)
		_warn.scale = Vector2.ONE * (pop + 0.04 * sin(age * 14.0))
		_warn.rotation = deg_to_rad(-2.0 + 2.5 * sin(age * 11.0))
	if _dev.visible:
		_dev.text = "FPS %d\nEnemies %d  Kills %d\nSim %.2f ms  tick %d" % [
			Engine.get_frames_per_second(), Sim.enemies.count, Sim.enemies.kills,
			Sim.tick_usec / 1000.0, Sim.tick]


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
	_obj_name.text = om.kind_name().to_upper()
	_obj_detail.text = om.detail()
	_obj_bar.value = om.progress()
	_obj_bar.visible = not waiting
	# stack the boss bar under the banner when both are up
	_boss_panel.offset_top = 50 + _obj_panel.size.y + 6
	var p: PlayerState = Sim.players.get(local_player)
	var cam := get_viewport().get_camera_3d()
	if cam == null or p == null:
		return
	var world := Vector3(om.center.x, 1.0, om.center.y)
	var vp := get_viewport().get_visible_rect().size
	var behind := cam.is_position_behind(world)
	var sp := cam.unproject_position(world)
	var margin := 64.0
	var on_screen := not behind and sp.x > 8.0 and sp.x < vp.x - 8.0 and sp.y > 8.0 and sp.y < vp.y - 8.0
	_obj_arrow.visible = not on_screen
	_obj_arrow_dist.visible = not on_screen
	if on_screen:
		return
	var c := vp * 0.5
	var d := sp - c
	if behind:
		d = -d
	if d.length() < 1.0:
		d = Vector2.UP
	var top := 170.0   # keep the arrow clear of the banner
	var ky := ((vp.y * 0.5 - margin) if d.y > 0.0 else (vp.y * 0.5 - top)) / maxf(absf(d.y), 0.001)
	var k := minf((vp.x * 0.5 - margin) / maxf(absf(d.x), 0.001), ky)
	_obj_arrow_pos = c + d * k
	_obj_arrow_ang = d.angle()
	_obj_arrow.queue_redraw()
	_obj_arrow_dist.text = "%d m" % int(p.pos.distance_to(om.center))
	_obj_arrow_dist.position = _obj_arrow_pos - Vector2(20, -22) - d.normalized() * 8.0

func _draw_obj_arrow() -> void:
	var a := _obj_arrow_ang
	var f := Vector2.from_angle(a)
	var r := f.orthogonal()
	var tip := _obj_arrow_pos + f * 26.0
	var pts := PackedVector2Array([tip, _obj_arrow_pos - f * 14.0 + r * 20.0, _obj_arrow_pos - f * 6.0, _obj_arrow_pos - f * 14.0 - r * 20.0])
	var shadow := PackedVector2Array()
	for q in pts:
		shadow.append(q + Vector2(0, 3))
	_obj_arrow.draw_colored_polygon(shadow, Color(0, 0, 0, 0.35))
	_obj_arrow.draw_colored_polygon(pts, OBJ_GOLD)
	_obj_arrow.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color("#202340"), 3.0)
