extends TextureRect
## VideoStreamPlayer-compatible adapter for the opt-in Android build.
## Existing .ogv paths are logical keys only. The APK contains MP4 files.
signal finished
static var catalog := {}
static var clip_requests := 0
var stream: Variant
var expand := true
var loop := false
var bus := "Master"
var volume_db := -80.0
var stream_position := 0.0
var shown := 0
var decoder
var handle := 0
var sound := AudioStreamPlayer.new()
var rgb := SubViewport.new()
var plane := TextureRect.new()
var waiting := 0.0
var last_frame := 0.0
var framesize := Vector2i.ZERO

static func create() -> Variant:
	if OS.has_feature("all_hevc"):
		return load("res://scripts/fx/TableHevc.gd").new()
	return VideoStreamPlayer.new()

static func has_clip(path: String) -> bool:
	if not OS.has_feature("all_hevc"): return ResourceLoader.exists(path)
	if catalog.is_empty():
		var info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/voices/hevc.json"))
		if info is Dictionary: catalog = info
	return catalog.has(path)

static func clip(path: String) -> Variant:
	if OS.is_debug_build(): clip_requests += 1
	if GameState.is_fast(): return null
	if not has_clip(path): return null
	if OS.has_feature("all_hevc"): return catalog[path]
	return load(path) as VideoStream

func _ready() -> void:
	expand_mode = EXPAND_IGNORE_SIZE
	if not sound.get_parent():
		add_child(sound)
		rgb.disable_3d = true
		rgb.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(rgb)
		plane.expand_mode = EXPAND_IGNORE_SIZE
		plane.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var shader := ShaderMaterial.new()
		shader.shader = preload("res://scripts/fx/video_yuv.gdshader")
		plane.material = shader
		rgb.add_child(plane)
	if Engine.has_singleton("JavaClassWrapper"):
		var wrapper = Engine.get_singleton("JavaClassWrapper")
		decoder = wrapper.wrap("com.godot.game.TableDecoder")
	set_process(false)

# Resizing an offscreen render target can synchronize the render thread.
# All current dealer inserts use the same dimensions. The actual stream
# remains authoritative if a future take differs from the idle allocation.
func prepare_surface(info: Dictionary) -> void:
	var extent := Vector2i(info.width,info.height)
	if framesize == extent: return
	framesize = extent
	rgb.size = framesize
	plane.size = Vector2(framesize)

func play(prepared: Dictionary = {}) -> void:
	stop()
	if GameState.is_fast() or not decoder or not stream: return
	var bytes: PackedByteArray = prepared[stream.file] if prepared.has(stream.file) else FileAccess.get_file_as_bytes(stream.file)
	if bytes.is_empty(): return
	prepare_surface(stream)
	sound.bus = bus
	sound.volume_db = volume_db
	handle = decoder.openClip(bytes,framesize.x,framesize.y,roundi(stream.seconds*1000) if loop else 0,stream.audio)
	shown = 0
	waiting = 0
	last_frame = 0
	set_process(true)

func stop() -> void:
	if handle:
		decoder.stopClip(handle)
		handle = 0
	sound.stop()
	sound.stream = null
	plane.texture = null
	texture = null
	stream_position = 0
	set_process(false)

func is_playing() -> bool:
	return handle != 0

func get_video_texture() -> Texture2D:
	return texture

func _exit_tree() -> void:
	if handle: stop()

func _finish() -> void:
	stop()
	finished.emit()

func _process(delta: float) -> void:
	if not handle: return
	if decoder.failed(handle) or waiting > 1.2:
		push_warning("Video unavailable: "+str(stream.file))
		_finish()
		return
	sound.volume_db = volume_db
	if shown == 0: waiting += delta
	if stream.audio and sound.stream == null:
		var pcm: PackedByteArray = decoder.audioData(handle)
		if pcm.is_empty(): return
		var wave := AudioStreamWAV.new()
		wave.format = AudioStreamWAV.FORMAT_16_BITS
		wave.mix_rate = 48000
		wave.stereo = true
		wave.data = pcm
		sound.stream = wave
	if shown > 0:
		if sound.playing:
			stream_position = maxf(stream_position,sound.get_playback_position()+AudioServer.get_time_since_last_mix())
		else:
			stream_position += delta
	if (not loop and stream_position>=stream.seconds) or stream_position-last_frame>.75:
		_finish()
		return
	var data: PackedByteArray = decoder.pollFrame(handle,int(stream_position*1000))
	if data.is_empty(): return
	var img := Image.create_from_data(framesize.x,framesize.y*3/2,false,Image.FORMAT_R8,data)
	if not plane.texture:
		plane.texture = ImageTexture.create_from_image(img)
		texture = rgb.get_texture()
		waiting = 0
		if stream.audio: sound.play()
	else:
		(plane.texture as ImageTexture).update(img)
	rgb.render_target_update_mode = SubViewport.UPDATE_ONCE
	shown += 1
	last_frame = stream_position
