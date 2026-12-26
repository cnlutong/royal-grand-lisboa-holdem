extends Node
## Pace checks use the presentation itself, with no inference from lastAction.
const Transition = preload("res://scripts/fx/RoomTransition.gd")
const TableVideo = preload("res://scripts/fx/TableHevc.gd")
const FastLines = preload("res://scripts/fx/FastLines.gd")
const CUES := ["check", "call", "fold", "bet", "raise", "reraise", "allin"]
var failures := 0
var serial := 0
var fx := FxDirector.new()
var motion := TableMotion.new()
var gate = Transition.new()
var ended := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func state(actor: int, cue: String = "") -> Dictionary:
	var event := "raise" if cue in ["bet", "reraise"] else cue
	var seat := {"id":"p", "seatIndex":0, "characterId":actor, "chips":210,
		"status":"active", "betThisStreet":0, "totalBetThisHand":100}
	if event:
		seat.lastAction = {"handId":3, "type":event, "amount":60}
		if event == "allin":
			seat.chips = 0
			seat.status = "allin"
			seat.lastAction.type = "call"  # all-in by calling
	var snap := {"roomCode":"TESTFX", "handNumber":3, "street":"flop",
		"config":{"paceMode":"fast", "bigBlind":20}, "turnId":serial,
		"stateVersion":serial*2 + (1 if event else 0), "seats":[seat], "totalPot":100,
		"actingSeat":null if event else 0, "presentingSeat":0 if event else null,
		"communityCards":[], "mySeatIndex":null}
	if event:
		snap.presentationCue = cue
		snap.presentationDurationMs = 1800 if cue == "allin" else 1200
	return snap


func present(actor: int, cue: String) -> Dictionary:
	serial += 1
	GameState.apply_snapshot(state(actor))
	var snap := state(actor,cue)
	GameState.apply_snapshot(snap)
	return snap


func no_sfx() -> bool:
	for player in AudioManager._sfx_pool:
		if player.playing: return false
	return true


func observe_fade() -> void:
	# Flush the deferred presentation first. A SceneTreeTimer can consume a
	# preceding busy frame's delta and emit before this frame's tween runs.
	await get_tree().process_frame
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 120:
		await get_tree().process_frame
	check(AudioManager._fast_fade == null, "fade not settled")


func lineup(paced: bool, alternate: bool) -> void:
	var start_count: int = AudioManager.fast_diagnostics.get("played", 0)
	var total := 0
	var output := OS.get_environment("DP_TEST_VOICE_PCM") if paced else ""
	var tap := AudioEffectCapture.new()
	var bus := AudioServer.get_bus_index("Voice")
	if output:
		check(AudioServer.get_driver_name() == "Dummy" and AudioServer.get_mix_rate() == 48000, "PCM probe requires 48 kHz offline driver")
		tap.buffer_length = 2.5
		AudioServer.add_bus_effect(bus,tap,0) # Dry signal before the high-pass filter.
	for actor in 7:
		for cue in CUES:
			var previous := ""
			for i in (1 if paced else 2):
				var key := "%d|%s" % [actor, cue]
				if alternate:
					AudioManager._fast_last[key] = AudioManager._fast_variant(actor, cue)
				if output: tap.clear_buffer()
				var snap := present(actor, cue)
				await get_tree().process_frame
				var player := AudioManager._voice_player
				check(AudioManager.is_char_speaking(actor) and AudioManager._current_voice_cue == cue, "voice mismatch " + key)
				check(player.pitch_scale == 1 and player.stream != null, "original speed " + key)
				if player.stream == null or not AudioManager._fast_last.has(key): continue
				var take := player.stream.resource_path.get_file().get_basename()
				check(take != previous and take in FastLines.TAKES[actor][cue], "wrong/repeated take " + key)
				check(player.stream.get_length() <= (1.7 if cue == "allin" else 1.1), "long " + key)
				check(player.stream.resource_path == AudioManager.VOICES_BASE + CinemaCast.cast[str(actor)].voices[cue][AudioManager._fast_last[key]].f, "wrong actor " + key)
				previous = take
				total += 1
				if paced:
					var began := Time.get_ticks_msec()
					# Physics catch-up can expire a SceneTreeTimer early on a busy machine.
					# Compare the actual monotonic wall interval against the native audio clock.
					while Time.get_ticks_msec() - began < snap.presentationDurationMs:
						await get_tree().process_frame
					check(not player.playing and ended == total, "line cut " + key)
					print(key, " ", take, " elapsedMs=", Time.get_ticks_msec() - began)
					if output:
						var frames := tap.get_buffer(tap.get_frames_available())
						var file := FileAccess.open(output.path_join("%d-%s-%s.f32" % [actor, cue, take]), FileAccess.WRITE)
						check(file != null and not frames.is_empty(), "PCM unavailable " + key)
						if file:
							file.store_buffer(frames.to_byte_array())
							file.close()
				else:
					AudioManager.stop_all_voices()
	if output:
		check(tap.get_discarded_frames() == 0, "PCM tap overrun")
		AudioServer.remove_bus_effect(bus,0)
	check(int(AudioManager.fast_diagnostics.get("played", 0)) == start_count + total, "one voice per action")
	check(total == (49 if paced else 98), "incomplete lineup")
	print("Lineup ", total, " takes, paced=", paced, " alternate=",alternate, " ended=",ended)


func volume_and_priority() -> void:
	for volume in [0,50,100]:
		AudioManager.set_voice_volume(false,volume)
		AudioManager.set_voice_volume(true,volume)
		present(5,"raise")
		await get_tree().process_frame
		check(AudioManager.is_voice_playing() == (volume != 0), "character volume")
		if volume:
			check(is_equal_approx(AudioManager._voice_player.volume_db, -4.0 + linear_to_db(volume/100.0)), "character gain")
			AudioManager.fast_line(99,"win")
			check(AudioManager.is_char_speaking(5), "dealer preempted action")
			AudioManager.stop_all_voices()
		AudioManager.fast_line(99,"flop")
		check(AudioManager.is_voice_playing() == (volume != 0), "dealer volume")
		if volume:
			check(is_equal_approx(AudioManager._voice_player.volume_db, -10.0 + linear_to_db(volume/100.0)), "dealer gain")
		AudioManager.stop_all_voices()
	AudioManager.set_muted(true)
	present(0,"raise")
	await get_tree().process_frame
	check(not AudioManager.is_voice_playing(), "voice leaked under mute")
	AudioManager.set_muted(false)
	AudioManager.set_voice_enabled(false)
	present(0,"fold")
	await get_tree().process_frame
	check(not AudioManager.is_voice_playing(), "disabled game voice leaked")
	AudioManager.set_voice_enabled(true)
	AudioManager.fast_line(99,"deal")
	present(1,"allin")
	await observe_fade()
	check(AudioManager.is_char_speaking(1) and AudioManager._current_voice_cue == "allin", "critical action did not preempt dealer")
	AudioManager.stop_all_voices()
	present(0,"call")
	present(2,"allin")
	await get_tree().process_frame
	check(AudioManager.is_char_speaking(2) and AudioManager._current_voice_cue == "allin", "backlogged action played")
	AudioManager.stop_all_voices()


func cue_integrity() -> void:
	# A matching take ID is not sufficient. Several actors share the same IDs.
	var original := AudioManager._manifest
	AudioManager._manifest = original.duplicate(true)
	var clips: Array = AudioManager._manifest.chars["0"].raise
	AudioManager._fast_last.erase("0|raise")
	var first := AudioManager._fast_variant(0,"raise")
	clips[first].f = "shan-ya/V23.wav"
	present(0,"raise")
	await get_tree().process_frame
	check(AudioManager.is_char_speaking(0) and AudioManager._voice_player.stream.resource_path.ends_with("/zheng/V77.wav"), "cross-actor file accepted or valid alternate skipped")
	AudioManager.stop_all_voices()
	AudioManager._fast_last.erase("0|raise")
	for clip in clips:
		if clip.id == "V77": clip.f = "zheng/V10.wav"
	var missing: int = AudioManager.fast_diagnostics.get("missing", 0)
	present(0,"raise")
	await get_tree().process_frame
	check(not AudioManager.is_voice_playing() and AudioManager.fast_diagnostics.get("missing", 0) == missing + 1, "invalid bank did not fail silently")
	AudioManager._manifest = original
	AudioManager.stop_all_voices()
	present(99,"deal")
	await get_tree().process_frame
	check(not AudioManager.is_voice_playing(), "invalid seat spoke as dealer")
	AudioManager.stop_all_voices()
	# Correction in the same receive batch, before the cue is selected.
	var allin := present(1,"call").duplicate(true)
	allin.stateVersion += 1
	allin.seats[0].status = "allin"
	allin.seats[0].chips = 0
	GameState.apply_snapshot(allin)
	await get_tree().process_frame
	check(AudioManager.is_char_speaking(1) and AudioManager._current_voice_cue == "allin", "all-in call announced as a call")
	AudioManager.stop_all_voices()


func fading_action() -> void:
	for change in ["dealer_zero", "character_zero", "mute", "changed_cue", "allin", "restoring", "leave"]:
		GameState.snapshot = state(2)
		AudioManager.fast_line(99,"deal")
		GameState.snapshot = state(2,"raise")
		AudioManager.fast_line(2,"raise")
		check(AudioManager._fast_fade != null, "did not overlap dealer for " + change)
		match change:
			"dealer_zero": AudioManager.set_voice_volume(true,0)
			"character_zero": AudioManager.set_voice_volume(false,0)
			"mute": AudioManager.set_muted(true)
			"changed_cue": GameState.snapshot.presentationCue = "fold"
			"allin": GameState.snapshot.seats[0].status = "allin"
			"restoring": GameState.restoring_snapshot = true
			"leave": GameState.clear_room()
		var started := Time.get_ticks_msec()
		await observe_fade()
		print("Fade case=",change," elapsedMs=",Time.get_ticks_msec()-started," cue=",AudioManager._current_voice_cue)
		if change == "dealer_zero":
			check(AudioManager.is_char_speaking(2) and AudioManager._current_voice_cue == "raise", "dealer slider cancelled character action")
		elif change in ["allin","changed_cue"]:
			var corrected := "allin" if change == "allin" else "fold"
			check(AudioManager.is_char_speaking(2) and AudioManager._current_voice_cue == corrected, "stale cue after correction " + change)
		else:
			check(not AudioManager.is_voice_playing(), "stale fade after " + change)
		AudioManager.stop_all_voices()
		GameState.restoring_snapshot = false
		AudioManager.set_muted(false)
		AudioManager.set_voice_volume(true,100)
		AudioManager.set_voice_volume(false,100)


func interruptions() -> void:
	var restored := state(0,"call")
	serial += 1
	restored.turnId = serial
	GameState.set_session("TESTFX", "p", "", restored)
	GameState.apply_snapshot(restored.duplicate(true))
	await get_tree().process_frame
	check(not AudioManager.is_voice_playing(), "restore replayed old action")
	present(0,"raise")
	fx.notification(NOTIFICATION_APPLICATION_PAUSED)
	fx.notification(NOTIFICATION_APPLICATION_RESUMED)
	await get_tree().process_frame
	check(not AudioManager.is_voice_playing(), "late action after background")
	AudioManager.fast_line(99,"turn")
	present(3,"fold")
	await get_tree().process_frame
	fx.notification(NOTIFICATION_APPLICATION_PAUSED)
	await get_tree().create_timer(.1).timeout
	check(not AudioManager.is_voice_playing() and not AudioManager._fast_fade, "fade escaped background")
	fx.notification(NOTIFICATION_APPLICATION_RESUMED)
	var replaced := present(0,"raise").duplicate(true)
	replaced.seats[0].id = "replacement"
	replaced.seats[0].characterId = 2
	GameState.apply_snapshot(replaced)
	await get_tree().process_frame
	check(not AudioManager.is_voice_playing(), "replacement seat spoke for departed player")
	var missing: int = AudioManager.fast_diagnostics.get("missing", 0)
	present(0,"unknown")
	await get_tree().process_frame
	check(not AudioManager.is_voice_playing() and AudioManager.fast_diagnostics.get("missing", 0) == missing + 1, "wrong substitute")
	present(3,"call")
	var next := state(3)
	next.handNumber += 1
	GameState.apply_snapshot(next)
	await get_tree().process_frame
	check(not AudioManager.is_voice_playing(), "late action after hand change")


func cancelled_dealer_loads(stage) -> void:
	if not OS.has_feature("macos") and not OS.has_feature("all_hevc"): return
	# Keep the host hidden, so only an explicit collection can publish a bank.
	# Exercise cancellation both while reading and after the OS read finished.
	for reason in ["fast", "leave", "account", "stop"]:
		GameState.clear_room()
		stage._prepare()
		check(stage._loader.is_started() and stage._prepared, "no dealer load " + reason)
		if reason == "leave":
			var deadline := Time.get_ticks_msec() + 4000
			while stage._loader.is_alive() and Time.get_ticks_msec() < deadline:
				await get_tree().process_frame
			check(stage._loader.is_started() and not stage._loader.is_alive(), "no unclaimed dealer result")
		match reason:
			"fast": GameState.preview_entry(true)
			"leave": GameState.clear_room()
			"account": NetworkClient.signed_out.emit()
			"stop": stage.stop()
		check(not stage._prepared and stage._media.is_empty(), "dealer load not invalidated " + reason)
		var until := Time.get_ticks_msec() + 4000
		while stage._loader.is_started() and Time.get_ticks_msec() < until:
			await get_tree().process_frame
		check(not stage._loader.is_started(), "cancelled loader still awaiting collection " + reason)
		stage._collect()
		check(not stage._loader.is_started() and not stage._prepared and stage._media.is_empty(),
			"cancelled dealer result published " + reason)
		print("Dealer cancel ", reason, " cache=", stage._media.size(), " pending=",stage._loader.is_started())
	GameState.clear_room()


func mode_cycles() -> void:
	var host := Control.new()
	host.hide()
	add_child(host)
	var stage = preload("res://scripts/ui/DealerStage.gd").new()
	host.add_child(stage)
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/ui/table_felt.gdshader")
	stage.setup(material)
	await cancelled_dealer_loads(stage)
	host.show()
	for cycle in 20:
		GameState.clear_room()
		GameState.snapshot = {"config":{"paceMode":"normal"}}
		check(gate.play(cycle%7, true), "normal transition missing")
		gate.stop()
		AudioManager.play_wager("call",50)
		AudioManager.play_voice(cycle%7,"bet")
		GameState.apply_snapshot(state(cycle%7))
		var starts := TableVideo.clip_requests
		var sounds := AudioManager.sfx_starts
		check(not gate.play(cycle%7, false) and not gate.play(cycle%7, true), "fast transition")
		check(not stage.perform("wink") and not stage.perform("deal"), "fast dealer")
		check(not CinemaCast.start(cycle%7,"C02",host,"gallery"), "gallery leaked")
		CinemaCast.theme(cycle%7, host)
		AudioManager.play_sfx("click")
		motion.chips_fly(Vector2.ZERO, Vector2.ONE,100,1)
		motion.show_net(Vector2.ZERO,500,true)
		var targets: Array[Vector2] = [Vector2.ONE]
		motion.deal_cards(Vector2.ZERO,targets)
		await get_tree().process_frame
		check(TableVideo.clip_requests == starts and AudioManager.sfx_starts == sounds and no_sfx(), "fast source started")
		check(not stage.room.is_playing() and not stage.action.is_playing() and not CinemaCast.movie.is_playing() and not CinemaCast.score.playing, "decoder active")
		check(not stage._prepared and stage._media.is_empty(), "dealer bank retained in fast mode")
		check(not AudioManager.is_voice_playing() and motion.get_child_count() == 0, "cross-room residue")
		check(AppSettings.high_fx_quality, "preference rewritten")
	host.queue_free()


func _ready() -> void:
	AppSettings.high_fx_quality = true
	AppSettings.muted = false
	AppSettings.voice_enabled = true
	AppSettings.character_volume = 100
	AppSettings.dealer_volume = 100
	add_child(motion)
	add_child(fx)
	add_child(gate)
	fx.bind(motion, null)
	var options := OS.get_cmdline_user_args()
	var paced := "--paced" in options or "--paced-alt" in options
	AudioManager.voice_finished.connect(func(_id,_cue): ended += 1)
	var variants := AudioManager._last_variant.duplicate()
	var cooldowns := AudioManager._last_played_ms.duplicate()
	await lineup(paced, "--paced-alt" in options)
	check(variants == AudioManager._last_variant and cooldowns == AudioManager._last_played_ms, "fast playback changed normal rotation")
	if not paced:
		var snap := present(3,"reraise")
		await get_tree().process_frame
		check(AudioManager.is_char_speaking(3) and AudioManager._current_voice_cue == "reraise", "authoritative reraise missing")
		check(no_sfx(), "fast table played non-voice audio")
		check(not gate.play(0,true), "transition decoder started")
		check(motion.get_child_count()==0, "fast table flew chips")
		gate.stop()
		AudioManager.stop_all_voices()
		GameState.apply_snapshot(snap.duplicate(true))
		await get_tree().process_frame
		check(not AudioManager.is_voice_playing(), "duplicate presentation replayed")
		await volume_and_priority()
		await cue_integrity()
		await fading_action()
		await interruptions()
	check(AudioManager.sfx_starts == 0 and TableVideo.clip_requests == 0, "unexpected SFX/clip requests")
	print("Fast mode clip requests=",TableVideo.clip_requests," SFX starts=",AudioManager.sfx_starts," voice=", AudioManager.fast_diagnostics)
	if not paced: await mode_cycles()
	GameState.clear_room()
	await get_tree().create_timer(.3).timeout
	print("Fast audio ", "PASS" if failures == 0 else "FAIL", " failures=",failures)
	get_tree().quit(int(failures > 0))
