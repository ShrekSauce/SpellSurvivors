extends Node
## Autoload "Meta": the persistent meta progression of THIS player: gold wallet, permanent upgrade ranks, wizard
## unlocks and the counters that unlock them. Data tables live in content/meta_defs.gd (MetaDefs).
##
## Save: user://meta.json (own file; settings stay in user://settings.cfg), versioned JSON, written atomically
## (tmp file + rename). A missing file means a fresh profile; a corrupt one is moved to meta.json.bad and ignored.
##
## Run flow: when a run ends (Sim.run_ended; solo, co-op host and co-op client alike) the team's end-of-run gold
## (Sim.run_summary()["gold"]) is banked into the wallet and the unlock counters are fed from the summary
## (this player's entry in per_player). The result is kept in `last_result` for the end screen's banner.
## Co-op: every machine banks and unlocks for itself; `loadout()` (ranks) is what a client sends to the host.
##
## Skins (content/skin_defs.gd): `skins_owned`, the equipped skin per wizard and the best value of each skin's achievement
## are part of the same save (an optional "skins" block, old saves load without it). record_run feeds them from the
## run summary and lists the freshly earned ones in last_result["skins"].
##
## Dev flags: --unlock-all (every wizard selectable), --unlock-skins (every skin owned), --skin=<id> (wear that skin,
## for its wizard, in any run; nothing is saved), --meta (apply the real profile even in a dev run),
## --meta-loadout=hp:3,armor:2 (fake ranks, nothing is banked or saved), --meta-save=<path> (other save file).
## A dev run (any game flag from the menu's GAME_FLAGS, or --netbot) has no meta at all: empty loadout, all
## wizards unlocked, nothing banked or written, so balance runs and tests never depend on a real save.

signal changed

const SAVE_PATH := "user://meta.json"
const VERSION := 1

var save_path := SAVE_PATH
var gold := 0
var ranks: Dictionary = {}          # upgrade id -> rank (only ranks > 0)
var unlocked: Array = []            # wizard ids unlocked by play (Orbit and Kiln are always open)
var progress := {"survive_time": {}, "boss": {}, "fusions": 0, "evolved": []}
var lifetime := {"runs": 0, "gold_banked": 0}
var best_endless := 0.0             # longest endless stretch past the final boss (seconds), see Sim.endless
var skins_owned: Array = []         # skin ids earned (the default skin "" is always owned)
var skin_equipped: Dictionary = {}  # wizard id -> skin id worn ("" / missing = default)
var skin_progress: Dictionary = {}  # skin id -> best value of its achievement so far (clamped to its need)
var map_wins: Array = []            # map ids won as Dusk (the Sleepwalker skin)
var unlock_skins := false           # --unlock-skins
var forced_skin := ""               # --skin=<id>
var skin_demo := false              # --wardrobe-demo: an in-memory profile whose equipped skins DO apply in a dev run
## Result of the last banked run: {gold, unlocked: [wizard ids], wallet}. Empty until a run ends.
var last_result: Dictionary = {}
var unlock_all := false
var suppressed := false             # dev run: no meta (see above)
var fake_loadout: Dictionary = {}   # --meta-loadout
var _recorded_key := ""

func _ready() -> void:
	var force := false
	for a in OS.get_cmdline_user_args():
		if a == "--unlock-all":
			unlock_all = true
		elif a == "--unlock-skins":
			unlock_skins = true
		elif a.begins_with("--skin="):
			forced_skin = a.substr(7)
		elif a == "--meta":
			force = true
		elif a.begins_with("--meta-save="):
			save_path = a.substr(12)
		elif a.begins_with("--meta-loadout="):
			for pair in a.substr(15).split(",", false):
				var kv := pair.split(":")
				if kv.size() == 2:
					fake_loadout[kv[0]] = int(kv[1])
			fake_loadout = MetaDefs.sanitize(fake_loadout)
	suppressed = not fake_loadout.is_empty() or (not force and (MainMenu._has_game_flags() or "--netbot" in OS.get_cmdline_user_args()))
	if suppressed:
		unlock_all = true
	load_profile()
	if not Sim.run_ended.is_connected(_on_run_ended):
		Sim.run_ended.connect(_on_run_ended)

# ---------------------------------------------------------------- save / load

func _fresh() -> void:
	gold = 0
	ranks = {}
	unlocked = []
	progress = {"survive_time": {}, "boss": {}, "fusions": 0, "evolved": []}
	lifetime = {"runs": 0, "gold_banked": 0}
	best_endless = 0.0
	skins_owned = []
	skin_equipped = {}
	skin_progress = {}
	map_wins = []

## Loads the profile; returns true if a valid file was read. Never throws: bad data falls back to a fresh profile.
func load_profile() -> bool:
	_fresh()
	if not FileAccess.file_exists(save_path):
		return false
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return false
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		_quarantine()
		return false
	var d: Dictionary = parsed
	gold = maxi(0, int(d.get("gold", 0)))
	ranks = MetaDefs.sanitize(d.get("ranks", {}))
	var ul: Variant = d.get("unlocked", [])
	if ul is Array:
		for w in ul:
			if MetaDefs.UNLOCKS.has(str(w)) and not unlocked.has(str(w)):
				unlocked.append(str(w))
	var pr: Variant = d.get("progress", {})
	if pr is Dictionary:
		for key in ["survive_time", "boss"]:
			var src: Variant = pr.get(key, {})
			if src is Dictionary:
				for k in src:
					progress[key][str(k)] = maxf(0.0, float(src[k]))
		progress["fusions"] = maxi(0, int(pr.get("fusions", 0)))
		var ev: Variant = pr.get("evolved", [])
		if ev is Array:
			for e in ev:
				if not progress["evolved"].has(str(e)):
					progress["evolved"].append(str(e))
	var lt: Variant = d.get("lifetime", {})
	if lt is Dictionary:
		lifetime["runs"] = maxi(0, int(lt.get("runs", 0)))
		lifetime["gold_banked"] = maxi(0, int(lt.get("gold_banked", 0)))
	best_endless = maxf(0.0, float(d.get("best_endless", 0.0)))
	_load_skins(d.get("skins", {}))
	return true

## The optional "skins" block: {"owned": [ids], "equipped": {wizard: id}, "progress": {id: best}, "maps": [ids]}.
## Unknown ids and values are dropped, so an old or hand-edited save never breaks anything.
func _load_skins(raw: Variant) -> void:
	if not raw is Dictionary:
		return
	var o: Variant = raw.get("owned", [])
	if o is Array:
		for sid in o:
			if SkinDefs.has_id(str(sid)) and not skins_owned.has(str(sid)):
				skins_owned.append(str(sid))
	var eq: Variant = raw.get("equipped", {})
	if eq is Dictionary:
		for w in eq:
			var sid := SkinDefs.clean(str(w), str(eq[w]))
			if sid != SkinDefs.DEFAULT:
				skin_equipped[str(w)] = sid
	var pr: Variant = raw.get("progress", {})
	if pr is Dictionary:
		for sid in pr:
			var d := SkinDefs.by_id(str(sid))
			if not d.is_empty():
				skin_progress[str(sid)] = clampf(float(pr[sid]), 0.0, float(d.need))
	var mw: Variant = raw.get("maps", [])
	if mw is Array:
		for m in mw:
			if Sim.MAP_PATHS.has(str(m)) and not map_wins.has(str(m)):
				map_wins.append(str(m))

func _quarantine() -> void:
	DirAccess.rename_absolute(save_path, save_path + ".bad")

func to_dict() -> Dictionary:
	return {"v": VERSION, "gold": gold, "ranks": ranks, "unlocked": unlocked, "progress": progress, "lifetime": lifetime, "best_endless": best_endless,
		"skins": {"owned": skins_owned, "equipped": skin_equipped, "progress": skin_progress, "maps": map_wins}}

## Writes the profile atomically. Returns an Error code (OK = 0).
func save_profile() -> int:
	if suppressed:
		return OK
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	var err := DirAccess.rename_absolute(tmp, save_path) # overwrites on Windows and Linux
	if err != OK:
		DirAccess.remove_absolute(save_path)
		err = DirAccess.rename_absolute(tmp, save_path)
	return err

## Tests: another save file, fresh state (nothing is read from the real profile).
func use_test_profile(path: String) -> void:
	suppressed = false
	unlock_all = false
	fake_loadout = {}
	unlock_skins = false
	forced_skin = ""
	skin_demo = false
	save_path = path
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bad")
	_fresh()
	last_result = {}
	_recorded_key = ""
	changed.emit()

# ---------------------------------------------------------------- shop

func rank_of(id: String) -> int:
	return int(ranks.get(id, 0))

func next_cost(id: String) -> int:
	return MetaDefs.cost_of(id, rank_of(id))

func can_buy(id: String) -> bool:
	var c := next_cost(id)
	return c >= 0 and gold >= c

func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	gold -= next_cost(id)
	ranks[id] = rank_of(id) + 1
	save_profile()
	changed.emit()
	return true

func spent() -> int:
	return MetaDefs.total_spent(ranks)

func owned_ranks() -> int:
	var t := 0
	for id in ranks:
		t += int(ranks[id])
	return t

## Gives back 100% of the gold spent and resets every rank. Returns the gold returned.
func refund_all() -> int:
	var back := spent()
	gold += back
	ranks = {}
	save_profile()
	changed.emit()
	return back

## The ranks this machine brings into a run (solo and co-op join data). Empty in a dev run.
func loadout() -> Dictionary:
	if not fake_loadout.is_empty():
		return fake_loadout.duplicate()
	return {} if suppressed else ranks.duplicate()

# ---------------------------------------------------------------- wizard unlocks

func is_unlocked(wizard_id: String) -> bool:
	return unlock_all or not MetaDefs.UNLOCKS.has(wizard_id) or unlocked.has(wizard_id)

## `wizard_id` if it may be played, else the default wizard (a stale saved pick, a dev flag).
func resolve_wizard(wizard_id: String) -> String:
	return wizard_id if is_unlocked(wizard_id) else WizardDef.DEFAULT_ID

## Current progress of an unlock: {text, have, need, have_text, need_text, pct (0..100)}; {} for a free wizard.
func unlock_info(wizard_id: String) -> Dictionary:
	var u: Dictionary = MetaDefs.UNLOCKS.get(wizard_id, {})
	if u.is_empty():
		return {}
	var need: float = float(u.need)
	var have := 0.0
	match String(u.kind):
		"survive_time":
			have = float(progress["survive_time"].get(u.wizard, 0.0))
		"boss":
			have = float(progress["boss"].get(u.boss, 0.0))
		"fusions":
			have = float(progress["fusions"])
		"evolutions":
			have = float(progress["evolved"].size())
	have = minf(have, need)
	var is_time: bool = String(u.kind) == "survive_time"
	return {"text": u.text, "have": have, "need": need, "pct": roundi(have / need * 100.0),
		"have_text": _mmss(have) if is_time else str(int(have)),
		"need_text": _mmss(need) if is_time else str(int(need))}

static func _mmss(secs: float) -> String:
	return "%d:%02d" % [int(secs) / 60, int(secs) % 60]

# ---------------------------------------------------------------- skins (Wardrobe)

func owns_skin(skin_id: String) -> bool:
	return skin_id == SkinDefs.DEFAULT or unlock_skins or skins_owned.has(skin_id)

func owned_skin_count() -> int:
	var n := 0
	for s in SkinDefs.all():
		if owns_skin(s.id):
			n += 1
	return n

## The skin `wizard_id` wears in a run: --skin (dev), else the equipped one if it is still owned, else "" (default).
func skin_of(wizard_id: String) -> String:
	if forced_skin != "" and SkinDefs.clean(wizard_id, forced_skin) != SkinDefs.DEFAULT:
		return forced_skin
	if suppressed and not skin_demo:
		return SkinDefs.DEFAULT
	var sid: String = SkinDefs.clean(wizard_id, str(skin_equipped.get(wizard_id, "")))
	return sid if owns_skin(sid) else SkinDefs.DEFAULT

## Wear `skin_id` ("" = default) on `wizard_id`. False when it is not owned or belongs to another wizard.
func equip_skin(wizard_id: String, skin_id: String) -> bool:
	if SkinDefs.clean(wizard_id, skin_id) != skin_id or not owns_skin(skin_id):
		return false
	if skin_id == SkinDefs.DEFAULT:
		skin_equipped.erase(wizard_id)
	else:
		skin_equipped[wizard_id] = skin_id
	save_profile()
	changed.emit()
	return true

## Progress of a skin's achievement: {text, have, need, pct (0..100), have_text, need_text, owned}; {} for the default.
func skin_info(skin_id: String) -> Dictionary:
	var d := SkinDefs.by_id(skin_id)
	if d.is_empty():
		return {}
	var need := float(d.need)
	var have := need if owns_skin(skin_id) else clampf(float(skin_progress.get(skin_id, 0.0)), 0.0, need)
	return {"text": d.text, "have": have, "need": need, "pct": roundi(have / need * 100.0), "owned": owns_skin(skin_id),
		"have_text": _skin_val_text(String(d.kind), have), "need_text": _skin_val_text(String(d.kind), need)}

static func _skin_val_text(kind: String, v: float) -> String:
	match kind:
		"no_fire":
			return _mmss(v)
		"quickstep":
			return "%d s" % int(v)
	return _fmt_num(int(v))

static func _fmt_num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out

## Folds one finished run into the skin achievements; returns the skin ids earned by it.
func _record_skins(wizard: String, mine: Dictionary, summary: Dictionary) -> Array:
	var fresh: Array = []
	if wizard == "":
		return fresh
	var vals := SkinDefs.run_values(wizard, mine, summary)
	if wizard == "dusk" and int(summary.get("state", 0)) == 1 and SkinDefs.REQUIRED_MAPS.has(Sim.map_id) and not map_wins.has(Sim.map_id):
		map_wins.append(Sim.map_id)
	for s in SkinDefs.for_wizard(wizard):
		var sid: String = s.id
		var v: float = vals.get(sid, 0.0)
		if String(s.kind) == "maps":
			v = 0.0
			for m in SkinDefs.REQUIRED_MAPS:
				if map_wins.has(m):
					v += 1.0
		skin_progress[sid] = clampf(maxf(float(skin_progress.get(sid, 0.0)), v), 0.0, float(s.need))
		if skin_progress[sid] >= float(s.need) and not skins_owned.has(sid):
			skins_owned.append(sid)
			fresh.append(sid)
	return fresh

# ---------------------------------------------------------------- banking a run

func _on_run_ended(_state: int) -> void:
	if suppressed:
		return
	record_run(Sim.run_summary(), Sim.local_player_id, Sim.players.get(Sim.local_player_id))

## Banks the run's gold and feeds the unlock counters. `summary` is Sim.run_summary() (a client gets the host's),
## `pid` this machine's player id, `pl` its PlayerState (for the wizard). Once per run. Returns last_result.
func record_run(summary: Dictionary, pid: int, pl: PlayerState = null) -> Dictionary:
	var key := "%d:%d:%d" % [Sim.run_seed, Sim.tick, pid]
	if key == _recorded_key:
		return last_result
	_recorded_key = key
	var earned := maxi(0, int(summary.get("gold", 0)))
	gold += earned
	lifetime["runs"] += 1
	lifetime["gold_banked"] += earned
	var per: Dictionary = summary.get("per_player", {})
	var mine: Dictionary = per.get(pid, {})
	var wizard := pl.wizard_id if pl else str(mine.get("wizard", ""))
	# survive time with this wizard: death time, or the whole run when still alive at the end
	var died := float(mine.get("died_at", -1.0))
	var survived := died if died >= 0.0 else float(summary.get("time", 0.0))
	if wizard != "":
		progress["survive_time"][wizard] = maxf(float(progress["survive_time"].get(wizard, 0.0)), survived)
	if summary.get("boss_killed", false) and str(summary.get("boss_name", "")) != "":
		var bn := str(summary["boss_name"])
		progress["boss"][bn] = float(progress["boss"].get(bn, 0.0)) + 1.0
	progress["fusions"] = maxi(int(progress["fusions"]), int(mine.get("fusions", 0)))
	var ev: Variant = mine.get("evolved", [])
	if ev is Array:
		for e in ev:
			if not progress["evolved"].has(str(e)):
				progress["evolved"].append(str(e))
	var new_best := false
	if summary.get("endless", false) and float(summary.get("endless_time", 0.0)) > best_endless:
		best_endless = float(summary["endless_time"])
		new_best = true
	var fresh: Array = []
	for w in MetaDefs.UNLOCKS:
		if not unlocked.has(w):
			var info := unlock_info(w)
			if info.have >= info.need:
				unlocked.append(w)
				fresh.append(w)
	var fresh_skins := _record_skins(wizard, mine, summary)
	last_result = {"gold": earned, "unlocked": fresh, "wallet": gold, "skins": fresh_skins, "new_best_endless": new_best}
	save_profile()
	changed.emit()
	return last_result
