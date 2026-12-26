extends Node
## Exercise the reminder policy without vibrating the test host.
class Probe extends FxDirector:
	var pulses := []
	func _send_pulse(duration: int) -> void:
		pulses.append(duration)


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
	print("Turn haptics policy PASS. Hardware not exercised.")
	get_tree().quit()
