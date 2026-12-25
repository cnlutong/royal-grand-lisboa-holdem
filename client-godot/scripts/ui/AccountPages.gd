extends RefCounted

const Style := preload("res://scripts/ui/Lounge.gd")
const Page := preload("res://scripts/ui/CinemaPage.gd")

static func _daole_icon(width: int) -> TextureRect:
	var coin := TextureRect.new()
	coin.texture = Style.icon("daole")
	coin.modulate = Style.GOLD
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.custom_minimum_size.x = width
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return coin


static func _stat(parent: HBoxContainer, title: String, value: String, money := false) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	var caption := Style.label(title, 14, Style.MUTED)
	var amount := Style.label(value, 32, Style.IVORY if money else Style.GOLD)
	column.add_child(caption)
	if money:
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var wallet := HBoxContainer.new()
		wallet.alignment = BoxContainer.ALIGNMENT_END
		wallet.size_flags_vertical = Control.SIZE_EXPAND_FILL
		wallet.add_theme_constant_override("separation", 5)
		column.add_child(wallet)
		wallet.add_child(_daole_icon(25))
		Style.fit_label(amount, 110, 32)
		wallet.add_child(amount)
	else:
		Style.fit_label(amount, 140, 32)
		column.add_child(amount)


static func leaderboard(page: Page, data: Dictionary, index: int, open: Callable, visit: Callable) -> void:
	page.menu_spacing()
	page.scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var summary := HBoxContainer.new()
	page.body.add_child(summary)
	_stat(summary, "我的排名", "第 %d 名" % int(data.myRank))
	_stat(summary, "我的刀乐", Style.amount(int(data.myChips)), true)
	page.gap(16)
	page.divider()
	for entry in data.entries:
		_rank_row(page, entry, visit)
	if data.entries.is_empty():
		page.note("暂无玩家")
	var controls := HBoxContainer.new()
	page.footer.add_child(controls)
	page.footer.move_child(controls, 0)
	var prev := Style.button("上一页", "", open.bind(index - 1), 14)
	prev.disabled = index == 0
	controls.add_child(prev)
	var refresh := Style.button("第 %d 页 · 刷新" % (index + 1), "", open.bind(index), 14, Style.IVORY)
	refresh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(refresh)
	var next := Style.button("下一页", "", open.bind(index + 1), 14)
	next.disabled = not data.hasMore
	controls.add_child(next)


static func _rank_row(page: Page, entry: Dictionary, visit: Callable) -> void:
	var button := Style.button("", "", visit.bind(str(entry.accountId)))
	button.accessibility_name = "查看%s的玩家主页" % entry.playerName
	button.custom_minimum_size.y = 61
	page.body.add_child(button)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 8)
	button.add_child(row)
	var rank := int(entry.rank)
	var place := Style.label(str(rank), 19, Style.GOLD if rank <= 3 else Style.MUTED)
	place.custom_minimum_size.x = 32
	place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(place)
	var avatar := AvatarBadge.new(entry.avatarId, 36)
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(avatar)
	var tint := Style.GOLD if entry.isMe else Style.IVORY
	var nickname := Style.label(("我 · " if entry.isMe else "") + str(entry.playerName), 16, tint)
	nickname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nickname.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(nickname)
	var chips := Style.label(Style.amount(int(entry.chips)), 17, tint)
	Style.fit_label(chips, 110, 17)
	row.add_child(_daole_icon(17))
	row.add_child(chips)
	var arrow := TextureRect.new()
	arrow.texture = Style.icon("swap")
	arrow.modulate = Style.MUTED
	arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arrow.custom_minimum_size.x = 18
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(arrow)
	page.divider()


static func records(page: Page, info: Dictionary) -> void:
	page.menu_spacing()
	page.body.add_child(Style.label("累计参与",14,Style.MUTED))
	var total := HBoxContainer.new()
	total.custom_minimum_size.y = 70
	total.add_theme_constant_override("separation",10)
	page.body.add_child(total)
	total.add_child(Style.label(Style.amount(int(info.handsPlayed)),42))
	total.add_child(Style.label("手",14,Style.MUTED))
	page.section("本机最近牌局")
	var columns := HBoxContainer.new()
	columns.custom_minimum_size.y = 40
	page.body.add_child(columns)
	var left := Style.label("房间号　/　手数",14,Style.MUTED)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	columns.add_child(Style.label("牌桌筹码净变化",14,Style.MUTED))
	var history := GameState.recent_results()
	if history.is_empty():
		page.gap(60)
		page.note("完成一手牌后，可在这里查看结果。")
	for entry in history:
		var net := int(entry.net)
		var sign_text := "+" if net > 0 else ("−" if net < 0 else "")
		page.line("#%s　 第 %d 手" % [entry.room,entry.hand],sign_text+Style.amount(net),Style.GOLD if net > 0 else Style.IVORY)


static func _identity(page: Page, info: Dictionary) -> void:
	page.menu_spacing()
	page.body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.body.alignment = BoxContainer.ALIGNMENT_END
	var identity := HBoxContainer.new()
	identity.custom_minimum_size.y = 96
	identity.add_theme_constant_override("separation",16)
	page.body.add_child(identity)
	var avatar := AvatarBadge.new(info.avatarId,64)
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	identity.add_child(avatar)
	var nickname := Style.label(str(info.playerName),40,Style.IVORY,UiTheme.font_brush())
	nickname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nickname.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	identity.add_child(nickname)
	page.line("玩家 ID",str(info.accountId))


static func _chips(page: Page, title: String, total: int) -> void:
	var chips := page.line(title,Style.amount(total),Style.GOLD)
	var coin := _daole_icon(20)
	var row := chips.get_parent()
	row.add_child(coin)
	row.move_child(coin,1)
	row.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips.size_flags_horizontal = Control.SIZE_SHRINK_END
	chips.autowrap_mode = TextServer.AUTOWRAP_OFF


static func account(page: Page, info: Dictionary, edit: Callable, logout: Callable, preview: Callable) -> void:
	_identity(page, info)
	page.line("邮箱",str(info.email))
	_chips(page, "刀乐余额", int(info.globalChips))
	page.line("累计参与",Style.amount(int(info.handsPlayed))+" 手")
	page.line("玩家主页", "", Style.GOLD, preview)
	page.gap(24)
	page.body.add_child(Style.action("编辑昵称与形象",edit))
	page.body.add_child(Style.button("退出登录","",logout,15,Style.MUTED))


static func _choices(page: Page, title: String, options: Array, selected: int, columns: int) -> ButtonGroup:
	page.section(title)
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",6)
	page.body.add_child(grid)
	var group := ButtonGroup.new()
	for i in options.size():
		var b := Style.button("","",Callable())
		b.accessibility_name = options[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(56,86)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == selected
		for state in ["normal","hover","disabled"]:
			b.add_theme_stylebox_override(state,UiTheme.make_panel(Style.SURFACE,Style.LINE,7,1,0,0))
		for state in ["pressed","hover_pressed"]:
			b.add_theme_stylebox_override(state,UiTheme.make_panel(Style.SELECTED,Style.GOLD,7,1,0,0))
		grid.add_child(b)
		var sample := AvatarBadge.new(0,54)
		sample.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP,Control.PRESET_MODE_MINSIZE)
		sample.position.y = 5
		b.add_child(sample)
		var caption := Style.label(options[i],13)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		caption.offset_top = -27
		caption.offset_bottom = -3
		b.add_child(caption)
	return group


static func avatars(page: Page, current: Variant, apply: Callable) -> void:
	var saved: Variant = AvatarBadge.normalize(current)
	var custom := saved is String
	page.body.add_theme_constant_override("separation",6)
	var preview := AvatarBadge.new(0,132)
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.body.add_child(preview)
	var field := LineEdit.new()
	Style.input(field)
	field.custom_minimum_size.y = 44
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.placeholder_text = "输入 1–4 个汉字"
	field.accessibility_name = "头像汉字"
	field.clear_button_enabled = true
	field.select_all_on_focus = true
	if custom:
		field.text = saved.substr(3)
	page.body.add_child(field)
	var hint := page.note("")
	var faces := _choices(page,"字体",AvatarBadge.FONTS,int(saved[1]) if custom else 0,4)
	var effects := _choices(page,"合成效果",AvatarBadge.EFFECTS,int(saved[2]) if custom else 0,3)
	var use := Style.action("合成并使用",func():
		var face := faces.get_pressed_button().get_index()
		var id := AvatarBadge.compose(field.text,face,effects.get_pressed_button().get_index())
		if not id.is_empty() and not faces.get_pressed_button().disabled:
			apply.call(id)
	,true)
	page.footer.add_child(use)
	var refresh := func(_change: Variant = null):
		var han := AvatarBadge.valid_text(field.text)
		var value := field.text if han else "龙"
		var first: Button
		for b in faces.get_buttons():
			b.disabled = not AvatarBadge.supports(b.get_index(),value)
			if not b.disabled and not first:
				first = b
		if first and faces.get_pressed_button().disabled:
			first.button_pressed = true
		var valid := han and first != null
		if not first:
			value = "龙"
		var face := faces.get_pressed_button().get_index()
		var effect := effects.get_pressed_button().get_index()
		for b in faces.get_buttons() + effects.get_buttons():
			var font_card := b.button_group == faces
			var sample_id := AvatarBadge.compose("龙" if b.disabled else value,
				b.get_index() if font_card else face,effect if font_card else b.get_index())
			b.get_child(0).set_avatar(sample_id,54,b.disabled)
			b.get_child(1).text = b.accessibility_name + ("·缺字" if b.disabled else "")
			b.get_child(1).add_theme_color_override("font_color",Style.GOLD if b.button_pressed else Style.MUTED)
		use.disabled = not valid
		use.modulate.a = 1.0 if valid else .45
		preview.set_avatar(AvatarBadge.compose(value,face,effect),132,not valid)
		if not valid:
			hint.text = "字体缺字，请更换汉字" if han else "请输入 1–4 个汉字"
		else:
			hint.text = ["","单字居中","双字上下排列","三字横排","四字田字格"][value.length()] + " · 返回后请保存形象"
		hint.add_theme_color_override("font_color",Style.MUTED if valid or field.text.is_empty() else Style.GOLD)
	field.text_changed.connect(refresh)
	for option in faces.get_buttons() + effects.get_buttons():
		option.pressed.connect(refresh)
	refresh.call()
