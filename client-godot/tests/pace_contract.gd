extends Node
const Quick := preload("res://scripts/ui/QuickPlay.gd")
const Pace := preload("res://scripts/ui/PaceChoice.gd")
var sheet := BottomSheet.new()
var key := "pace-" + str(Time.get_ticks_usec())
var launched := 0

func open_quick() -> Quick:
	var quick := Quick.new()
	quick.setup(sheet.open_page("快速开始",-1), key, func(_data): launched += 1)
	return quick


func _ready() -> void:
	get_tree().create_timer(15).timeout.connect(func():get_tree().quit(2))
	add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	sheet.size = Vector2(320,740)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/pace_contract.json"))
	var old: Dictionary = data.quickLegacy
	old.seats = int(old.seats)
	var both := old.duplicate()
	both.paceMode = "normal"
	var fast := both.duplicate()
	fast.paceMode = "fast"
	var cfg := ConfigFile.new()
	cfg.set_value("quick","last",old)
	cfg.set_value("quick","saved",[{}, old, fast, null, both, "?", {"seats":3}])
	var path := "user://quick_play_%s.cfg" % key.sha256_text()
	assert(cfg.save(path)==OK)
	var q := open_quick()
	assert(q.selection == both and q.saved == [both,fast])
	assert(q._pace.row.get_child(2).disabled and q.payload().config.nextHandSeconds==5)
	q._select(fast)
	q._start.pressed.emit()
	assert(launched==0 and q._start.disabled)
	NetworkClient._learn_features(data.list.data)
	assert(not q._start.disabled)
	assert(JSON.parse_string(JSON.stringify(q.payload().config)) == data.create.payload.config)
	q._start.pressed.emit()
	assert(launched==1)
	q = open_quick()
	assert(q.selection==fast and q.saved.size()==2)
	assert(not q._choices.style.note.visible)
	assert(q._save.get_parent()==sheet.page.header)
	for button in [q._choices.seats.get_child(0),q._pace.row.get_child(1),q._choices.style.get_child(0)]:
		var normal: StyleBoxFlat = button.get_theme_stylebox("normal")
		var pressed: StyleBoxFlat = button.get_parent().get_meta(&"selection_slide").ink
		assert(button.get_theme_stylebox("pressed").bg_color.a == 0)
		assert(normal.bg_color.a==0 and normal.border_width_left==0)
		assert(absf(normal.border_color.get_luminance()-normal.bg_color.get_luminance()) < .05)
		assert(pressed.border_color.get_luminance() > pressed.bg_color.get_luminance()+.25)
	for viewport in [Vector2(320,740),Vector2(375,667),Vector2(430,932),Vector2(720,960)]:
		sheet.size = viewport
		for i in 4: await get_tree().process_frame
		assert(not q._save.get_global_rect().intersects(sheet.page.back.get_global_rect()))
		assert(q._start.get_global_rect().end.y<=viewport.y and q.size.x<=sheet.page.scroll.size.x)
		assert(q._pace.row.get_child(2).size.y >= 44 and q._pace.row.get_child(2).button_pressed)
		assert("极速" in q._hint.text and "思考时间不变" in q._pace.note.text)
		if "--preview" in OS.get_cmdline_user_args() and viewport.x==320:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("user://quick.png")
	NetworkClient._invalidate_link()
	assert(q._start.disabled and not NetworkClient.supports("fastPaceV1"))
	NetworkClient._learn_features({"rooms":[]})
	assert(q._start.disabled and q.saved.size()==2)
	NetworkClient._learn_features(data.list.data)
	q._choices.style.select("character")
	assert(q.payload().botStyle=="character" and q._choices.style.note.visible)
	q._toggle_saved()
	NetworkClient._learn_features({"capabilities":["fastPaceV1"]})
	q = open_quick()
	assert(q.selection.style=="character" and q._start.disabled and q.saved.size()==3)
	NetworkClient._learn_features(data.list.data)
	assert(not q._start.disabled)
	var lobby := LobbyView.new()
	lobby.bind_sheet(sheet)
	lobby.hide()
	add_child(lobby)
	sheet.size = Vector2(320,740)
	lobby.open_create_room_sheet()
	var body := sheet.page.body
	var pace := body.get_child(0) as Pace
	for i in 4: await get_tree().process_frame
	assert(pace.mode=="normal" and lobby._cfg_interval==5)
	NetworkClient._learn_features({})
	assert(pace.note.visible and "暂不可用" in pace.note.text)
	NetworkClient._learn_features(data.list.data)
	assert(not pace.note.visible)
	var password := body.get_child(1) as LineEdit
	var privacy := body.get_child(2) as Label
	assert(not privacy.visible)
	password.text_changed.emit("test")
	assert(privacy.visible)
	password.text_changed.emit("")
	assert(not privacy.visible)
	var bots := body.get_node("BotCount")
	assert(bots.get_child_count()==6)
	bots.get_child(0).pressed.emit()
	assert(lobby._cfg_bots==0)
	bots.get_child(3).pressed.emit()
	assert(lobby._cfg_bots==3)
	body.get_node("Seats").get_child(1).pressed.emit()
	assert(lobby._cfg_bots==1 and bots.get_child(1).button_pressed and bots.get_child(2).disabled)
	pace.row.get_child(2).pressed.emit()
	assert(lobby._cfg_interval==3)
	pace.row.get_child(1).pressed.emit()
	assert(lobby._cfg_interval==5)
	body.get_child(-1).get_child(4).pressed.emit()
	pace.row.get_child(2).pressed.emit()
	assert(lobby._cfg_interval==10 and lobby._cfg_timer==30)
	pace.row.get_child(1).pressed.emit()
	assert(lobby._cfg_interval==10)
	body.get_child(-3).pressed.emit()
	await get_tree().create_timer(.4).timeout # Wait for the advanced section to glide into view.
	for row in [bots,body.get_node("Seats"),body.get_child(-1),body.get_child(-2)]:
		for item in row.get_children():
			if item is Label: assert(item.get_line_count()==1)
			else: assert(item.size.x>=44 and item.size.y>=44)
	assert(body.get_child(-1).get_global_rect().end.y<=sheet.page.scroll.get_global_rect().end.y+1)
	lobby.open_join_room_sheet()
	NetworkClient.socket_closing.emit()
	sheet.close_sheet(true)
	await get_tree().process_frame
	var status := []
	for ms in [100,400,500,300,200,150]:
		NetworkClient._record_rtt(ms)
		status.append(NetworkClient.slow_network)
	assert(status == [false,false,true,true,true,false])
	GameState.room_code = "123456"
	NetworkClient._invalidate_link()
	assert(NetworkClient.room_recovering)
	GameState.set_session("123456","P","",data.state.payload)
	assert(GameState.is_fast() and not NetworkClient.room_recovering)
	GameState.clear_room()
	assert(GameState.left_fast and not GameState.is_fast())
	DirAccess.remove_absolute(path)
	await check_result_queue()
	check_session_clear()
	AudioManager.stop_sfx()
	await get_tree().create_timer(.2).timeout
	print("PACE CONTRACT PASS legacy plans, 4 layouts, manual delay, old service, RTT ",status)
	get_tree().quit()

# Only touch the empty, isolated user directory made by the scene runner.
func check_result_queue() -> void:
	if not str(ProjectSettings.get_setting("application/config/name")).begins_with("DP-test-"): return
	GameState.flush_results()
	assert(not FileAccess.file_exists(GameState.RESULTS_PATH))
	var prior := AppSettings.session_owner
	GameState.room_code = "history"
	GameState.snapshot = {"mySeatIndex":0,"seats":[{"id":"P","cards":[1,2],"totalBetThisHand":17}]}
	AppSettings.session_owner = key
	var pots := [{"winners":[{"playerId":"P","amount":42}]}]
	for hand in range(1,14):
		GameState._remember_result(pots,{"handNumber":hand})
		GameState._remember_result([],{"handNumber":hand})
	AppSettings.session_owner = key+"-second"
	GameState.room_code = "other"
	GameState._remember_result([],{"handNumber":13})
	GameState.clear_room()
	var other := GameState.recent_results()
	assert(other.size()==1 and other[0].net==-17 and other[0].room=="other")
	AppSettings.session_owner = key
	var first := GameState.recent_results()
	assert(first.size()==10 and first[-1].hand==4)
	for i in 10:
		assert(first[i].hand==13-i and first[i].net==25 and first[i].room=="history")
	# Let a fresh batch finish by polling, then exercise the erasure barrier.
	GameState.snapshot = {"mySeatIndex":0,"seats":[{"id":"Q","cards":[1,2]}]}
	GameState._remember_result([],{"handNumber":14})
	for i in 180:
		if not GameState._writing.is_started(): break
		await get_tree().process_frame
	assert(not GameState._writing.is_started() and GameState.recent_results()[0].player=="Q")
	GameState._remember_result([],{"handNumber":15})
	GameState.flush_results()
	var file := ConfigFile.new()
	assert(file.load(GameState.RESULTS_PATH)==OK)
	assert(file.get_value(key,"hands")[0].hand==15)
	file.erase_section(key)
	assert(file.save(GameState.RESULTS_PATH)==OK)
	await get_tree().process_frame
	assert(GameState.recent_results().is_empty())
	AppSettings.session_owner = key+"-second"
	assert(GameState.recent_results()==other)
	AppSettings.session_owner = prior
	GameState.clear_room()
	print("Result persistence PASS duplicate, limit, owner, leave, drain, erase")


func check_session_clear() -> void:
	if not str(ProjectSettings.get_setting("application/config/name")).begins_with("DP-test-"): return
	var old_owner := AppSettings.session_owner
	var old_name := AppSettings.player_name
	var path := AppSettings.SETTINGS_PATH
	var saved := ConfigFile.new()
	AppSettings.session_owner = key
	AppSettings.save_session("table","local-fixture")
	assert(saved.load(path) == OK and saved.get_value("session","last_reconnect_token") == "local-fixture")
	AppSettings.clear_session()
	assert(saved.load(path) == OK and saved.get_value("session","last_room_code") == "")
	assert(saved.get_value("session","last_reconnect_token") == "" and saved.get_value("session","owner") == key)
	var expected := FileAccess.get_file_as_string(path)
	assert(expected == saved.encode_to_text())
	AppSettings.clear_session()
	assert(FileAccess.get_file_as_string(path) == expected)
	AppSettings.session_owner = key+"-next"
	AppSettings.player_name = "玩家 · 测试"
	AppSettings.clear_session()
	assert(saved.load(path) == OK and saved.get_value("session","owner") == key+"-next")
	assert(saved.get_value("profile","player_name") == AppSettings.player_name)
	saved.set_value("session","last_reconnect_token","stale")
	assert(saved.save(path) == OK)
	AppSettings.clear_session()
	assert(saved.load(path) == OK and saved.get_value("session","last_reconnect_token") == "")
	assert(DirAccess.remove_absolute(path) == OK)
	AppSettings.session_owner = old_owner
	AppSettings.player_name = old_name
	AppSettings.clear_session()
	assert(saved.load(path) == OK and saved.get_value("session","owner") == old_owner)
	print("Session clear PASS removal, repeat, new owner, pending profile, stale file, missing file")
