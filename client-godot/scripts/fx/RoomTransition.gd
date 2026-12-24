extends ColorRect
## A short, interruptible cover over the already live destination.
signal departure_finished

const FRAME := Vector2(576, 1024)
const LENGTH := 2.0

var movie := VideoStreamPlayer.new()
var entering := false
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
	movie.finished.connect(_finish)
	GameState.my_turn_started.connect(func(_snap: Dictionary):
		if entering: stop()
	)
	stop()

func _cover() -> void:
	movie.size = FRAME * maxf(size.x / FRAME.x, size.y / FRAME.y)
	movie.position = (size - movie.size) * .5

func play(actor: int, arrive: bool) -> bool:
	stop()
	if not AppSettings.high_fx_quality or not CinemaCast.has_actor(actor): return false
	if arrive and GameState.is_my_turn(): return false
	var path := CinemaCast.asset(actor, "room_in.ogv" if arrive else "room_out.ogv")
	if not ResourceLoader.exists(path): return false
	movie.stream = load(path) as VideoStream
	if not movie.stream: return false
	entering = arrive
	elapsed = 0.0
	modulate.a = 1.0
	_cover()
	movie.play()
	if not movie.is_playing():
		stop()
		return false
	show()
	set_process(true)
	return true

func _finish() -> void:
	var departed := visible and not entering
	stop()
	if departed:
		departure_finished.emit()

func stop() -> void:
	hide()
	set_process(false)
	entering = false
	movie.stop()
	movie.stream = null

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		accept_event()
		stop()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= LENGTH:
		_finish()
		return
	if (entering and GameState.is_my_turn()) or not AppSettings.high_fx_quality:
		stop()
		return
	modulate.a = smoothstep(0.0, .15, LENGTH - elapsed)
