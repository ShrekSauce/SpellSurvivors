class_name RelayPeer
extends MultiplayerPeerExtension
## A MultiplayerPeer over one WebSocket to the Cloudflare relay (relay/ in the repo, docs/ONLINE.md). SceneMultiplayer,
## RPCs, peer ids, transfer modes and channels work on top of it exactly as with ENet.
##
## The relay hands out peer ids (host = 1) and forwards binary frames; this class adds a 2-byte header:
##   out: [target u8 (0 = all clients, host only)][flags u8]      in: [source u8][flags u8]      then the packet.
##   flags: bit0 unreliable, bits2-3 channel, bit6 pong, bit7 ping (RTT probes, answered here, never reach the game).
## Everything rides one TCP stream, so "unreliable" is emulated by dropping stale packets:
##   - receiving: if several unreliable packets of one (source, channel) arrive in one poll, only the newest is kept;
##   - sending (host): while the socket's send buffer is backing up (a slow client), unreliable packets are skipped.
##
## Failure reasons land in `error_code` (relay codes: room_not_found, room_full, version_mismatch, bad_token,
## host_left, idle, expired, no_host; local: unreachable, connection_lost).

const HEADER := 2
const F_UNRELIABLE := 1
const F_PONG := 0x40
const F_PING := 0x80
const CONNECT_TIMEOUT_MS := 10000
const PING_EVERY_MS := 2000
const KEEPALIVE_EVERY_MS := 20000
## Above this many queued bytes the (host) socket skips unreliable packets (a snapshot is ~6 KB, 20 per second).
const BACKLOG_SKIP := 262144

var error_code := ""
## Round trip to the host (client) via the relay in ms; per client on the host (reported by the client).
var rtt_ms := 0.0
var client_rtt: Dictionary = {}     # host: peer id -> ms
var bytes_in := 0
var bytes_out := 0
var msgs_out := 0                   # binary frames sent: each counts toward the relay's request quota (20 per billed request)
var dropped_stale := 0              # received unreliable packets dropped in favour of a newer one
var skipped_backlog := 0            # sent unreliable packets skipped because the socket was backed up
var queued_peak := 0
var code := ""                      # the room code

var _ws := WebSocketPeer.new()
var _status := MultiplayerPeer.CONNECTION_DISCONNECTED
var _id := 0
var _server := false
var _url := ""
var _inbox: Array = []              # [source, channel, PackedByteArray]
var _peers: Dictionary = {}         # host: connected client ids
var _target := 0
var _mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _channel := 0
var _refuse := false
var _t_start := 0
var _t_ping := 0
var _t_keep := 0
var _opened := false

## Host: connect with the token POST /room returned.
func create_host(ws_base: String, p_code: String, token: String) -> int:
	_server = true
	code = p_code
	return _connect("%s/room/%s/ws?v=%d&role=host&token=%s" % [ws_base, p_code, RelayConfig.PROTOCOL, token.uri_encode()])

## Client: join a room by code.
func create_client(ws_base: String, p_code: String) -> int:
	_server = false
	code = p_code
	return _connect("%s/room/%s/ws?v=%d&role=client" % [ws_base, p_code, RelayConfig.PROTOCOL])

func _connect(url: String) -> int:
	_url = url
	_ws.inbound_buffer_size = 1 << 20
	_ws.outbound_buffer_size = 1 << 20
	_ws.max_queued_packets = 4096
	var err := _ws.connect_to_url(url)
	if err != OK:
		error_code = "unreachable"
		return err
	_status = MultiplayerPeer.CONNECTION_CONNECTING
	_t_start = Time.get_ticks_msec()
	_t_ping = _t_start
	_t_keep = _t_start
	return OK

## Human text for an error code ("" = none).
static func describe(c: String) -> String:
	match c:
		"": return ""
		"unreachable": return "Could not reach the online server. Check your internet connection."
		"room_not_found": return "Room not found. Check the code."
		"room_full": return "That room is full (4 players max)."
		"version_mismatch": return "Your game version does not match the server. Update the game."
		"host_left": return "The host left the game"
		"idle": return "The room closed after being idle for too long"
		"expired": return "The room expired"
		"no_host": return "The room closed because the host never connected"
		"bad_token", "host_exists": return "Could not open this room as host"
		"rate_limited": return "Disconnected: sending too much data"
		"frame_size": return "Disconnected: oversized packet"
		"connection_lost": return "Lost the connection to the online server"
	return "Online server error (%s)" % c

# ---------------------------------------------------------------- MultiplayerPeerExtension

func _poll() -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED and not _opened:
		if _url == "":
			return
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED and _status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	_ws.poll()
	state = _ws.get_ready_state()
	var now := Time.get_ticks_msec()
	match state:
		WebSocketPeer.STATE_CONNECTING:
			if now - _t_start > CONNECT_TIMEOUT_MS:
				_fail("unreachable")
		WebSocketPeer.STATE_OPEN:
			_opened = true
			_drain()
			if _status == MultiplayerPeer.CONNECTION_CONNECTED:
				if not _server and now - _t_ping >= PING_EVERY_MS:
					_t_ping = now
					_send_ping()
				elif now - _t_keep >= KEEPALIVE_EVERY_MS:
					_t_keep = now
					_ws.send_text("ping")   # answered by the relay runtime without waking the room
			queued_peak = maxi(queued_peak, _ws.get_current_outbound_buffered_amount())
		WebSocketPeer.STATE_CLOSED:
			_drain()   # a final error / closed message may still be queued
			if error_code == "" and _ws.get_close_code() >= 4000 and _ws.get_close_reason() != "":
				error_code = _ws.get_close_reason()   # the relay puts its reason code in the close frame (the text frame can be lost)
			if error_code == "":
				error_code = "connection_lost" if _opened else "unreachable"
			_finish()

func _drain() -> void:
	var latest := {}   # "source:channel" -> index into fresh (unreliable: newest wins)
	var fresh: Array = []
	while _ws.get_available_packet_count() > 0:
		var pkt := _ws.get_packet()
		if _ws.was_string_packet():
			_on_control(pkt.get_string_from_utf8())
			continue
		if pkt.size() < HEADER:
			continue
		bytes_in += pkt.size()
		var src := pkt[0]
		var flags := pkt[1]
		if _server and not _peers.has(src) and not (pkt[1] & (F_PING | F_PONG)):
			continue   # a peer we dropped (or never saw join): ENet would not deliver it either
		if flags & F_PING:
			_answer_ping(src, pkt)
			continue
		if flags & F_PONG:
			_on_pong(pkt)
			continue
		var ch := (flags >> 2) & 3
		var entry := [src, ch, pkt.slice(HEADER)]
		if flags & F_UNRELIABLE:
			var key := src * 4 + ch
			if latest.has(key):
				fresh[latest[key]] = null
				dropped_stale += 1
			latest[key] = fresh.size()
		fresh.append(entry)
	for e in fresh:
		if e != null:
			_inbox.append(e)

func _on_control(text: String) -> void:
	if text == "pong":
		return
	var m = JSON.parse_string(text)
	if typeof(m) != TYPE_DICTIONARY:
		return
	match str(m.get("t", "")):
		"welcome":
			_id = int(m.get("id", 0))
			code = str(m.get("code", code))
			_status = MultiplayerPeer.CONNECTION_CONNECTED
			if _server:
				_t_keep = Time.get_ticks_msec()
			else:
				peer_connected.emit(1)
		"join":
			var pid := int(m.get("id", 0))
			if _server and pid > 1:
				_peers[pid] = true
				if _refuse:
					return
				peer_connected.emit(pid)
		"leave":
			var pid := int(m.get("id", 0))
			if _peers.has(pid):
				_peers.erase(pid)
				client_rtt.erase(pid)
				peer_disconnected.emit(pid)
		"error":
			error_code = str(m.get("code", "error"))
		"closed":
			error_code = str(m.get("reason", "closed"))

func _send_ping() -> void:
	var b := StreamPeerBuffer.new()
	b.put_u8(1)
	b.put_u8(F_PING)
	b.put_u32(Time.get_ticks_msec())
	b.put_u16(clampi(roundi(rtt_ms), 0, 65535))
	_send_raw(b.data_array)

func _answer_ping(src: int, pkt: PackedByteArray) -> void:
	if _server and pkt.size() >= HEADER + 6:
		var r := PackedByteArray([src, F_PONG])
		r.append_array(pkt.slice(HEADER, HEADER + 4))
		_send_raw(r)
		var b := StreamPeerBuffer.new()
		b.data_array = pkt.slice(HEADER + 4, HEADER + 6)
		client_rtt[src] = float(b.get_u16())

func _on_pong(pkt: PackedByteArray) -> void:
	if pkt.size() < HEADER + 4:
		return
	var b := StreamPeerBuffer.new()
	b.data_array = pkt.slice(HEADER, HEADER + 4)
	var sent := b.get_u32()
	var now := Time.get_ticks_msec()
	var sample := float((now - sent) & 0x7fffffff)
	rtt_ms = sample if rtt_ms <= 0.0 else lerpf(rtt_ms, sample, 0.3)

func _fail(c: String) -> void:
	error_code = c
	_ws.close()
	_finish()

## The socket is gone: report it the way ENet would.
func _finish() -> void:
	var was := _status
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	if was == MultiplayerPeer.CONNECTION_CONNECTED:
		if _server:
			for pid in _peers.keys():
				peer_disconnected.emit(pid)
			_peers.clear()
		else:
			peer_disconnected.emit(1)
	_url = ""

func _send_raw(frame: PackedByteArray) -> int:
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return ERR_UNAVAILABLE
	bytes_out += frame.size()
	msgs_out += 1
	return _ws.send(frame, WebSocketPeer.WRITE_MODE_BINARY)

func _put_packet_script(p_buffer: PackedByteArray) -> Error:
	if _status != MultiplayerPeer.CONNECTION_CONNECTED:
		return ERR_UNAVAILABLE
	var unreliable := _mode != MultiplayerPeer.TRANSFER_MODE_RELIABLE
	var flags := ((_channel & 3) << 2) | (F_UNRELIABLE if unreliable else 0)
	if unreliable and _ws.get_current_outbound_buffered_amount() > BACKLOG_SKIP:
		skipped_backlog += 1
		return OK   # drop the stale packet, do not queue it
	if _server and _target < 0:
		for pid in _peers:
			if pid != -_target:
				_put_to(pid, flags, p_buffer)
		return OK
	_put_to(_target if _server else 1, flags, p_buffer)
	return OK

func _put_to(target: int, flags: int, p_buffer: PackedByteArray) -> void:
	if target == 1 and _server:
		return
	var frame := PackedByteArray([clampi(target, 0, 255), flags])
	frame.append_array(p_buffer)
	_send_raw(frame)

func _get_packet_script() -> PackedByteArray:
	if _inbox.is_empty():
		return PackedByteArray()
	var e: Array = _inbox.pop_front()
	_last_src = e[0]
	_last_channel = e[1]
	return e[2]

var _last_src := 0
var _last_channel := 0

func _get_available_packet_count() -> int:
	return _inbox.size()

func _get_max_packet_size() -> int:
	return 60000

func _get_packet_peer() -> int:
	return _inbox[0][0] if not _inbox.is_empty() else _last_src

func _get_packet_channel() -> int:
	return _inbox[0][1] if not _inbox.is_empty() else _last_channel

func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return MultiplayerPeer.TRANSFER_MODE_RELIABLE

func _set_transfer_channel(p_channel: int) -> void:
	_channel = p_channel

func _get_transfer_channel() -> int:
	return _channel

func _set_transfer_mode(p_mode: MultiplayerPeer.TransferMode) -> void:
	_mode = p_mode

func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode

func _set_target_peer(p_peer: int) -> void:
	_target = p_peer

func _is_server() -> bool:
	return _server

func _close() -> void:
	if _ws.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		_ws.close(1000, "bye")
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	_inbox.clear()
	_url = ""

func _disconnect_peer(p_peer: int, _force: bool) -> void:
	# The relay has no kick; the host just forgets the peer (a rejected client leaves on its own after s_rejected).
	if _peers.has(p_peer):
		_peers.erase(p_peer)
		peer_disconnected.emit(p_peer)

func _get_unique_id() -> int:
	return _id

func _set_refuse_new_connections(p_enable: bool) -> void:
	_refuse = p_enable

func _is_refusing_new_connections() -> bool:
	return _refuse

func _is_server_relay_supported() -> bool:
	return false

func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _status

## Flush and close, giving the close frame a moment to leave (used before the app drops the peer).
func shutdown() -> void:
	_close()
