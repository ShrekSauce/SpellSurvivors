class_name Grimoire
extends RefCounted
## The player's log of discovered fusions and evolutions, saved to user://grimoire.json
## ({"version": 1, "discovered": ["satellite_battery", "starfall_volley", ...]}). Result spell ids are the keys.
## Meta data, not run state: the sim never reads it. main.gd records discoveries from the spell_fused / spell_evolved events.

const DEFAULT_PATH := "user://grimoire.json"

static var path := DEFAULT_PATH   # tests point this elsewhere
static var _found: Dictionary = {}
static var _loaded := false

## Reads the file (a missing or broken file means nothing discovered yet).
static func load_file() -> void:
	_found = {}
	_loaded = true
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if data is Dictionary and data.get("discovered") is Array:
		for id in data["discovered"]:
			var sid := str(id)
			_found[Sim.LEGACY_SPELL_IDS.get(sid, sid)] = true   # retired ids (Wisp Choir, Ember Sprites) carry over to their remakes

static func save() -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var ids: Array = _found.keys()
	ids.sort()
	f.store_string(JSON.stringify({"version": 1, "discovered": ids}, "\t"))
	f.close()
	return true

static func _ensure() -> void:
	if not _loaded:
		load_file()

## Logs a result id; saves when it is new. Returns true if it was new.
static func discover(id: String) -> bool:
	_ensure()
	if _found.has(id):
		return false
	_found[id] = true
	save()
	return true

static func is_discovered(id: String) -> bool:
	_ensure()
	return _found.has(id)

static func discovered_ids() -> Array:
	_ensure()
	return _found.keys()

## Forgets everything in memory (and optionally deletes the file). Tests and a future "reset progress".
static func clear(delete_file := false) -> void:
	_found = {}
	_loaded = true
	if delete_file and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
