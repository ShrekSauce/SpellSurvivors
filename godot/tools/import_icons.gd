extends SceneTree
## Imports artist icons from ../art/icons/ into res://assets/icons/ (keying magenta
## #FF00FF backgrounds to alpha) and hooks them to the SpellDef/StatCardDef `icon`.
## Run:  godot --headless --path godot --script res://tools/import_icons.gd [-- --src=<dir>] [--no-tres]
## Then: godot --headless --path godot --import   (so Godot imports the new PNGs)
## Re-run this script AFTER the import step once to be safe: it only edits a .tres
## when the PNG exists. Missing icons are skipped (IconView draws its glyph).

const MAP := {  # icon file -> content .tres
	"magic_bolt": "res://content/spells/bolt.tres",
	"arcane_orbit": "res://content/spells/orbit.tres",
	"frost_nova": "res://content/spells/nova.tres",
	"fireball": "res://content/spells/fireball.tres",
	"chain_spark": "res://content/spells/chain_spark.tres",
	"thornline": "res://content/spells/thornline.tres",
	"swift_boots": "res://content/stats/move_speed.tres",
	"gem_magnet": "res://content/stats/magnet.tres",
	"heart": "res://content/stats/max_hp.tres",
	"hourglass": "res://content/stats/cooldown.tres",
	"spirit_beam": "res://content/spells/spirit_beam.tres",
	"moon_glaive": "res://content/spells/moon_glaive.tres",
	"wisp_familiar": "res://content/spells/wisp_familiar.tres",   # retired (Traps took the slot): old art kept on disk
	"tentacle_slap": "res://content/spells/tentacle_slap.tres",
	"garlic": "res://content/spells/garlic.tres",
	"trail": "res://content/spells/trail.tres",
	"delayed_blasts": "res://content/spells/delayed_blasts.tres",
	"mega_bomb": "res://content/spells/mega_bomb.tres",
	"traps": "res://content/spells/traps.tres",
	"ricochet": "res://content/spells/ricochet.tres",
	"time_bomb": "res://content/spells/time_bomb.tres",
	"tome_area": "res://content/stats/area.tres",
	"tome_damage": "res://content/stats/damage.tres",
	"tome_duration": "res://content/stats/duration.tres",
	"tome_projectiles": "res://content/stats/projectiles.tres",
	"tome_crit": "res://content/stats/crit.tres",
	"tome_luck": "res://content/stats/luck.tres",
	"tome_curse": "res://content/stats/curse.tres",
	"tome_xp": "res://content/stats/xp.tres",
	"tome_armor": "res://content/stats/armor.tres",
	"tome_regen": "res://content/stats/regen.tres",
	"fusion_satellite_battery": "res://content/fusions/satellite_battery.tres",
	"fusion_arc_bolt": "res://content/fusions/arc_bolt.tres",
	"fusion_meteor_lance": "res://content/fusions/meteor_lance.tres",
	"fusion_blizzard_halo": "res://content/fusions/blizzard_halo.tres",
	"fusion_tesla_ring": "res://content/fusions/tesla_ring.tres",
	"fusion_steam_burst": "res://content/fusions/steam_burst.tres",
	"fusion_thunderclap": "res://content/fusions/thunderclap.tres",
	"fusion_wildfire_vines": "res://content/fusions/wildfire_vines.tres",
	"fusion_frost_garden": "res://content/fusions/frost_garden.tres",
	"fusion_storm_comet": "res://content/fusions/storm_comet.tres",
	"fusion_prism_pulse": "res://content/fusions/prism_pulse.tres",
	"fusion_crescent_halo": "res://content/fusions/crescent_halo.tres",
	"fusion_ember_sprites": "res://content/fusions/ember_sprites.tres",
	"fusion_shatter_shot": "res://content/fusions/shatter_shot.tres",  
	"fusion_seed_shot": "res://content/fusions/seed_shot.tres",
	"fusion_sun_wheel": "res://content/fusions/sun_wheel.tres",
	"fusion_bramble_guard": "res://content/fusions/bramble_guard.tres",
	"fusion_living_conduit": "res://content/fusions/living_conduit.tres",
	"evo_starfall_volley": "res://content/evolutions/starfall_volley.tres",
	"evo_grand_orrery": "res://content/evolutions/grand_orrery.tres",
	"evo_permafrost": "res://content/evolutions/permafrost.tres",
	"evo_cataclysm": "res://content/evolutions/cataclysm.tres",
	"evo_storm_lord": "res://content/evolutions/storm_lord.tres",
	"evo_worldroot": "res://content/evolutions/worldroot.tres",
	"evo_radiant_lance": "res://content/evolutions/radiant_lance.tres",
	"evo_eclipse_glaive": "res://content/evolutions/eclipse_glaive.tres",
	"evo_wisp_choir": "res://content/evolutions/wisp_choir.tres",   # retired
	"evo_rune_minefield": "res://content/evolutions/rune_minefield.tres",   # PLACEHOLDER art (three Traps icons), provisional
	"fusion_cinder_mines": "res://content/fusions/cinder_mines.tres",       # PLACEHOLDER art (Traps over Fireball), provisional
}
const KEY_DIST := 0.28 # colour distance from magenta treated as background

func _init() -> void:
	var src := ProjectSettings.globalize_path("res://").path_join("../art/icons").simplify_path()
	var tres := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--src="):
			src = a.substr(6)
		elif a == "--no-tres":
			tres = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/icons"))
	# Auto-map (2026-12-19): fusion_<id>.png -> content/fusions/<id>.tres and evo_<id>.png -> content/evolutions/<id>.tres for every
	# PNG in the source folder, so a new fusion needs no line in MAP. --only=a,b limits the run to those result ids (parallel-safe).
	var map := MAP.duplicate()
	for f in DirAccess.get_files_at(src):
		var stem := f.get_basename()
		for pre in [["fusion_", "res://content/fusions/"], ["evo_", "res://content/evolutions/"]]:
			if stem.begins_with(pre[0]) and not map.has(stem):
				var tres_path: String = pre[1] + stem.substr(pre[0].length()) + ".tres"
				if FileAccess.file_exists(tres_path):
					map[stem] = tres_path
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			for x in a.substr(7).split(","):
				only.append(x)
	if not only.is_empty():
		var keep := {}
		for k in map:
			if only.has(String(k).trim_prefix("fusion_").trim_prefix("evo_")) or only.has(k):
				keep[k] = map[k]
		map = keep
	var found := 0
	for id in map:
		var path := src.path_join(id + ".png")
		if not FileAccess.file_exists(path):
			print("missing: ", id)
			continue
		var img := Image.load_from_file(path)
		if img == null:
			print("unreadable: ", path)
			continue
		img.convert(Image.FORMAT_RGBA8)
		_key_magenta(img)
		var out := "res://assets/icons/%s.png" % id
		img.save_png(ProjectSettings.globalize_path(out))
		found += 1
		print("imported: ", id)
		if tres and FileAccess.file_exists(out + ".import"):
			_hook(map[id], out)
	print("icons imported: %d / %d" % [found, map.size()])
	quit()

func _key_magenta(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var dist := Vector3(c.r - 1.0, c.g, c.b - 1.0).length()
			if dist < KEY_DIST:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif dist < KEY_DIST * 2.0 and c.g < minf(c.r, c.b) - 0.1:
				# edge fringe: fade partially and pull the pink out of the colour
				var t := (dist - KEY_DIST) / KEY_DIST
				var g := (c.r + c.b) * 0.5
				img.set_pixel(x, y, Color(c.r * 0.6 + g * 0.0, c.g, c.b * 0.6, c.a * t))

## Sets `icon = ExtResource(...)` in a .tres (text edit; no-op if already set).
func _hook(tres_path: String, png: String) -> void:
	var f := FileAccess.open(tres_path, FileAccess.READ)
	var text := f.get_as_text()
	f.close()
	if text.contains("icon = ExtResource") or text.contains(png):
		return
	text = text.replace("load_steps=2", "load_steps=3")
	text = text.replace("\n[resource]", '\n[ext_resource type="Texture2D" path="%s" id="2"]\n\n[resource]' % png)
	text = text.rstrip("\n") + '\nicon = ExtResource("2")\n'
	var w := FileAccess.open(tres_path, FileAccess.WRITE)
	w.store_string(text)
	w.close()
	print("hooked: ", tres_path)
