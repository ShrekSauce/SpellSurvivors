extends Node3D
## Animation preview. Lines up the four wizards, each looping a clip, with a fixed 60 Hz step so frames are
## reproducible.
##   godot --path godot --position -10000,-10000 res://scenes/anim/anim_test.tscn -- --animtest=all|orbit|kiln|rime|clover
##         [--clip=idle|walk|cast|dash|hurt|levelup|showoff|death]   (all four play it; default = a different clip each)
##         [--shot=shots/x.png] [--frames=N]   screenshot after N fixed frames (default 90)
##         [--strip=K --strip-step=S]          K frames, S sim frames apart, stacked into one image (needs --shot)
## With a single wizard name and no --clip, that wizard cycles through every clip.

const WIZARDS := ["orbit", "kiln", "rime", "clover", "volt", "dusk"]
const CLIPS := ["idle", "walk", "cast", "dash", "hurt", "levelup", "showoff", "death"]
const DT := 1.0 / 60.0
const WALK_SPEED := 4.5

class Slot extends RefCounted:
	var anim: WizardAnim
	var root: Node3D
	var clip := "idle"
	var t := 0.0
	var fired := 0
	var cycle := false

var _slots: Array[Slot] = []
var _stripes: Array[MeshInstance3D] = []
var _stripe_x := 0.0
var _walk_speed := 0.0
var _frame := 0
var _shot := ""
var _frames := 90
var _strip := 0
var _strip_step := 6
var _grabs: Array[Image] = []

func _ready() -> void:
	var which := "all"
	var clip := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--animtest="):
			which = a.substr(11)
		elif a.begins_with("--clip="):
			clip = a.substr(7)
		elif a.begins_with("--shot="):
			_shot = a.substr(7)
		elif a.begins_with("--frames="):
			_frames = int(a.substr(9))
		elif a.begins_with("--strip="):
			_strip = int(a.substr(8))
		elif a.begins_with("--strip-step="):
			_strip_step = int(a.substr(13))
	_build_stage()
	var list: Array = WIZARDS if which == "all" else [which]
	var defaults := ["walk", "cast", "idle", "dash"]
	for i in list.size():
		var s := Slot.new()
		s.root = (load("res://models/wizard_%s.tscn" % list[i]) as PackedScene).instantiate()
		var holder := Node3D.new()
		holder.position = Vector3((i - (list.size() - 1) * 0.5) * (1.7 if list.size() <= 4 else 1.25), 0, 0)
		holder.rotation.y = PI - 0.45
		holder.add_child(s.root)
		add_child(holder)
		s.anim = WizardAnim.new(s.root)
		if clip != "":
			s.clip = clip
		elif which == "all":
			s.clip = defaults[i % defaults.size()]
		else:
			s.clip = "idle"
			s.cycle = true
		_slots.append(s)
	print("ANIMTEST wizards=%s" % [list])

func _build_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.72, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.85)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 12)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.62, 0.38)
	ground.material_override = gm
	add_child(ground)
	for i in 28: # scrolling markers: they move at the walk speed so foot sliding is visible
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.02, 0.5)
		m.mesh = bm
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0.9, 0.9, 0.75)
		m.material_override = mm
		m.position = Vector3(-14.0 + i * 1.0, 0.01, 1.1)
		add_child(m)
		_stripes.append(m)
	var cam := Camera3D.new()
	cam.fov = 36.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.6, 6.2), Vector3(0, 0.6, 0))

func _physics_process(_d: float) -> void:
	_tick(DT)
	_frame += 1
	_stripe_x = fposmod(_stripe_x - _walk_speed * DT, 1.0)
	for i in _stripes.size():
		_stripes[i].position.x = -14.0 + i * 1.0 + _stripe_x
	if _shot == "":
		return
	if _strip > 0:
		if _frame >= _frames and (_frame - _frames) % _strip_step == 0:
			_grab_later()
	elif _frame == _frames:
		_grab_later()

var _grabbing := false
func _grab_later() -> void:
	if _grabbing:
		return
	_grabbing = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_grabbing = false
	if _strip > 0:
		_grabs.append(img)
		if _grabs.size() >= _strip:
			_save_strip()
	else:
		img.save_png(_shot)
		print("SHOT ", _shot)
		get_tree().quit()

func _save_strip() -> void:
	var w := _grabs[0].get_width()
	var h := _grabs[0].get_height()
	var cols := 2 if _strip > 3 else 1
	var rows := ceili(float(_strip) / cols)
	var out := Image.create(w * cols, h * rows, false, _grabs[0].get_format())
	for i in _grabs.size():
		out.blit_rect(_grabs[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	out.save_png(_shot)
	print("STRIP ", _shot, " ", _grabs.size())
	get_tree().quit()

func _tick(dt: float) -> void:
	_walk_speed = 0.0
	for s in _slots:
		s.t += dt
		if s.cycle:
			var idx := int(s.t / 2.4) % CLIPS.size()
			var c: String = CLIPS[idx]
			if c != s.clip:
				_switch(s, c)
		_drive(s, dt)
		s.anim.update(dt)
		if s.clip == "walk":
			_walk_speed = WALK_SPEED

func _switch(s: Slot, c: String) -> void:
	if s.anim.dead:
		s.anim.revive()
	s.clip = c
	s.fired = 0
	s.anim.set_speed(0.0)
	s.anim.end_dash()

func _drive(s: Slot, dt: float) -> void:
	var lt := fmod(s.t, 2.4) if s.cycle else s.t
	match s.clip:
		"walk":
			s.anim.set_speed(WALK_SPEED)
		"cast":
			var period := 0.5
			var n := int(lt / period)
			if n >= s.fired and lt - n * period < dt * 1.5:
				s.fired = n + 1
				s.anim.play_cast(Vector2(0.4, -1.0) if n % 2 == 0 else Vector2.ZERO)
		"dash":
			var u := fmod(lt, 1.1)
			if s.fired == 0 and u < 0.16:
				s.anim.play_dash()
				s.fired = 1
			elif s.fired == 1 and u >= 0.16:
				s.anim.end_dash()
				s.fired = 2
			elif s.fired == 2 and u < 0.1:
				s.fired = 0
		"hurt":
			if fmod(lt, 0.9) < dt:
				s.anim.play_hurt()
		"levelup":
			if fmod(lt, 1.5) < dt:
				s.anim.play_levelup()
		"showoff":
			if fmod(lt, 2.0) < dt:
				s.anim.play_showoff()
		"death":
			var u := fmod(lt, 2.2)
			if s.anim.dead and u < dt * 2.0 and lt > 1.0:
				s.anim.revive()
			if not s.anim.dead and u < 1.5:
				s.anim.play_death()
