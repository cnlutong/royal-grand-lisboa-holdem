extends Node
## Run only via scripts/table-next-compat.py. This same scene must parse on 51112634.
## Seat 3 uses the client's actual form, account store, session and reconnect logic.
## All other seats have their own socket and account, never a shared GameState.

const HERO := 3
const FEATURES := ["fastPaceV1", "characterStyleV1"]
const PASSWORD := "test-table"

var peers: Array[WebSocketPeer] = []
var sequence := 0
var wallets: Array[int] = []
var modern_client: bool
var modern_server: bool
var sheet := BottomSheet.new()
var lobby := LobbyView.new()
var fixture: Dictionary
var last_error := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not OS.is_debug_build() or args.size() != 3 or not ProjectSettings.get_setting(
		"application/config/name").begins_with("DP-test-compat-"):
		push_error("Use the isolated compatibility runner")
		get_tree().quit(1)
		return
	var port := int(args[0])
	assert(port >= 39780 and port <= 39789)
	var url := "ws://127.0.0.1:%d/ws" % port
	assert(AppSettings.PUBLIC_SERVER == url and AppSettings.server_url == url)
	modern_client = args[1] == "current"
	modern_server = args[2] == "current"
	assert(NetworkClient.has_method("supports") == modern_client)
	get_tree().create_timer(135).timeout.connect(func(): get_tree().quit(2))
	fixture = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/pace_contract.json"))
	# Godot parses all JSON numbers as floats. Match the original integer wire types.
	for kind in ["legacy", "create"]:
		var payload: Dictionary = fixture[kind].payload
		for object in [payload, payload.config]:
			for key in object:
				if object[key] is float:
					assert(object[key] == int(object[key]))
					object[key] = int(object[key])
	AppSettings.muted = true
	NetworkClient.connect_to(url)
	await NetworkClient.connected_to_server
	for index in 10: # nine seats plus an independent practice table
		var peer := WebSocketPeer.new()
		if index != HERO:
			peer.inbound_buffer_size = 512 * 1024
			assert(peer.connect_to_url(url) == OK)
			while peer.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
				peer.poll()
				await get_tree().process_frame
			assert(peer.get_ready_state() == WebSocketPeer.STATE_OPEN)
		peers.append(peer)
		var auth := {"email":"p%d@example.org" % index, "playerName":"P%d" % index,
			"password":"testing123", "confirmPassword":"testing123"}
		await _ok(index, "auth:register", auth)
		var account := await _ok(index, "auth:login", auth)
		assert(account.globalChips == 10000)
		wallets.append(10000)
		if index == HERO:
			NetworkClient.set_account(account)
	add_child(sheet)
	lobby.bind_sheet(sheet)
	lobby.hide()
	add_child(lobby)
	lobby.sync_name()
	lobby.toast_requested.connect(func(text, is_error):
		if is_error: last_error = text)
	print("PAIR client=%s server=%s" % [args[1], args[2]])
	var directory := await _ok(HERO, "room:list")
	assert(directory.rooms.is_empty() and directory.supportsPassword)
	assert(directory.get("capabilities", []) == (FEATURES if modern_server else []))
	if modern_client:
		for capability in FEATURES:
			assert(NetworkClient.call("supports", capability) == modern_server)
	if modern_client and not modern_server:
		var bad := await _request(HERO, "room:create", fixture.create.payload)
		assert(not bad.ok and bad.error == "当前服务器暂不支持极速" and not bad.has("reqId"))
		await _outside(10000)
		print("UNSUPPORTED fast blocked before send")
	var original := await _ok(HERO, fixture.legacy.type, fixture.legacy.payload)
	GameState.set_session(original.roomCode, original.playerId, original.reconnectToken, original.snapshot)
	_mode(GameState.snapshot.config, "normal")
	await _legacy_quote(original.roomCode)
	await _leave_hero()
	var create := fixture.legacy.payload.duplicate(true) as Dictionary
	create.bots = 0
	create.config.initialChips = 1000
	await _lost_ack("room:create", create, "normal")
	await _leave_hero()
	var practice := await _ok(9, fixture.legacy.type, fixture.legacy.payload)
	await _legacy_quote(practice.roomCode)
	if not modern_client and modern_server:
		var fast := await _create_cash(6, "fast")
		await _join_form(practice.roomCode, fast.roomCode, "fast", true)
		await _outside(10000)
		assert((await _ok(0, "room:quote", {"roomCode":fast.roomCode})).occupied == 1)
		await _ok(0, "room:leave")
		assert(await _balance(0) == 10000)
		print("INCOMPATIBLE old client rejected before seat, voice or debit")
	for pace in (["normal","fast"] if modern_client and modern_server else ["normal"]):
		for count in [6, 9]:
			await _play(count, pace, practice.roomCode)
	await _ok(9, "room:leave")
	assert(await _balance(9) == 10000)
	assert((await _ok(HERO, "room:list")).rooms.is_empty())
	NetworkClient.disconnect_from_server()
	for peer in peers:
		peer.close()
	print("LEGACY COMPAT PASS")
	get_tree().quit()


func _request(index: int, kind: String, payload := {}) -> Dictionary:
	if index == HERO:
		return await NetworkClient.request(kind, payload)
	var peer := peers[index]
	sequence += 1
	var id := sequence
	assert(peer.send_text(JSON.stringify({"reqId":id, "type":kind, "payload":payload})) == OK)
	while peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		peer.poll()
		while peer.get_available_packet_count():
			var data: Dictionary = JSON.parse_string(peer.get_packet().get_string_from_utf8())
			if data.get("reqId") == id:
				return data
		await get_tree().process_frame
	assert(false, "Peer closed before " + kind)
	return {}


func _ok(index: int, kind: String, payload := {}) -> Dictionary:
	var reply := await _request(index, kind, payload)
	assert(reply.ok, "%s seat %d: %s" % [kind, index, reply.get("error","")])
	return reply.get("data", {})


func _balance(index: int) -> int:
	return int((await _ok(index, "auth:me")).globalChips)


func _outside(balance: int) -> void:
	assert(GameState.room_code.is_empty() and NetworkClient._pending_entry.is_empty())
	assert((await _ok(HERO, "room:current")).roomCode == null)
	assert((await _request(HERO, "voice:token")).error == "未加入房间")
	assert(await _balance(HERO) == balance)


func _leave_hero() -> void:
	await _ok(HERO, "room:leave")
	GameState.clear_room()
	assert(AppSettings.last_reconnect_token.is_empty())
	await _outside(10000)


func _mode(data: Dictionary, pace: String) -> void:
	assert(data.has("paceMode") == modern_server and data.get("paceMode","normal") == pace)


func _lost_ack(kind: String, data: Dictionary, pace: String) -> void:
	# The wire ACK has no handler. A subsequent read confirms the server committed
	# before we close the socket. Only the entry key survives on the client.
	var payload := data.duplicate(true)
	payload.entryKey = Crypto.new().generate_random_bytes(32).hex_encode()
	NetworkClient._pending_entry = payload.entryKey
	if modern_client:
		payload.capabilities = FEATURES
	assert(NetworkClient._send_raw({"type":kind, "reqId":9000, "payload":payload}) == OK)
	var code: String = (await _ok(HERO, "room:current")).roomCode
	assert(not code.is_empty() and GameState.room_code.is_empty())
	assert(await _balance(HERO) == 9000)
	NetworkClient._ws.close()
	await NetworkClient.connected_to_server
	assert(NetworkClient._pending_entry.is_empty() and GameState.room_code == code)
	assert(GameState.snapshot.handNumber == 0)
	assert(GameState.snapshot.mySeatIndex == (0 if kind == "room:create" else HERO))
	_mode(GameState.snapshot.config, pace)
	assert(await _balance(HERO) == 9000)
	print("ACK ignored ", kind, " recovered original table at 9000")


func _legacy_quote(code: String) -> void:
	var quote := await _request(HERO, "room:quote", {"roomCode":code})
	var expected: Dictionary = fixture.quoteLegacy.duplicate(true)
	expected.data.roomCode = code
	assert(quote.ok == expected.ok and quote.reqId > 0)
	for key in expected.data:
		assert(quote.data[key] == expected.data[key])
	_mode(quote.data, "normal")
	assert(not quote.data.hasPassword and quote.data.bots == 5)
	assert(await _balance(HERO) == 10000)
	print("LEGACY QUOTE practice=true buy=2000 paceField=", quote.data.has("paceMode"))


func _create_cash(count: int, pace: String) -> Dictionary:
	var cfg: Dictionary = fixture.legacy.payload.config.duplicate()
	cfg.merge({"maxPlayers":count, "initialChips":1000, "nextHandSeconds":15}, true)
	var payload := {"playerName":"P0", "config":cfg, "password":PASSWORD}
	if pace == "fast":
		cfg.paceMode = pace
		payload.capabilities = FEATURES
	var result := await _ok(0, "room:create", payload)
	_mode(result.snapshot.config, pace)
	assert(result.snapshot.mySeatIndex == 0 and not result.snapshot.practice)
	return result


func _type_code(page, code: String) -> void:
	for digit in code:
		var key := InputEventKey.new()
		key.unicode = digit.unicode_at(0)
		page.key_input.emit(key)


func _join_form(practice: String, code: String, pace: String, reject := false) -> void:
	var returning := code == AppSettings.last_room_code
	last_error = ""
	lobby.open_join_room_sheet()
	var page := sheet.page
	var enter := page.body.get_child(-3) as Button
	var password := page.body.get_child(-4) as LineEdit
	var mode := page.body.get_child(-7) as Label
	var detail := page.body.get_child(-6) as Label
	_type_code(page, practice)
	while enter.disabled: await get_tree().process_frame
	assert("练习" in mode.text and "不影响" in detail.text and not password.visible)
	if modern_client:
		assert("正常" in mode.text and "2,000" in detail.text and "无需密码" in detail.text)
	for i in 6:
		var erase := InputEventKey.new()
		erase.keycode = KEY_BACKSPACE
		page.key_input.emit(erase)
		assert(enter.disabled and mode.text.is_empty() and detail.text.is_empty())
	_type_code(page, code)
	assert(enter.disabled)
	while enter.disabled: await get_tree().process_frame
	if returning:
		assert("返回原桌" in mode.text and "不重复买入" in detail.text and not password.visible)
	else:
		assert("真人" in mode.text and "1,000" in mode.text + detail.text and password.visible)
		if modern_client: assert("需密码" in detail.text and "无需密码" not in detail.text)
		password.text = PASSWORD
	if modern_client: assert(("极速" if pace == "fast" else "正常") in mode.text)
	enter.pressed.emit()
	while GameState.room_code.is_empty() and last_error.is_empty(): await get_tree().process_frame
	if reject:
		assert(last_error == fixture.reject.error)
	else:
		assert(last_error.is_empty(), last_error)
		assert(GameState.room_code == code and GameState.snapshot.mySeatIndex == HERO)
		_mode(GameState.snapshot.config, pace)
		assert(await _balance(HERO) == 9000)
	sheet.close_sheet(true)


func _play(count: int, pace: String, practice: String) -> void:
	# Check all accounts, keeping the practice host and reserve seats connected.
	for i in wallets.size():
		assert(await _balance(i) == wallets[i])
	var cash := await _create_cash(count, pace)
	assert(await _balance(0) == wallets[0] - 1000)
	var code: String = cash.roomCode
	var quote := await _ok(HERO, "room:quote", {"roomCode":code})
	_mode(quote, pace)
	assert(not quote.practice and quote.initialChips == 1000 and quote.hasPassword)
	var join := {"roomCode":code, "password":PASSWORD, "playerName":"guest"}
	if pace == "fast": join.capabilities = FEATURES
	if modern_server and modern_client:
		for key in ["expectedPractice", "expectedInitialChips", "expectedPaceMode"]:
			var stale := join.duplicate()
			stale[key] = {"expectedPractice":true, "expectedInitialChips":2000,
				"expectedPaceMode":"normal" if pace == "fast" else "fast"}[key]
			var denied := await _request(HERO, "room:join", stale)
			assert(not denied.ok and "请重新确认" in denied.error)
			await _outside(10000)
			assert((await _ok(HERO, "room:quote", {"roomCode":code})).occupied == 1)
		print("STALE practice, chips, pace refused before debit")
	for i in range(1, count):
		if i == HERO:
			await _join_form(practice, code, pace)
		else:
			var joined := await _ok(i, "room:join", join)
			assert(joined.snapshot.mySeatIndex == i)
			assert(await _balance(i) == wallets[i] - 1000)
	assert((await _ok(HERO, "room:quote", {"roomCode":code})).occupied == count)
	var prior := GameState.my_player_id
	await _leave_hero()
	assert((await _ok(HERO, "room:quote", {"roomCode":code})).occupied == count - 1)
	await _lost_ack("room:join", join, pace)
	assert(GameState.room_code == code and GameState.my_player_id != prior)
	# Simulate a client restart with durable credentials but no in-memory table.
	# This must use room:join with reconnectToken, not the live room:reconnect route.
	var seat := GameState.my_player_id
	var saved := AppSettings.last_reconnect_token
	assert(not saved.is_empty())
	GameState.clear_room()
	AppSettings.save_session(code, saved)
	NetworkClient._ws.close()
	await NetworkClient.connected_to_server
	assert(GameState.room_code.is_empty() and await _balance(HERO) == 9000)
	await _join_form(practice, code, pace)
	assert(GameState.my_player_id == seat)
	print("CREDENTIAL JOIN existing seat, no password or repeat debit")
	await _ok(0, "room:start")
	while GameState.snapshot.handNumber != 1: await get_tree().process_frame
	var before := GameState.snapshot
	assert(before.actingSeat == HERO and before.seats.size() == count)
	var cards: Array = GameState.get_my_seat().cards.duplicate(true)
	assert(cards.size() == 2 and before.turnDurationMs == 30000 and before.turnDeadline > 0)
	var old_token := NetworkClient._token
	NetworkClient._ws.close()
	await NetworkClient.connected_to_server
	var after := GameState.snapshot
	assert(NetworkClient._token != old_token)
	for key in ["roomCode", "myPlayerId", "mySeatIndex", "handNumber", "street",
		"turnId", "actingSeat", "turnDeadline", "turnDurationMs"]:
		assert(after[key] == before[key], "Reconnect changed " + key)
	_mode(after.config, pace)
	assert(after.stateVersion > before.stateVersion and GameState.get_my_seat().cards == cards)
	assert(await _balance(HERO) == 9000)
	for i in count:
		if i != HERO: assert(after.seats[i].cards == null)
	for step in count - 1:
		var index := (HERO + step) % count
		while GameState.snapshot.actingSeat != index: await get_tree().process_frame
		var snap := GameState.snapshot
		assert(snap.handNumber == 1 and snap.turnDurationMs == 30000)
		await _ok(index, "game:action", {"type":"fold", "turnId":int(snap.turnId)})
	while GameState.snapshot.street != "showdown": await get_tree().process_frame
	assert(GameState.snapshot.handNumber == 1)
	var balances := []
	for i in count:
		if i == HERO:
			await _leave_hero()
		else:
			await _ok(i, "room:leave")
		var wallet := await _balance(i)
		wallets[i] += {1:-10, 2:10}.get(i, 0)
		assert(wallet == wallets[i])
		balances.append(wallet)
	assert((await _ok(HERO, "room:list")).rooms.size() == 1)
	print("TABLE seats=%d pace=%s quote=2000->1000 exit/rejoin=10000->9000 resume=9000 hand=1 turn=%d deadline=unchanged final=%s" %
		[count, pace, before.turnId, balances])
