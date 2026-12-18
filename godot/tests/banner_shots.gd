extends Node
## Rendered dev tool: godot --path . res://tests/banner_shots.tscn -- --out=shots/qa/text_ [--touch]
## Fires every in-run banner in context and saves one screenshot each.

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _ready() -> void:
	var out := "shots/qa/text_"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _frames(40)
	Sim.waves.enabled = false
	var p: PlayerState = Sim.players[0]
	p.drop_left = 0.0
	p.invulnerable = true
	await _frames(60)
	var hud: Hud = null
	for c in main.get_children():
		if c is Hud: hud = c
	var b: RunBanner = hud._banner
	var cases := [
		["fused", "Fused: Satellite Battery", "A spell slot is free again", Color("#ffd23f"), "fuse", 2],
		["evolved", "Evolved: Starfall Volley", "The tome stays with you", Color("#9fe8ff"), "evolve", 2],
		["secondwind", "Second wind", "Back on your feet", Color("#8ff3ff"), "core", 2],
		["king", "The Brute King wakes", "", Color("#ff6a3d"), "crown", 3],
		["sexton", "The Hollow Sexton rings his bell", "", Color("#ff6a3d"), "bell", 3],
		["shades", "The Shades are hunting you", "Fell the King, or run", Color("#ff5aa8"), "eye", 3],
		["obj_hold", "Hold the circle", "Stand inside it until it fills", Color("#ffd23f"), "flag", 1],
		["obj_won", "Circle held", "Claim your reward", Color("#4de0c0"), "check", 1],
		["obj_lost", "Out of time", "", Color("#c9c9d9"), "cross", 1],
		["curse", "The curse takes hold", "Tougher foes, richer loot. You found a chest", Color("#c58bff"), "curse", 1],
	]
	for c in cases:
		b.clear()
		b.show_text(c[1], c[2], c[3], c[4], c[5])
		await get_tree().create_timer(0.7).timeout
		get_viewport().get_texture().get_image().save_png("%s%s.png" % [out, c[0]])
	print("BANNER SHOTS done")
	get_tree().quit()
