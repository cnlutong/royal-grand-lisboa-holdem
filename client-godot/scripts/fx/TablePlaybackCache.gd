extends Node
## macOS only. Keep a bounded set of Theora players at frame zero, with their
## mixer callbacks disabled by stop(). No speculative choice or playback.
## Keys are immutable public media resources, never a seat or a table.
# The optional profiling listener only stores event times during play.
signal stream_bound(path: String, start_us: int, elapsed_us: int, standby: bool)

const IDLE_MS := 45000
const LEAVE_MS := 1500
var _limit: int
var _idle := {}
var _leave_at := 0
var _next_check := 0

func _init(limit: int) -> void:
	_limit = limit
	set_process(false)

func _ready() -> void:
	GameState.fast_entry_started.connect(clear)
	GameState.room_left.connect(_leave)
	GameState.snapshot_updated.connect(_enter)

func _leave() -> void:
	_leave_at = Time.get_ticks_msec() + LEAVE_MS

func _enter(_snapshot: Dictionary) -> void:
	if not GameState.table_motion_enabled(): clear()
	_leave_at = 0

func _bind(stream: VideoStream, template: VideoStreamPlayer, standby := false) -> VideoStreamPlayer:
	var player := VideoStreamPlayer.new()
	player.expand = true
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player.position = Vector2(-8192,-8192)
	player.size = Vector2.ONE
	player.loop = template.loop
	player.bus = template.bus
	player.volume_db = -80
	player.hide()
	get_parent().add_child(player)
	var start := Time.get_ticks_usec() if stream_bound.has_connections() else 0
	player.stream = stream
	if start:
		stream_bound.emit(stream.resource_path,start,Time.get_ticks_usec()-start,standby)
	return player

# Public inserts only. Never displace a used player for speculative work.
func has_room() -> bool:
	return _idle.size() < _limit

# No play(), no audio callback, no RNG.
func prepare(stream: VideoStream, template: VideoStreamPlayer) -> void:
	if not stream or _idle.has(stream) or not has_room() or not GameState.table_motion_enabled(): return
	var player := _bind(stream,template,true)
	if player.get_video_texture() == null:
		player.queue_free()
	else:
		_store(player)

# The cache is tiny. Use its own keys rather than maintaining a second
# reference to the resource after an eviction or a switch to fast mode.
func find_stream(path: String) -> VideoStream:
	if path.is_empty() or not GameState.table_motion_enabled(): return null
	for stream: VideoStream in _idle:
		if stream.resource_path == path: return stream
	return null

func acquire(stream: VideoStream, template: VideoStreamPlayer) -> VideoStreamPlayer:
	var player: VideoStreamPlayer
	if _idle.has(stream):
		player = _remove(stream)
	else:
		player = _bind(stream,template)
	player.show()
	return player

func retire(player: VideoStreamPlayer) -> void:
	player.hide()
	player.volume_db = -80
	# Rewind even after natural completion. This also flushes the audio
	# resampler before another presentation can start.
	player.stop()
	if not GameState.table_motion_enabled() or not player.is_inside_tree() or not player.stream \
			or player.stream_position != 0 or _idle.has(player.stream):
		player.queue_free()
		return
	_store(player)

func _store(player: VideoStreamPlayer) -> void:
	if _idle.size() >= _limit: _evict()
	var until := Time.get_ticks_msec()+IDLE_MS
	_idle[player.stream] = {"player":player,"until":until}
	if _idle.size() == 1: _next_check = until
	set_process(true)

func _remove(stream: VideoStream) -> VideoStreamPlayer:
	var player: VideoStreamPlayer = _idle[stream].player
	_idle.erase(stream)
	if _idle.is_empty():
		set_process(false)
	else:
		_next_check = _idle[_idle.keys()[0]].until
	return player

func _evict() -> void:
	# Insertion order is the order of the last stop or preparation.
	_remove(_idle.keys()[0]).queue_free()

func clear() -> void:
	for entry in _idle.values():
		entry.player.queue_free()
	_idle.clear()
	set_process(false)

func _process(_delta: float) -> void:
	if not GameState.table_motion_enabled():
		clear()
		return
	var now := Time.get_ticks_msec()
	# Spread expiry over frames. Entering fast mode clears all immediately.
	if not _idle.is_empty() and (now >= _next_check or (_leave_at and now >= _leave_at)):
		_evict()
