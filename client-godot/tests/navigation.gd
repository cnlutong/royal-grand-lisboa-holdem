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
	AppSettings.high_fx_quality = true
	main = load("res://scenes/Main.tscn").instantiate()
	add_child(main)
	var sheet: BottomSheet = main._sheet
	var fx: TableMotion = main._table_fx
	var table: TableView = main._table
	check(fx.get_canvas() == table._status_wrap.get_canvas(), "chips and status share stacking order")
	check(fx.get_global_transform() == Transform2D.IDENTITY, "motion uses screen coordinates")
	check(table._center_root.z_index < fx.z_index and fx.z_index < table._status_wrap.z_index, "chip flight behind price")
	check(fx.z_index < table._time_bar.z_index and fx.z_index < table._dock_pad.z_index, "clock and controls above chip flight")
	check(not get_tree().quit_on_go_back, "Android back must stay in the app")
	for register in [true, false]:
		main._auth._mode(register, not register)
		if register:
			main._auth.username.text = "初见"
			main._auth._avatar.pressed.emit()
			await get_tree().process_frame
			check(sheet.visible and sheet.page != null, "registration avatar editor")
			var field: LineEdit = sheet.page.body.find_children("*","LineEdit",true,false)[0]
			field.text = "龙"
			field.text_changed.emit(field.text)
			sheet.page.footer.get_child(0).pressed.emit()
			await get_tree().create_timer(.25).timeout
			check(not sheet.visible and main._auth._avatar_id is String, "apply registration avatar")
			check(main._auth.username.text == "初见", "preserve username")
		await back()
		check(not main._auth._register and not main._auth._reset and not sheet.visible, "return to sign in")
	await back()
	check(sheet.visible and sheet._title_lbl.text == "退出游戏？", "confirm exit")
	await back()
	check(not sheet.visible and main._auth.visible, "cancel exit")
	NetworkClient.account = {"accountId": 1, "globalChips": 1000}
	main._show_home()
	CinemaCast.cancel()
	var nav: HBoxContainer = main._navigation.bar
	for i in 5:
		check(nav.get_child(i).text == ["大厅","角色","战绩","排行榜","我的"][i], "navigation order")
	await get_tree().process_frame
	var bounds := nav.get_global_rect()
	for target in [1, 2, 3, 4, 0]:
		var center: Vector2 = nav.get_child(target).get_global_rect().get_center()
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = center
			click.pressed = down
			get_viewport().push_input(click, true)
		await get_tree().process_frame
		check(nav.is_visible_in_tree() and main._navigation.active == target, "active section %d" % target)
		check(nav.get_global_rect() == bounds, "fixed navigation %d" % target)
	CinemaCast.cancel()
	nav.get_child(1).pressed.emit()
	var lobby: LobbyView = main._lobby
	for fighter in Characters.FIGHTERS:
		lobby._select_fighter(fighter.id, false)
		lobby._options.get_child(0).pressed.emit()
		await get_tree().process_frame
		check(sheet.visible and sheet._title_lbl.text == "人物介绍", "open biography")
		check(sheet._body.get_child(0).text.begins_with(fighter.name), "selected fighter")
		check(sheet._body.get_child(-1).text == fighter.story.back(), "complete story")
		check(sheet._body.size.x <= sheet._scroll.size.x, "biography fits horizontally")
		check(lobby._options.get_global_rect().end.x <= lobby.size.x, "gallery controls fit")
		await back()
		check(lobby.visible and not sheet.visible, "return to selected fighter")
		var seen := {}
		for i in lobby.PERFORMANCES.size():
			lobby._options.get_child(3).pressed.emit()
			seen[lobby._action_badge_lbl.text] = true
			if lobby._action_badge_lbl.text == "全押":
				check(CinemaCast.active.begins_with("C03"), "all-in preview")
		check(seen.has("全押") and seen.size() == 11, "complete performance rotation")
	main._lobby.back_to_home_requested.emit()
	CinemaCast.cancel()
	var art = main._home._sky
	var previous: String = art.art_key
	for section in [0, 2, 3, 4, 0]:
		nav.get_child(1).pressed.emit()
		if section == 0:
			main._lobby.back_to_home_requested.emit()
		else:
			nav.get_child(section).pressed.emit()
			check(art.art_key == previous and CinemaCast.active.is_empty(), "no hidden intro")
			if section == 4:
				nav.get_child(0).pressed.emit()
			else:
				sheet.go_back()
		check(main._home.visible and not sheet.visible, "return to hall")
		check(art.art_key in ["P01", "P01B"] and art.art_key != previous, "fresh hall portrait")
		check(CinemaCast.active == art.art_key and CinemaCast.actor == AppSettings.character_id, "matching intro")
		previous = art.art_key
	nav.get_child(4).pressed.emit()
	sheet.go_back()
	check(art.art_key != previous and CinemaCast.active == art.art_key, "account preserves rotation")
	AppSettings.high_fx_quality = false
	previous = art.art_key
	nav.get_child(1).pressed.emit()
	main._lobby.back_to_home_requested.emit()
	check(art.art_key != previous and CinemaCast.active.is_empty(), "still rotation with motion off")
	AppSettings.high_fx_quality = true
	nav.get_child(3).pressed.emit()
	check(sheet.page.heading.text == "刀乐榜", "leaderboard opens")
	check(sheet.page.index == HomeView.Art.LEADERBOARD, "leaderboard banner")
	var retry := sheet.page.body.get_child(-1) as Button
	check(retry.accessibility_name == "重试", "offline retry")
	retry.pressed.emit()
	check(sheet.page.body.get_child(-1) != retry, "retry reloads leaderboard")
	var board := sheet.open_page("刀乐榜", HomeView.Art.LEADERBOARD)
	var requests := []
	main._home.AccountPages.leaderboard(board, {
		"myRank": 1, "myChips": 12345, "hasMore": true,
		"entries": [{"rank": 1, "chips": 12345, "accountId": "42", "playerName": "测试", "avatarId": 0, "isMe": true}]
	}, 0, func(index): requests.append(index), main._home.Panels.player.bind(sheet))
	var controls := board.footer.get_child(0)
	check(controls.get_child(0).disabled, "first page")
	controls.get_child(1).pressed.emit()
	controls.get_child(2).pressed.emit()
	check(requests == [0, 1], "refresh and next page")
	var player_button := board.body.get_child(-2) as Button
	var row := player_button.get_child(0)
	var wallet := board.body.get_child(0).get_child(1).get_child(1)
	var daole := HomeView.Style.icon("daole")
	check(wallet.get_child(0).texture == daole and wallet.get_child(1).text == "12,345", "summary balance")
	check(row.get_child(3).texture == daole and row.get_child(4).text == "12,345", "ranked balance")
	player_button.pressed.emit()
	check(sheet._sheet_panel.visible and sheet._title_lbl.text == "玩家主页", "open public player")
	await back()
	check(sheet.page == board and not sheet._sheet_panel.visible, "keep ranking on back")
	await back()
	check(not sheet.visible and main._home.visible, "leaderboard returns home")
	main._lobby.open_create_room_sheet()
	check(not nav.is_visible_in_tree(), "hide navigation in room form")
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
	for icon in main._home.find_children("*","Button",true,false):
		check(icon.accessibility_name != "设置","no settings on hall")
	main._home._open_account()
	await get_tree().process_frame
	var settings := sheet.page.header.get_node("Settings") as Button
	check(settings.is_visible_in_tree() and settings.size.y>=44,"settings accessible even offline")
	check(not settings.get_global_rect().intersects(sheet.page.back.get_global_rect()),"settings separate from back")
	settings.pressed.emit()
	check(sheet.page.heading.text=="设置","open from account")
	var tabs := sheet.page.scroll.get_parent().get_node("Categories")
	tabs.get_child(1).pressed.emit()
	var choices := sheet.page.body.find_children("*","Button",true,false)
	check(choices.size()==2 and AppSettings.hall_intro and AppSettings.hall_weather,"hall defaults")
	for choice in choices: choice.button_pressed = false
	AppSettings.load_settings()
	check(not AppSettings.hall_intro and not AppSettings.hall_weather and AppSettings.high_fx_quality,"hall toggles persist independently")
	sheet.page.scroll.get_parent().get_node("Categories").get_child(2).pressed.emit()
	check(sheet.page.footer.get_child_count()==1,"global exit")
	sheet.page.scroll.get_parent().get_node("Categories").get_child(0).pressed.emit()
	check(sheet.page.body.has_node("TablePreferences"),"game defaults")
	main._home.SettingsPages.rules(sheet, main._home._open_settings)
	await back()
	check(sheet.page != null and sheet.page.heading.text == "设置", "rules return to settings")
	await back()
	check(sheet.page.nav_index==4 and sheet.page.header.has_node("Settings"),"settings return to account")
	await back()
	check(not sheet.visible and main._home.visible, "account returns home")
	main._show_lobby()
	main._lobby._open_avatar_sheet()
	var editor := sheet.page.body
	var field := editor.find_children("*","LineEdit",true,false)[0] as LineEdit
	var submit := sheet.page.footer.get_child(0) as Button
	for invalid in ["", "A", "🀄", "龙王1", " ", "天地玄黄宇"]:
		field.text = invalid
		field.text_changed.emit(invalid)
		check(submit.disabled, "reject invalid avatar")
	check(AvatarBadge.normalize(0x159f8d) == "A12龍", "legacy ID")
	for value in ["龙","龙王","龙王爷","龙腾四海"]:
		field.text = value
		field.text_changed.emit(value)
		check(not submit.disabled and editor.get_child(0).avatar_id == "A00"+value, "preview "+value)
	var grids := editor.find_children("*","GridContainer",true,false)
	check(grids[0].get_child_count() == 4 and grids[1].get_child_count() == 6, "style cards")
	for grid in grids:
		var option := grid.get_child(-1) as Button
		option.button_pressed = true
		option.pressed.emit()
	check(grids[0].get_child(1).get_child(0).avatar_id == "A15龙腾四海", "font preview uses selected effect")
	check(grids[1].get_child(0).get_child(0).avatar_id == "A30龙腾四海", "effect preview uses selected font")
	submit.pressed.emit()
	await get_tree().create_timer(.25).timeout
	check(main._lobby._selected_avatar == "A35龙腾四海", "custom badge protocol")
	NetworkClient.account.merge({"playerName":main._lobby._effective_name(),"characterId":main._lobby._selected_char,"avatarId":0},true)
	check(not await main._lobby._save_changes(), "editing a legacy avatar requires a save while offline")
	main._lobby._open_avatar_sheet()
	check(sheet.page.body.get_child(0).avatar_id == "A35龙腾四海", "restore custom preview")
	field = sheet.page.body.get_child(1)
	field.text = "龍"
	field.text_changed.emit(field.text)
	check(sheet.page.body.get_child(0).avatar_id == "A15龍", "missing brush glyph selects bold")
	await back()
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
