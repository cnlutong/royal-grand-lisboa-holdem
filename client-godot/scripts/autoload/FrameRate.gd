extends Node

signal modes_changed

const LIMITS := [30, 60, 90, 120]
var available: Array[int] = []
var limit := 60
var _busy_until := 0
var _paused := false
var _android_window

# A 120 Hz-only mode does not imply 90 Hz presentation. Include integer
# divisors and tolerate fractional rates such as 59.94 and 119.88.
static func supported(rates: Array) -> Array[int]:
	var options: Array[int] = []
	for fps in LIMITS:
		for hz in rates:
			var multiple := roundi(float(hz) / fps)
			if multiple > 0 and absf(hz - multiple * fps) <= 1.0:
				options.append(fps)
				break
	if options.is_empty(): options.assign([30, 60])
	return options


func _rates() -> Array:
	if _android_window:
		var activity = Engine.get_singleton("AndroidRuntime").getActivity()
		if activity:
			var rates := []
			for value in str(_android_window.rates(activity)).split(",",false):
				if value.is_valid_float(): rates.append(value.to_float())
			if not rates.is_empty(): return rates
	return [DisplayServer.screen_get_refresh_rate()]


func _ready() -> void:
	if OS.has_feature("all_hevc") and Engine.has_singleton("AndroidRuntime") and Engine.has_singleton("JavaClassWrapper"):
		_android_window = Engine.get_singleton("JavaClassWrapper").wrap("com.godot.game.DisplayRate")
	refresh()
	GameState.hand_started.connect(func(_hand): boost(2200))
	GameState.street_changed.connect(func(_street, _cards): boost())
	GameState.player_acted.connect(func(_seat, _action, _amount): boost())
	GameState.my_turn_started.connect(func(_snap): boost())
	GameState.showdown_settled.connect(func(_results, _snap): boost(3000))


func refresh() -> void:
	var modes := supported(_rates())
	var changed := available != modes
	available = modes
	_apply()
	if changed: modes_changed.emit()


func configure(fps: int, dynamic: bool) -> void:
	if fps not in available: return
	AppSettings.fps_limit = fps
	set_dynamic(dynamic)


func set_dynamic(dynamic: bool) -> void:
	AppSettings.dynamic_fps = dynamic
	_apply()
	AppSettings.save_settings()


func _apply() -> void:
	# Keep the preference when the current display temporarily loses a mode.
	limit = available[0]
	for fps in available:
		if fps <= AppSettings.fps_limit: limit = fps
	var adaptive := AppSettings.dynamic_fps and limit > 30
	set_process(adaptive)
	set_process_input(adaptive)
	_busy_until = Time.get_ticks_msec() + 1500
	_set_target(limit)


func _notification(what: int) -> void:
	if not is_node_ready(): return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_paused = true
		_set_target(limit)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_paused = false
		refresh()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventKey or event is InputEventGesture:
		boost()


func boost(ms := 1500) -> void:
	if not is_processing(): return
	_busy_until = maxi(_busy_until, Time.get_ticks_msec() + ms)
	_set_target(limit)


func _process(_delta: float) -> void:
	if _paused or Time.get_ticks_msec() < _busy_until: return
	var film := (not CinemaCast.active.is_empty() and CinemaCast.mode != "theme") or get_tree().get_first_node_in_group("active_film") != null
	_set_target(mini(limit, 60) if film else 30)


func _set_target(fps: int) -> void:
	var target := 15 if _paused else fps
	if Engine.max_fps != target:
		Engine.max_fps = target
		if _android_window:
			var activity = Engine.get_singleton("AndroidRuntime").getActivity()
			if activity: _android_window.request(activity, target)
