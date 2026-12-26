extends RefCounted

const Style := preload("res://scripts/ui/Lounge.gd")
const Pace := preload("res://scripts/ui/PaceChoice.gd")
const Page := preload("res://scripts/ui/CinemaPage.gd")

static func password_field(hint: String) -> LineEdit:
	var field := LineEdit.new()
	Style.input(field)
	field.placeholder_text = hint
	field.accessibility_name = hint
	field.secret = true
	field.max_length = 32
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	field.custom_minimum_size.y = 48
	return field

static func create(page: Page, lobby: Control) -> void:
	var body := page.body
	page.prepare_form()
	body.add_theme_constant_override("separation",7)
	var pace := Pace.new(lobby._cfg_pace)
	body.add_child(pace)
	var password := password_field("房间密码（选填）")
	body.add_child(password)
	var privacy := Style.help_text("加密房间仍在列表中显示")
	privacy.visible = false
	password.text_changed.connect(func(value): privacy.visible = not value.strip_edges().is_empty())
	body.add_child(privacy)
	var hint := Style.help_text()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.footer.add_child(hint)
	var submit := Style.action("创建房间",Callable(),true)
	submit.pressed.connect(func():
		page.back.disabled = true
		page.scroll.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		submit.disabled = true
		submit.get_meta("caption").text = "正在创建…"
		await lobby._submit_create_room(password.text.strip_edges())
		if is_instance_valid(page):
			page.scroll.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED
			page.back.disabled = false
			submit.disabled = false
			submit.get_meta("caption").text = "创建房间")
	page.footer.add_child(submit)
	body.add_child(Style.label("牌桌规则",14,Style.GOLD))
	var refresh := func():
		hint.text = "练习桌 · 不扣刀乐" if lobby._cfg_bots else "真人桌 · 买入 %s 刀乐，离座返还余额" % Style.amount(lobby._cfg_chips)
	Style.form_options(body,"初始筹码",["1K","2K","5K","10K"],lobby.CHIPS_OPTS.find(lobby._cfg_chips),func(i):
		lobby._cfg_chips = lobby.CHIPS_OPTS[i]
		refresh.call())
	var blinds := Style.form_options(body,"盲注",lobby.BLIND_OPTS.map(func(v): return "%d/%d"%[v.sb,v.bb]),lobby._cfg_blind_idx,func(i): lobby._cfg_blind_idx = i)
	var fit_blinds := func():
		for b in blinds.get_children().slice(1):
			b.add_theme_font_size_override("font_size",13 if blinds.size.x < 310 else 15)
	blinds.resized.connect(fit_blinds)
	fit_blinds.call()
	Style.form_options(body,"前注",["无","5","10","20"],lobby.ANTE_OPTS.find(lobby._cfg_ante),func(i): lobby._cfg_ante = lobby.ANTE_OPTS[i])
	var seats := Style.form_options(body,"最大人数",["2人","6人","8人","9人"],lobby.SEAT_OPTS.find(lobby._cfg_seats),func(i): lobby._cfg_seats = lobby.SEAT_OPTS[i])
	body.add_child(Style.label("机器人数量",14,Style.GOLD))
	var bots := Style.form_options(body,"",["无","1","2","3","5","8"],lobby.BOT_OPTS.find(lobby._cfg_bots),func(i):
		lobby._cfg_bots = lobby.BOT_OPTS[i]
		refresh.call())
	seats.name = "Seats"
	bots.name = "BotCount"
	var limit := func():
		for i in lobby.BOT_OPTS.size():
			var b := bots.get_child(i) as Button
			b.disabled = lobby.BOT_OPTS[i] >= lobby._cfg_seats
		if lobby._cfg_bots >= lobby._cfg_seats:
			for i in range(lobby.BOT_OPTS.size()-1,-1,-1):
				if lobby.BOT_OPTS[i] < lobby._cfg_seats:
					lobby._cfg_bots = lobby.BOT_OPTS[i]
					bots.get_child(i).button_pressed = true
					break
		refresh.call()
	for i in lobby.SEAT_OPTS.size():
		seats.get_child(i+1).pressed.connect(limit)
	limit.call()
	var levels := Characters.BOT_LEVELS
	var ids := levels.map(func(v):return v.id)
	var level := Style.form_options(body,"对手难度",levels.map(func(v):return v.label),ids.find(lobby._cfg_bot_level),
		func(i): lobby._cfg_bot_level = ids[i])
	var title := Style.label("对手牌风",14,Style.GOLD)
	body.add_child(title)
	var styles := preload("res://scripts/ui/BotStyleChoice.gd").new(body,lobby._cfg_bot_style)
	styles.selected.connect(func(id): lobby._cfg_bot_style = id)
	var show_bots := func():
		level.visible = lobby._cfg_bots > 0
		title.visible = level.visible
		styles.visible = level.visible
		styles.refresh()
	for row in [bots,seats]:
		for button in row.get_children():
			if button is Button: button.pressed.connect(show_bots)
	show_bots.call()
	var advanced := Style.button("高级设置","swap",Callable(),16,Style.IVORY)
	advanced.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	advanced.alignment = HORIZONTAL_ALIGNMENT_LEFT
	body.add_child(advanced)
	var timer := Style.form_options(body,"思考时间",["不限","20秒","30秒","45秒","60秒"],lobby.TIMER_OPTS.find(lobby._cfg_timer),func(i): lobby._cfg_timer = lobby.TIMER_OPTS[i])
	var intervals: Array = lobby.INTERVAL_OPTS
	var interval := Style.form_options(body, "局间间隔", intervals.map(func(seconds): return "%d秒" % seconds),
		intervals.find(lobby._cfg_interval), func(i):
			lobby._interval_manual = true
			lobby._cfg_interval = intervals[i])
	pace.selected.connect(func(mode):
		lobby._cfg_pace = mode
		if not lobby._interval_manual:
			lobby._cfg_interval = 3 if mode == "fast" else 5
			interval.get_child(intervals.find(lobby._cfg_interval)+1).button_pressed = true)
	timer.hide()
	interval.hide()
	advanced.pressed.connect(func():
		timer.visible = not timer.visible
		advanced.text = "收起高级设置" if timer.visible else "高级设置"
		interval.visible = timer.visible
		if timer.visible:
			await page.get_tree().process_frame
			if is_instance_valid(page) and page.visible and interval.visible:
				var scroll := page.scroll
				var overflow := interval.get_global_rect().end.y - scroll.get_global_rect().end.y
				if overflow > 0:
					scroll.glide_to(scroll.scroll_vertical + ceili(overflow)))

static func join(page: Page, lobby: Control) -> void:
	var body := page.body
	var directory := VBoxContainer.new()
	body.add_child(directory)
	page.divider()
	page.note("选择上方牌桌，或输入 6 位房间号")
	var digits := HBoxContainer.new()
	digits.add_theme_constant_override("separation",10)
	body.add_child(digits)
	for i in 6:
		var digit := Style.label("",32)
		digit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		digit.custom_minimum_size.y = 68
		digit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var line := StyleBoxFlat.new()
		line.bg_color = Color.TRANSPARENT
		line.border_width_bottom = 2
		line.border_color = Style.GOLD if i == 0 else Style.LINE
		digit.add_theme_stylebox_override("normal",line)
		digits.add_child(digit)
	page.gap(16)
	var mode := page.note("",Style.GOLD,16)
	var detail := page.note("")
	page.gap(14)
	var state := {"code":"","revision":0,"busy":false,"pace":"","connection":-1,"quote":{}}
	var password := password_field("请输入房间密码")
	password.hide()
	body.add_child(password)
	var enter := Style.action("加入房间",Callable(),true)
	enter.disabled = true
	enter.modulate.a = .5
	body.add_child(enter)
	page.gap(10)
	var keys := GridContainer.new()
	keys.columns = 3
	keys.add_theme_constant_override("h_separation",8)
	keys.add_theme_constant_override("v_separation",8)
	body.add_child(keys)
	var update := func(code: String):
		if state.busy or code.length()>6:
			return
		password.clear()
		password.hide()
		state.pace = ""
		state.connection = NetworkClient.connection_id()
		state.code = code
		state.revision += 1
		var revision: int = state.revision
		for i in 6:
			var digit: Label = digits.get_child(i)
			var next := code[i] if i < code.length() else ""
			var line := digit.get_theme_stylebox("normal") as StyleBoxFlat
			line.border_color = Style.GOLD if i <= code.length() else Style.LINE
			if digit.text != next:
				digit.text = next
				if next:
					Style.Motion.reveal(digit,0)
		enter.disabled = true
		enter.modulate.a = .5
		mode.text = ""
		detail.text = ""
		if code.length() != 6:
			return
		mode.text = "正在读取牌桌…"
		var result := await NetworkClient.request("room:quote",{"roomCode":code})
		if not is_instance_valid(page) or not page.visible or revision != state.revision:
			return
		if not result.get("ok",false):
			mode.text = str(result.get("error","读取牌桌失败"))
			detail.text = "请核对房号，删除末位后可重新输入"
			return
		var data: Dictionary = result.data
		if data.get("roomCode") != state.code or state.connection != NetworkClient.connection_id():
			mode.text = "连接已变化，请重新确认"
			return
		state.quote = data
		state.pace = data.get("paceMode","normal")
		if state.pace not in Pace.MODES:
			mode.text = "请更新后加入此桌"
			return
		var cost := Style.amount(int(data.initialChips))
		mode.text = "%s · %s桌" % [Pace.title(state.pace),"练习" if data.practice else "真人"]
		detail.text = ("%s 筹码，不影响刀乐余额" if data.practice else "入座买入 %s 刀乐") % cost
		detail.text += " · 需密码" if data.get("hasPassword",false) else " · 无需密码"
		if code == AppSettings.last_room_code and not AppSettings.last_reconnect_token.is_empty():
			mode.text += " · 返回原桌"
			detail.text = "凭原席位返回 · 不重复买入"
		elif data.get("hasPassword",false):
			password.show()
		enter.disabled = false
		enter.modulate.a = 1
		page.scroll.ensure_control_visible.call_deferred(enter)
	var invalidate := func():
		if not is_instance_valid(page): return
		state.revision += 1
		state.pace = ""
		password.clear()
		password.hide()
		enter.disabled = true
		enter.modulate.a = .5
		mode.text = "连接已变化，请重新确认房间"
		detail.text = ""
	NetworkClient.socket_closing.connect(invalidate)
	NetworkClient.disconnected_from_server.connect(invalidate.unbind(1))
	page.tree_exiting.connect(func():
		NetworkClient.socket_closing.disconnect(invalidate)
		NetworkClient.disconnected_from_server.disconnect(invalidate.unbind(1)))
	_directory(directory, update)
	for key in ["1","2","3","4","5","6","7","8","9","","0","删除"]:
		if key == "":
			keys.add_child(Control.new())
			continue
		var b := Style.action("" if key == "删除" else key,func():
			update.call(state.code.left(-1) if key == "删除" else state.code+key)
		,false,"erase" if key == "删除" else "")
		b.accessibility_name = key
		b.custom_minimum_size.y = 58
		b.get_meta("caption").add_theme_font_size_override("font_size",23)
		keys.add_child(b)
	enter.pressed.connect(func():
		if state.busy or state.pace.is_empty() or state.connection != NetworkClient.connection_id(): return
		state.busy = true
		page.back.disabled = true
		enter.disabled = true
		enter.get_meta("caption").text = "正在加入…"
		await lobby._submit_join_room(state.code, password.text.strip_edges(),state.quote,state.connection)
		if is_instance_valid(page):
			state.busy = false
			page.back.disabled = false
			enter.disabled = state.pace.is_empty()
			enter.get_meta("caption").text = "加入房间")
	page.key_input.connect(func(event: InputEventKey):
		if password.has_focus():
			return
		if event.keycode == KEY_BACKSPACE:
			update.call(state.code.left(-1))
		elif event.is_command_or_control_pressed() and event.keycode == KEY_V:
			var code := DisplayServer.clipboard_get().strip_edges()
			if code.length() == 6 and code.is_valid_int() and code[0] not in ["+","-"]:
				update.call(code)
		elif event.unicode >= 48 and event.unicode <= 57:
			update.call(state.code+char(event.unicode)))

static func _directory(panel: VBoxContainer, select: Callable) -> void:
	const LIMIT := 4
	var header := HBoxContainer.new()
	panel.add_child(header)
	var title := Style.label("当前房间",16,Style.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var previous := Style.button("上页","",Callable(),14)
	var next := Style.button("下页","",Callable(),14)
	var refresh := Style.button("刷新","",Callable(),14)
	for button in [previous,next,refresh]:
		header.add_child(button)
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	var state := {"rooms":[],"offset":0}
	var render := func(offset: int):
		for child in rows.get_children():
			rows.remove_child(child)
			child.queue_free()
		var rooms: Array = state.rooms
		state.offset = offset
		title.text = "当前房间 · %d" % rooms.size()
		previous.visible = rooms.size() > LIMIT
		next.visible = previous.visible
		previous.disabled = offset == 0
		next.disabled = offset + LIMIT >= rooms.size()
		if rooms.is_empty():
			rows.add_child(Style.label("暂无房间",14,Style.MUTED))
		for i in range(offset,mini(offset+LIMIT,rooms.size())):
			var room: Dictionary = rooms[i]
			var kind := "真人"
			if room.bots > 0:
				kind = "混合" if room.occupied - room.bots > 1 else "人机"
			elif room.practice:
				kind = "练习"
			var caption := "%s  %s · %s  %d/%d" % [room.roomCode,Pace.title(room.get("paceMode","normal")),kind,room.occupied,room.maxPlayers]
			if room.hasPassword:
				caption += "　加密"
			var row := Style.button(caption,"",select.bind(room.roomCode),15,Style.IVORY)
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			rows.add_child(row)
	previous.pressed.connect(func(): render.call(state.offset-LIMIT))
	next.pressed.connect(func(): render.call(state.offset+LIMIT))
	var reload := func():
		refresh.disabled = true
		title.text = "读取房间中…"
		var result := await NetworkClient.request("room:list")
		if not is_instance_valid(panel):
			return
		refresh.disabled = false
		if not result.get("ok",false):
			title.text = "列表加载失败"
			return
		state.rooms = result.data.rooms
		render.call(0)
	refresh.pressed.connect(reload)
	reload.call()
