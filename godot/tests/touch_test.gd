extends Node
## godot --headless --path . res://tests/touch_test.tscn
## Simulated multi-touch on the on-screen controls: a finger drag on the left half must move the wizard through the
## floating joystick, a tap on the pause
## button must open the pause menu, and a mouse-emulated press must not double-fire. Exit code 1 on any failure.

var fails := 0

func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame   # polled state (Tab hold, the stick) is read in _process; physics ticks can run several per frame

## Test coordinates are viewport units (1280x720 canvas); real events arrive in window pixels and the viewport maps them.
func _w(pos: Vector2) -> Vector2:
	return pos * Vector2(get_window().size) / get_viewport().get_visible_rect().size

func _touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = _w(pos)
	e.pressed = pressed
	Input.parse_input_event(e)

func _drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = _w(pos)
	e.relative = _w(rel)
	Input.parse_input_event(e)

func _ready() -> void:
	TouchMode._checked = true   # force touch mode without --touch
	TouchMode._on = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _frames(30)
	Sim.waves.enabled = false
	Sim.enemies.clear()
	var p: PlayerState = Sim.players[0]
	p.drop_left = 0.0   # the run-start drop would hold the wizard (and the stick) for the first 1.5 s
	p.invulnerable = true
	var tc: TouchControls = null
	var pause: PauseMenu = null
	for c in main.get_children():
		if c is TouchControls: tc = c
		if c is PauseMenu: pause = c
	_check(tc != null, "TouchControls present in touch mode")
	if tc == null:
		get_tree().quit(1)
		return

	# 1. joystick: finger lands at (300,400) on the left half, drags 70 px right
	var start := p.pos
	_touch(0, Vector2(300, 400), true)
	await _frames(2)
	_drag(0, Vector2(370, 400), Vector2(70, 0))
	await _frames(2)
	_check(TouchMode.move.x > 0.5 and absf(TouchMode.move.y) < 0.1, "drag right -> stick vector right (%s)" % TouchMode.move)
	await _frames(40)
	var moved := p.pos - start
	_check(moved.length() > 1.0, "wizard moved %.2f units while the stick is held" % moved.length())

	_touch(0, Vector2(370, 400), false)
	await _frames(3)
	_check(TouchMode.move == Vector2.ZERO, "releasing the finger zeroes the stick")

	# 3. dead zone: a tiny drag gives no movement
	_touch(2, Vector2(200, 300), true)
	_drag(2, Vector2(210, 300), Vector2(10, 0))
	await _frames(2)
	_check(TouchMode.move == Vector2.ZERO, "10 px drag is inside the dead zone")
	_touch(2, Vector2(210, 300), false)

	# 4. right half does not start a joystick
	_touch(3, Vector2(900, 300), true)
	await _frames(2)
	_check(TouchMode.move == Vector2.ZERO and tc._joy_idx == -999, "touch on the right half starts no joystick")
	_touch(3, Vector2(900, 300), false)

	# 5. pause button
	var pr: Rect2 = tc._pause_rect()
	var pc := pr.get_center() + tc._canvas.global_position
	_touch(4, pc, true)
	_touch(4, pc, false)
	await _frames(3)
	_check(pause != null and pause.visible, "tap on the pause button opens the pause menu")
	_check(Sim.paused, "sim is paused")
	pause.close()
	await _frames(2)
	_check(not pause.visible and not Sim.paused, "pause menu closes again")

	# 6. stats overlay: a tap on the slot HUD pins / unpins it and starts no joystick; Tab holds, a double tap pins
	var so: StatsOverlay = null
	for c in main.get_children():
		if c is StatsOverlay: so = c
	_check(so != null and tc.stats == so, "stats overlay present and wired to the touch controls")
	if so != null:
		var tap := Vector2(60, 100)   # on the spell slots
		_touch(5, tap, true)
		await _frames(1)
		_check(tc._joy_idx == -999, "a tap on the slot HUD starts no joystick")
		_touch(5, tap, false)
		await _frames(2)
		_check(so._pin_me, "tap on the slot HUD pins the stats panel")
		_touch(5, tap, true)
		_touch(5, tap, false)
		await _frames(2)
		_check(not so._pin_me, "a second tap unpins it")
		var k := InputEventKey.new()
		k.keycode = KEY_TAB
		k.physical_keycode = KEY_TAB
		k.pressed = true
		Input.parse_input_event(k)
		await _frames(2)
		_check(so._held, "holding Tab shows the personal panel")
		k = k.duplicate()
		k.pressed = false
		Input.parse_input_event(k)
		await _frames(2)
		_check(not so._held and not so._pin_me, "releasing Tab hides it again")
		for i in 2:   # solo double tap pins the personal panel
			k = k.duplicate()
			k.pressed = true
			Input.parse_input_event(k)
			await _frames(2)
			k = k.duplicate()
			k.pressed = false
			Input.parse_input_event(k)
			await _frames(2)
		_check(so._pin_me, "double-tapping Tab pins the personal panel in a solo run")
		so._pin_me = false

	# 7. Dash / Blink button: only there (and only live) when the tome is owned; a tap fires the ability once
	var ar: Rect2 = tc._ability_rect()
	var ac := ar.get_center() + tc._canvas.global_position
	p.dash_cd_left = 0.0
	_touch(6, ac, true)
	await _frames(2)
	_touch(6, ac, false)
	await _frames(2)
	_check(tc._ability_player() == null and not TouchMode.ability_queued and p.dash_cd_left == 0.0 and not p.is_dashing(),
		"no Dash / Blink tome: no ability button, a tap there does nothing")
	Sim.dev_give_tome(p, "dash", 2)
	await _frames(3)
	_check(tc._ability_player() == p, "owning the tome makes the ability button appear")
	_touch(6, ac, true)
	await _frames(3)
	_check(p.dash_cd_left > 4.0 and tc._joy_idx == -999, "tapping the ability button dashes (cooldown %.1f) and starts no joystick" % p.dash_cd_left)
	_touch(6, ac, false)
	await _frames(2)
	p.dash_cd_left = 0.0
	p.dash_time_left = 0.0
	Sim.paused = true   # a screen is up: the button is inert
	_touch(6, ac, true)
	await _frames(3)
	_touch(6, ac, false)
	Sim.paused = false
	await _frames(3)
	_check(p.dash_cd_left == 0.0 and not TouchMode.ability_queued, "the button does nothing while the game is paused / a screen is open")
	var shot_ability: bool = "--shots" in OS.get_cmdline_user_args()
	if shot_ability:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://shots/tomes2/touch_test_button.png")

	print("TOUCH TEST ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(1 if fails else 0)
