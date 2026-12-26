extends Control
## Independent replay checkpoints. The participant sees the table, then a blank screen.
## The host scores the answers separately. No pauses or prompts in real games.
const CASES := [["check",7],["fold",5],["side",3],["check",17],["cinema",3],
	["fold",13],["check",9],["side",7],["check",15],["cinema",7]]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()<2 or args[1] not in ["normal","fast"]:
		get_tree().quit(2)
		return
	AppSettings.muted = false
	AppSettings.voice_enabled = true
	AppSettings.high_fx_quality = true
	seed(51112634)
	var table := TableView.new()
	var fx := TableMotion.new()
	var director := FxDirector.new()
	table.hide()
	add_child(table)
	add_child(fx)
	add_child(director)
	director.bind(fx,table)
	for trial in CASES:
		var file := args[0].path_join("%s-%s.json" % [trial[0],args[1]])
		var data: Array = JSON.parse_string(FileAccess.get_file_as_string(file))
		var last: int = trial[1]
		await get_tree().create_timer(1.0).timeout
		# Each movie segment starts in the foreground. An offline movie writer
		# can lose window focus between cuts. Keep the live game untouched.
		if not Engine.get_write_movie_path().is_empty() and director._background:
			print("replay segment resumed after focus loss")
			director.notification(NOTIFICATION_APPLICATION_RESUMED)
		for i in range(last-2,last+1):
			var snap: Dictionary = data[i].snapshot
			if snap.get("turnDeadline")!=null: snap.turnDeadline = int(Time.get_unix_time_from_system()*1000)+30000
			if i==last-2:
				GameState.set_session(snap.roomCode,snap.myPlayerId,"",snap)
				table.show()
				table.on_entered_table()
				await get_tree().create_timer(1.0).timeout
			elif i==last-1:
				GameState.apply_snapshot(snap)
				assert(snap.presentingSeat!=null and snap.actingSeat==null)
				await get_tree().create_timer(snap.presentationDurationMs/1000.).timeout
			else:
				GameState.apply_snapshot(snap)
				assert(snap.actingSeat!=null)
				var prev: Dictionary = data[i-1].snapshot
				var actor: Dictionary = prev.seats[int(prev.presentingSeat)]
				var hero := GameState.get_my_seat()
				var amount := mini(int(hero.chips),maxi(0,int(snap.currentHighestBet-hero.betThisStreet)))
				print(trial[0]," ",i," | ",actor.name," ",actor.lastAction.type," ",actor.lastAction.get("amount",0),
					" | ",snap.seats[int(snap.actingSeat)].name," seat ",int(snap.actingSeat)+1," | ",amount)
				await get_tree().create_timer(1.0).timeout
		table.hide()
		GameState.clear_room()
		AudioManager.stop_all_voices()
		AudioManager.stop_sfx()
		CinemaCast.cancel()
	await get_tree().create_timer(1.0).timeout
	if args[1]=="fast":
		print("checkpoint_audio=",AudioManager.fast_diagnostics," background=",director._background)
		assert(AudioManager.fast_diagnostics.get("played",0)==CASES.size())
		assert(AudioManager.fast_diagnostics.get("late",0)==0)
	print("PACE REVIEW PASS checkpoints=",CASES.size())
	get_tree().quit()
