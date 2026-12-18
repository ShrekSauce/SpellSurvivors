class_name WizardSelect
extends CanvasLayer
## "Choose your wizard" screen (mockup art/ui_mockups/char_select.html, option B): six dark navy cards,
## each with a live, slowly turning 3D preview of the real wizard model (own SubViewport + World3D),
## the element tag, the name and the "start spell · passive" line. The selected card glows in its element
## colour. Mouse (click a card), keyboard (left / right, 1-6, Enter starts, Esc backs out) and gamepad
## (d-pad / stick, A starts, B backs out). Reusable: add it to a scene and call open(). It never
## starts the run itself, it emits `start_run(wizard_id)` so the owner can put the id into the join data.
## Locked wizards (core/meta_progress.gd, Meta.is_unlocked) show as a black silhouette with a padlock and a gold
## "TO UNLOCK" plate (condition + progress bar); they can be looked at but START RUN is refused for them.

signal start_run(wizard_id: String)
signal closed

const THEME := preload("res://scenes/ui/chunky_theme.tres")
const INK := Color("#222222")
const NAVY := Color("#202340")
const NAVY_EDGE := Color("#3a3f66")
const PIC_BG := Color("#2b3150")

var selected := 0
var _cards: Array[WizardCard] = []
var _back: LiftButton
var _go: LiftButton
var _root: Control

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var shade := ColorRect.new()   # rgba(20,20,40,.55) over the park backdrop; also swallows the mouse
	shade.color = Color(20 / 255.0, 20 / 255.0, 40 / 255.0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)

	var title := Label.new()
	title.text = "CHOOSE YOUR WIZARD"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 30
	title.offset_bottom = 110
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_outline_color", NAVY)
	title.add_theme_constant_override("outline_size", 18)
	title.add_theme_color_override("font_shadow_color", NAVY)
	title.add_theme_constant_override("shadow_offset_y", 7)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(title)

	# Card row: left/right 4% margins, ~144 px from the top (mockup: row at 20%).
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_left = 36
	row.offset_right = -36
	row.offset_top = 128
	row.add_theme_constant_override("separation", 10)
	_root.add_child(row)
	var defs := WizardDef.all()
	for i in defs.size():
		var c := WizardCard.new()
		c.setup(defs[i], i)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.focus_entered.connect(select.bind(i))
		c.activated.connect(_on_go)
		row.add_child(c)
		_cards.append(c)

	_back = LiftButton.new().setup("BACK", "ChunkyButton", Vector2(190, 62), 28)
	_go = LiftButton.new().setup("START RUN", "ChunkyButtonGo", Vector2(320, 72), 36)
	_back.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_back.offset_left = 64
	_back.offset_top = -92
	_back.offset_right = 64 + 190
	_back.offset_bottom = -92 + 62
	_go.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_go.offset_left = -160
	_go.offset_right = 160
	_go.offset_top = -100
	_go.offset_bottom = -28
	_root.add_child(_back)
	_root.add_child(_go)
	_back.pressed.connect(close)
	_go.pressed.connect(_on_go)
	_go.button.add_theme_stylebox_override("disabled", LiftButton._flat(Color("#d9d9d9"), 12, 3, Color("#7a7a7a"), true))
	_go.button.add_theme_color_override("font_disabled_color", Color("#8a8a8a"))
	_wire_focus()

func _wire_focus() -> void:
	for i in _cards.size():
		var c := _cards[i]
		c.focus_neighbor_left = _cards[maxi(i - 1, 0)].get_path()
		c.focus_neighbor_right = _cards[mini(i + 1, _cards.size() - 1)].get_path()
		c.focus_neighbor_top = c.get_path()
		c.focus_neighbor_bottom = _go.button.get_path()
	_go.button.focus_neighbor_top = _cards[0].get_path()
	_go.button.focus_neighbor_left = _back.button.get_path()
	_go.button.focus_neighbor_right = _go.button.get_path()
	_go.button.focus_neighbor_bottom = _go.button.get_path()
	_back.button.focus_neighbor_top = _cards[0].get_path()
	_back.button.focus_neighbor_left = _back.button.get_path()
	_back.button.focus_neighbor_right = _go.button.get_path()
	_back.button.focus_neighbor_bottom = _back.button.get_path()

## Caption of the big button ("START RUN"; the co-op lobby uses "CONFIRM").
func set_go_text(text: String) -> void:
	_go.button.text = text

## Shows the screen with `wizard_id` preselected.
func open(wizard_id: String) -> void:
	visible = true
	refresh_locks()
	var idx := 0
	for i in WizardDef.all().size():
		if WizardDef.all()[i].id == wizard_id:
			idx = i
	select(idx)
	_cards[idx].grab_focus()

func close() -> void:
	visible = false
	_go.button.text = "START RUN"
	closed.emit()

func select(i: int) -> void:
	if visible and i != selected:
		Audio.ui("ui_select_wizard")
	selected = clampi(i, 0, _cards.size() - 1)
	for k in _cards.size():
		_cards[k].set_selected(k == selected)
	_update_go()

## Re-reads Meta (unlocks and their progress) into every card.
func refresh_locks() -> void:
	for c in _cards:
		c.refresh_skin()
		c.set_lock({} if Meta.is_unlocked(c.def.id) else Meta.unlock_info(c.def.id))
	_update_go()

func _update_go() -> void:
	if _go and not _cards.is_empty():
		_go.button.disabled = _cards[selected].locked

func selected_id() -> String:
	return WizardDef.all()[selected].id

func _on_go() -> void:
	if not visible:
		return
	if _cards[selected].locked:
		Audio.ui("ui_error")
		_cards[selected].shake()   # can't start with a locked wizard
		return
	start_run.emit(selected_id())

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
	elif event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.keycode - KEY_1
		if n >= 0 and n < _cards.size():
			get_viewport().set_input_as_handled()
			select(n)
			_cards[n].grab_focus()


## One wizard card: navy panel, live 3D preview, element tag, name, "spell · passive".
class WizardCard extends Control:
	signal activated

	const WIDTH := 190.0    # six cards share the 1280 px canvas (it scales up to 1080p)
	const HEIGHT := 440.0
	const PIC_H := 246.0
	const LIFT := 8.0

	var def: WizardDef
	var locked := false
	var _desc: Label
	var _el: Label
	var _nm: Label
	var _why: PanelContainer
	var _why_text: Label
	var _why_bar: ProgressBar
	var _why_val: Label
	var _badge: Control
	var _model: Node3D
	var _panel: Panel
	var _style: StyleBoxFlat
	var _holder: Control        # lifts on select / hover
	var _spin: Node3D
	var _anim: WizardAnim
	var _t := 0.0
	var _selected := false
	var _hover := false
	var _tween: Tween
	var _sil_mat: StandardMaterial3D
	var _skin := ""            # skin id shown on the preview model ("" = default)

	func setup(p_def: WizardDef, index: int) -> void:
		def = p_def
		custom_minimum_size = Vector2(WIDTH, HEIGHT + LIFT)
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_holder = Control.new()
		_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_holder.offset_top = LIFT
		add_child(_holder)

		_panel = Panel.new()
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_style = StyleBoxFlat.new()
		_style.bg_color = NAVY
		_style.set_corner_radius_all(16)
		_style.set_border_width_all(3)
		_panel.add_theme_stylebox_override("panel", _style)
		_holder.add_child(_panel)

		# Live preview: transparent SubViewport over the lighter picture well.
		var well := ColorRect.new()
		well.color = PIC_BG
		well.mouse_filter = Control.MOUSE_FILTER_IGNORE
		well.position = Vector2(8, 8)
		well.size = Vector2(WIDTH - 16, PIC_H)
		_holder.add_child(well)
		var svc := SubViewportContainer.new()
		svc.stretch = true
		svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		svc.position = well.position
		svc.size = well.size
		_holder.add_child(svc)
		var sv := SubViewport.new()
		sv.own_world_3d = true
		sv.transparent_bg = true
		sv.msaa_3d = Viewport.MSAA_4X
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		svc.add_child(sv)
		_build_preview(sv)

		var num := Label.new()
		num.text = str(index + 1)
		num.position = Vector2(14, 12)
		num.add_theme_font_size_override("font_size", 18)
		num.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.add_child(num)

		var col := VBoxContainer.new()
		col.position = Vector2(8, PIC_H + 14)
		col.size = Vector2(WIDTH - 16, HEIGHT - PIC_H - 20)
		col.add_theme_constant_override("separation", 0)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.add_child(col)
		_el = _label(def.element, 15, def.accent_color, 0)
		col.add_child(_el)
		_nm = _label(def.display_name, 32, Color.WHITE, 0)
		col.add_child(_nm)
		_desc = _label("%s · %s" % [def.spell_label, def.passive_text], 17, Color(1, 1, 1, 0.85), 0)
		_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_desc.custom_minimum_size = Vector2(WIDTH - 24, 0)
		col.add_child(_desc)
		_build_lock_ui()

		mouse_entered.connect(func(): _hover = true; _refresh())
		mouse_exited.connect(func(): _hover = false; _refresh())
		focus_entered.connect(_refresh)
		focus_exited.connect(_refresh)
		set_selected(false)

	func _label(text: String, size: int, color: Color, outline: int) -> Label:
		var l := Label.new()
		l.text = text
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", color)
		if outline > 0:
			l.add_theme_color_override("font_outline_color", NAVY)
			l.add_theme_constant_override("outline_size", outline)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return l

	func _build_preview(sv: SubViewport) -> void:
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.62, 0.66, 0.85)
		env.ambient_light_energy = 0.75
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 0.95
		var we := WorldEnvironment.new()
		we.environment = env
		sv.add_child(we)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-40, -35, 0)
		sun.light_color = Color(1.0, 0.95, 0.86)
		sun.light_energy = 1.1
		sv.add_child(sun)
		var rim := DirectionalLight3D.new() # cool back light so dark models keep an edge
		rim.rotation_degrees = Vector3(-20, 150, 0)
		rim.light_color = def.accent_color
		rim.light_energy = 0.5
		sv.add_child(rim)
		_spin = Node3D.new()
		sv.add_child(_spin)
		_skin = Meta.skin_of(def.id)
		var model := SkinDefs.scene_for(def.id, _skin).instantiate() as Node3D   # wears the skin picked in the Wardrobe
		_model = model
		_spin.add_child(model)
		_anim = WizardAnim.new(model)
		SkinFx.setup(_anim, _skin)
		var cam := Camera3D.new()
		cam.fov = 32.0
		sv.add_child(cam)
		cam.look_at_from_position(Vector3(0, 0.8, 3.4), Vector3(0, 0.56, 0))
		_spin.rotation.y = PI + 0.6  # start in a 3/4 view facing the camera

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		_spin.rotation.y += delta * (0.7 if _selected else 0.35)
		_anim.update(delta, 0.0)

	## Padlock badge + "TO UNLOCK" plate (hidden while unlocked).
	func _build_lock_ui() -> void:
		_badge = LockBadge.new()
		_badge.custom_minimum_size = Vector2(44, 44)
		_badge.size = Vector2(44, 44)
		_badge.position = Vector2(WIDTH - 44 - 8, 8 + 8)
		_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge.visible = false
		_holder.add_child(_badge)
		_why = PanelContainer.new()
		var ps := StyleBoxFlat.new()
		ps.bg_color = Color("#171a35")
		ps.set_corner_radius_all(12)
		ps.set_border_width_all(2)
		ps.border_color = Color("#ffd23f")
		ps.content_margin_left = 8
		ps.content_margin_right = 8
		ps.content_margin_top = 6
		ps.content_margin_bottom = 7
		_why.add_theme_stylebox_override("panel", ps)
		_why.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_why.position = Vector2(8, HEIGHT - 8 - 112)
		_why.size = Vector2(WIDTH - 16, 112)
		_why.visible = false
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_why.add_child(v)
		var pill_row := CenterContainer.new()
		pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pill := PanelContainer.new()
		var pst := StyleBoxFlat.new()
		pst.bg_color = Color("#ffd23f")
		pst.set_corner_radius_all(99)
		pst.content_margin_left = 9
		pst.content_margin_right = 9
		pst.content_margin_top = 0
		pst.content_margin_bottom = 0
		pill.add_theme_stylebox_override("panel", pst)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pl := _label("TO UNLOCK", 11, NAVY, 0)
		pill.add_child(pl)
		pill_row.add_child(pill)
		v.add_child(pill_row)
		_why_text = _label("", 15, Color.WHITE, 0)
		_why_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_why_text.custom_minimum_size = Vector2(WIDTH - 36, 38)
		_why_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.add_child(_why_text)
		_why_bar = ProgressBar.new()
		_why_bar.show_percentage = false
		_why_bar.max_value = 100.0
		_why_bar.custom_minimum_size = Vector2(0, 14)
		_why_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg := StyleBoxFlat.new()
		bg.bg_color = NAVY_EDGE
		bg.set_corner_radius_all(7)
		bg.set_border_width_all(2)
		bg.border_color = Color("#0f1128")
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("#43d6ec")
		fill.set_corner_radius_all(5)
		_why_bar.add_theme_stylebox_override("background", bg)
		_why_bar.add_theme_stylebox_override("fill", fill)
		v.add_child(_why_bar)
		_why_val = _label("", 13, Color("#53ecff"), 0)
		v.add_child(_why_val)
		_holder.add_child(_why)

	## `info` = Meta.unlock_info() for a locked wizard, {} when playable.
	func set_lock(info: Dictionary) -> void:
		locked = not info.is_empty()
		_badge.visible = locked
		_why.visible = locked
		_desc.visible = not locked
		_el.modulate.a = 0.55 if locked else 1.0
		_nm.modulate.a = 0.55 if locked else 1.0
		_style.bg_color = Color("#232845") if locked else NAVY
		if locked:
			_why_text.text = str(info.text)
			_why_bar.value = maxf(float(info.pct), 3.0)
			_why_val.text = "%s / %s" % [info.have_text, info.need_text]
		_silhouette(locked)
		if locked and _anim:
			_anim.showoff_every = 0.0

	## The Wardrobe may have changed the skin of this wizard since the screen was built: swap the preview model.
	func refresh_skin() -> void:
		var skin := Meta.skin_of(def.id)
		if skin == _skin:
			return
		_skin = skin
		var was: Node3D = _model
		_model = SkinDefs.scene_for(def.id, skin).instantiate() as Node3D
		_spin.add_child(_model)
		was.queue_free()
		_anim = WizardAnim.new(_model)
		SkinFx.setup(_anim, skin)
		_anim.showoff_every = 7.0 if (_selected and not locked) else 0.0
		_silhouette(locked)

	func _silhouette(on: bool) -> void:
		if on and _sil_mat == null:
			_sil_mat = StandardMaterial3D.new()
			_sil_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_sil_mat.albedo_color = Color(0.03, 0.035, 0.075)
		for n in _model.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_override = _sil_mat if on else null

	func shake() -> void:
		var tw := create_tween()
		for x in [8.0, -8.0, 5.0, -5.0, 0.0]:
			tw.tween_property(_holder, "offset_left", x, 0.04)

	func set_selected(on: bool) -> void:
		if on and not _selected and _anim and not locked:
			_anim.play_showoff()
		_selected = on
		if _anim:
			_anim.showoff_every = 7.0 if (on and not locked) else 0.0
		_refresh()

	func _refresh() -> void:
		var lit := _selected
		_style.border_color = def.accent_color if lit else (def.accent_color.darkened(0.35) if _hover else NAVY_EDGE)
		_style.shadow_color = Color(def.accent_color.r, def.accent_color.g, def.accent_color.b, 0.75 if lit else 0.0)
		_style.shadow_size = 22 if lit else 0
		_style.shadow_offset = Vector2.ZERO
		var up := -LIFT if (_selected or _hover) else 0.0
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(_holder, "offset_top", LIFT + up, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()              # focus_entered selects this card
			if event.double_click:
				activated.emit()
			accept_event()
		elif event.is_action_pressed("ui_accept"):
			accept_event()
			activated.emit()


## Gold round padlock badge on a locked card (mockup .badge).
class LockBadge extends Control:
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		draw_circle(c + Vector2(0, 3), r - 1.0, NAVY)
		draw_circle(c, r - 1.0, NAVY)
		draw_circle(c, r - 4.0, Color("#ffd23f"))
		# padlock: shackle arc + body
		draw_arc(c + Vector2(0, -4.5), 6.0, PI, TAU, 14, NAVY, 3.0)
		draw_line(c + Vector2(-6, -4.5), c + Vector2(-6, -1.0), NAVY, 3.0)
		draw_line(c + Vector2(6, -4.5), c + Vector2(6, -1.0), NAVY, 3.0)
		draw_rect(Rect2(c.x - 9, c.y - 2, 18, 13), NAVY)
		draw_rect(Rect2(c.x - 7, c.y, 14, 9), Color("#ffd23f"))
		draw_rect(Rect2(c.x - 1.5, c.y + 2.5, 3, 4.5), NAVY)
