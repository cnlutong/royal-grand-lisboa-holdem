class_name SeatPodView
extends Control

## Anchor at the centre of an opponent portrait or at the midpoint of our cards.
signal sit_requested(seat_index: int)
signal add_bot_requested(seat_index: int)
signal bot_clicked(seat_view: Dictionary)
signal hero_chips_clicked

const Style := preload("res://scripts/ui/Lounge.gd")
const Portrait := preload("res://scripts/ui/TablePortrait.gd")
var seat_index: int
var _seat_data := {}
var _is_hero := false
var _is_winner := false
var _portrait := Portrait.new()
var _plate := Button.new()
var _name := Style.label("",13)
var _chips := Style.label("",16)
var _money := ChipStackView.new()
var _role := Style.label("",10,Color("#101813"))
var _badge := Style.label("",10,Style.GOLD)
var _action := Style.label("",12,Style.GOLD)
var _hand := Style.label("",16,Style.GOLD)
var _winner := Style.label("",16,Style.GOLD)
var _cards: Array[PlayingCardView] = []
var _empty_label := Style.label("",13,Style.MUTED)
var _empty := Button.new()
var _content := Control.new()
var _can_sit := false

func _init(idx: int = 0) -> void:
	seat_index = idx
	mouse_filter = MOUSE_FILTER_IGNORE
	_content.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_empty)
	_empty.add_child(_empty_label)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_empty_label,-13,50,76,21)
	add_child(_content)
	_empty.focus_mode = FOCUS_NONE
	_empty.size = Vector2(49,49)
	_empty.position = Vector2(-24,-24)
	_empty.add_theme_font_override("font",UiTheme.font_ui())
	_empty.pressed.connect(func():
		AudioManager.play_sfx("click")
		if _can_sit:
			sit_requested.emit(seat_index)
		else:
			add_bot_requested.emit(seat_index))
	_plate.flat = true
	_plate.focus_mode = FOCUS_NONE
	_plate.pressed.connect(func():
		AudioManager.play_sfx("click")
		if _is_hero:
			hero_chips_clicked.emit()
		else:
			bot_clicked.emit(_seat_data))
	_money.bankroll = true
	_content.add_child(_portrait)
	_content.add_child(_plate)
	_content.add_child(_money)
	for i in 2:
		var card := PlayingCardView.new()
		_cards.append(card)
		_content.add_child(card)
	# Remove excess vertical font metrics, keeping glyphs at full size.
	var compact := FontVariation.new()
	compact.base_font = UiTheme.font_ui()
	compact.spacing_top = -3
	compact.spacing_bottom = -3
	for label in [_name,_chips,_role,_badge,_hand,_action,_winner]:
		label.add_theme_font_override("font",compact)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override("font_shadow_color",Color("#000000bb"))
		label.add_theme_constant_override("shadow_offset_y",1)
		_content.add_child(label)
	_role.add_theme_stylebox_override("normal",UiTheme.make_panel(Color("#d4dfdc"),Color.TRANSPARENT,9,0,1,0))
	_role.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	_badge.add_theme_stylebox_override("normal",UiTheme.make_panel(Color("#080a09cc"),Style.LINE,5,1,1,0))

func _place(node: Control, x: float, y: float, w: float, h: float) -> void:
	node.size = Vector2(w,h)
	node.position = Vector2(x,y)

func update_seat(seat_view: Variant, snap: Dictionary, hero: bool, win_amount: int,
		best_ids: Array, can_sit: bool, host: bool, four_color: bool, side: String) -> void:
	_is_hero = hero
	_can_sit = can_sit
	_is_winner = win_amount > 0
	_content.visible = seat_view is Dictionary
	_empty.visible = not _content.visible and (can_sit or (host and snap.street=="waiting"))
	if not _content.visible:
		_seat_data = {}
		queue_redraw()
		_empty.text = "+"
		_empty_label.text = "入座" if can_sit else "添加 AI"
		_empty.accessibility_name = ("入座" if can_sit else "添加机器人")+" %d" % (seat_index+1)
		_empty.add_theme_font_size_override("font_size",22)
		for state in ["normal","hover","pressed"]:
			_empty.add_theme_stylebox_override(state,UiTheme.make_panel(Color("#101e1899"),Style.GOLD if can_sit else Color("#ffffff60"),25,1,0,0))
		return
	_seat_data = seat_view
	var street := str(snap.street)
	var status := str(seat_view.get("status",""))
	var acting := snap.get("actingSeat") != null and int(snap.actingSeat) == seat_index
	var folded := status == "folded"
	var online := bool(seat_view.get("connected",true))
	var bot := bool(seat_view.get("isBot",false))
	var id := int(seat_view.get("characterId",0))
	var player := str(seat_view.get("name","玩家"))
	var money := int(seat_view.get("chips",0))
	var pending := int(seat_view.get("pendingRebuy",0))
	var tag := ""
	if not online:
		tag = "断线"
	elif folded:
		tag = "弃牌"
	elif status == "busted":
		tag = "补码"
	elif status == "waiting_next_hand" and street != "waiting":
		tag = "下手"
	elif status == "allin" and street!="showdown":
		tag = "全下"
	var last: Variant = seat_view.get("lastAction")
	if not tag and last is Dictionary and last.type == "check" and not acting and street in ["preflop","flop","turn","river"]:
		tag = "过牌"
	var tone := 1.0 if acting or _is_winner or snap.get("actingSeat") == null else .83
	_portrait.visible = true
	_portrait.select(id,acting or _is_winner)
	_portrait.modulate = Color.WHITE * (.50 if folded or not online else tone)
	_portrait.modulate.a = 1
	_plate.disabled = not (hero or (host and bot))
	_plate.mouse_filter = MOUSE_FILTER_IGNORE if _plate.disabled else MOUSE_FILTER_STOP
	_plate.accessibility_name = player + (" 补充筹码" if hero else " 调整机器人")
	_plate.tooltip_text = player+"　"+Style.amount(money)
	_name.text = player
	if tag:
		var limit := 4 if hero else 3
		_name.text = (player.left(limit)+"…" if player.length()>limit else player)+" "+tag
	_name.add_theme_font_size_override("font_size",15 if hero else (11 if _name.text.length()>6 else 13))
	_name.add_theme_color_override("font_color",Style.GOLD if acting or _is_winner else Style.IVORY)
	_chips.text = Style.amount(money)
	_name.modulate = Color(.76,.76,.76) if folded else Color.WHITE
	_chips.modulate = _name.modulate
	_role.text = ""
	for key in ["dealerSeat","sbSeat","bbSeat"]:
		if snap.get(key) != null and int(snap[key]) == seat_index:
			_role.text = {"dealerSeat":"D","sbSeat":"SB","bbSeat":"BB"}[key]
			break
	if snap.get("dealerSeat")==seat_index and snap.get("sbSeat")==seat_index:
		_role.text = "D/SB"
	_role.visible = not _role.text.is_empty()
	_badge.text = "主" if seat_view.get("isHost",false) else ""
	if bot:
		_badge.text = Characters.bot_level_label(str(seat_view.get("bot",{}).get("level","normal"))).left(1)
	elif not _badge.text:
		_badge.text = str(Characters.get_avatar(int(seat_view.get("avatarId",0))).glyph)
	_badge.visible = not _badge.text.is_empty()
	_money.visible = hero and money > 0
	_winner.visible = _is_winner
	_winner.text = "+"+Style.amount(win_amount)
	_hand.text = _hand_text(snap,street,folded)
	_hand.visible = not _hand.text.is_empty()
	_action.text = ""
	if pending:
		_action.text = "待补 +"+Style.amount(pending)
	if street=="waiting" and bot:
		var role := str(Characters.get_fighter(id).name)
		_action.text = "AI · "+(Characters.bot_level_label(seat_view.bot.level) if player.begins_with(role) else role)
		_badge.hide()
	if street=="waiting" and hero and _badge.text=="主":
		_badge.text = "房主"
	_action.visible = not _action.text.is_empty()
	Style.fit_label(_chips,108 if hero else 90,18 if hero else 14)
	Style.fit_label(_winner,108 if hero else 90,16 if hero else 13)
	Style.fit_label(_hand,222 if hero else 92,16 if hero else 12)
	Style.fit_label(_action,104 if hero else 90,12)
	if hero:
		_place(_portrait,-189,-59,94,94)
		_place(_plate,73,-25,110,85)
		_place(_name,-204,36,124,23)
		_place(_badge,-202,-58,34 if _badge.text=="房主" else 18,17)
		_place(_role,-124,-58,34,17)
		_money.set_stack(money,int(snap.config.bigBlind),22)
		_money.position = Vector2(127-_money.size.x*.5,-12)
		_place(_chips,72,17,110,29)
		_place(_hand,-111,-94,222,25)
		_place(_action,75,46,104,22)
		_place(_winner,72,-68,112,25)
	elif side=="center":
		_place(_portrait,-83,-25,50,50)
		_place(_badge,-88,-26,18,16)
		_place(_role,-52,-26,32,17)
		_place(_name,-29,-21,92,21)
		_place(_chips,-29,1,92,23)
		_place(_plate,-86,-27,154,56)
		_place(_winner,-14,-44,90,20)
		_place(_hand,-46,27,92,18)
		_place(_action,-46,27,92,18)
		_action.visible = _action.visible and not _hand.visible
	else:
		# Each rail owns 92 units. At reveal, put the two cards beside
		# the face within that rail, leaving the central board clear.
		var left := side=="left"
		var revealed: bool = seat_view.get("cards") is Array and seat_view.cards.size()==2
		var top := 13 if revealed else 26
		if revealed:
			_place(_portrait,-45 if left else 7,-25,38,38)
			_place(_role,-46 if left else 13,-3,32,16)
			if _role.visible: _badge.hide()
			_place(_badge,-46 if left else 30,-3,16,16)
		else:
			_place(_portrait,-24.5,-24.5,49,49)
			_place(_role,10,-28,32 if _role.text=="D/SB" else 23,17)
			_place(_badge,-34,-26,16,16)
		_place(_plate,-46,-28,92,98)
		_place(_name,-46,top,92,17)
		_place(_chips,-46,top+17,92,18)
		_place(_winner,-46,top+35,92,16)
		_place(_hand,-46,top+35+(16 if _is_winner else 0),92,16)
		_place(_action,-46,top+35,92,17)
		_action.visible = _action.visible and not (_is_winner or _hand.visible)
	_set_cards(seat_view,street,folded,best_ids,four_color,side)
	queue_redraw()

func _draw() -> void:
	if not _content.visible:
		return
	if _is_hero:
		draw_style_box(UiTheme.make_panel(Color("#00000099"),Color.TRANSPARENT,6,0,0,0),_name.get_rect())
		if GameState.is_my_turn():
			draw_line(Vector2(-162,60),Vector2(-122,60),Style.GOLD,2)
	else:
		if GameState.get_my_seat().is_empty() and seat_index==0:
			return
		draw_style_box(UiTheme.make_panel(Color("#00000066"),Color.TRANSPARENT,5,0,0,0),Rect2(-46,_name.position.y,92,35))

func _set_cards(seat: Dictionary, street: String, folded: bool, best_ids: Array, four_color: bool, side: String) -> void:
	var pair: Variant = seat.get("cards")
	var shown: bool = pair is Array and pair.size() == 2
	var showdown := street == "showdown"
	for i in 2:
		var card := _cards[i]
		card.visible = shown or (seat.get("hasCards",false) and not folded)
		if not card.visible:
			continue
		if _is_hero:
			card.set_card_size(Vector2(63,100))
			card.position = Vector2(-64+i*65,-50)
			card.rotation_degrees = -10 if i == 0 else 11
		elif side=="center":
			card.set_card_size(Vector2(24,36) if shown else Vector2(11,17))
			card.position = Vector2(64+i*26,-16) if shown else Vector2(62+i*7,-8)
			card.rotation_degrees = 0 if shown else -12
		elif shown:
			card.set_card_size(Vector2(24,36))
			card.position = Vector2((-4 if side=="left" else -46)+i*26,-24)
			card.rotation = 0
		else:
			card.set_card_size(Vector2(10,15))
			card.position = Vector2(-32+i*6,10-i)
			card.rotation_degrees = -13
		var hi: bool = shown and showdown and best_ids.has(pair[i].id)
		card.set_card(pair[i] if shown else null,hi,folded or (shown and showdown and not best_ids.is_empty() and not hi),shown,four_color)

func _hand_text(snap: Dictionary, street: String, folded: bool) -> String:
	if folded or (not _is_hero and street != "showdown"):
		return ""
	var ev: Variant = snap.get("myEvaluatedHand") if _is_hero else _seat_data.get("evaluatedHand")
	if not ev is Dictionary:
		return ""
	var detail := str(ev.get("detailName",ev.get("categoryName","")))
	var category := str(ev.get("categoryName",""))
	if _is_hero and category and category not in detail and (snap.communityCards.size() >= 3 or category=="口袋对子"):
		detail = category+" · "+detail
	if street == "showdown" and snap.get("showdownResults") is Array:
		var revealed := false
		for pot in snap.showdownResults:
			for winner in pot.winners:
				revealed = revealed or winner.get("hand") is Dictionary
				if pot.winners.size()>1 and winner.playerId == _seat_data.id:
					return "平 · "+detail
		if revealed:
			return ("胜 · " if _is_winner else "负 · ")+detail
	return detail
