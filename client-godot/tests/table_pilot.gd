extends Node

func _ready() -> void:
	AppSettings.high_fx_quality = true
	AppSettings.muted = false
	AppSettings.voice_enabled = true
	AppSettings.character_volume = 100
	var table := TableView.new()
	add_child(table)
	var fx := FxDirector.new()
	add_child(fx)
	fx.table_view = table
	GameState.my_player_id = "0"
	var seats := []
	for i in 5:
		seats.append({"name":Characters.get_fighter(i).name,"id":str(i),"seatIndex":i,
			"characterId":i,"status":"active","hasCards":true,"chips":1200,
			"betThisStreet":0,"totalBetThisHand":60,"totalBuyIn":1200})
	seats[0].cards = [{"id":"Qc","rank":12,"suit":"clubs"},{"id":"Jc","rank":11,"suit":"clubs"}]
	var snapshot := {"config":{"maxPlayers":5,"smallBlind":10,"bigBlind":20,"initialChips":1200,"actionSeconds":30},
		"roomCode":"123456","street":"flop","handNumber":12,"mySeatIndex":0,"dealerSeat":1,
		"sbSeat":2,"bbSeat":3,"seats":seats,"pots":[],"totalPot":300,"actingSeat":null,
		"communityCards":[{"id":"As","rank":14,"suit":"spades"},{"id":"Kh","rank":13,"suit":"hearts"},{"id":"7d","rank":7,"suit":"diamonds"}]}
	GameState.snapshot = snapshot
	table._on_snapshot_updated(snapshot)
	await get_tree().create_timer(.7).timeout
	seats[0].betThisStreet = 40
	seats[0].chips -= 40
	seats[0].lastAction = {"type":"raise","amount":40}
	snapshot.totalPot += 40
	table._on_snapshot_updated(snapshot)
	fx._raise_cue = "bet"
	fx._on_player_acted(seats[0],"raise",40)
	await get_tree().create_timer(.4).timeout
	assert(CinemaCast.table_mix and CinemaCast.movie.volume_db == 0)
	assert(table._closeup.visible and table._closeup.action.text == "小注")
	assert(not AudioManager.is_voice_playing())
	await get_tree().create_timer(2.2).timeout
	assert(not CinemaCast.table_mix and not table._closeup.visible)
	if DisplayServer.get_name() == "headless":
		AppSettings.voice_enabled = false
		assert(fx.play_action(seats[0],"T07"))
		assert(CinemaCast.table_mix and CinemaCast.movie.volume_db <= -80)
		CinemaCast.cancel()
		AppSettings.voice_enabled = true
		AppSettings.muted = true
		assert(fx.play_action(seats[0],"T07"))
		assert(CinemaCast.movie.volume_db <= -80)
		CinemaCast.cancel()
		snapshot.presentationDurationMs = 3000
		snapshot.presentingSeat = 0
		assert(fx.play_action(seats[0],"T07"))
		assert(CinemaCast.active == "C02")
		if CinemaCast.table_mix:
			assert(table._closeup.action.text == "大注" and table._closeup.reserve.visible)
		CinemaCast.cancel()
	print("Table pilot PASS")
	get_tree().quit()
