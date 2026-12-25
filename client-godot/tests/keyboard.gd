extends Node
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func exercise(frame: Control, field: LineEdit, height: int) -> void:
	field.grab_focus()
	for i in 6:
		frame._adjust(height)
		await get_tree().process_frame
	var rect := field.get_global_rect()
	var limit := get_viewport().get_visible_rect().size.y - height
	print(field.placeholder_text," ",height," ",rect.position.y,"..",rect.end.y," limit=",limit)
	check(rect.position.y >= 0 and rect.end.y <= limit-12, "obscured "+field.placeholder_text)
	if frame.scroll:
		var clip: Rect2 = frame.scroll.get_global_rect()
		check(rect.position.y >= clip.position.y-1 and rect.end.y <= clip.end.y+1, "clipped field")

func restore(frame: Control) -> void:
	frame._adjust(0)
	await get_tree().process_frame
	check(frame.offset_top == 0 and frame.offset_bottom == 0, "restore after keyboard")

func _ready() -> void:
	AppSettings.server_url = ""
	AppSettings.muted = true
	var main := preload("res://scenes/Main.tscn").instantiate()
	add_child(main)
	var auth = main._auth
	await get_tree().process_frame
	await exercise(auth._frame, auth.email, 360)
	await exercise(auth._frame, auth.password, 360)
	auth._mode(true)
	check(auth.username.visible and not auth.username.secret and auth._avatar.visible, "registration identity")
	auth.username.text = "   "
	await auth._submit()
	check(auth.message.text == "请输入用户名", "require username")
	await exercise(auth._frame, auth.username, 480)
	await exercise(auth._frame, auth.confirmation, 480)
	await exercise(auth._frame, auth.email, 480)
	auth._mode(false,true)
	check(not auth.username.visible and not auth._avatar.visible, "reset excludes identity")
	await exercise(auth._frame, auth.recovery, 510)
	await exercise(auth._frame, auth.confirmation, 510)
	await exercise(auth._frame, auth.confirmation, 605)
	await restore(auth._frame)
	main._lobby.open_server_config_sheet()
	var page = main._sheet.page
	var edit = page.find_children("*","LineEdit",true,false)[0]
	edit.get_parent().show()
	await get_tree().process_frame
	await exercise(page.pad, edit, 450)
	await exercise(page.pad, edit, 605)
	await restore(page.pad)
	main._sheet.close_sheet(true)
	auth.hide()
	main._lobby.show()
	await get_tree().process_frame
	await exercise(main._lobby._pad, main._lobby._name_edit, 355)
	await exercise(main._lobby._pad, main._lobby._name_edit, 610)
	await restore(main._lobby._pad)
	print("KEYBOARD TEST ", failures, " failures")
	get_tree().quit(1 if failures else 0)
