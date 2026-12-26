extends Node
## Opt-in integration test. Only run headless with disposable local backends.
const Network := preload("res://scripts/autoload/NetworkClient.gd")
const Chat := preload("res://scripts/autoload/VoiceChat.gd")

func _login(net: Node, prefix: String) -> void:
	net._url = "ws://127.0.0.1:17301/ws" if OS.get_environment("DP_VOICE_OUTAGE") == "1" else "ws://127.0.0.1:17300/ws"
	net._open_socket()
	await net.connected_to_server
	var data := {"email":prefix+str(Time.get_ticks_usec())+"@example.org","password":"secret123","playerName":"测试","confirmPassword":"secret123"}
	assert((await net.request("auth:register",data)).ok)
	assert((await net.request("auth:login",data)).ok)

func _ready() -> void:
	if DisplayServer.get_name() != "headless" or OS.get_environment("DP_TEST_VOICE") != "1":
		get_tree().quit(2)
		return
	get_tree().create_timer(65).timeout.connect(func(): get_tree().quit(1))
	var guest := Network.new()
	add_child(guest)
	await _login(NetworkClient,"a")
	await _login(guest,"b")
	var payload := {"playerName":"Host","avatarId":1,"characterId":1,"config":{"maxPlayers":9,"initialChips":1000,"smallBlind":10,"bigBlind":20,"ante":0,"turnSeconds":30,"nextHandSeconds":10},"bots":0}
	if OS.get_environment("DP_VOICE_PACE_FAST") == "1":
		await NetworkClient.request("room:list")
		payload.config.paceMode = "fast"
	var room := await NetworkClient.request("room:create",payload)
	assert(room.ok,str(room.get("error","create")))
	GameState.apply_snapshot(room.data.snapshot)
	assert(GameState.is_fast() == (OS.get_environment("DP_VOICE_PACE_FAST") == "1"))
	if OS.get_environment("DP_VOICE_OUTAGE") == "1":
		while not VoiceChat._retry_at: await get_tree().process_frame
		assert(not VoiceChat.transmitting and not VoiceChat._track)
		var retry := VoiceChat._retry_at
		for i in 20: VoiceChat._refresh()
		assert(retry == VoiceChat._retry_at and not VoiceChat._room)
		while VoiceChat._retry_ms < 8000: await get_tree().process_frame
		assert((await NetworkClient.request("room:current")).data.roomCode == room.data.roomCode)
		assert((await NetworkClient.request("room:leave")).ok)
		VoiceChat.leave()
		assert(not VoiceChat._retry_at and not VoiceChat.is_processing())
		print("Voice outage isolated, retry backoff OK")
		get_tree().quit()
		return
	VoiceChat._mic.stream = preload("res://assets/voices/zheng/V51.wav")
	if OS.get_environment("DP_VOICE_FAST_EXIT") == "1":
		# Disconnect at the first opportunity after publish, while WebRTC may
		# still be creating or applying its offer. Do not wait for an answer.
		for cycle in 20:
			while not VoiceChat._track: await get_tree().process_frame
			assert(not VoiceChat.transmitting and not VoiceChat.hands_free)
			VoiceChat.set_free(true)
			assert(VoiceChat.transmitting)
			VoiceChat._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			assert(not VoiceChat._room and not VoiceChat._track and not VoiceChat._source)
			assert(not VoiceChat._mic.playing and not VoiceChat.transmitting and not VoiceChat._retry_at)
			VoiceChat._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
		print("20 immediate publisher disconnects OK")
	var other: Dictionary = await guest.request("room:join",{"roomCode":room.data.roomCode,"playerName":"Guest","avatarId":2,"characterId":2})
	assert(other.ok)
	var extras: Array[Node] = []
	if OS.get_environment("DP_VOICE_FULL") == "1":
		for i in 7:
			var net := Network.new()
			add_child(net)
			await _login(net,"extra%d" % i)
			var joined: Dictionary = await net.request("room:join",{"roomCode":room.data.roomCode,"playerName":"Extra%d" % i,"avatarId":1,"characterId":1})
			assert(joined.ok)
			var extra := await _peer(net)
			extras.append(extra)
	var peer := await _peer(guest)
	while not VoiceChat._track: await get_tree().process_frame
	assert(not VoiceChat.transmitting and not VoiceChat.hands_free)
	# Feed the existing voice sample through the muted mic bus. Count decoded
	# non-silent samples on a separate output bus so game SFX cannot pass the test.
	var table := TableView.new()
	add_child(table)
	await get_tree().create_timer(.4).timeout
	var pod = table._seat_pods[int(GameState.snapshot.mySeatIndex)]
	var point: Vector2 = pod._portrait.get_global_rect().get_center()
	_click(point,true)
	_click(point,false)
	await get_tree().create_timer(.3).timeout
	assert(table._sheet.visible and not VoiceChat.transmitting)
	table._sheet.close_sheet(true)
	await get_tree().process_frame
	_click(point,true)
	await get_tree().create_timer(.35).timeout
	assert(VoiceChat.transmitting and pod._portrait.mic_on)
	_click(point,false)
	await get_tree().process_frame
	assert(not VoiceChat.transmitting and not table._sheet.visible)
	table._mic_btn.pressed.emit()
	await get_tree().process_frame
	var choices = table._sheet._body.get_child(0)
	choices.get_child(1).pressed.emit()
	assert(VoiceChat.hands_free and VoiceChat.transmitting)
	peer.set_free(true)
	for extra in extras: extra.set_free(true)
	if extras:
		while VoiceChat._listeners.size() < 8: await get_tree().process_frame
		for extra in extras:
			while extra._listeners.size() < 8: await get_tree().process_frame
		assert(peer._listeners.size() == 8)
		print("9 connected, 72 remote audio subscriptions")
	while peer._listeners.is_empty() or VoiceChat._listeners.is_empty(): await get_tree().process_frame
	AudioServer.add_bus()
	var output := AudioServer.bus_count - 1
	AudioServer.set_bus_name(output,"RemoteTest")
	AudioServer.set_bus_mute(output,true)
	var capture := AudioEffectCapture.new()
	AudioServer.add_bus_effect(output,capture)
	peer._listeners[room.data.playerId].player.bus = "RemoteTest"
	VoiceChat._mic.play()
	await get_tree().create_timer(.1).timeout
	assert(VoiceChat._listeners.has(other.data.playerId))
	assert(peer._listeners.has(room.data.playerId))
	# Verify actual incoming audio frames with Godot's dummy audio driver.
	peer.set_process(false)
	var listener = peer._listeners[room.data.playerId]
	var received := 0
	var peak := 0.0
	var elapsed := Time.get_ticks_msec()
	for i in 100:
		var available := capture.get_frames_available()
		if available:
			for sample in capture.get_buffer(available):
				peak = maxf(peak,absf(sample.x))
		received += int(listener.stream.poll(listener.playback))
		await get_tree().process_frame
	print("Received frames: ",received,", peak: ",peak,", 100 frames elapsed ms: ",Time.get_ticks_msec()-elapsed)
	assert(peak > 0.001)
	assert(received > 0)
	VoiceChat.set_free(false)
	assert(not VoiceChat.transmitting and not VoiceChat._mic.playing)
	assert(VoiceChat._track.get_muted())
	assert(VoiceChat._processor == null)
	# Queued packets may drain, but playback must fall silent after release.
	peer.set_process(true)
	await get_tree().create_timer(.6).timeout
	capture.clear_buffer()
	await get_tree().create_timer(.12).timeout
	var tail := capture.get_buffer(capture.get_frames_available())
	assert(not tail.is_empty())
	for frame in tail: assert(absf(frame.x) < 0.001)
	listener = null
	# Simulate a delayed Android permission result and a cancelled free mic.
	VoiceChat._awaiting_permission = true
	VoiceChat._pending_free = true
	VoiceChat._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(VoiceChat._listeners[other.data.playerId].player.volume_db <= -80)
	VoiceChat._permission_result("android.permission.RECORD_AUDIO",true)
	await get_tree().process_frame
	assert(not VoiceChat.transmitting and VoiceChat._grant_deadline > 0)
	VoiceChat.set_free(false)
	VoiceChat._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await get_tree().process_frame
	assert(not VoiceChat.transmitting and not VoiceChat.hands_free)
	assert(VoiceChat._listeners[other.data.playerId].player.volume_db == 0)
	print("Permission focus and cancelled grant OK")
	if OS.get_environment("DP_VOICE_RECONNECT") == "1":
		var session := VoiceChat._room
		var mic := VoiceChat._track
		var generation := VoiceChat._generation
		VoiceChat.set_free(true)
		assert(VoiceChat.transmitting)
		var start := Time.get_ticks_msec()
		print("Interrupt LiveKit signaling")
		await session.reconnecting
		assert(VoiceChat._reconnecting and not VoiceChat.transmitting and not VoiceChat.hands_free)
		VoiceChat.hold(true)
		assert(not VoiceChat.transmitting and mic.get_muted())
		await session.reconnected
		assert(not VoiceChat._reconnecting and not VoiceChat.transmitting and mic.get_muted())
		assert(VoiceChat._room == session and VoiceChat._track == mic and VoiceChat._generation == generation)
		print("LiveKit recovered in ",Time.get_ticks_msec()-start," ms with original local track")
		while not peer._listeners.has(room.data.playerId): await get_tree().process_frame
		peer._listeners[room.data.playerId].player.bus = "RemoteTest"
		capture.clear_buffer()
		VoiceChat.hold(true)
		assert(await _expect_audio(capture,peer,room.data.playerId), "No audio after SDK recovery")
		VoiceChat.hold(false)
		assert(mic.get_muted())
		print("Audio after signaling recovery OK")
	if OS.get_environment("DP_VOICE_CYCLES") == "1":
		var baseline := AudioServer.bus_count
		var effects := AudioServer.get_bus_effect_count(0)
		for cycle in 5:
			VoiceChat.set_free(true)
			await get_tree().create_timer(.2).timeout
			VoiceChat._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			while peer._room.get_remote_participants().has(room.data.playerId):
				await get_tree().process_frame
			await get_tree().process_frame
			assert(not VoiceChat.transmitting and not VoiceChat._room)
			assert(not VoiceChat._mic.playing and not VoiceChat._track and not VoiceChat._source)
			assert(not VoiceChat._processor and not VoiceChat.is_processing())
			assert(VoiceChat._listeners.is_empty() and VoiceChat.get_child_count() == 1)
			assert(AudioServer.bus_count == baseline and AudioServer.get_bus_effect_count(0) == effects)
			assert(not peer._listeners.has(room.data.playerId))
			assert(peer.get_child_count() == extras.size()+1)
			VoiceChat._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
			while not VoiceChat._track or not VoiceChat._listeners.has(other.data.playerId):
				await get_tree().process_frame
			assert(not VoiceChat.hands_free and not VoiceChat.transmitting)
			# The two clients receive subscription events independently.
			var started := Time.get_ticks_msec()
			VoiceChat.hold(true)
			while not peer._listeners.has(room.data.playerId) and Time.get_ticks_msec()-started < 3000:
				await get_tree().process_frame
			assert(peer._listeners.has(room.data.playerId))
			var subscribed := Time.get_ticks_msec()-started
			peer._listeners[room.data.playerId].player.bus = "RemoteTest"
			capture.clear_buffer()
			assert(await _expect_audio(capture,peer,room.data.playerId,started), "No audio after rejoin")
			VoiceChat.hold(false)
			print("After hold: subscribed ms ",subscribed,", audio ms ",Time.get_ticks_msec()-started)
			assert(peer._listeners.size() == extras.size()+1 and peer.get_child_count() == extras.size()+2)
			print("Resume cycle ",cycle+1," OK, buses ",baseline,", effects ",effects)
	# Keep the standing guest connected to the previous voice room.
	var previous_room: String = peer._room.get_name()
	assert(not previous_room.is_empty() and previous_room == VoiceChat._room.get_name())
	VoiceChat.set_free(true)
	var old := VoiceChat._channel
	var modes := []
	var observe_mode := func(): modes.append(VoiceChat.hands_free)
	VoiceChat.changed.connect(observe_mode)
	assert((await guest.request("room:stand")).ok)
	assert(not (await guest.request("voice:token")).ok)
	while old == VoiceChat._channel or not VoiceChat._track: await get_tree().process_frame
	VoiceChat.changed.disconnect(observe_mode)
	assert(not modes.is_empty() and not modes.has(false), "Transient push-to-talk during channel rotation")
	assert(VoiceChat._room.get_name() != previous_room and VoiceChat.transmitting)
	assert(not VoiceChat._listeners.has(other.data.playerId))
	while peer._room.get_remote_participants().has(room.data.playerId):
		await get_tree().process_frame
	assert(not peer._listeners.has(room.data.playerId))
	print("Standing guest isolated from new voice room")
	peer.leave()
	for extra in extras: extra.leave()
	# Exhausted SDK retries must fall back exactly once. A late event from the
	# discarded room must not republish or bypass the retry deadline.
	var stale := VoiceChat._room
	stale.reconnecting.emit()
	assert(VoiceChat._reconnecting and not VoiceChat.transmitting)
	stale.disconnected.emit()
	var deadline := VoiceChat._retry_at
	stale.reconnected.emit()
	stale.connected.emit()
	assert(not VoiceChat._track and not VoiceChat._reconnecting)
	for i in 20: VoiceChat._refresh()
	assert(deadline > 0 and VoiceChat._retry_at == deadline and not VoiceChat._room)
	while not VoiceChat._track: await get_tree().process_frame
	assert(not VoiceChat.transmitting)
	VoiceChat.set_free(true)
	assert(VoiceChat.transmitting)
	VoiceChat._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(not VoiceChat.transmitting and not VoiceChat.hands_free)
	assert(VoiceChat._listeners.is_empty() and not VoiceChat._room)
	guest._ws.close()
	NetworkClient._ws.close()
	await get_tree().create_timer(.6).timeout
	print("LiveKit table voice OK")
	get_tree().quit()

func _expect_audio(capture: AudioEffectCapture, peer: Node, id: String, started: int = -1) -> bool:
	if started < 0: started = Time.get_ticks_msec()
	while Time.get_ticks_msec()-started < 4000:
		await get_tree().process_frame
		# Full SDK reconnect replaces the remote subscription asynchronously.
		if peer._listeners.has(id) and peer._listeners[id].player.bus != "RemoteTest":
			peer._listeners[id].player.bus = "RemoteTest"
		var frames := capture.get_frames_available()
		if not frames: continue
		for sample in capture.get_buffer(frames):
			if absf(sample.x) > 0.001: return true
	return false


func _click(pos: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = pos
	event.pressed = down
	get_viewport().push_input(event,true)


func _peer(net: Node) -> Node:
	var auth: Dictionary = await net.request("voice:token")
	assert(auth.ok)
	var peer := Chat.new()
	add_child(peer)
	GameState.snapshot_updated.disconnect(peer._sync)
	peer._room = ClassDB.instantiate("LiveKitRoom")
	peer._room.connected.connect(peer._connected)
	peer._room.track_subscribed.connect(peer._subscribe)
	peer._room.track_unsubscribed.connect(peer._unsubscribe)
	peer._room.connect_to_room(auth.data.url,auth.data.token,{})
	while not peer._track: await get_tree().process_frame
	return peer
