extends Node
const Video = preload("res://scripts/fx/TableHevc.gd")
## A continuous room plate and a small dealer insert. Neither controls the game clock.
const ROOT := "res://assets/cast/dealer/"
const INDEX := "res://assets/voices/dealer-motion.json"
var room = Video.create()
var action = Video.create()
var surface: ShaderMaterial
var slots: Dictionary = {}
var pools := {}
var take := ""
var started := -1
var voiced := false
var _ready_for_video := false
var _tap_at := -5000

func setup(mat: ShaderMaterial) -> void:
	surface = mat
	for player in [room,action]:
		player.expand = true
		player.mouse_filter = Control.MOUSE_FILTER_IGNORE
		player.position = Vector2(-8192,-8192)
		player.size = Vector2.ONE
		player.volume_db = -80
		add_child(player)
	if not FileAccess.file_exists(INDEX): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if not data is Dictionary: return
	slots = data
	for key in slots:
		var event: String = slots[key].event
		if not pools.has(event): pools[event] = []
		pools[event].append(key)
	room.loop = true
	action.finished.connect(end_action)
	_ready_for_video = Video.has_clip(ROOT+"room.ogv")
	get_parent().visibility_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	if not _ready_for_video or not get_parent().is_visible_in_tree() or not AppSettings.high_fx_quality:
		stop()
		return
	if room.stream == null:
		room.stream = Video.clip(ROOT+"room.ogv")
		if room.stream: room.play()

func perform(event: String) -> bool:
	if not _ready_for_video or not AppSettings.high_fx_quality or not get_parent().is_visible_in_tree(): return false
	if not pools.has(event) or CinemaCast.mode=="film": return false
	if event=="wink":
		if not take.is_empty() or Time.get_ticks_msec()-_tap_at<3000: return false
		_tap_at = Time.get_ticks_msec()
	if CinemaCast.mode=="action": CinemaCast.cancel()
	var key: String = CinemaCast.rotation.pick("dealer/"+event,pools[event])
	var path := ROOT+key+".ogv"
	if not Video.has_clip(path): return false
	end_action()
	take = key
	started = Engine.get_process_frames()
	action.stream = Video.clip(path)
	action.play()
	if not action.is_playing():
		end_action()
		return false
	return true

func end_action() -> void:
	if take.is_empty(): return
	if voiced and AudioManager.is_char_speaking(Characters.DEALER_ID) and AudioManager._current_voice_cue==slots[take].event:
		AudioManager.stop_all_voices()
	take = ""
	voiced = false
	surface.set_shader_parameter("operation_mix",0.)
	surface.set_shader_parameter("operation",null)
	action.stop()
	action.stream = null

func stop() -> void:
	end_action()
	if room.stream:
		surface.set_shader_parameter("room_live",false)
		surface.set_shader_parameter("room_frame",null)
		room.stop()
		room.stream = null

func _process(_delta: float) -> void:
	if not _ready_for_video or not get_parent().is_visible_in_tree(): return
	if not AppSettings.high_fx_quality:
		stop()
		return
	if room.stream == null: _refresh()
	if room.is_playing() and room.stream_position>0:
		surface.set_shader_parameter("room_frame",room.get_video_texture())
		surface.set_shader_parameter("room_live",true)
	if take.is_empty(): return
	if CinemaCast.mode in ["film","action"]:
		end_action()
		return
	var spec: Dictionary = slots[take]
	var t: float = action.stream_position
	if t<=0: return
	surface.set_shader_parameter("operation",action.get_video_texture())
	surface.set_shader_parameter("operation_mix",smoothstep(0,.14,minf(t,float(spec.seconds)-t)))
	if not voiced and t>=float(spec.delay):
		voiced = true
		AudioManager.play_voice(Characters.DEALER_ID,spec.event,1,false,int(spec.variant))

func _exit_tree() -> void:
	stop()
