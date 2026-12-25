extends Node
## Run against a fresh loopback server and an isolated Godot user directory.
func _ready() -> void:
	if not ProjectSettings.get_setting("application/config/name").begins_with("DP-test-"):
		push_error("Use an isolated DP-test- project")
		get_tree().quit(1)
		return
	get_tree().create_timer(30).timeout.connect(func(): get_tree().quit(1))
	NetworkClient.connect_to("ws://127.0.0.1:39671/ws")
	await NetworkClient.connected_to_server
	var auth := {"email":"network@example.org","password":"testing123","playerName":"测试","confirmPassword":"testing123"}
	var registered := await NetworkClient.request("auth:register",auth)
	assert(registered.ok)
	var login := await NetworkClient.request("auth:login",auth)
	assert(login.ok)
	NetworkClient.set_account(login.data)
	var room := await NetworkClient.request("room:create",{"playerName":"Host","password":"abc","bots":1})
	assert(room.ok)
	var data: Dictionary = room.data
	GameState.set_session(data.roomCode,data.playerId,data.reconnectToken,data.snapshot)
	var start := await NetworkClient.request("room:start")
	assert(start.ok)
	while GameState.snapshot.handNumber != 1:
		await GameState.snapshot_updated
	var cards: Array = GameState.get_my_seat().cards.duplicate(true)
	var voice := GameState.snapshot.has("voiceEpoch")
	for i in 3:
		if voice:
			while not VoiceChat._track: await get_tree().process_frame
			assert(not VoiceChat.transmitting and not VoiceChat.hands_free)
			VoiceChat.set_free(true)
			assert(VoiceChat.transmitting)
		var old := NetworkClient._token
		NetworkClient._ws.close()
		await NetworkClient.connected_to_server
		assert(not VoiceChat.transmitting and not VoiceChat.hands_free)
		assert(GameState.my_player_id == data.playerId and GameState.room_code == data.roomCode)
		assert(GameState.get_my_seat().cards == cards and GameState.snapshot.handNumber == 1)
		assert(NetworkClient._token != old)
		assert(NetworkClient.account.handsPlayed == 1)
		assert(not FileAccess.file_exists(NetworkClient._login_path()+".pending"))
	# Simulate losing the resume reply after rotation by keeping only the staged copy.
	var path := NetworkClient._login_path()
	assert(NetworkClient._write_login(path+".pending",NetworkClient._token))
	NetworkClient._token = login.data.token
	assert(NetworkClient._write_login(path,NetworkClient._token))
	NetworkClient._ws.close()
	await NetworkClient.connected_to_server
	assert(GameState.get_my_seat().cards == cards and GameState.my_player_id == data.playerId)
	assert(not FileAccess.file_exists(path+".pending"))
	var left := await NetworkClient.request("room:leave")
	assert(left.ok)
	GameState.clear_room()
	assert(not VoiceChat._room and not VoiceChat._mic.playing)
	# Send create without waiting for its ack. Only the original request key survives.
	NetworkClient._pending_entry = Crypto.new().generate_random_bytes(32).hex_encode()
	var error := NetworkClient._send_raw({
		"type":"room:create","reqId":9000,
		"payload":{"playerName":"Host","entryKey":NetworkClient._pending_entry}
	})
	assert(error == OK)
	await get_tree().create_timer(.25).timeout
	NetworkClient._ws.close()
	await NetworkClient.connected_to_server
	assert(not GameState.room_code.is_empty() and NetworkClient._pending_entry.is_empty())
	assert(NetworkClient.account.globalChips == 10000 - GameState.snapshot.config.initialChips)
	var release := await NetworkClient.request("room:leave")
	assert(release.ok)
	GameState.clear_room()
	var profile := await NetworkClient.request("auth:me")
	assert(profile.data.globalChips == 10000)
	print("NETWORK RECOVERY PASS")
	get_tree().quit()
