extends Control
var _closeup := preload("res://scripts/ui/TableCloseup.gd").new()
var room := preload("res://scripts/ui/CinemaTable.gd").new()
var transition := preload("res://scripts/fx/RoomTransition.gd").new()
var label := Label.new()
var errors := 0

func cast_portrait(_seat: Dictionary) -> Control:
	return null

func check(ok: bool, message: String) -> void:
	if not ok: errors += 1
	print("DPProbe ",message," pass=",ok)

func _ready() -> void:
	AppSettings.high_fx_quality = true
	add_child(room)
	room.size = Vector2(426,932)
	add_child(_closeup)
	position.x = 2
	GameState.my_player_id = "review"
	GameState.snapshot = {"street":"flop","handNumber":1,"actingSeat":null,"seats":[]}
	label.position = Vector2(32,340)
	add_child(label)
	add_child(transition)
	await get_tree().create_timer(.8).timeout
	for shot in ["1:C03F","2:C06B","5:T12B","6:T12B","0:T10C","3:T06D","4:C09D","0:T07"]:
		var pair: PackedStringArray = shot.split(":")
		var id := int(pair[0])
		var take := pair[1]
		var seat := {"name":Characters.get_fighter(id).name,"characterId":id,"seatIndex":0,"id":"seat","chips":875}
		GameState.snapshot.seats = [seat]
		var kind := "film" if take.begins_with("C") else "action"
		var t0 := Time.get_ticks_msec()
		label.text = "HEVC + AAC   "+take
		if not CinemaCast.start(id,take,self,kind):
			check(false,shot)
			continue
		_closeup.begin(id,take.left(3),seat,null,take)
		var first := -1
		var frames := 0
		var sound := false
		while not CinemaCast.active.is_empty() and Time.get_ticks_msec()-t0 < 7500:
			await get_tree().process_frame
			if _closeup.visible and first < 0: first = Time.get_ticks_msec()-t0
			frames = CinemaCast.movie.shown
			sound = sound or CinemaCast.movie.sound.playing
		check(first>=0 and frames>10 and sound,"%s first_ms=%d frames=%d audio=%s"%[shot,first,frames,sound])
		CinemaCast.cancel()
	for event in ["deal","turn"]:
		label.text = "HEVC   "+event
		var ok := room.dealer.perform(event)
		await get_tree().create_timer(.85).timeout
		check(ok and room.dealer.action.shown>5,event+" frames="+str(room.dealer.action.shown))
		room.dealer.end_action()
	for incoming in [true,false]:
		var ok := transition.play(1,incoming,true)
		await get_tree().create_timer(1.0).timeout
		check(ok and transition.movie.shown>5,"room "+str(incoming))
		transition.skip()
	for take in ["C02","P01B"]:
		label.text = "HEVC   "+take
		# Keep the separate gallery soundtrack muted for this decoder test.
		AppSettings.muted = true
		var ok := CinemaCast.start(0,take,self,"gallery")
		await get_tree().create_timer(1.3).timeout
		check(ok and CinemaCast.movie.shown>5,"gallery "+take)
		CinemaCast.cancel()
	var bg = room.dealer.room
	check(bg.is_playing() and bg.stream_position>bg.stream.seconds and bg.shown>100,"loop "+str(bg.stream_position))
	label.text = "DP HEVC   " + ("PASS" if errors==0 else "FAIL")
	print("DPProbe finished errors=",errors)
