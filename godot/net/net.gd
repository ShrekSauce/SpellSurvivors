extends Node
## Autoload "Net": the online co-op session (M2). Owns the ENet peer, the lobby roster and every RPC endpoint (RPCs
## need the same node path on all machines, so they all live here and hand off to NetHost / NetClient during a run).
##
## Host-authoritative: the host runs the whole Sim; clients send InputCommands and pick answers, and render the
## host's snapshots. Slot 0 is the host; clients get slots 1..3 in join order. A slot is also the player id in Sim.
## Offline (solo) nothing here is active and the game runs exactly as before.
##
## Dev flags (after `--`): --host, --join=<code|ip[:port]>, --autostart=N (host starts once N players are in and
## ready), --netbot (the local wizard is driven by tests/bot.gd; a client also readies up by itself),
## --netstats (bandwidth / snapshot / RTT / correction lines every 2 s), --port=N.
## Online (relay) mode, docs/ONLINE.md: --host-online hosts a room through the relay (the code is printed as
## "NET room CODE"), --join=CODE joins one, --relay=ws://127.0.0.1:8787 points at a local `wrangler dev`.

signal lobby_changed
## The session ended (left, host gone, connection failed); `reason` is shown on the menu.
signal session_ended(reason: String)
## A short status / error line for the lobby panel while an online room is being created.
signal notice(text: String)
## The start gate's state changed (a peer reported in, the countdown moved, the gate opened); StartGateUi redraws.
signal gate_changed

enum Mode { OFFLINE, HOST, CLIENT }

const DEFAULT_PORT := 24680
const MAX_PLAYERS := 4
const PEER_TIMEOUT_MIN_MS := 20000   # ENet while loading the arena: a peer must be silent this long (and 32 round trips) before it is dropped (default 5000)
const PEER_TIMEOUT_MAX_MS := 40000   # ... and is dropped for sure after this long (default 30000)
const GAME_SCENE := "res://scenes/main.tscn"
const MENU_SCENE := "res://scenes/ui/menu/main_menu.tscn"
## Per-slot identity colours: ring, nameplate, HUD chip.
const SLOT_COLORS := [Color("#ffd23f"), Color("#53ecff"), Color("#ff7a9c"), Color("#8fd16a")]

var mode := Mode.OFFLINE
var peer: MultiplayerPeer
## True while the session runs through the online relay (RelayPeer) instead of ENet.
var relay := false
var room_code := ""
var _http: HTTPRequest
## A room is being created (host_online) or joined and the roster has not arrived yet.
var busy := false
var port := DEFAULT_PORT
## Lobby roster (host-authoritative, replicated): [{peer, slot, name, wizard, ready, connected}] sorted by slot.
var roster: Array = []
var my_slot := 0
var in_run := false
var run_seed := 0
## The map of the next run (host picks it in the lobby; clients get it by s_map and in s_start).
var map_id := Sim.DEFAULT_MAP
## A message for the menu after the session ended ("Host left the game").
var last_message := ""
## Co-op pick chips: player id -> seconds left on their pick timer (present = still choosing). Filled by NetHost
## (host) / NetClient (from snapshots).
var pick_status: Dictionary = {}
## Live run nodes (set by the arena).
var host_node: Node
var client_node: Node
## Start gate (docs/COOP.md "Start sync"). Host: slot -> StartGate.St each machine reported (c_arena_state; the host's own is set by report_arena_state).
var arena_state: Dictionary = {}
## What this peer's "Waiting for players" screen shows. Host: mirrored from its StartGate every step; client: from s_gate.
var gate_phase := StartGate.Phase.GO
var gate_states: Dictionary = {}     # slot -> StartGate.St
var gate_count_end := 0              # Time msec the countdown ends (phase COUNT)
var gate_cap_end := 0                # Time msec the wait gives up on a slow machine (phase WAIT)
var gate_late: Array = []             # slots the gate opened without (parked until their own drop)
var gate_late_me := false            # the gate opened without this machine: it drops in on its own when it is ready
# dev
var autostart := 0
var netbot := false
var load_delay := 0.0    # --net-load-delay=S: a joining client waits S seconds before it loads the arena (a slow machine / link, for the run-start drop check)
var gate_cap_s := StartGate.CAP_S   # --net-gate-cap=S: the start gate gives up on a slow machine after S seconds (tests)
var hitch_s := 0.0       # --net-hitch=S: three S-second stalls on this machine's first frames (a slow first-frame shader compile on a handheld)
var autoready := false   # --autoready: a joining client readies up by itself without being a bot (rendered two-instance screenshots)
var netstats := false
var join_target := ""
var host_flag := false
var host_online_flag := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--host":
			host_flag = true
		elif a == "--host-online":
			host_flag = true
			host_online_flag = true
		elif a.begins_with("--join="):
			join_target = a.substr(7)
		elif a.begins_with("--autostart="):
			autostart = int(a.substr(12))
		elif a == "--netbot":
			netbot = true
		elif a == "--autoready":
			autoready = true
		elif a.begins_with("--net-load-delay="):
			load_delay = float(a.substr(17))
		elif a.begins_with("--net-gate-cap="):
			gate_cap_s = float(a.substr(15))
		elif a.begins_with("--net-hitch="):
			hitch_s = float(a.substr(12))
		elif a == "--netstats":
			netstats = true
		elif a.begins_with("--port="):
			port = int(a.substr(7))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func is_active() -> bool:
	return mode != Mode.OFFLINE

func is_host() -> bool:
	return mode == Mode.HOST

func is_client() -> bool:
	return mode == Mode.CLIENT

static func color_of(slot: int) -> Color:
	return SLOT_COLORS[clampi(slot, 0, SLOT_COLORS.size() - 1)]

## This machine's display name (settings; sanitised).
func local_name() -> String:
	var n := PlayerName.clean(GameSettings.player_name)
	return n if n != "" else "Player"

## The player changed their name (settings or the lobby field): tell the host / update the roster.
func name_changed() -> void:
	if mode == Mode.HOST:
		_set_name_of(1, local_name())
	elif mode == Mode.CLIENT and multiplayer.multiplayer_peer and multiplayer.get_unique_id() > 1:
		c_set_name.rpc_id(1, local_name())

## Host: store a (re-sanitised, de-duplicated) name for a peer and sync the roster.
func _set_name_of(pid: int, raw: String) -> void:
	var e := _entry_for_peer(pid)
	if e.is_empty():
		return
	var base := PlayerName.clean(raw)
	if base == "":
		base = "Player %d" % (e.slot + 1)
	var taken: Array = []
	for o in roster:
		if o != e:
			taken.append(o.name)
	var n := PlayerName.unique(base, taken)
	if n != e.name:
		e.name = n
		_broadcast_roster()

func name_of(slot: int) -> String:
	for e in roster:
		if e.slot == slot:
			return e.name
	return "Player %d" % (slot + 1)

func entry_for_slot(slot: int) -> Dictionary:
	for e in roster:
		if e.slot == slot:
			return e
	return {}

func _entry_for_peer(pid: int) -> Dictionary:
	for e in roster:
		if e.peer == pid:
			return e
	return {}

func peer_of_slot(slot: int) -> int:
	return int(entry_for_slot(slot).get("peer", 0))

## Everyone is ready (the host counts as ready).
func all_ready() -> bool:
	for e in roster:
		if not e.ready:
			return false
	return roster.size() >= 1

# ---------------------------------------------------------------- session

## Opens the lobby as host. Returns an error string ("" = ok).
func host(p_port := -1) -> String:
	leave(false)
	port = p_port if p_port > 0 else port
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return "Could not open port %d (error %d)" % [port, err]
	p.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	_enter_host(p, false)
	print("NET hosting on port %d  code %s  ip %s" % [port, join_code(), JoinCode.local_ip()])
	return ""

func _enter_host(p: MultiplayerPeer, p_relay: bool) -> void:
	peer = p
	relay = p_relay
	(multiplayer as SceneMultiplayer).server_relay = false   # clients only ever talk to the host
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	my_slot = 0
	map_id = GameSettings.map
	var wiz := Meta.resolve_wizard(GameSettings.wizard)
	roster = [{"peer": 1, "slot": 0, "name": local_name(), "wizard": wiz, "skin": Meta.skin_of(wiz), "ready": true,
		"connected": true, "meta": Meta.loadout()}]
	lobby_changed.emit()

## Joins a host by room code (online), join code or address (ENet). Returns an error string ("" = connecting).
func join(text: String) -> String:
	leave(false)
	var rc := RelayConfig.parse_room_code(text)
	if rc != "":
		return join_room(rc)
	var target := JoinCode.parse(text, DEFAULT_PORT)
	if target.is_empty():
		return "Enter a room code, join code or IP address"
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(target[0], target[1])
	if err != OK:
		return "Could not connect (error %d)" % err
	p.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	peer = p
	relay = false
	(multiplayer as SceneMultiplayer).server_relay = false   # clients only ever talk to the host
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	roster = []
	print("NET joining %s:%d" % [target[0], target[1]])
	lobby_changed.emit()
	return ""

# ---------------------------------------------------------------- online (relay)

## Creates a room on the relay and hosts it. Async: returns "" when the request is out; progress and errors come
## through `notice`, the lobby through lobby_changed (mode becomes HOST once the room exists).
func host_online() -> String:
	leave(false)
	if RelayConfig.is_placeholder():
		return "Online play is not set up yet (relay URL missing, see docs/ONLINE.md)"
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	add_child(_http)
	_http.request_completed.connect(_on_room_created)
	var err := _http.request("%s/room?v=%d" % [RelayConfig.http_url(), RelayConfig.PROTOCOL], [], HTTPClient.METHOD_POST, "")
	if err != OK:
		_http.queue_free()
		_http = null
		return RelayPeer.describe("unreachable")
	busy = true
	notice.emit("Creating room…")
	lobby_changed.emit()
	return ""

func _on_room_created(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _http:
		_http.queue_free()
		_http = null
	busy = false
	var data = JSON.parse_string(body.get_string_from_utf8())
	if result != HTTPRequest.RESULT_SUCCESS or typeof(data) != TYPE_DICTIONARY and status != 200:
		notice.emit(RelayPeer.describe("unreachable"))
		lobby_changed.emit()
		return
	if status != 200 or typeof(data) != TYPE_DICTIONARY:
		var c := str(data.get("error", "")) if typeof(data) == TYPE_DICTIONARY else ""
		notice.emit(RelayPeer.describe(c) if c in ["version_mismatch", "rate_limited"] else "The online server refused (HTTP %d)" % status)
		lobby_changed.emit()
		return
	var rp := RelayPeer.new()
	var err := rp.create_host(RelayConfig.ws_url(), str(data.code), str(data.token))
	if err != OK:
		notice.emit(RelayPeer.describe("unreachable"))
		lobby_changed.emit()
		return
	room_code = str(data.code)
	_enter_host(rp, true)
	print("NET room %s" % room_code)

## Joins a room by its code (after validation by RelayConfig.parse_room_code).
func join_room(rc: String) -> String:
	if RelayConfig.is_placeholder():
		return "Online play is not set up yet (relay URL missing, see docs/ONLINE.md)"
	var rp := RelayPeer.new()
	var err := rp.create_client(RelayConfig.ws_url(), rc)
	if err != OK:
		return RelayPeer.describe("unreachable")
	peer = rp
	relay = true
	room_code = rc
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	roster = []
	print("NET joining room %s" % rc)
	lobby_changed.emit()
	return ""

## Dev flags: what the menu does for --host / --host-online / --join=.
func dev_connect() -> String:
	if host_online_flag:
		return host_online()
	return host() if host_flag else join(join_target)

func is_relay() -> bool:
	return relay and peer is RelayPeer

## The relay peer reports a dead connection (failed handshake, closed room, lost socket) with a reason.
func _process(_delta: float) -> void:
	if relay and peer is RelayPeer and mode != Mode.OFFLINE \
			and peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		drop_to_menu(RelayPeer.describe((peer as RelayPeer).error_code))

func join_code() -> String:
	return JoinCode.encode(JoinCode.local_ip(), port)

## Leaves the session (closes the peer). `notify` emits session_ended with last_message.
func leave(notify := true) -> void:
	if _http:
		_http.queue_free()
		_http = null
	busy = false
	if peer:
		peer.close()
	peer = null
	relay = false
	room_code = ""
	multiplayer.multiplayer_peer = null
	var was := mode
	mode = Mode.OFFLINE
	roster = []
	in_run = false
	pick_status.clear()
	_reset_sim_hooks()
	if notify and was != Mode.OFFLINE:
		session_ended.emit(last_message)
	lobby_changed.emit()

func _reset_sim_hooks() -> void:
	Sim.net_client = false
	Sim.input_sink = Callable()
	Sim.net_forward = Callable()
	Sim.local_player_id = 0

## Ends the session and goes to the main menu with a message.
func drop_to_menu(message: String) -> void:
	if mode == Mode.OFFLINE:
		return
	last_message = message
	print("NET session ended: %s" % message)
	var was_in_run := in_run
	leave(true)
	if was_in_run or get_tree().current_scene == null or get_tree().current_scene.scene_file_path != MENU_SCENE:
		Sim.enter_idle()
		get_tree().change_scene_to_file(MENU_SCENE)

func _on_peer_connected(pid: int) -> void:
	if mode == Mode.HOST:
		print("NET peer %d connected" % pid)

## Direct ENet: loading the arena blocks a machine's main thread for seconds (a handheld: much longer), and ENet's default (drop a
## peer that was silent for 5 s) would throw the slow loader out of the session. From the run start until a machine reports READY
## its link gets a generous timeout; a machine that really died is still noticed within about 20 s (the gate cap is 45 s).
func _set_peer_timeout(pid: int, relaxed: bool) -> void:
	if peer is ENetMultiplayerPeer:
		var pp := (peer as ENetMultiplayerPeer).get_peer(pid)
		if pp:
			if relaxed:
				pp.set_timeout(32, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MAX_MS)
			else:
				pp.set_timeout(32, 5000, 30000)   # ENet's defaults

func _on_peer_disconnected(pid: int) -> void:
	if mode != Mode.HOST:
		return
	var e := _entry_for_peer(pid)
	if e.is_empty():
		return
	print("NET peer %d (slot %d) left" % [pid, e.slot])
	if in_run:
		e.connected = false
		if host_node:
			host_node.on_player_left(e.slot)
	else:
		roster.erase(e)
	_broadcast_roster()

func _on_connected() -> void:
	print("NET connected, my peer id %d" % multiplayer.get_unique_id())
	var wiz := Meta.resolve_wizard(GameSettings.wizard)
	c_hello.rpc_id(1, wiz, netbot or autoready, Meta.loadout(), local_name(), Meta.skin_of(wiz))

func _on_connection_failed() -> void:
	drop_to_menu(_relay_message("Could not reach the host"))

func _on_server_disconnected() -> void:
	drop_to_menu(_relay_message("The host left the game"))

func _relay_message(fallback: String) -> String:
	if peer is RelayPeer and (peer as RelayPeer).error_code != "":
		return RelayPeer.describe((peer as RelayPeer).error_code)
	return fallback

# ---------------------------------------------------------------- lobby

func _broadcast_roster() -> void:
	if mode != Mode.HOST:
		return
	roster.sort_custom(func(a, b): return a.slot < b.slot)
	print("NET roster names: %s" % ", ".join(roster.map(func(e): return str(e.name))))
	s_roster.rpc(roster)
	s_map.rpc(map_id)
	lobby_changed.emit()
	_check_autostart()

func set_wizard(id: String) -> void:
	GameSettings.set_wizard(id)
	if mode == Mode.HOST:
		roster[0].wizard = id
		roster[0].skin = Meta.skin_of(id)
		_broadcast_roster()
	elif mode == Mode.CLIENT:
		c_set_wizard.rpc_id(1, id, Meta.skin_of(id))

## Host: the lobby's map pick (everyone sees it; it is sent again with START).
func set_map(id: String) -> void:
	if mode == Mode.HOST and Sim.MAP_PATHS.has(id):
		map_id = id
		GameSettings.set_map(id)
		_broadcast_roster()

func set_ready(on: bool) -> void:
	if mode == Mode.CLIENT:
		c_set_ready.rpc_id(1, on)

func my_entry() -> Dictionary:
	return entry_for_slot(my_slot)

func _check_autostart() -> void:
	if mode == Mode.HOST and autostart > 0 and not in_run and roster.size() >= autostart and all_ready():
		start_run.call_deferred()

## Host: starts the run for everyone.
func start_run() -> void:
	if mode != Mode.HOST or in_run:
		return
	var seed_value := randi()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.substr(7))
	var live: Array = roster.filter(func(e): return e.connected)
	s_start.rpc(seed_value, live, map_id)
	_begin_run(seed_value, live)

func _begin_run(seed_value: int, r: Array) -> void:
	roster = r
	in_run = true
	run_seed = seed_value
	pick_status.clear()
	Sim.local_player_id = my_slot
	Sim.net_client = mode == Mode.CLIENT
	Sim.map_id = map_id if Sim.MAP_PATHS.has(map_id) else Sim.DEFAULT_MAP
	Sim.start_run(seed_value)
	if mode == Mode.HOST:
		for e in r:
			if e.slot != 0:
				_set_peer_timeout(e.peer, true)
	else:
		_set_peer_timeout(1, true)
	arena_state.clear()
	gate_states.clear()
	gate_late_me = false
	gate_late = []
	gate_count_end = 0
	gate_cap_end = 0
	# The start gate: the host freezes the sim until every machine reported in (see NetHost / StartGate). A client assumes it until the host says otherwise.
	var gated := mode == Mode.CLIENT or r.any(func(en): return en.slot != 0 and en.connected)
	Sim.drop_hold = mode == Mode.HOST and gated
	gate_phase = StartGate.Phase.WAIT if gated else StartGate.Phase.GO
	if load_delay > 0.0 and mode == Mode.CLIENT:
		await get_tree().create_timer(load_delay).timeout
	get_tree().change_scene_to_file(GAME_SCENE)

## This machine's start state (StartGate.St): LOADED once the arena is built, READY once it also warmed up. Only ever raised.
func report_arena_state(st: int) -> void:
	if mode == Mode.HOST:
		arena_state[0] = maxi(int(arena_state.get(0, 0)), st)
	elif mode == Mode.CLIENT and multiplayer.multiplayer_peer and in_run:
		c_arena_state.rpc_id(1, st)
		if st >= StartGate.St.READY:
			_set_peer_timeout(1, false)

## Client -> host: how far this machine is (StartGate.St). The host holds the run start until everyone is READY (or the cap).
@rpc("any_peer", "reliable")
func c_arena_state(st: int) -> void:
	if mode != Mode.HOST:
		return
	var e := _entry_for_peer(multiplayer.get_remote_sender_id())
	if not e.is_empty():
		arena_state[e.slot] = maxi(int(arena_state.get(e.slot, 0)), clampi(st, 0, 2))
		if st >= StartGate.St.READY:
			_set_peer_timeout(e.peer, false)
		print("NET start gate: slot %d is %s" % [e.slot, ["loading", "loaded", "ready"][clampi(st, 0, 2)]])

## Host -> clients: the start gate. `states` is indexed by slot (-1 = nobody there), `late` = slots released without being ready.
@rpc("authority", "reliable", "call_remote", 2)
func s_gate(phase: int, count_left: float, cap_left: float, states: Array, late: Array) -> void:
	var now := Time.get_ticks_msec()
	gate_phase = phase
	gate_count_end = now + int(count_left * 1000.0)
	gate_cap_end = now + int(cap_left * 1000.0)
	gate_states.clear()
	for i in states.size():
		if int(states[i]) >= 0:
			gate_states[i] = int(states[i])
	gate_late = late.duplicate()
	gate_late_me = late.has(my_slot)
	gate_changed.emit()

## Host: everyone back to the lobby (end screen PLAY AGAIN).
func back_to_lobby() -> void:
	if mode != Mode.HOST:
		return
	s_to_lobby.rpc()
	_to_lobby()

func _to_lobby() -> void:
	in_run = false
	pick_status.clear()
	_reset_sim_hooks()
	for e in roster:
		if e.slot != 0:
			e.ready = false
	roster = roster.filter(func(e): return e.connected)
	Sim.enter_idle()
	get_tree().change_scene_to_file(MENU_SCENE)
	if mode == Mode.HOST:
		_broadcast_roster.call_deferred()

# ---------------------------------------------------------------- RPC: lobby

@rpc("any_peer", "reliable")
func c_hello(wizard: String, auto_ready: bool, meta: Dictionary = {}, pname: String = "", skin: String = "") -> void:
	if mode != Mode.HOST:
		return
	var pid := multiplayer.get_remote_sender_id()
	if in_run or roster.size() >= MAX_PLAYERS:
		s_rejected.rpc_id(pid, "The game is full or already running")
		peer.disconnect_peer.call_deferred(pid)
		return
	var used := roster.map(func(e): return e.slot)
	var slot := 1
	while used.has(slot):
		slot += 1
	# Meta upgrades: the client's own ranks apply to its own wizard. The host only sanitizes them (known ids, 0..max).
	var base := PlayerName.clean(pname)
	if base == "":
		base = "Player %d" % (slot + 1)
	roster.append({"peer": pid, "slot": slot, "name": PlayerName.unique(base, roster.map(func(e): return e.name)), "wizard": wizard,
		"skin": SkinDefs.clean(wizard, skin), "ready": auto_ready, "connected": true, "meta": MetaDefs.sanitize(meta)})
	print("NET slot %d -> peer %d (%s)" % [slot, pid, wizard])
	_broadcast_roster()

@rpc("authority", "reliable")
func s_rejected(reason: String) -> void:
	drop_to_menu(reason)

@rpc("authority", "reliable")
func s_roster(r: Array) -> void:
	roster = r
	print("NET roster names: %s" % ", ".join(r.map(func(e): return str(e.name))))
	var me := multiplayer.get_unique_id()
	for e in roster:
		if e.peer == me:
			my_slot = e.slot
	lobby_changed.emit()

@rpc("authority", "reliable")
func s_map(id: String) -> void:
	map_id = id
	lobby_changed.emit()

@rpc("any_peer", "reliable")
func c_set_wizard(id: String, skin: String = "") -> void:
	var e := _entry_for_peer(multiplayer.get_remote_sender_id())
	if not e.is_empty() and WizardDef.has_id(id):
		e.wizard = id
		e["skin"] = SkinDefs.clean(id, skin)   # the skin travels with the pick; unknown ids are the default
		_broadcast_roster()

@rpc("any_peer", "reliable")
func c_set_name(n: String) -> void:
	if mode == Mode.HOST:
		_set_name_of(multiplayer.get_remote_sender_id(), n)

@rpc("any_peer", "reliable")
func c_set_ready(on: bool) -> void:
	var e := _entry_for_peer(multiplayer.get_remote_sender_id())
	if not e.is_empty():
		e.ready = on
		_broadcast_roster()

@rpc("authority", "reliable")
func s_start(seed_value: int, r: Array, p_map_id: String) -> void:
	map_id = p_map_id
	s_roster(r)
	_begin_run(seed_value, r)

@rpc("authority", "reliable")
func s_to_lobby() -> void:
	_to_lobby()

# ---------------------------------------------------------------- RPC: in run (handed to NetHost / NetClient)

## Snapshots: unreliable and ordered (a late one is useless), on their own channel.
@rpc("authority", "unreliable_ordered", "call_remote", 1)
func s_snap(data: PackedByteArray) -> void:
	if client_node:
		client_node.on_snapshot(data)

## Presentation events of one snapshot window, stamped with the host frame they belong to.
@rpc("authority", "reliable", "call_remote", 2)
func s_events(frame: int, data: PackedByteArray) -> void:
	if client_node:
		client_node.on_events(frame, data)

## One player's slow-changing state (spells, tomes, charges): sent when it changes.
@rpc("authority", "reliable", "call_remote", 2)
func s_detail(id: int, d: Dictionary) -> void:
	if client_node:
		client_node.on_detail(id, d)

## The stats overlay's numbers (hold Tab): team table + this client's own per-spell table, ~2 Hz. Losing one is fine.
@rpc("authority", "unreliable_ordered", "call_remote", 3)
func s_stats(data: PackedByteArray) -> void:
	if client_node:
		client_node.on_stats(data)

## This client's own pending pick (level-up cards, chest, shrine / augment), {} when none.
@rpc("authority", "reliable", "call_remote", 2)
func s_head(h: Dictionary) -> void:
	if client_node:
		client_node.on_head(h)

@rpc("authority", "reliable", "call_remote", 2)
func s_run_end(state: int, summary: Dictionary) -> void:
	if client_node:
		client_node.on_run_end(state, summary)

@rpc("any_peer", "unreliable_ordered", "call_remote", 3)
func c_input(data: PackedByteArray) -> void:
	if host_node:
		var e := _entry_for_peer(multiplayer.get_remote_sender_id())
		if not e.is_empty():
			host_node.on_input(e.slot, data)

## A pick answer (apply_card, reroll, skip, banish, close_chest, pick_card); the host fills in the sender's slot.
@rpc("any_peer", "reliable", "call_remote", 2)
func c_action(method: String, args: Array) -> void:
	if host_node:
		var e := _entry_for_peer(multiplayer.get_remote_sender_id())
		if not e.is_empty():
			host_node.on_action(e.slot, method, args)

@rpc("any_peer", "reliable", "call_remote", 2)
func c_highlight(idx: int) -> void:
	var e := _entry_for_peer(multiplayer.get_remote_sender_id())
	if not e.is_empty():
		Sim.pick_highlight[e.slot] = idx

## Round trip time to the host in ms (client) / the average over clients (host). Online: through the relay.
func rtt_ms() -> float:
	if peer == null:
		return 0.0
	if peer is RelayPeer:
		var rp := peer as RelayPeer
		if mode == Mode.CLIENT:
			return rp.rtt_ms
		var sum_r := 0.0
		for v in rp.client_rtt.values():
			sum_r += v
		return sum_r / rp.client_rtt.size() if not rp.client_rtt.is_empty() else 0.0
	var enet := peer as ENetMultiplayerPeer
	if mode == Mode.CLIENT:
		var p := enet.get_peer(1)
		return p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) if p else 0.0
	var sum := 0.0
	var n := 0
	for e in roster:
		if e.peer != 1 and e.connected:
			var p := enet.get_peer(e.peer)
			if p:
				sum += p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
				n += 1
	return sum / n if n > 0 else 0.0

## Lobby display only (read-only): the round trip time in ms between THIS machine and the player in `slot`, 0 = unknown / not
## a link we have. The host knows every client's; a client only knows the host's (slot 0).
func rtt_of_slot(slot: int) -> float:
	if peer == null or slot == my_slot:
		return 0.0
	if mode == Mode.CLIENT:
		return rtt_ms() if slot == 0 else 0.0
	var pid := peer_of_slot(slot)
	if pid <= 1:
		return 0.0
	if peer is RelayPeer:
		return float((peer as RelayPeer).client_rtt.get(pid, 0.0))
	var p := (peer as ENetMultiplayerPeer).get_peer(pid)
	return p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) if p else 0.0
