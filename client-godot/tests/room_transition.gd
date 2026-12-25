extends Node

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1

func _ready() -> void:
	AppSettings.muted = true
	AppSettings.server_url = ""
	AppSettings.high_fx_quality = true
	NetworkClient.account = {"accountId": 1, "globalChips": 1000}
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child(main)
	CinemaCast.cancel()
	var cover = main._transition
	var movie: VideoStreamPlayer = cover.movie
	var reel := "--reel" in OS.get_cmdline_user_args()
	for actor in Characters.FIGHTERS.size():
		for arrive in [true, false]:
			AppSettings.character_id = actor
			if arrive:
				GameState.snapshot = {"roomCode":"123456","street":"waiting","handNumber":0,
					"config":{"maxPlayers":6,"smallBlind":10,"bigBlind":20,"initialChips":1000},
					"mySeatIndex":0,"seats":[{"id":"1","name":"玩家","seatIndex":0,
						"characterId":actor,"chips":1000,"status":"active","hasCards":false,
						"betThisStreet":0,"totalBetThisHand":0},null,null,null,null,null],
					"communityCards":[],"pots":[],"totalPot":0}
				main._home.entered_room.emit(true)
			else:
				GameState.snapshot = {}
				main._table.leave_completed.emit(actor)
			if not arrive:
				check(CinemaCast.active.is_empty(), "no intro under departure")
			var clip := "room_in.ogv" if arrive else "room_out.ogv"
			check(cover.visible and movie.stream.resource_path == CinemaCast.asset(actor,clip), "play %d %s" % [actor, arrive])
			await get_tree().create_timer(.2).timeout
			check(movie.is_playing() and movie.stream_position > 0, "decode")
			var frame := movie.get_video_texture().get_size()
			check(is_equal_approx(frame.aspect(), 9.0 / 16), "portrait source")
			check(is_equal_approx(movie.size.aspect(), frame.aspect()), "no stretching")
			check(movie.get_rect().encloses(Rect2(Vector2.ZERO,cover.size)), "full bleed")
			if reel or actor == Characters.FIGHTERS.size() - 1:
				await get_tree().create_timer(2.2).timeout
				check(not cover.visible and movie.stream == null, "automatic teardown")
				if not arrive:
					check(CinemaCast.active == main._home._sky.art_key and CinemaCast.actor == actor, "matching hall intro after departure")
			else:
				cover.stop()
	if reel:
		get_tree().quit(failures)
		return
	# Offline requests fail immediately, so the error marks when creation was attempted.
	var errors := []
	var capture := func(msg: String, _error: bool): errors.append(msg)
	main._home.toast_requested.connect(capture)
	main._lobby.toast_requested.connect(capture)
	GameState.snapshot = {"mySeatIndex": 0, "actingSeat": 0}
	main._home._start_quick_play({"characterId": 0})
	GameState.my_turn_started.emit({})
	check(cover.visible and not main._table.visible and errors.is_empty(), "quick play waits before creation")
	main._last_back_ms = -300
	main._request_back()
	check(not cover.visible and errors.size() == 1 and not main._home._joining, "skip continues once")
	GameState.snapshot = {}
	NetworkClient.account.merge({"playerName": main._lobby._effective_name(),
		"characterId": main._lobby._selected_char, "avatarId": main._lobby._selected_avatar}, true)
	main._lobby._submit_create_room()
	check(cover.visible and not main._table.visible and errors.size() == 1, "custom room waits before creation")
	await get_tree().create_timer(2.3).timeout
	check(not cover.visible and errors.size() == 2, "completion continues once")
	main._home._start_quick_play({"characterId": 0})
	main._show_home(false)
	check(not main._home._joining and errors.size() == 2, "navigation cancels pending creation")
	main._home.entered_room.emit(false)
	check(main._table.visible and not cover.visible, "created room does not replay arrival")
	main._show_home(false)
	main._home.entered_room.emit(true)
	check(main._table.visible and cover.visible, "live table underneath")
	main._last_back_ms = -300
	main._request_back()
	check(not cover.visible and not main._sheet.visible, "back skips only")
	main._table.leave_completed.emit(2)
	check(main._home.visible and cover.visible and movie.stream.resource_path.contains("chen-yao/room_out"), "depart as seated character")
	var tap := InputEventMouseButton.new()
	tap.position = cover.size * .5
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	get_viewport().push_input(tap, true)
	check(not cover.visible and CinemaCast.active.is_empty(), "tap skips both departure and intro")
	main._lobby.entered_room.emit(true)
	GameState.my_turn_started.emit({})
	check(not cover.visible and movie.stream == null, "turn interrupts")
	GameState.snapshot = {"mySeatIndex": 0, "actingSeat": 0}
	check(not cover.play(0,true), "already acting")
	GameState.snapshot = {}
	main._show_home(false)
	NetworkClient.room_entry_recovered.emit()
	check(not cover.visible and main._table.visible, "recovery")
	AppSettings.high_fx_quality = false
	check(not cover.play(0,true) and not cover.play(0,false), "effects off")
	AppSettings.high_fx_quality = true
	check(not cover.play(-1,false), "unknown actor")
	print("ROOM TRANSITION TEST ", failures, " failures")
	get_tree().quit(failures)
