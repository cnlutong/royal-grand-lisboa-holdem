extends Node
## A loopback service deliberately reorders quotes, contradicts a creation,
## and replaces a seat in the same receive batch as a successful ACK.
var server := TCPServer.new()
var peer := WebSocketPeer.new()
var quotes := []
var entries := []
var starts := 0
var displays := 0
var actions := 0
var prompts := 0
var replacing := false
var joined: Dictionary

func reply(id, data: Dictionary) -> void:
	assert(peer.send_text(JSON.stringify({"reqId":id,"data":data,"ok":true}))==OK)

func _process(_delta: float) -> void:
	if server.is_connection_available(): assert(peer.accept_stream(server.take_connection())==OK)
	if peer.get_ready_state()==WebSocketPeer.STATE_CLOSED: return
	peer.poll()
	while peer.get_available_packet_count():
		var req: Dictionary = JSON.parse_string(peer.get_packet().get_string_from_utf8())
		print("received ",req.type)
		match req.type:
			"room:list": reply(req.reqId,{"capabilities":NetworkClient.FEATURES,"rooms":[]})
			"room:quote":
				quotes.append(req)
				if quotes.size()==2:
					for idx in [1,0]:
						reply(quotes[idx].reqId,{"roomCode":quotes[idx].payload.roomCode,
							"practice":idx==1,"initialChips":2000+idx,"paceMode":"fast" if idx==1 else "normal"})
			"room:join","room:create":
				entries.append(req.payload)
				var snap := {"roomCode":"123457","myPlayerId":"local","config":{"paceMode":"fast" if req.type=="room:join" else "normal"},"street":"waiting","seats":[]}
				reply(req.reqId,{"roomCode":snap.roomCode,"playerId":"local","reconnectToken":"fake","snapshot":snap})
				if replacing: peer.send_text(JSON.stringify({"type":"room:replaced"}))
			"room:current": reply(req.reqId,{"roomCode":"123457"})
			"room:start": starts += 1
			"auth:profile": reply(req.reqId, NetworkClient.account)

func _ready() -> void:
	get_tree().create_timer(12).timeout.connect(func():get_tree().quit(2))
	AppSettings.muted = true
	var sheet := BottomSheet.new()
	add_child(sheet)
	var lobby := LobbyView.new()
	lobby.bind_sheet(sheet)
	lobby.hide()
	add_child(lobby)
	assert(server.listen(0,"127.0.0.1")==OK)
	NetworkClient.connect_to("ws://127.0.0.1:%d/ws" % server.get_local_port())
	await NetworkClient.connected_to_server
	NetworkClient.account = {"accountId":1,"playerName":AppSettings.player_name,"avatarId":0,"characterId":0}
	lobby.toast_requested.connect(func(text,_error): print("toast ",text))
	lobby.sync_name()
	lobby.open_join_room_sheet()
	var page := sheet.page
	for key in "123456":
		var event := InputEventKey.new()
		event.unicode = key.unicode_at(0)
		page.key_input.emit(event)
	while quotes.is_empty(): await get_tree().process_frame
	var erase := InputEventKey.new()
	erase.keycode = KEY_BACKSPACE
	page.key_input.emit(erase)
	var seven := InputEventKey.new()
	seven.unicode = 55
	page.key_input.emit(seven)
	var enter := page.body.get_child(-3) as Button
	while enter.disabled: await get_tree().process_frame
	await get_tree().create_timer(.1).timeout
	print("join quote accepted")
	enter.pressed.emit()
	while GameState.room_code.is_empty(): await get_tree().process_frame
	joined = entries[0]
	assert(joined.roomCode=="123457" and joined.expectedPractice and joined.expectedInitialChips==2001 and joined.expectedPaceMode=="fast")
	assert(GameState.is_fast())
	sheet.close_sheet(true)
	GameState.clear_room()
	NetworkClient.room_entry_recovered.connect(func(): displays+=1)
	var payload := {"config":{"paceMode":"fast"}}
	var mismatch := await NetworkClient.enter_room("room:create",payload)
	assert(not mismatch.ok and not GameState.is_fast() and displays==1 and starts==0 and entries.size()==2)
	GameState.clear_room()
	replacing = true
	var taken := await NetworkClient.enter_room("room:create",payload)
	assert(not taken.ok and GameState.room_code.is_empty() and not GameState.is_fast() and displays==1)
	NetworkClient.disconnect_from_server()
	server.stop()
	peer.close()
	GameState.player_acted.connect(func(_s,_type,_amount):actions+=1)
	GameState.my_turn_started.connect(func(_snap):prompts+=1)
	var snapshot := {"roomCode":"314000","mySeatIndex":0,"myPlayerId":"me","turnId":2,"actingSeat":0,"street":"turn","handNumber":1,
		"seats":[{"id":"me","seatIndex":0},{"id":"bot","seatIndex":1,"lastAction":{"type":"call","amount":30,"handId":1}}]}
	GameState.apply_snapshot(snapshot)
	var events: int = GameState.hand_logs[0].events.size()
	GameState.set_session("314000","me","test",snapshot.duplicate(true))
	assert(actions==1 and GameState.hand_logs[0].events.size()==events)
	var newer := snapshot.duplicate(true)
	newer.turnId = 3
	GameState.apply_snapshot(newer)
	assert(prompts==2)
	GameState.clear_room()
	var now := Time.get_ticks_msec()
	NetworkClient._pings.assign([now-11000,now-6000,now-1000])
	for ts in [now-11000,now-11000,now-6000]:
		NetworkClient._handle_text_message(JSON.stringify({"type":"pong","ts":ts}))
	assert(NetworkClient.slow_network and NetworkClient._slow_samples==2)
	NetworkClient._invalidate_link()
	assert(NetworkClient._pings.is_empty() and not NetworkClient.slow_network)
	print("PACE GUARD PASS reordered quotes, mismatch, replacement, recovery, RTT")
	get_tree().quit()
