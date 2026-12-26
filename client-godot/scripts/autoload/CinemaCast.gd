extends Node
const Video = preload("res://scripts/fx/TableHevc.gd")
## One playing decoder, no queue. This node never controls turn timers or game state.
signal preview_ended(host: Control)

const Rotation = preload("res://scripts/fx/CastRotation.gd")
var cast: Dictionary = {}
var portraits: Dictionary = {}
var rotation
var preview_bags
var hand := 0
var active := ""
var actor := -1
var target: Control
var mode := ""
var movie = Video.create()
var _standard = movie
const PlaybackCache = preload("res://scripts/fx/TablePlaybackCache.gd")
var _replays: PlaybackCache
var score := AudioStreamPlayer.new()
var score_gain := -11.0
# Paired color/matte clips have a single synchronized voice and effects track.
const PILOT := "res://assets/cast/zheng-haonan/table-small.ogv"
var table_mix := false
var table_clips := {}
const GALLERY_AUDIO := {
	"D01":"M01", "D02":"M01", "D03":"M02", "D04":"M01", "D05":"M04",
	"T02":"M01", "T04":"M01", "T13":"M04", "T15":"M05", "T16":"M01",
	"C05":"M04", "C06":"M04", "C08":"M05", "C09":"M05",
}
var accent := AudioStreamPlayer.new()
var elapsed := 0.0
var duration := 0.0
var spec: Dictionary
var voiced := false
var blend := 0.0
var releasing := false
var embedded := false

func _ready() -> void:
	var pools := {}
	var path := "res://assets/voices/cast.json"
	if FileAccess.file_exists(path):
		var raw = JSON.parse_string(FileAccess.get_file_as_string(path))
		if raw is Dictionary:
			cast = raw
	var intro_path := "res://assets/voices/portraits.json"
	if FileAccess.file_exists(intro_path):
		var intro_data = JSON.parse_string(FileAccess.get_file_as_string(intro_path))
		if intro_data is Dictionary: portraits = intro_data
	for key in cast:
		pools[key] = cast[key].pools
	preview_bags = Rotation.new(pools)
	var table_pools := pools.duplicate(true)
	var index := "res://assets/voices/table-clips.json"
	if FileAccess.file_exists(index):
		var data = JSON.parse_string(FileAccess.get_file_as_string(index))
		if data is Dictionary: table_clips = data
	if Video.has_clip(PILOT):
		if not table_clips.has("zheng-haonan"): table_clips["zheng-haonan"] = {}
		table_clips["zheng-haonan"]["T07"] = {"path":PILOT,"seconds":2.0}
	for key in cast:
		if cast[key].slug == "zheng-haonan":
			# The original all-in takes pull back from an extreme close-up.
			# Keep them in the gallery and use steady takes at the table.
			table_pools[key].C03.erase("C03")
			table_pools[key].C03.erase("C03E")
			table_pools[key].T11 = ["C03C"]
		# Use only conformed takes once an event has a replacement. Gallery pools stay intact.
		var clips: Dictionary = table_clips.get(cast[key].slug,{})
		for event in pools[key]:
			var ready := []
			for take in pools[key][event]:
				if clips.has(take) and Video.has_clip(clips[take].path): ready.append(take)
			if not ready.is_empty(): table_pools[key][event] = ready
	rotation = Rotation.new(table_pools)
	movie.expand = true
	movie.mouse_filter = Control.MOUSE_FILTER_IGNORE
	movie.volume_db = -80
	movie.bus = "Voice"
	add_child(movie)
	movie.hide()
	if movie is VideoStreamPlayer and OS.has_feature("macos"):
		_replays = PlaybackCache.new(12)
		add_child(_replays)
	for sound in [score,accent]:
		sound.bus = "SFX"
		add_child(sound)
	set_process(false)
	if OS.has_feature("all_hevc") and DisplayServer.get_name() != "headless":
		_prepare_canvas()

# Populate the canvas pipelines on the first login draw, before any table
# needs them. Never open a clip, advance rotation, or wait on the GPU.
class CanvasSample extends Node2D:
	func _draw() -> void:
		# Panels and portrait UVs use a different vertex layout from flat polygons.
		draw_style_box(StyleBoxFlat.new(),Rect2(18,1,10,10))
		draw_circle(Vector2(6,6),4,Color.WHITE,true,-1,true)
		draw_arc(Vector2(6,6),5,0,TAU,16,Color.WHITE,1.2,true)
		draw_colored_polygon(PackedVector2Array([Vector2(12,2),Vector2(18,9),Vector2(10,9)]),Color.WHITE)

var startup_canvas_us := 0
var startup_pipelines := 0

func _prepare_canvas() -> void:
	var start := Time.get_ticks_usec()
	var count := int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))
	var target := SubViewport.new()
	target.size = Vector2i(32,32)
	target.disable_3d = true
	target.gui_disable_input = true
	target.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(target)
	var sample := ImageTexture.create_from_image(Image.create(8,12,false,Image.FORMAT_R8))
	var x := 0
	for shader in [null, preload("res://scripts/ui/table_felt.gdshader"),
			preload("res://scripts/ui/table_closeup.gdshader"), preload("res://scripts/fx/video_yuv.gdshader")]:
		var tile := TextureRect.new()
		tile.texture = sample
		tile.position = Vector2(x,16)
		if shader:
			var mat := ShaderMaterial.new()
			mat.shader = shader
			tile.material = mat
		target.add_child(tile)
		x += 8
	target.add_child(CanvasSample.new())
	RenderingServer.frame_post_draw.connect(func():
		startup_canvas_us = Time.get_ticks_usec()-start
		startup_pipelines = int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))-count
		target.queue_free(), CONNECT_ONE_SHOT)

func has_actor(id: int) -> bool:
	return cast.has(str(id))

func asset(id: int, key: String) -> String:
	return "res://assets/cast/%s/%s" % [cast[str(id)].slug,key]

func picture(id: int, key: String) -> Texture2D:
	if not has_actor(id): return null
	var path := asset(id,key)+".png"
	return load(path) if ResourceLoader.exists(path) else null

func preview(id: int, event: String, host: Control) -> bool:
	var pool: Array = cast[str(id)].pools[event]
	var take: String = preview_bags.pick(str(id)+event,pool)
	return start(id,take,host,"gallery")

func dismiss_preview() -> void:
	if mode == "gallery" and embedded and blend > 0:
		releasing = true
	else:
		cancel()

func cancel(finished := false) -> void:
	if active.is_empty(): return
	if not finished and voiced and AudioManager.is_char_speaking(actor) and AudioManager._current_voice_cue == "sync":
		AudioManager.stop_all_voices()
	score.stop()
	accent.stop()
	score.stream = null
	accent.stream = null
	# Theora's stream setter stops and seeks to zero. Retiring a cached
	# player also stops it once. The HEVC adapter still needs explicit stop.
	if not _replays: movie.stop()
	table_mix = false
	movie.volume_db = -80
	blend = 0.0
	releasing = false
	embedded = false
	movie.hide()
	if movie != _standard:
		_replays.retire(movie)
		movie = _standard
	else:
		movie.stream = null
	if movie.get_parent()!=self and movie.is_inside_tree(): movie.reparent(self,false)
	if is_instance_valid(target):
		target.queue_redraw()
		if mode == "gallery": preview_ended.emit(target)
		if mode in ["action","film"]: target._closeup.clear()
	active = ""
	actor = -1
	mode = ""
	target = null
	set_process(false)

# The video and the recording are already mastered. Budget for both at 1x.
func _shot_seconds(id: int, clip: Dictionary) -> float:
	var seconds := float(clip.seconds)
	if clip.voice=="" or AppSettings.muted or not AppSettings.voice_enabled:
		return seconds
	for lines in cast[str(id)].voices.values():
		for line in lines:
			if line.id==clip.voice:
				return maxf(seconds,float(clip.delay)+float(line.d)+.05)
	return seconds

# Public seating only. Traverse the configured variants in rounds, never
# the shuffle bags. No access to cards, action history or the current bet.
func table_candidates(actors: Array[int]) -> Array[String]:
	var paths: Array[String] = []
	if not _replays or not GameState.table_motion_enabled(): return paths
	# Cover distinct situations before alternate takes of the same line.
	# In particular T11 and T15 can coincide with a large chip movement.
	for events in [["T06","T11","T15"],["C02","T05","T10","T13"]]:
		var variant := 0
		var more := true
		while more:
			more = false
			for event in events:
				for actor_id in actors:
					var id := str(actor_id)
					if not cast.has(id): continue
					var options: Array = rotation.pools.get(id,{}).get(event,[])
					if variant >= options.size(): continue
					more = more or variant+1 < options.size()
					var clip: Dictionary = table_clips.get(cast[id].slug,{}).get(options[variant],{})
					if not clip.is_empty() and not paths.has(clip.path):
						paths.append(clip.path)
						if paths.size() == 48: return paths
			variant += 1
	return paths

func prepare_table_clip(path: String) -> void:
	# Preparation may only occupy unused slots. It must not evict real shots.
	if not _replays or not _replays.has_room() or not active.is_empty() \
			or not GameState.table_motion_enabled() or _replays.find_stream(path): return
	_replays.prepare(Video.clip(path),_standard)

func _table_clip(id: int, take: String) -> Dictionary:
	var clip: Dictionary = table_clips.get(cast[str(id)].slug,{}).get(take,{})
	if clip.is_empty() or (not (_replays and _replays.find_stream(clip.path)) and not Video.has_clip(clip.path)):
		return cast[str(id)].movies.get(take,{})
	return {"path":clip.path,"seconds":clip.seconds,"voice":"","music":"","delay":0,"table_mix":true}

func start(id: int, take: String, host: Control, context: String) -> bool:
	if GameState.is_fast(): return false
	if not is_instance_valid(host) or not host.is_visible_in_tree() or not has_actor(id): return false
	if context in ["action","film"] and not host.has_method("cast_portrait"): return false
	var next: Dictionary = cast[str(id)].movies.get(take,{})
	if context in ["action","film"]: next = _table_clip(id,take)
	if context=="gallery" and take.begins_with("P"):
		next = portraits.get(cast[str(id)].slug,{}).get(take,{})
	if next.is_empty(): return false
	var stream = _replays.find_stream(next.path) if _replays and context in ["action","film"] else null
	if not stream: stream = Video.clip(next.path)
	if not stream: return false
	cancel()
	target = host
	actor = id
	active = take
	mode = context
	spec = next
	duration = _shot_seconds(id,next)
	elapsed = 0
	voiced = false
	table_mix = next.get("table_mix",false)
	if _replays and mode in ["action","film"]:
		movie = _replays.acquire(stream,_standard)
	if table_mix:
		_update_mix()
	if context!="action" or table_mix:
		AudioManager.stop_all_voices()
	if movie == _standard: movie.stream = stream
	embedded = context=="gallery" and host.has_method("present_frame")
	if not embedded and context=="gallery" and movie.get_parent()!=host: movie.reparent(host,false)
	if mode=="gallery" and not embedded: host.move_child(movie,0)
	_layout()
	movie.show()
	movie.play()
	if not movie.is_playing():
		cancel()
		return false
	var track: String = spec.music
	var fill := mode == "gallery" and track.is_empty()
	if fill:
		track = GALLERY_AUDIO.get(take.left(3), "M06")
	if not AppSettings.muted and not track.is_empty() and mode != "action":
		var path := asset(id,track)+".wav"
		if ResourceLoader.exists(path):
			score.stream = load(path)
			score_gain = 0.0 if track=="B2" else (-15.0 if take.begins_with("P") else -11.0)
			if fill:
				score_gain = -15.0 if spec.voice!="" or take in ["D01","D03"] else -8.0
			score.volume_db = score_gain
			score.play()
	set_process(true)
	return true

func _layout() -> void:
	if mode in ["action","film"] or embedded:
		# The artwork or dealer area renders the shared decoder texture.
		movie.position = Vector2(-8192,-8192)
		movie.size = Vector2.ONE
		return
	var ratio := 16.0/9 if active.begins_with("C") else (9.0/16 if active.begins_with("D") and not active.begins_with("D04") else 1.0)
	var w := minf(target.size.x,target.size.y*ratio)
	movie.size = Vector2(w,w/ratio)
	movie.position = (target.size-movie.size)*.5

func _update_mix() -> void:
	var gain := AppSettings.character_volume / 100.0
	movie.volume_db = linear_to_db(gain) if gain > 0 and AppSettings.voice_enabled and not AppSettings.muted else -80.0

func _process(delta: float) -> void:
	if GameState.is_fast():
		cancel()
		return
	if table_mix: _update_mix()
	if not is_instance_valid(target) or not target.is_visible_in_tree() or (mode=="film" and GameState.is_my_turn()):
		cancel()
		return
	if mode=="theme":
		if not score.playing or AppSettings.muted: cancel()
		return
	if OS.has_feature("all_hevc") and movie.is_playing():
		if movie.shown == 0: return
		elapsed = movie.stream_position
	else:
		elapsed += delta
	# Keep the last decoded frame during the tail, never pause the motion.
	var holding: bool = not movie.is_playing() and duration > float(spec.seconds)
	if elapsed>=duration or (not holding and not movie.is_playing()):
		cancel(mode in ["action","film"])
		return
	_layout()
	if mode in ["action","film"]:
		# Keep the photo visible while the decoder prepares its first frame.
		var texture: Texture2D = movie.get_video_texture()
		if texture and texture.get_width() > 0 and (holding or movie.stream_position > 0):
			var ramp := minf(.19 if mode=="film" else .11,duration*.22)
			var remaining := duration - maxf(elapsed,movie.stream_position)
			blend = minf(blend+delta/ramp,clampf(remaining/ramp,0,1))
			target._closeup.present(texture,smoothstep(0,1,blend))
	if embedded:
		var frame: Texture2D = movie.get_video_texture()
		if frame and frame.get_width() > 0 and (holding or movie.stream_position > 0.0):
			# Wait for decoded frames. Fit fades inside even the shortest clips.
			var fade := .10 if active.begins_with("P") else minf(.28,duration*.22)
			var remaining := duration - maxf(elapsed,movie.stream_position)
			blend = maxf(0,blend - delta/.18) if releasing else minf(blend+delta/fade,clampf(remaining/fade,0,1))
			target.present_frame(frame,smoothstep(0,1,blend))
		if releasing:
			if score.playing:
				score.volume_db = score_gain + linear_to_db(maxf(.001,blend))
			if blend <= 0.0: cancel()
			return
	if table_mix: return
	if mode=="action":
		if not voiced and spec.voice!="" and elapsed>=float(spec.delay):
			voiced = true
			AudioManager.daily_sync(actor,spec.voice)
		return
	if not voiced and elapsed>=float(spec.delay):
		voiced = true
		if not releasing and spec.voice!="": AudioManager.sync_line(actor,spec.voice,spec.music=="B2")
	if not AppSettings.muted and active in ["C03","C03B"] and spec.music!="B2" and elapsed>=.8 and elapsed-delta<.8:
		accent.stream = load(asset(actor,"M06")+".wav")
		accent.volume_db = -7
		accent.play()
	if score.playing and duration-elapsed<.25:
		score.volume_db = linear_to_db(maxf(.001,(duration-elapsed)*4)) + score_gain

func theme(id: int, host: Control) -> void:
	if GameState.is_fast(): return
	cancel()
	if AppSettings.muted: return
	var path := asset(id,"M01")+".wav"
	if not ResourceLoader.exists(path): return
	actor = id
	target = host
	active = "M01"
	mode = "theme"
	score.stream = load(path)
	score.volume_db = -9
	score.play()
	set_process(true)

func table_action(id: int, event: String, host: Control, seat_data: Dictionary) -> bool:
	return _table_shot(id, event, host, seat_data, "action")

func film(id: int, event: String, host: Control, seat_data: Dictionary = {}) -> bool:
	if GameState.is_my_turn(): return false
	return _table_shot(id, event, host, seat_data, "film")

func _table_shot(id: int, event: String, host: Control, seat_data: Dictionary, kind: String) -> bool:
	if not has_actor(id) or not is_instance_valid(host) or not host.is_visible_in_tree(): return false
	if not host.has_method("cast_portrait") or mode=="film" or not GameState.table_motion_enabled(): return false
	# Only start a result that fits before the authoritative next deal.
	var deadline = GameState.snapshot.get("nextHandAt")
	var eligible := []
	if deadline != null and GameState.snapshot.get("street")=="showdown":
		var budget := float(deadline)/1000.0-Time.get_unix_time_from_system()-.20
		for key in rotation.pools.get(str(id),{}).get(event,[]):
			var clip := _table_clip(id,key)
			if _shot_seconds(id,clip)<=budget:
				eligible.append(key)
		if eligible.is_empty(): return false
	# A large raise still needs three seconds of motion during film cooldown.
	# Play the native C02 shot on the ordinary channel without its score.
	var big_fallback: bool = kind=="action" and event in ["T07","T08","T09"] and GameState.snapshot.get("presentationDurationMs")==3000 and GameState.snapshot.get("presentingSeat")==seat_data.get("seatIndex")
	var take: String = "C02" if big_fallback else rotation.choose(str(id),event,hand,Time.get_ticks_msec(),false,eligible)
	if take=="still" or not start(id,take,host,kind): return false
	host._closeup.begin(id,event,seat_data,host.cast_portrait(seat_data),take)
	return true

func toggle_motion() -> void:
	if GameState.is_fast(): return
	AppSettings.high_fx_quality = not AppSettings.high_fx_quality
	if not AppSettings.high_fx_quality: cancel()
	AppSettings.save_settings()
