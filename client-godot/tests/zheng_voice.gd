extends Node

var failed := false
var actions := 0

func verify(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true

func _ready() -> void:
	AppSettings.muted = false
	AppSettings.voice_enabled = true
	AudioManager.set_voice_volume(true, 25)
	AudioManager.set_voice_volume(false, 50)
	verify(AudioManager.play_voice(Characters.DEALER_ID, "deal") > 0, "dealer line")
	verify(is_equal_approx(AudioManager._voice_player.volume_db, linear_to_db(0.25)), "dealer volume")
	AudioManager.set_voice_volume(true, 0)
	verify(not AudioManager.is_voice_playing(), "mute active dealer")
	verify(AudioManager.play_voice(0, "check", 1, true, -1, 3) > 0, "character line")
	verify(is_equal_approx(AudioManager._voice_player.volume_db, 3 + linear_to_db(0.5)), "character gain")
	verify(AudioManager.play_voice(Characters.DEALER_ID, "deal") == 0 and AudioManager.is_char_speaking(0), "silent dealer cannot interrupt")
	AudioManager.set_voice_volume(true, 100)
	verify(is_equal_approx(AudioManager._voice_player.volume_db, 3 + linear_to_db(0.5)), "independent volumes")
	AudioManager.set_voice_volume(false, 100)
	verify(AudioManager._voice_player.volume_db == 3, "live volume preserves gain")
	AudioManager.stop_all_voices()
	var cues: Dictionary = AudioManager._manifest.chars["0"]
	var files := {}
	var longest := 0.0
	for cue in cues:
		for i in range(cues[cue].size()):
			var clip: Dictionary = cues[cue][i]
			var duration := AudioManager.play_voice(0, cue, 1.0, true, i)
			verify(duration > 0 and AudioManager.current_voice_text == clip.t, clip.f)
			if duration > 0:
				var stream := AudioManager._voice_player.stream
				verify(stream.resource_path.ends_with(clip.f) and absf(stream.get_length() - clip.d) < 0.02, clip.f)
				if cue in ["check","call","bet","raise","reraise","fold"]:
					longest = maxf(longest, stream.get_length())
			files[clip.f] = true
	verify(files.size() == 120 and cues.size() == 17, "incomplete bank")
	var last := AudioManager.current_voice_text
	for i in range(20):
		AudioManager.play_voice(0, "allin")
		verify(last != AudioManager.current_voice_text, "repeated allin")
		last = AudioManager.current_voice_text
	verify(AudioManager.play_voice(0, "check", 1, false) == 0 and AudioManager.current_voice_text == last, "busy channel")
	AudioManager.stop_all_voices()
	AppSettings.muted = true
	verify(AudioManager.play_voice(0, "bet") == 0, "mute")
	AppSettings.muted = false
	AppSettings.voice_enabled = false
	verify(AudioManager.play_voice(0, "fold") == 0, "disabled")
	AppSettings.voice_enabled = true

	var fx := FxDirector.new()
	for row in [["preflop",20,"raise"],["preflop",60,"raise"],["preflop",180,"reraise"],["flop",0,"raise"],["flop",30,"bet"],["flop",90,"raise"],["flop",300,"reraise"]]:
		fx._on_snapshot({"street":row[0],"currentHighestBet":row[1],"handNumber":1})
		verify(fx._raise_cue == row[2], str(row))
	GameState.my_player_id = "me"
	var final_snap := {"street":"showdown","handNumber":1,"seats":[{"id":"me","characterId":0}]}
	fx._on_snapshot(final_snap)
	final_snap.seats[0].hasShownCards = true
	fx._on_snapshot(final_snap)
	verify(AudioManager._current_voice_cue == "reveal", "voluntary reveal")
	AudioManager.stop_all_voices()
	fx._on_snapshot(final_snap)
	verify(not AudioManager.is_voice_playing(), "duplicate reveal")
	var stage := Control.new()
	stage.size = Vector2(430,932)
	add_child(stage)
	verify(CinemaCast.start(0,"C03",stage,"gallery"), "B2 start")
	var band: Vector2 = CinemaCast.movie.size
	verify(band.x > 0 and is_equal_approx(band.y * 16, band.x * 9), "H3 16:9")
	var cue_time := float(CinemaCast.spec.delay)
	CinemaCast._process(cue_time-.01)
	verify(not AudioManager.is_voice_playing(), "H3 opening silence")
	CinemaCast._process(0.02)
	verify(AudioManager._current_voice_cue == "sync" and AudioManager.current_voice_text == "全押！", "C03 voice")
	verify(AudioManager._voice_player.volume_db == 3.0, "H3 voice level")
	verify(CinemaCast.score.playing and CinemaCast.movie.is_playing(), "C03 media")
	verify(CinemaCast.movie.mouse_filter == Control.MOUSE_FILTER_IGNORE, "input passthrough")
	CinemaCast._process(3.0-cue_time-.02)
	verify(CinemaCast.active=="C03", "early exit")
	CinemaCast._process(0.02)
	verify(CinemaCast.active=="" and not CinemaCast.score.playing and not CinemaCast.movie.is_playing(), "deadline")
	verify(not AudioManager.is_char_speaking(0), "next hand")
	AppSettings.voice_enabled = false
	CinemaCast.start(0,"C03",stage,"gallery")
	CinemaCast._process(cue_time+.05)
	verify(not AudioManager.is_voice_playing() and CinemaCast.score.playing, "H3 voice switch")
	AppSettings.voice_enabled = true
	CinemaCast.cancel()
	AudioManager.play_voice(0, "check")
	verify(AudioManager._voice_player.volume_db == 0.0, "restore regular gain")
	AudioManager.stop_all_voices()
	stage.queue_free()
	fx.free()
	for row in [[-200,"biglose"],[-199,"lose"],[0,""],[199,"win1"],[200,"win2"],[999,"win2"],[1000,"win3"]]:
		var pots := [{"winners":[{"playerId":"me","amount":300},{"playerId":"other","amount":300}]},{"winners":[{"playerId":"me","amount":300+row[0]}]}]
		verify(FxDirector.settlement_cue({"id":"me","totalBetThisHand":600}, pots, 20) == row[1], str(row))
	var seat := {"id":"me","chips":0,"totalBetThisHand":500}
	verify(FxDirector.settlement_cue(seat, [], 20) == "bust", "bust")
	seat.pendingRebuy = 500
	verify(FxDirector.settlement_cue(seat, [], 20) == "biglose", "rebuy")
	GameState.player_acted.connect(func(_s,_a,_amt): actions += 1)
	var prev := {}
	var check := {"type":"check","handId":1}
	for step in [["flop",check],["flop",check],["turn",null],["turn",check]]:
		var snap := {"handNumber":1,"street":step[0],"seats":[{"id":"me","lastAction":step[1]}]}
		GameState._emit_diffs(prev,snap)
		prev = snap
	verify(actions == 2, "duplicate snapshots and repeated checks")
	print("Zheng voice test ", "FAILED" if failed else "PASS", " clips=", files.size(), " cues=", cues.size(), " max routine seconds=", longest)
	for player in AudioManager._sfx_pool:
		player.stop()
	await get_tree().create_timer(0.35).timeout
	get_tree().quit(1 if failed else 0)
