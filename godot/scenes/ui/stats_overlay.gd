class_name StatsOverlay
extends CanvasLayer
## In-run stats overlay, small and in the top-left under the spell / tome slots. Never takes mouse input, never pauses.
##   - Hold Tab (gamepad: hold Select/Back): a personal panel, one row per spell with its DPS (last ~10 s), total
##     damage and share of the total, then kills / time alive / the main stat bonuses. Fades out on release.
##   - Double-tap Tab (two presses within DOUBLE_TAP s): co-op pins / unpins the TEAM panel (one row per wizard);
##     in a solo run it pins / unpins the personal panel. A held Tab still shows the personal panel under the team one.
##   - Touch: tapping the slot HUD pins / unpins the panel (TouchControls forwards the tap); in co-op a small ME | TEAM
##     chip in the panel header switches between the two.
##   - `--stats=me|team|both` forces the panels on (screenshots).
## The numbers are RunStats' model: computed here for a solo / host game, received from the host on a client (NetClient.stats_model).

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const DOUBLE_TAP := 0.3         # seconds between two Tab presses that count as a double tap
const REFRESH := 0.25           # seconds between recomputes of the numbers (the host's own / solo)
const W := 260.0                # panel width
const ROW_H := 24.0
const HEAD_H := 24.0
const PAD := 8.0
const TOP := 170.0              # below the level badge and the spell / tome rows (see Hud)
const NAVY := Color("#202340")
const GOLD := Color("#ffd23f")
const DIM := Color(1, 1, 1, 0.62)
const PAGE_BG := Color(0.125, 0.137, 0.25, 0.74)
## Touch: the area of the spell / tome slots (Hud places them at x 20, y 68), in safe-area coordinates.
const TAP_RECT := Rect2(14, 62, 226, 108)

var pause_menu: PauseMenu       # set by main.gd: no Tab handling while it is open

var _root: Control
var _box: VBoxContainer
var _team_panel: StatsPanel
var _me_panel: StatsPanel
var _held := false
var _pin_me := false
var _pin_team := false
var _last_tab := -10.0
var _force_me := false
var _force_team := false
var _model: Dictionary = {}
var _refresh_t := 0.0
var _seen_rx := -1

func _ready() -> void:
	layer = 2   # over the HUD (1), under the touch controls (5) and the pick / pause layers
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	TouchMode.apply_safe(_root)
	_box = VBoxContainer.new()
	_box.position = Vector2(20, TOP)
	_box.add_theme_constant_override("separation", 6)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_box)
	Sim.run_restarted.connect(func(): _pin_me = false; _pin_team = false; _last_tab = -10.0)   # PLAY AGAIN keeps this node: a pinned panel must not carry over
	_team_panel = StatsPanel.new()
	_team_panel.team = true
	_me_panel = StatsPanel.new()
	for p in [_team_panel, _me_panel]:
		p.modulate.a = 0.0
		p.visible = false
		_box.add_child(p)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stats="):
			var m := a.substr(8)
			_force_me = m == "me" or m == "both"
			_force_team = m == "team" or m == "both"

# ---------------------------------------------------------------- input

func _can_handle() -> bool:
	return Sim.run_state == Sim.RunState.RUNNING and not Sim.paused and not Sim.paused_for_levelup \
		and (pause_menu == null or not pause_menu.visible)

func _is_tab(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.keycode == KEY_TAB or event.physical_keycode == KEY_TAB
	return event is InputEventJoypadButton and event.button_index == JOY_BUTTON_BACK

## Tab / Select: consumed while a run is going (so it never walks the UI focus), left alone on the pick screens and menus.
func _input(event: InputEvent) -> void:
	if not _is_tab(event) or not _can_handle():
		return
	get_viewport().set_input_as_handled()
	if event.is_echo() or not event.is_pressed():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_tab <= DOUBLE_TAP:
		_last_tab = -10.0
		if _coop():
			_pin_team = not _pin_team
		else:
			_pin_me = not _pin_me
	else:
		_last_tab = now

## Touch: a tap on the slot HUD. Pinned -> unpin everything; otherwise pin the personal panel.
func touch_tap() -> void:
	if _pin_me or _pin_team:
		_pin_me = false
		_pin_team = false
	else:
		_pin_me = true

## Touch: the ME | TEAM chip.
func touch_chip() -> void:
	if not _coop():
		return
	_pin_team = not _pin_team
	_pin_me = not _pin_team

## The chip's rectangle in safe-area coordinates (empty when it is not on screen).
func chip_rect() -> Rect2:
	var p := _me_panel if _me_panel.visible and _me_panel.modulate.a > 0.1 else _team_panel
	if not p.visible or p.modulate.a < 0.1 or not p.chip:
		return Rect2()
	return Rect2(_box.position + p.position + StatsPanel.CHIP.position, StatsPanel.CHIP.size)

func _coop() -> bool:
	return Sim.players.size() > 1

# ---------------------------------------------------------------- per frame

func _hold_down() -> bool:
	return Input.is_physical_key_pressed(KEY_TAB) or Input.is_joy_button_pressed(0, JOY_BUTTON_BACK)

func _process(delta: float) -> void:
	var ok := _can_handle()
	_held = ok and _hold_down()
	var touch := TouchMode.enabled()
	var want_team := ok and (_pin_team or _force_team)
	var want_me := ok and (_held or _pin_me or _force_me)
	if touch and _coop() and (_pin_me or _pin_team) and not (_force_me or _force_team):
		want_team = _pin_team   # touch shows one panel at a time; the chip switches
		want_me = _pin_me
	_me_panel.chip = touch and _coop()
	_team_panel.chip = _me_panel.chip
	_me_panel.active_team = false
	_team_panel.active_team = true
	if not _me_panel.visible and not _team_panel.visible:
		_refresh_t = 0.0   # opening: recompute at once
		_seen_rx = -1
	if want_me or want_team:
		_refresh(delta)
	_fade(_team_panel, want_team, delta)
	_fade(_me_panel, want_me, delta)
	var y := TOP
	if Net.is_active() and Sim.players.size() > 1:   # the teammates' HP pills (CoopStatus) take the column below the slots
		y = 186.0 + (Sim.players.size() - 1) * 36.0 + 4.0
	_box.position.y = y

func _fade(p: StatsPanel, show: bool, delta: float) -> void:
	var a := p.modulate.a
	a = move_toward(a, 1.0 if show else 0.0, delta / (0.08 if show else 0.22))
	p.modulate.a = a
	var vis := a > 0.0 or show
	if vis and not p.visible:
		p.queue_redraw()
	p.visible = vis

func _refresh(delta: float) -> void:
	_refresh_t -= delta
	if Net.is_client():
		var nc: NetClient = Net.client_node
		if nc == null or nc.stats_received == _seen_rx:
			return
		_seen_rx = nc.stats_received
		_model = nc.stats_model
	else:
		if _refresh_t > 0.0 and not _model.is_empty():
			return
		_refresh_t = REFRESH
		_model = RunStats.compute(Sim.local_player_id)
	_team_panel.set_model(_model)
	_me_panel.set_model(_model)


## One panel (personal or team), drawn by hand: a handful of strings and bars redrawn when the numbers refresh.
class StatsPanel extends Control:
	const CHIP := Rect2(64, 2, 96, 18)
	var team := false
	var chip := false              # touch + co-op: show the ME | TEAM switch in the header
	var active_team := false
	var _m: Dictionary = {}
	var _bg := StyleBoxFlat.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.bg_color = StatsOverlay.PAGE_BG
		_bg.set_corner_radius_all(9)
		_bg.set_border_width_all(2)
		_bg.border_color = Color(1, 1, 1, 0.16)
		custom_minimum_size = Vector2(StatsOverlay.W, 60)

	func set_model(m: Dictionary) -> void:
		_m = m
		var lines := 0
		if team:
			lines = (m.get("team", []) as Array).size()
			custom_minimum_size.y = StatsOverlay.HEAD_H + lines * StatsOverlay.ROW_H + 8.0
		else:
			var me: Dictionary = m.get("me", {})
			lines = (me.get("rows", []) as Array).size()
			custom_minimum_size.y = StatsOverlay.HEAD_H + maxf(lines, 1) * StatsOverlay.ROW_H + 8.0 + 16.0 * _foot_lines()
		size.y = custom_minimum_size.y
		queue_redraw()

	func _foot_lines() -> int:
		return 1 + (_bonus_lines().size())

	## Stat bonuses worth showing (default values hidden), grouped three to a line.
	func _bonus_lines() -> Array:
		var p: PlayerState = Sim.players.get(Sim.local_player_id)
		if p == null:
			return []
		var tok: Array = []
		if absf(p.damage_mult - 1.0) > 0.004:
			tok.append("Dmg %+d%%" % roundi((p.damage_mult - 1.0) * 100.0))
		if absf(p.cooldown_mult - 1.0) > 0.004:
			tok.append("Cooldown %+d%%" % roundi((p.cooldown_mult - 1.0) * 100.0))
		var spd := minf(p.speed_mult, 1.0 + PlayerState.CONFIG.max_move_speed_bonus)   # shown capped, like the walk
		if absf(spd - 1.0) > 0.004:
			tok.append("Speed %+d%%" % roundi((spd - 1.0) * 100.0))
		if p.armor > 0.0:
			tok.append("Armor %d" % roundi(p.armor))
		if p.luck > 0.0:
			tok.append("Luck %d%%" % roundi(p.luck * 100.0))
		if p.dodge > 0.0:
			tok.append("Dodge %d%%" % roundi(p.dodge_chance() * 100.0))
		if p.has_ability():
			tok.append("%s %.1fs" % ["Blink" if p.can_blink else "Dash", p.ability_cd])
		if p.momentum_max > 0.0:
			tok.append("Run +%d%%" % roundi(p.momentum_max * 100.0))
		if p.burst_bonus > 0.0:
			tok.append("Hit +%d%%" % roundi(p.burst_bonus * 100.0))
		var lines: Array = []
		for k in range(0, tok.size(), 3):
			lines.append("   ".join(tok.slice(k, k + 3)))
		return lines

	static func _num(v: float) -> String:
		if v >= 1.0e6:
			return "%.1fM" % (v / 1.0e6)
		if v >= 1.0e4:
			return "%.0fk" % (v / 1.0e3)
		if v >= 1000.0:
			return "%.1fk" % (v / 1.0e3)
		return "%d" % roundi(v)

	func _txt(f: Font, x: float, y: float, s: String, fs: int, col: Color, right := false, maxw := -1.0) -> void:
		if right:
			x -= f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, maxw, fs, 4, Color(0.05, 0.06, 0.14, 0.9))
		draw_string(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, maxw, fs, col)

	func _draw() -> void:
		if _m.is_empty():
			return
		draw_style_box(_bg, Rect2(Vector2.ZERO, size))
		var f := get_theme_default_font()
		_head(f)
		if team:
			_draw_team(f)
		else:
			_draw_me(f)

	func _head(f: Font) -> void:
		_txt(f, StatsOverlay.PAD, 17, "TEAM" if team else "YOU", 13, StatsOverlay.GOLD)
		if chip:
			var c := CHIP
			draw_rect(c, Color(0, 0, 0, 0.35), true)
			var half := Rect2(c.position + Vector2(0 if not team else c.size.x * 0.5, 0), Vector2(c.size.x * 0.5, c.size.y))
			draw_rect(half, Color(StatsOverlay.GOLD, 0.85), true)
			_txt(f, c.position.x + 6, c.position.y + 14, "ME", 12, Color("#202340") if not team else Color.WHITE)
			_txt(f, c.position.x + c.size.x * 0.5 + 5, c.position.y + 14, "TEAM", 12, Color("#202340") if team else Color.WHITE)
		if chip:
			return   # the switch takes the header's room; the rows read fine without the column names
		if team:
			_txt(f, 150, 17, "DPS", 11, StatsOverlay.DIM, true)
			_txt(f, 200, 17, "DMG", 11, StatsOverlay.DIM, true)
			_txt(f, W_END, 17, "KILLS", 11, StatsOverlay.DIM, true)
		else:
			_txt(f, 168, 17, "DPS", 11, StatsOverlay.DIM, true)
			_txt(f, 214, 17, "DMG", 11, StatsOverlay.DIM, true)
			_txt(f, W_END, 17, "%", 11, StatsOverlay.DIM, true)

	const W_END := 252.0

	func _draw_me(f: Font) -> void:
		var me: Dictionary = _m.get("me", {})
		var rows: Array = me.get("rows", [])
		var sum := 0.0
		for r in rows:
			sum += r[2]
		var pl: PlayerState = Sim.players.get(Sim.local_player_id)
		var y := StatsOverlay.HEAD_H
		for r in rows:
			var id: String = r[0]
			var d: SpellDef = Sim.spell_def(id) if id != "" else null
			var col: Color = d.color if d else Color("#b8b8c8")
			var ic := Rect2(StatsOverlay.PAD, y + 3, 16, 16)
			if d and d.icon:
				draw_texture_rect(d.icon, ic, false)
			else:
				draw_circle(ic.get_center(), 7.0, Color("#222222"))
				draw_circle(ic.get_center(), 5.5, col)
			var nm := d.display_name if d else "Other"
			var lv: SpellInstance = pl.find_spell(id) if (pl and d) else null
			if lv:
				nm += " " + str(lv.level)
			var nfs := 14   # long fusion names ("Satellite Battery 3") shrink to fit instead of being cut off
			while nfs > 10 and f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x > 112.0:
				nfs -= 1
			_txt(f, 30, y + 16, nm, nfs, Color.WHITE, false, 114)
			_txt(f, 168, y + 16, _num(r[1]), 14, Color.WHITE, true)
			_txt(f, 214, y + 16, _num(r[2]), 13, StatsOverlay.DIM, true)
			var share: float = r[2] / sum if sum > 0.0 else 0.0
			_txt(f, W_END, y + 16, "%d" % roundi(share * 100.0), 13, StatsOverlay.DIM, true)
			draw_rect(Rect2(30, y + 19, W_END - 30, 3), Color(0, 0, 0, 0.4), true)
			draw_rect(Rect2(30, y + 19, (W_END - 30) * share, 3), col, true)
			y += StatsOverlay.ROW_H
		if rows.is_empty():
			_txt(f, StatsOverlay.PAD, y + 16, "no damage yet", 13, StatsOverlay.DIM)
			y += StatsOverlay.ROW_H
		var t: float = me.get("alive_t", 0.0)
		var line := "Total %s dps    Kills %d    %d:%02d" % [_num(me.get("dps", 0.0)), me.get("kills", 0), int(t) / 60, int(t) % 60]
		_txt(f, StatsOverlay.PAD, y + 12, line, 12, Color("#cfe9ff"))
		y += 16.0
		for l in _bonus_lines():
			_txt(f, StatsOverlay.PAD, y + 12, l, 12, StatsOverlay.DIM)
			y += 16.0

	func _draw_team(f: Font) -> void:
		var team_rows: Array = _m.get("team", [])
		var sum := 0.0
		for e in team_rows:
			sum += e.dealt
		var y := StatsOverlay.HEAD_H
		for e in team_rows:
			var col := Net.color_of(e.id)
			var down: bool = e.st != 0
			var a := 0.45 if down else 1.0
			draw_rect(Rect2(StatsOverlay.PAD, y + 3, 6, 16), Color(col, a), true)
			_txt(f, 22, y + 16, Net.name_of(e.id), 14, Color(Color.WHITE, a), false, 98)
			if down:
				_txt(f, 150, y + 16, "DOWN" if e.st == 1 else "DEAD", 12, Color(1, 0.45, 0.4, 0.8), true)
			else:
				_txt(f, 150, y + 16, _num(e.dps), 14, Color.WHITE, true)
			_txt(f, 200, y + 16, _num(e.dealt), 13, Color(1, 1, 1, 0.62 * a), true)
			_txt(f, W_END, y + 16, _num(e.kills), 13, Color(1, 1, 1, 0.62 * a), true)
			var share: float = e.dealt / sum if sum > 0.0 else 0.0
			draw_rect(Rect2(22, y + 19, W_END - 22, 3), Color(0, 0, 0, 0.4), true)
			draw_rect(Rect2(22, y + 19, (W_END - 22) * share, 3), Color(col, a), true)
			y += StatsOverlay.ROW_H
