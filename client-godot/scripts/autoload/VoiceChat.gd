extends Node
## Table voice is independent of the character Voice bus and the poker socket.
signal changed
signal notice(message: String)

var hands_free := false
var transmitting := false
var _channel := ""
var _generation := 0
var _retry_at := 0
var _retry_ms := 2000
var _reconnecting := false
var _room: Object
var _source: Object
var _track: Object
var _processor: Object
var _listeners := {}
var _mic := AudioStreamPlayer.new()
var _capture := AudioEffectCapture.new()
var _reference := AudioEffectCapture.new()
var _rate := 48000
var _frames := 480
var _foreground := true
var _paused := false
var _pending_free := false
var _awaiting_permission := false
var _grant_deadline := 0

func _ready() -> void:
	GameState.snapshot_updated.connect(_sync)
	GameState.room_left.connect(leave)
	GameState.session_reset.connect(_interrupt)
	NetworkClient.link_changed.connect(func():
		if NetworkClient.room_recovering: _interrupt())
	NetworkClient.signed_out.connect(leave)
	NetworkClient.disconnected_from_server.connect(func(_reason): leave())
	NetworkClient.connected_to_server.connect(_refresh)
	NetworkClient.socket_closing.connect(leave)
	get_tree().on_request_permissions_result.connect(_permission_result)
	add_child(_mic)
	_mic.stream = AudioStreamMicrophone.new()
	_rate = int(AudioServer.get_mix_rate())
	_frames = _rate / 100
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, "TableMic_%d" % get_instance_id())
	AudioServer.set_bus_mute(bus, true)
	AudioServer.add_bus_effect(bus, _capture)
	_mic.bus = AudioServer.get_bus_name(bus)
	set_process(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED: _paused = true
	if what == NOTIFICATION_APPLICATION_RESUMED: _paused = false
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_foreground = false
		# Only a focus-only permission dialog can retain the muted channel.
		# A real pause must also invalidate any pending grant.
		if _paused or not _awaiting_permission:
			leave()
		else:
			# Keep draining the streams without playing them in the background.
			for listener in _listeners.values():
				listener.player.volume_db = -100.0
	elif not _paused and what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_foreground = true
		for listener in _listeners.values():
			listener.player.volume_db = 0.0
		_refresh.call_deferred()
		_resume_grant.call_deferred()

func _exit_tree() -> void:
	leave()
	var bus := AudioServer.get_bus_index(_mic.bus)
	if bus > 0: AudioServer.remove_bus(bus)

func _refresh() -> void:
	_sync(GameState.snapshot)

func _interrupt() -> void:
	if _channel or _track or _retry_at or _awaiting_permission or _grant_deadline:
		leave()

func _transport_status() -> String:
	if not NetworkClient.can_request_voice(): return "牌桌连接恢复后可使用语音"
	if not ClassDB.class_exists("LiveKitRoom"): return "未安装语音插件"
	return ""

func _sync(snap: Dictionary) -> void:
	if snap.get("mySeatIndex") == null or not snap.has("voiceEpoch") or not _transport_status().is_empty():
		_interrupt()
		return
	if not _foreground:
		return
	var identity := "%s/%s/%s/" % [GameState.room_code,GameState.my_player_id,snap.get("config",{}).get("paceMode","normal")]
	var key := identity + str(int(snap.voiceEpoch))
	if key == _channel:
		if _retry_at and Time.get_ticks_msec() >= _retry_at:
			_retry_at = 0
			_join(int(snap.voiceEpoch))
		return
	# Preserve a deliberate open mic only for an uninterrupted channel
	# rotation on this table (for example, another player standing up).
	var resume_free := hands_free and _channel.begins_with(identity)
	_reset_session()
	_channel = key
	hands_free = resume_free
	changed.emit()
	_join(int(snap.voiceEpoch))

func _join(epoch: int) -> void:
	var generation := _generation
	var result := await NetworkClient.request("voice:token")
	if generation != _generation:
		return
	var ticket: Dictionary = result.get("data",{})
	if not result.get("ok",false) or int(ticket.get("epoch",-1)) != epoch or not ticket.get("url") or not ticket.get("token"):
		_failed()
		return
	_room = ClassDB.instantiate("LiveKitRoom")
	_room.connected.connect(_connected)
	_room.reconnecting.connect(_on_reconnecting)
	_room.reconnected.connect(_on_reconnected)
	_room.connection_failed.connect(func(_reason): _failed())
	_room.disconnected.connect(_failed)
	_room.track_subscribed.connect(_subscribe)
	_room.track_unsubscribed.connect(_unsubscribe)
	_room.connect_to_room(ticket.url, ticket.token, {"auto_reconnect":true})

func _on_reconnecting() -> void:
	if _reconnecting: return
	_reconnecting = true
	# Keep the SDK session and its publications, but cancel any mic intent.
	set_free(false)
	notice.emit("语音重连中，麦克风已关闭")

func _on_reconnected() -> void:
	if not _reconnecting: return
	_reconnecting = false
	_refresh()
	if _track and _foreground:
		changed.emit()
		notice.emit("语音已恢复，按住头像说话")

func _connected() -> void:
	# The plugin can emit connected again before reconnected. LiveKit
	# republishes existing tracks itself during a full reconnect.
	if _track: return
	_source = ClassDB.class_call_static("LiveKitAudioSource","create",_rate,1,0)
	_track = ClassDB.class_call_static("LiveKitLocalAudioTrack","create","table-mic",_source)
	_track.mute()
	var publication: Object = _room.get_local_participant().publish_track(_track, {
		"dtx":true, "source":ClassDB.class_get_integer_constant("LiveKitTrack","SOURCE_MICROPHONE")})
	if not publication:
		_failed()
		return
	_published()

func _published() -> void:
	_retry_ms = 2000
	set_process(true)
	if hands_free and not _start():
		hands_free = false
	changed.emit()

func _failed() -> void:
	# Keep the failed channel key so unrelated game snapshots cannot bypass backoff.
	var key := _channel
	var delay := _retry_ms
	_reset_session()
	_channel = key
	_retry_at = Time.get_ticks_msec() + delay
	_retry_ms = mini(delay * 2, 30000)
	set_process(true)
	changed.emit()

func leave() -> void:
	_reset_session()
	changed.emit()

# Publish a single change after the caller has set the final mode and retry state.
func _reset_session() -> void:
	set_process(false)
	_reconnecting = false
	_retry_ms = 2000
	_generation += 1
	_channel = ""
	_retry_at = 0
	_cancel_permission()
	hands_free = false
	# Stop feeding the source immediately. Disconnect withdraws the track;
	# a separate mute request can arrive after its publication is destroyed.
	_stop(true)
	for id in _listeners.keys():
		_drop(id)
	if _room:
		for sig in [&"connected",&"reconnecting",&"reconnected",&"disconnected",&"connection_failed",&"track_subscribed",&"track_unsubscribed"]:
			for entry in _room.get_signal_connection_list(sig):
				_room.disconnect(sig,entry.callable)
		_room.disconnect_from_room()
	_room = null
	_track = null
	_source = null

func _subscribe(track: Object, publication: Object, participant: Object) -> void:
	if track.get_kind() != ClassDB.class_get_integer_constant("LiveKitTrack","KIND_AUDIO"):
		return
	var id: String = participant.get_identity()
	_drop(id)
	var stream: Object = ClassDB.class_call_static("LiveKitAudioStream","from_track",track)
	if not stream:
		return
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = stream.get_sample_rate()
	generator.buffer_length = 0.16
	var player := AudioStreamPlayer.new()
	player.stream = generator
	if not _foreground: player.volume_db = -100.0
	add_child(player)
	player.play()
	_listeners[id] = {"stream":stream,"player":player,"playback":player.get_stream_playback(),"sid":publication.get_sid()}

func _unsubscribe(_remote: Object, publication: Object, participant: Object) -> void:
	var id: String = participant.get_identity()
	if _listeners.has(id) and _listeners[id].sid == publication.get_sid():
		_drop(id)

func _drop(id: String) -> void:
	if _listeners.has(id):
		_listeners[id].player.stop()
		_listeners[id].stream.close()
		_listeners[id].player.queue_free()
		_listeners.erase(id)

func status() -> String:
	if GameState.snapshot.get("mySeatIndex") == null: return "入座后可使用语音"
	if not GameState.snapshot.has("voiceEpoch"): return "当前服务器未开启牌桌语音"
	var transport := _transport_status()
	if transport: return transport
	if _reconnecting: return "语音重连中，请稍后再试"
	if _retry_at: return "语音连接失败，正在自动重试"
	if not _track: return "语音连接中，请稍后再试"
	return ""

func _cancel_permission() -> void:
	_awaiting_permission = false
	_pending_free = false
	_grant_deadline = 0

func set_free(enabled: bool) -> void:
	_cancel_permission()
	hands_free = enabled
	if not enabled and transmitting:
		_stop()
		return
	if enabled and not transmitting:
		if _start(): return
		hands_free = false
	changed.emit()

func hold(pressed: bool) -> void:
	if hands_free: return
	if pressed: _start()
	else: _stop()

func _permission_result(permission: String, granted: bool) -> void:
	if not permission.ends_with("RECORD_AUDIO"): return
	if not _awaiting_permission: return
	_awaiting_permission = false
	if granted and _pending_free:
		_grant_deadline = Time.get_ticks_msec() + 3000
		_resume_grant.call_deferred()
	else:
		notice.emit("请重新按住头像说话" if granted else "请在系统设置中允许麦克风权限")
	_pending_free = false

func _resume_grant() -> void:
	if not _foreground or not _grant_deadline: return
	var valid := Time.get_ticks_msec() < _grant_deadline
	_grant_deadline = 0
	if valid and _track and _transport_status().is_empty():
		set_free(true)

func _start() -> bool:
	if not status().is_empty() or not _foreground:
		notice.emit(status())
		return false
	if OS.get_name() == "Android" and not OS.request_permission("RECORD_AUDIO"):
		_awaiting_permission = true
		_pending_free = hands_free
		return false
	if transmitting: return true
	if not _open_capture(): return false
	_track.unmute()
	transmitting = true
	changed.emit()
	return true

func _open_capture() -> bool:
	_processor = ClassDB.class_call_static("LiveKitAudioProcessingModule","create", {
		"echo_cancellation":true,"noise_suppression":true,"high_pass_filter":true})
	_processor.set_stream_delay_ms(int(AudioServer.get_output_latency()*1000))
	AudioServer.add_bus_effect(0,_reference)
	_reference.clear_buffer()
	_capture.clear_buffer()
	_mic.play()
	if not _mic.playing:
		notice.emit("无法开启麦克风，请检查录音权限")
		_clear_capture()
		return false
	return true

func _stop(leaving := false) -> void:
	if not transmitting: return
	transmitting = false
	_mic.stop()
	if not leaving: _track.mute()
	_clear_capture()
	if not leaving: changed.emit()

func _clear_capture() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0,i) == _reference:
			AudioServer.remove_bus_effect(0,i)
			break
	_processor = null
	_capture.clear_buffer()

func _process(_delta: float) -> void:
	if _retry_at:
		if Time.get_ticks_msec() >= _retry_at: _refresh()
		return
	for id in _listeners:
		var listener: Dictionary = _listeners[id]
		listener.stream.poll(listener.playback)
	if not transmitting: return
	# Pass interleaved stereo directly to WebRTC, avoiding a GDScript
	# downmix of 48,000 speaker samples per second.
	var count := _reference.get_frames_available()
	count -= count % _frames
	if count:
		var stereo := _reference.get_buffer(count)
		_processor.process_reverse_stream(stereo.to_byte_array().to_float32_array(),_rate,2)
	while _capture.can_get_buffer(_frames):
		var pcm: PackedFloat32Array = _processor.process_stream(_mono(_capture),_rate,1)
		if pcm.size() == _frames:
			_source.capture_frame(pcm,_rate,1,_frames)

func _mono(effect: AudioEffectCapture) -> PackedFloat32Array:
	var stereo := effect.get_buffer(_frames)
	var pcm := PackedFloat32Array()
	pcm.resize(stereo.size())
	for i in stereo.size():
		pcm[i] = (stereo[i].x + stereo[i].y) * 0.5
	return pcm
