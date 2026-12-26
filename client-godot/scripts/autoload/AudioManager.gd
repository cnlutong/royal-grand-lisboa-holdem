extends Node

## Manages character/dealer voice lines (from res://assets/voices/manifest.json)
## and preloaded table effects on a separate bus.

const VOICES_BASE := "res://assets/voices/"
const FastLines = preload("res://scripts/fx/FastLines.gd")
# Per-bank EBU R128 medians in the reviewed set are -24, -20 and -13.7 LUFS.
# Match at playback only. Player settings and the normal mix stay independent.
const FAST_TRIM_DB := {5: -4.0, 6: -4.0, Characters.DEALER_ID: -10.0}
# Take IDs repeat across actors. Validate the actual recording as well as its ID.
const FAST_BANKS := ["zheng", "shan-ya", "chen-yao", "da-run-fa", "li-guorong", "fukada", "yume"]
var fast_diagnostics := {}
var sfx_starts := 0
var _fast_fade: Tween
var _fast_last := {}

signal voice_finished(char_id: int, cue: String)

var _manifest: Dictionary = {}
var current_voice_text := ""
var _last_variant: Dictionary = {} # "char|cue" -> int
var _variant_bags: Dictionary = {} # "char|cue" -> Array[int] (shuffle bag for even variety)
var _cooldown_ms: Dictionary = {} # char_id -> int
var _voice_player: AudioStreamPlayer
var _clip_gain_db := 0.0
var _current_voice_char: int = -1
var _current_voice_cue: String = ""
var _sfx_pool: Array[AudioStreamPlayer] = []
const SFX_VARIANTS := 5
const UI_PITCH := [1.0, 0.965, 1.035, 0.93, 1.07]
var _sfx_cache: Dictionary = {} # cue -> Array of preloaded streams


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
	current_voice_text = ""
	if cid >= 0:
		voice_finished.emit(cid, cue)


func is_voice_playing() -> bool:
	return _voice_player != null and is_instance_valid(_voice_player) and _voice_player.playing


func is_char_speaking(char_id: int) -> bool:
	return is_voice_playing() and _current_voice_char == char_id


func _load_manifest() -> void:
	var path := VOICES_BASE + "manifest.json"
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			_manifest = parsed
	var chars: Dictionary = _manifest.get("chars", {})
	for key in CinemaCast.cast:
		chars[key] = CinemaCast.cast[key].voices
	_manifest["chars"] = chars


var _next_daily := 0
var _last_played_ms := {}

func short_allin(id: int) -> void:
	var short := []
	for line in CinemaCast.cast[str(id)].voices.allin:
		if line.d<=1.6: short.append(line.id)
	if not short.is_empty():
		daily_sync(id,CinemaCast.rotation.pick("short"+str(id),short))

func daily_sync(id: int, code: String) -> void:
	var now := Time.get_ticks_msec()
	if is_voice_playing() or now<_next_daily or now<int(_cooldown_ms.get(id,0)): return
	sync_line(id,code,false)

func sync_line(id: int, code: String, b2: bool) -> void:
	if not CinemaCast.has_actor(id) or AppSettings.muted or not AppSettings.voice_enabled: return
	var now := Time.get_ticks_msec()
	var bank: Dictionary = CinemaCast.cast[str(id)].voices
	for cue in bank:
		for i in range(bank[cue].size()):
			if bank[cue][i].id!=code: continue
			var key := "%d|%s" % [id,cue]
			# Bound speech must match the lips. Leave it silent during the repeat window.
			if CinemaCast.mode!="gallery" and _last_variant.get(key,-1)==i and now-int(_last_played_ms.get(key,0))<60000: return
			if play_voice(id,cue,1,true,i,3 if b2 else 0)>0:
				_current_voice_cue = "sync"
				if CinemaCast.mode!="gallery":
					_next_daily = now+3500
					_cooldown_ms[id] = now+8000
			return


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
		stop_sfx()
		stop_all_voices()


func set_voice_enabled(enabled: bool) -> void:
	AppSettings.voice_enabled = enabled
	AppSettings.save_settings()
	_apply_audio_settings()
	if not enabled:
		stop_all_voices()


func voice_volume(dealer: bool) -> int:
	return AppSettings.dealer_volume if dealer else AppSettings.character_volume


func set_voice_volume(dealer: bool, percent: int) -> void:
	var volume := clampi(percent, 0, 100)
	if dealer:
		AppSettings.dealer_volume = volume
	else:
		AppSettings.character_volume = volume
	if is_voice_playing() and dealer == (_current_voice_char == Characters.DEALER_ID):
		if volume == 0:
			# Muting the outgoing dealer must not cancel an incoming action.
			_stop_current_voice()
		else:
			var level := _clip_gain_db + linear_to_db(volume / 100.0)
			_voice_player.volume_db = minf(level, _voice_player.volume_db) if _fast_fade else level


func play_voice(char_id: int, cue: String, chance: float = 1.0, interrupt: bool = true, variant: int = -1, gain_db: float = 0.0, start_sec: float = 0.0) -> float:
	if GameState.is_fast(): return 0
	return _play_voice(char_id, cue, chance, interrupt, variant, gain_db, start_sec)


func dealer_line_path(cue: String, variant: int) -> String:
	var cues: Dictionary = _manifest.get("chars",{}).get(str(Characters.DEALER_ID),{})
	var lines: Array = cues.get(cue,[])
	if variant < 0 or variant >= lines.size(): return ""
	return VOICES_BASE + str(lines[variant].get("f",""))


func play_dealer_take(cue: String, variant: int, prepared: Dictionary) -> void:
	if not GameState.is_fast():
		_play_voice(Characters.DEALER_ID,cue,1.0,false,variant,0.0,0.0,prepared)


func _play_voice(char_id: int, cue: String, chance: float, interrupt: bool, variant: int, gain_db: float, start_sec: float, prepared: Dictionary = {}) -> float:
	var volume := voice_volume(char_id == Characters.DEALER_ID)
	if AppSettings.muted or not AppSettings.voice_enabled or volume == 0:
		return 0.0
	if chance < 1.0 and randf() > chance:
		return 0.0

	var chars: Dictionary = _manifest.get("chars", {})
	var char_cues: Dictionary = chars.get(str(char_id), {})
	var clips: Array = char_cues.get(cue, [])
	if clips.is_empty():
		return 0.0

	if is_voice_playing() and (not interrupt or (_current_voice_cue=="sync" and not CinemaCast.active.is_empty())):
		return 0
	var key := "%d|%s" % [char_id, cue]
	var chosen := variant
	if chosen < 0 or chosen >= clips.size():
		chosen = _next_shuffled_variant(key, clips.size())

	var clip: Dictionary = clips[chosen]
	var rel_file := str(clip.get("f", ""))
	var full_path := VOICES_BASE + rel_file
	if not prepared.has(full_path) and not ResourceLoader.exists(full_path):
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
		current_voice_text = ""

	var stream: AudioStream = prepared[full_path] if prepared.has(full_path) else load(full_path)
	if stream == null:
		return 0.0
	if GameState.is_fast():
		# Independent history keeps normal lip-sync cooldowns unchanged.
		_fast_last[key] = chosen
	else:
		_last_variant[key] = chosen
		_last_played_ms[key] = Time.get_ticks_msec()
	_voice_player.pitch_scale = 1.0
	_current_voice_char = char_id
	_current_voice_cue = cue
	current_voice_text = str(clip.get("t", ""))
	_voice_player.stream = stream
	_clip_gain_db = gain_db
	_voice_player.volume_db = gain_db + linear_to_db(volume / 100.0)
	_voice_player.play(start_sec)
	var manifest_dur := float(clip.get("d", 1.2))
	var stream_dur := stream.get_length()
	return maxf(0.0, (maxf(manifest_dur, stream_dur) if stream_dur > 0.05 else manifest_dur) - start_sec)


# Counts only. Never retain player IDs, table codes, or voice chat in diagnostics.
func fast_event(reason: String) -> void:
	fast_diagnostics[reason] = int(fast_diagnostics.get(reason, 0)) + 1


func _fast_variant(id: int, cue: String) -> int:
	var clips: Array = _manifest.get("chars", {}).get(str(id), {}).get(cue, [])
	if id == Characters.DEALER_ID:
		var idx: int = FastLines.DEALER.get(cue, -1)
		if idx < 0 or idx >= clips.size() or clips[idx].get("f") != "99/%s-%d.wav" % [cue,idx]:
			return -1
		return idx
	if id < 0 or id >= FastLines.TAKES.size() or id >= FAST_BANKS.size(): return -1
	var allowed: Array = FastLines.TAKES[id].get(cue, [])
	var last: int = _fast_last.get("%d|%s" % [id, cue], -1)
	for i in clips.size():
		if i == last or not clips[i] is Dictionary or clips[i].get("id") not in allowed: continue
		var path := "%s/%s.wav" % [FAST_BANKS[id], clips[i].id]
		if clips[i].get("f") == path and ResourceLoader.exists(VOICES_BASE + path):
			return i
	return -1


func fast_action_key(snap: Dictionary) -> String:
	if snap.get("presentingSeat") == null: return ""
	var index := int(snap.presentingSeat)
	var seats: Array = snap.get("seats", [])
	if index < 0 or index >= seats.size() or not seats[index] is Dictionary: return ""
	var seat: Dictionary = seats[index]
	return "%s/%s/%s/%s/%s/%s" % [snap.get("roomCode"), snap.get("handNumber"),
		snap.get("turnId"), index, seat.get("id"), seat.get("characterId")]


func fast_line(id: int, cue: String) -> void:
	if not GameState.is_fast() or GameState.restoring_snapshot or NetworkClient.room_recovering:
		fast_event("late")
		return
	var dealer := id == Characters.DEALER_ID
	if AppSettings.muted or not AppSettings.voice_enabled or voice_volume(dealer) == 0:
		fast_event("muted")
		return
	# Street and settlement lines are optional. Never queue a dealer announcement.
	if dealer and (is_voice_playing() or _fast_fade != null):
		fast_event("busy")
		return
	var variant := _fast_variant(id, cue)
	if variant < 0:
		fast_event("missing")
		return
	if _fast_fade:
		_fast_fade.kill()
		_fast_fade = null
		fast_event("late")
	if not is_voice_playing():
		_start_fast(id, cue, variant)
		return
	# A fresh action replaces a delayed previous line on the one game voice bus.
	# Fade only on collision, then recheck the presentation before starting.
	fast_event("preempted")
	var action_key := fast_action_key(GameState.snapshot)
	_fast_fade = create_tween()
	_fast_fade.tween_property(_voice_player, "volume_db", -60.0, .025)
	_fast_fade.tween_callback(func():
		_fast_fade = null
		stop_all_voices()
		var snap := GameState.snapshot
		if not GameState.is_fast() or GameState.restoring_snapshot or NetworkClient.room_recovering or action_key.is_empty() or action_key != fast_action_key(snap):
			fast_event("late")
			return
		# A correction can arrive during the fade. Always select from the
		# latest authoritative cue on this same turn, including all-in calls.
		var seat: Dictionary = snap.seats[int(snap.presentingSeat)]
		var current := "allin" if seat.get("status") == "allin" else str(snap.get("presentationCue",""))
		fast_line(id, current)
	)


func _start_fast(id: int, cue: String, variant: int) -> void:
	if AppSettings.muted or not AppSettings.voice_enabled or voice_volume(id == Characters.DEALER_ID) == 0:
		fast_event("muted")
		return
	var seconds := _play_voice(id, cue, 1, true, variant, FAST_TRIM_DB.get(id, 0.0), 0)
	fast_event("played" if seconds > 0 else "missing")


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
	# A bound film line can change the last take while the bag is half full.
	if bag.back()==_last_variant.get(key,-1):
		if bag.size()==1:
			bag.clear()
			return _next_shuffled_variant(key,count)
		var other = bag[0]
		bag[0] = bag.back()
		bag[-1] = other
	return int(bag.pop_back())


func bark(char_id: int, cue: String, chance: float = 0.65, interrupt: bool = true) -> float:
	var now := Time.get_ticks_msec()
	if CinemaCast.has_actor(char_id):
		if now<_next_daily or now<int(_cooldown_ms.get(char_id,0)) or CinemaCast.mode=="film": return 0
		var seconds := play_voice(char_id,cue,chance,false)
		if seconds>0:
			_next_daily = now+3500
			_cooldown_ms[char_id] = now+8000
		return seconds
	if not interrupt and int(_cooldown_ms.get(char_id, 0)) > now:
		return 0.0
	var dur := play_voice(char_id, cue, chance, interrupt)
	if dur > 0.0:
		_cooldown_ms[char_id] = now + 1800
	return dur


func stop_all_voices() -> void:
	if _fast_fade:
		_fast_fade.kill()
		_fast_fade = null
	_stop_current_voice()


func _stop_current_voice() -> void:
	if _voice_player != null and is_instance_valid(_voice_player):
		_voice_player.stop()
	_current_voice_char = -1
	_current_voice_cue = ""
	current_voice_text = ""


func play_sfx(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if AppSettings.muted or GameState.is_fast():
		return
	var bank: Array = _sfx_cache.get(sfx_name, [])
	if bank.is_empty():
		return
	# Keep each cue independent from dialogue and other table sounds.
	var key := "sfx|" + sfx_name
	var tone := sfx_name in ["click", "turn_ding"]
	var index := _next_shuffled_variant(key, UI_PITCH.size() if tone else bank.size())
	_last_variant[key] = index
	var player := _sfx_pool[0]
	for candidate in _sfx_pool:
		if not candidate.playing:
			player = candidate
			break
	player.stream = bank[0 if tone else index]
	player.volume_db = volume_db
	player.pitch_scale = pitch * UI_PITCH[index] if tone else pitch
	player.play()
	if OS.is_debug_build(): sfx_starts += 1


var _wager_layers: Tween

func play_wager(cue: String, paid: int) -> void:
	if AppSettings.muted or GameState.is_fast(): return
	play_sfx(cue)
	if paid <= 0: return
	if _wager_layers: _wager_layers.kill()
	var heavy := cue == "allin" or paid >= 10 * int(GameState.snapshot.get("config",{}).get("bigBlind",20))
	_wager_layers = create_tween()
	_wager_layers.tween_interval(.045)
	_wager_layers.tween_callback(play_sfx.bind("chip_slide",-5.0 if heavy else -9.0,1.15))
	_wager_layers.tween_interval(.31)
	_wager_layers.tween_callback(play_sfx.bind("chip",-3.0 if heavy else -6.0,.92))
	if heavy:
		_wager_layers.tween_interval(.06)
		_wager_layers.tween_callback(play_sfx.bind("chip",-7.0,1.09))

func is_sfx_playing() -> bool:
	for player in _sfx_pool:
		if player.playing: return true
	return false


func stop_sfx() -> void:
	if _wager_layers: _wager_layers.kill()
	for player in _sfx_pool:
		player.stop()


func _build_sfx_pool() -> void:
	for _i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_pool.append(p)


func _prebake_sfx() -> void:
	_sfx_cache["click"] = [_synth_tone(0.055, 680.0, 920.0, 0.25, 0.08)]
	for cue in ["chip_slide", "chip", "deal", "flop", "turn", "river", "reveal", "hurry",
			"fold", "check", "call", "bet", "raise", "reraise", "allin",
			"payout", "win1", "win2", "win3", "lose", "biglose", "bust"]:
		var bank: Array[AudioStream] = []
		for i in range(1, SFX_VARIANTS + 1):
			var suffix := "" if i == 1 else "_%d" % i
			var stream := load("res://assets/sfx/%s%s.wav" % [cue, suffix]) as AudioStream
			if stream:
				bank.append(stream)
		_sfx_cache[cue] = bank
	_sfx_cache["turn_ding"] = [_synth_tone(0.22, 880.0, 1174.66, 0.22, 0.0)]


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
