class_name IntroScene
extends Node
## Launch scene: the 7-second opening cutscene ("Last stand"), then the main menu. One script-driven timeline `r`
## (real seconds); the 3D set lives in IntroWorld inside its own SubViewport so the final dissolve into the menu's
## own 3D backdrop is a plain alpha fade. The menu is loaded on a thread during the cutscene and added to the tree
## (hidden behind the white flash) at the blast, so the handoff never hitches.
##
##   0.00-2.50  beat 1  grass-level push-in towards the wizard
##   2.50-4.50  beat 2  crane + orbit, red eyes open (a few, dozens, hundreds)
##   4.50-5.50  beat 3  hero close-up, staff charges, world time slows (only the cutscene's own clock, never Engine.time_scale)
##   5.50-7.00  beat 4  blast (shockwave, bodies thrown) 5.50-5.88, white flash, logo slam, dissolve to the menu, bars open, logo settles onto the menu's logo
##
## Dev flags (after `--`): --intro forces it, --no-intro suppresses it. Any other dev / test flag (any user arg at all)
## and headless runs skip it, so every existing flow behaves exactly as before.
##   --intro-shots=<dir>   fixed-step run, saves a frame every 0.25 s (then quits)
##   --intro-perf          real-time run, prints frame-time stats per beat (then quits)
##   --intro-skip-at=<s>   presses a key at that timeline time, prints the menu state afterwards (then quits)

const MENU_PATH := "res://scenes/ui/menu/main_menu.tscn"
const LOGO := "res://assets/logo/logo.png"
const SH := "res://scenes/intro/"
const DURATION := 7.0
const SKIP_FADE := 0.15
const SKIP_GRACE := 0.25   # keys in the first moments (the launch click) don't skip
const SCOPE := 2.39        # letterbox aspect
const BLAST := IntroWorld.BLAST
const WHITEOUT := 0.38     # the white-out starts this long after the staff fires: the shockwave and the thrown bodies are seen first
const SWAP_AT := 5.93      # the menu is added while the flash is already nearly opaque
const SLAM_AT := 5.98      # the logo hits when the screen is fully white
const DISSOLVE_AT := 6.15
const LOGO_FLY_AT := 6.35
const THEME := preload("res://scenes/ui/chunky_theme.tres")

enum State { LOADING, PLAYING, SKIPPING, DONE }

var _state := State.LOADING
var _layer: CanvasLayer
var _root: Control
var _sub: SubViewport
var _view: TextureRect
var _bg: ColorRect
var _world: IntroWorld
var _post: ColorRect
var _bar_t: ColorRect
var _bar_b: ColorRect
var _flash: ColorRect
var _burst: TextureRect
var _logo: TextureRect
var _hint: Label
var _black: ColorRect
var _sparks: CPUParticles2D
var _post_mat: ShaderMaterial
var _audio := IntroAudio.new()
var _menu: Node
var _logo_target := Rect2(60, 28, 480, 217)
var _r := 0.0
var _w := 0.0
var _t0 := 0
var _last_r := 0.0
var _slammed := false
var _slam_t0 := -1.0
var _sparked := false
var _menu_scene_set := false
var _menu_shown := false
var _args: PackedStringArray
var _shots_dir := ""
var _shot_next := 0
var _perf := false
var _skip_at := -1.0
var _frame_ms := PackedFloat32Array()
var _frame_beat := PackedInt32Array()
var _skip_requested := false
var _only: Array[float] = []

## True when this launch should show the cutscene.
static func should_play() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--no-intro" in args:
		return false
	if "--intro" in args:
		return true
	if DisplayServer.get_name() == "headless":
		return false
	if not args.is_empty():
		return false   # any dev / test flag: behave exactly as before
	return GameSettings.intro_enabled

func _ready() -> void:
	_args = OS.get_cmdline_user_args()
	if not should_play():
		set_process(false)
		set_process_input(false)
		get_tree().change_scene_to_file.call_deferred(MENU_PATH)
		return
	if DisplayServer.get_name() == "headless":   # --intro forced in a headless run: nothing to draw, just hand over
		set_process(false)
		get_tree().change_scene_to_file.call_deferred(MENU_PATH)
		return
	for a in _args:
		if a.begins_with("--intro-shots="):
			_shots_dir = a.substr(14)
		elif a.begins_with("--intro-only="):   # dev: only save these timeline moments, e.g. --intro-only=1.0,3.5
			for x in a.substr(13).split(","):
				_only.append(float(x))
		elif a == "--intro-perf":
			_perf = true
		elif a.begins_with("--intro-skip-at="):
			_skip_at = float(a.substr(16))
	Sim.map_id = "park"
	Sim.enter_idle()   # the park scenery reads the sim's map; also pins Engine.time_scale to 1
	ResourceLoader.load_threaded_request(MENU_PATH)
	_audio.start_synth()
	_build_overlay()
	_boot.call_deferred()

# ------------------------------------------------------------------------------------------------ boot

func _boot() -> void:
	var t_boot := Time.get_ticks_msec()
	await get_tree().process_frame
	_sub = SubViewport.new()
	_sub.own_world_3d = true
	_sub.handle_input_locally = false
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sub.size = _pixel_size()
	_sub.transparent_bg = false
	add_child(_sub)
	GraphicsPreset.apply(_sub)
	_world = IntroWorld.new()
	_sub.add_child(_world)
	_world.build()
	var t_build := Time.get_ticks_msec()
	_view.texture = _sub.get_texture()
	get_window().size_changed.connect(func(): if _sub: _sub.size = _pixel_size())
	# warm every material / shader variant while the screen is still black
	_world.warm()
	for i in 3:
		await get_tree().process_frame
	_world.update(0.0, 0.0, 0.0)
	var t_warm := Time.get_ticks_msec()
	_ensure_menu()   # built now, under black, and kept hidden: no hitch at the flash
	_menu.call("intro_hold", true)
	var t_menu := Time.get_ticks_msec()
	_audio.finish_synth()
	var t_synth := Time.get_ticks_msec()
	_audio.begin(get_tree().root, _world.eye_times())
	await get_tree().process_frame
	if _perf:
		print("INTRO_BOOT total_ms=%d (process start to first cutscene frame): engine+autoloads %d, world build %d, warm %d, menu build %d, wait for audio synth %d" % [
			Time.get_ticks_msec(), t_boot, t_build - t_boot, t_warm - t_build, t_menu - t_warm, t_synth - t_menu])
	_bg.visible = false   # the 3D view covers the screen now; the menu's own 3D has to show through at the end
	_state = State.PLAYING
	_t0 = Time.get_ticks_usec()
	if _shots_dir != "":
		DirAccess.make_dir_recursive_absolute(_shots_dir)
		_shots_loop()

func _pixel_size() -> Vector2i:
	var s := get_window().size
	return Vector2i(maxi(s.x, 320), maxi(s.y, 180))

func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_root)
	var bg := ColorRect.new()
	_bg = bg
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)
	_view = TextureRect.new()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_view)
	# film finish: screen-reading grade on Forward+ HIGH, an alpha vignette + grain everywhere else
	_post = ColorRect.new()
	_post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_mat = ShaderMaterial.new()
	var fancy := RenderingServer.get_current_rendering_method() == "forward_plus" and not GraphicsPreset.low()
	_post_mat.shader = load(SH + ("intro_post.gdshader" if fancy else "intro_grain.gdshader"))
	_post.material = _post_mat
	_root.add_child(_post)
	# flash: a radial burst that grows out of the crystal, then a full white wash
	_burst = TextureRect.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.85, 0.95, 1, 0.75), Color(0.7, 0.9, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	_burst.texture = gt
	_burst.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_burst.size = Vector2(256, 256)
	_burst.pivot_offset = Vector2(128, 128)
	_burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_burst.visible = false
	_root.add_child(_burst)
	# letterbox (above the burst, below the white-out)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash)
	# letterbox bars sit ABOVE the white-out (a flash drawn over them turned the bars grey while it faded); they step aside
	# only while the flash is nearly opaque, see _update_overlay
	_bar_t = _bar(true)
	_bar_b = _bar(false)
	# logo + sparks
	_logo = TextureRect.new()
	_logo.texture = load(LOGO)
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.visible = false
	_root.add_child(_logo)
	_sparks = CPUParticles2D.new()
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.amount = 50 if GraphicsPreset.low() else 120
	_sparks.lifetime = 0.9
	_sparks.direction = Vector2(0, -1)
	_sparks.spread = 180.0
	_sparks.initial_velocity_min = 260.0
	_sparks.initial_velocity_max = 760.0
	_sparks.gravity = Vector2(0, 520)
	_sparks.damping_min = 90.0
	_sparks.damping_max = 220.0
	_sparks.scale_amount_min = 2.0
	_sparks.scale_amount_max = 8.0
	var sg := Gradient.new()
	sg.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	sg.colors = PackedColorArray([Color(1, 1, 0.9, 1), Color(1, 0.75, 0.25, 1), Color(1, 0.3, 0.1, 0)])
	_sparks.color_ramp = sg
	var cm := CanvasItemMaterial.new()
	cm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_sparks.material = cm
	_root.add_child(_sparks)
	# skip hint
	_hint = Label.new()
	_hint.text = "tap / press any key to skip"
	_hint.theme_type_variation = "DevLabel"
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_left = -360
	_hint.offset_top = -44
	_hint.offset_right = -22
	_hint.offset_bottom = -14
	_hint.modulate.a = 0.0
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint)
	# black wash for the opening fade and the skip fade
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 1)
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_black)

func _bar(top: bool) -> ColorRect:
	var b := ColorRect.new()
	b.color = Color.BLACK
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(b)
	return b

# ------------------------------------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	if _state == State.SKIPPING:
		if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch:
			get_viewport().set_input_as_handled()   # a second key mash during the fade must not press a hidden menu button
		return
	if _state == State.DONE:
		return
	var press := false
	if event is InputEventKey and event.pressed and not event.echo:
		press = true
	elif event is InputEventMouseButton and event.pressed:
		press = true
	elif event is InputEventJoypadButton and event.pressed:
		press = true
	elif event is InputEventScreenTouch and event.pressed:
		press = true
	if not press:
		return
	get_viewport().set_input_as_handled()
	if _state == State.PLAYING and _r >= SKIP_GRACE:
		skip()

## Skips to the menu: 0.15 s fade to black (audio fades with it), menu appears, short fade back in.
func skip() -> void:
	if _state != State.PLAYING:
		return
	_state = State.SKIPPING
	_audio.fade_out(SKIP_FADE)
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 1.0, SKIP_FADE)
	tw.tween_callback(_finish_skip)

func _finish_skip() -> void:
	_ensure_menu()
	_menu.call("intro_hold", false)
	_menu.call("intro_logo_visible", true)
	_menu_shown = true
	_world_off()
	_set_current_menu()
	_menu.call("intro_ui_alpha", 1.0)
	_logo.visible = false
	_flash.color.a = 0.0
	_burst.visible = false
	_bar_t.visible = false
	_bar_b.visible = false
	_post.visible = false
	_hint.visible = false
	_view.visible = false
	var m := get_tree().root.get_node_or_null("Audio")
	if m and m.has_method("music"):
		m.call("music", "menu_uku", 0.8)
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 0.0, 0.18)
	tw.tween_callback(_done)

# ------------------------------------------------------------------------------------------------ menu handoff

func _ensure_menu() -> void:
	if _menu != null:
		return
	var ps: PackedScene = ResourceLoader.load_threaded_get(MENU_PATH)
	if ps == null:
		ps = load(MENU_PATH)
	_menu = ps.instantiate()
	get_tree().root.add_child(_menu)   # sibling of this scene: its _ready (park build) runs now
	_menu.call("intro_ui_alpha", 0.0)

func _set_current_menu() -> void:
	if _menu_scene_set:
		return
	_menu_scene_set = true
	get_tree().current_scene = _menu   # music, pause logic etc. now see the menu as the scene

func _world_off() -> void:
	if _world:
		_world.queue_free()
		_world = null
	if _sub:
		_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _done() -> void:
	if _state == State.DONE:
		return
	_state = State.DONE
	if _menu_scene_set == false and _menu != null:
		_set_current_menu()
	if _perf:
		_print_perf()
	var tree := get_tree()
	if _skip_at >= 0.0:   # dev: let the cutscene free itself, then look at what is left
		var at := _skip_at
		queue_free()
		tree.create_timer(0.6).timeout.connect(func():
			_print_report(tree, at)
			tree.quit())
		return
	if _shots_dir != "" or _perf:
		tree.quit()
		return
	queue_free()

# ------------------------------------------------------------------------------------------------ timeline

func _process(delta: float) -> void:
	if _state != State.PLAYING:
		return
	if _shots_dir != "":
		return   # the shots loop drives the clock
	var r := float(Time.get_ticks_usec() - _t0) / 1000000.0
	if _skip_at >= 0.0 and r >= _skip_at and not _skip_requested:
		_skip_requested = true
		_r = r
		skip()
		return
	_tick(r)
	if _perf:
		if r > 0.05:   # the very first delta spans the boot, not the cutscene
			if delta > 0.03:
				print("INTRO_SPIKE r=%.3f ms=%.1f" % [r, delta * 1000.0])
			_frame_ms.append(delta * 1000.0)
			_frame_beat.append(_beat(r))

func _beat(r: float) -> int:
	return 1 if r < IntroWorld.B2 else (2 if r < IntroWorld.B3 else (3 if r < IntroWorld.B4 else 4))

func _shots_loop() -> void:
	var dt := 1.0 / 30.0
	var r := 0.0
	var next_shot := 0.0
	_t0 = 0
	while r <= DURATION + 0.001 and _state == State.PLAYING:
		if _skip_at >= 0.0 and r >= _skip_at:
			skip()
			return
		_tick(r)
		if not _only.is_empty():
			var hit := false
			for x in _only:
				if absf(x - r) < dt * 0.5:
					hit = true
					next_shot = x
			if not hit:
				r += dt
				continue
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
		else:
			await RenderingServer.frame_post_draw
		if r >= next_shot - 0.0001 or not _only.is_empty():
			var img := get_viewport().get_texture().get_image()
			var path := "%s/intro_%05.2f.png" % [_shots_dir, next_shot]
			img.save_png(path)
			print("SHOT saved ", path)
			next_shot += 0.25 if _only.is_empty() else 0.0
		r += dt
	_state = State.PLAYING
	_finish_normal()

func _tick(r: float) -> void:
	var dr := maxf(r - _last_r, 0.0)
	_last_r = r
	_r = r
	var speed := IntroWorld.speed_at(r)
	_w += dr * speed
	if _world:
		_world.shake_trauma = maxf(0.0, 1.0 - (r - SLAM_AT) * 3.0) if (r > SLAM_AT and r < 6.3) else 0.0
		_world.update(r, _w, dr * speed)
	_update_overlay(r)
	_audio.update(r, speed)
	if r >= SWAP_AT and not _menu_shown:
		_menu_shown = true
		_menu.call("intro_logo_visible", false)
		_menu.call("intro_hold", false)   # the menu's 3D backdrop starts drawing under the flash (its UI is still at alpha 0)
		_menu.call("intro_ui_alpha", 0.0)
	if r >= DISSOLVE_AT and not _menu_scene_set:
		_set_current_menu()
	if r >= DURATION:
		_finish_normal()

func _finish_normal() -> void:
	if _state == State.DONE or _state == State.SKIPPING:
		return
	_ensure_menu()
	_menu.call("intro_hold", false)
	_menu.call("intro_logo_visible", true)
	_menu_shown = true
	_set_current_menu()
	_menu.call("intro_ui_alpha", 1.0)
	_world_off()
	_state = State.SKIPPING   # no more input handling; _done frees the scene
	_done()

# ------------------------------------------------------------------------------------------------ overlay

func _update_overlay(r: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	_black.color.a = 1.0 - IntroWorld.smoother(r / 0.7) if _state == State.PLAYING else _black.color.a
	# letterbox: closed 2.39:1 bars, they slide away as the menu arrives
	var full := maxf(0.0, (vp.y - vp.x / SCOPE) * 0.5)
	var h := full * (1.0 - IntroWorld.smoother((r - 6.15) / 0.75))
	_bar_t.position = Vector2(0, 0)
	_bar_t.size = Vector2(vp.x, h)
	_bar_b.position = Vector2(0, vp.y - h)
	_bar_b.size = Vector2(vp.x, h)
	# skip hint: in at 0.5 s, gone after 2 s
	_hint.modulate.a = clampf((r - 0.5) / 0.3, 0.0, 1.0) * (1.0 - clampf((r - 2.0) / 0.4, 0.0, 1.0)) * 0.8
	# film finish fades out with the bars
	var amt := 1.0 - IntroWorld.smoother((r - 6.2) / 0.7)
	_post_mat.set_shader_parameter("amt", amt)
	_post_mat.set_shader_parameter("t", fmod(r, 10.0))
	_post_mat.set_shader_parameter("shock", clampf(1.0 - (r - BLAST) * 3.0, 0.0, 1.0) if r >= BLAST else 0.0)
	_post.visible = amt > 0.001
	# the flash: a radial burst from the crystal, then everything white, then it clears
	var bt := r - (BLAST - 0.02)
	_burst.visible = bt >= 0.0 and bt < 0.3
	if _burst.visible and _world:
		var sp := _world.camera.unproject_position(_world.crystal_pos) if not _world.camera.is_position_behind(_world.crystal_pos) else vp * 0.5
		var s := lerpf(0.2, 3.5, IntroWorld.ease_out(bt / 0.3, 2.2))
		_burst.scale = Vector2.ONE * s
		_burst.position = sp * (vp / Vector2(get_viewport().get_visible_rect().size)) - Vector2(128, 128)
		_burst.modulate.a = 0.5 * (1.0 - IntroWorld.smoother(bt / 0.26))
	var fa := 0.0
	if r >= BLAST + WHITEOUT:
		fa = IntroWorld.smoother((r - (BLAST + WHITEOUT)) / 0.1)
		if r > SLAM_AT + 0.08:
			fa = 1.0 - IntroWorld.ease_out((r - (SLAM_AT + 0.08)) / 0.55, 2.2)
	_flash.color.a = fa
	var bar_a := 1.0 - IntroWorld.smoother((fa - 0.55) / 0.35)   # full white-out: no bars; otherwise solid black
	_bar_t.modulate.a = bar_a
	_bar_b.modulate.a = bar_a
	# dissolve the cutscene's 3D into the menu's own backdrop
	_view.modulate.a = 1.0 - IntroWorld.smoother((r - 6.15) / 0.65)
	if _menu:
		_menu.call("intro_ui_alpha", IntroWorld.smoother((r - 6.5) / 0.5))
	_update_logo(r, vp)

func _update_logo(r: float, vp: Vector2) -> void:
	if r < SLAM_AT:
		_logo.visible = false
		return
	if _slam_t0 < 0.0:
		_slam_t0 = r
	_logo.visible = _state != State.SKIPPING
	var tex := _logo.texture.get_size()
	var big_w := minf(vp.x * 0.62, vp.y * 0.62 * tex.x / tex.y * 1.0)
	var big := Vector2(big_w, big_w * tex.y / tex.x)
	var c := vp * 0.5
	if not _slammed:
		_slammed = true
		_sparks.position = c
		_sparks.restart()
		_sparks.emitting = true
	# slam: scale punch from 1.7 down past 1 and settle (back-ease), hits at 5.88
	var u := clampf((r - _slam_t0) / 0.26, 0.0, 1.0)
	var punch := 1.0 + 0.7 * pow(1.0 - u, 3.0) + 0.06 * sin(u * PI) * (1.0 - u) - 0.0
	var pos_c := c
	# a few frames of shake on the impact
	var sh := exp(-(r - _slam_t0) * 9.0) * 14.0
	pos_c += Vector2(sin(r * 190.0), cos(r * 173.0)) * sh
	var size := big * punch
	var rect := Rect2(pos_c - size * 0.5, size)
	if r >= LOGO_FLY_AT and _menu:
		_logo_target = _menu.call("intro_logo_rect")
		var f := IntroWorld.smoother((r - LOGO_FLY_AT) / 0.55)
		rect = Rect2(rect.position.lerp(_logo_target.position, f), rect.size.lerp(_logo_target.size, f))
		# keep the aspect box the same as the menu's (KEEP_ASPECT inside an identical rect)
	_logo.position = rect.position
	_logo.size = rect.size
	if r >= LOGO_FLY_AT + 0.55 and _menu:   # landed: hand the logo over to the menu's own copy
		_menu.call("intro_logo_visible", true)
		_logo.visible = false
		return
	_logo.modulate.a = clampf((r - _slam_t0) / 0.03, 0.0, 1.0)

# ------------------------------------------------------------------------------------------------ dev reports

func _print_perf() -> void:
	var by_beat := {}
	for i in _frame_ms.size():
		var b := _frame_beat[i]
		if not by_beat.has(b):
			by_beat[b] = []
		(by_beat[b] as Array).append(_frame_ms[i])
	var all := _frame_ms.duplicate()
	all.sort()
	print("INTRO_PERF renderer=%s low=%s frames=%d avg_ms=%.2f p95_ms=%.2f p99_ms=%.2f max_ms=%.2f" % [
		RenderingServer.get_current_rendering_method(), GraphicsPreset.low(), all.size(), _avg(all),
		all[int(all.size() * 0.95)] if all.size() > 0 else 0.0, all[int(all.size() * 0.99)] if all.size() > 0 else 0.0,
		all[all.size() - 1] if all.size() > 0 else 0.0])
	for b in [1, 2, 3, 4]:
		if by_beat.has(b):
			var a := PackedFloat32Array(by_beat[b] as Array)
			var sorted := a.duplicate()
			sorted.sort()
			print("  beat %d: frames=%d avg=%.2f max=%.2f" % [b, a.size(), _avg(a), sorted[sorted.size() - 1]])

func _avg(a: PackedFloat32Array) -> float:
	if a.is_empty():
		return 0.0
	var t := 0.0
	for v in a:
		t += v
	return t / a.size()

static func _print_report(tree: SceneTree, at: float) -> void:
	var n := 0
	var players := 0
	var stack: Array = [tree.root]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if (c is IntroScene or c is IntroWorld) and not c.is_queued_for_deletion():
			n += 1
		if c is AudioStreamPlayer and (c as AudioStreamPlayer).playing and (c as AudioStreamPlayer).stream is AudioStreamWAV:
			players += 1
		stack.append_array(c.get_children())
	var audio := tree.root.get_node_or_null("Audio")
	var mus: String = audio.call("current_music") if audio and audio.has_method("current_music") else "?"
	var menu := tree.current_scene
	print("INTRO_REPORT skip_at=%.2f time_scale=%.2f current_scene=%s intro_nodes_left=%d intro_sounds_playing=%d music=%s menu_ui_visible=%s focus=%s" % [
		at, Engine.time_scale, menu.name if menu else "null", n, players, mus,
		(menu.get("_ui_layer") as CanvasLayer).visible if menu else "?",
		tree.root.gui_get_focus_owner().get_parent().name if tree.root.gui_get_focus_owner() else "none"])
