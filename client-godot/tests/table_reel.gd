extends Control
var _closeup := preload("res://scripts/ui/TableCloseup.gd").new()

func cast_portrait(_seat: Dictionary) -> Control:
	return null

# -- 0:T07 3:C02 ... selects the exact installed table takes for visual review.
func _ready() -> void:
	AppSettings.high_fx_quality = true
	AppSettings.muted = false
	AppSettings.voice_enabled = true
	AppSettings.character_volume = 100
	var table := self
	var room := preload("res://scripts/ui/CinemaTable.gd").new()
	add_child(room)
	room.size = Vector2(426,932)
	add_child(_closeup)
	position.x = 2
	GameState.my_player_id = "review"
	GameState.snapshot = {"street":"flop","handNumber":1,"actingSeat":null,"seats":[]}
	var shots := OS.get_cmdline_user_args()
	if shots.is_empty():
		for id in CinemaCast.cast:
			var actor: Dictionary = CinemaCast.cast[id]
			for event in actor.pools:
				if event in ["D01","D02","D03","D05","C01","C04"]: continue
				for take in actor.pools[event]:
					if not take in CinemaCast.rotation.pools[id][event]:
						push_error("Missing table rotation "+id+":"+take)
						get_tree().quit(1)
						return
					shots.append(id+":"+take)
	await get_tree().create_timer(.4).timeout
	for shot in shots:
		var pair := shot.split(":")
		var id := int(pair[0])
		var take := pair[1]
		var seat := {"name":Characters.get_fighter(id).name,"characterId":id,"seatIndex":0,"id":"seat","chips":875}
		GameState.snapshot.seats = [seat]
		var kind := "film" if take.begins_with("C") else "action"
		if not CinemaCast.start(id,take,table,kind) or not CinemaCast.table_mix:
			push_error("Missing table movie "+shot)
			get_tree().quit(1)
			return
		table._closeup.begin(id,take.left(3),seat,null,take)
		await get_tree().create_timer(.33).timeout
		assert(table._closeup.visible and CinemaCast.movie.is_playing())
		assert(not CinemaCast.score.playing and not CinemaCast.accent.playing)
		assert(table._closeup.reserve.visible == (take=="C02"))
		if DisplayServer.get_name()=="headless":
			CinemaCast.cancel()
		else:
			await get_tree().create_timer(CinemaCast.duration-.08).timeout
	print("Table reel PASS ",shots.size())
	get_tree().quit()
