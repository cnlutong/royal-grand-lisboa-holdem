extends Node

## Native WebSocketPeer client for Rust poker-server with:
## - Coroutine request/ack RPC (`await NetworkClient.request(type, payload)`)
## - Application-level ping/pong heartbeat (5s / 12s timeout)
## - Mobile pause/resume auto-reconnect with saved reconnectToken
## - Optional LAN UDP discovery (listens on port 41234 for self-hosted Rust servers)

signal socket_closing
signal link_changed
signal capabilities_changed

const FEATURES := ["fastPaceV1", "characterStyleV1"]
var room_recovering := false
var slow_network := false
var _slow_samples := 0
var _good_samples := 0
var _pings: Array[int] = []
var _show_recovered_entry := false
var _capabilities: Array = []
var _list_revision := 0
var _connection_id := 0
signal signed_out
signal restoring_login(active: bool)
signal login_restored
signal room_entry_recovered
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
var _restoring := false
var _pending_entry := ""
var _enter_request := 0
var _enter_snapshot: Dictionary = {}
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


func supports(feature: String) -> bool:
	return feature in _capabilities


func connection_id() -> int:
	return _connection_id


func _learn_features(data: Dictionary) -> void:
	var offered: Variant = data.get("capabilities")
	var known := FEATURES.filter(func(item): return offered is Array and offered.has(item))
	if known != _capabilities:
		_capabilities = known
		capabilities_changed.emit()


func _invalidate_link() -> void:
	_connection_id += 1
	_list_revision += 1
	_learn_features({})
	_pings.clear()
	_good_samples = 0
	_slow_samples = 0
	slow_network = false
	room_recovering = not GameState.room_code.is_empty()
	GameState.preview_entry(false)
	link_changed.emit()


func confirm_room() -> void:
	if room_recovering:
		room_recovering = false
		link_changed.emit()


func _record_rtt(ms: int) -> void:
	if ms < 0: return
	_slow_samples = _slow_samples + 1 if ms >= 350 else 0
	_good_samples = _good_samples + 1 if ms < 250 else 0
	if (_slow_samples >= 2 and not slow_network) or (_good_samples >= 2 and slow_network):
		slow_network = not slow_network
		link_changed.emit()


func _notification(what: int) -> void:
	# Handle Android / iOS foreground resume cleanly
	if what == NOTIFICATION_APPLICATION_RESUMED:
		if _want_connected and not is_ws_connected():
			_reconnect_countdown = 0.2
			_reconnecting = true


func is_ws_connected() -> bool:
	return _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func table_input_blocked() -> bool:
	# A close can occur during input dispatch, before the next socket poll.
	return room_recovering or (_state == WebSocketPeer.STATE_OPEN and not is_ws_connected())


func connect_to(url: String) -> void:
	if url.strip_edges().is_empty() or (not OS.is_debug_build() and url != AppSettings.PUBLIC_SERVER):
		return
	_fail_all_pending("正在切换服务器")
	if _url != url.strip_edges() and not account.is_empty():
		_clear_account(false)
	_url = url.strip_edges()
	if account.is_empty():
		_token = _read_login(_url)
		restoring_login.emit(not _token.is_empty())
	AppSettings.server_url = _url
	AppSettings.save_settings()

	_want_connected = true
	_reconnecting = false
	_reconnect_delay = 1.0
	_open_socket()


func disconnect_from_server() -> void:
	_invalidate_link()
	socket_closing.emit()
	_want_connected = false
	_reconnecting = false
	_fail_all_pending("已主动断开连接")
	if _ws.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		_ws.close()
	_state = WebSocketPeer.STATE_CLOSED


func _open_socket() -> void:
	_invalidate_link()
	socket_closing.emit()
	_restoring = false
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
		if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSING:
			_ws.poll()
		_reconnect_countdown -= delta
		if _reconnect_countdown <= 0.0:
			_reconnecting = false
			_open_socket()
		return

	if _state == WebSocketPeer.STATE_CLOSED:
		return

	_ws.poll()
	var cur_state := _ws.get_ready_state()

	if cur_state in [WebSocketPeer.STATE_CONNECTING,WebSocketPeer.STATE_CLOSING] and Time.get_ticks_msec() - _last_rx_ms > 12000:
		_ws = WebSocketPeer.new()
		cur_state = WebSocketPeer.STATE_CLOSED
	if cur_state == WebSocketPeer.STATE_OPEN:
		if _state != WebSocketPeer.STATE_OPEN:
			_state = WebSocketPeer.STATE_OPEN
			_last_rx_ms = Time.get_ticks_msec()
			_ping_timer = 0.0
			_restore_account()

		while _ws.get_available_packet_count() > 0:
			var pkt := _ws.get_packet()
			if _ws.was_string_packet():
				_handle_text_message(pkt.get_string_from_utf8())

		_ping_timer += delta
		if _ping_timer >= PING_INTERVAL_SEC:
			_ping_timer = 0.0
			var ts := Time.get_ticks_msec()
			_pings.append(ts)
			if _pings.size() > 3: _pings.pop_front()
			var ping := {"type":"ping", "ts":ts}
			if not _restoring and not GameState.room_code.is_empty() and GameState.snapshot.has("stateVersion"):
				ping["payload"] = {"stateVersion":int(GameState.snapshot.stateVersion)}
			_send_raw(ping)

		if Time.get_ticks_msec() - _last_rx_ms > int(PONG_TIMEOUT_SEC * 1000.0):
			_ws.close()
			_state = WebSocketPeer.STATE_CLOSED
			_fail_all_pending("服务器心跳超时")
			_invalidate_link()
			disconnected_from_server.emit("心跳超时，正在重连...")
			_schedule_reconnect("心跳超时")
			return

		_check_request_timeouts()

	elif cur_state in [WebSocketPeer.STATE_CLOSING, WebSocketPeer.STATE_CLOSED]:
		# No new action can be sent once the close handshake starts. Suspend
		# now and finish polling the old peer during the reconnect backoff.
		var was_open := (_state == WebSocketPeer.STATE_OPEN)
		_state = WebSocketPeer.STATE_CLOSED
		_fail_all_pending("连接已断开")
		_invalidate_link()
		disconnected_from_server.emit("连接断开" if was_open else "无法连接到服务器")
		if _want_connected:
			_schedule_reconnect("连接中断")


func _schedule_reconnect(_reason: String) -> void:
	if not _want_connected:
		return
	_reconnecting = true
	_reconnect_countdown = _reconnect_delay
	_reconnect_delay = minf(_reconnect_delay * 1.6, 8.0)


func _login_path(url := _url) -> String:
	return ProjectSettings.globalize_path("user://login-" + url.sha256_text())


func _read_login(url: String) -> String:
	var path := _login_path(url)
	return FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""


func has_saved_login() -> bool:
	var url := AppSettings.server_url.strip_edges()
	return not url.is_empty() and not _read_login(url).is_empty()


func _write_login(path: String, value: String) -> bool:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file:
		if OS.has_feature("macos") or OS.has_feature("linux"):
			FileAccess.set_unix_permissions(temp, 384) # 0600
		file.store_string(value)
		file.close()
		if FileAccess.get_file_as_string(temp) == value and DirAccess.rename_absolute(temp, path) == OK:
			return true
		DirAccess.remove_absolute(temp)
	push_warning("无法保存登录状态")
	return false


func set_account(data: Dictionary) -> void:
	var signed_in: bool = account.is_empty() or account.get("accountId") != data.get("accountId")
	if data.has("token"):
		_token = str(data.token)
		if _write_login(_login_path(), _token) and FileAccess.file_exists(_login_path()+".pending"):
			DirAccess.remove_absolute(_login_path()+".pending")
	elif account.is_empty() or account.accountId != data.accountId:
		return
	account = data.duplicate()
	account.erase("token")
	if signed_in:
		_probe_room_features.call_deferred()
	var owner := AppSettings.server_url + "|" + str(account["accountId"])
	if owner != AppSettings.session_owner:
		AppSettings.clear_session()
	AppSettings.session_owner = owner
	AppSettings.player_name = str(account["playerName"])
	AppSettings.avatar_id = AvatarBadge.normalize(account["avatarId"])
	AppSettings.character_id = Characters.active_id(int(account["characterId"]))
	account["characterId"] = AppSettings.character_id
	AppSettings.save_settings()


func _probe_room_features() -> void:
	if not account.is_empty() and is_ws_connected() and not _restoring:
		await request("room:list")


func _clear_account(forget := true) -> void:
	_invalidate_link()
	_pending_entry = ""
	_show_recovered_entry = false
	_restoring = false
	if forget:
		for path in [_login_path(), _login_path() + ".tmp", _login_path()+".pending", _login_path()+".pending.tmp"]:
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


func can_request_voice() -> bool:
	return is_ws_connected() and not _restoring and not room_recovering


func is_restoring_login() -> bool:
	return account.is_empty() and not _token.is_empty()


func cancel_login_restore() -> void:
	if is_restoring_login():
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
		_restoring = true
		var res := await _resume_login(socket, token)
		if socket != _ws or _token.is_empty():
			return
		if res.get("ok", false):
			var cold_start := account.is_empty()
			set_account(res["data"])
			if cold_start:
				_restoring = false
				restoring_login.emit(false)
				login_restored.emit()
			else:
				await _try_auto_rejoin_if_needed()
				_probe_room_features.call_deferred()
		elif res.get("error", "") == "请重新登录":
			_clear_account()
		else:
			if is_ws_connected():
				_ws.close()
			return
	if not is_ws_connected():
		return
	_restoring = false
	_reconnect_delay = 1.0
	connected_to_server.emit()


func _resume_login(socket: WebSocketPeer, token: String) -> Dictionary:
	# Keep both possible credentials until the server confirms the rotation.
	var path := _login_path()
	var pending := path + ".pending"
	var current := token
	var prep := await request("auth:prepareResume", {"token":current})
	if socket != _ws or token != _token:
		return {}
	if prep.get("error","") == "请重新登录" and FileAccess.file_exists(pending):
		current = FileAccess.get_file_as_string(pending).strip_edges()
		prep = await request("auth:prepareResume", {"token":current})
		if socket != _ws or token != _token:
			return {}
		if prep.get("ok",false):
			if not _write_login(path,current):
				return {"ok":false,"error":"无法保存登录状态"}
			_token = current
	if prep.get("ok",false):
		if not _write_login(pending,str(prep.data.nextToken)):
			return {"ok":false,"error":"无法保存登录状态"}
	elif prep.get("error","") != "请先登录":
		return prep
	return await request("auth:resume", {"token":current})


func _try_auto_rejoin_if_needed() -> void:
	if not _pending_entry.is_empty() and GameState.room_code.is_empty():
		var socket := _ws
		var recovery := await request("room:recoverEntry",{"entryKey":_pending_entry})
		if socket != _ws or not is_ws_connected():
			return
		if recovery.get("ok",false):
			var data: Dictionary = recovery.data
			_pending_entry = ""
			GameState.set_session(data.roomCode,data.playerId,data.reconnectToken,data.snapshot)
			room_entry_recovered.emit()
		elif recovery.get("error","") in ["请求超时","发送消息失败"]:
			_ws.close()
		else:
			_pending_entry = ""
			room_restore_failed.emit("未能恢复入桌，请重新选择房间")
		return
	if GameState.room_code.is_empty():
		return
	if AppSettings.last_room_code != GameState.room_code or AppSettings.last_reconnect_token.is_empty():
		return
	# Silently restore room session after drop
	await _rejoin_async()


func _rejoin_async() -> void:
	var socket := _ws
	var code := GameState.room_code
	var res := await request("room:reconnect", {
		"roomCode": AppSettings.last_room_code,
		"reconnectToken": AppSettings.last_reconnect_token,
	})
	if socket != _ws or not is_ws_connected() or GameState.room_code != code:
		return
	if bool(res.get("ok", false)):
		var data: Dictionary = res["data"]
		GameState.set_session(code, str(data["playerId"]), str(data["reconnectToken"]), data["snapshot"])
		if _show_recovered_entry:
			_show_recovered_entry = false
			room_entry_recovered.emit()
	elif res.get("error", "") not in ["房间不存在","房间号不存在或已关闭","重连凭证已失效","房间已关闭"]:
		_ws.close()
	else:
		_show_recovered_entry = false
		GameState.clear_room()
		room_restore_failed.emit(str(res.get("error", "原牌桌已关闭")))


func _send_raw(dict: Dictionary) -> Error:
	if not is_ws_connected():
		return ERR_CONNECTION_ERROR
	return _ws.send_text(JSON.stringify(dict))


func request(msg_type: String, payload: Dictionary = {}) -> Dictionary:
	if not is_ws_connected():
		return {"ok": false, "error": "尚未连接到服务器"}

	if _restoring and msg_type not in ["auth:prepareResume","auth:resume","room:reconnect","room:recoverEntry"]:
		return {"ok":false,"error":"正在恢复连接，请稍候"}
	var socket := _ws
	var connection := _connection_id
	var session := GameState.session_id
	var submitted := GameState.turn_key(GameState.snapshot) if msg_type == "game:action" else ""
	var entering := msg_type in ["room:create","room:join","room:reconnect","room:recoverEntry"]
	if entering and _enter_request != 0:
		return {"ok":false,"error":"正在进入牌桌，请稍候"}
	if msg_type in ["game:action","room:buyChips"] and room_recovering:
		return {"ok":false,"error":"正在重连，牌局仍在继续"}
	var new_entry := msg_type in ["room:create","room:join"]
	if new_entry and not _pending_entry.is_empty():
		return {"ok":false,"error":"正在确认上一次入桌"}
	if msg_type == "room:create":
		if payload.get("config",{}).get("paceMode") == "fast" and not supports("fastPaceV1"):
			return {"ok":false,"error":"当前服务器暂不支持极速"}
		if payload.get("botStyle") == "character" and not supports("characterStyleV1"):
			return {"ok":false,"error":"当前服务器暂不支持角色牌风"}
	if msg_type in ["room:addBot","room:configureBot"] and payload.get("style") == "character" and not supports("characterStyleV1"):
		return {"ok":false,"error":"当前服务器暂不支持角色牌风"}
	if entering or msg_type in ["room:addBot","room:configureBot"]:
		payload = payload.duplicate()
		payload["capabilities"] = FEATURES
	if msg_type == "room:list":
		_list_revision += 1
	var revision := _list_revision
	if new_entry:
		payload["entryKey"] = Crypto.new().generate_random_bytes(32).hex_encode()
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

	if new_entry:
		_pending_entry = payload.entryKey
	if entering:
		_enter_request = req_id
		_enter_snapshot = {}
	while not bool(entry["done"]):
		await get_tree().process_frame

	if connection != _connection_id or socket != _ws:
		return {"ok":false,"error":"连接已变化，请等待恢复"}
	if msg_type == "room:list" and revision == _list_revision and entry.result.get("ok",false):
		_learn_features(entry.result.data)
	if new_entry and entry.result.has("reqId") and _pending_entry == payload.entryKey:
		_pending_entry = ""
	if entering and _enter_request == req_id:
		_enter_request = 0
		var result: Dictionary = entry.result
		if result.get("ok",false):
			var data: Dictionary = result.data
			if _enter_snapshot.get("roomCode") == data.roomCode and _enter_snapshot.get("myPlayerId") == data.playerId \
					and int(_enter_snapshot.get("stateVersion",0)) >= int(data.snapshot.get("stateVersion",0)):
				data.snapshot = _enter_snapshot
		_enter_snapshot = {}
	if entry.result.get("error","") == "请求超时" and session == GameState.session_id and is_ws_connected():
		# A pushed presentation or later turn has already resolved this action.
		# Disconnecting here would interrupt the player's next decision.
		if msg_type == "game:action" and (not GameState.is_my_turn() or submitted != GameState.turn_key(GameState.snapshot)):
			return entry.result
		if msg_type == "room:leave":
			# Check the binding instead of replaying an uncertain leave in the next hand.
			var probe := await request("room:current")
			if socket == _ws and probe.get("ok",false) and probe.data.get("roomCode") == null:
				return {"ok":true}
		if socket == _ws and connection == _connection_id and session == GameState.session_id and msg_type in ["room:leave","room:buyChips","room:sit","room:stand","game:action","room:start"]:
			_ws.close()
	return entry["result"]


# Success binds this socket. A mismatched reply must never trigger a
# second buy-in, nor should quick play go on to send room:start.
func enter_room(kind: String, payload: Dictionary) -> Dictionary:
	var expected: String = payload.get("expectedPaceMode",payload.get("config",{}).get("paceMode",""))
	if expected == "fast" and not GameState.is_fast():
		GameState.preview_entry(true)
	var connection := _connection_id
	var result := await request(kind,payload)
	if connection != _connection_id:
		return {"ok":false,"error":"连接已变化，请等待恢复"}
	if not result.get("ok",false):
		GameState.preview_entry(false)
		return result
	var data: Dictionary = result.data
	var actual: String = data.snapshot.get("config",{}).get("paceMode","normal")
	GameState.set_session(data.roomCode,data.playerId,data.reconnectToken,data.snapshot)
	if not expected.is_empty() and expected != actual:
		_show_recovered_entry = true
		var probe := await request("room:current")
		if connection == _connection_id and GameState.room_code == data.roomCode:
			if probe.get("ok",false) and probe.data.get("roomCode") == data.roomCode:
				_show_recovered_entry = false
				room_entry_recovered.emit()
			elif probe.get("ok",false) and probe.data.get("roomCode") == null:
				_show_recovered_entry = false
				GameState.clear_room()
			else:
				room_recovering = true
				link_changed.emit()
				_ws.close()
		return {"ok":false,"error":"确认的节奏与服务器不一致，已停止自动开局"}
	return result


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
		# A reply may be more than one heartbeat interval behind.
		if typeof(msg.get("ts")) in [TYPE_FLOAT, TYPE_INT]:
			var ts := int(msg.ts)
			if ts in _pings:
				_pings.erase(ts)
				_record_rtt(_last_rx_ms - ts)
		return
	if t == "room:replaced":
		_invalidate_link()
		_fail_all_pending("牌桌已在另一连接恢复")
		_show_recovered_entry = false
		_pending_entry = ""
		GameState.clear_room()
		_ws.close()
		room_restore_failed.emit("牌桌已在另一连接恢复")
		return
	if t == "room:state":
		var snap: Variant = msg.get("payload", {})
		if snap is Dictionary:
			if _enter_request != 0:
				if snap.get("roomCode") != _enter_snapshot.get("roomCode") or int(snap.get("stateVersion",0)) >= int(_enter_snapshot.get("stateVersion",0)):
					_enter_snapshot = snap
			elif not GameState.room_code.is_empty() and snap.get("roomCode") == GameState.room_code and snap.get("myPlayerId") == GameState.my_player_id:
				if snap.has("stateVersion") and int(snap.stateVersion) <= int(GameState.snapshot.get("stateVersion",-1)):
					return
				room_state_received.emit(snap)


func _check_request_timeouts() -> void:
	var now := Time.get_ticks_msec()
	var expired: Array[int] = []
	for rid in _pending.keys():
		var entry: Dictionary = _pending[rid]
		if now - int(entry["sent_at"]) > int(REQUEST_TIMEOUT_SEC * 1000.0):
			expired.append(int(rid))
	for rid in expired:
		if rid == _enter_request:
			_ws.close()
		var entry: Dictionary = _pending[rid]
		_pending.erase(rid)
		entry["result"] = {"ok": false, "error": "请求超时"}
		entry["done"] = true


func _fail_all_pending(reason: String) -> void:
	_enter_request = 0
	_enter_snapshot = {}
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


func delete_account(password: String) -> Dictionary:
	var owner := AppSettings.session_owner
	var result := await request("auth:delete", {"password": password})
	if result.get("ok", false):
		GameState.flush_results()
		var history := ConfigFile.new()
		if history.load(GameState.RESULTS_PATH) == OK and history.has_section(owner):
			history.erase_section(owner)
			history.save(GameState.RESULTS_PATH)
		if owner == AppSettings.session_owner:
			AppSettings.session_owner = ""
			AppSettings.player_name = "濠江赌神"
			AppSettings.avatar_id = 0
			AppSettings.character_id = 0
			_clear_account()
	return result
