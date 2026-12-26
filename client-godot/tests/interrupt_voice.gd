extends Node
## Exercise the real session, permission, retry and mute paths. Replace only
## the transport and capture boundaries. No SDK, microphone, or socket opens.

class SilentTrack extends RefCounted:
	var muted := true

	func mute() -> void:
		muted = true

	func unmute() -> void:
		muted = false


class Chat extends "res://scripts/autoload/VoiceChat.gd":
	var joins := 0
	var starts := 0
	var allow_capture := true

	func _transport_status() -> String:
		return "offline" if NetworkClient.table_input_blocked() or NetworkClient._restoring else ""

	func _join(_epoch: int) -> void:
		joins += 1
		_track = SilentTrack.new()
		_published()

	func _open_capture() -> bool:
		starts += 1
		return allow_capture

	func _process(delta: float) -> void:
		# A silent test publication has no PCM buffers to pump.
		if not transmitting: super._process(delta)


var chat := Chat.new()
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func muted(label: String) -> void:
	check(not chat.transmitting and not chat.hands_free and not chat._mic.playing, label)
	check(not chat._track or chat._track.muted, label+" track")


func state(pace: String, player := "hero") -> Dictionary:
	return {"roomCode":"SIM", "myPlayerId":player, "handNumber":4, "turnId":7,
		"street":"river", "mySeatIndex":0, "actingSeat":0, "voiceEpoch":1,
		"turnDeadline":65000, "config":{"paceMode":pace}, "seats":[
			{"seatIndex":0, "id":player, "chips":350, "characterId":1,
			 "cards":[{"id":"As","rank":14,"suit":"spades"},{"id":"Kh","rank":13,"suit":"hearts"}]}]}


func portrait_gestures() -> void:
	# The real portrait timer is wired to the singleton. Its socket stays
	# closed, so a fresh request produces a notice and cannot capture.
	var snap := state("normal")
	snap.seats[0].accountId = "test"
	GameState.apply_snapshot(snap)
	var pod := SeatPodView.new()
	add_child(pod)
	pod.position = Vector2(200,200)
	pod.update_seat(snap.seats[0],snap,true,0,[],false,false,false,"center")
	var profiles := []
	var notices := []
	var record := func(text): notices.append(text)
	pod.player_clicked.connect(func(id): profiles.append(id))
	VoiceChat.notice.connect(record)
	await get_tree().process_frame
	for scenario in ["sdk","session","game","fresh","tap"]:
		VoiceChat._channel = "simulated"
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pod._profile_hit.get_global_rect().get_center()
		event.pressed = true
		get_viewport().push_input(event,true)
		check(pod._profile_hit.is_pressed() and not pod._hold_timer.is_stopped(),"portrait press arms hold")
		match scenario:
			"sdk":
				VoiceChat._on_reconnecting()
				VoiceChat._on_reconnected()
			"session": GameState.set_session("SIM","hero","",snap.duplicate(true))
			"game":
				NetworkClient._invalidate_link()
				GameState.set_session("SIM","hero","",snap.duplicate(true))
		if scenario not in ["fresh","tap"]:
			check(pod._hold_timer.is_stopped(),scenario+" cancels pending hold synchronously")
		notices.clear()
		if scenario != "tap":
			await get_tree().create_timer(.27).timeout
		event.pressed = false
		get_viewport().push_input(event,true)
		check(notices.size() == int(scenario=="fresh"),"only a fresh long press asks to transmit")
		check(profiles == (["test"] if scenario=="tap" else []),"interrupted hold never opens a profile")
	VoiceChat.notice.disconnect(record)
	pod.free()
	GameState.clear_room()


func permissions() -> void:
	for scenario in ["grant","deny","push_to_talk","cancel","expired","pause","lost_link","new_session","sdk_retry"]:
		var snap := state("fast")
		GameState.set_session("SIM","hero","",snap)
		var starts := chat.starts
		chat._awaiting_permission = true
		chat._pending_free = scenario != "push_to_talk"
		chat.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		check(chat._track != null and chat._awaiting_permission, "permission dialog retains muted channel")
		if scenario == "pause":
			chat.notification(NOTIFICATION_APPLICATION_PAUSED)
			check(not chat._track and not chat._awaiting_permission, "pause invalidates pending grant")
		chat._permission_result("android.permission.RECORD_AUDIO",scenario != "deny")
		await get_tree().process_frame
		muted(scenario+" while unfocused")
		match scenario:
			"grant": check(chat._grant_deadline > 0, "deliberate free mic awaits focus")
			"cancel": chat.set_free(false)
			"expired": chat._grant_deadline = Time.get_ticks_msec() - 1
			"lost_link": NetworkClient._invalidate_link()
			"new_session": GameState.set_session("SIM","hero","",snap.duplicate(true))
			"sdk_retry": chat._on_reconnecting()
		chat.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
		if scenario == "pause":
			await get_tree().process_frame
			check(not chat._track and not chat._foreground, "early focus cannot bypass suspension")
			chat.notification(NOTIFICATION_APPLICATION_RESUMED)
		if scenario == "lost_link": GameState.set_session("SIM","hero","",snap.duplicate(true))
		if scenario == "sdk_retry": chat._on_reconnected()
		await get_tree().process_frame
		if scenario == "grant":
			check(chat.transmitting and chat.hands_free and chat.starts == starts+1, "honor one uninterrupted explicit grant")
			chat.set_free(false)
		else:
			muted(scenario+" after focus")
			check(chat.starts == starts, scenario+" never even started capture")
		check(chat._grant_deadline == 0 and not chat._pending_free,"consume or discard grant")
		GameState.clear_room()
	print("Permission scenarios 9 including pause, grant, cancellation, stale session and SDK retry")


func voice_modes(pace: String) -> void:
	var snap := state(pace)
	GameState.set_session("SIM","hero","",snap)
	check(GameState.is_fast() == (pace == "fast") and chat.status().is_empty(),"entered expected mode")
	muted("always enter in listen-only mode")
	chat.hold(true)
	check(chat.transmitting and not chat.hands_free and not chat._track.muted, "push to talk")
	chat.hold(false)
	muted("release")
	chat.set_free(true)
	chat.hold(false)
	check(chat.transmitting and chat.hands_free, "free mic unaffected by hold release")
	var live := chat._track
	NetworkClient._record_rtt(400)
	NetworkClient._record_rtt(500)
	GameState.apply_snapshot(snap.duplicate(true))
	check(NetworkClient.slow_network and chat._track == live and chat.transmitting, "slow network keeps valid mic")
	# Others standing up rotate only the voice epoch on this live table.
	snap = snap.duplicate(true)
	snap.voiceEpoch += 1
	GameState.apply_snapshot(snap)
	check(chat._track != live and chat.transmitting and chat.hands_free, "ordinary epoch rotation retains free mic")
	live = chat._track
	chat._on_reconnecting()
	chat._on_reconnecting()
	chat.hold(true)
	chat.set_free(true)
	muted("cannot open mic during SDK recovery")
	chat._on_reconnected()
	chat._on_reconnected()
	check(live == chat._track, "SDK resumed existing publication")
	muted("SDK recovery")
	chat.hold(true)
	check(chat.transmitting, "new hold after SDK recovery")
	var key := GameState.turn_key(snap)
	var cards: Array = snap.seats[0].cards.duplicate(true)
	NetworkClient._invalidate_link()
	muted("cut before disconnect event")
	chat.set_free(true)
	check(not chat._track and not chat.transmitting, "no mic while awaiting authoritative table")
	NetworkClient._restoring = true
	GameState.set_session("SIM","hero","",snap.duplicate(true))
	check(not chat._track, "no subscription before login recovery")
	NetworkClient._restoring = false
	NetworkClient.connected_to_server.emit()
	muted("same hand after game reconnect")
	check(GameState.turn_key(GameState.snapshot)==key and GameState.snapshot.turnDeadline==65000 \
		and GameState.get_my_seat().cards==cards, "unchanged visible cards, deadline and turn")
	chat.set_free(true)
	check(chat.transmitting,"can explicitly re-enable free mic")
	chat.notification(NOTIFICATION_APPLICATION_PAUSED)
	chat.notification(NOTIFICATION_APPLICATION_RESUMED)
	await get_tree().process_frame
	muted("no automatic open on resume")
	chat.set_free(true)
	GameState.set_session("SIM","hero","",snap.duplicate(true))
	muted("same identity, new game session")
	chat.set_free(true)
	var spectator := snap.duplicate(true)
	spectator.mySeatIndex = null
	GameState.apply_snapshot(spectator)
	chat.hold(true)
	muted("standing player")
	check(not chat._track and not chat._retry_at,"spectator has no publication")
	GameState.apply_snapshot(snap)
	chat.set_free(true)
	GameState.apply_snapshot(state("normal" if pace=="fast" else "fast"))
	muted("mode change cannot carry over a mic")
	chat.set_free(true)
	GameState.apply_snapshot(state(pace,"other"))
	muted("another identity on the same seat")
	chat.set_free(true)
	NetworkClient.signed_out.emit()
	muted("sign out")
	check(not chat._track and not chat._room and not chat.is_processing(),"no room after sign out")
	GameState.clear_room()


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or OS.has_feature("mobile") \
			or not ProjectSettings.get_setting("application/config/name").begins_with("DP-test-"):
		get_tree().quit(2)
		return
	VoiceChat._mic.stream = AudioStreamGenerator.new()
	add_child(chat)
	chat._mic.stream = AudioStreamGenerator.new()
	AppSettings.muted = true
	await portrait_gestures()
	await permissions()
	for iteration in 20:
		AppSettings.voice_enabled = iteration % 2 == 0
		AppSettings.character_volume = 20 + iteration
		AppSettings.dealer_volume = 71 - iteration
		GameState.preview_entry(true)
		GameState.preview_entry(false)
		check(not GameState.is_fast() and not chat.transmitting, "failed fast entry returns muted to lobby")
		for pace in ["normal","fast","normal"]:
			await voice_modes(pace)
			check(AppSettings.voice_enabled == (iteration % 2 == 0) and AppSettings.muted \
				and AppSettings.character_volume == 20+iteration and AppSettings.dealer_volume == 71-iteration,
				"voice chat changes preserve personal sound preferences")
	GameState.set_session("SIM","hero","",state("normal"))
	chat.allow_capture = false
	chat.set_free(true)
	muted("capture failure leaves track muted")
	chat.allow_capture = true
	chat.set_free(true)
	chat._failed()
	var retry := chat._retry_at
	var joins := chat.joins
	for i in 20: chat._refresh()
	check(retry > 0 and chat._retry_at == retry and chat.joins == joins,"no retry from duplicate snapshots")
	chat._retry_at = Time.get_ticks_msec()
	chat._refresh()
	check(chat.joins == joins+1 and chat._track != null, "retry after deadline")
	muted("retry")
	GameState.clear_room()
	check(NetworkClient._req_seq == 0 and not NetworkClient._want_connected, "no game or voice requests")
	print("Voice interruption ", "PASS" if failures==0 else "FAIL", " checks=",checks," failures=",failures,
		" modeCycles=20 tables=60, mock tracks only")
	get_tree().quit(int(failures>0))
