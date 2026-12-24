extends Node

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func expect(cue: String) -> void:
	var playing := []
	for player in AudioManager._sfx_pool:
		if player.playing:
			playing.append(player.stream)
	var bank: Array = AudioManager._sfx_cache.get(cue, [])
	var ok: bool = playing.is_empty() if cue.is_empty() else playing.size() == 1 and playing[0] in bank
	check(ok, "Expected cue '%s', got %s" % [cue, playing])
	AudioManager.stop_sfx()

func check_rotation() -> void:
	for cue in AudioManager._sfx_cache:
		var tone: bool = cue in ["click", "turn_ding"]
		var bank: Array = AudioManager._sfx_cache[cue]
		check(bank.size() == (1 if tone else 5), "Incomplete bank: " + cue)
		var previous = null
		for cycle in 4:
			var seen := {}
			for take in 5:
				AudioManager.play_sfx(cue)
				var player := AudioManager._sfx_pool[0]
				var current: Variant = player.pitch_scale if tone else player.stream
				check(player.playing and player.stream in bank, "Missing playback: " + cue)
				check(current != previous and not seen.has(current), "Repeated variant: " + cue)
				seen[current] = true
				previous = current
				AudioManager.stop_sfx()


func _ready() -> void:
	AppSettings.muted = false
	AppSettings.voice_enabled = false
	AppSettings.high_fx_quality = false
	check_rotation()
	var fx := FxDirector.new()
	var motion := TableMotion.new()
	add_child(motion)
	add_child(fx)
	fx.bind(motion, null)
	var hero := {"id":"p", "seatIndex":0, "characterId":-1, "totalBetThisHand":300, "chips":200}
	GameState.my_player_id = "p"
	GameState.snapshot = {"street":"preflop", "seats":[hero]}
	GameState.hand_started.emit(1)
	expect("deal")
	for street in ["flop","turn","river"]:
		GameState.street_changed.emit(street, [])
		expect(street)
	for cue in ["check","fold","call"]:
		GameState.player_acted.emit(hero, cue, 0)
		expect(cue)
	for row in [[0,""],[20,"bet"],[60,"raise"],[120,"reraise"]]:
		fx._on_snapshot({"handNumber":1,"street":"turn","currentHighestBet":row[0]})
		if row[0]:
			GameState.player_acted.emit(hero,"raise",row[0])
			expect(row[1])
	GameState.player_acted.emit(hero,"allin",300)
	GameState.allin_triggered.emit(hero,300)
	expect("allin")
	var side := {"playerId":"p", "seatIndex":0, "amount":50}
	var results := [{"winners":[{"playerId":"other","seatIndex":1}]},{"winners":[side]}]
	for row in [[50,"biglose"],[290,"lose"],[300,"payout"],[400,"win1"],[500,"win2"],[1300,"win3"]]:
		side.amount = row[0]
		fx._hand_gen += 1
		fx._on_showdown(results,GameState.snapshot)
		expect(row[1])
		fx._on_showdown(results,GameState.snapshot)
		expect("")
	hero.status = "folded"
	fx._hand_gen += 1
	fx._on_showdown([results[0]],GameState.snapshot)
	expect("biglose")
	fx._hand_gen += 1
	fx._on_showdown(results,{"seats":[]})
	expect("payout")
	# Server sends raise for both an opening bet and subsequent raises.
	GameState.snapshot = {"street":"flop", "currentHighestBet":0, "seats":[hero]}
	fx._on_snapshot(GameState.snapshot)
	for row in [[20,"bet"],[20,""],[60,"raise"]]:
		var amount: int = row[0]
		var next := hero.duplicate()
		next.lastAction = {"type":"raise", "amount":amount}
		GameState.apply_snapshot({"street":"flop","currentHighestBet":amount,"seats":[next]})
		check(next.lastAction.get("displayType","raise") == ("bet" if amount == 20 else "raise"), "opening bet label")
		expect(row[1])
	AppSettings.muted = true
	AudioManager.play_sfx("win3")
	expect("")
	AppSettings.muted = false
	AppSettings.high_fx_quality = true
	motion.show_net(Vector2(210,330), -350, true)
	check(motion.get_child(0).text == "净输 −350", "signed loss")
	AudioManager.play_sfx("bust")
	fx._on_room_left()
	expect("")
	await get_tree().create_timer(.4).timeout
	check(motion.get_child_count()==0, "clear presentation")
	print("Table sound tests: ", failures, " failures")
	get_tree().quit(1 if failures else 0)
