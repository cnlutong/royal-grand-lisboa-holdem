extends Node

## Manages character/dealer voice lines (from res://assets/voices/manifest.json)
## and synthesized low-latency casino SFX (chips, cards, gong, win fanfare)
## without requiring external SFX audio packs.

const VOICES_BASE := "res://assets/voices/"

signal voice_finished(char_id: int, cue: String)

var _manifest: Dictionary = {}
var _last_variant: Dictionary = {} # "char|cue" -> int
var _variant_bags: Dictionary = {} # "char|cue" -> Array[int] (shuffle bag for even variety)
var _cooldown_ms: Dictionary = {} # char_id -> int
var _voice_player: AudioStreamPlayer
var _current_voice_char: int = -1
var _current_voice_cue: String = ""
var _sfx_pool: Array[AudioStreamPlayer] = []
var _hero_sfx_player: AudioStreamPlayer
var _sfx_cache: Dictionary = {} # name -> AudioStreamWAV


func _ready() -> void:
	_load_manifest()
	_apply_audio_settings()
	_build_voice_player()
	_build_sfx_pool()
	_prebake_sfx()


func _build_voice_player() -> void:
	# Single exclusive global voice channel — guarantees two voices NEVER play simultaneously!
	_voice_player = AudioStreamPlayer.new()
	_voice_player.bus = "Voice"
	_voice_player.finished.connect(_on_voice_finished)
	add_child(_voice_player)


func _on_voice_finished() -> void:
	var cid := _current_voice_char
	var cue := _current_voice_cue
	_current_voice_char = -1
	_current_voice_cue = ""
	if cid >= 0:
		voice_finished.emit(cid, cue)


func is_voice_playing() -> bool:
	return _voice_player != null and is_instance_valid(_voice_player) and _voice_player.playing


func is_char_speaking(char_id: int) -> bool:
	return is_voice_playing() and _current_voice_char == char_id


func _load_manifest() -> void:
	var path := VOICES_BASE + "manifest.json"
	if not FileAccess.file_exists(path):
		return
	var txt := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		_manifest = parsed


func _apply_audio_settings() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, AppSettings.muted)
	var voice_idx := AudioServer.get_bus_index("Voice")
	if voice_idx >= 0:
		AudioServer.set_bus_mute(voice_idx, not AppSettings.voice_enabled)


func set_muted(muted: bool) -> void:
	AppSettings.muted = muted
	AppSettings.save_settings()
	_apply_audio_settings()
	if muted:
		stop_all_voices()


func set_voice_enabled(enabled: bool) -> void:
	AppSettings.voice_enabled = enabled
	AppSettings.save_settings()
	_apply_audio_settings()
	if not enabled:
		stop_all_voices()


func play_voice(char_id: int, cue: String, chance: float = 1.0, interrupt: bool = true, variant: int = -1) -> float:
	if AppSettings.muted or not AppSettings.voice_enabled:
		return 0.0
	if chance < 1.0 and randf() > chance:
		return 0.0

	var chars: Dictionary = _manifest.get("chars", {})
	var char_cues: Dictionary = chars.get(str(char_id), {})
	var clips: Array = char_cues.get(cue, [])
	if clips.is_empty():
		return 0.0

	var key := "%d|%s" % [char_id, cue]
	var chosen := variant
	if chosen < 0 or chosen >= clips.size():
		chosen = _next_shuffled_variant(key, clips.size())
	_last_variant[key] = chosen

	var clip: Dictionary = clips[chosen]
	var rel_file := str(clip.get("f", ""))
	var full_path := VOICES_BASE + rel_file
	if not ResourceLoader.exists(full_path):
		return 0.0

	if _voice_player == null or not is_instance_valid(_voice_player):
		_build_voice_player()

	# Global single-channel voice arbitration:
	# - interrupt=true (default, used for all user actions/switches & sequential cues): immediately stops active voice!
	# - interrupt=false: yields cleanly if another voice is already playing (zero overlap!)
	if _voice_player.playing:
		if not interrupt:
			return 0.0
		_voice_player.stop()
		_current_voice_char = -1
		_current_voice_cue = ""

	var stream: AudioStream = load(full_path)
	if stream == null:
		return 0.0
	_current_voice_char = char_id
	_current_voice_cue = cue
	_voice_player.stream = stream
	_voice_player.play()
	var manifest_dur := float(clip.get("d", 1.2))
	var stream_dur := stream.get_length()
	return maxf(manifest_dur, stream_dur) if stream_dur > 0.05 else manifest_dur


func _next_shuffled_variant(key: String, count: int) -> int:
	if count <= 1:
		return 0
	var bag: Array = _variant_bags.get(key, [])
	if bag.is_empty():
		for i in range(count):
			bag.append(i)
		bag.shuffle()
		var prev := int(_last_variant.get(key, -1))
		if bag.back() == prev:
			var swap_idx := randi() % (bag.size() - 1)
			var tmp: int = bag[swap_idx]
			bag[swap_idx] = bag[bag.size() - 1]
			bag[bag.size() - 1] = tmp
		_variant_bags[key] = bag
	return int(bag.pop_back())


func bark(char_id: int, cue: String, chance: float = 0.65, interrupt: bool = true) -> float:
	var now := Time.get_ticks_msec()
	if not interrupt and int(_cooldown_ms.get(char_id, 0)) > now:
		return 0.0
	var dur := play_voice(char_id, cue, chance, interrupt)
	if dur > 0.0:
		_cooldown_ms[char_id] = now + 1800
	return dur


func stop_all_voices() -> void:
	if _voice_player != null and is_instance_valid(_voice_player):
		_voice_player.stop()
	_current_voice_char = -1
	_current_voice_cue = ""
	stop_hero_sfx()


func stop_hero_sfx() -> void:
	if _hero_sfx_player != null and is_instance_valid(_hero_sfx_player):
		_hero_sfx_player.stop()


func play_sfx(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if AppSettings.muted:
		return
	var stream: AudioStream = _sfx_cache.get(sfx_name, null)
	if stream == null:
		return
	for p in _sfx_pool:
		if not p.playing:
			p.stream = stream
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return
	# All busy: steal first slot
	var fallback := _sfx_pool[0]
	fallback.stream = stream
	fallback.volume_db = volume_db
	fallback.pitch_scale = pitch
	fallback.play()


func play_hero_sfx(char_id: int, volume_db: float = 0.0) -> void:
	if AppSettings.muted:
		return
	var key := "hero_%d" % char_id
	var stream: AudioStream = _sfx_cache.get(key, _sfx_cache.get("allin_gong", null))
	if stream == null:
		return
	if _hero_sfx_player == null or not is_instance_valid(_hero_sfx_player):
		_hero_sfx_player = AudioStreamPlayer.new()
		_hero_sfx_player.bus = "SFX"
		add_child(_hero_sfx_player)
	if _hero_sfx_player.playing:
		_hero_sfx_player.stop()
	_hero_sfx_player.stream = stream
	_hero_sfx_player.volume_db = volume_db
	_hero_sfx_player.pitch_scale = 1.0
	_hero_sfx_player.play()


func _build_sfx_pool() -> void:
	_hero_sfx_player = AudioStreamPlayer.new()
	_hero_sfx_player.bus = "SFX"
	add_child(_hero_sfx_player)
	for _i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_pool.append(p)


func _prebake_sfx() -> void:
	_sfx_cache["click"] = _synth_tone(0.055, 680.0, 920.0, 0.25, 0.08)
	_sfx_cache["card"] = _synth_noise_burst(0.075, 0.22, 0.7)
	_sfx_cache["chip"] = _synth_chip_clink()
	_sfx_cache["check"] = _synth_tone(0.09, 190.0, 110.0, 0.32, 0.0)
	_sfx_cache["fold"] = _synth_noise_burst(0.12, 0.16, 0.35)
	_sfx_cache["allin_gong"] = _synth_gong(1.15)
	_sfx_cache["win_chime"] = _synth_chord(0.75, [523.25, 659.25, 783.99, 1046.5])
	_sfx_cache["turn_ding"] = _synth_tone(0.22, 880.0, 1174.66, 0.22, 0.0)
	# Character-specific signature cut-in & ultimate SFX (0..7 & 99 Chief Dealer)
	_sfx_cache["hero_0"] = _synth_hero_dragon()
	_sfx_cache["hero_1"] = _synth_hero_katana()
	_sfx_cache["hero_2"] = _synth_hero_butterfly()
	_sfx_cache["hero_3"] = _synth_hero_gunshot()
	_sfx_cache["hero_4"] = _synth_hero_cards()
	_sfx_cache["hero_5"] = _synth_hero_sakura()
	_sfx_cache["hero_6"] = _synth_hero_interview()
	_sfx_cache["hero_7"] = _synth_hero_cold_rain()
	_sfx_cache["hero_99"] = _synth_hero_dealer()


func _make_wav(samples: PackedByteArray, rate: int = 22050) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = samples
	return wav


func _synth_tone(dur: float, f0: float, f1: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(rate)
		var env := pow(1.0 - t, 2.2) * minf(1.0, float(i) / 40.0)
		var s := sin(phase) * (1.0 - noise_mix) + (randf() * 2.0 - 1.0) * noise_mix
		var sample := int(clampf(s * env * amp, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample)
	return _make_wav(data, rate)


func _synth_noise_burst(dur: float, amp: float, sharpness: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var raw := randf() * 2.0 - 1.0
		prev = lerpf(prev, raw, sharpness)
		var env := sin(PI * minf(1.0, t * 2.5)) * pow(1.0 - t, 1.8)
		var sample := int(clampf(prev * env * amp, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample)
	return _make_wav(data, rate)


func _synth_chip_clink() -> AudioStreamWAV:
	var rate := 22050
	var count := int(0.14 * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(rate)
		var env := exp(-t * 34.0)
		var s := (
			sin(TAU * 2350.0 * t) * 0.45
			+ sin(TAU * 3890.0 * t) * 0.35
			+ sin(TAU * 5720.0 * t) * 0.20
		)
		var sample := int(clampf(s * env * 0.32, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample)
	return _make_wav(data, rate)


func _synth_gong(dur: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var partials := [110.0, 164.8, 223.5, 311.0, 442.0, 628.0]
	for i in range(count):
		var t := float(i) / float(rate)
		var env := exp(-t * 2.6) * minf(1.0, t * 80.0)
		var s := 0.0
		for idx in range(partials.size()):
			var f: float = partials[idx]
			s += sin(TAU * f * t + sin(TAU * 4.5 * t) * 0.3) / float(idx + 1)
		var sample := int(clampf(s * env * 0.36, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample)
	return _make_wav(data, rate)


func _synth_chord(dur: float, freqs: Array) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(rate)
		var s := 0.0
		for idx in range(freqs.size()):
			var onset := float(idx) * 0.055
			if t >= onset:
				var dt := t - onset
				var env := exp(-dt * 4.2) * minf(1.0, dt * 60.0)
				s += sin(TAU * float(freqs[idx]) * dt) * env * 0.22
		var sample := int(clampf(s, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample)
	return _make_wav(data, rate)


func _synth_hero_dragon() -> AudioStreamWAV:
	# 0 龙哥: deep taiko impact + resonant golden Macau gong
	var rate := 22050
	var dur := 1.15
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var partials := [98.0, 147.0, 208.0, 294.0, 415.0, 587.0]
	for i in range(count):
		var t := float(i) / float(rate)
		var drum := sin(TAU * lerpf(118.0, 44.0, clampf(t / 0.22, 0.0, 1.0)) * t) * exp(-t * 9.5) * 0.55
		var g_t := maxf(0.0, t - 0.06)
		var g_env := (exp(-g_t * 2.4) * minf(1.0, g_t * 65.0)) if t >= 0.06 else 0.0
		var gong := 0.0
		for idx in range(partials.size()):
			gong += sin(TAU * float(partials[idx]) * g_t + sin(TAU * 4.2 * g_t) * 0.35) / float(idx + 1)
		var s := drum + gong * g_env * 0.34
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _make_wav(data, rate)


func _synth_hero_katana() -> AudioStreamWAV:
	# 1 刃: low drum pulse + razor metallic katana unsheathe & slash ring
	var rate := 22050
	var dur := 0.92
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var drum := sin(TAU * lerpf(96.0, 42.0, clampf(t / 0.18, 0.0, 1.0)) * t) * exp(-t * 11.0) * 0.42
		var raw := randf() * 2.0 - 1.0
		prev = lerpf(prev, raw, 0.85)
		var hp := raw - prev
		var sweep := hp * sin(PI * clampf(t / 0.24, 0.0, 1.0)) * exp(-t * 5.2) * 0.42
		var ring_t := maxf(0.0, t - 0.10)
		var ring_env := (exp(-ring_t * 5.2) * minf(1.0, ring_t * 140.0)) if t >= 0.10 else 0.0
		var ring := (sin(TAU * 2840.0 * ring_t) * 0.45 + sin(TAU * 4280.0 * ring_t) * 0.35 + sin(TAU * 6120.0 * ring_t) * 0.20) * ring_env * 0.26
		var s := drum + sweep + ring
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _make_wav(data, rate)


func _synth_hero_butterfly() -> AudioStreamWAV:
	# 2 蝶姐: Japanese koto pentatonic flourish + shimmering chimes
	var rate := 22050
	var dur := 0.95
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var notes := [392.0, 440.0, 523.25, 587.33, 783.99, 880.0, 1046.5]
	for i in range(count):
		var t := float(i) / float(rate)
		var s := 0.0
		for idx in range(notes.size()):
			var onset := 0.03 + float(idx) * 0.048
			if t >= onset:
				var dt := t - onset
				var f: float = notes[idx]
				var env := exp(-dt * 6.8) * minf(1.0, dt * 160.0)
				s += (sin(TAU * f * dt) * 0.65 + sin(TAU * f * 2.0 * dt) * 0.25 + sin(TAU * f * 3.0 * dt) * 0.10) * env * 0.18
		if t >= 0.34:
			var dt2 := t - 0.34
			s += (sin(TAU * 1760.0 * dt2) + 0.5 * sin(TAU * 2637.0 * dt2)) * exp(-dt2 * 5.0) * 0.12
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _make_wav(data, rate)


func _synth_hero_gunshot() -> AudioStreamWAV:
	# 3 红玫: hammer cock + dual crisp pistol shots + golden ricochet whine
	var rate := 22050
	var dur := 0.92
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(rate)
		var s := 0.0
		# Metallic hammer click
		if t < 0.05:
			s += sin(TAU * 3200.0 * t) * exp(-t * 90.0) * 0.22
		# Dual shots at 0.09s and 0.24s
		for shot_t: float in [0.09, 0.24]:
			if t >= shot_t:
				var dt: float = t - shot_t
				var crack := (randf() * 2.0 - 1.0) * exp(-dt * 26.0) * 0.45
				var punch := sin(TAU * lerpf(240.0, 52.0, clampf(dt / 0.10, 0.0, 1.0)) * dt) * exp(-dt * 18.0) * 0.42
				s += crack + punch
		# Golden ricochet glissando
		if t >= 0.30:
			var rt := t - 0.30
			var rf := lerpf(2900.0, 1280.0, clampf(rt / 0.36, 0.0, 1.0))
			s += sin(TAU * rf * rt) * exp(-rt * 7.5) * 0.16
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _make_wav(data, rate)


func _synth_hero_cards() -> AudioStreamWAV:
	# 4 莉莎: crisp 3-card flick cascade + bright royal bell
	var rate := 22050
	var dur := 0.88
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var raw := randf() * 2.0 - 1.0
		prev = lerpf(prev, raw, 0.72)
		var snap := raw - prev
		var s := 0.0
		for ft: float in [0.04, 0.12, 0.20, 0.28]:
			if t >= ft:
				var dt: float = t - ft
				s += snap * exp(-dt * 38.0) * 0.55
		if t >= 0.32:
			var bt := t - 0.32
			var benv := exp(-bt * 4.8) * minf(1.0, bt * 140.0)
			s += (sin(TAU * 1568.0 * bt) * 0.55 + sin(TAU * 2093.0 * bt) * 0.45) * benv * 0.24
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _make_wav(data, rate)


func _synth_hero_sakura() -> AudioStreamWAV:
	# 5 白石: delicate koto run + crystalline sakura wind-chimes + high bell
	var rate := 22050
	var dur := 1.0
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var notes := [523.25, 587.33, 659.25, 783.99, 987.77, 1174.66]
	var chimes := [1760.0, 2093.0, 2349.3, 2637.0]
	for i in range(count):
		var t := float(i) / float(rate)
		var s := 0.0
		for idx in range(notes.size()):
			var onset := 0.04 + float(idx) * 0.055
			if t >= onset:
				var dt := t - onset
				var f: float = notes[idx]
				var env := exp(-dt * 6.0) * minf(1.0, dt * 150.0)
				s += (sin(TAU * f * dt) * 0.7 + sin(TAU * f * 2.0 * dt) * 0.2) * env * 0.17
		for idx in range(chimes.size()):
			var onset := 0.24 + float(idx) * 0.065
			if t >= onset:
				var dt := t - onset
				var f: float = chimes[idx]
				s += sin(TAU * f * dt) * exp(-dt * 5.2) * 0.11
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _make_wav(data, rate)


func _synth_hero_interview() -> AudioStreamWAV:
	# 6 浅田美: bold punchy beat + fast passionate koto sweep + sparkling crimson-amber bell
	var rate := 22050
	var dur := 0.98
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var notes := [440.0, 523.25, 587.33, 659.25, 783.99, 880.0, 1046.5, 1318.5]
	for i in range(count):
		var t := float(i) / float(rate)
		var beat := sin(TAU * lerpf(150.0, 56.0, clampf(t / 0.15, 0.0, 1.0)) * t) * exp(-t * 13.0) * 0.48
		var s := beat
		for idx in range(notes.size()):
			var onset := 0.05 + float(idx) * 0.042
			if t >= onset:
				var dt := t - onset
				var f: float = notes[idx]
				var env := exp(-dt * 7.2) * minf(1.0, dt * 180.0)
				s += (sin(TAU * f * dt) * 0.6 + sin(TAU * f * 2.0 * dt) * 0.3) * env * 0.18
		if t >= 0.36:
			var bt := t - 0.36
			s += (sin(TAU * 2217.5 * bt) * 0.6 + sin(TAU * 3322.4 * bt) * 0.35) * exp(-bt * 4.8) * 0.19
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _make_wav(data, rate)


func _synth_hero_cold_rain() -> AudioStreamWAV:
	# 7 银成文: soft nocturnal rain hush + sparse cool C-minor piano/bell drops + crisp chip clink
	var rate := 22050
	var dur := 1.05
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var notes := [523.25, 622.25, 783.99, 932.33]
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var wn := randf() * 2.0 - 1.0
		lp = lp * 0.86 + wn * 0.14
		var rain_env := minf(1.0, t * 5.0) * exp(-maxf(0.0, t - 0.15) * 2.2)
		var s := lp * rain_env * 0.18
		for idx in range(notes.size()):
			var onset := 0.08 + float(idx) * 0.135
			if t >= onset:
				var dt := t - onset
				var f: float = notes[idx]
				var env := exp(-dt * 4.4) * minf(1.0, dt * 140.0)
				s += (sin(TAU * f * dt) * 0.78 + sin(TAU * f * 2.0 * dt) * 0.16) * env * 0.19
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _make_wav(data, rate)


func _synth_hero_dealer() -> AudioStreamWAV:
	# 99 首席荷官: velvet riffle + grand Macau gala brass/bell chord
	var rate := 22050
	var dur := 0.92
	var count := int(dur * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var chord := [587.33, 880.0, 1174.66, 1567.98]
	for i in range(count):
		var t := float(i) / float(rate)
		var s := 0.0
		if t < 0.22:
			var flutter := absf(sin(TAU * 28.0 * t))
			s += (randf() * 2.0 - 1.0) * flutter * exp(-t * 8.0) * 0.22
		for idx in range(chord.size()):
			var onset := 0.14 + float(idx) * 0.045
			if t >= onset:
				var dt := t - onset
				var f: float = chord[idx]
				s += sin(TAU * f * dt) * exp(-dt * 4.2) * minf(1.0, dt * 90.0) * 0.18
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _make_wav(data, rate)
