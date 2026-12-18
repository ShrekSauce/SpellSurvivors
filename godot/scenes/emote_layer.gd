class_name EmoteLayer
extends CanvasLayer
## Emotes: number keys 1-4 send a quick reaction (1 thumbs up, 2 thumbs down, 3 laughing, 4 "Help!") that pops above
## your wizard for about two seconds and is seen by everyone in the run. Works in solo too (the same sim path).
##
## Flow: key / touch button -> Sim.send_emote (the host's, or solo, sim applies the 1 s per-player cooldown; a client
## forwards the press to the host) -> Sim.player_emote (replicated as the last NetCodec.EVENTS entry) -> a bubble over
## that wizard on every peer. The bubble is a small drawn speech bubble in the UI palette (navy outline, chunky flat
## fills, the theme font for "HELP!"): no emoji font, no textures. It pops in (0.22 s, a little overshoot), holds,
## then fades and floats up. One bubble per wizard; a new emote replaces the old one. Soft quiet UI sound via
## Audio ("ui_emote", the click sample, one voice, 150 ms apart); teammates' emotes are 6 dB quieter.
##
## The keys do nothing while a pick screen, the chest reveal, the pause menu or the end screen is up, or while a text
## field has focus (those screens use 1-4 or own the keyboard). Touch: a small face button under the pause button
## opens a column of the four emotes.

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const NAVY := Color("#202340")
const INK := Color("#14162e")
const GOLD := Color("#ffd23f")
const HEAD_Y := 1.9          # world height of the bubble tail tip above the feet (the model is ~1.5 tall, the nameplate sits at 2.75)
const BASE := 0.85           # bubble size against the 84 px design (the wizard is ~90 px tall at the default camera)
const IN_T := 0.22
const HOLD := 1.7
const OUT_T := 0.3
const SEND_GAP_MS := 1000    # the local press limit; the sim applies the authoritative one
const FILLS := [Color("#b9f2a8"), Color("#ffb8b0"), Color("#fff0a6"), Color("#ff6a5a")]

var pause_menu: PauseMenu    # set by main.gd, only used to know when the pause menu is open
var _root: Control
var _bubbles: Dictionary = {}   # player id -> Bubble
var _last_send_ms := -100000
var _touch_btn: TouchEmoteButton
var _touch_open := false
var _touch_items: Array[TouchEmoteItem] = []
var _dev_emote := -1         # --emote=N[@S]: dev flag, sends emote N for the local wizard at run second S (default 1)
var _dev_at := 1.0

func _ready() -> void:
	layer = 6   # over the HUD (1) and the touch controls (5), under the pick / chest / pause layers (10+)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	Sim.player_emote.connect(_on_emote)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--emote="):
			var parts := a.substr(8).split("@")
			_dev_emote = int(parts[0])
			_dev_at = float(parts[1]) if parts.size() > 1 else 1.0
	if TouchMode.enabled():
		_build_touch()

func _exit_tree() -> void:
	if Sim.player_emote.is_connected(_on_emote):
		Sim.player_emote.disconnect(_on_emote)

# ---------------------------------------------------------------- sending

## True while something owns the number keys / the screen (so an emote must not fire).
func blocked() -> bool:
	if Sim.paused or Sim.paused_for_levelup or Sim.run_state != Sim.RunState.RUNNING:
		return true
	if pause_menu != null and pause_menu.visible:
		return true
	if not Sim.head_for(Sim.local_player_id).is_empty():
		return true   # a level-up, shrine / augment pick or chest reveal is up for this player
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var ev := event as InputEventKey
	if ev.ctrl_pressed or ev.alt_pressed or ev.meta_pressed:
		return
	var i: int = ev.keycode - KEY_1
	if i < 0 or i >= Sim.EMOTE_COUNT:
		return
	if blocked():
		return
	get_viewport().set_input_as_handled()
	send(i)

## Gamepad: the D-pad is free while a run is going (menus use it to navigate): up thumbs up, down thumbs down, left laughing,
## right Help. Not while any screen is up or a control has focus.
const PAD_EMOTES := {JOY_BUTTON_DPAD_UP: 0, JOY_BUTTON_DPAD_DOWN: 1, JOY_BUTTON_DPAD_LEFT: 2, JOY_BUTTON_DPAD_RIGHT: 3}

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton) or not event.pressed or not PAD_EMOTES.has(event.button_index):
		return
	if blocked() or get_viewport().gui_get_focus_owner() != null:
		return
	get_viewport().set_input_as_handled()
	send(PAD_EMOTES[event.button_index])

## Sends emote `i` for the local wizard, at most one per second. Returns whether it was sent.
func send(i: int) -> bool:
	var now := Time.get_ticks_msec()
	if now - _last_send_ms < SEND_GAP_MS or not Sim.players.has(Sim.local_player_id):
		return false
	_last_send_ms = now
	return Sim.send_emote(Sim.local_player_id, i)

# ---------------------------------------------------------------- showing

func _on_emote(player_id: int, emote: int) -> void:
	if emote < 0 or emote >= Sim.EMOTE_COUNT or not Sim.players.has(player_id):
		return
	var old: Bubble = _bubbles.get(player_id)
	if old != null:
		old.queue_free()
	var b := Bubble.new()
	b.setup(emote)
	_root.add_child(b)
	_bubbles[player_id] = b
	_place(player_id, b)
	Audio.ui("ui_emote", 1.0 + 0.1 * emote, 0.0 if player_id == Sim.local_player_id else -6.0)

func _process(delta: float) -> void:
	if _dev_emote >= 0 and Sim.run_time() >= _dev_at:
		Sim.send_emote(Sim.local_player_id, _dev_emote)
		_dev_emote = -1
	for id in _bubbles.keys():
		var b: Bubble = _bubbles[id]
		if not is_instance_valid(b):
			_bubbles.erase(id)
			continue
		b.age += delta
		if b.age >= IN_T + HOLD + OUT_T or not Sim.players.has(id):
			b.queue_free()
			_bubbles.erase(id)
			continue
		_place(id, b)
	if _touch_btn != null:
		var show_ui := not blocked()
		_touch_btn.visible = show_ui
		for it in _touch_items:
			it.visible = show_ui and _touch_open
		if not show_ui:
			_touch_open = false

## Puts the bubble's tail tip on the wizard's head and applies the pop-in / fade-out.
func _place(id: int, b: Bubble) -> void:
	var pl: PlayerState = Sim.players.get(id)
	var cam := get_viewport().get_camera_3d()
	if pl == null or cam == null:
		b.visible = false
		return
	var p := pl.prev_pos.lerp(pl.pos, Sim.interp_fraction())
	var world := Vector3(p.x, HEAD_Y, p.y)
	if cam.is_position_behind(world):
		b.visible = false
		return
	b.visible = true
	var t := b.age
	var s := 1.0
	var a := 1.0
	var rise := 0.0
	if t < IN_T:
		var u := t / IN_T
		s = lerpf(0.25, 1.0, _back(u))
	elif t > IN_T + HOLD:
		var u := clampf((t - IN_T - HOLD) / OUT_T, 0.0, 1.0)
		a = 1.0 - u
		rise = -18.0 * u
		s = 1.0 - 0.1 * u
	b.modulate.a = a
	b.scale = Vector2.ONE * (s * BASE)
	var at := cam.unproject_position(world)
	b.position = at - b.pivot_offset + Vector2(0, rise)

static func _back(u: float) -> float:   # ease out back: overshoots a touch, settles at 1
	var c1 := 2.2
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(u - 1.0, 3.0) + c1 * pow(u - 1.0, 2.0)

# ---------------------------------------------------------------- touch

func _build_touch() -> void:
	var safe := Control.new()
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(safe)
	TouchMode.apply_safe(safe)
	_touch_btn = TouchEmoteButton.new()
	_touch_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_touch_btn.offset_left = -16 - 52
	_touch_btn.offset_right = -16
	_touch_btn.offset_top = 166
	_touch_btn.offset_bottom = 166 + 52
	_touch_btn.pressed.connect(func(): _touch_open = not _touch_open)
	safe.add_child(_touch_btn)
	for i in Sim.EMOTE_COUNT:
		var it := TouchEmoteItem.new()

		it.kind = i
		it.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		it.offset_left = -16 - 52
		it.offset_right = -16
		it.offset_top = 166 + 60 + i * 58
		it.offset_bottom = it.offset_top + 52
		it.visible = false
		it.pressed.connect(func():
			_touch_open = false
			send(i))
		safe.add_child(it)
		_touch_items.append(it)


## One speech bubble: rounded body, a tail pointing at the wizard, a drawn icon (or "HELP!") inside. The control's
## pivot is the tail tip, so scaling pops the bubble out of the wizard's head.
class Bubble extends Control:
	var kind := 0
	var age := 0.0
	var _box: StyleBoxFlat

	func setup(k: int) -> void:
		kind = k
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var w := 118.0 if k == 3 else 84.0
		size = Vector2(w, 80.0)
		custom_minimum_size = size
		pivot_offset = Vector2(w / 2.0, 78.0)
		_box = StyleBoxFlat.new()
		_box.bg_color = FILLS[k]
		_box.set_corner_radius_all(18)
		_box.set_border_width_all(4)
		_box.border_color = NAVY
		_box.shadow_color = Color(0, 0, 0, 0.28)
		_box.shadow_size = 0
		_box.shadow_offset = Vector2(0, 4)

	func _draw() -> void:
		var w := size.x
		var cx := w / 2.0
		var body := Rect2(2, 2, w - 4, 58)
		draw_style_box(_shadow_box(), body)   # soft drop shadow under the whole bubble
		# tail: navy triangle, then the fill triangle inside it, tucked under the body
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 14, 52), Vector2(cx + 14, 52), Vector2(cx, 78)]), NAVY)
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 8, 52), Vector2(cx + 8, 52), Vector2(cx, 68)]), FILLS[kind])
		draw_style_box(_box, body)
		draw_rect(Rect2(cx - 9, 53, 18, 6), FILLS[kind])   # hides the seam where the tail leaves the body
		var area := Rect2(body.position + Vector2(4, 4), body.size - Vector2(8, 8))
		match kind:
			0: EmoteLayer._thumb(self, area.get_center(), area.size.y / 44.0, false)
			1: EmoteLayer._thumb(self, area.get_center(), area.size.y / 44.0, true)
			2: EmoteLayer._laugh(self, area.get_center(), area.size.y / 44.0)
			3: EmoteLayer._help(self, area)

	var _sh: StyleBoxFlat
	func _shadow_box() -> StyleBoxFlat:
		if _sh == null:
			_sh = StyleBoxFlat.new()
			_sh.bg_color = Color(0, 0, 0, 0)
			_sh.set_corner_radius_all(18)
			_sh.shadow_color = Color(0, 0, 0, 0.3)
			_sh.shadow_size = 6
			_sh.shadow_offset = Vector2(0, 4)
		return _sh


## Drawing helpers shared by the bubble and the touch buttons. `u` scales the 44 x 44 design box around `c`.

static func _outline(ci: CanvasItem, pts: PackedVector2Array, fill: Color, width := 2.6) -> void:
	ci.draw_colored_polygon(pts, fill)
	var ring := pts.duplicate()
	ring.append(pts[0])
	ci.draw_polyline(ring, NAVY, width, true)

## Thumbs up (or down: the same glove turned over): a cuff and a fist with the thumb out.
static func _thumb(ci: CanvasItem, c: Vector2, u: float, down: bool) -> void:
	ci.draw_set_transform(c, 0.0, Vector2(u, -u if down else u))
	ci.draw_rect(Rect2(-21, 1, 10, 20), Color("#4f7cff"))
	ci.draw_rect(Rect2(-21, 1, 10, 20), NAVY, false, 2.6)
	var hand := PackedVector2Array([Vector2(-10, 2), Vector2(-3, 0), Vector2(2, -8), Vector2(3, -17), Vector2(7, -20),
		Vector2(12, -17), Vector2(11, -8), Vector2(11, -2), Vector2(19, -2), Vector2(22, 2), Vector2(22, 17), Vector2(19, 21), Vector2(-10, 21)])
	_outline(ci, hand, GOLD)
	for y in [8.0, 14.0]:
		ci.draw_line(Vector2(11, y), Vector2(21, y), NAVY, 2.2)
	ci.draw_line(Vector2(5.5, -14), Vector2(6.5, -8), Color("#fff3a0"), 2.4)   # glint on the thumb
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Laughing face: closed arcs for eyes, a wide open mouth with teeth and tongue, tears of joy.
static func _laugh(ci: CanvasItem, c: Vector2, u: float) -> void:
	ci.draw_set_transform(c, 0.0, Vector2(u, u))
	ci.draw_circle(Vector2.ZERO, 20.0, NAVY)
	ci.draw_circle(Vector2.ZERO, 17.6, GOLD)
	ci.draw_circle(Vector2(-4, -6), 6.0, Color("#fff3a0", 0.55))
	for sx in [-1.0, 1.0]:
		ci.draw_arc(Vector2(7.5 * sx, -4.5), 4.6, PI + 0.25, TAU - 0.25, 10, NAVY, 2.8, true)
	var mouth := PackedVector2Array()
	for k in range(0, 13):
		var a := PI * float(k) / 12.0
		mouth.append(Vector2(cos(a) * 11.5, 3.0 + sin(a) * 12.0))
	ci.draw_colored_polygon(mouth, NAVY)
	ci.draw_rect(Rect2(-10, 3, 20, 4.4), Color.WHITE)
	var tongue := PackedVector2Array()
	for k in range(0, 9):
		var a := PI * (0.18 + 0.64 * float(k) / 8.0)
		tongue.append(Vector2(cos(a) * 7.0, 13.0 + sin(a) * 5.5))
	ci.draw_colored_polygon(tongue, Color("#ff6a7a"))
	for sx in [-1.0, 1.0]:
		var tx: float = 17.5 * sx
		ci.draw_circle(Vector2(tx, -1.5), 2.6, Color("#53ecff"))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(tx - 2.2, -2.6), Vector2(tx + 2.2, -2.6), Vector2(tx, -7)]), Color("#53ecff"))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## "HELP!" in the UI font with a navy outline and three alarm ticks over each corner.
static func _help(ci: Control, area: Rect2) -> void:
	var font := ci.get_theme_font("font", "Label")
	var fs := 31
	var text := "HELP!"
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pos := Vector2(area.get_center().x - sz.x / 2.0, area.get_center().y + sz.y * 0.28)
	ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 9, NAVY)
	ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	for sx in [-1.0, 1.0]:
		var o := Vector2(area.get_center().x + sx * (sz.x / 2.0 + 2), area.position.y + 4)
		for k in 3:
			var a := deg_to_rad(-90.0 + sx * (28.0 + 26.0 * k))
			ci.draw_line(o + Vector2.from_angle(a) * 5.0, o + Vector2.from_angle(a) * 12.0, NAVY, 3.0)

## Round button with a small smiling face: opens the column of emotes (touch only).
class TouchEmoteButton extends Control:
	signal pressed

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			pressed.emit()

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		draw_circle(c + Vector2(0, 3), r, NAVY)
		draw_circle(c, r, NAVY)
		draw_circle(c, r - 3.0, Color("#fff0a6"))
		draw_circle(c + Vector2(-7, -4), 2.6, NAVY)
		draw_circle(c + Vector2(7, -4), 2.6, NAVY)
		draw_arc(c + Vector2(0, 1), 10.0, 0.35, PI - 0.35, 12, NAVY, 3.0, true)


## One emote in the touch column: the bubble's fill with its icon on top.
class TouchEmoteItem extends Control:
	signal pressed
	var kind := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			pressed.emit()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var sb := StyleBoxFlat.new()
		sb.bg_color = FILLS[kind]
		sb.set_corner_radius_all(16)
		sb.set_border_width_all(3)
		sb.border_color = NAVY
		draw_style_box(sb, r)
		match kind:
			0: EmoteLayer._thumb(self, r.get_center(), 0.9, false)
			1: EmoteLayer._thumb(self, r.get_center(), 0.9, true)
			2: EmoteLayer._laugh(self, r.get_center(), 0.9)
			3:
				var font := get_theme_font("font", "Label")
				draw_string_outline(font, Vector2(4, size.y / 2.0 + 7), "HELP", HORIZONTAL_ALIGNMENT_CENTER, size.x - 8, 18, 6, NAVY)
				draw_string(font, Vector2(4, size.y / 2.0 + 7), "HELP", HORIZONTAL_ALIGNMENT_CENTER, size.x - 8, 18, Color.WHITE)
