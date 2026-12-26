extends Node
## Offline only. Exercise the receive mixer with a local pilot in place of
## a network track. No room, microphone, or actual chat audio is used.

class Pilot:
	var phase := 0

	func poll(out: AudioStreamGeneratorPlayback) -> void:
		var frames := PackedVector2Array()
		frames.resize(out.get_frames_available())
		for i in frames.size():
			frames[i] = Vector2.ONE * (0.06 * sin(TAU * phase / 8.0))
			phase = (phase + 1) % 8
		if not frames.is_empty(): out.push_buffer(frames)

	func close() -> void:
		pass


var failures := 0
var ended := 0
var master := AudioEffectCapture.new()
var voice := AudioEffectCapture.new()
var rate := 48000


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func wait_ms(ms: int) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < ms:
		await get_tree().process_frame


func energy(frames: PackedVector2Array) -> float:
	var sum := 0.0
	for pair in frames: sum += pair.length_squared()
	return sum / maxi(1, frames.size() * 2)


func reduced_deal() -> void:
	AppSettings.high_fx_quality = false
	GameState.snapshot = {"street":"preflop", "config":{"paceMode":"normal"}, "seats":[]}
	var fx := FxDirector.new()
	add_child(fx)
	for spoken in [false, true]:
		# Prepare the historical takes, then exercise the actual 70% decision.
		AudioManager._variant_bags["sfx|deal"] = [0]
		AudioManager._variant_bags["99|deal"] = [6]
		AudioManager._last_variant.clear()
		master.clear_buffer()
		var chosen := 0
		while true:
			seed(chosen)
			if (randf() <= .7) == spoken: break
			chosen += 1
		seed(chosen)
		fx._on_hand_started(2)
		check(AudioManager.is_sfx_playing() and AudioManager._sfx_pool[0].stream.resource_path.ends_with("/deal.wav"), "next deal SFX missing")
		check(AudioManager.is_voice_playing() == spoken, "normal reduced branch mismatch")
		if spoken:
			var player := AudioManager._voice_player
			check(player.stream.resource_path.ends_with("/99/deal-6.wav") and player.pitch_scale == 1.0, "wrong dealer recording")
			check(absf(player.stream.get_length() - 3.68) < .001 and player.volume_db == 0.0, "normal deal gain or duration changed")
		await wait_ms(4150 if spoken else 1100)
		var frames := master.get_buffer(master.get_frames_available())
		check(energy(frames.slice(0,rate/2)) > .00001, "silent deal")
		var tail := energy(frames.slice(rate*3,rate*7/2) if spoken else frames.slice(rate*3/4))
		check((tail > .001 if spoken else tail < .0000001), "unexpected reduced tail PCM")
		check(not AudioManager.is_voice_playing() and ended == int(spoken), "dealer did not end naturally")
		print("Reduced deal seed=", chosen, " spoken=", spoken, " frames=", frames.size(), " tailPower=",tail," finished=",ended)
	fx.queue_free()


func add_remote() -> AudioStreamPlayer:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = rate
	generator.buffer_length = .16
	var player := AudioStreamPlayer.new()
	player.stream = generator
	VoiceChat.add_child(player)
	player.play()
	VoiceChat._listeners["offline"] = {"stream":Pilot.new(), "player":player, "playback":player.get_stream_playback()}
	VoiceChat.set_process(true)
	VoiceChat.hands_free = true
	return player


func measure(id: int, cue: String, volume: int, enabled: bool = true) -> float:
	AudioManager.set_voice_volume(id == 99,volume)
	AudioManager.set_voice_volume(id != 99,100-volume)
	AudioManager.set_voice_enabled(enabled)
	AudioManager._fast_last.erase("%d|%s" % [id, cue])
	master.clear_buffer()
	voice.clear_buffer()
	var before := ended
	AudioManager.fast_line(id,cue)
	var expected := enabled and volume > 0
	check(AudioManager.is_voice_playing() == expected, "wrong game voice state")
	await wait_ms(1200)
	var mixed := master.get_buffer(master.get_frames_available())
	var game := voice.get_buffer(voice.get_frames_available())
	var power := energy(game)
	var peak := 0.0
	var x := 0.0
	var y := 0.0
	# Quadrature projection onto the pilot. Voice and chat share Master.
	for i in mixed.size():
		var phase := TAU * (i % 8) / 8.0
		x += mixed[i].x * sin(phase)
		y += mixed[i].x * cos(phase)
		peak = maxf(peak, maxf(absf(mixed[i].x), absf(mixed[i].y)))
	var pilot := 2.0 * Vector2(x,y).length() / maxi(1,mixed.size())
	print("Fast ",id," ",cue," volume=",volume," enabled=",enabled," frames=",mixed.size()," voicePower=",power," pilot=",pilot," masterPeak=",peak)
	check(mixed.size() >= rate and absf(pilot-.06) < .004, "remote stream muted or attenuated")
	check(peak <= db_to_linear(-1.0) + .001, "master limiting")
	check(ended == before + int(expected) and not AudioManager.is_voice_playing(), "voice truncated")
	if expected:
		check(power > .00001 and energy(mixed) > .0019, "game voice not mixed")
	else:
		check(absf(energy(mixed) - .0018) < .00003, "game sound leaked into chat-only mix")
	return power * game.size()


func fast_mix() -> void:
	GameState.snapshot = {"config":{"paceMode":"fast"}}
	var peer := add_remote()
	await wait_ms(450)
	for id in [5,99]:
		var cue := "turn" if id == 99 else "raise"
		await measure(id,cue,0)
		var half := await measure(id,cue,50)
		var full := await measure(id,cue,100)
		check(full > 0 and absf(half/full - .25) < .01, "slider is not linear in amplitude")
		await measure(id,cue,100,false)
	AudioManager.set_voice_enabled(true)
	AudioManager.set_muted(true)
	AudioManager.fast_line(99,"turn")
	await wait_ms(250)
	# Capture taps run before the Master fader. Check the actual bus mute,
	# never interpret a pre-fader recording as proof of output silence.
	check(AudioServer.is_bus_mute(0) and not AudioManager.is_voice_playing(), "master mute ignored")
	AudioManager.set_muted(false)
	check(not AudioServer.is_bus_mute(0) and peer.playing and peer.volume_db == 0 and peer.bus == &"Master", "chat path changed")
	check(VoiceChat.hands_free and not VoiceChat.transmitting and not VoiceChat._mic.playing, "chat preferences or capture changed")
	VoiceChat.leave()


func _ready() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		push_error("Run the offline mixer test with --headless")
		get_tree().quit(1)
		return
	rate = int(AudioServer.get_mix_rate())
	AudioManager.set_muted(false)
	AudioManager.set_voice_enabled(true)
	AudioManager.set_voice_volume(true,100)
	AudioManager.set_voice_volume(false,100)
	AudioManager.voice_finished.connect(func(_id,_cue): ended += 1)
	var bus := AudioServer.get_bus_index("Voice")
	master.buffer_length = 6.0
	voice.buffer_length = 6.0
	AudioServer.add_bus_effect(0,master)
	AudioServer.add_bus_effect(bus,voice)
	await reduced_deal()
	await fast_mix()
	check(master.get_discarded_frames() == 0 and voice.get_discarded_frames() == 0, "PCM capture overflow")
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	AudioServer.remove_bus_effect(bus,AudioServer.get_bus_effect_count(bus)-1)
	# Flush the remote player's queued deletion and the mixer's last block.
	await wait_ms(300)
	print("Offline mix ", "PASS" if failures == 0 else "FAIL", " failures=",failures)
	get_tree().quit(int(failures > 0))
