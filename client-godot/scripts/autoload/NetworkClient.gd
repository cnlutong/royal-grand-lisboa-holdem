extends Node

## Native WebSocketPeer client for Rust poker-server with:
## - Coroutine request/ack RPC (`await NetworkClient.request(type, payload)`)
## - Application-level ping/pong heartbeat (5s / 12s timeout)
## - Mobile pause/resume auto-reconnect with saved reconnectToken
## - Optional LAN UDP discovery (listens on port 41234 for self-hosted Rust servers)

signal signed_out
signal restoring_login(active: bool)
signal login_restored
signal room_restore_failed(reason: String)
signal connected_to_server
signal disconnected_from_server(reason: String)
signal room_state_received(snapshot: Dictionary)
signal lan_server_discovered(info: Dictionary)

const PING_INTERVAL_SEC := 5.0
const PONG_TIMEOUT_SEC := 12.0
const REQUEST_TIMEOUT_SEC := 8.0
const LAN_BEACON_PORT := 41234

var account: Dictionary = {}
var _token := ""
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
	if OS.is_debug_build():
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
	if url.strip_edges().is_empty() or (not OS.is_debug_build() and url != AppSettings.PUBLIC_SERVER):
		return
	_fail_all_pending("正在切换服务器")
	if _url != url.strip_edges() and not account.is_empty():
		_clear_account(false)
	_url = url.strip_edges()
	if account.is_empty():
		var path := _login_path()
		_token = FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""
		restoring_login.emit(not _token.is_empty())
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
	_reconnecting = false
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.close()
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

	if cur_state == WebSocketPeer.STATE_CONNECTING and Time.get_ticks_msec() - _last_rx_ms > 12000:
		_ws = WebSocketPeer.new()
		cur_state = WebSocketPeer.STATE_CLOSED
	if cur_state == WebSocketPeer.STATE_OPEN:
		if _state != WebSocketPeer.STATE_OPEN:
			_state = WebSocketPeer.STATE_OPEN
			_last_rx_ms = Time.get_ticks_msec()
			_ping_timer = 0.0
			_reconnect_delay = 1.0
			_restore_account()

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


func _login_path() -> String:
	return ProjectSettings.globalize_path("user://login-" + _url.sha256_text())


func _save_login() -> void:
	var path := _login_path()
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file:
		if OS.has_feature("macos") or OS.has_feature("linux"):
			FileAccess.set_unix_permissions(temp, 384) # 0600
		file.store_string(_token)
		file.close()
		if FileAccess.get_file_as_string(temp) == _token and DirAccess.rename_absolute(temp, path) == OK:
			return
		DirAccess.remove_absolute(temp)
	push_warning("无法保存登录状态")


func set_account(data: Dictionary) -> void:
	if data.has("token"):
		_token = str(data.token)
		_save_login()
	elif account.is_empty() or account.accountId != data.accountId:
		return
	account = data.duplicate()
	account.erase("token")
	var owner := AppSettings.server_url + "|" + str(account["accountId"])
	if owner != AppSettings.session_owner:
		AppSettings.clear_session()
	AppSettings.session_owner = owner
	AppSettings.player_name = str(account["playerName"])
	AppSettings.avatar_id = int(account["avatarId"])
	AppSettings.character_id = Characters.active_id(int(account["characterId"]))
	account["characterId"] = AppSettings.character_id
	AppSettings.save_settings()


func _clear_account(forget := true) -> void:
	if forget:
		for path in [_login_path(), _login_path() + ".tmp"]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
	restoring_login.emit(false)
	account.clear()
	_token = ""
	GameState.clear_room()
	signed_out.emit()


func logout() -> Dictionary:
	var socket := _ws
	_clear_account()
	var result := await request("auth:logout")
	if socket == _ws and not result.get("ok", false):
		_fail_all_pending("已退出本机")
		_open_socket()
		return {"ok": false, "error": "已退出本机，服务器未确认注销"}
	return result


func cancel_login_restore() -> void:
	if account.is_empty() and not _token.is_empty():
		_clear_account()
		_fail_all_pending("已取消自动登录")
		_open_socket()


func save_profile() -> Dictionary:
	var result := await request("auth:profile", {
		"playerName": AppSettings.player_name,
		"avatarId": AppSettings.avatar_id,
		"characterId": AppSettings.character_id,
	})
	if result.get("ok", false):
		set_account(result["data"])
	return result


func _restore_account() -> void:
	if not _token.is_empty():
		var socket := _ws
		var token := _token
		var res := await request("auth:resume", {"token": token})
		if socket != _ws or token != _token:
			return
		if res.get("ok", false):
			var cold_start := account.is_empty()
			set_account(res["data"])
			if cold_start:
				restoring_login.emit(false)
				login_restored.emit()
			else:
				await _try_auto_rejoin_if_needed()
		elif res.get("error", "") == "请重新登录":
			_clear_account()
		else:
			if is_ws_connected():
				_ws.close()
			return
	connected_to_server.emit()


func _try_auto_rejoin_if_needed() -> void:
	if GameState.room_code.is_empty():
		return
	if AppSettings.last_room_code != GameState.room_code or AppSettings.last_reconnect_token.is_empty():
		return
	# Silently restore room session after drop
	await _rejoin_async()


func _rejoin_async() -> void:
	var code := GameState.room_code
	var res := await request("room:reconnect", {
		"roomCode": AppSettings.last_room_code,
		"reconnectToken": AppSettings.last_reconnect_token,
	})
	if not is_ws_connected() or GameState.room_code != code:
		return
	if bool(res.get("ok", false)):
		var data: Dictionary = res["data"]
		GameState.set_session(code, str(data["playerId"]), str(data["reconnectToken"]), data["snapshot"])
	elif res.get("error", "") == "请求超时":
		_ws.close()
	else:
		GameState.clear_room()
		room_restore_failed.emit(str(res.get("error", "原牌桌已关闭")))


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
