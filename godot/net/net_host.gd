class_name NetHost
extends Node
## Host side of a co-op run (added by the arena when Net is hosting). The host's Sim runs the whole game as usual;
## this node feeds the remote players' InputCommands in, and sends out, every SNAP_EVERY physics frames (20 Hz):
##   - one snapshot (NetCodec.encode_snapshot) to every client, unreliable;
##   - the presentation events of that window (Sim signals, merged / capped), reliable, stamped with the frame;
##   - each player's detail (spells, tomes, charges) when it changed, and each client's own pending pick.
## It also runs the co-op pick rules (a 20 s timeout per player that takes the highlighted card) and the disconnect
## grace period.

const SNAP_EVERY := 3              # physics frames per snapshot: 60 / 3 = 20 Hz
const STATS_EVERY := 30             # physics frames per stats-overlay message: 2 Hz (a multiple of SNAP_EVERY)
const PICK_TIMEOUT := 20.0         # seconds a player gets to answer a pick in co-op
const LEAVE_GRACE := 10.0          # a disconnected player's wizard stays this long, then leaves the run
const GATE_RESEND_S := 0.25        # the start gate's state goes out this often while it is closed (a client that loads late catches up at once)
const MAX_QUEUE := 4               # buffered input commands per player (more = the client runs ahead: drop old)
## Per-window caps on high-volume events (the presentation throttles these anyway).
const CAPS := {"projectile_hit": 24, "orbit_hit": 24, "glaive_hit": 16, "enemy_died": 48, "xp_collected": 16,
	"gold_collected": 12, "chain_arc": 32, "boss_hit": 6, "burn_spread": 12, "thorn_spike": 24, "bolt_cast": 24,
	"enemy_proj_hit": 12, "player_hurt": 16, "fx_event": 32, "aug_blast": 16}
const DMG_CELL := 1.2              # enemy_damaged events are merged per cell and window (like DamageNumbers does)
const DMG_MAX := 40

var frame := 0
var _gate: StartGate                # the co-op start gate (null when the run started without clients); see StartGate
var _gate_sig := ""                 # what the clients were last told
var _gate_t := 0.0
var _gate_done_sent := false
var _late_pending: Array = []       # slots the gate opened without; each gets its own drop once its machine is READY
var _ev := StreamPeerBuffer.new()
var _ev_n := 0
var _ev_count: Dictionary = {}
var _dmg: Dictionary = {}           # merge key -> [pos, amount, crit, spell, owner]
var _pk_known: Dictionary = {}      # pickup uid16 -> kind * 65536 + value
var _inputs: Dictionary = {}        # slot -> Array of [seq, InputCommand]
var _last_seq: Dictionary = {}      # slot -> newest seq received
var _submitted: Dictionary = {}     # slot -> seq handed to Sim for the next tick
var _acks: Dictionary = {}          # slot -> seq the last tick used
var _detail_hash: Dictionary = {}
var _head_key: Dictionary = {}
var _head_seen: Dictionary = {}     # player id -> [sid, msec first seen, is a level-up, burst (the 2nd+ level-up in a row: short timer)]
var _left: Dictionary = {}          # slot -> msec it disconnected
var _ended := false
var _conns: Array = []              # [signal name, bound callable] (for a clean disconnect)
# stats (--netstats)
var _stat_t := 0
var _snap_bytes := 0
var _snap_n := 0
var _snap_sends := 0   # snapshot sends this window (one per client per snapshot)
var _event_bytes := 0
var _other_bytes := 0
var _encode_us := 0
var _sim_us := 0
var _sim_n := 0
var _max_snap := 0
var _fps_frames := 0
## Last stats line values (read by tests / the dev overlay).
var stats := {}

func _ready() -> void:
	Net.host_node = self
	for k in NetCodec.EVENTS.size():
		var sig: String = NetCodec.EVENTS[k][0]
		if Sim.has_signal(sig):
			var cb := _on_event.bind(k)
			Sim.connect(sig, cb)
			_conns.append([sig, cb])
	Sim.ticked.connect(_on_ticked)
	Sim.run_ended.connect(_on_run_ended)
	_stat_t = Time.get_ticks_msec()
	if Sim.drop_hold:
		_gate = StartGate.new()
		_gate.cap_s = Net.gate_cap_s
		print("NET start gate closed: waiting for %d machine(s)" % _clients().size())

func _exit_tree() -> void:
	if Net.host_node == self:
		Net.host_node = null
	for c in _conns:
		if Sim.is_connected(c[0], c[1]):
			Sim.disconnect(c[0], c[1])
	if Sim.ticked.is_connected(_on_ticked):
		Sim.ticked.disconnect(_on_ticked)
	if Sim.run_ended.is_connected(_on_run_ended):
		Sim.run_ended.disconnect(_on_run_ended)

var _relay_out_mark := 0
var _relay_msgs_mark := 0
var relay_msgs_s := 0.0

func _clients() -> Array:
	var out: Array = []
	for e in Net.roster:
		if e.slot != 0 and e.connected:
			out.append(e)
	return out

# ---------------------------------------------------------------- events

## Any replicated Sim signal: the signal's args, then the event index (bound).
func _on_event(...a: Array) -> void:
	var kind: int = a.pop_back()
	var sig: String = NetCodec.EVENTS[kind][0]
	if sig == "enemy_damaged":
		var p: Vector2 = a[0]
		var crit: bool = a[2]
		var key := Vector2i(floori(p.x / DMG_CELL), floori(p.y / DMG_CELL))
		var k2 := "%d,%d,%d" % [key.x, key.y, 1 if crit else 0]
		var m = _dmg.get(k2)
		if m == null:
			_dmg[k2] = [p, a[1], crit, a[3], a[4]]
		else:
			m[1] += a[1]
		return
	var cap: int = CAPS.get(sig, 1000)
	var c: int = _ev_count.get(sig, 0)
	if c >= cap:
		return
	_ev_count[sig] = c + 1
	NetCodec.put_event(_ev, kind, a)
	_ev_n += 1

## Pickups: compare the live set with what the clients know and queue add / remove events.
func _diff_pickups() -> void:
	var pk := Sim.pickups
	var seen := {}
	for i in pk.count:
		var u := pk.uid[i] & 65535
		var sig := pk.kind[i] * 65536 + clampi(pk.value[i], 0, 65535)
		seen[u] = true
		if _pk_known.get(u, -1) != sig:
			_pk_known[u] = sig
			_ev.put_u8(NetCodec.EV_PICKUP_ADD)
			_ev.put_u16(u)
			_ev.put_u8(pk.kind[i])
			NetCodec.put_v(_ev, pk.pos[i])
			_ev.put_u16(clampi(pk.value[i], 0, 65535))
			_ev_n += 1
	for u in _pk_known.keys():
		if not seen.has(u):
			_pk_known.erase(u)
			_ev.put_u8(NetCodec.EV_PICKUP_DEL)
			_ev.put_u16(u)
			_ev_n += 1

func _flush_events() -> void:
	_diff_pickups()
	var dk := _dmg.keys()
	# biggest hits first when over the cap
	if dk.size() > DMG_MAX:
		dk.sort_custom(func(x, y): return _dmg[x][1] > _dmg[y][1])
		dk = dk.slice(0, DMG_MAX)
	var dmg_kind := NetCodec.event_index("enemy_damaged")
	for k in dk:
		NetCodec.put_event(_ev, dmg_kind, _dmg[k])
		_ev_n += 1
	_dmg.clear()
	_ev_count.clear()
	if _ev_n == 0:
		return
	var data := _ev.data_array
	_ev = StreamPeerBuffer.new()
	_ev_n = 0
	if not _clients().is_empty():
		Net.s_events.rpc(frame, data)
		_event_bytes += data.size() * _clients().size()

# ---------------------------------------------------------------- inputs

## A client's input packet: u8 n, then n x (u32 seq, i8 move x, i8 move y, u8 dash).
func on_input(slot: int, data: PackedByteArray) -> void:
	if not Sim.players.has(slot) or _left.has(slot):
		return
	var b := StreamPeerBuffer.new()
	b.data_array = data
	var n := b.get_u8()
	var q: Array = _inputs.get(slot, [])
	var last: int = _last_seq.get(slot, 0)
	for k in n:
		var seq := b.get_u32()
		var mx := b.get_8() / 127.0
		var my := b.get_8() / 127.0
		var dash := b.get_u8() != 0
		if seq <= last:
			continue
		last = seq
		q.append([seq, InputCommand.make(Vector2(mx, my), dash)])
	_last_seq[slot] = last
	while q.size() > MAX_QUEUE:
		var old: Array = q.pop_front()
		if old[1].dash:
			q[0][1].dash = true
	_inputs[slot] = q

func _sim_running() -> bool:
	return not Sim.paused and not Sim.paused_for_levelup and not Sim.victory_wait and Sim.run_state == Sim.RunState.RUNNING

## One queued command per remote player goes into Sim for the next tick.
func _consume_inputs() -> void:
	var running := _sim_running()
	for slot in _inputs:
		var q: Array = _inputs[slot]
		if not running:
			if not q.is_empty():
				_acks[slot] = q[q.size() - 1][0]   # dropped while paused: the client stops predicting anyway
				_submitted.erase(slot)
				q.clear()
			continue
		if q.is_empty():
			continue
		var e: Array = q.pop_front()
		Sim.submit_input(slot, e[1])
		_submitted[slot] = e[0]

func _on_ticked() -> void:
	for slot in _submitted:
		_acks[slot] = _submitted[slot]
	_submitted.clear()
	_sim_us += Sim.tick_usec
	_sim_n += 1

## A client's pick answer: only ever for their own slot.
func on_action(slot: int, method: String, args: Array) -> void:
	if args.is_empty():
		return
	args[0] = slot
	match method:
		"apply_card": Sim.apply_card(slot, int(args[1]))
		"reroll": Sim.reroll(slot)
		"skip": Sim.skip(slot)
		"banish": Sim.banish(slot, int(args[1]))
		"close_chest": Sim.close_chest(slot)
		"chest_reroll": Sim.chest_reroll(slot, int(args[1]))   # 2026-12-18: the chest reel's REROLL / DISCARD, answered from the client's own reel
		"chest_discard": Sim.chest_discard(slot, int(args[1]))
		"pick_card": Sim.pick_card(slot, int(args[1]))
		"send_emote": Sim.send_emote(slot, int(args[1]))

# ---------------------------------------------------------------- disconnects

func on_player_left(slot: int) -> void:
	if _gate != null and _gate.phase != StartGate.Phase.GO:
		# left while the others were waiting: gone at once (no grace wizard standing around), the gate stops waiting for them
		print("NET slot %d left during the start gate" % slot)
		_inputs.erase(slot)
		Sim.remove_player(slot)
		return
	_late_pending.erase(slot)
	_left[slot] = Time.get_ticks_msec()
	_inputs.erase(slot)
	if Sim.players.has(slot):
		Sim.submit_input(slot, InputCommand.make())

func _check_leavers() -> void:
	var now := Time.get_ticks_msec()
	for slot in _left.keys():
		if Sim.players.has(slot) and not Sim.head_for(slot).is_empty():
			Sim.auto_resolve(slot)
		if now - _left[slot] > LEAVE_GRACE * 1000.0:
			_left.erase(slot)
			if Sim.players.has(slot):
				print("NET slot %d removed after the grace period" % slot)
				Sim.remove_player(slot)

# ---------------------------------------------------------------- picks

## Co-op pick timers: every player's head has PICK_TIMEOUT seconds, then the highlighted card is taken.
func _check_pick_timeouts() -> Dictionary:
	var out := {}
	if Sim.players.size() < 2:
		Net.pick_status.clear()
		return out
	var now := Time.get_ticks_msec()
	for id in Sim.players:
		var h := Sim.head_for(id)
		if h.is_empty():
			_head_seen.erase(id)
			continue
		var sid: int = h.get("sid", 0)
		var seen: Array = _head_seen.get(id, [])
		var rev: int = h.get("rev", 0)   # a chest reroll / discard restarts the clock: the player is still working on it
		if seen.is_empty() or seen[0] != sid or (h.has("chest") and seen.size() > 4 and seen[4] != rev):
			# a level-up answered straight after another one (a burst after a magnet) gets the short timer: one slow wizard must not hold the team N x 20 s
			var burst: bool = not seen.is_empty() and bool(seen[2]) and not h.has("chest") and not h.has("pick")
			seen = [sid, now, not h.has("chest") and not h.has("pick"), burst, rev]
			_head_seen[id] = seen
		var limit: float = Sim.PROGRESSION.burst_pick_timeout_s if seen[3] else PICK_TIMEOUT
		var left: float = limit - (now - seen[1]) / 1000.0
		if left <= 0.0:
			print("NET pick timeout for player %d" % id)
			Sim.auto_resolve(id)
			continue
		out[id] = left
	Net.pick_status = out
	return out

func _send_heads() -> void:
	for e in _clients():
		var h := Sim.head_for(e.slot)
		var key := ""
		var msg := {}
		if not h.is_empty():
			msg = {"sid": h.get("sid", 0)}
			if h.has("chest"):
				msg.kind = "chest"
				msg.items = h["items"]
				msg.source = h["source"]
				msg.rev = h.get("rev", 0)
			elif h.has("pick"):
				msg.kind = "pick"
				msg.pick = h["pick"]
				msg.cards = h.get("cards", [])
			else:
				msg.kind = "levelup"
				msg.level = h["level"]
				msg.cards = h.get("cards", [])
				msg.more = Sim.more_levelups(e.slot)
			key = "%d:%d" % [msg.sid, hash(msg)]
		if _head_key.get(e.slot, "") != key:
			_head_key[e.slot] = key
			Net.s_head.rpc_id(e.peer, msg)
			_other_bytes += var_to_bytes(msg).size()

## ~2 Hz: each client gets the team table and its own per-spell table (Net.s_stats, unreliable).
func _send_stats() -> void:
	if frame % STATS_EVERY != 0:
		return
	for e in _clients():
		var d := NetCodec.encode_stats(e.slot)
		Net.s_stats.rpc_id(e.peer, d)
		_other_bytes += d.size()

func _send_details() -> void:
	for id in Sim.players:
		var d := NetCodec.player_detail(Sim.players[id])
		var hsh := hash(d)
		if _detail_hash.get(id, 0) != hsh:
			_detail_hash[id] = hsh
			if not _clients().is_empty():
				Net.s_detail.rpc(id, d)
				_other_bytes += var_to_bytes(d).size() * _clients().size()

# ---------------------------------------------------------------- run end

func _on_run_ended(state: int) -> void:
	_ended = true
	_flush_events()
	var s := Sim.run_summary()
	var per: Dictionary = s.get("per_player", {})
	var named := {}
	for id in per:
		var d: Dictionary = per[id].duplicate()
		d["name"] = Net.name_of(id)
		var pl: PlayerState = Sim.players.get(id)
		d["wizard"] = pl.wizard_id if pl else Sim.departed.get(id, {}).get("wizard", "")
		named[id] = d
	for id in Sim.departed:
		if not named.has(id):
			var d: Dictionary = (Sim.departed[id]["stats"] as PlayerStats).to_dict()
			d["name"] = Net.name_of(id) + " (left)"
			d["wizard"] = Sim.departed[id]["wizard"]
			named[id] = d
	s["per_player"] = named
	Net.s_run_end.rpc(state, s)

# ---------------------------------------------------------------- start gate

func _gate_slots() -> Array:
	var out: Array = [0]
	for e in _clients():
		out.append(e.slot)
	return out

## Each step: take in what the machines reported, advance the wait / countdown, open the gate, tell the clients.
func _step_gate(delta: float) -> void:
	var slots := _gate_slots()
	for slot in Net.arena_state:
		_gate.set_state(slot, int(Net.arena_state[slot]))
	if _gate.phase != StartGate.Phase.GO:
		var was_wait := _gate.phase == StartGate.Phase.WAIT
		if _gate.step(delta, slots):
			_open_gate(slots)
		elif was_wait and _gate.phase == StartGate.Phase.COUNT:
			print("NET start gate: countdown (%s) after %.2fs" % [_gate.opened_reason, _gate.elapsed])
	else:
		for s in _late_pending.duplicate():
			var p: PlayerState = Sim.players.get(s)
			if p == null:
				_late_pending.erase(s)
			elif p.late_state == 1 and _gate.state_of(s) == StartGate.St.READY:
				print("NET late wizard %d is ready: own sky-drop at tick %d" % [s, Sim.tick])
				Sim.late_ready(s)
			elif p.late_state == 0:
				_late_pending.erase(s)
		if _late_pending.is_empty() and _gate_done_sent:
			_gate = null   # everyone is in and knows it: nothing left to resend
			return
	_publish_gate(delta, slots)

func _open_gate(slots: Array) -> void:
	for slot in Net.arena_state.keys():
		if not slots.has(slot):
			Net.arena_state.erase(slot)
	var enemies_before := Sim.enemies.count
	Sim.release_hold(slots.size())
	_late_pending = _gate.late.filter(func(sl): return sl != 0)   # (the host's own machine runs the sim: it is never parked)
	for s in _late_pending:
		Sim.park_late(s)
	print("NET start gate opened (%s, waited %.2fs + countdown) frame=%d tick=%d players=%d late=%s enemies_before=%d msec=%d" % [
		_gate.opened_reason, _gate.elapsed, frame, Sim.tick, slots.size(), str(_late_pending), enemies_before, Time.get_ticks_msec()])

## The state the clients (and the host's own overlay) show: phase, countdown / cap left, each machine's state, the late slots.
func _publish_gate(delta: float, slots: Array) -> void:
	var states: Array = [-1, -1, -1, -1]
	for s in slots:
		states[clampi(s, 0, 3)] = _gate.state_of(s)
	var late_list: Array = []
	for s in _late_pending:
		late_list.append(s)
	var sig := "%d|%s|%s|%d" % [_gate.phase, str(states), str(late_list), int(ceil(_gate.count_left))]
	_gate_t += delta
	var changed := sig != _gate_sig
	var due := (_gate.phase != StartGate.Phase.GO and _gate_t >= GATE_RESEND_S) or (not late_list.is_empty() and _gate_t >= 1.0)
	if not changed and not due:
		return
	_gate_sig = sig
	_gate_done_sent = _gate.phase == StartGate.Phase.GO and late_list.is_empty()
	_gate_t = 0.0
	var now := Time.get_ticks_msec()
	Net.gate_phase = _gate.phase
	Net.gate_states.clear()
	for s in slots:
		Net.gate_states[s] = _gate.state_of(s)
	Net.gate_count_end = now + int(_gate.count_left * 1000.0)
	Net.gate_cap_end = now + int(_gate.cap_left() * 1000.0)
	Net.gate_late = late_list.duplicate()
	Net.gate_late_me = false
	Net.gate_changed.emit()
	if not _clients().is_empty():
		Net.s_gate.rpc(_gate.phase, _gate.count_left, _gate.cap_left(), states, late_list)

# ---------------------------------------------------------------- tick

func _physics_process(delta: float) -> void:
	frame += 1
	_fps_frames += 1
	if _gate != null:
		_step_gate(delta)
	_consume_inputs()
	_check_leavers()
	var pick_left := _check_pick_timeouts()
	if frame % SNAP_EVERY != 0:
		return
	_flush_events()
	var t0 := Time.get_ticks_usec()
	var snap := NetCodec.encode_snapshot(frame, _acks, pick_left)
	_encode_us += Time.get_ticks_usec() - t0
	var clients := _clients()
	if Net.is_relay():
		if not clients.is_empty():
			Net.s_snap.rpc(snap)   # one frame: the relay fans it out (it counts once against the relay's message quota)
	else:
		for e in clients:
			Net.s_snap.rpc_id(e.peer, snap)
	if not clients.is_empty():
		_snap_bytes += snap.size() * clients.size()
		_snap_n += 1
		_snap_sends += clients.size()
		_max_snap = maxi(_max_snap, snap.size())
	_send_details()
	_send_heads()
	_send_stats()
	_report()

## --netstats: one NETSTATS line every 2 s. Wire bytes come from ENet (after compression, with headers).
func _report() -> void:
	var now := Time.get_ticks_msec()
	if now - _stat_t < 2000:
		return
	var secs := (now - _stat_t) / 1000.0
	_stat_t = now
	# Average client count over the window, so a client leaving mid-window doesn't skew the per-client numbers.
	var nc := maxf(float(_snap_sends) / maxf(_snap_n, 1.0), 1.0)
	var wire := 0.0
	if Net.peer is ENetMultiplayerPeer:
		wire = (Net.peer as ENetMultiplayerPeer).host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	elif Net.peer is RelayPeer:
		var rp := Net.peer as RelayPeer
		wire = (rp.bytes_out - _relay_out_mark) * nc   # the relay fans out: a client downloads about what the host uploads
		_relay_out_mark = rp.bytes_out
		relay_msgs_s = (rp.msgs_out - _relay_msgs_mark) / secs
		_relay_msgs_mark = rp.msgs_out
	stats = {"clients": _clients().size(), "snap_avg": float(_snap_bytes) / maxf(_snap_sends, 1.0),
		"snap_max": _max_snap, "payload_kbs": (_snap_bytes + _event_bytes + _other_bytes) / 1024.0 / secs / nc,
		"wire_kbs": wire / 1024.0 / secs / nc, "events_kbs": _event_bytes / 1024.0 / secs / nc,
		"sim_ms": _sim_us / 1000.0 / maxf(_sim_n, 1.0), "encode_ms": _encode_us / 1000.0 / maxf(_snap_n, 1.0),
		"enemies": Sim.enemies.count, "fps": _fps_frames / secs, "rtt": Net.rtt_ms(), "render_fps": Engine.get_frames_per_second()}
	if Net.netstats:
		print("NETSTATS host t=%.0f clients=%d enemies=%d snap_avg=%.0fB snap_max=%dB payload=%.1fKB/s/client wire=%.1fKB/s/client events=%.1fKB/s sim_ms=%.2f encode_ms=%.2f fps=%.0f rtt=%.0fms" % [
			Sim.run_time(), stats.clients, stats.enemies, stats.snap_avg, stats.snap_max, stats.payload_kbs, stats.wire_kbs,
			stats.events_kbs, stats.sim_ms, stats.encode_ms, stats.render_fps, stats.rtt])
		if Net.is_relay():
			print("NETSTATS host relay out_msgs=%.0f/s (= %.1f billed requests/s)" % [relay_msgs_s, relay_msgs_s / 20.0])
	_snap_bytes = 0
	_snap_n = 0
	_snap_sends = 0
	_event_bytes = 0
	_other_bytes = 0
	_encode_us = 0
	_sim_us = 0
	_sim_n = 0
	_max_snap = 0
	_fps_frames = 0
