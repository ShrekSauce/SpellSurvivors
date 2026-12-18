class_name EndScreen
extends CanvasLayer
## End-of-run screen ("Spell breakdown"): run stats on the left, damage per spell
## on the right, TRY/PLAY AGAIN and MAIN MENU below. Reads Sim.run_summary().
## Co-op scoreboard (per-player columns) is M2; the data is already per player.

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const DEFEAT_DELAY := 1.3   # let the death animation play before covering it
const VICTORY_DELAY := 0.6
const INPUT_GRACE_MS := 500 # ignore clicks right after showing

var primary_button: Button
var secondary_button: Button
var _root: Control
var _title: PanelContainer
var _title_label: Label
var _subtitle: Label
var _stats_box: VBoxContainer
var _bars_box: VBoxContainer
var _left: PanelContainer
var _right: PanelContainer
var _buttons: HBoxContainer
var _shown_at := 0
var _banner: PanelContainer      # meta: "NEW WIZARD UNLOCKED" (hidden unless a run unlocked something)
var _banner_label: Label

func _ready() -> void:
	layer = 20
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	_title = PanelContainer.new()
	_title.anchor_left = 0.5
	_title.anchor_right = 0.5
	_title.anchor_top = 0.06
	_title.anchor_bottom = 0.06
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title.rotation = deg_to_rad(-2.0)
	_title.resized.connect(func(): _title.pivot_offset = _title.size / 2.0)
	_title_label = Label.new()
	_title.add_child(_title_label)
	_root.add_child(_title)

	_subtitle = Label.new()
	_subtitle.theme_type_variation = "EndSubtitle"
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.anchor_right = 1.0
	_subtitle.anchor_top = 0.18
	_subtitle.anchor_bottom = 0.18
	_root.add_child(_subtitle)

	_banner = PanelContainer.new()
	var bst := StyleBoxFlat.new()
	bst.bg_color = Color("#ffd23f")
	bst.set_corner_radius_all(999)
	bst.set_border_width_all(3)
	bst.border_color = Color("#202340")
	bst.shadow_color = Color("#202340")
	bst.shadow_offset = Vector2(0, 4)
	bst.shadow_size = 1
	bst.content_margin_left = 26
	bst.content_margin_right = 26
	bst.content_margin_top = 4
	bst.content_margin_bottom = 4
	_banner.add_theme_stylebox_override("panel", bst)
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_top = 0.205
	_banner.anchor_bottom = 0.205
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.resized.connect(func(): _banner.pivot_offset = _banner.size / 2.0)
	_banner_label = Label.new()
	_banner_label.add_theme_font_size_override("font_size", 24)
	_banner_label.add_theme_color_override("font_color", Color("#202340"))
	_banner.add_child(_banner_label)
	_banner.visible = false
	_root.add_child(_banner)

	_stats_box = VBoxContainer.new()
	_left = _make_panel("RUN STATS", _stats_box, 0.05, 0.45)
	_bars_box = VBoxContainer.new()
	_bars_box.add_theme_constant_override("separation", 12)
	_right = _make_panel("DAMAGE BY SPELL", _bars_box, 0.49, 0.95)

	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 28)
	_buttons.anchor_right = 1.0
	_buttons.anchor_top = 0.84
	_buttons.anchor_bottom = 0.84
	_root.add_child(_buttons)
	primary_button = _button("TRY AGAIN", "ChunkyButtonGo")
	secondary_button = _button("MAIN MENU", "ChunkyButton")
	primary_button.pressed.connect(_restart)
	secondary_button.pressed.connect(_to_menu)

	Sim.run_ended.connect(_on_run_ended)
	Sim.run_restarted.connect(_hide)

func _exit_tree() -> void:
	if Sim.run_ended.is_connected(_on_run_ended):
		Sim.run_ended.disconnect(_on_run_ended)
	if Sim.run_restarted.is_connected(_hide):
		Sim.run_restarted.disconnect(_hide)

func _make_panel(heading: String, box: VBoxContainer, left: float, right: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "EndPanel"
	p.anchor_left = left
	p.anchor_right = right
	p.anchor_top = 0.27
	p.anchor_bottom = 0.27
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	var h := Label.new()
	h.text = heading
	h.theme_type_variation = "PanelHeading"
	v.add_child(h)
	v.add_child(box)
	p.add_child(v)
	p.set_meta("heading", h)
	_root.add_child(p)
	return p

func _button(text: String, variation: String) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_ALL
	_buttons.add_child(b)
	return b

func _on_run_ended(state: int) -> void:
	await get_tree().create_timer(DEFEAT_DELAY if state == Sim.RunState.DEFEAT else VICTORY_DELAY).timeout
	if Sim.run_state == state: # not restarted meanwhile
		_show(Sim.run_summary())

func _hide() -> void:
	visible = false
	_clear(_stats_box)
	_clear(_bars_box)

func _restart() -> void:
	if Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS:
		return
	if Net.is_active():
		Net.back_to_lobby()   # co-op PLAY AGAIN: everyone back to the lobby (host only; clients wait)
		return
	Sim.restart()

func _to_menu() -> void:
	if Time.get_ticks_msec() - _shown_at < INPUT_GRACE_MS:
		return
	if Net.is_active():
		Net.last_message = ""
		Net.leave(false)
	Sim.enter_idle() # clean, frozen sim: no players, no enemies, no ticking in the menu
	get_tree().change_scene_to_file("res://scenes/ui/menu/main_menu.tscn")

func _show(s: Dictionary) -> void:
	var win: bool = s["state"] == Sim.RunState.VICTORY
	_title.theme_type_variation = "TitlePill" if win else "TitlePillLose"
	_title_label.theme_type_variation = "TitleLabel" if win else "TitleLabelLose"
	var endless: bool = s.get("endless", false)   # the win was banked at the boss and the run went on (2026-12-18)
	var boss: String = s.get("boss_name", "") if s.get("boss_name", "") != "" else "Brute King"
	_title_label.text = "ENDLESS OVER" if endless else ("VICTORY!" if win else "DEFEATED")
	primary_button.text = "PLAY AGAIN" if win else "TRY AGAIN"
	var t := _mmss(s["time"])
	if endless:
		var past := _mmss(float(s.get("endless_time", 0.0)))
		if s["killer_type"] >= 0:
			var foe: String = Sim.enemies.defs[s["killer_type"]].display_name
			_subtitle.text = "Fell to %s %s at %s, %s past the %s" % ["an" if foe.substr(0, 1).to_lower() in ["a", "e", "i", "o", "u"] else "a", foe, t, past, boss]
		else:
			_subtitle.text = "Fell at %s, %s past the %s" % [t, past, boss]
	elif win and s.get("boss_killed", false):
		_subtitle.text = "The %s fell at %s" % [boss, t]
	elif win:
		_subtitle.text = "Survived " + t
	elif s["killer_type"] >= 0:
		_subtitle.text = "Fell at %s to a %s" % [t, Sim.enemies.defs[s["killer_type"]].display_name]
	else:
		_subtitle.text = "Fell at " + t

	_clear(_stats_box)
	var rows := [["Kills", _fmt(s["kills"])], ["Level", str(s["level"])],
		["Damage dealt", _fmt(roundi(s["damage_dealt"]))],
		["Damage taken", _fmt(roundi(s["damage_taken"]))]]
	if endless:
		var extra: Array = [["Past the boss", _mmss(float(s.get("endless_time", 0.0)))]]
		if int(s.get("endless_bosses", 0)) > 0:
			extra.append(["Bosses felled again", str(int(s["endless_bosses"]))])
		var best := float(s.get("best_endless", 0.0))
		var fresh_best: bool = not Meta.suppressed and Meta.last_result.get("new_best_endless", false)
		if best > 0.0:
			extra.append(["Best endless", _mmss(best) + ("  new best" if fresh_best else "")])
		rows = extra + rows
	var gp: Dictionary = s.get("gold_parts", {})   # where the gold came from (kills / levels / time / win bonus)
	for gk in [["kills", "Gold: kills"], ["level", "Gold: levels"], ["time", "Gold: time survived"], ["win", "Gold: victory bonus"]]:
		if endless and gk[0] != "win":
			continue   # (an endless run has more rows above; the total below still includes every part)
		if int(gp.get(gk[0], 0)) > 0:
			rows.append([gk[1], "+%s" % _fmt(int(gp[gk[0]]))])
	rows.append(["Gold earned", "%s gold" % _fmt(s["gold"]) + ("" if Meta.suppressed else " banked")])
	_show_banner()
	for i in rows.size():
		_stats_box.add_child(_stat_row(rows[i][0], rows[i][1], i < rows.size() - 1))

	_clear(_bars_box)
	if Net.is_active():
		_coop_board(s)
	else:
		_spell_bars(s)

	KbdNav.arm()   # WASD / Space held while the run ended must not retry instantly
	visible = true
	_shown_at = Time.get_ticks_msec()
	_animate_in()
	primary_button.grab_focus()

## Meta: names the wizards this run unlocked (Meta banks the gold and checks the unlocks when the run ends).
func _show_banner() -> void:
	var fresh: Array = Meta.last_result.get("unlocked", []) if not Meta.suppressed else []
	var skins: Array = Meta.last_result.get("skins", []) if not Meta.suppressed else []
	_banner.visible = not fresh.is_empty() or not skins.is_empty()
	if _banner.visible:
		Audio.ui("ui_unlock")
	if not _banner.visible:
		return
	var parts: Array = []
	if not fresh.is_empty():
		parts.append("NEW WIZARD UNLOCKED:  " + ", ".join(fresh.map(func(w): return WizardDef.by_id(w).display_name)))
	if not skins.is_empty():
		parts.append("NEW SKIN:  " + ", ".join(skins.map(func(s): return SkinDefs.display_name(s))))   # the Wardrobe holds it
	_banner_label.text = "   ·   ".join(parts)
	_banner.scale = Vector2.ONE * 0.4
	create_tween().tween_property(_banner, "scale", Vector2.ONE, 0.35) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.5)

## Co-op (M2): the right panel is the team scoreboard (kills and damage per player); PLAY AGAIN is the host's call.
func _coop_board(s: Dictionary) -> void:
	(_right.get_meta("heading") as Label).text = "TEAM"
	var per: Dictionary = s.get("per_player", {})
	var ids := per.keys()
	ids.sort()
	var top := 1.0
	for id in ids:
		top = maxf(top, float(per[id].get("damage_dealt", 0.0)))
	var head := HBoxContainer.new()
	for t in [["PLAYER", 190], ["KILLS", 90], ["DAMAGE", 0]]:
		var l := Label.new()
		l.text = t[0]
		l.theme_type_variation = "StatName"
		l.custom_minimum_size = Vector2(t[1], 0)
		if t[1] == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(l)
	_bars_box.add_child(head)
	for id in ids:
		var d: Dictionary = per[id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var chip := ColorRect.new()
		chip.color = Net.color_of(int(id))
		chip.custom_minimum_size = Vector2(12, 26)
		row.add_child(chip)
		var n := Label.new()
		var wiz := WizardDef.by_id(String(d.get("wizard", "")))
		n.text = "%s · %s" % [d.get("name", Net.name_of(int(id))), wiz.display_name if wiz else ""]
		n.theme_type_variation = "SpellName"
		n.custom_minimum_size = Vector2(168, 0)
		n.clip_text = true
		row.add_child(n)
		var k := Label.new()
		k.text = _fmt(int(d.get("kills", 0)))
		k.theme_type_variation = "SpellValue"
		k.custom_minimum_size = Vector2(80, 0)
		row.add_child(k)
		var bar := ProgressBar.new()
		bar.theme_type_variation = "SpellBar"
		bar.show_percentage = false
		bar.max_value = top
		bar.value = float(d.get("damage_dealt", 0.0))
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 20)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := StyleBoxFlat.new()
		fill.bg_color = Net.color_of(int(id))
		fill.set_corner_radius_all(6)
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		var v := Label.new()
		var dmg := float(d.get("damage_dealt", 0.0))
		v.text = "%.1fk" % (dmg / 1000.0) if dmg >= 1000.0 else str(roundi(dmg))
		v.theme_type_variation = "SpellValue"
		v.custom_minimum_size = Vector2(70, 0)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(v)
		_bars_box.add_child(row)
	primary_button.text = "PLAY AGAIN" if Net.is_host() else "HOST DECIDES"
	primary_button.disabled = not Net.is_host()
	secondary_button.text = "LEAVE"

func _spell_bars(s: Dictionary) -> void:
	(_right.get_meta("heading") as Label).text = "DAMAGE BY SPELL"
	var by_spell: Dictionary = s["damage_by_spell"]
	for id in Sim.players[Sim.players.keys()[0]].spells.map(func(sp): return sp.def.id):
		if not by_spell.has(id):
			by_spell[id] = 0.0 # owned but never hit anything
	var ids := by_spell.keys().filter(func(id): return Sim.spell_def(id) != null) # "bomb" / "second_wind" have no card
	ids.sort_custom(func(a, b): return by_spell[a] > by_spell[b])
	var top := 0.0
	for id in ids:
		top = maxf(top, by_spell[id])
	for id in ids:
		_bars_box.add_child(_spell_bar(id, by_spell[id], top))

func _animate_in() -> void:
	_title.scale = Vector2.ONE * 0.5
	create_tween().tween_property(_title, "scale", Vector2.ONE, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var i := 0
	for n in [_left, _right, _buttons]:
		n.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(0.12 + i * 0.1)
		tw.tween_property(n, "modulate:a", 1.0, 0.2)
		i += 1

func _stat_row(name: String, value: String, line: bool) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	var n := Label.new()
	n.text = name
	n.theme_type_variation = "StatName"
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val := Label.new()
	val.text = value
	val.theme_type_variation = "StatValue"
	row.add_child(n)
	row.add_child(val)
	v.add_child(row)
	if line:
		var sep := ColorRect.new()
		sep.color = Color("#e6e6e6")
		sep.custom_minimum_size = Vector2(0, 2)
		v.add_child(sep)
	return v

func _spell_bar(id: String, dmg: float, top: float) -> Control:
	var def := Sim.spell_def(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var box := PanelContainer.new()
	box.theme_type_variation = "IconBoxSmall"
	var icon := IconView.new()
	icon.shape = def.icon_shape
	icon.color = def.color
	icon.texture = def.icon
	icon.custom_minimum_size = Vector2(34, 34)
	box.add_child(icon)
	row.add_child(box)
	var name_l := Label.new()
	name_l.text = def.display_name
	name_l.theme_type_variation = "SpellName"
	name_l.custom_minimum_size = Vector2(130, 0)
	row.add_child(name_l)
	var bar := ProgressBar.new()
	bar.theme_type_variation = "SpellBar"
	bar.show_percentage = false
	bar.max_value = maxf(top, 1.0)
	bar.value = dmg
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(0, 20)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = def.color
	fill.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	var val := Label.new()
	val.text = "%.1fk" % (dmg / 1000.0) if dmg >= 1000.0 else str(roundi(dmg))
	val.theme_type_variation = "SpellValue"
	val.custom_minimum_size = Vector2(70, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	return row

func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

static func _mmss(secs: float) -> String:
	return "%02d:%02d" % [int(secs) / 60, int(secs) % 60]

static func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out
