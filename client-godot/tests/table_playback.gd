extends Node
## Exercise real Theora playback, including replay after cancellation, natural
## completion, room transitions and stale finished callbacks.
const Cache = preload("res://scripts/fx/TablePlaybackCache.gd")
const ROOT := "res://assets/cast/dealer/"


func _check_standby(stage, table: TableView) -> void:
	var ids: Array[int] = [0,1]
	var rng: int = CinemaCast.rotation.rng.state
	var bags: Dictionary = CinemaCast.rotation.bags.duplicate(true)
	var candidates := CinemaCast.table_candidates(ids)
	assert(candidates.size() >= 8 and candidates.size() <= 48)
	assert(candidates[0].contains("zheng-haonan") and candidates[1].contains("shan-ya"))
	# The conformed T11 insert is catalogued under a different file.
	assert(CinemaCast.rotation.pools["0"].T11 == ["T11"])
	assert(CinemaCast.table_clips["zheng-haonan"].T11.path == "res://assets/cast/zheng-haonan/table/C03.ogv")
	assert(candidates.has(CinemaCast.table_clips["zheng-haonan"].T11.path))
	var all: Array[int] = [0,1,2,3,4,5,6]
	assert(CinemaCast.table_candidates(all).size() == 48)
	var cancel := Semaphore.new()
	cancel.post()
	assert(stage._read_clips(candidates,cancel).is_empty())
	var snap := {"street":"waiting","mySeatIndex":0,"actingSeat":0,
			"seats":[{"characterId":0},null,{"characterId":1},{"characterId":1}]}
	GameState.snapshot = snap
	stage._request_reads(snap)
	stage._process(.016)
	assert(not stage._reader and stage._cast_queue.is_empty())
	snap.actingSeat = null
	NetworkClient.room_recovering = true
	stage._process(.016)
	assert(not stage._reader)
	NetworkClient.room_recovering = false
	stage._process(.016)
	assert(stage._reader and stage._cast_queue == candidates.slice(0,10))
	stage.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(stage._cast_queue.is_empty() and not stage._cancel)
	for tick in 120:
		await get_tree().process_frame
		if not stage._reader: break
	assert(not stage._reader and stage._cast_queue.is_empty())
	stage.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	VoiceChat.hands_free = true
	for tick in 120:
		await get_tree().process_frame
		if not stage._reader and not stage._read_paths.is_empty(): break
	assert(stage._read_paths.has(candidates[1]) and stage._cast_queue == candidates.slice(0,10))
	stage._prepare_frame = 0
	stage._process(.016)
	assert(CinemaCast._replays._idle.is_empty())
	VoiceChat.hands_free = false
	stage._process(.040)
	assert(CinemaCast._replays._idle.is_empty())
	snap.actingSeat = 0
	stage._process(.016)
	assert(CinemaCast._replays._idle.is_empty())
	snap.actingSeat = 1
	# A smoothed delta must not start a bind immediately after a stall.
	stage._last_tick_us = Time.get_ticks_usec()-100000
	stage._process(.016)
	assert(CinemaCast._replays._idle.is_empty() and stage._cast_queue.size() == 10)
	var prior := 0
	# Ten preparations with up to 30 frames of backoff on a busy machine.
	for tick in 350:
		await get_tree().process_frame
		var count: int = CinemaCast._replays._idle.size()
		assert(count <= prior+1 and count <= 10)
		if count == 10: break
		prior = count
	assert(CinemaCast._replays._idle.size() == 10)
	for id in ids:
		for event in ["T11","T15"]:
			var slug: String = CinemaCast.cast[str(id)].slug
			var path: String = CinemaCast.table_clips[slug][event].path
			assert(CinemaCast._replays.find_stream(path))
	for entry in CinemaCast._replays._idle.values():
		assert(not entry.player.visible and not entry.player.is_playing() and entry.player.stream_position == 0)
	assert(CinemaCast.rotation.rng.state == rng and CinemaCast.rotation.bags == bags)
	assert(CinemaCast.active.is_empty())
	var clip: VideoStream = CinemaCast._replays.find_stream(candidates[1])
	var prepared: VideoStreamPlayer = CinemaCast._replays._idle[clip].player
	assert(CinemaCast.start(1,"T06",table,"action"))
	assert(CinemaCast.movie == prepared and prepared.is_playing() and prepared.stream_position == 0)
	assert(prepared.bus == "Voice" and is_zero_approx(prepared.volume_db))
	CinemaCast.cancel()
	assert(not prepared.is_playing() and prepared.stream_position == 0)
	stage._cancel_reads()
	stage._request_reads(snap)
	stage._plan_reads()
	assert(not stage._reader and stage._cast_queue == candidates.slice(0,10))
	stage._cast_queue.pop_front()
	assert(stage._read_candidates == candidates.slice(0,10))
	stage._cancel_reads()
	CinemaCast._replays.clear()
	print("Actor standby PASS roster, cancellation, recovery, local input, microphone, frame budget, limits, rotation, playback")

func _ready() -> void:
	get_tree().create_timer(25).timeout.connect(func(): get_tree().quit(2))
	AppSettings.high_fx_quality = true
	AppSettings.muted = false
	AppSettings.voice_enabled = true
	AppSettings.character_volume = 100
	var table := TableView.new()
	add_child(table)
	var stage = table._table_felt.dealer
	if not OS.has_feature("macos"):
		assert(not stage._replays and not CinemaCast._replays)
		print("Playback cache PASS native platform unaffected")
		get_tree().quit()
		return
	assert(stage._replays and CinemaCast._replays)
	var original_room: VideoStreamPlayer = stage.room
	var rotation_seed: int = CinemaCast.rotation.rng.state
	GameState.snapshot = {"street":"waiting"}
	var prior := 0
	for frame in 100:
		await get_tree().process_frame
		var count: int = stage._replays._idle.size()
		assert(count <= prior+1 and not stage.action.is_playing() and stage.take.is_empty())
		for entry in stage._replays._idle.values():
			assert(not entry.player.visible and not entry.player.is_playing() and entry.player.stream_position == 0)
		prior = count
		if stage._standby.is_empty(): break
	assert(prior == 10 and CinemaCast.rotation.rng.state == rotation_seed)
	await _check_standby(stage,table)
	var prepared: Dictionary = stage._replays._idle.duplicate()
	GameState.snapshot = {}
	var variants := {}
	for i in 12:
		assert(stage.perform("deal"))
		var player: VideoStreamPlayer = stage.action
		assert(player.is_playing() and player.stream_position == 0)
		assert(prepared[player.stream].player == player)
		assert(stage._replays.find_stream(player.stream.resource_path) == null)
		if variants.has(stage.take): assert(variants[stage.take] == player)
		variants[stage.take] = player
		# Startup can consume a whole timer in one tick. Observe real
		# internal updates, including the first one with zero delta.
		var ticks := 0
		while player.stream_position <= 0 and ticks < 12:
			await get_tree().process_frame
			ticks += 1
		print("insert=",i," ticks=",ticks," position=",player.stream_position)
		assert(player.is_playing() and player.stream_position > 0 and player.get_video_texture().get_width() > 0)
		stage.end_action()
		assert(not player.is_playing() and not player.visible and player.stream_position == 0)
		assert(not player.finished.is_connected(stage.end_action))
		assert(stage._replays.find_stream(player.stream.resource_path) == player.stream)
	assert(variants.size() == 2)
	assert(stage.perform("river"))
	for old in variants.values(): old.finished.emit()
	assert(stage.take.begins_with("river") and stage.action.is_playing())
	stage.end_action()
	table.hide()
	assert(not original_room.is_playing() and original_room.stream_position == 0)
	table.show()
	assert(stage.room == original_room and stage.room.loop and stage.room.is_playing())
	var shot: VideoStreamPlayer
	for i in 4:
		AppSettings.character_volume = 0 if i == 1 else 100
		assert(CinemaCast.start(0,"C02",table,"action"))
		if i: assert(CinemaCast.movie == shot)
		shot = CinemaCast.movie
		assert(shot.stream_position == 0 and shot.is_playing() and shot.bus == "Voice")
		assert(shot.volume_db <= -80 if i == 1 else is_zero_approx(shot.volume_db))
		await get_tree().create_timer(.12 if i != 2 else 3.3).timeout
		if i == 2: assert(CinemaCast.active.is_empty())
		else: assert(shot.stream_position > 0 and table._closeup.visible)
		CinemaCast.cancel()
		assert(not table._closeup.visible and not shot.visible and not shot.is_playing())
		assert(shot.stream_position == 0 and CinemaCast.movie.stream == null)
	var cache := Cache.new(2)
	add_child(cache)
	var template := VideoStreamPlayer.new()
	add_child(template)
	for key in ["deal_a","flop_a","turn_b"]:
		var clip := cache.acquire(load(ROOT+key+".ogv"),template)
		clip.play()
		cache.retire(clip)
		assert(cache._idle.size() <= 2)
	assert(not cache._idle.has(load(ROOT+"deal_a.ogv")))
	assert(cache.find_stream(ROOT+"deal_a.ogv") == null)
	assert(cache.find_stream(ROOT+"flop_a.ogv") == load(ROOT+"flop_a.ogv"))
	assert(cache.find_stream("") == null and cache.find_stream("res://missing.ogv") == null)
	table.hide()
	GameState.clear_room()
	await get_tree().create_timer(2.0).timeout
	for pool in [cache,stage._replays,CinemaCast._replays]:
		assert(pool._idle.is_empty() and not pool.is_processing())
	assert(not is_instance_valid(shot) and not is_instance_valid(original_room))
	table.show()
	assert(stage.perform("deal"))
	table.hide()
	assert(not stage._replays._idle.is_empty())
	GameState.preview_entry(true)
	assert(stage._replays._idle.is_empty() and CinemaCast._replays._idle.is_empty())
	assert(stage._replays.find_stream(ROOT+"room.ogv") == null)
	table.show()
	await get_tree().process_frame
	assert(not stage.room.is_playing() and not stage.perform("deal"))
	GameState.preview_entry(false)
	await get_tree().process_frame
	await get_tree().process_frame
	assert(stage.room.is_playing())
	print("Playback cache PASS 12 inserts, stale callbacks, mix, loop, natural finish, capacity, leave, fast entry")
	get_tree().quit()
