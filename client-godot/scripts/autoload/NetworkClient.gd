extends Node

## Native WebSocketPeer client for Rust poker-server with:
## - Coroutine request/ack RPC (`await NetworkClient.request(type, payload)`)
## - Application-level ping/pong heartbeat (5s / 12s timeout)
## - Mobile pause/resume auto-reconnect with saved reconnectToken
## - Optional LAN UDP discovery (listens on port 41234 for self-hosted Rust servers)

signal connected_to_server
signal disconnected_from_server(reason: String)
signal room_state_received(snapshot: Dictionary)
signal lan_server_discovered(info: Dictionary)

const PING_INTERVAL_SEC := 5.0
const PONG_TIMEOUT_SEC := 12.0
const REQUEST_TIMEOUT_SEC := 8.0
const LAN_BEACON_PORT := 41234

var _ws := WebSocketPeer.new()
var _state := WebSocketPeer.STATE_CLOSED
var _url: String = ""
var _req_seq: int = 0
var _pending: Dictionary = {} # req_id -> { "done": bool, "result": Dictionary, "sent_at": int }
var _ping_timer: float = 0.0
var _last_rx_ms: int = 0
var _reconnecting: bool = false
var _reconnect_delay: float = 1.0
var _reconnect_countdown: float = 0.0
var _want_connected: bool = false

var _udp := PacketPeerUDP.new()
var _lan_listening: bool = false
var discovered_lan_servers: Dictionary = {} # url -> { name, url, last_seen_ms }


func _ready() -> void:
	set_process(true)
	start_lan_discovery()


func _notification(what: int) -> void:
	# Handle Android / iOS foreground resume cleanly
	if what == NOTIFICATION_APPLICATION_RESUMED:
		if _want_connected and not is_ws_connected():
			_reconnect_countdown = 0.2
			_reconnecting = true


func is_ws_connected() -> bool:
	return _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func connect_to(url: String) -> void:
	_url = url.strip_edges()
	if _url.is_empty():
		return
	AppSettings.server_url = _url
	AppSettings.save_settings()

	_want_connected = true
	_reconnecting = false
	_reconnect_delay = 1.0
	_open_socket()


func disconnect_from_server() -> void:
	_want_connected = false
	_reconnecting = false
	_fail_all_pending("已主动断开连接")
	if _ws.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		_ws.close()
	_state = WebSocketPeer.STATE_CLOSED


func _open_socket() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 512 * 1024
	_ws.outbound_buffer_size = 256 * 1024
	var err := _ws.connect_to_url(_url)
	if err != OK:
		_schedule_reconnect("无法建立连接 (%d)" % err)
		return
	_state = WebSocketPeer.STATE_CONNECTING
	_last_rx_ms = Time.get_ticks_msec()
	_ping_timer = 0.0


func _process(delta: float) -> void:
	_poll_lan_udp()

	if _reconnecting and _want_connected:
		_reconnect_countdown -= delta
		if _reconnect_countdown <= 0.0:
			_reconnecting = false
			_open_socket()
		return

	if _state == WebSocketPeer.STATE_CLOSED:
		return

	_ws.poll()
	var cur_state := _ws.get_ready_state()

	if cur_state == WebSocketPeer.STATE_OPEN:
		if _state != WebSocketPeer.STATE_OPEN:
			_state = WebSocketPeer.STATE_OPEN
			_last_rx_ms = Time.get_ticks_msec()
			_ping_timer = 0.0
			_reconnect_delay = 1.0
			connected_to_server.emit()
			_try_auto_rejoin_if_needed()

		while _ws.get_available_packet_count() > 0:
			var pkt := _ws.get_packet()
			if _ws.was_string_packet():
				_handle_text_message(pkt.get_string_from_utf8())

		_ping_timer += delta
		if _ping_timer >= PING_INTERVAL_SEC:
			_ping_timer = 0.0
			_send_raw({"type": "ping", "ts": Time.get_ticks_msec()})

		if Time.get_ticks_msec() - _last_rx_ms > int(PONG_TIMEOUT_SEC * 1000.0):
			_ws.close()
			_state = WebSocketPeer.STATE_CLOSED
			_fail_all_pending("服务器心跳超时")
			disconnected_from_server.emit("心跳超时，正在重连...")
			_schedule_reconnect("心跳超时")
			return

		_check_request_timeouts()

	elif cur_state == WebSocketPeer.STATE_CLOSED:
		var was_open := (_state == WebSocketPeer.STATE_OPEN)
		_state = WebSocketPeer.STATE_CLOSED
		_fail_all_pending("连接已断开")
		disconnected_from_server.emit("连接断开" if was_open else "无法连接到服务器")
		if _want_connected:
			_schedule_reconnect("连接中断")


func _schedule_reconnect(_reason: String) -> void:
	if not _want_connected:
		return
	_reconnecting = true
	_reconnect_countdown = _reconnect_delay
	_reconnect_delay = minf(_reconnect_delay * 1.6, 8.0)


func _try_auto_rejoin_if_needed() -> void:
	if GameState.room_code.is_empty():
		return
	if AppSettings.last_room_code != GameState.room_code or AppSettings.last_reconnect_token.is_empty():
		return
	# Silently restore room session after drop
	_rejoin_async()


func _rejoin_async() -> void:
	var res := await request("room:reconnect", {
		"roomCode": AppSettings.last_room_code,
		"reconnectToken": AppSettings.last_reconnect_token,
	})
	if bool(res.get("ok", false)):
		var data: Dictionary = res.get("data", {})
		var snap: Dictionary = data.get("snapshot", {})
		if not snap.is_empty():
			room_state_received.emit(snap)


func _send_raw(dict: Dictionary) -> Error:
	if not is_ws_connected():
		return ERR_CONNECTION_ERROR
	return _ws.send_text(JSON.stringify(dict))


func request(msg_type: String, payload: Dictionary = {}) -> Dictionary:
	if not is_ws_connected():
		return {"ok": false, "error": "尚未连接到服务器"}

	_req_seq += 1
	var req_id := _req_seq
	var entry := {
		"done": false,
		"result": {},
		"sent_at": Time.get_ticks_msec(),
	}
	_pending[req_id] = entry

	var err := _send_raw({
		"reqId": req_id,
		"type": msg_type,
		"payload": payload,
	})
	if err != OK:
		_pending.erase(req_id)
		return {"ok": false, "error": "发送消息失败"}

	while not bool(entry["done"]):
		await get_tree().process_frame

	return entry["result"]


func _handle_text_message(txt: String) -> void:
	_last_rx_ms = Time.get_ticks_msec()
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return
	var msg: Dictionary = parsed

	if msg.has("reqId"):
		var rid := int(msg["reqId"])
		if _pending.has(rid):
			var entry: Dictionary = _pending[rid]
			_pending.erase(rid)
			entry["result"] = msg
			entry["done"] = true
		return

	var t := str(msg.get("type", ""))
	if t == "pong":
		return
	if t == "room:state":
		var snap: Variant = msg.get("payload", {})
		if snap is Dictionary:
			room_state_received.emit(snap)


func _check_request_timeouts() -> void:
	var now := Time.get_ticks_msec()
	var expired: Array[int] = []
	for rid in _pending.keys():
		var entry: Dictionary = _pending[rid]
		if now - int(entry["sent_at"]) > int(REQUEST_TIMEOUT_SEC * 1000.0):
			expired.append(int(rid))
	for rid in expired:
		var entry: Dictionary = _pending[rid]
		_pending.erase(rid)
		entry["result"] = {"ok": false, "error": "请求超时"}
		entry["done"] = true


func _fail_all_pending(reason: String) -> void:
	for rid in _pending.keys():
		var entry: Dictionary = _pending[rid]
		entry["result"] = {"ok": false, "error": reason}
		entry["done"] = true
	_pending.clear()


func start_lan_discovery() -> void:
	if _lan_listening:
		return
	if _udp.bind(LAN_BEACON_PORT) == OK:
		_lan_listening = true


func _poll_lan_udp() -> void:
	if not _lan_listening:
		return
	while _udp.get_available_packet_count() > 0:
		var pkt := _udp.get_packet()
		var sender_ip := _udp.get_packet_ip()
		var parsed: Variant = JSON.parse_string(pkt.get_string_from_utf8())
		if parsed is Dictionary and str(parsed.get("service", "")) == "royal-grand-lisboa-holdem":
			var port := int(parsed.get("port", 3000))
			var ws_path := str(parsed.get("wsPath", "/ws"))
			var url := "ws://%s:%d%s" % [sender_ip, port, ws_path]
			var info := {
				"name": str(parsed.get("name", "局域网牌桌")),
				"url": url,
				"ip": sender_ip,
				"port": port,
				"last_seen_ms": Time.get_ticks_msec(),
			}
			discovered_lan_servers[url] = info
			lan_server_discovered.emit(info)
