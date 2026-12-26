extends Node

const Style := preload("res://scripts/ui/Lounge.gd")
const Navigation := preload("res://scripts/ui/BottomNavigation.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func touch(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.global_position = point
	event.pressed = down
	get_viewport().push_input(event,true)


func drag(point: Vector2, distance: float) -> void:
	touch(point,true)
	var motion := InputEventMouseMotion.new()
	motion.position = point + Vector2.DOWN * distance
	motion.global_position = motion.position
	motion.relative = motion.position - point
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(motion,true)
	touch(motion.position,false)


func _ready() -> void:
	AppSettings.muted = true
	var nav := Navigation.new()
	add_child(nav)
	nav.apply_safe_insets(0,0,0)
	nav.set_active(0)
	var action := Style.action("练习",Callable(),true)
	add_child(action)
	action.size = Vector2(280,54)
	var face: Control = action.get_child(0)
	await get_tree().process_frame
	await get_tree().create_timer(.2).timeout
	nav.set_active(4)
	touch(action.size*.5,true)
	await get_tree().create_timer(.08).timeout
	if not Style.Motion.reduced():
		check(face.scale.x < 1 and action.scale == Vector2.ONE,"stable CTA hit area")
		check(nav._marker > 0 and nav._marker < 4,"in-flight navigation")
	touch(action.size*.5,false)
	nav.set_active(1)
	await get_tree().create_timer(.32).timeout
	check(face.scale == Vector2.ONE and nav._marker == 1,"settle at latest destination")
	var sheet := BottomSheet.new()
	add_child(sheet)
	sheet.open_sheet("人物介绍",510)
	await get_tree().create_timer(.35).timeout
	var panel := sheet._sheet_panel
	var point := Vector2(panel.get_global_rect().get_center().x,panel.global_position.y+9)
	if not Style.Motion.reduced():
		drag(point,44)
		check(sheet._carrier.position.y > 0 and not sheet.closing,"grabber tracks a short drag")
		await get_tree().create_timer(.35).timeout
		check(sheet._carrier.position.y == 0 and sheet.visible,"short drag returns to rest")
		drag(point+Vector2.DOWN*25,130)
		check(sheet.closing,"long drag closes")
	else:
		sheet.go_back()
	await get_tree().create_timer(.05).timeout
	sheet.open_sheet("新内容",100)
	await get_tree().create_timer(.35).timeout
	check(sheet.visible and not sheet.closing and sheet._carrier.position.y == 0,"reopen during dismissal")
	sheet.go_back()
	await get_tree().create_timer(.22).timeout
	check(not sheet.visible,"dismissal completes")
	var page := sheet.open_page("战绩",2)
	page.gap(2200)
	await get_tree().create_timer(.3).timeout
	var scroll := page.scroll
	scroll.scroll_vertical = 500
	scroll.glide_to(0)
	await get_tree().create_timer(.08).timeout
	if not Style.Motion.reduced():
		check(scroll.scroll_vertical > 0 and scroll.scroll_vertical < 500,"scroll glides")
		var point_in_list := scroll.get_global_rect().get_center()
		touch(point_in_list,true)
		touch(point_in_list,false)
		var held := scroll.scroll_vertical
		await get_tree().create_timer(.28).timeout
		check(scroll.scroll_vertical == held,"touch interrupts glide")
	scroll.glide_to(0)
	await get_tree().create_timer(.28).timeout
	check(scroll.scroll_vertical == 0,"arrive at top")
	print("Lounge motion ",failures," failures")
	get_tree().quit(failures)
