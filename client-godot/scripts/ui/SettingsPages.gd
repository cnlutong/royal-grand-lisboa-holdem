extends RefCounted

const Defaults := preload("res://scripts/ui/TablePreferences.gd")
const Style := preload("res://scripts/ui/Lounge.gd")
const Page := preload("res://scripts/ui/CinemaPage.gd")

static func _watch_status(label: Label) -> void:
	# A manual disconnect or endpoint switch need not emit a socket-closed signal.
	# Scope the observer to this page so replacing it cannot leave listeners behind.
	var refresh := func():
		var online := NetworkClient.is_ws_connected()
		var status := "● 已连接" if online else "● 未连接"
		if label.text != status:
			label.text = status
			label.add_theme_color_override("font_color",Style.GOLD if online else Style.MUTED)
	var timer := Timer.new()
	timer.wait_time = .2
	timer.timeout.connect(refresh)
	label.add_child(timer)
	timer.start()
	refresh.call()


static func settings(sheet: BottomSheet, open_server: Callable, exit_game: Callable, return_to := Callable(), tab := 0) -> void:
	var origin := Rect2()
	if sheet.page and sheet.page.category_strip:
		var previous = sheet.page.category_strip.get_meta(Style.Slide.KEY)
		origin = previous.rect
	var page := sheet.open_page("设置",3,return_to)
	var back := settings.bind(sheet,open_server,exit_game,return_to,tab)
	page.menu_spacing()
	page.compact_form = true
	var tabs := HBoxContainer.new()
	tabs.name = "Categories"
	tabs.add_theme_constant_override("separation",0)
	var titles := ["游戏设置","大厅设置","全局设置"]
	for i in titles.size():
		var active := i == tab
		var change := settings.bind(sheet,open_server,exit_game,return_to,i)
		var button := Style.button(titles[i],"",change if not active else Callable(),16,Style.GOLD if active else Style.MUTED)
		button.accessibility_name = titles[i] + ("，已选择" if active else "")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
	var track := UiTheme.make_panel(Color("#101a17"),Style.LINE,0,0,0,0)
	track.border_width_bottom = 1
	tabs.draw.connect(func(): tabs.draw_style_box(track,Rect2(Vector2.ZERO,tabs.size)))
	var bar := UiTheme.make_panel(Color("#25231b"),Style.GOLD,0,0,0,0)
	bar.border_width_bottom = 2
	Style.Slide.new(tabs,bar,tabs.get_child(tab),origin)
	page.add_categories(tabs)
	match tab:
		0: _game(page,sheet,back)
		1: _hall(page)
		2: _global(page,open_server,exit_game)
	page.gap(18)


static func _game(page: Page, sheet: BottomSheet, back: Callable) -> void:
	page.body.add_child(Defaults.new())
	page.divider()
	page.section("操作提醒")
	var vibration := Style.switch_row(page.body,"游戏触感",AppSettings.haptics_enabled)
	var hurry := Style.switch_row(page.body,"最后 5 秒轻震",AppSettings.hurry_haptics_enabled)
	hurry.visible = vibration.button_pressed
	vibration.toggled.connect(func(on):
		AppSettings.haptics_enabled = on
		hurry.visible = on
		AppSettings.save_settings())
	hurry.toggled.connect(func(on):
		AppSettings.hurry_haptics_enabled = on
		AppSettings.save_settings())
	page.divider()
	page.section("牌桌与规则")
	page.line("牌桌风格",TableThemes.get_current().name,Style.MUTED,themes.bind(sheet,back))
	var deck := "%s · %s" % [AppSettings.CARD_BACKS[AppSettings.card_back].name,
		AppSettings.CARD_FACES[AppSettings.card_face].name]
	page.line("扑克牌样式",deck,Style.MUTED,cards.bind(sheet,back))
	page.line("牌型规则","",Style.MUTED,rules.bind(sheet,back))


static func _hall(page: Page) -> void:
	page.art.harbour_footer = true
	page.art.queue_redraw()
	page.gap(12)
	Style.switch_row(page.body,"自动播放角色介绍",AppSettings.hall_intro).toggled.connect(func(on):
		AppSettings.hall_intro = on
		AppSettings.save_settings())
	page.divider()
	Style.switch_row(page.body,"雨景与闪电",AppSettings.hall_weather).toggled.connect(func(on):
		AppSettings.hall_weather = on
		AppSettings.save_settings())
	if not AppSettings.high_fx_quality:
		page.body.add_child(Style.help_text("需在全局设置中开启「角色演出」"))
		page.gap(10)
	page.divider()


static func _global(page: Page, open_server: Callable, exit_game: Callable) -> void:
	page.section("声音")
	Style.switch_row(page.body,"游戏声音",not AppSettings.muted).toggled.connect(func(on): AudioManager.set_muted(not on))
	Style.switch_row(page.body,"游戏语音",AppSettings.voice_enabled).toggled.connect(AudioManager.set_voice_enabled)
	voice_sliders(page.body)
	page.divider()
	page.section("画面")
	page.body.add_child(preload("res://scripts/ui/FrameRateOptions.gd").new())
	Style.switch_row(page.body,"角色演出",AppSettings.high_fx_quality).toggled.connect(func(on):
		if on != AppSettings.high_fx_quality: CinemaCast.toggle_motion())
	page.divider()
	page.section("连接")
	_watch_status(page.line(_server_title(),"",Style.GOLD,open_server))
	page.gap(22)
	page.footer.reparent(page.body,false)
	page.footer.add_child(Style.action("退出游戏", exit_game))


static func voice_sliders(parent: VBoxContainer) -> void:
	for dealer in [true, false]:
		var title := "荷官音量" if dealer else "角色音量"
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		parent.add_child(row)
		row.add_child(Style.label(title, 16))
		var slider := HSlider.new()
		slider.accessibility_name = title
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.custom_minimum_size.y = 44
		slider.scrollable = false
		slider.value = AudioManager.voice_volume(dealer)
		row.add_child(slider)
		var value := Style.label("%d%%" % slider.value, 15, Style.GOLD)
		value.custom_minimum_size.x = 48
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		var state := {"dragging": false}
		slider.drag_started.connect(func(): state.dragging = true)
		slider.value_changed.connect(func(percent: float):
			value.text = "%d%%" % percent
			AudioManager.set_voice_volume(dealer, int(percent))
			if not state.dragging:
				AppSettings.save_settings())
		slider.drag_ended.connect(func(changed: bool):
			state.dragging = false
			if changed:
				AppSettings.save_settings())


static func _server_title() -> String:
	return "公测服务器" if AppSettings.server_url == AppSettings.PUBLIC_SERVER else "调试服务器"


static func _connect(sheet: BottomSheet, url: String, custom: bool) -> void:
	if url.strip_edges().is_empty():
		return
	AppSettings.server_selected = custom
	NetworkClient.connect_to(url.strip_edges())
	sheet.close_sheet(true)


static func server(sheet: BottomSheet, return_to: Callable) -> void:
	var page := sheet.open_page(_server_title(),3,return_to)
	page.menu_spacing()
	page.section("当前连接")
	var address := AppSettings.server_url.trim_prefix("ws://").trim_prefix("wss://").trim_suffix("/ws")
	page.line("服务器地址",address)
	_watch_status(page.line("连接状态"))
	page.footer.add_child(Style.action("返回",page.back.pressed.emit))
	if not OS.is_debug_build():
		return
	page.scroll.follow_focus = true
	var more := Style.button("调试连接与局域网","swap",Callable(),15,Style.MUTED)
	more.alignment = HORIZONTAL_ALIGNMENT_LEFT
	more.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	more.custom_minimum_size.y = 60
	page.body.add_child(more)
	var tools := VBoxContainer.new()
	tools.add_theme_constant_override("separation",10)
	page.body.add_child(tools)
	tools.hide()
	more.pressed.connect(func(): tools.visible = not tools.visible)
	tools.add_child(Style.action("连接公测服务器",_connect.bind(sheet,AppSettings.PUBLIC_SERVER,false)))
	var edit := LineEdit.new()
	Style.input(edit)
	edit.text = AppSettings.server_url
	edit.placeholder_text = "ws://192.168.x.x:3000/ws"
	edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	tools.add_child(edit)
	var connect_btn := Style.action("连接服务器",func(): _connect(sheet,edit.text,true),true)
	tools.add_child(connect_btn)
	edit.text_changed.connect(func(value: String): connect_btn.disabled = value.strip_edges().is_empty())
	edit.text_submitted.connect(func(value: String): _connect(sheet,value,true))
	var lan := VBoxContainer.new()
	tools.add_child(lan)
	var refresh := func():
		for child in lan.get_children():
			child.queue_free()
		if not NetworkClient.discovered_lan_servers.is_empty():
			lan.add_child(Style.label("同一 Wi-Fi 下的局域网牌桌",14,Style.GOLD))
		for item in NetworkClient.discovered_lan_servers.values():
			lan.add_child(Style.button("%s (%s)" % [item.name,item.ip],"",_connect.bind(sheet,str(item.url),true),14))
	refresh.call()
	var discovered := refresh.unbind(1)
	NetworkClient.lan_server_discovered.connect(discovered)
	lan.tree_exiting.connect(func(): NetworkClient.lan_server_discovered.disconnect(discovered))


class TablePreview extends Control:
	var palette: Dictionary

	func _init(data: Dictionary) -> void:
		palette = data
		custom_minimum_size = Vector2(154,80)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_set_transform(size*.5,0,Vector2(1,.51))
		draw_circle(Vector2.ZERO,76,palette.rail_outer,true,-1,true)
		draw_arc(Vector2.ZERO,73,0,TAU,92,Color("#99775a"),4.0,true)
		draw_arc(Vector2.ZERO,71,0,TAU,92,Color(palette.trim_gold,.48),1.6,true)
		draw_circle(Vector2.ZERO,71,palette.rail_inner,true,-1,true)
		for i in 28:
			var tone: Color = palette.felt_edge.lerp(palette.felt_center,i/28.0)
			draw_circle(Vector2.ZERO,68-i,tone,true,-1,true)
		draw_arc(Vector2.ZERO,54,0,TAU,92,Color(palette.trim_gold,.48),1.3,true)


static func themes(sheet: BottomSheet, back: Callable) -> void:
	var page := sheet.open_page("牌桌风格",0,back)
	var group := ButtonGroup.new()
	for id in TableThemes.ORDER:
		var data := TableThemes.get_theme(id)
		var b := Style.button("","",Callable())
		b.custom_minimum_size.y = 98
		b.toggle_mode = true
		b.button_group = group
		b.set_meta("theme_id",id)
		b.accessibility_name = data.name
		b.tooltip_text = data.tag+" · "+data.desc
		for state in ["normal","hover","pressed","hover_pressed"]:
			var border := Style.GOLD if state.contains("pressed") else Style.LINE
			b.add_theme_stylebox_override(state,UiTheme.make_panel(Color("#0c1512"),border,8,1,0,0))
		page.body.add_child(b)
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 12
		row.offset_right = -14
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)
		row.add_child(TablePreview.new(data))
		var title := Style.label(data.name,16)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		var mark := Style.label("○",20,Style.MUTED)
		row.add_child(mark)
		b.toggled.connect(func(on: bool):
			mark.text = "✓" if on else "○"
			mark.add_theme_color_override("font_color",Style.GOLD if on else Style.MUTED))
		b.button_pressed = id == AppSettings.table_theme
	page.footer.add_child(Style.action("保存风格",func():
		AppSettings.set_table_theme(group.get_pressed_button().get_meta("theme_id"))
		back.call()
	,true))


const HANDS := [
	["皇家同花顺","A K Q J 10","♠♠♠♠♠","同花色的 A、K、Q、J、10"],
	["同花顺","9 8 7 6 5","♥♥♥♥♥","连续五张同花色"],
	["四条","Q Q Q Q 7","♠♥♣♦♠","四张同点数加一张单牌"],
	["葫芦","J J J 8 8","♠♥♣♦♠","三条加一对"],
	["同花","K J 8 6 2","♦♦♦♦♦","五张相同花色"],
	["顺子","8 7 6 5 4","♠♥♣♦♠","连续五张，花色不限"],
	["三条","9 9 9 6 2","♠♥♣♦♠","三张同点数"],
	["两对","K K 5 5 2","♠♥♣♦♠","两组不同对子"],
	["一对","A A 8 6 2","♠♥♣♦♠","两张同点数"],
	["高牌","A J 8 6 2","♠♥♣♦♠","无以上组合，按点数从大到小比较"],
]

static func rules(sheet: BottomSheet, back: Callable) -> void:
	var page := sheet.open_page("牌型规则",-1,back)
	page.menu_spacing()
	var hint := Style.label("从强到弱",14,Style.MUTED)
	hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	hint.offset_left = -120
	hint.offset_bottom = 44
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	page.header.add_child(hint)
	var strengths := ["最强","极强","极强","强牌","中强","中强","中等","中等","基础","基础"]
	for i_hand in HANDS.size():
		var hand: Array = HANDS[i_hand]
		var item := Style.button("","",Callable())
		item.accessibility_name = hand[0]+" "+hand[3]
		item.custom_minimum_size.y = 75
		page.body.add_child(item)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		item.add_child(row)
		var title := Style.label(hand[0],16)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		var ranks: PackedStringArray = hand[1].split(" ")
		for i in 5:
			var suit: String = hand[2][i]
			var color := Color("#b62419") if suit in ["♥","♦"] else Color("#131615")
			var card := Style.label(ranks[i]+suit,15,color)
			card.custom_minimum_size = Vector2(39,49)
			card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.add_theme_stylebox_override("normal",UiTheme.make_panel(Color("#efece2"),Color.TRANSPARENT,4,0,0,0))
			row.add_child(card)
		var description := Style.label(strengths[i_hand]+"　·　"+hand[3],14,Style.GOLD)
		description.custom_minimum_size.y = 34
		description.hide()
		page.body.add_child(description)
		item.pressed.connect(func(): description.visible = not description.visible)
		page.divider()


static func cards(sheet: BottomSheet, back: Callable) -> void:
	var page := sheet.open_page("扑克牌样式",0,back)
	var face_list := VBoxContainer.new()
	face_list.add_theme_constant_override("separation",8)
	face_list.hide()
	var backs := ButtonGroup.new()
	var grid := GridContainer.new()
	var sets := VBoxContainer.new()
	sets.hide()
	Style.options(page.body,"",["牌背","牌面","经典套装"],0,func(i: int):
		grid.visible = i == 0
		face_list.visible = i == 1
		sets.visible = i == 2
		page.scroll.scroll_vertical = 0)
	grid.columns = 2
	grid.resized.connect(func(): grid.columns = 4 if grid.size.x >= 374 else 2)
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",10)
	page.body.add_child(grid)
	for id in AppSettings.CARD_BACKS:
		var row := _card_option(grid,backs,id,AppSettings.CARD_BACKS[id].name,id == AppSettings.card_back)
		var card := PlayingCardView.new(Vector2(68,105))
		card.preview_back = id
		row.add_child(card)
	page.body.add_child(face_list)
	var faces := ButtonGroup.new()
	for id in AppSettings.CARD_FACES:
		var row := _card_option(face_list,faces,id,AppSettings.CARD_FACES[id].name,id == AppSettings.card_face,true)
		for suit in ["spades","hearts","clubs","diamonds"]:
			var card := PlayingCardView.new(Vector2(56,88))
			card.preview_face = id
			card.set_card({"suit":suit,"rank":[14,13,10,8][row.get_child_count()]})
			row.add_child(card)
	page.body.add_child(sets)
	var presets := ButtonGroup.new()
	for id in AppSettings.CLASSIC_SETS:
		var b_choice := _style_button(backs,id)
		var face := _style_button(faces,id)
		var row := _card_option(sets,presets,id,AppSettings.CARD_FACES[id].name,
			b_choice.button_pressed and face.button_pressed,true)
		var preset := _style_button(presets,id)
		preset.pressed.connect(func():
			b_choice.button_pressed = true
			face.button_pressed = true)
		var sync := func(_on: bool):
			preset.button_pressed = b_choice.button_pressed and face.button_pressed
		b_choice.toggled.connect(sync)
		face.toggled.connect(sync)
		for rank in [0,8,9,10]:
			var card := PlayingCardView.new(Vector2(56,88))
			if rank == 0:
				card.preview_back = id
			else:
				card.preview_face = id
				card.set_card({"suit":["hearts","clubs","diamonds"][rank-8],"rank":rank})
			row.add_child(card)
	page.footer.add_child(Style.action("保存样式",func():
		AppSettings.set_card_style(backs.get_pressed_button().get_meta("style_id"),
			faces.get_pressed_button().get_meta("style_id"))
		back.call()
	,true))


static func _style_button(group: ButtonGroup, id: String) -> BaseButton:
	for button in group.get_buttons():
		if button.get_meta("style_id") == id:
			return button
	return null


static func _card_option(parent: Container, group: ButtonGroup, id: String, title: String, selected: bool, horizontal := false) -> HBoxContainer:
	var b := Style.button("","",Callable())
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.toggle_mode = true
	b.button_group = group
	b.set_meta("style_id",id)
	b.accessibility_name = title
	for state in ["normal","hover","pressed","hover_pressed"]:
		var active: bool = state.contains("pressed")
		b.add_theme_stylebox_override(state,UiTheme.make_panel(
			Color("#15352c") if active else Color.TRANSPARENT,Color.TRANSPARENT,10,0,0,0))
	parent.add_child(b)
	var column := BoxContainer.new()
	column.vertical = not horizontal
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation",7)
	b.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if horizontal:
		column.offset_left = 10
		column.offset_right = -10
	column.offset_top = 12
	column.offset_bottom = -10
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",8)
	column.add_child(row)
	var label := Style.label(title,14)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	column.minimum_size_changed.connect(func(): b.custom_minimum_size.y = column.get_combined_minimum_size().y + 22)
	b.toggled.connect(func(on: bool):
		label.text = "✓  "+title if on else title
		label.add_theme_color_override("font_color",Style.GOLD if on else Style.IVORY))
	b.button_pressed = selected
	return row
