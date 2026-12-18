class_name RunStats
extends RefCounted
## The in-run stats overlay's data (hold Tab). The host / a solo game builds it from the sim's PlayerStats
## (compute); a co-op client gets the same dictionary from the host (NetCodec.encode_stats / decode_stats) and
## never recomputes. Shape:
##   {"t": run seconds,
##    "team": [{"id", "dps", "dealt", "kills", "st"}],   st: 0 alive, 1 downed, 2 dead
##    "me": {"id", "rows": [[spell id, dps, total]] sorted by dps ("" = everything not in the loadout), "dps", "dealt", "kills", "alive_t"}}

const OTHER := ""

static func compute(local_id: int) -> Dictionary:
	var t := Sim.run_time()
	var team: Array = []
	for id in Sim.players:
		var pl: PlayerState = Sim.players[id]
		var st := 0 if pl.alive else (1 if pl.downed else 2)
		team.append({"id": id, "dps": pl.stats.dps_total(t), "dealt": pl.stats.damage_dealt(), "kills": pl.stats.kills, "st": st})
	return {"t": t, "team": team, "me": _me(local_id, t)}

static func _me(id: int, t: float) -> Dictionary:
	var pl: PlayerState = Sim.players.get(id)
	if pl == null:
		return {"id": id, "rows": [], "dps": 0.0, "dealt": 0.0, "kills": 0, "alive_t": 0.0}
	var s := pl.stats
	var rows: Array = []
	var seen := {}
	for sp in pl.spells:
		seen[sp.def.id] = true
		rows.append([sp.def.id, s.dps_of(sp.def.id, t), float(s.damage_by_spell.get(sp.def.id, 0.0))])
	rows.sort_custom(func(a, b): return a[1] > b[1] or (a[1] == b[1] and a[2] > b[2]))
	var o_dps := 0.0
	var o_tot := 0.0
	for k in s.damage_by_spell:   # everything not in the loadout: retired spells (fused away), bombs, bloat blasts, ...
		if not seen.has(k):
			o_dps += s.dps_of(k, t)
			o_tot += s.damage_by_spell[k]
	if o_tot > 0.0:
		rows.append([OTHER, o_dps, o_tot])
	return {"id": id, "rows": rows, "dps": s.dps_total(t), "dealt": s.damage_dealt(), "kills": s.kills,
		"alive_t": s.died_at if s.died_at >= 0.0 else t}
