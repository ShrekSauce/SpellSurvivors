class_name LocalInput
extends Node
## Samples keyboard/gamepad, converts to a world-space InputCommand, sends to Sim.
## Camera is only used to map screen-relative stick direction to world space.

@export var player_id: int = 0
var camera: Camera3D

static func ensure_actions() -> void:
	_key("move_left", KEY_A); _key("move_left", KEY_LEFT)
	_key("move_right", KEY_D); _key("move_right", KEY_RIGHT)
	_key("move_up", KEY_W); _key("move_up", KEY_UP)
	_key("move_down", KEY_S); _key("move_down", KEY_DOWN)
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0); _axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_axis("move_up", JOY_AXIS_LEFT_Y, -1.0); _axis("move_down", JOY_AXIS_LEFT_Y, 1.0)

static func _add(action: String, ev: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	InputMap.action_add_event(action, ev)

static func _key(action: String, code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	_add(action, e)

static func _axis(action: String, axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	_add(action, e)

func _ready() -> void:
	ensure_actions()
	Pad.apply_deadzone()

## Space / pad A (alternates: right bumper, right trigger) fire the Dash or Blink tome. They are also the confirm keys of the pick, chest, pause and end screens, so a
## press only counts when it STARTS while no such screen is up: `_input` runs before the GUI, i.e. before the press that
## closes a screen has been handled, so that press still sees the screen as open and is ignored. (Polling the key in
## `_physics_process` instead would see the screen already closed on the next tick and fire.) Key auto-repeat never counts.
var _ability_queued := false
var _rt_down := false   # right trigger past the press point (an axis: the press is the crossing)

## True while something that confirms with Space / A is up, or the sim is not running.
func ability_blocked() -> bool:
	return Sim.paused or Sim.paused_for_levelup or Sim.victory_wait or Sim.run_state != Sim.RunState.RUNNING \
		or not Sim.head_for(player_id).is_empty() or _menu_has_focus()   # a focused control = a menu (co-op pause) owns the confirm press

## A control that is really on screen holds the focus. Focus left behind on a hidden or closing screen does not count,
## or the ability would stay dead until something else took the focus.
func _menu_has_focus() -> bool:
	if not is_inside_tree():
		return false
	var f := get_viewport().gui_get_focus_owner()
	return f != null and is_instance_valid(f) and not f.is_queued_for_deletion() and f.is_visible_in_tree()

## One press of the ability key / button (real input and tests both come through here).
func ability_pressed() -> void:
	if not ability_blocked():
		_ability_queued = true

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
			ability_pressed()
	elif event is InputEventJoypadButton:
		if event.pressed and (event.button_index == JOY_BUTTON_A or event.button_index == JOY_BUTTON_RIGHT_SHOULDER):
			ability_pressed()
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_TRIGGER_RIGHT:
		if event.axis_value > 0.6 and not _rt_down:
			_rt_down = true
			ability_pressed()
		elif event.axis_value < 0.3:
			_rt_down = false

## Consumed by the next sim tick (false while a screen is up, so nothing queued before it opened survives it).
func take_ability() -> bool:
	var q := _ability_queued or TouchMode.ability_queued
	_ability_queued = false
	TouchMode.ability_queued = false
	return q and not ability_blocked()

func _physics_process(_delta: float) -> void:
	var raw := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if TouchMode.move != Vector2.ZERO:   # on-screen joystick (scenes/ui/touch_controls.gd); keyboard / pad win when it is idle
		raw = TouchMode.move
	var world := raw
	if camera:
		# Rotate by camera yaw so "up" is away from the camera on screen.
		var yaw := camera.global_rotation.y
		world = raw.rotated(-yaw)
	Sim.submit_input(player_id, InputCommand.make(world, take_ability()))
