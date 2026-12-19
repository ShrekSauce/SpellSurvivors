class_name NetCodec
extends RefCounted
## Binary formats of the online co-op (M2): the host's snapshot (everything the renderers read, quantised into a
## PackedByteArray) and the presentation-event stream (Sim's one-frame signals, replayed on the client so VfxDirector,
## Juice, the HUD toasts and the damage numbers work unchanged). Positions are int16 centimetres (±327 m), angles one
## or two bytes. Pure functions, no state: NetHost encodes, NetClient decodes.

const VERSION := 8   # 8: boss bar phase byte carries the shield bit (bit 7), four boss phases; 4: summoning altars section after the shrines; 5: co-op lives (u8 pool + regain progress) after the altars; 6: per player: momentum + burst bytes after pick_left (movement tomes); 7: newer objectives (points, order, flash, carrier... after the totems) and the endless / victory-wait flags + trailer after the lives
const POS_SCALE := 100.0

# ---------------------------------------------------------------- string tables

static var _ids: PackedStringArray = PackedStringArray()
static var _id_index: Dictionary = {}

## Every spell id (base, fused, evolved) plus the non-spell damage sources, sorted: index <-> id on both machines.
static func ids() -> PackedStringArray:
	if _ids.is_empty():
		var a: Array = ["", "bomb", "bloat", "second_wind", "hazard"]
		var pc: ProgressionConfig = Sim.PROGRESSION
		for pool in [pc.spell_pool, pc.fusion_pool, pc.evolution_pool]:
			for d in pool:
				if not a.has(d.id):
					a.append(d.id)
		var tail := a.slice(5)
		tail.sort()
		_ids = PackedStringArray(a.slice(0, 5) + tail)
		for i in _ids.size():
			_id_index[_ids[i]] = i
	return _ids

static func id_index(id: String) -> int:
	ids()
	return _id_index.get(id, -1)

static func id_at(i: int) -> String:
	var t := ids()
	return t[i] if i >= 0 and i < t.size() else ""

# ---------------------------------------------------------------- primitives

static func put_v(b: StreamPeerBuffer, v: Vector2) -> void:
	b.put_16(clampi(roundi(v.x * POS_SCALE), -32768, 32767))
	b.put_16(clampi(roundi(v.y * POS_SCALE), -32768, 32767))

static func get_v(b: StreamPeerBuffer) -> Vector2:
	var x := b.get_16()
	var y := b.get_16()
	return Vector2(x / POS_SCALE, y / POS_SCALE)

## Angle in one byte (1.4 degrees).
static func put_a8(b: StreamPeerBuffer, a: float) -> void:
	b.put_u8(int(roundf(fposmod(a, TAU) / TAU * 256.0)) & 255)

static func get_a8(b: StreamPeerBuffer) -> float:
	return b.get_u8() / 256.0 * TAU

static func put_a16(b: StreamPeerBuffer, a: float) -> void:
	b.put_u16(int(roundf(fposmod(a, TAU) / TAU * 65536.0)) & 65535)

static func get_a16(b: StreamPeerBuffer) -> float:
	return b.get_u16() / 65536.0 * TAU

## Unsigned fixed point: value * scale clamped to 0..65535.
static func put_q16(b: StreamPeerBuffer, x: float, scale: float) -> void:
	b.put_u16(clampi(roundi(x * scale), 0, 65535))

static func get_q16(b: StreamPeerBuffer, scale: float) -> float:
	return b.get_u16() / scale

static func put_q8(b: StreamPeerBuffer, x: float, scale: float) -> void:
	b.put_u8(clampi(roundi(x * scale), 0, 255))

static func get_q8(b: StreamPeerBuffer, scale: float) -> float:
	return b.get_u8() / scale

static func put_str(b: StreamPeerBuffer, s: String) -> void:
	var u := s.to_utf8_buffer()
	b.put_u8(mini(u.size(), 255))
	b.put_data(u.slice(0, 255))

static func get_str(b: StreamPeerBuffer) -> String:
	var n := b.get_u8()
	if n == 0:
		return ""
	return (b.get_data(n)[1] as PackedByteArray).get_string_from_utf8()

## A spell / source id: one byte, 255 = an unknown id spelled out.
static func put_sid(b: StreamPeerBuffer, id: String) -> void:
	var i := id_index(id)
	if i < 0 or i >= 255:
		b.put_u8(255)
		put_str(b, id)
	else:
		b.put_u8(i)

static func get_sid(b: StreamPeerBuffer) -> String:
	var i := b.get_u8()
	return get_str(b) if i == 255 else id_at(i)

# ---------------------------------------------------------------- events

## Replicated Sim signals and their argument formats: v Vector2, f float32, i int16, u uint8, b bool, s spell id,
## S string, P PackedStringArray. The index in this table is the event's wire id. Pick / chest / level-up signals are
## not here: the host sends each client its own pending head instead (NetHost._send_heads).
const EVENTS := [
	["bolt_cast", "vvsu"], ["projectile_hit", "vsu"], ["orbit_hit", "vsu"], ["nova_cast", "vfsu"],
	["fireball_cast", "vvsu"], ["fireball_land", "vffsu"], ["chain_arc", "vvsu"], ["thorn_cast", "vvsu"],
	["thorn_spike", "vfsu"], ["beam_cast", "vvfffsu"], ["glaive_cast", "vvsu"], ["glaive_hit", "vsu"],
	["enemy_damaged", "vfbsi"], ["echo_cast", "v"], ["burn_spread", "vv"], ["enemy_died", "vub"],
	["xp_collected", "vib"], ["player_leveled", "uv"], ["player_dash", "uvv"], ["player_dash_end", "uv"],
	["enemy_proj_hit", "v"], ["spell_gained", "uvs"], ["gold_collected", "vi"], ["pickup_collected", "Svu"],
	["bomb_blast", "vf"], ["freeze_started", "f"], ["chest_bought", "vi"], ["player_hurt", "ufv"],
	["boss_hit", "vfb"], ["second_wind", "uv"], ["spell_fused", "uvsP"], ["spell_evolved", "uvss"],
	["fx_event", "SvvffSu"], ["hazard_fired", "uvfuvf"], ["rock_spawned", "vf"], ["rock_gone", "vf"],
	["shield_popped", "v"], ["boss_phase", "uv"], ["shrine_charged", "uvu"], ["curse_shrine_taken", "uvuS"],
	["objective_started", "uv"], ["objective_engaged", "uv"], ["objective_succeeded", "uv"],
	["objective_failed", "uvS"], ["crystal_hurt", "vf"], ["augment_added", "uSS"], ["aug_blast", "vfs"],
	["boss_defeated", "v"], ["final_pressure_started", ""], ["landing_slam", "vf"],
	["player_downed", "uv"], ["player_revived", "uv"], ["player_bled_out", "uv"],
	["player_drop", "uvf"],   # run-start drop: (player, landing pos, seconds until impact)
	["altar_started", "uvu"], ["altar_summoned", "uvu"],   # summoning altars: (index, altar pos, tier)
	["player_blink", "uvv"], ["player_dodged", "uv"],       # Blink tome (player, from, to); Dodge tome (player, pos)
	["objective_beat", "vSu"],   # newer objectives: (pos, "seal"|"lit"|"reset"|"pickup"|"drop"|"shard"|"flash"|"deliver", index)
	["enemy_burst", "vuf"],   # a splitter cracking apart / a centipede's last segment / a goblin portal: (pos, EnemyManager.BURST_*, size)
	["map_event_started", "uvf"], ["map_event_ended", "uvu"],   # map events: (MapEventManager.Kind, pos, seconds) / (kind, pos, Outcome)
	["player_emote", "uu"],   # emotes: (player, 0 thumbs up | 1 thumbs down | 2 laughing | 3 help)
]
## Internal events (not Sim signals): a pickup appeared / changed (uid16, kind, pos, value) or disappeared (uid16).
const EV_PICKUP_ADD := 250
const EV_PICKUP_DEL := 251

static func event_index(signal_name: String) -> int:
	for i in EVENTS.size():
		if EVENTS[i][0] == signal_name:
			return i
	return -1

static func put_event(b: StreamPeerBuffer, kind: int, args: Array) -> void:
	b.put_u8(kind)
	var fmt: String = EVENTS[kind][1]
	for k in fmt.length():
		var a = args[k] if k < args.size() else null
		match fmt[k]:
			"v": put_v(b, a)
			"f": b.put_float(a)
			"i": b.put_16(clampi(int(a), -32768, 32767))
			"u": b.put_u8(clampi(int(a), 0, 255))
			"b": b.put_u8(1 if a else 0)
			"s": put_sid(b, a)
			"S": put_str(b, str(a))
			"P":
				var p: PackedStringArray = a
				b.put_u8(p.size())
				for x in p:
					put_str(b, x)

## Reads one event: [signal name, args] (internal pickup events: ["", [kind, ...]]).
static func get_event(b: StreamPeerBuffer) -> Array:
	var kind := b.get_u8()
	if kind == EV_PICKUP_ADD:
		var uid := b.get_u16()
		var k := b.get_u8()
		var p := get_v(b)
		var val := b.get_u16()
		return ["", [EV_PICKUP_ADD, uid, k, p, val]]
	if kind == EV_PICKUP_DEL:
		return ["", [EV_PICKUP_DEL, b.get_u16()]]
	var fmt: String = EVENTS[kind][1]
	var args: Array = []
	for k in fmt.length():
		match fmt[k]:
			"v": args.append(get_v(b))
			"f": args.append(b.get_float())
			"i": args.append(b.get_16())
			"u": args.append(b.get_u8())
			"b": args.append(b.get_u8() != 0)
			"s": args.append(get_sid(b))
			"S": args.append(get_str(b))
			"P":
				var n := b.get_u8()
				var p := PackedStringArray()
				for j in n:
					p.append(get_str(b))
				args.append(p)
	return [EVENTS[kind][0], args]

# ---------------------------------------------------------------- per-player detail (reliable, sent on change)

const DETAIL_PROPS := ["wizard_id", "passive_id", "bonus_projectiles", "echo_every", "chill_mult", "regen_per_sec", "quickstep", "second_orbit_every",
	"max_hp", "speed_mult", "magnet_radius", "cooldown_mult", "area_mult", "damage_mult", "duration_mult",
	"proj_speed_mult", "crit_chance", "crit_mult", "luck", "curse", "xp_mult", "armor", "rerolls_left", "skips_left",
	"banishes_left", "rerolls_bought", "banishes_bought", "boosts", "stat_levels", "second_wind_left", "shrines_used", "curse_stacks",
	"can_dash", "can_blink", "ability_cd", "dash_time", "dash_spd", "blink_range", "momentum_max", "burst_bonus", "dodge"]

static func player_detail(pl: PlayerState) -> Dictionary:
	var d := {}
	for k in DETAIL_PROPS:
		d[k] = pl.get(k)
	var sp: Array = []
	for s in pl.spells:
		sp.append([s.def.id, s.level, Array(s.augments)])
	d["spells"] = sp
	d["kills"] = pl.stats.kills
	d["dealt"] = pl.stats.damage_dealt()
	return d

static func apply_detail(pl: PlayerState, d: Dictionary) -> void:
	for k in DETAIL_PROPS:
		if d.has(k):
			pl.set(k, d[k])
	var out: Array[SpellInstance] = []
	for e in d.get("spells", []):
		var sp := pl.find_spell(e[0])
		if sp == null:
			var def := Sim.spell_def(e[0])
			if def == null:
				continue
			sp = SpellInstance.new(def)
		sp.level = e[1]
		var augs: Array[String] = []
		for a in e[2]:
			augs.append(a)
		sp.augments = augs
		out.append(sp)
	pl.spells = out
	pl.stats.kills = d.get("kills", 0)

# ---------------------------------------------------------------- run stats (overlay, ~2 Hz, unreliable)

## The stats overlay's data for one client (RunStats shape): the team table plus that player's own per-spell table.
## u16 run seconds, u8 players x (u8 id, u8 state, u16 kills, f32 dps, f32 dealt), then the own table:
## u8 rows x (sid, f32 dps, f32 total), f32 alive_t. About 100 bytes for four players.
static func encode_stats(slot: int) -> PackedByteArray:
	var m := RunStats.compute(slot)
	var b := StreamPeerBuffer.new()
	b.put_u16(clampi(int(m.t), 0, 65535))
	var team: Array = m.team
	b.put_u8(team.size())
	for e in team:
		b.put_u8(e.id)
		b.put_u8(e.st)
		b.put_u16(clampi(e.kills, 0, 65535))
		b.put_float(e.dps)
		b.put_float(e.dealt)
	var me: Dictionary = m.me
	var rows: Array = me.rows
	b.put_u8(rows.size())
	for r in rows:
		put_sid(b, r[0])
		b.put_float(r[1])
		b.put_float(r[2])
	b.put_float(me.alive_t)
	return b.data_array

static func decode_stats(data: PackedByteArray, slot: int) -> Dictionary:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	var m := {"t": float(b.get_u16())}
	var team: Array = []
	var dps := 0.0
	var dealt := 0.0
	var kills := 0
	for i in b.get_u8():
		var e := {"id": b.get_u8(), "st": b.get_u8(), "kills": b.get_u16(), "dps": b.get_float(), "dealt": b.get_float()}
		team.append(e)
		if e.id == slot:
			dps = e.dps
			dealt = e.dealt
			kills = e.kills
	m["team"] = team
	var rows: Array = []
	for i in b.get_u8():
		rows.append([get_sid(b), b.get_float(), b.get_float()])
	m["me"] = {"id": slot, "rows": rows, "dps": dps, "dealt": dealt, "kills": kills, "alive_t": b.get_float()}
	return m

# ---------------------------------------------------------------- snapshot

## Player flag bits.
const PF_ALIVE := 1
const PF_DOWNED := 2
const PF_MOVING := 4
const PF_DASHING := 8
const PF_INVULN := 16
const PF_CHOOSING := 32
## Enemy status bits.
const EB_BURN := 1
const EB_SLOW := 2
const EB_STUN := 4
const EB_ROOT := 8
const EB_SHIELD := 16
const EB_AURA := 32
const EB_FLASH := 64

## Encodes the whole visible world. `acks`: player id -> last input sequence the host applied for them;
## `pick_left`: player id -> seconds left on their pick timer (absent = not choosing).
static func encode_snapshot(frame: int, acks: Dictionary, pick_left: Dictionary) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(VERSION)
	b.put_u32(frame)
	b.put_u32(Sim.tick)
	var flags := Sim.run_state & 3
	if Sim.paused_for_levelup:
		flags |= 4
	if Sim.paused:
		flags |= 8
	if Sim.final_pressure:
		flags |= 16
	if Sim.victory_wait:   # frozen on the Keep going / Finish choice (clients read it as a pause and show the waiting text)
		flags |= 8 | 32
	if Sim.endless:
		flags |= 64
	if Sim.boss_won:
		flags |= 128
	b.put_u8(flags)
	b.put_u16(Sim.progress.level)
	b.put_float(Sim.progress.xp)
	b.put_float(Sim.progress.xp_to_next)
	b.put_32(Sim.gold)
	b.put_32(Sim.enemies.kills)
	var em := Sim.enemies
	put_q16(b, em.freeze_t, 100.0)
	put_q16(b, Sim.waves.encircle_warn_left, 1000.0)
	# boss bar
	var bi := em.boss_info
	b.put_u8(0 if bi.is_empty() else 1)
	if not bi.is_empty():
		put_q8(b, bi.get("frac", 1.0), 255.0)
		b.put_u8(int(bi.get("phase", 0)) | (128 if bi.get("shield", false) else 0))   # bit 7: shielded (between phases, or a phase's hp is spent)
		b.put_u16(int(bi.get("uid", 0)) & 65535)
		put_str(b, bi.get("name", "Boss"))
	_put_objective(b)
	# chests and shrines
	var cm := Sim.chests
	b.put_u8(cm.count)
	b.put_u16(cm.opened_count)
	for i in cm.count:
		b.put_u8(cm.opened[i])
		put_q8(b, cm.hold[i] / maxf(cm.hold_time(), 0.001), 255.0)
		b.put_8(cm.near_id[i])
	var sm := Sim.shrines
	b.put_u8(sm.count)
	for i in sm.count:
		put_q8(b, sm.progress(i), 255.0)
		b.put_u8(sm.used[i])
		b.put_8(sm.near_id[i])
	var am := Sim.altars
	b.put_u8(am.count)
	for i in am.count:
		put_q8(b, am.progress(i), 255.0)
		b.put_u8(am.state[i])
		b.put_8(am.near_id[i])
		put_q8(b, am.cooldown_left_frac(i), 255.0)
	b.put_u8(clampi(Sim.lives, 0, 255))
	put_q8(b, Sim.lives_timer / maxf(PlayerState.CONFIG.coop_life_regen_s, 0.001), 255.0)
	b.put_float(Sim.endless_from)   # endless mode: when it began (flags carry endless / boss_won / the choice)
	b.put_u8(clampi(Sim.endless_bosses, 0, 255))
	# players
	b.put_u8(Sim.players.size())
	for id in Sim.players:
		var p: PlayerState = Sim.players[id]
		b.put_u8(id)
		put_v(b, p.pos)
		put_a16(b, p.facing)
		b.put_float(p.hp)
		b.put_float(p.max_hp)
		var pf := 0
		if p.alive: pf |= PF_ALIVE
		if p.downed: pf |= PF_DOWNED
		if p.moving: pf |= PF_MOVING
		if p.is_dashing(): pf |= PF_DASHING
		if p.invulnerable: pf |= PF_INVULN
		if pick_left.has(id): pf |= PF_CHOOSING
		b.put_u8(pf)
		put_a8(b, p.dash_dir.angle())
		put_q8(b, p.hurt_flash, 255.0 / PlayerState.HURT_FLASH_TIME)
		put_q8(b, p.wind_invuln, 50.0)
		put_q8(b, p.vel.length(), 10.0)
		put_q16(b, p.bleed_left, 100.0)
		put_q8(b, p.revive_progress, 255.0)
		b.put_u32(acks.get(id, 0))
		put_q16(b, p.dash_time_left, 10000.0)
		put_q16(b, p.dash_cd_left, 1000.0)
		put_q8(b, pick_left.get(id, 0.0), 1.0)
		put_q8(b, p.momentum, 255.0)
		put_q8(b, p.burst_left, 255.0 / PlayerState.BURST_DURATION)
	# enemies, sorted by nothing: index order (the client matches them across snapshots by uid)
	var n := em.count
	var live := 0
	for i in n:
		if em.hp[i] > 0.0 or em._t_unkill[em.type[i]] != 0:
			live += 1
	b.put_u16(live)
	for i in n:
		if em.hp[i] <= 0.0 and em._t_unkill[em.type[i]] == 0:
			continue
		var t := em.type[i]
		b.put_u16(em.uid[i] & 65535)
		b.put_u8(t)
		var st := em.state[i]
		b.put_u8(em.elite[i] | (st << 2))
		put_v(b, em.pos[i])
		# One heading for the renderer: a charger's locked direction, the facing, or the velocity.
		var h := em.heading[i]
		if em._t_behavior[t] == EnemyDef.Behavior.CHARGER and st != EnemyManager.ST_APPROACH and em.dir[i] != Vector2.ZERO:
			h = em.dir[i].angle()
		elif h >= 1.0e8:
			h = em.vel[i].angle()
		put_a8(b, h)
		var bits := 0
		if em.burn_t[i] > 0.0: bits |= EB_BURN
		if em.slow_t[i] > 0.0: bits |= EB_SLOW
		if em.stun_t[i] > 0.0: bits |= EB_STUN
		if em.root_t[i] > 0.0: bits |= EB_ROOT
		if em.shield_hp[i] > 0.0: bits |= EB_SHIELD
		if em.aura_t[i] > 0.0: bits |= EB_AURA
		if em.flash[i] > 0.0: bits |= EB_FLASH
		b.put_u8(bits)
		if st == EnemyManager.ST_TELEGRAPH or st == EnemyManager.ST_POP or st == EnemyManager.ST_PORTAL:
			put_q8(b, em.timer[i], 50.0)
		if em.elite[i] != 0:
			b.put_u8(em.mods[i] & 255)
	# flying pickups (idle ones come and go as reliable events)
	var pk := Sim.pickups
	var nfly := 0
	for i in pk.count:
		if pk.fly[i] > 0.0:
			nfly += 1
	b.put_u16(nfly)
	for i in pk.count:
		if pk.fly[i] > 0.0:
			b.put_u16(pk.uid[i] & 65535)
			put_v(b, pk.pos[i])
	# spell projectiles
	var pm := Sim.projectiles
	b.put_u16(pm.count)
	for i in pm.count:
		put_v(b, pm.pos[i])
		put_v(b, pm.vel[i])
		put_sid(b, pm.src[i])
		b.put_u8(clampi(pm.level[i], 0, 255))
	var ep := Sim.enemy_projectiles
	b.put_u16(ep.count)
	for i in ep.count:
		put_v(b, ep.pos[i])
		put_v(b, ep.vel[i])
		put_q8(b, ep.radius[i], 50.0)
	# lobbed fireballs / falling stars, glaives, beams
	var ss := Sim.spells
	b.put_u8(mini(ss.lobs.size(), 255))
	for k in mini(ss.lobs.size(), 255):
		var l: SpellSystem.Lob = ss.lobs[k]
		put_v(b, l.from)
		put_v(b, l.to)
		put_q8(b, l.u, 255.0)
		put_q16(b, l.flight, 1000.0)
		put_sid(b, l.def.id)
		b.put_u8(l.level)
		b.put_u8((1 if l.sky else 0) | (2 if l.style == "star" else 0))
	b.put_u8(mini(ss.glaives.size(), 255))
	for k in mini(ss.glaives.size(), 255):
		var g: SpellSystem.Glaive = ss.glaives[k]
		b.put_u8(g.pl.id if g.pl else 0)
		put_v(b, g.pos)
		put_a8(b, g.spin)
		put_sid(b, g.def.id)
		put_q8(b, g.radius, 50.0)
	b.put_u8(mini(ss.beams.size(), 255))
	for k in mini(ss.beams.size(), 255):
		var bm: SpellSystem.Beam = ss.beams[k]
		b.put_u8(bm.pl.id if bm.pl else 0)
		put_a16(b, bm.dir.angle())
		put_q16(b, bm.length, 100.0)
		put_q16(b, bm.width, 1000.0)
		put_q8(b, 1.0 - bm.left / maxf(bm.time, 0.001), 255.0)
		put_sid(b, bm.def.id)
		b.put_u8(bm.level)
	# hazards and rocks
	var hz := Sim.hazards
	b.put_u16(hz.count)
	for i in hz.count:
		var kd: int = hz.kind[i]
		b.put_u8(kd | (hz.style[i] << 2))
		b.put_u8(hz.flags[i] & 255)
		put_v(b, hz.pos[i])
		if (hz.flags[i] & HazardManager.F_MORTAR) != 0:
			put_v(b, hz.src[i])
		if kd == HazardManager.Kind.LINE:
			put_a16(b, hz.dir[i].angle())
			put_q16(b, hz.length[i], 100.0)
		put_q16(b, hz.radius[i], 1000.0)
		put_q16(b, hz.delay[i], 100.0)
		put_q16(b, hz.age[i], 100.0)
	b.put_u8(hz.rock_count)
	for i in hz.rock_count:
		put_v(b, hz.rock_pos[i])
		put_q8(b, hz.rock_r[i], 50.0)
		put_q16(b, hz.rock_age[i], 100.0)
		put_q16(b, hz.rock_life[i], 100.0)
	return b.data_array

static func _put_objective(b: StreamPeerBuffer) -> void:
	var om := Sim.objectives
	b.put_u8(om.state)
	if om.state == ObjectiveManager.State.NONE:
		return
	b.put_u8(om.kind)
	put_v(b, om.center)
	put_q16(b, om.radius, 100.0)
	put_q16(b, om.idle_left, 100.0)
	put_q16(b, om.time_left, 100.0)
	put_q16(b, om.held, 100.0)
	b.put_u16(om.kills)
	b.put_float(om.crystal_hp)
	b.put_float(om.crystal_max)
	b.put_u8(om.totems_total)
	b.put_u8(om._totem_uids.size())
	b.put_u8(1 if om.inside else 0)
	b.put_u8(om.totem_pos.size())
	for p in om.totem_pos:
		put_v(b, p)
	if om.kind >= ObjectiveManager.Kind.LIGHT:   # the newer objectives (2026-12-18): points, fills, the brazier order
		b.put_u8(om.pts.size())
		for i in om.pts.size():
			put_v(b, om.pts[i])
			put_q8(b, om.pt_val[i] if i < om.pt_val.size() else 0.0, 255.0)
		b.put_u8(om.order.size())
		for o in om.order:
			b.put_u8(o)
		b.put_float(om.seq_t)
		b.put_8(om.carrier)
		b.put_float(om.aux)
		b.put_float(om.lost)
		b.put_u8(om.done_n)
		b.put_u8(om.total_n)
		b.put_u8(om.flash_n & 255)

## Decodes a snapshot into plain arrays (the client interpolates between two of these).
static func decode_snapshot(data: PackedByteArray) -> Dictionary:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	var s := {}
	if b.get_u8() != VERSION:
		return {}
	s.frame = b.get_u32()
	s.tick = b.get_u32()
	var flags := b.get_u8()
	s.run_state = flags & 3
	s.paused_lu = (flags & 4) != 0
	s.paused = (flags & 8) != 0
	s.final_pressure = (flags & 16) != 0
	s.victory_wait = (flags & 32) != 0
	s.endless = (flags & 64) != 0
	s.boss_won = (flags & 128) != 0
	s.level = b.get_u16()
	s.xp = b.get_float()
	s.xp_to_next = b.get_float()
	s.gold = b.get_32()
	s.kills = b.get_32()
	s.freeze_t = get_q16(b, 100.0)
	s.encircle = get_q16(b, 1000.0)
	s.boss = {}
	if b.get_u8() == 1:
		var frac := get_q8(b, 255.0)
		var ph := b.get_u8()
		var uid := b.get_u16()
		s.boss = {"frac": frac, "phase": ph & 127, "shield": (ph & 128) != 0, "uid": uid, "name": get_str(b)}
	var ob := {"state": b.get_u8()}
	if ob.state != ObjectiveManager.State.NONE:
		ob.kind = b.get_u8()
		ob.center = get_v(b)
		ob.radius = get_q16(b, 100.0)
		ob.idle_left = get_q16(b, 100.0)
		ob.time_left = get_q16(b, 100.0)
		ob.held = get_q16(b, 100.0)
		ob.kills = b.get_u16()
		ob.crystal_hp = b.get_float()
		ob.crystal_max = b.get_float()
		ob.totems_total = b.get_u8()
		ob.totems_left = b.get_u8()
		ob.inside = b.get_u8() != 0
		var nt := b.get_u8()
		var tp := PackedVector2Array()
		for k in nt:
			tp.append(get_v(b))
		ob.totem_pos = tp
		if ob.kind >= ObjectiveManager.Kind.LIGHT:
			var np := b.get_u8()
			var xp := PackedVector2Array()
			var xv := PackedFloat32Array()
			for k in np:
				xp.append(get_v(b))
				xv.append(get_q8(b, 255.0))
			ob.pts = xp
			ob.pt_val = xv
			var no := b.get_u8()
			var xo := PackedByteArray()
			for k in no:
				xo.append(b.get_u8())
			ob.order = xo
			ob.seq_t = b.get_float()
			ob.carrier = b.get_8()
			ob.aux = b.get_float()
			ob.lost = b.get_float()
			ob.done_n = b.get_u8()
			ob.total_n = b.get_u8()
			ob.flash_n = b.get_u8()
	s.objective = ob
	var nc := b.get_u8()
	s.chests_opened_count = b.get_u16()
	var chests: Array = []
	for i in nc:
		chests.append([b.get_u8(), get_q8(b, 255.0), b.get_8()])
	s.chests = chests
	var ns := b.get_u8()
	var shrines: Array = []
	for i in ns:
		shrines.append([get_q8(b, 255.0), b.get_u8(), b.get_8()])
	s.shrines = shrines
	var na := b.get_u8()
	var altars: Array = []
	for i in na:
		altars.append([get_q8(b, 255.0), b.get_u8(), b.get_8(), get_q8(b, 255.0)])
	s.altars = altars
	s.lives = b.get_u8()
	s.lives_t = get_q8(b, 255.0)
	s.endless_from = b.get_float()
	s.endless_bosses = b.get_u8()
	var players := {}
	var np := b.get_u8()
	for k in np:
		var r := {}
		r.id = b.get_u8()
		r.pos = get_v(b)
		r.facing = get_a16(b)
		r.hp = b.get_float()
		r.max_hp = b.get_float()
		r.flags = b.get_u8()
		r.dash_dir = Vector2.from_angle(get_a8(b))
		r.hurt_flash = get_q8(b, 255.0 / PlayerState.HURT_FLASH_TIME)
		r.wind_invuln = get_q8(b, 50.0)
		r.speed = get_q8(b, 10.0)
		r.bleed = get_q16(b, 100.0)
		r.revive = get_q8(b, 255.0)
		r.ack = b.get_u32()
		r.dash_time = get_q16(b, 10000.0)
		r.dash_cd = get_q16(b, 1000.0)
		r.pick_left = b.get_u8()
		r.momentum = get_q8(b, 255.0)
		r.burst = get_q8(b, 255.0 / PlayerState.BURST_DURATION)
		players[r.id] = r
	s.players = players
	# enemies
	var ne := b.get_u16()
	var uid := PackedInt32Array(); uid.resize(ne)
	var typ := PackedInt32Array(); typ.resize(ne)
	var ks := PackedInt32Array(); ks.resize(ne)
	var pos := PackedVector2Array(); pos.resize(ne)
	var hd := PackedFloat32Array(); hd.resize(ne)
	var bits := PackedInt32Array(); bits.resize(ne)
	var tmr := PackedFloat32Array(); tmr.resize(ne)
	var mods := PackedInt32Array(); mods.resize(ne)
	var index := {}
	for i in ne:
		uid[i] = b.get_u16()
		typ[i] = b.get_u8()
		var kst := b.get_u8()
		ks[i] = kst
		pos[i] = get_v(b)
		hd[i] = get_a8(b)
		bits[i] = b.get_u8()
		var kstate := kst >> 2
		if kstate == EnemyManager.ST_TELEGRAPH or kstate == EnemyManager.ST_POP or kstate == EnemyManager.ST_PORTAL:
			tmr[i] = get_q8(b, 50.0)
		if (kst & 3) != 0:
			mods[i] = b.get_u8()
		index[uid[i]] = i
	s.en = {"n": ne, "uid": uid, "type": typ, "ks": ks, "pos": pos, "head": hd, "bits": bits, "timer": tmr,
		"mods": mods, "index": index}
	# flying pickups
	var nf := b.get_u16()
	var fly := {}
	for i in nf:
		var u := b.get_u16()
		fly[u] = get_v(b)
	s.fly = fly
	# projectiles
	var npj := b.get_u16()
	var pj: Array = []
	for i in npj:
		pj.append([get_v(b), get_v(b), get_sid(b), b.get_u8()])
	s.proj = pj
	var nep := b.get_u16()
	var epj: Array = []
	for i in nep:
		epj.append([get_v(b), get_v(b), get_q8(b, 50.0)])
	s.eproj = epj
	var lobs: Array = []
	for i in b.get_u8():
		lobs.append([get_v(b), get_v(b), get_q8(b, 255.0), get_q16(b, 1000.0), get_sid(b), b.get_u8(), b.get_u8()])
	s.lobs = lobs
	var gl: Array = []
	for i in b.get_u8():
		gl.append([b.get_u8(), get_v(b), get_a8(b), get_sid(b), get_q8(b, 50.0)])
	s.glaives = gl
	var bm: Array = []
	for i in b.get_u8():
		bm.append([b.get_u8(), get_a16(b), get_q16(b, 100.0), get_q16(b, 1000.0), get_q8(b, 255.0), get_sid(b), b.get_u8()])
	s.beams = bm
	var hzs: Array = []
	for i in b.get_u16():
		var kk := b.get_u8()
		var fl := b.get_u8()
		var h := {"kind": kk & 3, "style": kk >> 2, "flags": fl, "pos": get_v(b), "src": Vector2.ZERO,
			"dir": Vector2.RIGHT, "length": 0.0}
		if (fl & HazardManager.F_MORTAR) != 0:
			h.src = get_v(b)
		if h.kind == HazardManager.Kind.LINE:
			h.dir = Vector2.from_angle(get_a16(b))
			h.length = get_q16(b, 100.0)
		h.radius = get_q16(b, 1000.0)
		h.delay = get_q16(b, 100.0)
		h.age = get_q16(b, 100.0)
		hzs.append(h)
	s.hazards = hzs
	var rocks: Array = []
	for i in b.get_u8():
		rocks.append([get_v(b), get_q8(b, 50.0), get_q16(b, 100.0), get_q16(b, 100.0)])
	s.rocks = rocks
	return s
