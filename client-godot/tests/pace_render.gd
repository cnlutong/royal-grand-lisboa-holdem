extends Control
## Play viewer-filtered synthetic traces exported by the pace_replay Rust test.
## profile logs wall-clock frame gaps and CPU draw boundaries. fixed_cast
## makes cinema choices reproducible without changing the product RNG.
## Short warms up for one hand, then samples two more. Soak uses 5+30 minutes.
var table := TableView.new()
var motion := TableMotion.new()
var director := FxDirector.new()
var frames: Array = []
var engine_deltas: Array = []
var running := false
var previous_us := 0
var active_frames := 0
var opportunities := 0
var displayed := 0
var peak := 0
var _buffered := false
var _rows := PackedStringArray()
var _log_cost := 0
var _log_end := 0

# Console writes can block on a busy disk. Preserve order and every sample,
# with a synchronous control ("live") and an end-of-run dump ("buffered").
class LogWriter:
	var worker := Thread.new()
	var lock := Mutex.new()
	var wake := Semaphore.new()
	var pending := PackedStringArray()
	var finished := false

	func enqueue(line: String) -> void:
		lock.lock()
		var notify := pending.is_empty()
		pending.append(line)
		lock.unlock()
		if notify: wake.post()

	func flush() -> int:
		var longest := 0
		while true:
			wake.wait()
			lock.lock()
			var batch := pending
			pending = PackedStringArray()
			var last := finished
			lock.unlock()
			var start := Time.get_ticks_usec()
			for line in batch: print(line)
			longest = maxi(longest,Time.get_ticks_usec()-start)
			if last: break
		return longest

	func close() -> int:
		lock.lock()
		finished = true
		lock.unlock()
		wake.post()
		return worker.wait_to_finish()

var _writer: LogWriter

func _exit_tree() -> void:
	if _writer: _writer.close()

func _record(...values: Array) -> void:
	var start := Time.get_ticks_usec()
	var line := ""
	for value in values: line += str(value)
	if _buffered:
		_rows.append(line)
	elif _writer:
		_writer.enqueue(line)
	else:
		print(line)
	var end := Time.get_ticks_usec()
	if end - start > _log_cost:
		_log_cost = end - start
		_log_end = end

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if running:
		if _probing:
			_root_count += 1
			if previous_us and _prior_iteration: _iterations.append(_iteration_us-_prior_iteration)
			_probe_frame(now)
			_previous_draw = _draw_count
		peak = maxi(peak,OS.get_static_memory_usage())
		if previous_us:
			engine_deltas.append(_delta * 1000.)
			frames.append((now-previous_us)/1000.)
			if now-previous_us >= 100000:
				_record("long_frame_ms=",frames[-1]," at_ms=",now/1000," focus=",DisplayServer.window_is_focused()," street=",GameState.snapshot.get("street",""))
		if table._table_felt.dealer.room.is_playing() or not CinemaCast.active.is_empty():
			active_frames += 1
	previous_us = now

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	# Only the disposable replay export includes these two viewer traces.
	if OS.has_feature("android") and FileAccess.file_exists("res://tests/cinema-fast.json"):
		var choice := FileAccess.get_file_as_string("user://pace.txt").strip_edges().split(" ") if FileAccess.file_exists("user://pace.txt") else PackedStringArray(["normal"])
		assert(choice[0] in ["normal","fast"])
		args = choice
		args[0] = "res://tests/cinema-%s.json" % choice[0]
	# The disposable export bypasses login. Exercise its first draw explicitly
	# when requested, and keep direct launch available as a cold control.
	if "entry" in args:
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		print("entry_us=",Time.get_ticks_usec()," startup_gap_us=",Time.get_ticks_usec()-previous_us,
			" canvas_us=",CinemaCast.startup_canvas_us,
			" pipelines=",CinemaCast.startup_pipelines)
		previous_us = 0 # Same first sample boundary as the direct launch.
	if "profile" in args and DisplayServer.get_name() != "headless": _probe_start()
	if "overlay" in args and OS.has_feature("macos") and DisplayServer.get_name() != "headless": _cover_test()
	if "fixed_cast" in args: CinemaCast.rotation.rng.seed = 51112634
	var timeline: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	AppSettings.muted = "mute" in args
	AppSettings.high_fx_quality = not "reduced" in args
	AppSettings.voice_enabled = true
	AppSettings.character_volume = 100
	AppSettings.dealer_volume = 100
	Engine.max_fps = 60
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	table.hide()
	add_child(table)
	add_child(motion)
	add_child(director)
	if _probing:
		for cache in [CinemaCast._replays,table._table_felt.dealer._replays]:
			if cache: cache.stream_bound.connect(_measure_bind)
	# Observe both sides of the actual signal handlers. No production timer,
	# deferred input, or synthetic transition is involved in the timing runs.
	if _probing:
		GameState.snapshot_updated.connect(func(_s): _table_done = Time.get_ticks_usec())
		GameState.hand_started.connect(func(_n): _hand_start = Time.get_ticks_usec())
		GameState.my_turn_started.connect(func(_s): _turn_start = Time.get_ticks_usec())
	director.bind(motion,table)
	if _probing:
		GameState.hand_started.connect(func(_n): _hand_us = Time.get_ticks_usec()-_hand_start)
		GameState.my_turn_started.connect(func(_s): _turn_us = Time.get_ticks_usec()-_turn_start)
	if "capture" in args:
		assert(_probing and timeline[0].snapshot.config.paceMode == "normal")
		_capturing = true
		table._action_dock.action_submitted.disconnect(table._on_action_submitted)
		table._action_dock.action_submitted.connect(func(payload): _sent.append(payload))
	_buffered = "buffered" in args
	if OS.has_feature("macos") and not _buffered and not "live" in args:
		_writer = LogWriter.new()
		if _writer.worker.start(_writer.flush,Thread.PRIORITY_LOW) != OK: _writer = null
	var soak := "soak" in args
	var rapid := "loop" in args
	var brief := "short" in args
	var loops := 200 if soak else (20 if rapid else (3 if brief else 1))
	var started := Time.get_ticks_msec()
	var sampling := not (soak or brief)
	_warming = not sampling
	print("pace=",timeline[0].snapshot.config.get("paceMode","normal")," soak=",soak," short=",brief)
	var warm := 0
	for cycle in loops:
		var passed := Time.get_ticks_msec()-started
		if not sampling and (passed>=300000 or (brief and cycle==1)):
			sampling = true
			started = Time.get_ticks_msec()
			frames.clear()
			if _probing: _save_warmup()
			_draw_intervals.clear()
			_postdraw_us = 0
			engine_deltas.clear()
			previous_us = 0
			active_frames = 0
			displayed = 0
			opportunities = 0
			peak = 0
			warm = OS.get_static_memory_usage()
			_record("warm_up_ms=",passed," warm_bytes=",warm)
		elif soak and sampling and passed >= 1800000:
			_record("measured_ms=",passed)
			break
		var previous := 0
		seed(51112634)
		for frame in timeline:
			var at := int(frame.at)
			if at > previous and not rapid:
				await get_tree().create_timer((at-previous)/1000.).timeout
			previous = at
			var snap: Dictionary = frame.snapshot.duplicate(true)
			for key in ["turnDeadline","nextHandAt"]:
				if snap.get(key) != null:
					snap[key] = int(Time.get_unix_time_from_system()*1000) + int(snap[key]) - 100000 - at
			if _probing:
				_at = at
				_hand_us = 0
				_turn_us = 0
				_probe_phase(snap.street,Time.get_ticks_usec())
			var start := Time.get_ticks_usec()
			GameState.apply_snapshot(snap)
			if not table.visible:
				table.show()
				table.on_entered_table()
				running = true
			if GameState.is_my_turn():
				opportunities += 1
				var button := table._action_dock._call_btn
				if button.is_visible_in_tree() and not button.disabled:
					displayed += 1
					if _probing: _button_start = start
					_record("actionable_us=",Time.get_ticks_usec()-start)
					if _probing:
						_record("input_phase=",snap.street," table_us=",_table_done-start,
							" hand_us=",_hand_us," reminder_us=",_turn_us)
					if _capturing and at == 600: _check_input()
			_record("frame=",at," street=",snap.street," turn=",snap.turnId," hero=",GameState.is_my_turn()," apply_us=",Time.get_ticks_usec()-start)
			await get_tree().process_frame
		if timeline[0].snapshot.config.get("paceMode")=="fast":
			_record("voice=",AudioManager.fast_diagnostics," background=",director._background)
			if not rapid and "mute" not in args and "check_sound" in args:
				assert(AudioManager.fast_diagnostics.get("played",0)==(cycle+1)*9)
				assert(AudioManager.fast_diagnostics.get("late",0)==0 and not director._background)
				assert(AudioManager._current_voice_cue=="deal")
		assert(GameState.snapshot.handNumber == 2)
		await get_tree().create_timer(1.5 if not rapid else .2).timeout
		var leave := Time.get_ticks_usec()
		table.hide()
		var hidden := Time.get_ticks_usec()
		GameState.clear_room()
		if _probing:
			var cleared := Time.get_ticks_usec()
			_teardown.append([cycle+1,leave,hidden-leave,cleared-hidden])
		await get_tree().process_frame
		if _probing: _probe_flush()
		if _probing:
			_record("warm_batches=",motion._glyph_batch)
			if not rapid and not AppSettings.high_fx_quality: assert(motion._glyph_batch == 0)
			if timeline[0].snapshot.config.get("paceMode") == "fast": assert(motion._glyph_batch == 0)
		_record("cycle=",cycle+1," bytes=",OS.get_static_memory_usage())
		if cycle == 3 and not soak: warm = OS.get_static_memory_usage()
	if brief: _record("measured_ms=",Time.get_ticks_msec()-started)
	running = false
	if _writer:
		print("writer_peak_us=",_writer.close())
		_writer = null
	print("startup_canvas_us=",CinemaCast.startup_canvas_us," startup_pipelines=",CinemaCast.startup_pipelines)
	for row in _rows: print(row)
	print("buffered=",_buffered," max_log_us=",_log_cost," end_us=",_log_end)
	if _probing:
		if not _draw_intervals.is_empty():
			_draw_intervals.sort()
			print("postdraw_n=",_draw_intervals.size()," p95_us=",_draw_intervals[int(_draw_intervals.size()*.95)]," max_us=",_draw_intervals[-1])
		print("draw_boundaries unavailable=",_skipped_draws," max_to_iteration_us=",_peak_wait," max_to_root_us=",_peak_work)
		if not _iterations.is_empty():
			_iterations.sort()
			print("iteration_n=",_iterations.size()," p95_us=",_iterations[int(_iterations.size()*.95)]," max_us=",_iterations[-1])
		for item in _bindings:
			print("bind_us=%d start_us=%d at=%d standby=%d warm=%d file=%s" % item)
		for stall in _stalls: print(stall)
		for warm_line in _warm_lines: print("warm_",warm_line)
		_print_draw_gaps(_draw_gaps,"")
		_print_draw_gaps(_warm_gaps,"warm_")
		for item in _teardown: print("leave_cycle=%d start_us=%d hide_us=%d clear_us=%d" % item)
		for item in _window_changes: print("window=%s start_us=%d duration_us=%d" % item)
	engine_deltas.sort()
	print("engine_delta_ms p50=",engine_deltas[engine_deltas.size()/2]," p95=",engine_deltas[int(engine_deltas.size()*.95)]," p99=",engine_deltas[int(engine_deltas.size()*.99)])
	frames.sort()
	print("n=",frames.size()," p50=",frames[frames.size()/2]," p95=",frames[int(frames.size()*.95)]," p99=",frames[int(frames.size()*.99)]," max=",frames[-1]," >100=",frames.filter(func(f):return f>100).size()," warm=",warm)
	print("decoding_frames=",active_frames," peak_static=",peak," actionable=",displayed,"/",opportunities)
	assert(opportunities>0 and displayed==opportunities)
	if timeline[0].snapshot.config.get("paceMode")=="fast": assert(active_frames==0)
	if _capturing:
		# PNG compression can take hundreds of milliseconds on the phone.
		# Save the four readbacks after the hand so no tween skips a sample.
		var path := OS.get_environment("DP_CAPTURE_DIR")
		if path.is_empty(): path = "user://"
		var saved := []
		for tag in _captures:
			var err: Error = _captures[tag].save_png(path.path_join("pace-%s.png" % tag))
			if err == OK: saved.append(tag)
		print("capture names=",_captures.keys()," crossings=",_crossings," gap=",_gap," submissions=",_sent,
			" capture focused=",_input_focus," interactive=",_input_ready)
		var report := {"frames":saved, "crossings":_crossings, "gap":_gap, "sent":_sent,
			"focus":_input_focus, "interactive":_input_ready, "silver":_silver, "gold":_gold}
		if OS.has_feature("all_hevc") or OS.has_feature("macos"):
			report.threads = await _check_reaping()
		var manifest := FileAccess.open(path.path_join("pace-capture.json"),FileAccess.WRITE)
		if manifest:
			manifest.store_string(JSON.stringify(report))
			manifest.close()
		if not manifest or not _input_focus or not _input_ready or _sent != [{"type":"call","turnId":1}] \
				or _crossings < 1 or _gap <= 0 or saved.size() != 4 or not _silver or not _gold \
				or report.get("threads",[]).any(func(item): return not item.ok):
			push_error("Incomplete capture: " + JSON.stringify(report))
			get_tree().quit(1)
			return
	print("PACE RENDER PASS")
	get_tree().quit()

# Monotonic CPU timings around the actual draw boundaries. A long request,
# a late drawable, and a delayed next iteration have different causes.
var _probing := false
# process_frame fires before the replay coroutine and all autoloads.
# Keep the original root _process metric, including frames without draws.
var _iteration_us := 0
var _prior_iteration := 0
var _iterations: Array[int] = []
var _bindings := []
var _warming := false
var _draw_intervals: Array[int] = []
var _draw_count := 0
var _previous_draw := 0
var _skipped_draws := 0
var _peak_wait := 0
var _peak_work := 0
var _stalls := PackedStringArray()
var _last_draw_at := -1
var _root_count := 0
var _last_draw_root := 0
var _draw_gaps := []
var _warm_gaps := []
var _warm_lines := PackedStringArray()
var _teardown := []
var _window_changes := []
var _predraw_us := 0
var _postdraw_us := 0
var _phase := ""
var _phase_us := 0
var _phase_pipelines := 0
var _phase_frames: Array[float] = []
var _phase_span := 0
var _phase_offset := 0
var _worst_before := 0
var _worst_draw := 0
var _worst_after := 0
var _shot := ""
var _first_texture_us := 0
var _mix_frames := 0
var _shown := 0
var _at := 0
var _table_done := 0
var _hand_start := 0
var _hand_us := 0
var _turn_start := 0
var _turn_us := 0
var _button_start := 0
var _button_draw := 0
var _over_budget := 0
var _double_period := 0
var _run := 0
var _max_run := 0
var _run_end_us := 0
var _slow_events := PackedStringArray()
var _last_pipeline := 0

func _measure_bind(path: String, start: int, elapsed: int, standby: bool) -> void:
	if _bindings.size() < 1024:
		_bindings.append([elapsed,start,_at,int(standby),int(_warming),path.get_file()])

func _mark_iteration() -> void:
	_prior_iteration = _iteration_us
	_iteration_us = Time.get_ticks_usec()

func _probe_start() -> void:
	_probing = true
	get_tree().process_frame.connect(_mark_iteration)
	RenderingServer.frame_pre_draw.connect(func(): _predraw_us = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(_capture_draw)
	print("render_settings driver=", RenderingServer.get_current_rendering_driver_name(),
		" vsync=", DisplayServer.window_get_vsync_mode(),
		" queue=", ProjectSettings.get_setting_with_override("rendering/rendering_device/vsync/frame_queue_size"),
		" buffers=", ProjectSettings.get_setting_with_override("rendering/rendering_device/vsync/swapchain_image_count"),
		" swappy=", ProjectSettings.get_setting_with_override("display/window/frame_pacing/android/swappy_mode"))

# Separate counters as well as frame distributions at the warm-up boundary.
# Preserve the original events for diagnosing startup without logging mid-run.
func _save_warmup() -> void:
	_warming = false
	_iterations.clear()
	_warm_lines.append("draw_boundaries unavailable=%d max_to_iteration_us=%d max_to_root_us=%d max_log_us=%d end_us=%d" % [
		_skipped_draws,_peak_wait,_peak_work,_log_cost,_log_end])
	_warm_lines.append_array(_stalls)
	_stalls.clear()
	_warm_gaps = _draw_gaps
	_draw_gaps = []
	_skipped_draws = 0
	_peak_wait = 0
	_peak_work = 0
	_log_cost = 0
	_log_end = 0
	_last_draw_at = -1

func _print_draw_gaps(gaps: Array, prefix: String) -> void:
	for item in gaps:
		print(prefix+"draw_gap_us=%d end_us=%d prior_at=%d at=%d to_iteration=%d to_root=%d to_pre=%d draw=%d root_ticks=%d focused=%d iteration_us=%d prior_work_us=%d work_us=%d" % item)

func _capture_draw() -> void:
	_draw_count += 1
	var post := Time.get_ticks_usec()
	if running and _postdraw_us:
		var span := post-_postdraw_us
		_draw_intervals.append(span)
		# A slow draw and a slow root tick do not necessarily coincide.
		# Store integers only. Keep the full series for P95, cap detail.
		if span > 20000 and _draw_gaps.size() < 256:
			# The OS can suppress drawing across several active root ticks.
			# That interval is still real but cannot be split as one iteration.
			var roots := _root_count - _last_draw_root
			var ordered := roots == 1 and _prior_iteration > 0 and _prior_iteration <= _postdraw_us \
				and _postdraw_us <= _iteration_us and _iteration_us <= previous_us \
				and previous_us <= _predraw_us and _predraw_us <= post and _draw_count == _previous_draw + 1
			_draw_gaps.append([span,post,_last_draw_at,_at,
				_iteration_us-_postdraw_us if ordered else -1, previous_us-_iteration_us if ordered else -1,
				_predraw_us-previous_us if ordered else -1, post-_predraw_us if ordered else -1,
				roots,int(DisplayServer.window_is_focused()),
				_iteration_us-_prior_iteration if ordered else -1, _postdraw_us-_prior_iteration if ordered else -1,
				post-_iteration_us if ordered else -1])
	_last_draw_root = _root_count
	_last_draw_at = _at
	_postdraw_us = post
	if _button_start:
		_button_draw = maxi(_button_draw, _postdraw_us - _button_start)
		_button_start = 0
	if _capturing: _capture_visual()

func _probe_phase(street: String, start: int) -> void:
	if _phase != street:
		_probe_flush()
		_phase = street
		_phase_us = start
		_phase_pipelines = int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))
		_last_pipeline = _phase_pipelines
		_over_budget = 0
		_double_period = 0
		_run = 0
		_max_run = 0
		_run_end_us = 0
		_button_draw = 0
		_slow_events.clear()
		_phase_span = 0
		_first_texture_us = 0
		_shot = ""
		_mix_frames = 0
		_shown = 0

func _probe_frame(now: int) -> void:
	if _phase.is_empty(): return
	if OS.has_feature("all_hevc") and not CinemaCast.active.is_empty():
		_shown = maxi(_shown, CinemaCast.movie.shown)
		if CinemaCast.movie.sound.playing: _mix_frames += 1
	if _shot.is_empty() and not CinemaCast.active.is_empty() and CinemaCast.movie.stream_position > 0.0:
		_shot = CinemaCast.active
		_first_texture_us = now-_phase_us
	if not previous_us: return
	var span := now-previous_us
	# A skipped draw (e.g. occlusion) must not reuse the previous draw's
	# timestamps. -1 indicates unavailable components, never a discarded gap.
	var valid := _draw_count == _previous_draw+1 and previous_us <= _predraw_us \
		and _predraw_us <= _postdraw_us and _postdraw_us <= _iteration_us and _iteration_us <= now
	var before := _predraw_us-previous_us if valid else -1
	var draw := _postdraw_us-_predraw_us if valid else -1
	var after := now-_postdraw_us if valid else -1
	var wait := _iteration_us-_postdraw_us if valid else -1
	var work := now-_iteration_us if _iteration_us >= previous_us else -1
	if not valid: _skipped_draws += 1
	_peak_wait = maxi(_peak_wait,wait)
	_peak_work = maxi(_peak_work,work)
	if span >= 20000 and _stalls.size() < 256:
		_stalls.append("gap_us=%d end_us=%d at=%d pre=%d draw=%d to_iteration=%d to_root=%d draws=%d focus=%s" % [
			span,now,_at,before,draw,wait,work,_draw_count-_previous_draw,DisplayServer.window_is_focused()])
	_phase_frames.append(span / 1000.0)
	if span > 20000: _over_budget += 1
	# Keep isolated stalls distinct from a sustained ~30 Hz cadence.
	if span >= 28000 and span <= 38000:
		_double_period += 1
		_run += 1
		if _run > _max_run:
			_max_run = _run
			_run_end_us = now - _phase_us
	else:
		_run = 0
	var pipelines := int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))
	if (span >= 50000 or pipelines != _last_pipeline) and _slow_events.size() < 12:
		_slow_events.append("%d/%d/%d/%d/%d/%d/%s" % [now - _phase_us, span,
			before, draw, after,
			pipelines - _last_pipeline, CinemaCast.active])
	_last_pipeline = pipelines
	if span > _phase_span:
		_phase_span = span
		_phase_offset = now - _phase_us
		_worst_before = before
		_worst_draw = draw
		_worst_after = after

func _probe_flush() -> void:
	if _phase_frames.is_empty(): return
	_phase_frames.sort()
	_record("phase=",_phase," frames=",_phase_frames.size()," p95_ms=",_phase_frames[int(_phase_frames.size()*.95)],
		" max_us=",_phase_span," offset_us=",_phase_offset," before_us=",_worst_before," draw_us=",_worst_draw," after_us=",_worst_after,
		" pipelines=",int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))-_phase_pipelines,
		" first_movie=",_shot," movie_us=",_first_texture_us," hevc_shown=",_shown," synced_audio_frames=",_mix_frames)
	# Event fields in us: phase offset / gap / before / draw / after / new pipelines / clip.
	_record("cadence=",_phase," over20=",_over_budget," near33=",_double_period,
		" consecutive=",_max_run," run_end_us=",_run_end_us," button_to_postdraw_us=",_button_draw,
		" events=",",".join(_slow_events))
	_phase_frames.clear()
	_phase = ""

func _cover_test() -> void:
	get_tree().root.gui_embed_subwindows = false
	var w := Window.new()
	w.title = "牌桌窗口恢复测试"
	w.borderless = true
	w.size = get_window().size+Vector2i(12,12)
	w.position = get_window().position-Vector2i(6,6)
	w.visible = false
	var face := ColorRect.new()
	face.color = Color("#132421")
	w.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var note := Label.new()
	note.text = "正在测试遮挡后的牌桌恢复"
	face.add_child(note)
	note.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	add_child(w)
	for i in 3:
		await get_tree().create_timer(1.0).timeout
		_record("cover ",Time.get_ticks_msec())
		var show_start := Time.get_ticks_usec()
		w.show()
		_window_changes.append(["show",show_start,Time.get_ticks_usec()-show_start])
		await get_tree().create_timer(1.1).timeout
		var hide_start := Time.get_ticks_usec()
		w.hide()
		_window_changes.append(["hide",hide_start,Time.get_ticks_usec()-hide_start])
		_record("uncover ",Time.get_ticks_msec())
	w.queue_free()

# Only in the dedicated, unscored capture run on cinema-normal.json.
var _capturing := false
var _sent: Array = []
var _crossings := 0
var _gap := INF
var _captures := {}
var _input_focus := false
var _input_ready := false
var _silver := false
var _gold := false

# Run only after scoring and image readback. Disable the usual polling path
# so a hidden table must reap the worker through its cancellation callback.
func _check_reaping() -> Array:
	var stage = table._table_felt.dealer
	var checks := []
	var processing: bool = stage.is_processing()
	stage.set_process(false)
	for reason in ["fast","leave","account","stop"]:
		GameState.clear_room()
		stage._prepare()
		var launched: bool = stage._loader.is_started() and stage._prepared
		if reason == "leave":
			var until := Time.get_ticks_msec()+2000
			while stage._loader.is_alive() and Time.get_ticks_msec() < until:
				await get_tree().process_frame
		var active: bool = stage._loader.is_alive()
		var unclaimed: bool = stage._loader.is_started() and not active
		var start := Time.get_ticks_usec()
		match reason:
			"fast": GameState.preview_entry(true)
			"leave": GameState.clear_room()
			"account": NetworkClient.signed_out.emit()
			"stop": stage.stop()
		while stage._loader.is_started() and Time.get_ticks_usec()-start < 2000000:
			await get_tree().process_frame
		var ok: bool = launched and (reason != "leave" or unclaimed) and not stage._loader.is_started() \
			and not stage._prepared and stage._media.is_empty() and stage._media_cancel == null
		checks.append({"case":reason,"ok":ok,"active":active,"us":Time.get_ticks_usec()-start,
			"pending":stage._loader.is_started(),"cache":stage._media.size()})
	stage.set_process(processing)
	GameState.clear_room()
	return checks

func _save_frame(tag: String) -> void:
	if _captures.has(tag): return
	var shot := get_viewport().get_texture().get_image()
	_captures[tag] = shot
	print("captured=",tag," size=",shot.get_size()," at_ms=",_at)

func _check_input() -> void:
	await get_tree().create_timer(.25).timeout
	var button := table._action_dock._call_btn
	assert(button.is_visible_in_tree() and not button.disabled)
	assert(table._time_bar.is_visible_in_tree() and table._time_bar.value > 0)
	print("capture layers=", [table._center_root.z_index,motion.z_index,table._status_wrap.z_index,
		table._time_bar.z_index,table._dock_pad.z_index]," target=",button.get_global_rect())
	assert(table._center_root.z_index < motion.z_index)
	for price in [table._pot_center, table._pool_summary]:
		assert(price.get_parent() == table._center_root and price.z_index + table._center_root.z_index > motion.z_index)
	_input_focus = DisplayServer.window_is_focused()
	_input_ready = table._action_dock._can_interact()
	print("capture focused=", _input_focus, " interactive=", _input_ready)
	if not _input_ready:
		push_error("Foreground capture needs a live action dock")
		get_tree().quit(1)
		return
	for control in [table._status_wrap,table._time_bar,table._dock_pad]:
		assert(control.get_canvas() == motion.get_canvas() and control.z_index > motion.z_index)
	_save_frame("ready")
	var point := get_viewport().get_screen_transform() * button.get_global_rect().get_center()
	for down in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.pressed = down
		event.position = point
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().process_frame
	assert(_sent == [{"type":"call","turnId":1}])

func _capture_visual() -> void:
	if not running: return
	if _at == 600 and table._pot_lbl.is_visible_in_tree():
		for item in motion.get_children():
			if item is PlayingCardView and item.is_visible_in_tree() and item.modulate.a > .1:
				assert(not item.get_global_rect().intersects(table._pot_lbl.get_global_rect()), "Deal crosses pot price")
	if _at == 3000 and table._status_lbl.is_visible_in_tree():
		var label := table._status_lbl.get_global_rect()
		for item in motion.get_children():
			if not item is ChipStackView or not item.is_visible_in_tree() or item.modulate.a < .1: continue
			var center: Vector2 = item.get_global_rect().get_center()
			if absf(center.y-label.get_center().y) > label.size.y*.5+8: continue
			_crossings += 1
			_gap = minf(_gap,center.x-item.chip_w*.5-label.end.x)
			print("wager=",item.amount," center=",center," label=",table._status_lbl.text," rect=",label," gap=",_gap)
			_save_frame("raise")
	if _at == 13200 and _postdraw_us-_phase_us > 4550000: _save_frame("flop")
	if _at == 23900 and _postdraw_us-_phase_us > 650000 and not _captures.has("showdown"):
		_silver = false
		_gold = false
		for pod in table._seat_pods:
			var face := pod._portrait
			if not face.is_visible_in_tree(): continue
			if pod._is_hero and not pod._is_winner:
				_silver = face._silver_focus and not face.highlighted and face.focus_weight > 0
			if pod._is_winner:
				_gold = face.highlighted and not face._silver_focus
		if _silver and _gold: _save_frame("showdown")
