extends Node

const Options := preload("res://scripts/ui/FrameRateOptions.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ",label)


func _ready() -> void:
	if not ProjectSettings.get_setting("application/config/name").begins_with("DP-test-"):
		get_tree().quit(2)
		return
	check(Engine.max_fps == 60 and not AppSettings.dynamic_fps,"default")
	check(FrameRate.supported([-1]) == [30,60],"unknown")
	check(FrameRate.supported([59.94]) == [30,60],"60 Hz")
	check(FrameRate.supported([60,89.91]) == [30,60,90],"90 Hz")
	check(FrameRate.supported([119.88]) == [30,60,120],"120 Hz without 90")
	check(FrameRate.supported([120,60,90,90]) == [30,60,90,120],"all modes")
	AppSettings.muted = true
	var panel := Options.new()
	add_child(panel)
	check(panel.get_node("Rates").get_child_count() == 3,"headless fallback plus caption")
	FrameRate.configure(120,false)
	check(Engine.max_fps == 60,"unsupported selection ignored")
	FrameRate.available.assign([30,60,90,120])
	FrameRate.modes_changed.emit()
	var rates := panel.get_node("Rates")
	check(rates.get_child_count() == 5,"all buttons plus caption")
	rates.get_child(3).pressed.emit()
	check(Engine.max_fps == 90,"fixed 90")
	rates.get_child(4).pressed.emit()
	check(Engine.max_fps == 120 and not FrameRate.is_processing(),"fixed 120")
	panel.get_node("Modes").get_child(2).pressed.emit()
	check(FrameRate.is_processing() and AppSettings.dynamic_fps,"dynamic")
	FrameRate._busy_until = 0
	await get_tree().process_frame
	await get_tree().process_frame
	check(Engine.max_fps == 30,"idle")
	add_to_group("active_film")
	await get_tree().process_frame
	check(Engine.max_fps == 60,"film")
	remove_from_group("active_film")
	GameState.hand_started.emit(1)
	check(Engine.max_fps == 120,"hand")
	FrameRate._busy_until = 0
	FrameRate._process(0)
	get_viewport().push_input(InputEventScreenDrag.new())
	check(Engine.max_fps == 120,"drag")
	AppSettings.fps_limit = 30
	AppSettings.dynamic_fps = false
	AppSettings.load_settings()
	check(AppSettings.fps_limit == 120 and AppSettings.dynamic_fps,"reload")
	FrameRate.refresh()
	check(FrameRate.limit == 60 and AppSettings.fps_limit == 120,"temporary fallback")
	panel._mode(0)
	check(AppSettings.fps_limit == 120 and not AppSettings.dynamic_fps,"mode change keeps saved rate")
	FrameRate.configure(30,true)
	FrameRate.boost()
	check(Engine.max_fps == 30,"30 upper bound")
	FrameRate.configure(60,false)
	FrameRate.notification(NOTIFICATION_APPLICATION_PAUSED)
	check(Engine.max_fps == 15,"background")
	FrameRate.notification(NOTIFICATION_APPLICATION_RESUMED)
	check(Engine.max_fps == 60,"resume")
	panel.queue_free()
	await get_tree().create_timer(.4).timeout
	print("Frame rate failures=",failures)
	get_tree().quit(int(failures > 0))
