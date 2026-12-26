extends ColorRect
const Video = preload("res://scripts/fx/TableHevc.gd")
## New rooms wait for the clip. Live rooms must yield to the acting player.
signal entry_finished(proceed: bool)
signal departure_finished

const FRAME := Vector2(576, 1024)
const LENGTH := 2.0

var movie = Video.create()
var entering := false
var _before_create := false
var elapsed := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	clip_contents = true
	movie.expand = true
	movie.mouse_filter = MOUSE_FILTER_IGNORE
	movie.volume_db = -80
	color = Color("110b09")
	add_child(movie)
	resized.connect(_cover)
	visibility_changed.connect(func():
		if is_visible_in_tree(): add_to_group("active_film")
		elif is_in_group("active_film"): remove_from_group("active_film"))
	movie.finished.connect(_finish)
	GameState.my_turn_started.connect(func(_snap: Dictionary):
		if entering and not _before_create: stop()
	)
	stop()

func _cover() -> void:
	movie.size = FRAME * maxf(size.x / FRAME.x, size.y / FRAME.y)
	movie.position = (size - movie.size) * .5

func before_create(actor: int) -> bool:
	if not play(actor, true, true):
		return true
	return await entry_finished

func play(actor: int, arrive: bool, creating := false) -> bool:
	stop()
	if not GameState.table_motion_enabled() or not CinemaCast.has_actor(actor): return false
	if arrive and not creating and GameState.is_my_turn(): return false
	var path := CinemaCast.asset(actor, "room_in.ogv" if arrive else "room_out.ogv")
	if not Video.has_clip(path): return false
	movie.stream = Video.clip(path)
	if not movie.stream: return false
	entering = arrive
	elapsed = 0.0
	modulate.a = 1.0
	_cover()
	movie.play()
	if not movie.is_playing():
		stop()
		return false
	_before_create = creating
	show()
	set_process(true)
	return true

func _finish() -> void:
	var departed := visible and not entering
	skip()
	if departed:
		departure_finished.emit()

func skip() -> void:
	stop(true)

func stop(proceed := false) -> void:
	var waiting := _before_create
	_before_create = false
	hide()
	set_process(false)
	entering = false
	# Native Theora stops and rewinds inside set_stream().
	if not (movie is VideoStreamPlayer and OS.has_feature("macos")): movie.stop()
	movie.stream = null
	if waiting: entry_finished.emit(proceed)

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		accept_event()
		skip()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= LENGTH:
		_finish()
		return
	if (entering and not _before_create and GameState.is_my_turn()) or not GameState.table_motion_enabled():
		skip()
		return
	if not _before_create: modulate.a = smoothstep(0.0, .15, LENGTH - elapsed)
