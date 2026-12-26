extends Node
const Pages := preload("res://scripts/ui/AccountPages.gd")
const Settings := preload("res://scripts/ui/SettingsPages.gd")
var sheet := BottomSheet.new()
var failures := 0

func expect(value: bool, message: String) -> void:
	if not value:
		failures += 1
		print("FAIL ",message)


func shot(label: String) -> void:
	var target := OS.get_environment("DP_DEFAULTS_CAPTURE")
	if target.is_empty(): return
	await get_tree().process_frame
	var result := get_viewport().get_texture().get_image().save_png(target.get_base_dir().path_join(label+".png"))
	expect(result==OK,"save "+label)


func _ready() -> void:
	if not ProjectSettings.get_setting("application/config/name").begins_with("DP-test-"):
		get_tree().quit(2)
		return
	AppSettings.session_owner = "scroll-test"
	add_child(sheet)
	var cfg := ConfigFile.new()
	var hands := []
	for i in 25:
		hands.append({"net":(i-10)*300,"room":"123456","hand":25-i})
	cfg.set_value(AppSettings.session_owner,"hands",hands)
	assert(cfg.save(GameState.RESULTS_PATH)==OK)
	await check_records()
	await check_tab(1)
	await check_tab(2)
	var body := sheet.open_sheet("测试",320)
	for i in 25: body.add_child(Label.new())
	for tick in 6: await get_tree().process_frame
	expect(not sheet._scroll.get_v_scroll_bar().visible and body.size.x==sheet._scroll.size.x,"drawer full width")
	print("Scroll edge ", "PASS" if failures==0 else "FAIL", " failures=",failures)
	get_tree().quit(int(failures>0))


func check_records() -> void:
	var page := sheet.open_page("战绩",2,Callable(),2)
	Pages.records(page,{"handsPlayed":25})
	for tick in 8: await get_tree().process_frame
	var scroll := page.scroll
	var bar := scroll.get_v_scroll_bar()
	expect(not bar.visible and page.body.size.x==scroll.size.x,"no column")
	var end := int(bar.max_value-bar.page)
	expect(end>50 and not scroll._edge.visible,"overflow and quiet at entry")
	scroll.scroll_vertical = end-8
	await get_tree().process_frame
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_WHEEL_DOWN
	mouse.position = scroll.get_global_rect().get_center()
	mouse.pressed = true
	get_viewport().push_input(mouse,true)
	await get_tree().create_timer(.17).timeout
	expect(scroll.scroll_vertical==end and scroll._edge.visible,"wheel reaches edge")
	await shot("records")
	await get_tree().create_timer(.6).timeout
	expect(not scroll._edge.visible and scroll.scroll_vertical==end,"fades without shifting")
	scroll.scroll_vertical = end-30
	await get_tree().process_frame
	scroll.scroll_started.emit()
	scroll.scroll_vertical = end
	scroll.scroll_ended.emit()
	expect(scroll._edge.visible,"inertial end")
	scroll.scroll_vertical = end-50
	expect(not scroll._edge.visible,"reversing clears")


func check_tab(tab: int) -> void:
	Settings.settings(sheet,func(): pass,func(): pass,Callable(),tab)
	for tick in 6: await get_tree().process_frame
	await shot("hall" if tab==1 else "global")
	if tab==1:
		var short := sheet.page.scroll
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = true
		short.gui_input.emit(wheel)
		expect(not short._edge.visible,"short lists stay quiet")
