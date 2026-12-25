extends Control

signal server_requested
signal signed_in

const Style := preload("res://scripts/ui/Lounge.gd")

const AccountPages := preload("res://scripts/ui/AccountPages.gd")

var sheet: BottomSheet
var username := LineEdit.new()
var _avatar_id: Variant = 0
var _badge := AvatarBadge.new(0, 44)
var _avatar := Style.button("设置头像（可跳过）", "", _choose_avatar, 15, Style.GOLD)
var email := LineEdit.new()
var password := LineEdit.new()
var confirmation := LineEdit.new()
var recovery := LineEdit.new()
var issued := LineEdit.new()
var forgot: Button
var submit: Button
var server: Button
var message := Style.label("", 14, Style.MUTED)
var _tabs: Array[Button] = []
var _frame := preload("res://scripts/ui/KeyboardFrame.gd").new()
var _sky := preload("res://scripts/ui/CinemaArt.gd").new()
var _space := Control.new()
var _form := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _hero := Control.new()
var _brand := HBoxContainer.new()
var _title := Style.label("", 41, Style.IVORY, UiTheme.font_brush())
var _reset_back := Style.button("", "back", _toggle_reset, 16, Style.IVORY)
var _instructions := Style.label("使用注册时或上次重置后保存的一次性恢复码重置密码。", 14, Style.MUTED)
var _code_title := Style.label("一次性恢复码", 14, Style.GOLD)
var _copy: Button
var _bottom := 0
var _top := 0
var _register := false
var _reset := false

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var base := ColorRect.new()
	base.color = _sky.BASE
	base.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(base)
	add_child(_sky)
	_frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_frame)
	var column := VBoxContainer.new()
	_frame.add_child(column)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_frame.scroll = _scroll
	_scroll.follow_focus = true
	column.add_child(_scroll)
	_form.add_theme_constant_override("separation", 13)
	_form.size_flags_horizontal = SIZE_EXPAND_FILL
	_form.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.add_child(_form)
	_scroll.get_v_scroll_bar().value_changed.connect(func(y: float): _sky.position.y = -y)
	_form.add_child(_hero)
	_hero.add_child(_brand)
	_brand.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_brand.offset_top = -76
	_brand.alignment = BoxContainer.ALIGNMENT_CENTER
	_brand.add_theme_constant_override("separation", 10)
	_brand.add_child(Style.label("皇家新葡京", 41, Style.IVORY, UiTheme.font_brush()))
	var seal := Style.label("德 扑", 20, Style.IVORY, UiTheme.font_brush())
	seal.add_theme_stylebox_override("normal", UiTheme.make_panel(Color("#b32718"), Color.TRANSPARENT,3,0,6,3))
	_brand.add_child(seal)
	_hero.add_child(_title)
	_title.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_title.offset_top = -82
	_hero.add_child(_reset_back)
	_reset_back.position.x = -12
	_reset_back.accessibility_name = "返回登录"
	_instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_instructions.custom_minimum_size.y = 56
	_form.add_child(_instructions)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 0)
	_form.add_child(tabs)
	for title in ["登录", "注册"]:
		var tab := Style.button(title, "", _switch_tab.bind(title == "注册"), 19)
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 54
		_tabs.append(tab)
		tabs.add_child(tab)

	email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	_avatar.custom_minimum_size.y = 48
	_avatar.add_child(_badge)
	_badge.position = Vector2(0, 2)
	_form.add_child(_avatar)
	username.max_length = 16
	_add_field(username, "用户名（必填，之后可修改）")
	username.text_submitted.connect(func(_t: String): email.grab_focus())
	_add_field(email, "电子邮箱")
	_add_field(recovery, "一次性恢复码")
	_add_field(password, "密码")
	_add_field(confirmation, "确认密码")
	email.text_submitted.connect(func(_t: String):
		if _reset:
			recovery.grab_focus()
		else:
			password.grab_focus()
	)
	recovery.text_submitted.connect(func(_t: String): password.grab_focus())
	password.text_submitted.connect(func(_t: String):
		if _register or _reset:
			confirmation.grab_focus()
		else:
			_submit()
	)
	confirmation.text_submitted.connect(func(_t: String): _submit())
	_code_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_title.custom_minimum_size.y = 76
	_form.add_child(_code_title)
	issued.editable = false
	issued.alignment = HORIZONTAL_ALIGNMENT_CENTER
	issued.add_theme_font_size_override("font_size", 22)
	issued.add_theme_color_override("font_uneditable_color", Style.IVORY)
	issued.add_theme_stylebox_override("read_only", StyleBoxEmpty.new())
	issued.custom_minimum_size.y = 54
	_form.add_child(issued)
	forgot = Style.button("忘记密码？", "", _toggle_reset, 15)
	_form.add_child(forgot)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_form.add_child(message)
	_copy = Style.action("复制恢复码", _copy_code)
	_form.add_child(_copy)
	_space.size_flags_vertical = SIZE_EXPAND_FILL
	_form.add_child(_space)
	submit = Style.action("登录", _submit, true)
	_form.add_child(submit)
	server = Style.button("", "swap", server_requested.emit, 14, Style.MUTED)
	server.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	server.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(server)
	column.add_child(Style.button("隐私政策与支持", "", func(): OS.shell_open("https://hjxpj.win/privacy/"), 14, Style.MUTED))
	var waiting := VBoxContainer.new()
	waiting.size_flags_vertical = SIZE_EXPAND_FILL
	waiting.alignment = BoxContainer.ALIGNMENT_CENTER
	waiting.add_theme_constant_override("separation", 20)
	waiting.hide()
	column.add_child(waiting)
	var brand := Style.label("皇家新葡京", 41, Style.IVORY, UiTheme.font_brush())
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	waiting.add_child(brand)
	var progress := Style.label("正在恢复登录…", 16, Style.GOLD)
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	waiting.add_child(progress)
	waiting.add_child(Style.action("切换账号", NetworkClient.cancel_login_restore))
	NetworkClient.restoring_login.connect(func(active: bool):
		_scroll.visible = not active
		server.visible = not active
		waiting.visible = active
		progress.text = "正在恢复登录…"
	)
	NetworkClient.disconnected_from_server.connect(func(_reason: String):
		progress.text = "暂时无法连接，正在重试…"
	)
	NetworkClient.connected_to_server.connect(_status)
	NetworkClient.disconnected_from_server.connect(func(_reason: String): _status())
	_mode(false)
	_status()


func apply_safe_insets(top: int, bottom: int, left: int, right: int) -> void:
	_top = maxi(22, top + 6)
	_bottom = maxi(32, bottom + 8)
	var side := UiTheme.centered_side_pad(get_viewport_rect().size.x, Style.EDGE, 520)
	_frame.add_theme_constant_override("margin_left", maxi(left+12, side))
	_frame.add_theme_constant_override("margin_right", maxi(right+12, side))
	_frame.add_theme_constant_override("margin_top", _top)
	_frame.add_theme_constant_override("margin_bottom", _bottom)
	_layout()


func _choose_avatar() -> void:
	var page := sheet.open_page("合成头像", 3)
	AccountPages.avatars(page, _avatar_id, func(id: Variant):
		_set_avatar(id)
		sheet.close_sheet(true))


func _set_avatar(id: Variant) -> void:
	_avatar_id = id
	_badge.set_avatar(id, 44)
	_avatar.text = "设置头像（可跳过）" if is_same(id, 0) else "更换头像"


func _layout() -> void:
	if _reset:
		_hero.custom_minimum_size.y = 178
		_sky.banner(3, _top+218)
	else:
		var height := clampf(size.y-_bottom-474, 325, 426)
		if _register:
			height = clampf(size.y - _bottom - 590, _top + 96, 300)
		_hero.custom_minimum_size.y = height-_top-9
		_sky.skyline(height)


func _add_field(field: LineEdit, hint: String) -> void:
	field.placeholder_text = hint
	field.custom_minimum_size.y = 55
	Style.input(field)
	field.add_theme_color_override("font_placeholder_color", Style.MUTED)
	field.add_theme_color_override("caret_color", Style.GOLD)
	_form.add_child(field)
	if field != email and field != username:
		for state in ["normal", "focus"]:
			field.get_theme_stylebox(state).content_margin_right = 50
		field.secret = true
		field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
		var eye := Style.button("", "hidden", _reveal.bind(field), 15, Style.MUTED)
		eye.name = "Reveal"
		eye.accessibility_name = "显示或隐藏内容"
		eye.focus_mode = FOCUS_NONE
		eye.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
		eye.offset_right = -4
		eye.offset_left = -48
		eye.offset_top = -22
		eye.offset_bottom = 22
		field.add_child(eye)


func _reveal(field: LineEdit) -> void:
	field.secret = not field.secret
	field.get_node("Reveal").icon = Style.icon("hidden" if field.secret else "eye")


func _status() -> void:
	var online := NetworkClient.is_ws_connected()
	var state := "已连接" if online else "未连接"
	server.add_theme_color_override("font_color",Style.GOLD if online else Style.MUTED)
	var title := "公测服务器" if AppSettings.server_url == AppSettings.PUBLIC_SERVER else "调试服务器"
	server.text = "%s　● %s" % [title, state]
	server.tooltip_text = AppSettings.server_url


func _copy_code() -> void:
	DisplayServer.clipboard_set(issued.text)
	_copy.get_meta("caption").text = "已复制，请妥善保管"


func go_back() -> bool:
	if submit.disabled:
		return true
	if issued.visible:
		_message("请先保存恢复码，再点击下方按钮返回登录。")
		return true
	if _register or _reset:
		_mode(false)
		return true
	return false


func _toggle_reset() -> void:
	if not submit.disabled and not issued.visible:
		_mode(false, not _reset)


func _switch_tab(register: bool) -> void:
	if not issued.visible and register != _register:
		_mode(register)


func _mode(register: bool, reset := false, code := "") -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit and is_ancestor_of(focused):
		focused.release_focus()
	_reset = reset and code.is_empty()
	_register = register and code.is_empty()
	var success := not code.is_empty()
	_scroll.scroll_vertical = 0
	issued.text = code
	for item in [issued, _copy, _code_title, _space]:
		item.visible = success
	_copy.get_meta("caption").text = "复制恢复码"
	username.visible = _register
	_avatar.visible = _register
	if success or _reset:
		username.clear()
		_set_avatar(0)
	email.visible = not success
	password.visible = not success
	recovery.visible = _reset
	confirmation.visible = _register or _reset
	forgot.visible = not _register and not success
	forgot.text = "返回登录" if _reset else "忘记密码？"
	forgot.alignment = HORIZONTAL_ALIGNMENT_CENTER if _reset else HORIZONTAL_ALIGNMENT_RIGHT
	_brand.visible = not _reset and not success
	_title.visible = not _brand.visible
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if success else HORIZONTAL_ALIGNMENT_LEFT
	_title.text = ("密码已重置" if reset else "注册成功") if success else "重置密码"
	_instructions.visible = _reset
	_reset_back.visible = _reset
	_tabs[0].get_parent().visible = _brand.visible
	server.visible = not success and not _reset
	_form.move_child(forgot, -1 if _reset else confirmation.get_index()+1)
	for i in range(2):
		var active := i == int(register)
		var underline := StyleBoxFlat.new()
		underline.bg_color = Color.TRANSPARENT
		underline.border_width_bottom = 2 if active else 1
		underline.border_color = Style.GOLD if active else Style.LINE
		for state in ["normal", "hover", "pressed", "focus"]:
			_tabs[i].add_theme_stylebox_override(state, underline)
		_tabs[i].add_theme_color_override("font_color", Style.GOLD if active else Style.MUTED)
	password.placeholder_text = "设置密码（6 至 128 个字符）" if register or reset else "登录密码"
	for field in [password, confirmation, recovery]:
		field.clear()
		if not field.secret:
			_reveal(field)
	_message("赠 10,000 刀乐，不可提现或兑换" if _register else "")
	var text := "创建账号" if _register else "登录"
	if _reset:
		password.placeholder_text = "新密码（6 至 128 个字符）"
		confirmation.placeholder_text = "确认新密码"
		text = "重置密码"
	else:
		confirmation.placeholder_text = "确认密码"
	if success:
		_message(("密码已重置，旧码已失效。" if reset else "") + "恢复码仅显示一次，请妥善保存。\n忘记密码时，你需要用它来找回账号。")
		text = "已保存，前往登录"
	submit.get_meta("caption").text = text
	submit.accessibility_name = text
	_layout()


func _message(text: String) -> void:
	message.text = text
	message.visible = not text.is_empty()


func _submit() -> void:
	if submit.disabled or not _scroll.visible:
		return
	if issued.visible:
		_mode(false)
		password.grab_focus()
		return
	var register := _register
	var reset := _reset
	if register and username.text.strip_edges().is_empty():
		_message("请输入用户名")
		username.grab_focus()
		return
	if email.text.strip_edges().is_empty() or password.text.is_empty():
		_message("请输入邮箱和密码")
		return
	if (register or reset) and password.text != confirmation.text:
		_message("两次输入的密码不一致")
		return
	var data := {"email": email.text.strip_edges(), "password": password.text}
	if register:
		data["playerName"] = username.text.strip_edges()
		data["avatarId"] = _avatar_id
	if reset:
		data["recoveryCode"] = recovery.text.strip_edges()
	if register or reset:
		data["confirmPassword"] = confirmation.text
	for button in [submit, _avatar, _tabs[0], _tabs[1], server, forgot, _reset_back]:
		button.disabled = true
	_message("请稍候…")
	var result := await NetworkClient.request("auth:reset" if reset else ("auth:register" if register else "auth:login"), data)
	for button in [submit, _avatar, _tabs[0], _tabs[1], server, forgot, _reset_back]:
		button.disabled = false
	if not result.get("ok", false):
		_message(str(result.get("error", "操作失败")))
		return
	_mode(false)
	if register or reset:
		var code := str(result.get("data", {}).get("recoveryCode", ""))
		if code.is_empty():
			_message("操作成功，请登录。当前服务器未提供恢复码。")
			return
		_mode(register, reset, code)
	else:
		username.clear()
		_set_avatar(0)
		email.clear()
		NetworkClient.set_account(result["data"])
		signed_in.emit()
