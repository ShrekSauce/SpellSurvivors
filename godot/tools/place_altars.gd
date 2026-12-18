extends SceneTree
## Picks summoning-altar spots for a map: godot --headless --path godot -s res://tools/place_altars.gd -- res://content/maps/park.tres [elite=5] [champ=2]
## Greedy farthest-point sampling over valid, open ground clear of chests / shrines / curse obelisks / the spawn.
## Prints GDScript-ready arrays (paste into the map builder / .tres). Deterministic.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var def: MapDef = load(args[0])
	var n_elite := 5
	var n_champ := 2
	for a in args:
		if a.begins_with("elite="): n_elite = int(a.substr(6))
		if a.begins_with("champ="): n_champ = int(a.substr(6))
	var mc := MapCollision.for_def(def)
	var avoid := PackedVector2Array()
	avoid.append_array(def.chest_spots); avoid.append_array(def.shrine_spots); avoid.append_array(def.curse_spots)
	var cands: Array = []
	var lo := mc.bounds.position
	var hi := mc.bounds.end
	var y := lo.y
	while y <= hi.y:
		var x := lo.x
		while x <= hi.x:
			var p := Vector2(x, y)
			if mc.spawn_ok(p, 5.5) and not mc.in_water(p) and p.distance_to(def.spawn) > 16.0:
				var ok := true
				for a in avoid:
					if a.distance_to(p) < 8.5:
						ok = false
						break
				if ok:
					cands.append(p)
			x += 1.0
		y += 1.0
	print("candidates: ", cands.size())
	var chosen: Array = []
	var champs: Array = []
	# Champions: far from the spawn, spread out.
	var far := cands.filter(func(p): return p.distance_to(def.spawn) > 30.0)
	for k in n_champ:
		var best := Vector2.INF
		var bd := -1.0
		for p: Vector2 in far:
			var d := 60.0
			for q: Vector2 in champs:
				d = minf(d, q.distance_to(p))
			var score: float = d + p.distance_to(def.spawn) * 0.3
			if score > bd:
				bd = score
				best = p
		champs.append(best)
	for k in n_elite:
		var best := Vector2.INF
		var bd := -1.0
		for p: Vector2 in cands:
			var d: float = p.distance_to(def.spawn) * 1.2
			for q: Vector2 in chosen + champs:
				d = minf(d, q.distance_to(p))
			if d > bd:
				bd = d
				best = p
		chosen.append(best)
	var fmt := func(a: Array) -> String:
		return ", ".join(a.map(func(p): return "%d, %d" % [roundi(p.x), roundi(p.y)]))
	print("altar_spots = PackedVector2Array(", fmt.call(chosen), ")")
	print("champion_altar_spots = PackedVector2Array(", fmt.call(champs), ")")
	quit()
