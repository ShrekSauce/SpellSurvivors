extends Node
## SpellPreview component test (2026-12-18). Headless is enough for the checks; add --shot=<png> in a rendered run for the 4x4 wall:
##   godot --path . --headless res://tests/spell_preview_test.tscn
##   godot --path . --position -10000,-10000 --audio-driver Dummy --resolution 1280x720 res://tests/spell_preview_test.tscn -- --shot=shots/previews/wall.png
## Prints "SPELLPREVIEW TEST PASS" or "... FAIL".

const BASE_IDS := ["bolt", "orbit", "nova", "fireball", "chain_spark", "thornline", "spirit_beam", "moon_glaive", "tentacle_slap",
	"garlic", "trail", "delayed_blasts", "mega_bomb", "traps", "ricochet", "time_bomb"]
var _fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("FAIL: ", what)

func _wait_playing(pv: SpellPreview, limit := 5.0) -> bool:
	var t := 0.0
	while t < limit:
		if pv.is_playing():
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return pv.is_playing()

func _ready() -> void:
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
	var total := 0
	for id in BASE_IDS:
		_check(SpellPreview.has_clip(id), "has_clip(%s)" % id)
		var path := "res://art/previews/%s.webp" % id
		_check(FileAccess.file_exists(path), "file " + path)
		_check(FileAccess.file_exists(path + ".import") and FileAccess.get_file_as_string(path + ".import").contains('importer="keep"'), "keep importer for " + id)
		total += FileAccess.get_file_as_bytes(path).size()
		if SpellClipIndex.CLIPS.has(id):
			var m: Dictionary = SpellClipIndex.CLIPS[id]
			_check(m["cols"] * m["rows"] >= m["frames"] and m["frames"] >= 40, "index for " + id)
	_check(total < 25 * 1024 * 1024, "all clips under 25 MB (%.1f MB)" % (total / 1048576.0))
	print("clips total: %.1f MB" % (total / 1048576.0))

	var pv := SpellPreview.new()
	add_child(pv)
	# no clip: stays hidden, returns false
	_check(not SpellPreview.has_clip("fusion_that_has_no_clip"), "no clip -> has_clip false")
	_check(not pv.show_spell("fusion_that_has_no_clip") and not pv.visible, "no clip -> hidden")
	# a clip: visible at once (placeholder), playing after the thread decoded it, frames advance
	_check(pv.show_spell("bolt") and pv.visible, "show_spell(bolt) shows the frame")
	_check(not pv.is_playing(), "not playing before the decode lands (it must not block)")
	_check(await _wait_playing(pv), "bolt decoded and playing")
	var seen := {}
	for i in 40:
		await get_tree().create_timer(0.05).timeout
		seen[pv._frame] = true
	_check(seen.size() >= 8, "frames advance (%d distinct in 2 s)" % seen.size())
	_check(pv._tex != null and pv._tex.get_width() == 2560, "sheet is 8 x 320 wide")
	# hide frees it
	pv.hide_clip()
	_check(not pv.visible and pv._tex == null and not pv.is_playing(), "hide_clip hides and frees the sheet")
	# fast switching: only the last request lands, the others are dropped without error
	pv.show_spell("orbit")
	pv.show_spell("nova")
	pv.show_spell("garlic")
	_check(await _wait_playing(pv) and pv.spell_id == "garlic" and pv._meta == SpellClipIndex.CLIPS["garlic"], "rapid switching ends on the last spell")
	pv.show_spell("orbit")
	pv.hide_clip()   # hidden again before the decode landed
	for i in 90:
		await get_tree().process_frame
	_check(not pv.visible and pv._tex == null and pv._jobs.is_empty(), "a decode that lands after hide_clip is dropped (visible=%s tex=%s jobs=%d)" % [pv.visible, pv._tex, pv._jobs.size()])
	pv.free()

	if shot != "":
		DirAccess.make_dir_recursive_absolute(shot.get_base_dir())
		var bg := ColorRect.new()
		bg.color = Color(0.09, 0.09, 0.14)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg)
		var wall: Array = []
		for k in BASE_IDS.size():
			var p := SpellPreview.new()
			p.size = Vector2(300, 169)
			p.position = Vector2(16 + (k % 4) * 316, 12 + (k / 4) * 177)
			add_child(p)
			p.show_spell(BASE_IDS[k], Sim.spell_def(BASE_IDS[k]).color if Sim.spell_def(BASE_IDS[k]) else Color.WHITE)
			wall.append(p)
		for p in wall:
			await _wait_playing(p, 10.0)
		await get_tree().create_timer(0.9).timeout
		get_viewport().get_texture().get_image().save_png(shot)
		print("SHOT ", shot)
	print("SPELLPREVIEW TEST ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
