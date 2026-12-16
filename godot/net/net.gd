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

signal lobby_changed
## The session ended (left, host gone, connection failed); `reason` is shown on the menu.
signal session_ended(reason: String)

enum Mode { OFFLINE, HOST, CLIENT }

const DEFAULT_PORT := 24680
const MAX_PLAYERS := 4
const GAME_SCENE := "res://scenes/main.tscn"
const MENU_SCENE := "res://scenes/ui/menu/main_menu.tscn"
## Per-slot identity colours: ring, nameplate, HUD chip.
const SLOT_COLORS := [Color("#ffd23f"), Color("#53ecff"), Color("#ff7a9c"), Color("#8fd16a")]

var mode := Mode.OFFLINE
var peer: ENetMultiplayerPeer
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
# dev
var autostart := 0
var netbot := false
var netstats := false
var join_target := ""
var host_flag := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--host":
			host_flag = true
		elif a.begins_with("--join="):
			join_target = a.substr(7)
		elif a.begins_with("--autostart="):
			autostart = int(a.substr(12))
		elif a == "--netbot":
			netbot = true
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
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		peer = null
		return "Could not open port %d (error %d)" % [port, err]
	peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	(multiplayer as SceneMultiplayer).server_relay = false   # clients only ever talk to the host
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	my_slot = 0
	map_id = GameSettings.map
	roster = [{"peer": 1, "slot": 0, "name": "Player 1", "wizard": GameSettings.wizard, "ready": true, "connected": true}]
	print("NET hosting on port %d  code %s  ip %s" % [port, join_code(), JoinCode.local_ip()])
	lobby_changed.emit()
	return ""

## Joins a host by code or address. Returns an error string ("" = connecting).
func join(text: String) -> String:
	leave(false)
	var target := JoinCode.parse(text, DEFAULT_PORT)
	if target.is_empty():
		return "Enter a join code or an IP address"
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(target[0], target[1])
	if err != OK:
		peer = null
		return "Could not connect (error %d)" % err
	peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	(multiplayer as SceneMultiplayer).server_relay = false   # clients only ever talk to the host
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	roster = []
	print("NET joining %s:%d" % [target[0], target[1]])
	lobby_changed.emit()
	return ""

func join_code() -> String:
	return JoinCode.encode(JoinCode.local_ip(), port)

## Leaves the session (closes the peer). `notify` emits session_ended with last_message.
func leave(notify := true) -> void:
	if peer:
		peer.close()
	peer = null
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
	last_message = message
	var was_in_run := in_run
	leave(true)
	if was_in_run or get_tree().current_scene == null or get_tree().current_scene.scene_file_path != MENU_SCENE:
		Sim.enter_idle()
		get_tree().change_scene_to_file(MENU_SCENE)

func _on_peer_connected(pid: int) -> void:
	if mode == Mode.HOST:
		print("NET peer %d connected" % pid)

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
	c_hello.rpc_id(1, GameSettings.wizard, netbot)

func _on_connection_failed() -> void:
	drop_to_menu("Could not reach the host")

func _on_server_disconnected() -> void:
	drop_to_menu("The host left the game")

# ---------------------------------------------------------------- lobby

func _broadcast_roster() -> void:
	if mode != Mode.HOST:
		return
	roster.sort_custom(func(a, b): return a.slot < b.slot)
	s_roster.rpc(roster)
	s_map.rpc(map_id)
	lobby_changed.emit()
	_check_autostart()

func set_wizard(id: String) -> void:
	GameSettings.set_wizard(id)
	if mode == Mode.HOST:
		roster[0].wizard = id
		_broadcast_roster()
	elif mode == Mode.CLIENT:
		c_set_wizard.rpc_id(1, id)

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
	get_tree().change_scene_to_file(GAME_SCENE)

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
func c_hello(wizard: String, auto_ready: bool) -> void:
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
	roster.append({"peer": pid, "slot": slot, "name": "Player %d" % (slot + 1), "wizard": wizard,
		"ready": auto_ready, "connected": true})
	print("NET slot %d -> peer %d (%s)" % [slot, pid, wizard])
	_broadcast_roster()

@rpc("authority", "reliable")
func s_rejected(reason: String) -> void:
	drop_to_menu(reason)

@rpc("authority", "reliable")
func s_roster(r: Array) -> void:
	roster = r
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
func c_set_wizard(id: String) -> void:
	var e := _entry_for_peer(multiplayer.get_remote_sender_id())
	if not e.is_empty() and WizardDef.has_id(id):
		e.wizard = id
		_broadcast_roster()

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

## Round trip time to the host in ms (client) / the average over clients (host).
func rtt_ms() -> float:
	if peer == null:
		return 0.0
	if mode == Mode.CLIENT:
		var p := peer.get_peer(1)
		return p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) if p else 0.0
	var sum := 0.0
	var n := 0
	for e in roster:
		if e.peer != 1 and e.connected:
			var p := peer.get_peer(e.peer)
			if p:
				sum += p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
				n += 1
	return sum / n if n > 0 else 0.0
