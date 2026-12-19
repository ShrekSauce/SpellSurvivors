class_name SpellPreview
extends Control
## A looping, silent clip of one spell in a rounded frame (the hover preview on the level-up cards and in the Grimoire).
## The clips are sprite sheets recorded from the real game (tools/record_spell_clip.py): art/previews/<id>.webp, a lossy WebP grid of
## 320x180 frames; art/previews/clip_index.gd says how many and at what fps. A spell with no clip is simply hidden (`has_clip` tells
## the host up front, so it can skip the pop-up delay too).
##
##   var pv := SpellPreview.new()
##   pv.size = Vector2(320, 180)         # the host sizes it; the footage is stretched to the node
##   pv.show_spell("bolt", accent)       # decodes on a worker thread, fades in when ready; no clip: stays hidden
##   pv.hide_clip()                      # hides and frees the decoded sheet (about 15 MB)
##
## Purely local UI: it reads nothing from the sim and never touches it, so it cannot affect the co-op pick timer.

const DIR := "res://art/previews/"
const SHADER := preload("res://scenes/ui/spell_preview.gdshader")
const FADE_IN := 0.18
const RADIUS := 14.0
const BORDER := 3.0

var spell_id := ""
var accent := Color(0.7, 0.8, 1.0)
var _mat: ShaderMaterial
var _view: ColorRect
var _tex: ImageTexture
var _meta := {}
var _jobs: Array = []      # [{id, job, spell_id}] worker-thread decodes in flight (reaped in _process)
var _want := 0             # serial of the latest request: older decodes are thrown away when they land
var _t0 := 0.0             # wall-clock start of the loop (Engine.time_scale and tree pauses do not matter)
var _shown_at := 0.0
var _frame := -1

## Is there a clip for this spell? (A cheap table look-up, no file access.)
static func has_clip(id: String) -> bool:
	return SpellClipIndex.CLIPS.has(id)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS   # also plays inside the pause menu (the Grimoire)
	visible = false
	custom_minimum_size = Vector2(320, 180)
	size = custom_minimum_size
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_view = ColorRect.new()
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.material = _mat
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_view)
	resized.connect(_sync_size)
	set_process(false)
	_sync_size()

func _sync_size() -> void:
	_mat.set_shader_parameter("rect_px", size)
	_mat.set_shader_parameter("radius", RADIUS)
	_mat.set_shader_parameter("border", BORDER)

## Starts (or restarts) the preview of `id`. Returns false, and stays hidden, when that spell has no clip.
func show_spell(id: String, p_accent := Color(0.7, 0.8, 1.0)) -> bool:
	if not has_clip(id):
		hide_clip()
		return false
	if id == spell_id and visible:
		return true
	_release()
	spell_id = id
	accent = p_accent
	_meta = SpellClipIndex.CLIPS[id]
	_want += 1
	_mat.set_shader_parameter("border_color", Color(accent.r, accent.g, accent.b, 1.0))
	_mat.set_shader_parameter("loaded", 0.0)
	_mat.set_shader_parameter("alpha", 0.0)
	_shown_at = Time.get_ticks_msec() / 1000.0
	visible = true
	var job := _Job.new()
	job.path = "%s%s.webp" % [DIR, id]
	var task := WorkerThreadPool.add_task(job.run, false, "spell preview " + id)
	_jobs.append({"task": task, "job": job, "serial": _want})
	set_process(true)
	return true

## Hides the preview and drops the decoded sheet. Safe to call any time (also when nothing is showing).
func hide_clip() -> void:
	_release()
	spell_id = ""
	visible = false
	_want += 1   # a decode still in flight is discarded when it lands
	_reap(false)
	set_process(not _jobs.is_empty())

## True once the footage is on screen (the sheet has decoded and the first frame is drawn).
func is_playing() -> bool:
	return _tex != null and visible

func _release() -> void:
	_tex = null
	_frame = -1
	_mat.set_shader_parameter("sheet", null)
	_mat.set_shader_parameter("loaded", 0.0)

func _process(_dt: float) -> void:
	_reap(true)
	var now := Time.get_ticks_msec() / 1000.0
	if not visible:
		set_process(not _jobs.is_empty())
		return
	if _tex == null:
		_mat.set_shader_parameter("pulse", now * 4.0)
		_mat.set_shader_parameter("alpha", clampf((now - _shown_at) / FADE_IN, 0.0, 1.0))   # the empty frame fades in at once
		return
	var f := int((now - _t0) * float(_meta["fps"])) % int(_meta["frames"])
	if f != _frame:
		_frame = f
		_mat.set_shader_parameter("frame", float(f))
	_mat.set_shader_parameter("alpha", clampf((now - _shown_at) / FADE_IN, 0.0, 1.0))

## Collects finished decodes: the newest wanted one becomes the sheet texture, the rest are dropped.
func _reap(use: bool) -> void:
	for k in range(_jobs.size() - 1, -1, -1):
		var e: Dictionary = _jobs[k]
		if not WorkerThreadPool.is_task_completed(e["task"]):
			continue
		WorkerThreadPool.wait_for_task_completion(e["task"])
		_jobs.remove_at(k)
		var job: _Job = e["job"]
		if use and e["serial"] == _want and job.image != null and visible:
			_tex = ImageTexture.create_from_image(job.image)
			_mat.set_shader_parameter("sheet", _tex)
			_mat.set_shader_parameter("grid", Vector2(float(_meta["cols"]), float(_meta["rows"])))
			_mat.set_shader_parameter("frame_px", Vector2(float(_meta["w"]), float(_meta["h"])))
			_mat.set_shader_parameter("frame", 0.0)
			_mat.set_shader_parameter("loaded", 1.0)
			_t0 = Time.get_ticks_msec() / 1000.0
			_shown_at = _t0
		elif use and e["serial"] == _want and job.image == null:
			push_warning("SpellPreview: could not load " + job.path)

func _exit_tree() -> void:
	for e in _jobs:
		WorkerThreadPool.wait_for_task_completion(e["task"])
	_jobs.clear()

## The worker-thread half: reads and decodes one sheet. Nothing in it touches the scene tree.
class _Job extends RefCounted:
	var path := ""
	var image: Image
	func run() -> void:
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():
			return
		var img := Image.new()
		if img.load_webp_from_buffer(bytes) == OK:
			image = img
