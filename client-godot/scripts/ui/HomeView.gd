class_name HomeView
extends Control

signal exit_requested
signal entered_room(animate: bool)
signal open_characters_requested
signal open_create_room_requested
signal open_join_room_requested
signal open_server_config_requested
signal toast_requested(msg: String, is_error: bool)

const Panels := preload("res://scripts/ui/TablePanels.gd")
const Art := preload("res://scripts/ui/CinemaArt.gd")
const AccountPages := preload("res://scripts/ui/AccountPages.gd")
const SettingsPages := preload("res://scripts/ui/SettingsPages.gd")
const Navigation := preload("res://scripts/ui/BottomNavigation.gd")
const Style := preload("res://scripts/ui/Lounge.gd")

var before_create: Callable
var _pad := MarginContainer.new()
var _sheet: BottomSheet
var _sky := Art.new()
var _showcase := preload("res://scripts/ui/CinemaStage.gd").new(_sky)
var _practice_link: Button
var _profile_avatar := AvatarBadge.new(0, 42)
var _profile_name_lbl := Style.label("", 15)
var _profile_sub_lbl := Style.label("", 13, Style.MUTED)
var _balance := Style.label("", 17)
var _resume_btn: Button
var _quick_btn: Button
var _custom_btn: Button
var _join_btn: Button

var _hero_tag_lbl := Style.label("", 13, Style.GOLD)
var _hero_name_lbl := Style.label("", 41, Style.IVORY, UiTheme.font_brush())
var _joining := false
var _hero_dragging := false
var _hero_drag_moved := false
var _touch_origin := Vector2.ZERO


func bind_sheet(sheet: BottomSheet) -> void:
	_sheet = sheet


func apply_safe_insets(top: int, bottom: int, left: int, right: int) -> void:
	var side := UiTheme.centered_side_pad(get_viewport_rect().size.x, Style.EDGE, 520)
	_pad.add_theme_constant_override("margin_left", maxi(left+12, side))
	_pad.add_theme_constant_override("margin_right", maxi(right+12, side))
	_pad.add_theme_constant_override("margin_top", maxi(23, top+6))
	_pad.add_theme_constant_override("margin_bottom", Navigation.content_margin(bottom))


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_sky)
	_sky.add_child(preload("res://scripts/fx/HarbourWeather.gd").new())
	_pad.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_pad)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 13)
	_pad.add_child(page)
	_header(page)
	_stage(page)
	_actions(page)
	NetworkClient.connected_to_server.connect(_refresh_connection_ui)
	NetworkClient.disconnected_from_server.connect(func(_r: String): _refresh_connection_ui())
	GameState.room_left.connect(_refresh_connection_ui)


func _header(page: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	page.add_child(bar)
	var info := Style.button("", "", _open_account)
	info.accessibility_name = "个人信息"
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(info)
	var identity := HBoxContainer.new()
	identity.mouse_filter = MOUSE_FILTER_IGNORE
	identity.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	identity.add_theme_constant_override("separation", 10)
	info.add_child(identity)
	identity.add_child(_profile_avatar)
	var profile := VBoxContainer.new()
	profile.mouse_filter = MOUSE_FILTER_IGNORE
	profile.size_flags_horizontal = SIZE_EXPAND_FILL
	profile.alignment = BoxContainer.ALIGNMENT_CENTER
	profile.add_theme_constant_override("separation", 0)
	identity.add_child(profile)
	for item in [_profile_name_lbl, _profile_sub_lbl]:
		item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		profile.add_child(item)
	var wallet := HBoxContainer.new()
	wallet.add_theme_constant_override("separation", 8)
	wallet.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_child(wallet)
	var coin := TextureRect.new()
	coin.texture = Style.icon("daole")
	coin.custom_minimum_size.x = 23
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.modulate = Style.GOLD
	wallet.add_child(coin)
	_balance.accessibility_name = "刀乐余额"
	wallet.add_child(_balance)


func _stage(page: VBoxContainer) -> void:
	var stage := _showcase
	stage.gui_input.connect(_on_stage_input)
	page.add_child(stage)
	var brand := Control.new()
	brand.mouse_filter = MOUSE_FILTER_IGNORE
	brand.anchor_top = .155
	brand.rotation_degrees = -5
	stage.add_child(brand)
	for i in 2:
		var line := Style.label(["皇家","新葡京"][i],54,Style.IVORY,UiTheme.font_brush())
		line.position = Vector2(-4,54*i)
		line.add_theme_color_override("font_shadow_color",Color.BLACK)
		line.add_theme_constant_override("shadow_outline_size",4)
		brand.add_child(line)
	var seal := Style.label("德 扑",20,Style.IVORY,UiTheme.font_brush())
	seal.add_theme_stylebox_override("normal",UiTheme.make_panel(Color("#b32718"),Color.TRANSPARENT,3,0,6,3))
	seal.position = Vector2(0,122)
	brand.add_child(seal)
	stage.resized.connect(func(): brand.scale = Vector2.ONE * minf(1,stage.size.y/380))
	var nameplate := VBoxContainer.new()
	nameplate.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	nameplate.offset_top = -86
	nameplate.offset_left = 4
	nameplate.mouse_filter = MOUSE_FILTER_IGNORE
	nameplate.add_theme_constant_override("separation", 0)
	stage.add_child(nameplate)
	for l in [_hero_tag_lbl, _hero_name_lbl]:
		l.add_theme_color_override("font_shadow_color", Color("#10040a"))
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.add_theme_constant_override("shadow_outline_size", 4)
		nameplate.add_child(l)
	var swap := Style.button("换角色", "swap", open_characters_requested.emit, 16, Style.IVORY)
	swap.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	swap.offset_left = -83
	swap.offset_right = -2
	swap.offset_top = -60
	swap.offset_bottom = -16
	swap.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	swap.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stage.add_child(swap)


func _actions(page: VBoxContainer) -> void:
	_resume_btn = Style.action("返回牌桌", _on_resume_pressed, true)
	_resume_btn.hide()
	page.add_child(_resume_btn)
	_quick_btn = Style.action("快速开始 · 练习", _on_quick_play_pressed, true)
	page.add_child(_quick_btn)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	page.add_child(row)
	_custom_btn = Style.action("创建房间", open_create_room_requested.emit, false, "add")
	_join_btn = Style.action("加入房间", open_join_room_requested.emit, false, "enter")
	row.add_child(_custom_btn)
	row.add_child(_join_btn)

	_practice_link = Style.button("快速开始练习   ›","",_on_quick_play_pressed,14,Style.MUTED)
	page.add_child(_practice_link)
	var gap := Control.new()
	gap.custom_minimum_size.y = 1
	page.add_child(gap)


func _reset_stage() -> void:
	_hero_dragging = false
	_showcase.rest()


func _open_settings(tab := 0) -> void:
	SettingsPages.settings(_sheet,open_server_config_requested.emit,exit_requested.emit,_open_account,tab)


func on_entered_home(introduce := true) -> void:
	Style.Motion.reveal(_pad,-18)
	var fid := AppSettings.character_id
	var f := Characters.get_fighter(fid)
	_profile_avatar.set_avatar(AppSettings.avatar_id, 42.0)
	_profile_name_lbl.text = AppSettings.player_name
	_profile_sub_lbl.text = "ID  " + str(NetworkClient.account.get("accountId", ""))
	_balance.text = Style.amount(int(NetworkClient.account.get("globalChips", 0)))
	_hero_tag_lbl.text = str(f["title"])
	_hero_name_lbl.text = str(f["name"])
	_showcase.select(fid)
	if introduce and AppSettings.hall_intro: _showcase.introduce()
	_refresh_connection_ui()
	if NetworkClient.is_ws_connected():
		await _read_profile()


func _refresh_connection_ui() -> void:
	var online := NetworkClient.is_ws_connected()
	for b in [_quick_btn, _practice_link, _custom_btn, _join_btn]:
		b.disabled = not online or _joining
		b.modulate.a = 1.0 if online and not _joining else 0.55
	_profile_sub_lbl.text = "ID  " + str(NetworkClient.account.get("accountId","")) if online else "连接已断开"
	_profile_sub_lbl.add_theme_color_override("font_color",Style.MUTED if online else Color("#ff8078"))
	_resume_btn.disabled = _joining
	_resume_btn.visible = online and not AppSettings.last_room_code.is_empty() and not AppSettings.last_reconnect_token.is_empty()
	_quick_btn.visible = not _resume_btn.visible
	_practice_link.visible = _resume_btn.visible
	if _resume_btn.visible:
		_resume_btn.get_meta("caption").text = "返回牌桌   #" + AppSettings.last_room_code


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_hero_dragging = true
				_hero_drag_moved = false
				_touch_origin = mb.position
			else:
				if _hero_dragging and not _hero_drag_moved:
					_trigger_hero_taunt()
				_hero_dragging = false
	elif event is InputEventMouseMotion and _hero_dragging:
		var mm := event as InputEventMouseMotion
		if mm.position.distance_to(_touch_origin) > 10:
			_hero_drag_moved = true


func _trigger_hero_taunt() -> void:
	AudioManager.play_sfx("click")
	if CinemaCast.target == _showcase:
		CinemaCast.dismiss_preview()
		AudioManager.stop_all_voices()
	elif CinemaCast.has_actor(AppSettings.character_id):
		_showcase.introduce()
		return

func _on_quick_play_pressed() -> void:
	if not NetworkClient.is_ws_connected():
		toast_requested.emit("尚未连接到服务器", true)
		return
	if _joining:
		return
	var page := _sheet.open_page("快速开始", -1)
	var quick := preload("res://scripts/ui/QuickPlay.gd").new()
	quick.setup(page, AppSettings.session_owner, _start_quick_play)


func _start_quick_play(payload: Dictionary) -> void:
	if _joining:
		return
	_joining = true
	_refresh_connection_ui()
	if not await before_create.call(int(payload.characterId), payload.get("config",{}).get("paceMode","normal")):
		_joining = false
		_refresh_connection_ui()
		return
	var res := await NetworkClient.enter_room("room:create", payload)
	if not bool(res.get("ok", false)):
		_joining = false
		_refresh_connection_ui()
		toast_requested.emit(str(res.get("error", "快速开局失败")), true)
		return
	var start := await NetworkClient.request("room:start")
	_joining = false
	_refresh_connection_ui()
	if GameState.room_code != res.data.roomCode or GameState.my_player_id != res.data.playerId:
		return
	entered_room.emit(false)
	if not GameState.is_fast(): AudioManager.play_voice(Characters.DEALER_ID, "welcome", 1.0, true)
	if not start.get("ok", false):
		toast_requested.emit(str(start.get("error", "发牌失败，请在牌桌重试")), true)


func _on_resume_pressed() -> void:
	_joining = true
	_refresh_connection_ui()
	var res := await NetworkClient.enter_room("room:reconnect", {
		"roomCode": AppSettings.last_room_code,
		"reconnectToken": AppSettings.last_reconnect_token,
	})
	_joining = false
	_refresh_connection_ui()
	if not bool(res.get("ok", false)):
		if not NetworkClient.is_ws_connected() or res.get("error","") == "请求超时":
			toast_requested.emit("连接中断，请稍后重试",true)
			return
		if res.get("error","") not in ["房间不存在","房间号不存在或已关闭","重连凭证已失效","房间已关闭"]:
			toast_requested.emit(str(res.get("error","恢复失败")),true)
			return
		AppSettings.clear_session()
		_refresh_connection_ui()
		toast_requested.emit("原牌桌已关闭，请重新开桌", true)
		return
	entered_room.emit(true)


func _read_profile(inline_error: Label = null) -> Dictionary:
	var res := await NetworkClient.request("auth:me")
	if not res.get("ok", false):
		var reason := str(res.get("error", "读取账号失败"))
		if is_instance_valid(inline_error):
			inline_error.text = reason
		elif visible and not _sheet.visible:
			toast_requested.emit(reason, true)
		return {}
	if not visible or NetworkClient.account.is_empty():
		return {}
	NetworkClient.account["globalChips"] = res["data"]["globalChips"]
	_balance.text = Style.amount(int(res["data"]["globalChips"]))
	return res["data"]


func _return_to_hall() -> void:
	_sheet.close_sheet(true)
	on_entered_home()


func _open_leaderboard(index := 0) -> void:
	_reset_stage()
	var page := _sheet.open_page("刀乐榜", Art.LEADERBOARD, _return_to_hall, 3)
	var loading := page.note("加载中…")
	var result := await NetworkClient.request("auth:leaderboard", {"page": index})
	if not is_instance_valid(page) or _sheet.page != page:
		return
	if not result.get("ok", false):
		loading.text = str(result.get("error", "读取排行榜失败"))
		page.body.add_child(Style.action("重试", _open_leaderboard.bind(index)))
		return
	loading.queue_free()
	AccountPages.leaderboard(page, result.data, index, _open_leaderboard, Panels.player.bind(_sheet))


func _open_records() -> void:
	_profile_page(false)


func _open_account() -> void:
	_profile_page(true)


func _profile_page(account: bool) -> void:
	_reset_stage()
	var page := _sheet.open_page("我的账号" if account else "战绩", -1 if account else 2, _return_to_hall, 4 if account else 2)
	if account:
		page.art.account(AppSettings.character_id)
		# Available immediately, including while the account request is offline.
		var settings := Style.button("设置","gear",_open_settings,16,Style.IVORY)
		settings.name = "Settings"
		settings.accessibility_name = "设置"
		settings.add_theme_constant_override("icon_max_width",20)
		page.header.add_child(settings)
		settings.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT,Control.PRESET_MODE_MINSIZE)
	var loading := page.note("正在读取账号…")
	var info := await _read_profile(loading)
	if not is_instance_valid(page) or _sheet.page != page:
		return
	if info.is_empty():
		loading.text += "，请稍后重试。"
		page.body.add_child(Style.action("重试",_profile_page.bind(account)))
		if account:
			page.body.add_child(Style.action("退出本机登录", _confirm_logout))
		return
	loading.queue_free()
	if account:
		AccountPages.account(page, info, open_characters_requested.emit, _confirm_logout,
			Panels.player.bind(str(info.accountId), _sheet))
		page.body.add_child(Style.button("隐私政策与支持", "", func(): OS.shell_open("https://hjxpj.win/privacy/"), 15, Style.MUTED))
		page.body.add_child(Style.button("删除账号", "", _delete_page, 15, Style.MUTED))
	else:
		AccountPages.records(page,info)


func _confirm_logout() -> void:
	_sheet.confirm("退出登录？", "下次进入游戏需要重新登录。", "退出登录", _logout, "取消", _open_account)


func _logout() -> void:
	var result := await NetworkClient.logout()
	if not result.get("ok", false):
		toast_requested.emit(str(result.get("error", "退出失败")), true)

func _delete_page() -> void:
	var page := _sheet.open_page("删除账号", -1, _open_account)
	page.menu_spacing()
	page.note("请先在所有设备上退出牌桌。删除后无法恢复账号、刀乐余额、角色设置和战绩，所有设备将退出登录。备份按隐私政策轮换。")
	var field := LineEdit.new()
	Style.input(field)
	field.secret = true
	field.placeholder_text = "输入当前登录密码"
	field.max_length = 128
	page.body.add_child(field)
	page.body.add_child(Style.action("继续删除", func():
		if field.text.is_empty():
			field.grab_focus()
			return
		var password := field.text
		field.clear()
		_sheet.confirm("永久删除账号？", "此操作无法撤销。", "永久删除", _delete_account.bind(password), "取消", _open_account)
	))
	page.body.add_child(Style.button("取消", "", _open_account, 15, Style.MUTED))


func _delete_account(password: String) -> void:
	var result := await NetworkClient.delete_account(password)
	if result.get("ok", false):
		toast_requested.emit("账号已删除", false)
	else:
		toast_requested.emit(str(result.get("error", "删除失败，请稍后重试")), true)
