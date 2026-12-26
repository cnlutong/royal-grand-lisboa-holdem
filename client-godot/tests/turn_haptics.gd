extends Node
## Exercise the reminder policy without vibrating the test host.
class Probe extends FxDirector:
	var pulses := []
	func _send_pulse(duration: int) -> void:
		pulses.append(duration)


func exercise_turns(probe: Probe, dock: ActionDockView, pace: String) -> void:
	probe.pulses.clear()
	AppSettings.haptics_enabled = true
	AppSettings.hurry_haptics_enabled = true
	var sent := []
	var record := func(action): sent.append(action)
	dock.action_submitted.connect(record)
	var state := {"roomCode":"A","myPlayerId":"h","handNumber":1,"street":"turn","turnId":1,
		"turnDeadline":30000,"config":{"paceMode":pace},"currentHighestBet":20,"minRaiseTo":40,
		"totalPot":80,"mySeatIndex":0,"actingSeat":1,"seats":[
			{"id":"h","seatIndex":0,"chips":330,"characterId":1,"hasCards":true,"status":"active","betThisStreet":0},
			{"id":"p","seatIndex":1,"chips":310,"characterId":2,"hasCards":true,"status":"active","betThisStreet":20}]}
	GameState.apply_snapshot(state.duplicate(true))
	dock._pre_call.button_down.emit()
	dock._pre_call.pressed.emit()
	assert(dock._pre == ActionDockView.PreAction.CALL_PRICE)
	state.actingSeat = 0
	state.turnId = 2
	GameState.apply_snapshot(state.duplicate(true))
	GameState.apply_snapshot(state.duplicate(true))
	assert(sent == [{"type":"call","turnId":2}] and GameState.action_pending())
	probe._hurry(25000)
	assert(probe.pulses.is_empty(),"consumed preselection suppresses both reminders")

	state.turnId = 3
	GameState.apply_snapshot(state.duplicate(true))
	probe._hurry(24999)
	assert(probe.pulses == [28])
	# Socket already closed but its loss has not been polled yet.
	NetworkClient._state = WebSocketPeer.STATE_OPEN
	probe._hurry(25000)
	assert(probe.pulses == [28],"no reminder during a close handshake")
	NetworkClient._state = WebSocketPeer.STATE_CLOSED
	NetworkClient._invalidate_link()
	probe._hurry(25000)
	assert(probe.pulses == [28],"no reminders while recovering")
	NetworkClient.confirm_room()
	GameState.session_reset.emit()
	GameState.apply_snapshot(state.duplicate(true))
	for instant in [25000,25001,29000,30000]:
		probe._hurry(instant)
	assert(probe.pulses == [28,16],"same turn across recovery")

	probe.notification(NOTIFICATION_APPLICATION_PAUSED)
	state.turnId = 4
	GameState.apply_snapshot(state.duplicate(true))
	probe.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	probe._hurry(26000)
	assert(probe.pulses == [28,16],"an early focus signal does not end a pause")
	probe.notification(NOTIFICATION_APPLICATION_RESUMED)
	probe._hurry(30000)
	assert(probe.pulses == [28,16],"no expired reminders on resume")
	state.turnDeadline = null
	for boundary in ["handNumber","roomCode"]:
		if boundary == "handNumber": state.handNumber += 1
		else: state.roomCode = "B"
		GameState.apply_snapshot(state.duplicate(true))
		GameState.apply_snapshot(state.duplicate(true))
		probe._hurry(29000)
	assert(probe.pulses == [28,16,28,28],"new hands and rooms can reuse turn IDs")
	dock.action_submitted.disconnect(record)
	GameState.clear_room()
	print(pace," automatic submissions=",sent.size()," interruption pulses=",probe.pulses)


func _ready() -> void:
	AppSettings.muted = true
	var probe := Probe.new()
	add_child(probe)
	probe.bind(null,null)
	for pace in ["normal","fast"]:
		probe.pulses.clear()
		AppSettings.haptics_enabled = true
		AppSettings.hurry_haptics_enabled = false
		var snap := {"roomCode":"TEST", "handNumber":1, "street":"turn", "turnId":2,
			"turnDeadline":30000, "config":{"paceMode":pace}, "mySeatIndex":0, "actingSeat":0,
			"seats":[{"id":"h", "seatIndex":0, "chips":330, "characterId":1}]}
		GameState.apply_snapshot(snap)
		GameState.apply_snapshot(snap.duplicate(true))
		snap = GameState.snapshot
		probe._on_my_turn(snap)
		probe._hurry(25000)
		assert(probe.pulses == [28])
		AppSettings.hurry_haptics_enabled = true
		snap.turnId += 1
		probe._on_my_turn(snap)
		probe._hurry(24999)
		assert(probe.pulses == [28,28])
		probe._hurry(25000)
		probe._hurry(27000)
		GameState.session_reset.emit()
		probe._hurry(28000)
		assert(probe.pulses == [28,28,16])
		snap.turnId += 1
		snap.turnDeadline = null
		probe._on_my_turn(snap)
		probe._hurry(25000)
		assert(probe.pulses == [28,28,16,28])
		snap.turnDeadline = 30000
		for reason in ["disabled", "pending", "background", "offline", "watcher"]:
			snap.turnId += 1
			AppSettings.haptics_enabled = reason != "disabled"
			if reason == "pending": GameState.submitted_turn = GameState.turn_key(snap)
			if reason == "background": probe.notification(NOTIFICATION_APPLICATION_PAUSED)
			if reason == "offline": NetworkClient.room_recovering = true
			if reason == "watcher": snap.mySeatIndex = null
			probe._on_my_turn(snap)
			probe._hurry(26000)
			assert(probe.pulses == [28,28,16,28], reason)
			probe.notification(NOTIFICATION_APPLICATION_RESUMED)
			NetworkClient.room_recovering = false
			GameState.submitted_turn = ""
			snap.mySeatIndex = 0
		GameState.clear_room()
	var dock := ActionDockView.new()
	add_child(dock)
	dock.size = Vector2(420,100)
	GameState.snapshot_updated.connect(dock.update_from_snapshot)
	GameState.session_reset.connect(dock.reset_intent)
	for pace in ["normal","fast"]:
		exercise_turns(probe,dock,pace)
	print("Turn haptics policy PASS. Hardware not exercised.")
	get_tree().quit()
