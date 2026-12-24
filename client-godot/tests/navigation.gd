extends Node
## Run in a separate process. No real account, saved settings or room is needed.
var main
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1

func back() -> void:
	main._last_back_ms = -300
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await get_tree().create_timer(.22).timeout

func _ready() -> void:
	AppSettings.server_url = ""
	AppSettings.muted = true
	main = load("res://scenes/Main.tscn").instantiate()
	add_child(main)
	var sheet: BottomSheet = main._sheet
	check(not get_tree().quit_on_go_back, "Android back must stay in the app")
	for register in [true, false]:
		main._auth._mode(register, not register)
		await back()
		check(not main._auth._register and not main._auth._reset and not sheet.visible, "return to sign in")
	await back()
	check(sheet.visible and sheet._title_lbl.text == "退出游戏？", "confirm exit")
	await back()
	check(not sheet.visible and main._auth.visible, "cancel exit")
	NetworkClient.account = {"accountId": 1, "globalChips": 1000}
	main._show_home()
	CinemaCast.cancel()
	main._lobby.open_create_room_sheet()
	var form := sheet.page.body
	var interval := form.get_child(-1)
	var advanced := form.get_child(-3)
	check(not interval.visible, "advanced settings collapsed")
	advanced.pressed.emit()
	await get_tree().process_frame
	check(interval.visible and interval.get_child(2).button_pressed, "five-second default")
	for i in LobbyView.INTERVAL_OPTS.size():
		var button := interval.get_child(i+1) as Button
		button.button_pressed = true
		button.pressed.emit()
		check(main._lobby._cfg_interval == LobbyView.INTERVAL_OPTS[i], "next hand option")
		check(main._lobby._cfg_timer == 30, "independent turn timer")
	advanced.pressed.emit()
	check(not interval.visible, "collapse advanced settings")
	await back()
	main._home._open_settings()
	main._home.SettingsPages.rules(sheet, main._home._open_settings)
	await back()
	check(sheet.page != null and sheet.page.heading.text == "大厅设置", "rules return to settings")
	await back()
	check(not sheet.visible and main._home.visible, "close settings")
	main._show_lobby()
	main._lobby._stage.clip("D02")
	await back()
	check(main._lobby.visible and CinemaCast.active.is_empty(), "stop preview")
	await back()
	check(main._home.visible, "gallery returns home")
	CinemaCast.cancel()
	await back()
	check(sheet.visible and not NetworkClient.account.is_empty(), "exit is not logout")
	await back()
	check(not sheet.visible and main._home.visible, "continue game")
	print("NAVIGATION TEST ", failures, " failures")
	get_tree().quit(failures)
