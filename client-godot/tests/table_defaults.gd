extends Node
const Defaults := preload("res://scripts/ui/TablePreferences.gd")
const Settings := preload("res://scripts/ui/SettingsPages.gd")
const Quick := preload("res://scripts/ui/QuickPlay.gd")
var sheet := BottomSheet.new()
var profile_key := "prefs-" + str(Time.get_ticks_usec())


func settings() -> Defaults:
	Settings.settings(sheet,func(): pass,func(): pass)
	return sheet.page.body.get_node("TablePreferences")


func quick() -> Quick:
	var q := Quick.new()
	q.setup(sheet.open_page("快速开始",-1),AppSettings.session_owner,func(_payload): pass)
	return q


func _ready() -> void:
	get_tree().create_timer(15).timeout.connect(func():get_tree().quit(2))
	add_child(sheet)
	sheet.set_anchors_preset(Control.PRESET_TOP_LEFT)
	sheet.size = Vector2(320,740)
	AppSettings.session_owner = profile_key
	NetworkClient._learn_features({"capabilities":["fastPaceV1","characterStyleV1"]})
	var lobby := LobbyView.new()
	lobby.bind_sheet(sheet)
	lobby.hide()
	add_child(lobby)
	var previous_fx := AppSettings.high_fx_quality
	var prefs := settings()
	await get_tree().create_timer(.32).timeout
	assert(not prefs._choices.fast.button_pressed and not prefs._choices.character.button_pressed)
	for size in [Vector2(320,568),Vector2(320,740),Vector2(375,667),Vector2(720,960),Vector2(430,932)]:
		sheet.size = size
		for i in 5: await get_tree().process_frame
		assert(prefs.size.x == sheet.page.scroll.size.x)
		assert(not sheet.page.scroll.get_v_scroll_bar().is_visible_in_tree())
		var tabs := sheet.page.category_strip as Control
		var bounds := tabs.get_global_rect()
		sheet.page.scroll.scroll_vertical = 2000
		await get_tree().process_frame
		assert(bounds == tabs.get_global_rect())
		assert(bounds.position.x==0 and bounds.size.x==size.x)
		for tab in tabs.get_children(): assert(absf(tab.size.x-size.x/3)<1.1)
		if size.y == 568: assert(sheet.page.scroll.scroll_vertical > 0)
		assert(sheet.page.body.get_global_rect().end.y <= sheet.page.scroll.get_global_rect().end.y + 1)
		sheet.page.scroll.scroll_vertical = 0
		for button in prefs._choices.values():
			assert(button.size.y>=44 and button.size.x>=180)
	NetworkClient._learn_features({"capabilities":["fastPaceV1","characterStyleV1"]})
	prefs._choices.fast.button_pressed = true
	var q := quick()
	assert(q.selection.paceMode=="fast" and q.selection.style=="random")
	prefs = settings()
	assert(prefs._choices.fast.button_pressed)
	prefs._choices.character.button_pressed = true
	if OS.get_environment("DP_DEFAULTS_CAPTURE"):
		for i in 10: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("DP_DEFAULTS_CAPTURE"))
	q = quick()
	assert(q.payload().botStyle=="character" and q.payload().config.nextHandSeconds==3)
	q._toggle_saved()
	q._change("style","solid")
	q._change("paceMode","normal")
	q = quick()
	assert(q.selection.paceMode=="fast" and q.selection.style=="character")
	lobby.open_create_room_sheet()
	assert(lobby._cfg_pace=="fast" and lobby._cfg_interval==3 and lobby._cfg_timer==30 and lobby._cfg_bot_style=="character")
	prefs = settings()
	NetworkClient._learn_features({})
	assert(prefs._notice.text.contains("暂不支持"))
	q = quick()
	assert(not q._start.disabled and q.selection.paceMode=="normal" and q.selection.style=="solid")
	assert(q.saved.size()==1 and q.saved[0].paceMode=="fast" and q.saved[0].style=="character")
	NetworkClient._learn_features({"capabilities":["fastPaceV1","characterStyleV1"]})
	prefs = settings()
	prefs._choices.fast.button_pressed = false
	q = quick()
	assert(q.selection.style=="character" and q.selection.paceMode=="normal")
	prefs = settings()
	prefs._choices.character.button_pressed = false
	lobby.open_create_room_sheet()
	assert(lobby._cfg_pace=="normal" and lobby._cfg_interval==5 and lobby._cfg_bot_style=="random")
	q = quick()
	assert(q.selection.style=="solid" and q.selection.paceMode=="normal")
	q._select(q.saved[0])
	assert(q.payload().botStyle=="character" and q.payload().config.paceMode=="fast")
	q = quick()
	assert(q.selection.style=="random" and q.selection.paceMode=="normal")
	prefs = settings()
	NetworkClient._learn_features({"capabilities":["fastPaceV1","characterStyleV1"]})
	prefs._choices.fast.button_pressed = true
	AppSettings.session_owner = profile_key+"-other"
	prefs._choices.character.button_pressed = true
	assert(not prefs._choices.character.button_pressed and not Defaults.read(profile_key).character)
	assert(quick().selection==Quick.DEFAULT and settings()._choices.fast.button_pressed==false)
	assert(previous_fx==AppSettings.high_fx_quality)
	print("Table defaults PASS independent preferences, accounts, layouts, plans, unavailable features, overrides")
	get_tree().quit()
