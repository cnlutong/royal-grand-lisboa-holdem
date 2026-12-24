extends RefCounted

const Style := preload("res://scripts/ui/Lounge.gd")
const Page := preload("res://scripts/ui/CinemaPage.gd")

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


static func account(page: Page, info: Dictionary, edit: Callable, logout: Callable) -> void:
	page.menu_spacing()
	page.body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.body.alignment = BoxContainer.ALIGNMENT_END
	var identity := HBoxContainer.new()
	identity.custom_minimum_size.y = 96
	identity.add_theme_constant_override("separation",16)
	page.body.add_child(identity)
	var avatar := AvatarBadge.new(int(info.avatarId),64,true)
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	identity.add_child(avatar)
	var nickname := Style.label(str(info.playerName),40,Style.IVORY,UiTheme.font_brush())
	nickname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nickname.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	identity.add_child(nickname)
	page.line("玩家 ID",str(info.accountId))
	page.line("邮箱",str(info.email))
	var chips := page.line("全局筹码",Style.amount(int(info.globalChips))+" 枚",Style.GOLD)
	var coin := TextureRect.new()
	coin.texture = Style.icon("coin")
	coin.modulate = Style.GOLD
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.custom_minimum_size.x = 20
	var row := chips.get_parent()
	row.add_child(coin)
	row.move_child(coin,1)
	row.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips.size_flags_horizontal = Control.SIZE_SHRINK_END
	chips.autowrap_mode = TextServer.AUTOWRAP_OFF
	page.line("累计参与",Style.amount(int(info.handsPlayed))+" 手")
	page.gap(24)
	page.body.add_child(Style.action("编辑昵称与形象",edit))
	page.body.add_child(Style.button("退出登录","",logout,15,Style.MUTED))


static func avatars(page: Page, current: int, apply: Callable) -> void:
	page.gap(32)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",26)
	page.body.add_child(grid)
	var group := ButtonGroup.new()
	for avatar in Characters.AVATARS:
		var center := CenterContainer.new()
		center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(center)
		var b := Style.button("","",Callable())
		b.accessibility_name = str(avatar.glyph)
		b.custom_minimum_size = Vector2(86,86)
		b.toggle_mode = true
		b.button_group = group
		b.set_meta("avatar",avatar.id)
		b.button_pressed = current == avatar.id
		for state in ["pressed","hover_pressed"]:
			b.add_theme_stylebox_override(state,UiTheme.make_panel(Color.TRANSPARENT,Style.GOLD,43,2,0,0))
		center.add_child(b)
		var badge := AvatarBadge.new(int(avatar.id),76,true)
		badge.position = Vector2(5,5)
		b.add_child(badge)
	page.gap(26)
	page.note("头像将在牌桌上与昵称一起显示")
	page.footer.add_child(Style.action("使用头像",func():
		apply.call(int(group.get_pressed_button().get_meta("avatar")))
	,true))
