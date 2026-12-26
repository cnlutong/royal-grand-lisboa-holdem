extends Node
const Video = preload("res://scripts/fx/TableHevc.gd")
## A continuous room plate and a small dealer insert. Neither controls the game clock.
const ROOT := "res://assets/cast/dealer/"
const INDEX := "res://assets/voices/dealer-motion.json"
var room = Video.create()
var action = Video.create()
const PlaybackCache = preload("res://scripts/fx/TablePlaybackCache.gd")
var _replays: PlaybackCache
var _standby: Array[String] = []
var _prepare_frame := 0
var _plain_room = room
var _plain_action = action
var surface: ShaderMaterial
var slots: Dictionary = {}
var pools := {}
var take := ""
var started := -1
var voiced := false
var _ready_for_video := false
var _tap_at := -5000
var _room_texture: Texture2D
var _operation_texture: Texture2D
var _operation_weight := 0.0

# macOS Theora scans both headers and the last pages while binding. Read
# bounded, whole public clips off-thread. The worker never touches a Node,
# renderer, decoder, audio driver, live snapshot or random generator.
const READ_BUDGET := 12 * 1024 * 1024
var _reader: Thread
var _pending_read := false
var _roster: Array[int] = []
var _read_at := 0
var _read_candidates: Array[String] = []
var _last_tick_us := 0
var _planned := false
var _cancel: Semaphore
var _read_paths: Array[String] = []
var _cast_queue: Array[String] = []
var _background := false

static func _read_clips(paths: Array[String], cancel: Semaphore) -> Array[String]:
	var done: Array[String] = []
	var remaining := READ_BUDGET
	for path in paths:
		if cancel.try_wait(): return []
		if not FileAccess.file_exists(path): continue
		var file := FileAccess.open(path,FileAccess.READ)
		if not file: continue
		var length := file.get_length()
		if length <= 0 or length > remaining:
			file.close()
			break
		remaining -= length
		while length > 0:
			if cancel.try_wait(): return []
			var chunk := mini(length,128 * 1024)
			if file.get_buffer(chunk).size() != chunk: break
			length -= chunk
		file.close()
		if length == 0: done.append(path)
	return done

func _cancel_reads() -> void:
	_pending_read = false
	_planned = false
	_cast_queue.clear()
	if _cancel:
		_cancel.post()
		_cancel = null

func _request_reads(snapshot: Dictionary) -> void:
	if not GameState.table_motion_enabled():
		_cancel_reads()
		return
	if _reader and _reader.is_alive() and GameState.is_my_turn():
		_cancel_reads()
		return
	if snapshot.get("street") in ["waiting","preflop"] and room.stream and get_parent().is_visible_in_tree():
		_pending_read = true

func _plan_reads() -> void:
	if _background or _reader or not _pending_read or not _replays: return
	if GameState.snapshot.get("street") not in ["waiting","preflop"]:
		_pending_read = false
		return
	if GameState.is_my_turn() or NetworkClient.room_recovering: return
	_pending_read = false
	var seats: Array = GameState.snapshot.get("seats",[])
	var ids: Array[int] = []
	for seat in seats:
		if seat is Dictionary:
			var id := int(seat.get("characterId",-1))
			if CinemaCast.has_actor(id) and not ids.has(id): ids.append(id)
	if ids == _roster and _planned: return
	_planned = true
	_cast_queue.clear()
	if ids.is_empty():
		_planned = false
		return
	# Reuse the read pass after a quick return, never the state of a hand.
	if ids == _roster and Time.get_ticks_msec()-_read_at < PlaybackCache.IDLE_MS:
		_cast_queue = _read_candidates.duplicate()
		return
	_roster = ids
	var candidates := CinemaCast.table_candidates(ids)
	# Limit idle binds per roster; the two remaining slots can hold current
	# clips. Read further variants without retaining any extra decoders.
	_cast_queue = candidates.slice(0,10)
	var paths := _standby.duplicate()
	paths.append_array(candidates)
	_cancel = Semaphore.new()
	_reader = Thread.new()
	if _reader.start(_read_clips.bind(paths,_cancel),Thread.PRIORITY_LOW) != OK:
		_reader = null
		_cancel = null
		_roster.clear()
		_cast_queue.clear()

func _collect_reads() -> void:
	if _reader.is_alive(): return
	var completed: Array[String] = _reader.wait_to_finish()
	_reader = null
	if _cancel:
		_read_paths = completed
		_read_candidates = _cast_queue.duplicate()
		_read_at = Time.get_ticks_msec()
		_cancel = null
	else:
		_roster.clear()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_background = true
		_cancel_reads()
	elif what in [NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_IN]:
		_background = false
		if _replays: _request_reads(GameState.snapshot)

# Only public dealer takes. Never predict the next action, advance rotation,
# or create a player/decoder on a worker. A cold miss still plays immediately.
var _loader := Thread.new()
var _media_cancel: Semaphore
var _retry_media := false
var _prepared := false
var _media := {}

static func _read_media(files: Array[String], voices: Array[String], cancel: Semaphore) -> Dictionary:
	var bank := {}
	for path in files:
		if cancel.try_wait(): return {}
		var file := FileAccess.open(path,FileAccess.READ)
		if not file: continue
		var data := PackedByteArray()
		var length := file.get_length()
		while data.size() < length:
			if cancel.try_wait(): return {}
			var chunk := mini(length-data.size(),128 * 1024)
			var part := file.get_buffer(chunk)
			if part.size() != chunk: break
			data.append_array(part)
		file.close()
		if not data.is_empty() and data.size() == length: bank[path] = data
	for path in voices:
		if cancel.try_wait(): return {}
		if ResourceLoader.exists(path):
			if cancel.try_wait(): return {}
			# The foreground fallback must not wait on a pending cache entry.
			var line := ResourceLoader.load(path,"AudioStream",ResourceLoader.CACHE_MODE_IGNORE) as AudioStream
			if line: bank[path] = line
	return {} if cancel.try_wait() else bank

func _cancel_media() -> void:
	# Invalidate even a finished thread whose result hasn't been collected.
	# The next visit can request a new bank, but it never waits on the old one.
	if not _prepared and not _retry_media: return
	if _media_cancel:
		_media_cancel.post()
		_media_cancel = null
	_prepared = false
	_retry_media = false
	_media.clear()
	_reap_cancelled()

# Release a completed bank immediately. A worker still in a read must not
# stall a turn or depend on the hidden table receiving another _process.
func _reap_cancelled() -> void:
	if _media_cancel or not _loader.is_started(): return
	if not _loader.is_alive():
		_loader.wait_to_finish()
	elif is_inside_tree() and not get_tree().process_frame.is_connected(_reap_cancelled):
		get_tree().process_frame.connect(_reap_cancelled,CONNECT_ONE_SHOT)

func _reset_media() -> void:
	_cancel_media()
	# A resumed session may already have a visible room and no visibility event.
	_retry_media = GameState.restoring_snapshot and room.stream != null

func _prepare() -> void:
	if _prepared or not GameState.table_motion_enabled(): return
	_retry_media = _loader.is_started()
	if _retry_media: return
	var files: Array[String] = []
	var voices: Array[String] = []
	for key in slots:
		var spec: Dictionary = slots[key]
		if OS.has_feature("all_hevc") and spec.event == "deal":
			var path := ROOT+str(key)+".ogv"
			if Video.has_clip(path): files.append(Video.catalog[path].file)
		if OS.has_feature("macos") and not AppSettings.muted and AppSettings.voice_enabled:
			var voice := AudioManager.dealer_line_path(spec.event,int(spec.variant))
			if not voice.is_empty(): voices.append(voice)
	if files.is_empty() and voices.is_empty(): return
	_media_cancel = Semaphore.new()
	_prepared = _loader.start(_read_media.bind(files,voices,_media_cancel),Thread.PRIORITY_LOW) == OK
	if not _prepared: _media_cancel = null

func _collect() -> void:
	if not _loader.is_started() or _loader.is_alive(): return
	var completed: Dictionary = _loader.wait_to_finish()
	if not _media_cancel: return
	_media_cancel = null
	if not GameState.table_motion_enabled():
		_prepared = false
		return
	_media = completed


func setup(mat: ShaderMaterial) -> void:
	surface = mat
	for player in [room,action]:
		player.expand = true
		player.mouse_filter = Control.MOUSE_FILTER_IGNORE
		player.position = Vector2(-8192,-8192)
		player.size = Vector2.ONE
		player.volume_db = -80
		add_child(player)
	if not FileAccess.file_exists(INDEX): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if not data is Dictionary: return
	slots = data
	for key in slots:
		var event: String = slots[key].event
		if not pools.has(event): pools[event] = []
		pools[event].append(key)
	room.loop = true
	GameState.fast_entry_started.connect(stop)
	GameState.room_left.connect(stop)
	GameState.session_reset.connect(_reset_media)
	NetworkClient.signed_out.connect(stop)
	if room is VideoStreamPlayer and OS.has_feature("macos"):
		GameState.snapshot_updated.connect(_request_reads)
		_replays = PlaybackCache.new(11)
		add_child(_replays)
	action.finished.connect(end_action)
	_ready_for_video = Video.has_clip(ROOT+"room.ogv")
	get_parent().visibility_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	if not _ready_for_video or not get_parent().is_visible_in_tree() or not GameState.table_motion_enabled():
		stop()
		return
	if room.stream == null:
		var stream = _replays.find_stream(ROOT+"room.ogv") if _replays else null
		if not stream: stream = Video.clip(ROOT+"room.ogv")
		if _replays and stream:
			room = _replays.acquire(stream,_plain_room)
		else:
			room.stream = stream
		if room.stream:
			room.play()
			_prepare()
			if _replays:
				_standby.clear()
				for event in ["deal","flop","turn","river","win","split"]:
					for key in pools.get(event,[]):
						_standby.append(ROOT+str(key)+".ogv")
				_prepare_frame = Engine.get_process_frames()+5
				_request_reads(GameState.snapshot)

func perform(event: String) -> bool:
	if not _ready_for_video or not GameState.table_motion_enabled() or not get_parent().is_visible_in_tree(): return false
	if not pools.has(event) or CinemaCast.mode=="film": return false
	if event=="wink":
		if not take.is_empty() or Time.get_ticks_msec()-_tap_at<3000: return false
		_tap_at = Time.get_ticks_msec()
	if CinemaCast.mode=="action": CinemaCast.cancel()
	var key: String = CinemaCast.rotation.pick("dealer/"+event,pools[event])
	var path := ROOT+key+".ogv"
	var stream = _replays.find_stream(path) if _replays else null
	if not stream: stream = Video.clip(path)
	if not stream: return false
	end_action()
	take = key
	add_to_group("active_film")
	started = Engine.get_process_frames()
	if _replays and stream:
		action = _replays.acquire(stream,_plain_action)
		action.finished.connect(end_action)
	else:
		action.stream = stream
	_collect()
	if OS.has_feature("all_hevc"):
		action.play(_media)
	else:
		action.play()
	if not action.is_playing():
		end_action()
		return false
	return true

func end_action() -> void:
	if take.is_empty(): return
	if voiced and AudioManager.is_char_speaking(Characters.DEALER_ID) and AudioManager._current_voice_cue==slots[take].event:
		AudioManager.stop_all_voices()
	remove_from_group("active_film")
	take = ""
	voiced = false
	_operation_weight = 0.0
	surface.set_shader_parameter("operation_mix",0.)
	_operation_texture = null
	surface.set_shader_parameter("operation",null)
	if action != _plain_action:
		action.finished.disconnect(end_action)
		_replays.retire(action)
		action = _plain_action
	else:
		action.stop()
		action.stream = null

func stop() -> void:
	_cancel_media()
	_cancel_reads()
	_standby.clear()
	end_action()
	if room.stream:
		surface.set_shader_parameter("room_live",false)
		_room_texture = null
		surface.set_shader_parameter("room_frame",null)
		if room != _plain_room:
			_replays.retire(room)
			room = _plain_room
		else:
			room.stop()
			room.stream = null

func _process(delta: float) -> void:
	if _reader: _collect_reads()
	# A cancelled job can finish after the table was hidden or changed pace.
	if not _prepared and _loader.is_started(): _collect()
	if not _ready_for_video or not get_parent().is_visible_in_tree(): return
	if not GameState.table_motion_enabled():
		stop()
		return
	if room.stream == null: _refresh()
	if _retry_media and not _loader.is_started() and room.stream and not _background and not GameState.is_my_turn():
		_prepare()
	# Engine delta may be smoothed after a missed drawable. Keep optional
	# I/O and decoder binds off the recovery frame, never gate playback.
	# Keep the original 20 ms allowance at 60 FPS, including its 20% margin.
	var budget_us := roundi(1200000.0 / Engine.max_fps) if Engine.max_fps > 0 else 20000
	var idle_budget := delta * 1000000.0 <= budget_us
	if _replays:
		var tick := Time.get_ticks_usec()
		idle_budget = idle_budget and (_last_tick_us == 0 or tick-_last_tick_us <= budget_us)
		_last_tick_us = tick
	if _pending_read and idle_budget: _plan_reads()
	# Theora binds synchronously. Spend at most one such call every other
	# frame, only at a visible idle table. Fall through immediately on deal.
	if not _background and not _reader and not _standby.is_empty() and Engine.get_process_frames() >= _prepare_frame \
			and idle_budget and take.is_empty() and GameState.snapshot.get("street") == "waiting" \
			and not GameState.is_my_turn() and not NetworkClient.room_recovering:
		_prepare_frame = Engine.get_process_frames()+2
		var path: String = _standby.pop_front()
		if not _replays.find_stream(path):
			var before := Time.get_ticks_usec()
			_replays.prepare(Video.clip(path),_plain_action)
			if Time.get_ticks_usec()-before > 6000:
				_prepare_frame = Engine.get_process_frames()+30
	# Take at most one already read public variant in a quiet gap. Do not
	# bind during an insert, voice, local turn, recovery or a slow frame.
	elif not _background and not _cast_queue.is_empty() and not _reader \
			and Engine.get_process_frames() >= _prepare_frame and idle_budget \
			and take.is_empty() and CinemaCast.active.is_empty() and not AudioManager.is_voice_playing() \
			and not GameState.is_my_turn() and not NetworkClient.room_recovering \
			and GameState.snapshot.get("street") in ["waiting","preflop","flop","turn","river"] \
			and not VoiceChat.transmitting and not VoiceChat.hands_free and not AudioManager.is_sfx_playing():
		_prepare_frame = Engine.get_process_frames()+3
		var path: String = _cast_queue.pop_front()
		if _read_paths.has(path):
			var before := Time.get_ticks_usec()
			CinemaCast.prepare_table_clip(path)
			# Leave a quiet half second after an expensive bind. Dropping
			# the queue would move every remaining miss onto a live action.
			if Time.get_ticks_usec()-before > 6000:
				_prepare_frame = Engine.get_process_frames()+30
	# Collect completed work during idle time, before a turn. No decoder,
	# draw, sound, or random choice until the actual dealer action.
	if _loader.is_started() and not GameState.is_my_turn():
		_collect()
		if OS.has_feature("all_hevc") and not _media.is_empty() and take.is_empty() and GameState.snapshot.get("street") == "waiting":
			var deal: String = pools["deal"][0]
			var sample: Dictionary = Video.catalog.get(ROOT+deal+".ogv",{})
			if not sample.is_empty(): action.prepare_surface(sample)
	if room.is_playing() and room.stream_position>0:
		# The decoder updates the pixels in place. Rebind only on a new texture.
		var frame: Texture2D = room.get_video_texture()
		if frame != _room_texture:
			_room_texture = frame
			surface.set_shader_parameter("room_frame",frame)
			surface.set_shader_parameter("room_live",frame != null)
	if take.is_empty(): return
	if CinemaCast.mode in ["film","action"]:
		end_action()
		return
	var spec: Dictionary = slots[take]
	var t: float = action.stream_position
	if t<=0: return
	var insert: Texture2D = action.get_video_texture()
	if insert != _operation_texture:
		_operation_texture = insert
		surface.set_shader_parameter("operation",insert)
	var weight := smoothstep(0,.14,minf(t,float(spec.seconds)-t))
	if weight != _operation_weight:
		_operation_weight = weight
		surface.set_shader_parameter("operation_mix",weight)
	if not voiced and t>=float(spec.delay):
		voiced = true
		_collect()
		AudioManager.play_dealer_take(spec.event,int(spec.variant),_media)

func _exit_tree() -> void:
	stop()
	if _reader:
		_reader.wait_to_finish()
		_reader = null
	if _loader.is_started(): _loader.wait_to_finish()
