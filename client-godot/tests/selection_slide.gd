extends Node
const Style := preload("res://scripts/ui/Lounge.gd")
const Settings := preload("res://scripts/ui/SettingsPages.gd")
const Styles := preload("res://scripts/ui/BotStyleChoice.gd")
var failures := 0
var value := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ",label)


func click(button: Button) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.global_position = event.position
		event.pressed = down
		get_viewport().push_input(event,true)


func _ready() -> void:
	AppSettings.muted = true
	var body := VBoxContainer.new()
	add_child(body)
	body.size = Vector2(360,300)
	var row := Style.form_options(body,"",["2 人","4 人","6 人","9 人"],0,func(i): value=i)
	var styles := Styles.new(body,"random")
	await get_tree().create_timer(.25).timeout
	var marker = row.get_meta(Style.Slide.KEY)
	var start: Rect2 = row.get_child(0).get_rect()
	var end: Rect2 = row.get_child(3).get_rect()
	check(marker.rect==start,"initial selection")
	click(row.get_child(3))
	check(value==3,"immediate choice")
	await get_tree().create_timer(.06).timeout
	var mid: Rect2 = marker.rect
	if Style.Motion.reduced():
		check(mid==end,"no motion")
	else:
		check(mid.position.x>start.position.x and mid.position.x<end.position.x,"in flight")
	click(row.get_child(0))
	check(value==0 and (Style.Motion.reduced() or marker.rect==mid),"reverse without jumping")
	await get_tree().create_timer(.28).timeout
	check(marker.rect==start and row.get_child(3).get_rect()==end,"stable hit targets")
	click(styles.get_child(5))
	check(styles.current=="maniac","second row selection")
	await get_tree().create_timer(.27).timeout
	check(styles.get_meta(Style.Slide.KEY).rect==styles.get_child(5).get_rect(),"cross row")
	click(row.get_child(2))
	body.size.x=290
	await get_tree().create_timer(.28).timeout
	check(marker.rect==row.get_child(2).get_rect(),"resize while moving")
	var sheet := BottomSheet.new()
	add_child(sheet)
	Settings.settings(sheet,func():pass,func():pass)
	await get_tree().create_timer(.35).timeout
	click(sheet.page.category_strip.get_child(2))
	await get_tree().create_timer(.065).timeout
	var tabs := sheet.page.category_strip
	var pos: float = tabs.get_meta(Style.Slide.KEY).rect.position.x
	if not Style.Motion.reduced():
		check(pos>0 and pos<tabs.get_child(2).position.x,"tab underline in flight")
	click(tabs.get_child(1))
	await get_tree().create_timer(.3).timeout
	tabs = sheet.page.category_strip
	check(tabs.get_meta(Style.Slide.KEY).rect==tabs.get_child(1).get_rect(),"tab interruption")
	print("Selection slide failures=",failures)
	get_tree().quit(int(failures>0))
