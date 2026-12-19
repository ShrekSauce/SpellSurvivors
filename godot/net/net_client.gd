class_name NetClient
extends Node
## Client side of a co-op run (added by the arena when Net is a client). The local Sim never ticks (Sim.net_client):
## this node writes the host's snapshots into Sim's managers, so every renderer and the HUD work unchanged.
##   - Interpolation: the world is drawn DELAY_FRAMES (100 ms) behind the newest snapshot, between the two snapshots
##     around that time (enemies, remote wizards and flying pickups matched by id; projectiles, lobs and hazards
##     extrapolated from the older one).
##   - Events: each window's presentation events are released when the render time reaches their frame, and emitted
##     as the same Sim signals the host emitted (VfxDirector, Juice, DamageNumbers, toasts).
##   - Prediction: the local wizard moves at once with Sim.move_player (the host's own movement code). Every snapshot
##     carries the last input sequence the host applied; the client replays the newer inputs from the host's position.
##     Small differences are smoothed out over a few frames, big ones (> SNAP_DIST) snap.

const DELAY_FRAMES := 6.0       # 100 ms of interpolation buffer (snapshots come every 3 frames)
const MAX_SNAPS := 24
const SNAP_DIST := 2.0          # a prediction error above this snaps instead of smoothing
const SMOOTH_RATE := 12.0       # 1/s decay of the visual correction offset
const MAX_DELAY_FRAMES := 24.0   # relay mode: the adaptive buffer never grows past 400 ms
const SEND_REDUNDANCY := 4      # each input packet repeats the last few commands (packet loss)

var local_id := 0
var _delay := DELAY_FRAMES      # interpolation buffer in frames; fixed on ENet, adaptive through the relay (TCP jitter)
var _late: Array = []           # relay: recent arrival offsets (frames) of snapshots, to size the buffer
var _snaps: Array = []          # decoded snapshots, oldest first
var _clock := -1.0              # estimated host frame (float)
var _events: Array = []         # [frame, PackedByteArray] waiting for the render time
var _pk: Dictionary = {}        # pickup uid16 -> [kind, value, pos]
var _pk_dirty := true
var _cmd: InputCommand = InputCommand.make()
var _seq := 0
var _hist: Array = []           # [seq, InputCommand] not yet acknowledged
var _pred: PlayerState          # predicted local wizard (pure sim data)
var _offset := Vector2.ZERO     # visual correction left to blend out
var _have_pred := false
var _last_ack := -1
var _head_sid := -1
var _was_paused := false
var _rocks_sig := ""
var _sent_highlight := -1
var _lobs: Array = []           # pooled SpellSystem.Lob / Glaive / Beam objects
var _glaives: Array = []
var _beams: Array = []
# stats (--netstats)
var corrections_smooth := 0
var corrections_snap := 0
var snaps_received := 0
var events_received := 0
var _bytes_in := 0
var _stat_t := 0
var _snap_in_window := 0
var stats := {}
var stats_model := {}              # the stats overlay's data (RunStats shape), from the host's s_stats
var stats_received := 0
var last_snapshot: Dictionary = {}
var last_event_frame := -1         # host frame stamp of the event window being released (dev logs: NETDROP)

func _ready() -> void:
	Net.client_node = self
	local_id = Net.my_slot
	Sim.input_sink = _on_local_input
	Sim.net_forward = _forward
	_pred = PlayerState.new()
	_stat_t = Time.get_ticks_msec()
	# The menu's add_player ran the opening (enemies of the local sim): the host's snapshot replaces them.
	Sim.enemies.clear()
	Sim.pickups.count = 0

func _exit_tree() -> void:
	if Net.client_node == self:
		Net.client_node = null

# ---------------------------------------------------------------- receive

func on_snapshot(data: PackedByteArray) -> void:
	var s := NetCodec.decode_snapshot(data)
	if s.is_empty():
		return
	_bytes_in += data.size()
	snaps_received += 1
	_snap_in_window += 1
	if not _snaps.is_empty() and s.frame <= _snaps[_snaps.size() - 1].frame:
		return
	if Net.is_relay():
		_adapt_delay(s.frame)
	_snaps.append(s)
	while _snaps.size() > MAX_SNAPS:
		_snaps.pop_front()
	last_snapshot = s
	var target := float(s.frame)
	if _clock < 0.0 or absf(_clock - target) > 30.0:
		_clock = target
	else:
		_clock += (target - _clock) * 0.1
	_reconcile(s)
	_apply_now(s)

## Through the relay (one TCP stream) snapshots arrive in bursts. Track how late the slow ones are against the fastest
## of the last ~6 s and keep the buffer at (90th percentile lateness + one snapshot interval + a frame).
func _adapt_delay(frame: int) -> void:
	_late.append(float(Time.get_ticks_usec()) / 16666.7 - float(frame))
	if _late.size() > 120:
		_late.pop_front()
	if _late.size() < 20 or snaps_received % 10 != 0:
		return
	var lo: float = _late.min()
	var l: Array = _late.map(func(v): return v - lo)
	l.sort()
	var target := clampf(l[int(l.size() * 0.9)] + 4.0, DELAY_FRAMES, MAX_DELAY_FRAMES)
	_delay += (target - _delay) * (0.5 if target > _delay else 0.05)

func on_events(frame: int, data: PackedByteArray) -> void:
	_bytes_in += data.size()
	_events.append([frame, data])

func on_detail(id: int, d: Dictionary) -> void:
	var pl: PlayerState = Sim.players.get(id)
	if pl:
		NetCodec.apply_detail(pl, d)
		if id == local_id:
			_pred.copy_move_traits_from(pl)

## Host numbers for the stats overlay (hold Tab); shown as received, never recomputed here.
func on_stats(data: PackedByteArray) -> void:
	_bytes_in += data.size()
	stats_model = NetCodec.decode_stats(data, local_id)
	stats_received += 1

## This player's pending pick from the host. Mirrors it into Sim._pending so the normal pick UIs show it.
func on_head(h: Dictionary) -> void:
	if h.is_empty():
		_head_sid = -1
		Sim._pending.clear()
		Sim.pending_changed.emit()
		return
	var sid: int = h.get("sid", 0)
	var e := {"player_id": local_id, "sid": sid, "shown": true}
	match h.get("kind", ""):
		"chest":
			e["chest"] = true
			e["items"] = h["items"]
			e["source"] = h["source"]
		"pick":
			e["pick"] = h["pick"]
			e["cards"] = h["cards"]
		_:
			e["level"] = h["level"]
			e["cards"] = h["cards"]
			e["more"] = int(h.get("more", 0))
	var same := sid == _head_sid
	_head_sid = sid
	var prev: Dictionary = Sim._pending[0] if not Sim._pending.is_empty() else {}
	Sim._pending = [e]
	if same and e.has("level"):
		Sim.cards_changed.emit(local_id, e["level"], e["cards"])
	elif e.has("chest") and same and prev.has("chest"):
		var d := chest_diff(prev["items"], e["items"])   # the host rerolled / discarded an item: tell the open reel panel which one
		Sim.chest_changed.emit(local_id, e["items"], d[0], d[1])
	elif e.has("chest"):
		Sim.chest_opened.emit(local_id, e["items"], e["source"])
	elif e.has("pick"):
		Sim.pick_offered.emit(local_id, e["pick"], e["cards"])
	else:
		Sim.level_up.emit(local_id, e["level"], e["cards"])
	Sim.pending_changed.emit()

## What changed between two item lists of one open chest (items carry a `uid`): [index, "discard" | "reroll"]. A shorter list is a discard
## (index = the item that left); otherwise the first slot whose uid differs was rerolled. Index -1: nothing changed.
static func chest_diff(old: Array, now: Array) -> Array:
	var now_uids: Array = now.map(func(c): return c.get("uid", 0))
	if now.size() < old.size():
		for i in old.size():
			if not now_uids.has(old[i].get("uid", 0)):
				return [i, "discard"]
		return [old.size() - 1, "discard"]
	for i in mini(old.size(), now.size()):
		if old[i].get("uid", 0) != now[i].get("uid", 0):
			return [i, "reroll"]
	return [-1, "reroll"]

func on_run_end(state: int, summary: Dictionary) -> void:
	Sim.net_summary = summary
	Sim.run_state = state
	Sim.paused_for_levelup = false
	Sim._pending.clear()
	print("NET run ended state=%d" % state)
	Sim.run_ended.emit(state)

# ---------------------------------------------------------------- send

func _on_local_input(id: int, cmd: InputCommand) -> void:
	if id == local_id:
		var keep_dash := _cmd.dash
		var locked := Sim.drop_locked(id) or Net.gate_phase != StartGate.Phase.GO or Net.gate_late_me   # (the start gate is up: nobody moves) # the host ignores input until the wizard has landed: so must the prediction (a blink would jump and spend its cooldown)
		_cmd = InputCommand.make(Vector2.ZERO if locked else cmd.move, (cmd.dash or keep_dash) and not locked)

func _forward(method: String, args: Array) -> void:
	Net.c_action.rpc_id(1, method, args)

# ---------------------------------------------------------------- prediction

func _can_predict() -> bool:
	if _snaps.is_empty():
		return false
	var s: Dictionary = _snaps[_snaps.size() - 1]
	var r: Dictionary = s.players.get(local_id, {})
	return not r.is_empty() and (r.flags & NetCodec.PF_ALIVE) != 0 and s.run_state == Sim.RunState.RUNNING \
		and not s.paused_lu and not s.paused and Sim.run_state == Sim.RunState.RUNNING

func _physics_process(delta: float) -> void:
	var pl: PlayerState = Sim.players.get(local_id)
	if pl == null:
		return
	if not _can_predict():
		_hist.clear()
		_have_pred = false
		_cmd = InputCommand.make()
		return
	if not _have_pred:
		_seed_pred(_snaps[_snaps.size() - 1].players[local_id])
	_seq += 1
	var cmd := _cmd
	_cmd = InputCommand.make(cmd.move, false)
	_hist.append([_seq, cmd])
	if _hist.size() > 180:
		_hist.pop_front()
	_pred.prev_pos = _pred.pos
	Sim.move_player(_pred, cmd, false)
	_offset *= exp(-SMOOTH_RATE * delta)
	if _offset.length_squared() < 0.0001:
		_offset = Vector2.ZERO
	pl.prev_pos = pl.pos
	pl.pos = _pred.pos + _offset
	pl.facing = _pred.facing
	pl.moving = _pred.moving
	pl.vel = _pred.vel
	pl.dash_time_left = _pred.dash_time_left
	pl.dash_dir = _pred.dash_dir
	pl.dash_cd_left = _pred.dash_cd_left
	if not Net.is_relay() or _seq % 2 == 0:   # relay: 30 inputs/s (each packet repeats the last 4 commands) to save its message quota
		_send_inputs()

func _send_inputs() -> void:
	var b := StreamPeerBuffer.new()
	var n := mini(SEND_REDUNDANCY, _hist.size())
	b.put_u8(n)
	for k in range(_hist.size() - n, _hist.size()):
		var e: Array = _hist[k]
		var c: InputCommand = e[1]
		b.put_u32(e[0])
		b.put_8(clampi(roundi(c.move.x * 127.0), -127, 127))
		b.put_8(clampi(roundi(c.move.y * 127.0), -127, 127))
		b.put_u8(1 if c.dash else 0)
	Net.c_input.rpc_id(1, b.data_array)

func _seed_pred(r: Dictionary) -> void:
	_pred = PlayerState.new()
	var pl: PlayerState = Sim.players.get(local_id)
	if pl:
		_pred.copy_move_traits_from(pl)
	_pred.momentum = r.momentum
	_pred.burst_left = r.burst
	_pred.pos = r.pos
	_pred.prev_pos = r.pos
	_pred.facing = r.facing
	_pred.dash_time_left = r.dash_time
	_pred.dash_cd_left = r.dash_cd
	_pred.dash_dir = r.dash_dir
	_offset = Vector2.ZERO
	_have_pred = true
	_last_ack = r.ack

## The host's state of our wizard at input `ack`: replay what it hasn't applied yet and compare.
func _reconcile(s: Dictionary) -> void:
	if not _have_pred:
		return
	var r: Dictionary = s.players.get(local_id, {})
	if r.is_empty() or (r.flags & NetCodec.PF_ALIVE) == 0:
		return
	var ack: int = r.ack
	if ack < _last_ack:
		return
	_last_ack = ack
	while not _hist.is_empty() and _hist[0][0] <= ack:
		_hist.pop_front()
	var p := PlayerState.new()
	p.copy_move_traits_from(_pred)
	p.momentum = r.momentum
	p.burst_left = r.burst
	p.pos = r.pos
	p.prev_pos = r.pos
	p.facing = r.facing
	p.dash_time_left = r.dash_time
	p.dash_cd_left = r.dash_cd
	p.dash_dir = r.dash_dir
	for e in _hist:
		p.prev_pos = p.pos
		Sim.move_player(p, e[1], false)
	var err := p.pos - _pred.pos
	var d := err.length()
	if d > SNAP_DIST:
		corrections_snap += 1
		_offset = Vector2.ZERO
	elif d > 0.03:
		corrections_smooth += 1
		_offset -= err
	p.prev_pos = _pred.prev_pos
	_pred = p

# ---------------------------------------------------------------- per-snapshot state (newest wins)

## Things that don't interpolate: run state, team XP, gold, timers, chests / shrines / objective, own HP.
func _apply_now(s: Dictionary) -> void:
	var paused_lu: bool = s.paused_lu
	Sim.paused_for_levelup = paused_lu
	if _was_paused and not paused_lu:
		Sim.levelups_cleared.emit()
	_was_paused = paused_lu
	Sim.paused = s.paused
	Sim.final_pressure = s.final_pressure
	Sim.progress.level = s.level
	Sim.progress.xp = s.xp
	Sim.progress.xp_to_next = s.xp_to_next
	Sim.gold = s.gold
	Sim.enemies.kills = s.kills
	Sim.enemies.freeze_t = s.freeze_t
	Sim.waves.encircle_warn_left = s.encircle
	if s.boss.is_empty():
		Sim.enemies.boss_info = {}
	else:
		Sim.enemies.boss_info = {"name": s.boss.name, "frac": s.boss.frac, "phase": s.boss.phase, "uid": s.boss.uid,
			"phases": EnemyManager.BOSS_PHASES, "shield": s.boss.get("shield", false)}
	var cm := Sim.chests
	cm.opened_count = s.chests_opened_count
	for i in mini(cm.count, s.chests.size()):
		cm.opened[i] = s.chests[i][0]
		cm.hold[i] = s.chests[i][1] * cm.hold_time()
		cm.near_id[i] = s.chests[i][2]
	var sm := Sim.shrines
	for i in mini(sm.count, s.shrines.size()):
		sm.fill[i] = s.shrines[i][0] * sm.need(i)
		sm.used[i] = s.shrines[i][1]
		sm.near_id[i] = s.shrines[i][2]
	var am := Sim.altars
	for i in mini(am.count, s.altars.size()):
		am.fill[i] = s.altars[i][0] * am.need(i)
		am.state[i] = s.altars[i][1]
		am.near_id[i] = s.altars[i][2]
		am.timer[i] = s.altars[i][3] * AltarManager.COOLDOWN[am.tier[i]] if am.state[i] == AltarManager.State.DORMANT else 0.0
	Sim.victory_wait = s.victory_wait
	Sim.boss_won = s.boss_won
	Sim.endless_from = s.endless_from
	Sim.endless_bosses = s.endless_bosses
	if s.endless and not Sim.endless:
		Sim.endless = true
		Sim.objectives.endless = true
		Sim.endless_started.emit()
	Sim.endless = s.endless
	Sim.lives = s.lives
	Sim.lives_timer = s.lives_t * PlayerState.CONFIG.coop_life_regen_s
	var om := Sim.objectives
	var ob: Dictionary = s.objective
	om.state = ob.state
	if ob.state != ObjectiveManager.State.NONE:
		om.kind = ob.kind
		om.center = ob.center
		om.radius = ob.radius
		om.idle_left = ob.idle_left
		om.time_left = ob.time_left
		om.held = ob.held
		om.kills = ob.kills
		om.crystal_hp = ob.crystal_hp
		om.crystal_max = ob.crystal_max
		om.totems_total = ob.totems_total
		om.inside = ob.inside
		om.totem_pos = ob.totem_pos
		if ob.kind >= ObjectiveManager.Kind.LIGHT:
			om.pts = ob.pts
			om.pt_val = ob.pt_val
			om.order = ob.order
			om.seq_t = ob.seq_t
			om.carrier = ob.carrier
			om.aux = ob.aux
			om.lost = ob.lost
			om.done_n = ob.done_n
			om.total_n = ob.total_n
			om.flash_n = ob.flash_n
		if om._totem_uids.size() != ob.totems_left:
			om._totem_uids.clear()
			for k in ob.totems_left:
				om._totem_uids[k] = true
	# players: join / leave, and the per-player state that doesn't interpolate
	var status := {}
	for id in s.players:
		var r: Dictionary = s.players[id]
		var pl: PlayerState = Sim.players.get(id)
		if pl == null:
			continue
		pl.hp = r.hp
		pl.max_hp = r.max_hp
		pl.alive = (r.flags & NetCodec.PF_ALIVE) != 0
		pl.downed = (r.flags & NetCodec.PF_DOWNED) != 0
		pl.invulnerable = (r.flags & NetCodec.PF_INVULN) != 0
		pl.hurt_flash = r.hurt_flash
		pl.wind_invuln = r.wind_invuln
		pl.bleed_left = r.bleed
		pl.revive_progress = r.revive
		if (r.flags & NetCodec.PF_CHOOSING) != 0:
			status[id] = float(r.pick_left)
	Net.pick_status = status
	for id in Sim.players.keys():
		if not s.players.has(id):
			Sim.remove_player(id)
	# rocks also block movement (prediction uses the same map)
	var sig := str(s.rocks.size())
	for rk in s.rocks:
		sig += "|%s" % rk[0]
	if sig != _rocks_sig:
		_rocks_sig = sig
		var hz := Sim.hazards
		hz.rock_count = mini(s.rocks.size(), HazardManager.MAX_ROCKS)
		for i in hz.rock_count:
			hz.rock_pos[i] = s.rocks[i][0]
			hz.rock_r[i] = s.rocks[i][1]
			hz.rock_life[i] = s.rocks[i][3]
		hz._push_rocks()

# ---------------------------------------------------------------- per-frame mirror (interpolated)

func _process(delta: float) -> void:
	if _snaps.is_empty():
		return
	_clock += delta * Engine.physics_ticks_per_second
	var rf := _clock - _delay
	_release_events(rf)
	# the two snapshots around the render frame
	var a: Dictionary = _snaps[0]
	var b: Dictionary = _snaps[0]
	for k in range(_snaps.size() - 1, -1, -1):
		if _snaps[k].frame <= rf:
			a = _snaps[k]
			b = _snaps[mini(k + 1, _snaps.size() - 1)]
			break
	var span := float(b.frame - a.frame)
	var alpha := clampf((rf - a.frame) / span, 0.0, 1.0) if span > 0.0 else 1.0
	var ext := maxf(0.0, (rf - a.frame) / Engine.physics_ticks_per_second)   # seconds past snapshot a
	ext = minf(ext, 0.25)
	Sim.tick = int(lerpf(a.tick, b.tick, alpha))
	_mirror_players(a, b, alpha)
	_mirror_enemies(a, b, alpha)
	_mirror_pickups(a, b, alpha)
	_mirror_projectiles(a, ext)
	_mirror_spells(a, b, alpha, ext)
	_mirror_hazards(a, ext)
	_spin_spells(delta)
	_sync_highlight()
	_report()

func _release_events(rf: float) -> void:
	while not _events.is_empty() and _events[0][0] <= rf:
		var e: Array = _events.pop_front()
		last_event_frame = e[0]
		var b := StreamPeerBuffer.new()
		b.data_array = e[1]
		while b.get_position() < b.get_size():
			var ev := NetCodec.get_event(b)
			events_received += 1
			if ev[0] == "":
				_pickup_event(ev[1])
				continue
			Sim.emit_signal.callv([ev[0]] + ev[1])

func _pickup_event(a: Array) -> void:
	_pk_dirty = true
	if a[0] == NetCodec.EV_PICKUP_ADD:
		var old = _pk.get(a[1])
		var p: Vector2 = a[3]
		if old != null and old[0] == a[2]:
			p = old[2]   # a merge or value change: keep the position it already has
		_pk[a[1]] = [a[2], a[4], p]
	else:
		_pk.erase(a[1])

func _mirror_players(a: Dictionary, b: Dictionary, alpha: float) -> void:
	for id in b.players:
		var pl: PlayerState = Sim.players.get(id)
		if pl == null:
			continue
		var rb: Dictionary = b.players[id]
		var ra: Dictionary = a.players.get(id, rb)
		if id == local_id and _have_pred:
			continue   # predicted in _physics_process
		var p: Vector2 = ra.pos.lerp(rb.pos, alpha)
		pl.prev_pos = p
		pl.pos = p
		pl.facing = lerp_angle(ra.facing, rb.facing, alpha)
		pl.moving = (rb.flags & NetCodec.PF_MOVING) != 0
		pl.vel = Vector2.from_angle(rb.facing + PI * 0.5) * rb.speed   # only its length drives the walk cycle
		var dashing: bool = (rb.flags & NetCodec.PF_DASHING) != 0
		pl.dash_time_left = 0.1 if dashing else 0.0
		pl.dash_dir = rb.dash_dir

func _mirror_enemies(a: Dictionary, b: Dictionary, alpha: float) -> void:
	var em := Sim.enemies
	var eb: Dictionary = b.en
	var ea: Dictionary = a.en
	var n: int = eb.n
	if em.pos.size() < n:
		em._resize(n * 2)
	var ia: Dictionary = ea.index
	var apos: PackedVector2Array = ea.pos
	var ahead: PackedFloat32Array = ea.head
	var bpos: PackedVector2Array = eb.pos
	var bhead: PackedFloat32Array = eb.head
	var uid: PackedInt32Array = eb.uid
	var typ: PackedInt32Array = eb.type
	var ks: PackedInt32Array = eb.ks
	var bits: PackedInt32Array = eb.bits
	var tmr: PackedFloat32Array = eb.timer
	var mods: PackedInt32Array = eb.mods
	for i in n:
		var p := bpos[i]
		var h := bhead[i]
		var j: int = ia.get(uid[i], -1)
		if j >= 0:
			p = apos[j].lerp(p, alpha)
			h = lerp_angle(ahead[j], h, alpha)
		em.pos[i] = p
		em.prev_pos[i] = p
		em.uid[i] = uid[i]
		em.type[i] = typ[i]
		em.elite[i] = ks[i] & 3
		em.state[i] = ks[i] >> 2
		em.heading[i] = h
		em.dir[i] = Vector2.from_angle(h)
		em.vel[i] = Vector2.ZERO
		var bt := bits[i]
		em.flash[i] = EnemyManager.FLASH_TIME * 0.7 if (bt & NetCodec.EB_FLASH) != 0 else 0.0
		em.burn_t[i] = 1.0 if (bt & NetCodec.EB_BURN) != 0 else 0.0
		em.slow_t[i] = 1.0 if (bt & NetCodec.EB_SLOW) != 0 else 0.0
		em.stun_t[i] = 1.0 if (bt & NetCodec.EB_STUN) != 0 else 0.0
		em.root_t[i] = 1.0 if (bt & NetCodec.EB_ROOT) != 0 else 0.0
		em.shield_hp[i] = 1.0 if (bt & NetCodec.EB_SHIELD) != 0 else 0.0
		em.aura_t[i] = 1.0 if (bt & NetCodec.EB_AURA) != 0 else 0.0
		em.timer[i] = tmr[i]
		em.mods[i] = mods[i]
		em.hp[i] = 1.0
		em.hp_max[i] = 1.0
	em.count = n

func _mirror_pickups(a: Dictionary, b: Dictionary, alpha: float) -> void:
	var pk := Sim.pickups
	var fa: Dictionary = a.fly
	var fb: Dictionary = b.fly
	if _pk.size() > pk.pos.size():
		pk._resize(_pk.size() * 2)
	var i := 0
	for u in _pk:
		var e: Array = _pk[u]
		var p: Vector2 = e[2]
		if fb.has(u):
			p = fa[u].lerp(fb[u], alpha) if fa.has(u) else fb[u]
			e[2] = p
		pk.pos[i] = p
		pk.prev_pos[i] = p
		pk.kind[i] = e[0]
		pk.value[i] = e[1]
		pk.fly[i] = 1.0 if fb.has(u) else 0.0
		pk.uid[i] = u
		i += 1
	pk.count = i

func _mirror_projectiles(a: Dictionary, ext: float) -> void:
	var pm := Sim.projectiles
	var pj: Array = a.proj
	if pj.size() > pm.pos.size():
		pm._resize(pj.size() * 2)
	for i in pj.size():
		var r: Array = pj[i]
		var p: Vector2 = r[0] + r[1] * ext
		pm.pos[i] = p
		pm.prev_pos[i] = p
		pm.vel[i] = r[1]
		pm.src[i] = r[2]
		pm.level[i] = r[3]
	pm.count = pj.size()
	var ep := Sim.enemy_projectiles
	var epj: Array = a.eproj
	if epj.size() > ep.pos.size():
		ep._resize(epj.size() * 2)
	for i in epj.size():
		var r: Array = epj[i]
		var p: Vector2 = r[0] + r[1] * ext
		ep.pos[i] = p
		ep.prev_pos[i] = p
		ep.vel[i] = r[1]
		ep.radius[i] = r[2]
	ep.count = epj.size()

func _mirror_spells(a: Dictionary, b: Dictionary, alpha: float, ext: float) -> void:
	var ss := Sim.spells
	# lobs: from the older snapshot, flight advanced
	while _lobs.size() < a.lobs.size():
		_lobs.append(SpellSystem.Lob.new())
	var lobs: Array[SpellSystem.Lob] = []
	for k in a.lobs.size():
		var r: Array = a.lobs[k]
		var def := Sim.spell_def(r[4])
		if def == null:
			continue
		var l: SpellSystem.Lob = _lobs[k]
		l.from = r[0]
		l.to = r[1]
		l.flight = maxf(r[3], 0.01)
		l.u = clampf(r[2] + ext / l.flight, 0.0, 1.0)
		l.prev_u = l.u
		l.def = def
		l.level = r[5]
		l.sky = (r[6] & 1) != 0
		l.style = "star" if (r[6] & 2) != 0 else "fire"
		lobs.append(l)
	ss.lobs = lobs
	# glaives: matched by index between the two snapshots
	while _glaives.size() < b.glaives.size():
		_glaives.append(SpellSystem.Glaive.new())
	var gl: Array[SpellSystem.Glaive] = []
	for k in b.glaives.size():
		var r: Array = b.glaives[k]
		var def := Sim.spell_def(r[3])
		if def == null:
			continue
		var g: SpellSystem.Glaive = _glaives[k]
		var p: Vector2 = r[1]
		var spin: float = r[2]
		if k < a.glaives.size() and a.glaives[k][0] == r[0]:
			p = (a.glaives[k][1] as Vector2).lerp(p, alpha)
			spin = lerp_angle(a.glaives[k][2], spin, alpha)
		g.pos = p
		g.prev_pos = p
		g.spin = spin
		g.def = def
		g.radius = r[4]
		g.pl = Sim.players.get(r[0])
		gl.append(g)
	ss.glaives = gl
	# beams
	while _beams.size() < b.beams.size():
		_beams.append(SpellSystem.Beam.new())
	var bm: Array[SpellSystem.Beam] = []
	for k in b.beams.size():
		var r: Array = b.beams[k]
		var def := Sim.spell_def(r[5])
		var pl: PlayerState = Sim.players.get(r[0])
		if def == null or pl == null:
			continue
		var be: SpellSystem.Beam = _beams[k]
		be.pl = pl
		be.def = def
		be.dir = Vector2.from_angle(r[1])
		be.length = r[2]
		be.width = r[3]
		be.time = 1.0
		be.left = 1.0 - r[4]
		be.level = r[6]
		bm.append(be)
	ss.beams = bm

func _mirror_hazards(a: Dictionary, ext: float) -> void:
	var hz := Sim.hazards
	var hs: Array = a.hazards
	if hs.size() > hz.pos.size():
		hz._resize(hs.size() * 2)
	for i in hs.size():
		var h: Dictionary = hs[i]
		hz.kind[i] = h.kind
		hz.style[i] = h.style
		hz.flags[i] = h.flags
		hz.pos[i] = h.pos
		hz.src[i] = h.src
		hz.dir[i] = h.dir
		hz.length[i] = h.length
		hz.radius[i] = h.radius
		hz.delay[i] = h.delay
		hz.age[i] = h.age + ext
	hz.count = hs.size()
	for i in mini(a.rocks.size(), hz.rock_count):
		hz.rock_age[i] = a.rocks[i][2] + ext

## Orbit shards and wisps turn locally (their phase is cosmetic).
func _spin_spells(delta: float) -> void:
	if Sim.paused_for_levelup:
		return
	for id in Sim.players:
		var pl: PlayerState = Sim.players[id]
		for sp in pl.spells:
			if sp.def.kind == SpellDef.Kind.ORBIT:
				sp.angle += sp.def.speed * delta * SpellSystem.aug_speed(sp)
				sp.prev_angle = sp.angle
			elif sp.def.kind == SpellDef.Kind.WISP:
				sp.angle += SpellSystem.WISP_SPIN * delta
				sp.prev_angle = sp.angle

func _sync_highlight() -> void:
	var hl: int = Sim.pick_highlight.get(local_id, 0)
	if hl != _sent_highlight:
		_sent_highlight = hl
		Net.c_highlight.rpc_id(1, hl)

## --netstats: a NETSTATS line every 2 s.
func _report() -> void:
	var now := Time.get_ticks_msec()
	if now - _stat_t < 2000:
		return
	var secs := (now - _stat_t) / 1000.0
	_stat_t = now
	stats = {"kbs_in": _bytes_in / 1024.0 / secs, "snaps_per_s": _snap_in_window / secs, "rtt": Net.rtt_ms(),
		"smooth": corrections_smooth, "snap": corrections_snap, "enemies": Sim.enemies.count,
		"host_enemies": last_snapshot.get("en", {}).get("n", 0), "buffer_ms": (_clock - float(last_snapshot.get("frame", 0))) * -16.7 + _delay * 16.7,
		"fps": Engine.get_frames_per_second()}
	if Net.netstats:
		print("NETSTATS client%d t=%.0f in=%.1fKB/s snaps/s=%.1f rtt=%.0fms corrections smooth=%d snap=%d enemies=%d events=%d fps=%.0f delay=%.0fms%s" % [
			local_id, Sim.tick * Sim.tick_dt, stats.kbs_in, stats.snaps_per_s, stats.rtt, corrections_smooth, corrections_snap,
			Sim.enemies.count, events_received, stats.fps, _delay * 16.7,
			" stale_dropped=%d" % (Net.peer as RelayPeer).dropped_stale if Net.is_relay() else ""])
	_bytes_in = 0
	_snap_in_window = 0
