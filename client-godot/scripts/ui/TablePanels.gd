extends RefCounted

## In-table sheets. Only render data already available to this viewer.
const Defaults := preload("res://scripts/ui/TablePreferences.gd")
const Style := preload("res://scripts/ui/Lounge.gd")
const Btn := preload("res://scripts/ui/TableButton.gd")
const Settings := preload("res://scripts/ui/SettingsPages.gd")
const Portrait := preload("res://scripts/ui/TablePortrait.gd")
var table: Control
var sheet: BottomSheet
var current := ""
const Focus := preload("res://scripts/ui/ShowdownFocus.gd")
var history := {}
var _past_focus := Focus.new()
var _result_hand := -1
var _was_my_turn := false
var room := ""
var hand := -1

func _init(owner: Control, drawer: BottomSheet) -> void:
	table = owner
	sheet = drawer
	sheet.closed.connect(func(): current = "")

func update(s: Dictionary) -> void:
	var key := str(s.get("roomCode",""))+"/"+GameState.my_player_id
	var room_changed := room != key
	if room_changed:
		history.clear()
		_past_focus.clear()
		room = key
	var mine := GameState.is_my_turn()
	if sheet.visible and current in ["bot","bots"] and (not GameState.is_host() or (mine and not _was_my_turn)):
		sheet.close_sheet(true)
	_was_my_turn = mine
	if room_changed or hand != int(s.handNumber):
		hand = int(s.handNumber)
		if current in ["results","pools"] and sheet.visible:
			sheet.close_sheet(true)
	if s.street == "showdown" and s.get("showdownResults") is Array and not s.showdownResults.is_empty():
		var previous: Dictionary = history.get(hand,{})
		history[hand] = s.duplicate(true)
		if history.size() > GameState.MAX_HAND_LOGS:
			history.erase(history.keys()[0])
		# A winner can reveal after the sheet was opened. Update only the
		# live hand, keeping the selected pot, winner and reading position.
		if current == "results" and hand == _result_hand and sheet.visible and not sheet.closing \
				and (previous.get("seats") != s.seats or previous.get("showdownResults") != s.showdownResults \
				or previous.get("communityCards") != s.communityCards or previous.get("pots") != s.pots):
			var offset := sheet._scroll.scroll_vertical
			results(hand)
			sheet._scroll.scroll_vertical = offset
	if sheet.visible and current=="ledger" and not sheet.closing:
		ledger()
	if current=="pools" and sheet.visible and not sheet.closing:
		if s.street in ["showdown","waiting"] or GameState.is_my_turn():
			sheet.close_sheet(true)
		else:
			var offset := sheet._scroll.scroll_vertical
			pools()
			sheet._scroll.set_deferred("scroll_vertical",offset)

static func signed(n: int) -> String:
	return ("+" if n>0 else ("−" if n<0 else ""))+Style.amount(n)

func open(id: String, title: String, height: float) -> VBoxContainer:
	var parent := sheet.return_action if current == id else Callable()
	if current == "menu" and id != "menu":
		parent = menu
	elif current == "bots" and id == "bot":
		parent = bots
	var body := sheet.open_sheet(title,height)
	sheet.return_action = parent
	current = id
	return body

static func line(parent: Control, text: String, px := 14, color := Style.IVORY) -> Label:
	var l := Style.label(text,px,color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

static func row(parent: Control, h := 38) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.custom_minimum_size.y = h
	box.add_theme_constant_override("separation",8)
	parent.add_child(box)
	return box

static func rule(parent: Control) -> void:
	var r := ColorRect.new()
	r.custom_minimum_size.y = 1
	r.color = Color("#ffffff18")
	parent.add_child(r)

static func pair(parent: Control, left: String, right: String, color := Style.IVORY) -> void:
	var box := row(parent,30)
	line(box,left)
	box.add_child(Style.label(right,15,color))
	rule(parent)

func button(parent: Control, text: String, cb: Callable, tone := "sheet", px := 15) -> Btn:
	var b := Btn.new(text,tone,px)
	b.custom_minimum_size.y = 46
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func grid(parent: Control, cols := 2) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	for k in ["h_separation","v_separation"]:
		g.add_theme_constant_override(k,8)
	parent.add_child(g)
	return g

func footer() -> HBoxContainer:
	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation",8)
	sheet.set_footer(f)
	return f

static func player(id: String, drawer: BottomSheet) -> void:
	var body := drawer.open_sheet("玩家主页", 260, true)
	var status := line(body, "加载中…", 15, Style.MUTED)
	var result := await NetworkClient.request("auth:player", {"accountId": id})
	if not is_instance_valid(status) or status.is_queued_for_deletion() or not status.is_visible_in_tree() or drawer.closing:
		return
	if not result.get("ok", false):
		status.text = str(result.get("error", "加载失败"))
		body.add_child(Style.button("重试", "", player.bind(id, drawer)))
		return
	status.queue_free()
	player_details(body, result.data)


static func player_details(body: Control, info: Dictionary) -> void:
	var identity := row(body, 60)
	var avatar := AvatarBadge.new(info.avatarId, 48)
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	identity.add_child(avatar)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", 0)
	identity.add_child(names)
	var nickname := Style.label(str(info.playerName), 19)
	nickname.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(nickname)
	names.add_child(Style.label("ID  " + str(info.accountId), 13, Style.MUTED))
	rule(body)
	pair(body, "角色", Characters.get_fighter(int(info.characterId)).name)
	pair(body, "全局排名", "第 %d 名" % int(info.rank), Style.GOLD)
	pair(body, "筹码", Style.amount(int(info.chips)), Style.GOLD)
	pair(body, "累计手数", Style.amount(int(info.handsPlayed)))


func menu() -> void:
	var s := GameState.snapshot
	var title := "练习桌" if s.get("practice",true) else "真人桌"
	var body := open("menu",title+"　#"+GameState.room_code,525)
	var config: Dictionary = s.get("config", {})
	pair(body, "牌桌节奏", "极速" if GameState.is_fast() else "正常", Style.GOLD)
	var seconds := int(config.get("turnSeconds",config.get("actionSeconds",30)))
	pair(body, "思考时间", "%d 秒" % seconds if seconds > 0 else "不限时")
	pair(body, "局间间隔", "%d 秒" % int(config.get("nextHandSeconds",5)))
	var g := grid(body)
	button(g,"补充筹码",buy).disabled = GameState.get_my_seat().is_empty()
	button(g,"牌桌风格",func(): Settings.themes(sheet,menu))
	button(g,"扑克牌样式",func(): Settings.cards(sheet,menu))
	button(g,"切换角色",characters)
	button(g,"牌型大小",func(): Settings.rules(sheet,menu))
	button(g,"回合日志",logs)
	button(g,"实时账单",ledger)
	button(g,"开桌偏好",func():
		var box := open("defaults","开桌偏好",410)
		box.add_child(Defaults.new(false))
		button(footer(),"返回牌桌菜单",menu,"call"))
	if GameState.is_host() and s.get("practice",true) and s.street!="waiting" and s.seats.has(null):
		button(g,"管理机器人",bots)
		button(g,"添加机器人",add_bot.bind(-1))
	var states := [table._four_color,not AppSettings.muted,AppSettings.voice_enabled,AppSettings.high_fx_quality,
		AppSettings.haptics_enabled,AppSettings.hurry_haptics_enabled]
	for i in states.size():
		var enabled: bool = states[i]
		var state := ("已开启" if enabled else "已关闭")
		var b := button(body,"",toggle.bind(i))
		b.custom_minimum_size.y = 44
		if i == 3 and GameState.is_fast():
			state = "本桌仅语音"
			b.disabled = true
		elif i == 5 and not AppSettings.haptics_enabled:
			state = "需先开启触感"
			b.disabled = true
		b.flat = true
		var text: String = ["四色牌","游戏声音","游戏语音","角色演出","触感反馈","最后 5 秒轻触提醒"][i]
		b.accessibility_name = text+" "+state
		for align in [0,2]:
			var label := Style.label(text if align==0 else state,15,Style.IVORY if align==0 else Style.GOLD)
			label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			label.horizontal_alignment = align
			b.add_child(label)
		if i == 2:
			Settings.voice_sliders(body)
	rule(body)
	line(body,"第 %d 手账单 · 节选"%int(s.handNumber),13,Style.GOLD)
	bill(body,3)
	var f := footer()
	if s.get("mySeatIndex") != null:
		button(f,"起身观战",stand)
	button(f,"离开牌桌",leave,"danger")
	button(f,"继续游戏",sheet.close_sheet,"call")

func toggle(i: int) -> void:
	match i:
		0:
			table._four_color = not table._four_color
			table._on_snapshot_updated(GameState.snapshot)
		1: AudioManager.set_muted(not AppSettings.muted)
		2: AudioManager.set_voice_enabled(not AppSettings.voice_enabled)
		3:
			if not GameState.is_fast(): CinemaCast.toggle_motion()
		4:
			AppSettings.haptics_enabled = not AppSettings.haptics_enabled
			AppSettings.save_settings()
		5:
			if AppSettings.haptics_enabled:
				AppSettings.hurry_haptics_enabled = not AppSettings.hurry_haptics_enabled
				AppSettings.save_settings()
	var offset := sheet._scroll.scroll_vertical
	menu()
	sheet._scroll.set_deferred("scroll_vertical", offset)

func bill(body: Control, limit: int) -> void:
	var rows := [["玩家","买入","当前","盈亏"]]
	var players: Array = GameState.snapshot.seats.filter(func(p): return p is Dictionary)
	players.sort_custom(func(a,b): return a.id == GameState.my_player_id and b.id != GameState.my_player_id)
	for p in players.slice(0,limit):
		var cost := int(p.totalBuyIn)
		var chips := int(p.chips)
		rows.append([str(p.name),Style.amount(cost),Style.amount(chips),signed(chips-cost)])
	for values in rows:
		var box := row(body,26)
		for j in 4:
			var l := Style.label(values[j],13 if str(values[j]).length()<9 else 11)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if j==0 else HORIZONTAL_ALIGNMENT_RIGHT
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.tooltip_text = values[j]
			l.mouse_filter = Control.MOUSE_FILTER_PASS
			box.add_child(l)

func ledger() -> void:
	var body := open("ledger","实时账单 · 第 %d 手"%int(GameState.snapshot.handNumber),399)
	bill(body,9)
	rule(body)
	line(body,"盈亏按当前筹码减去买入计算，含本手投入及待补筹码。",13,Style.MUTED)

func stand() -> void:
	request("room:stand",{})

func request(event: String, data: Dictionary) -> void:
	sheet.close_sheet()
	var actor := int(GameState.get_my_seat().get("characterId", AppSettings.character_id))
	var res := await NetworkClient.request(event,data)
	if not res.get("ok",false):
		table.toast_requested.emit(str(res.get("error","操作失败")),true)
	elif event=="room:leave":
		GameState.clear_room()
		table.leave_completed.emit(actor)

func leave() -> void:
	sheet.confirm("离开牌桌？", "离开房间 #"+GameState.room_code+" 并返回大厅。",
		"确认离开", request.bind("room:leave",{}), "取消", menu)
	current = "leave"

func choose_seat(index := -1) -> void:
	var s := GameState.snapshot
	if index<0:
		var options := open("seat","选择空位",240)
		var g := grid(options,3)
		for j in s.seats.size():
			if s.seats[j] == null:
				button(g,"%d 号位"%(j+1),choose_seat.bind(j))
		return
	var practice := bool(s.get("practice",true))
	var body := open("seat","入座练习桌" if practice else "入座真人桌",98)
	line(body,"%d 号位　初始筹码 %s 枚"%[index+1,Style.amount(int(s.config.initialChips))],16)
	line(body,"不影响刀乐余额" if practice else "买入将从刀乐余额扣除",14,Style.GOLD)
	if s.street!="waiting":
		line(body,"本手已开始，下一手加入。")
	var f := footer()
	button(f,"继续观战",sheet.close_sheet)
	button(f,"确认入座",func():
		sheet.close_sheet()
		table._on_sit_requested(index),"gold")

func characters() -> void:
	var body := open("characters","切换角色",390)
	var active := int(GameState.get_my_seat().get("characterId",AppSettings.character_id))
	for fighter in Characters.FIGHTERS:
		var id := int(fighter.id)
		var b := button(body,"",table._do_switch_character.bind(id),"selected" if id==active else "sheet")
		b.accessibility_name = fighter.name
		b.custom_minimum_size.y = 56
		var content := row(b,50)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,6)
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var face := Portrait.new()
		face.custom_minimum_size = Vector2(42,42)
		face.select(id,id==active)
		content.add_child(face)
		var label := Style.label(fighter.name,17)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.add_child(label)
		content.add_child(Style.label("使用中" if id==active else fighter.title,14,Style.GOLD if id==active else Style.MUTED))
		for item in content.get_children(): item.mouse_filter = Control.MOUSE_FILTER_IGNORE

func rebuy_quote() -> Array:
	var s := GameState.snapshot
	var me := GameState.get_my_seat()
	if me.is_empty() or me.get("id") != GameState.my_player_id or not me.has("totalBuyIn") \
			or s.get("roomCode") != GameState.room_code or s.get("myPlayerId") != GameState.my_player_id:
		return []
	var immediate: bool = s.street in ["waiting","showdown"] or me.status in ["busted","waiting_next_hand"]
	return [NetworkClient.connection_id(),s.roomCode,me.id,s.mySeatIndex,s.handNumber,
		s.get("practice",true),s.config.bigBlind,me.chips,me.get("pendingRebuy",0),me.totalBuyIn,immediate]


func buy(amount := 1000) -> void:
	var quote := rebuy_quote()
	if quote.is_empty(): return
	if not table.can_rebuy():
		if not sheet.visible: table.toast_requested.emit("正在确认牌桌状态，请稍候",false)
		return
	var me := GameState.get_my_seat()
	var s := GameState.snapshot
	var body := open("buy","补充筹码",270)
	line(body,"练习桌 · 不影响刀乐余额" if s.get("practice",true) else "真人桌 · 从刀乐余额扣除",14,Style.MUTED)
	pair(body,"当前筹码",Style.amount(int(me.chips)))
	pair(body,"已申请",Style.amount(int(me.get("pendingRebuy",0))))
	line(body,"选择补充金额",14,Style.GOLD)
	var g := grid(body,4)
	var immediate: bool = s.street in ["waiting","showdown"] or me.status in ["busted","waiting_next_hand"]
	var label := "立即到账" if immediate else "下一手补入"
	for n in [500,1000,2000,5000]:
		var choice := button(g,"+"+Style.amount(n),buy.bind(n),"selected" if n==amount else "sheet",14)
		choice.enable_feedback(true)
		choice.disabled = n<int(s.config.bigBlind)
	pair(body,label,signed(amount))
	var f := footer()
	button(f,"取消",sheet.close_sheet)
	var confirm := Btn.new("确认补充","gold",15)
	confirm.custom_minimum_size.y = 46
	confirm.enable_feedback()
	confirm.disabled = amount<int(s.config.bigBlind)
	confirm.pressed.connect(table._do_buy_chips.bind(amount,quote,confirm))
	f.add_child(confirm)

static func _picked_style(profile: Dictionary) -> String:
	var source := str(profile.get("styleSource",""))
	return source if source in ["character","random"] else str(profile.get("style","random"))


static func _bot_payload(p: Dictionary, seat_index: int, selected: Dictionary) -> Dictionary:
	var payload := {"level":selected.level}
	if p.is_empty():
		payload.style = selected.style
		if seat_index >= 0: payload.seatIndex = seat_index
	else:
		payload.playerId = p.id
		# Omission preserves a binding, mood and random variation on new
		# servers. Legacy servers require the concrete style on every edit.
		if not p.bot.has("styleSource") or selected.style != _picked_style(p.bot):
			payload.style = selected.style
	return payload


func _can_manage() -> bool:
	return GameState.is_host() and GameState.snapshot.get("practice",true) and not NetworkClient.room_recovering


func add_bot(index: int) -> void:
	var plan := {"level":"normal","style":"random"}
	Defaults.apply(AppSettings.session_owner,plan)
	_edit_bot({}, index, plan)


func bots() -> void:
	if not _can_manage(): return
	var body := open("bots","管理机器人",390)
	for p in GameState.snapshot.seats:
		if p is Dictionary and p.get("isBot",false):
			var source := Characters.bot_style_label(_picked_style(p.bot))
			var label := "%s　%s · %s　›"%[p.name,Characters.bot_level_label(p.bot.level),source]
			button(body,label,bot.bind(p),"sheet",14)
	if GameState.snapshot.seats.has(null):
		var g := grid(body,3)
		for index in GameState.snapshot.seats.size():
			if GameState.snapshot.seats[index]==null:
				button(g,"+ %d 号位"%(index+1),add_bot.bind(index))


func bot(p: Dictionary) -> void:
	if not p.get("isBot",false) or not p.get("bot") is Dictionary: return
	_edit_bot(p, -1, {"level":p.bot.level,"style":_picked_style(p.bot)})


func _edit_bot(p: Dictionary, seat_index: int, selected: Dictionary) -> void:
	if not _can_manage(): return
	var adding := p.is_empty()
	var available := NetworkClient.supports("characterStyleV1")
	var offset := sheet._scroll.scroll_vertical if current=="bot" else 0
	var body := open("bot","添加机器人" if adding else "调整机器人",482)
	if adding:
		line(body,"练习桌 · "+("自动分配空位" if seat_index<0 else "%d 号位"%(seat_index+1)),15)
	else:
		var box := row(body,52)
		var face := Portrait.new()
		face.custom_minimum_size = Vector2(48,48)
		face.select(int(p.characterId),false)
		box.add_child(face)
		line(box,p.name+" · 当前基础牌风 "+Characters.bot_style_label(str(p.bot.get("style","random"))),15)
	for key in ["level","style"]:
		line(body,"水平" if key=="level" else "牌风",14,Style.GOLD)
		var g := grid(body,3 if key=="level" else 2)
		for opt in (Characters.BOT_LEVELS if key=="level" else Characters.BOT_STYLES):
			var next := selected.duplicate()
			next[key] = opt.id
			var chosen: bool = opt.id==selected[key]
			var title: String = ("✓ " if chosen else "")+opt.label
			var character: bool = opt.id=="character"
			var choice := button(body if character else g,title,_edit_bot.bind(p,seat_index,next),"selected" if chosen else "sheet",15)
			choice.disabled = character and not available
	var note := Characters.CHARACTER_STYLE_NOTE
	if not available:
		note = "保留已绑定的角色牌风，可调整水平" if selected.style=="character" else "当前服务器暂不支持新增角色牌风"
	line(body,note,13,Style.MUTED)
	var f := footer()
	if adding:
		button(f,"取消",sheet.go_back)
	else:
		button(f,"移除",request.bind("room:removeBot",{"playerId":p.id}),"danger")
	var event := "room:addBot" if adding else "room:configureBot"
	var data := _bot_payload(p,seat_index,selected)
	var save := button(f,"确认添加" if adding else "保存调整",func():
		if not sheet.closing and _can_manage():
			request(event,data),"gold")
	save.disabled = data.get("style")=="character" and not available
	sheet._scroll.set_deferred("scroll_vertical", offset)


func cards(parent: Control, values: Array, width: int, best := []) -> void:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation",4)
	parent.add_child(box)
	for value in values:
		var card := PlayingCardView.new(Vector2(width,roundi(width*1.41)))
		var hi := best.has(value.get("id",""))
		card.set_card(value,hi,not best.is_empty() and not hi,false,table._four_color)
		box.add_child(card)

func logs(index := -1) -> void:
	var entries := GameState.hand_logs
	if entries.is_empty():
		line(open("log","回合日志",120),"暂无回合记录。发牌后可在这里回看每手行动。")
		return
	var at := entries.size()-1 if index<0 else mini(index,entries.size()-1)
	var entry := entries[at]
	var number := int(entry.handNumber)
	var body := open("log","回合日志",clampi(143+entry.events.size()*49,215,563))
	line(body,"第 %d 手　·　盲注 %s　·　底池 %s"%[number,entry.blinds,Style.amount(int(entry.pot))],14,Style.GOLD)
	for event in entry.events:
		var box := row(body,34)
		line(box,str(event.text).replace("ALL IN","全下"),14,Style.GOLD if event.get("isMe",false) else Style.IVORY)
		if event.has("cards"):
			cards(box,event.cards,27)
		rule(body)
	if not entry.board.is_empty() and not entry.events.any(func(e): return e.get("cards",[]).size()==5):
		var final_row := row(body)
		line(final_row,"公共牌")
		cards(final_row,entry.board,27)
	var nav := row(body)
	if at>0:
		button(nav,"上一手",logs.bind(at-1))
	if at<entries.size()-1:
		button(nav,"下一手",logs.bind(at+1))
		button(nav,"最新",logs)
	if history.has(number):
		button(footer(),"查看分池结算" if history[number].showdownResults.size()>1 else "查看结算",results.bind(number),"gold")

func pools() -> void:
	var s := GameState.snapshot
	var body := open("pools","底池明细",520)
	pair(body,"本手总底池",Style.amount(int(s.totalPot)),Style.GOLD)
	pair(body,"玩家","本轮下注  /  本手累计",Style.MUTED)
	for seat in s.seats:
		if not seat is Dictionary or int(seat.get("totalBetThisHand",0))<=0:
			continue
		var text := str(seat.name)
		if seat.get("status")=="folded": text += " · 弃牌"
		var amounts := Style.amount(int(seat.get("betThisStreet",0)))+"  /  "+Style.amount(int(seat.totalBetThisHand))
		pair(body,text,amounts)
	if s.pots.size()<2: return
	line(body,"分池金额及可参与玩家",13,Style.MUTED)
	for pot in s.pots:
		pair(body,pot.label,Style.amount(int(pot.amount)),Style.GOLD)
		var names := PackedStringArray()
		for p in s.seats:
			if p is Dictionary and p.id in pot.eligiblePlayerIds:
				names.append(p.name)
		line(body,"、".join(names),14,Style.MUTED)

func results(number: int, index := -1, advance := false) -> void:
	if not history.has(number):
		return
	var s: Dictionary = history[number]
	var focus: Focus = table._focus if table._focus.matches(s) else _past_focus
	var refresh: bool = focus == table._focus and (advance or (index >= 0 and index != focus.pool))
	focus.select(s,index,advance)
	if focus.entry.is_empty(): return
	if refresh:
		table._on_snapshot_updated(GameState.snapshot)
	index = focus.pool
	var pots: Array = s.showdownResults
	var pot: Dictionary = pots[index]
	var split: bool = pot.winners.size()>1
	var title := "分池结算" if pots.size()>1 else ("平分底池" if split else "本手结算")
	var occupied: int = s.seats.filter(func(p): return p is Dictionary and p.hasCards).size()
	var height := 362 + 63*occupied + (54 if pots.size()>1 else 0) + (38 if split else 0)
	if s.communityCards.is_empty():
		height -= 60
	var body := open("results",title,mini(height,620))
	_result_hand = number
	line(body,"第 %d 手　·　总池 %s"%[number,Style.amount(int(s.totalPot))],14,Style.MUTED)
	var won := 0
	if s.get("mySeatIndex") != null and s.seats[int(s.mySeatIndex)] is Dictionary:
		var me: Dictionary = s.seats[int(s.mySeatIndex)]
		var net := -int(me.totalBetThisHand)
		for pool in pots:
			for w in pool.winners:
				if w.playerId == me.id: net += int(w.amount)
		var heading := row(body,46)
		var face := Portrait.new()
		face.custom_minimum_size = Vector2(42,42)
		face.select(int(me.characterId),net>0)
		heading.add_child(face)
		line(heading,Characters.get_fighter(int(me.characterId)).name+" · 本手净盈亏",14)
		heading.add_child(Style.label(signed(net),21,Style.GOLD if net>=0 else Style.IVORY))
	if pots.size()>1:
		var tabs := grid(body,2)
		for j in pots.size():
			var item: Dictionary = pots[j]
			var label := str(item.get("potLabel","主池" if j==0 else "边池%d"%j))
			button(tabs,label+"　"+Style.amount(int(item.get("potAmount",0))),results.bind(number,j),"selected" if index==j else "sheet")
	for item in pots:
		for w in item.winners:
			if w.playerId==GameState.my_player_id:
				won += int(w.amount)
	var payouts := {}
	var names := PackedStringArray()
	var best := focus.best
	var top: Variant = focus.entry.get("hand")
	for w in pot.winners:
		payouts[w.playerId] = int(w.amount)
		names.append(str(w.get("playerName","赢家")))
	if split:
		var n: int = pot.winners.size()
		var same_share: bool = pot.winners.all(func(w): return w.amount == pot.winners[0].amount)
		var note := "各得 "+Style.amount(int(pot.winners[0].amount)) if same_share else "余筹按座次分配"
		line(body,"%d 家平分，%s"%[n,note],19,Style.GOLD)
		var swap := button(body,"换赢家 · "+focus.caption(),results.bind(number,index,true),"selected",13)
		swap.accessibility_name = "切换平分赢家，当前"+focus.description()
	var eligible := []
	for pool in s.pots:
		if pool.label==focus.label:
			eligible = pool.eligiblePlayerIds
			break
	var summary := "、".join(names)+(" 平分" if split else " 胜出")
	if not eligible.is_empty():
		summary += "　·　%d 人参与"%eligible.size()
	if best.size()==5 and s.communityCards.all(func(c): return best.has(c.id)) and s.communityCards.size()==5:
		summary = "公共牌构成最佳五张"
	line(body,summary,14,Style.GOLD)
	if not s.communityCards.is_empty():
		cards(body,s.communityCards,44,best)
	var contenders := []
	for p in s.seats:
		if p is Dictionary and p.status!="folded" and (p.hasCards or payouts.has(p.id)):
			contenders.append(p)
	contenders.sort_custom(func(a,b):
		var av := int(a.evaluatedHand.get("score",0)) if a.get("evaluatedHand") is Dictionary else 0
		var bv := int(b.evaluatedHand.get("score",0)) if b.get("evaluatedHand") is Dictionary else 0
		return av>bv)
	for p in contenders:
		var box := row(body,55)
		var winner := payouts.has(p.id)
		if p.get("cards") is Array and (top is Dictionary or p.get("hasShownCards",false)):
			cards(box,p.cards,30,best if p.id==focus.player else [])
		var detail := ""
		if top is Dictionary and p.get("evaluatedHand") is Dictionary:
			var category := str(p.evaluatedHand.get("categoryName",""))
			detail = Focus.hand_label(p.evaluatedHand)
			if category not in detail:
				detail = category+" · "+detail
		if not winner and p.id in eligible:
			var diff: String = table._tiebreaker_diff_tag(top,p.get("evaluatedHand"))
			if diff:
				detail += " "+diff
		line(box,str(p.name)+(" · 你" if p.id==GameState.my_player_id else "")+"\n"+detail,14)
		var status := "未参与" if not eligible.is_empty() and p.id not in eligible else "未获奖"
		if winner:
			status = ("平分" if split else "胜出")+"\n"+signed(payouts[p.id])
		box.add_child(Style.label(status,15,Style.GOLD if winner else Style.MUTED))
		rule(body)
	if s.get("mySeatIndex")!=null:
		var paid := int(s.seats[int(s.mySeatIndex)].totalBetThisHand)
		pair(body,"我的投入",Style.amount(paid))
		pair(body,"赢得筹码",Style.amount(won))
	var f := footer()
	button(f,"查看牌桌",sheet.close_sheet)
	button(f,"回合日志",logs,"gold")
