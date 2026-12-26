extends Node
## Suspend polling, input and audio for 50 real seconds without touching the host OS.
func _ready() -> void:
	if not ProjectSettings.get_setting("application/config/name").begins_with("DP-test-"):
		get_tree().quit(2)
		return
	get_tree().create_timer(80).timeout.connect(func():get_tree().quit(2))
	NetworkClient.connect_to("ws://127.0.0.1:39671/ws")
	await NetworkClient.connected_to_server
	var auth := {"email":"pause@example.org","password":"testing123","confirmPassword":"testing123","playerName":"测试"}
	assert((await NetworkClient.request("auth:register",auth)).ok)
	var session := await NetworkClient.request("auth:login",auth)
	NetworkClient.set_account(session.data)
	await get_tree().process_frame
	await NetworkClient.request("room:list")
	var config := {"paceMode":"fast","maxPlayers":2,"initialChips":2000,"bigBlind":20,"smallBlind":10,"turnSeconds":60,"ante":0,"nextHandSeconds":5}
	assert((await NetworkClient.enter_room("room:create",{"playerName":"测试","bots":1,"config":config})).ok)
	assert((await NetworkClient.request("room:start")).ok)
	while not GameState.is_my_turn(): await GameState.snapshot_updated
	var hand: int = GameState.snapshot.handNumber
	var key := GameState.turn_key(GameState.snapshot)
	var cards: Array = GameState.get_my_seat().cards.duplicate(true)
	var deadline: int = GameState.snapshot.turnDeadline
	var table := TableView.new()
	add_child(table)
	table.on_entered_table()
	var start := Time.get_ticks_msec()
	table.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	VoiceChat.notification(NOTIFICATION_APPLICATION_PAUSED)
	NetworkClient.set_process(false)
	NetworkClient._ws.close()
	await get_tree().create_timer(50).timeout
	NetworkClient.set_process(true)
	NetworkClient.notification(NOTIFICATION_APPLICATION_RESUMED)
	table.propagate_notification(NOTIFICATION_APPLICATION_RESUMED)
	VoiceChat.notification(NOTIFICATION_APPLICATION_RESUMED)
	await NetworkClient.connected_to_server
	assert(GameState.is_fast() and GameState.snapshot.handNumber==hand and GameState.get_my_seat().cards==cards)
	assert(GameState.turn_key(GameState.snapshot)==key and GameState.snapshot.turnDeadline==deadline)
	assert(not VoiceChat.transmitting and not VoiceChat.hands_free and not GameState.action_pending())
	print("POLLING PAUSE PASS ms=",Time.get_ticks_msec()-start," same cards, seat, turn and deadline, no transmission")
	assert((await NetworkClient.request("room:leave")).ok)
	GameState.clear_room()
	get_tree().quit()
