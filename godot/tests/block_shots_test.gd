extends Node
## Rendered dev tool (not exported), blocking pass 2026-12-18:
##   godot --path . --position -10000,-10000 --audio-driver Dummy --resolution 1280x720 res://tests/block_shots_test.tscn -- --no-drop --out=shots/loot_block/
## A wizard pressed against a chest and against an altar, with a crowd of enemies running at them from the far side (`block_chest.png`,
## `block_altar.png`). Add `--no-solid-props` for the old look (`block_*_old.png`). Never touches the real save.

var out := "shots/loot_block/"
var old := false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _shot(name: String) -> void:
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s%s%s.png" % [out, name, "_old" if old else ""])
	print("SHOT ", name)

func _free_dir(c: Vector2, r: float) -> Vector2:
	for k in 24:
		var d := Vector2.from_angle(k * TAU / 24.0)
		var ok := true
		for side in [1.0, -1.0]:
			var s := r + 1.0
			while s <= 11.0:
				if not Sim.map.spawn_ok(c + d * side * s, 0.8):
					ok = false
				s += 0.5
		if ok:
			return d
	return Vector2.ZERO

func _scene(pl: PlayerState, c: Vector2, r: float, name: String) -> void:
	var d := _free_dir(c, r)
	Sim.enemies.clear()
	pl.pos = c + d * (r + PlayerState.RADIUS + 0.02)   # standing against its edge (the screen's own input would zero a walk command every tick)
	pl.prev_pos = pl.pos
	await _frames(2)
	for k in 26:
		var lat := d.orthogonal() * (float(k % 7) - 3.0) * 0.55
		Sim.enemies.spawn(0, c - d * (r + 1.6 + float(k / 7) * 0.9) + lat, 0, 1000.0)
	await _frames(200)
	await _shot(name)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--no-solid-props":
			old = true
			SolidProps.enabled = false
	Meta.use_test_profile("user://meta_shots_test.json")
	add_child(load("res://scenes/main.tscn").instantiate())
	await _frames(30)
	var pl: PlayerState = Sim.players[0]
	pl.drop_left = 0.0
	pl.invulnerable = true
	Sim.waves.enabled = false
	await _scene(pl, Sim.chests.pos[3], SolidProps.CHEST_R, "block_chest")
	var ai := 0
	for k in Sim.altars.count:
		if Sim.altars.tier[k] == AltarManager.Tier.CHAMPION:
			ai = k
	await _scene(pl, Sim.altars.pos[ai], SolidProps.ALTAR_R[Sim.altars.tier[ai]], "block_altar")
	get_tree().quit()
