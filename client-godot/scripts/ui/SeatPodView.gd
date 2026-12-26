class_name SeatPodView
extends Control

## Anchor at the centre of an opponent portrait or at the midpoint of our cards.
signal face_swapped(player_id: String)
signal sit_requested(seat_index: int)
signal add_bot_requested(seat_index: int)
signal bot_clicked(seat_view: Dictionary)
signal player_clicked(account_id: String)
signal hero_chips_clicked

const Style := preload("res://scripts/ui/Lounge.gd")
const Focus := preload("res://scripts/ui/ShowdownFocus.gd")
const Portrait := preload("res://scripts/ui/TablePortrait.gd")
# Empty seats have two fixed borders. The panels are immutable after creation.
static var _empty_panels := {}
var seat_index: int
var _seat_data := {}
var _is_hero := false
var _is_winner := false
var _settled := false
var _portrait := Portrait.new()
var _profile_hit := Button.new()
var _hold_timer := Timer.new()
var _held := false
var _plate := Button.new()
var _name := Style.label("",13)
var _chips := Style.label("",16)
var _money := ChipStackView.new()
var _role := Style.label("",11,Style.IVORY)
var _badge := Style.label("",10,Style.GOLD)
var _action := Style.label("",12,Style.GOLD)
var _hand := Style.label("",16,Style.GOLD)
var _winner := Style.label("",16,Style.GOLD)
var _cards: Array[PlayingCardView] = []
var _empty_label := Style.label("",13,Style.MUTED)
var _empty := Button.new()
var _content := Control.new()
var _can_sit := false
var _flip: Tween
var _money_motion: Tween
var _pending_face: Callable
var _face_key := ""
var _hand_key := ""

func _init(idx: int = 0) -> void:
	seat_index = idx
	mouse_filter = MOUSE_FILTER_IGNORE
	_content.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_empty)
	_empty.add_child(_empty_label)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_empty_label,-13,50,76,21)
	add_child(_content)
	_content.draw.connect(_draw_turn_marker)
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
	_plate.button_down.connect(func():
		AudioManager.play_sfx("chip" if _is_hero else "click")
		if _is_hero and not GameState.is_fast():
			if _money_motion: _money_motion.kill()
			_money.pivot_offset = _money.size*.5
			_money.scale = Vector2(.91,.91)
			_money_motion = _money.create_tween()
			_money_motion.tween_property(_money,"scale",Vector2.ONE,.14)
	)
	_plate.pressed.connect(func():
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
	_profile_hit.flat = true
	_profile_hit.focus_mode = FOCUS_NONE
	_hold_timer.one_shot = true
	_hold_timer.wait_time = 0.2
	add_child(_hold_timer)
	_profile_hit.button_down.connect(func():
		_held = false
		if _is_hero and not VoiceChat.hands_free: _hold_timer.start())
	_hold_timer.timeout.connect(func():
		if _is_hero and _profile_hit.is_pressed() and _profile_hit.is_visible_in_tree():
			_held = true
			VoiceChat.hold(true))
	_profile_hit.button_up.connect(_release_voice)
	_profile_hit.visibility_changed.connect(func():
		if not _profile_hit.is_visible_in_tree(): _release_voice())
	_profile_hit.pressed.connect(func():
		if not _held and _seat_data.has("accountId"): player_clicked.emit(str(_seat_data.accountId)))
	VoiceChat.changed.connect(func():
		# A hold begun on a previous channel must not open a newly
		# connected mic or turn into a profile tap on release.
		if not _hold_timer.is_stopped():
			_hold_timer.stop()
			_held = true
		_portrait.set_mic(_is_hero and VoiceChat.transmitting))
	_content.add_child(_profile_hit)
	for label in [_role,_badge,_name,_chips]:
		label.add_theme_color_override("font_outline_color",Color("#000000b0"))
		label.add_theme_constant_override("outline_size",2)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_release_voice()


func _release_voice() -> void:
	_hold_timer.stop()
	if _held: VoiceChat.hold(false)


func _exit_tree() -> void:
	_release_voice()


func _place(node: Control, x: float, y: float, w: float, h: float) -> void:
	node.size = Vector2(w,h)
	node.position = Vector2(x,y)

func reset_motion() -> void:
	if _flip: _flip.kill()
	if _money_motion: _money_motion.kill()
	_pending_face = Callable()
	_content.scale = Vector2.ONE
	_money.scale = Vector2.ONE
	_portrait.emphasize(0.0)
	_hand_key = ""
	for card in _cards:
		card.set_card(null)


func update_seat(seat_view: Variant, snap: Dictionary, hero: bool, win_amount: int,
		best_ids: Array, can_sit: bool, host: bool, four_color: bool, side: String) -> void:
	# Flip the whole seat at once. Only the server can supply a public pair.
	var dealt: bool = seat_view is Dictionary and seat_view.get("status") != "folded" and (seat_view.get("hasCards",false) or _cards_shown(seat_view))
	var result := not hero and dealt and str(snap.street) == "showdown"
	var face := "seat"
	if result: face = "front" if _cards_shown(seat_view) else "back"
	var hand := str([snap.get("roomCode"),snap.get("handNumber"),seat_view.get("id"),side]) if seat_view is Dictionary else ""
	var render := _render_seat.bind(seat_view,snap,hero,win_amount,best_ids,can_sit,host,four_color,side,result)
	var changed := hand != _hand_key or face != _face_key
	if changed or not GameState.table_motion_enabled():
		if _money_motion and GameState.is_fast():
			_money_motion.kill()
			_money.scale = Vector2.ONE
		if _flip: _flip.kill()
		_content.scale = Vector2.ONE
		_pending_face = Callable()
		if result and hand == _hand_key and GameState.table_motion_enabled() and is_visible_in_tree():
			_flip = create_tween().set_trans(Tween.TRANS_SINE)
			_flip.tween_property(_content,"scale:x",.02,.13).set_ease(Tween.EASE_IN)
			_flip.tween_callback(_swap_face)
			_flip.tween_property(_content,"scale:x",1.0,.19).set_ease(Tween.EASE_OUT)
			_pending_face = render
	_hand_key = hand
	_face_key = face
	if _pending_face.is_valid():
		# A fresh snapshot may arrive before the midpoint.
		_pending_face = render
	else:
		render.call()

func _swap_face() -> void:
	_pending_face.call()
	_pending_face = Callable()
	face_swapped.emit(str(_seat_data.get("id","")))

func _render_seat(seat_view: Variant, snap: Dictionary, hero: bool, win_amount: int,
		best_ids: Array, can_sit: bool, host: bool, four_color: bool, side: String, result: bool) -> void:
	if _is_hero and not hero: _release_voice()
	_is_hero = hero
	_portrait.set_mic(hero and VoiceChat.transmitting)
	_can_sit = can_sit
	_is_winner = win_amount > 0
	_settled = snap.street == "showdown"
	_content.visible = seat_view is Dictionary
	_empty.visible = not _content.visible and (can_sit or (host and snap.street=="waiting"))
	if not _content.visible:
		_seat_data = {}
		_content.queue_redraw()
		var title := "入座" if can_sit else "添加 AI"
		if _empty_label.text == title: return
		_empty.text = "+"
		_empty_label.text = title
		_empty.accessibility_name = ("入座" if can_sit else "添加机器人")+" %d" % (seat_index+1)
		_empty.add_theme_font_size_override("font_size",22)
		if not _empty_panels.has(can_sit):
			_empty_panels[can_sit] = UiTheme.make_panel(Color("#101e1899"),Style.GOLD if can_sit else Color("#ffffff60"),25,1,0,0)
		for state in ["normal","hover","pressed"]:
			_empty.add_theme_stylebox_override(state,_empty_panels[can_sit])
		return
	_seat_data = seat_view
	var street := str(snap.street)
	var status := str(seat_view.get("status",""))
	var acting := snap.get("actingSeat") != null and int(snap.actingSeat) == seat_index
	var folded := status == "folded"
	var folded_seat := folded and _settled and not hero
	_content.modulate = Color(.74,.74,.74) if folded_seat else Color.WHITE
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
	if not tag and last is Dictionary and not acting and street in ["preflop","flop","turn","river"]:
		tag = {"check":"过牌", "call":"跟注", "raise":"加注", "bet":"下注"}.get(last.get("displayType", last.get("type")), "")
	var tone := 1.0 if acting or _is_winner or snap.get("actingSeat") == null else .83
	_plate.show()
	_name.show()
	_chips.show()
	_portrait.visible = true
	_portrait.select(id,_is_winner if _settled else acting,_settled)
	_portrait.modulate = Color.WHITE if folded_seat or _is_winner else Color.WHITE * (.50 if folded or not online else tone)
	_portrait.modulate.a = 1
	_plate.disabled = not (hero or (host and bot))
	_plate.mouse_filter = MOUSE_FILTER_IGNORE if _plate.disabled else MOUSE_FILTER_STOP
	_plate.accessibility_name = player + (" 补充筹码" if hero else " 调整机器人")
	_plate.tooltip_text = player+"　"+Style.amount(money)
	# Publish each label once. Intermediate values cause extra shaping
	# and minimum-size changes during a turn or a seat swap.
	var caption := player
	if tag:
		var limit := 4 if hero else 3
		caption = (player.left(limit)+"…" if player.length()>limit else player)+" "+tag
	_name.text = caption
	var name_size := 14 if hero else (12 if caption.length()>6 else 13)
	if _name.get_theme_font_size("font_size") != name_size:
		_name.add_theme_font_size_override("font_size",name_size)
	var color := Style.GOLD if acting or _is_winner else Style.IVORY
	if _name.get_theme_color("font_color") != color:
		_name.add_theme_color_override("font_color",color)
	_chips.text = Style.amount(money)
	_name.modulate = Color(.76,.76,.76) if folded and not folded_seat else Color.WHITE
	_chips.modulate = _name.modulate
	var position_tag := ""
	for key in ["dealerSeat","sbSeat","bbSeat"]:
		if snap.get(key) != null and int(snap[key]) == seat_index:
			position_tag = {"dealerSeat":"D","sbSeat":"SB","bbSeat":"BB"}[key]
			break
	if snap.get("dealerSeat")==seat_index and snap.get("sbSeat")==seat_index:
		position_tag = "D/SB"
	_role.text = position_tag
	_role.visible = not position_tag.is_empty()
	var badge := "主" if seat_view.get("isHost",false) else ""
	if bot:
		badge = Characters.bot_level_label(str(seat_view.get("bot",{}).get("level","normal"))).left(1)
	if street=="waiting" and hero and badge=="主": badge = "房主"
	_badge.text = badge
	_badge.visible = not badge.is_empty() and not (street=="waiting" and bot)
	_money.visible = hero and money > 0
	_winner.visible = _is_winner
	_winner.text = "+"+Style.amount(win_amount)
	_winner.accessibility_name = player+"，派彩 "+Style.amount(win_amount)
	_hand.text = _hand_text(snap,street,folded)
	_hand.visible = not _hand.text.is_empty()
	var action_text := "待补 +"+Style.amount(pending) if pending else ""
	if street=="waiting" and bot:
		var role := str(Characters.get_fighter(id).name)
		action_text = "AI · "+(Characters.bot_level_label(seat_view.bot.level) if player.begins_with(role) else role)
	_action.text = action_text
	_action.visible = not action_text.is_empty()
	Style.fit_label(_chips,108 if hero else 94,18 if hero else 15)
	if not (result and _is_winner):
		_winner.scale.x = 1.0
		_hand.scale.x = 1.0
		Style.fit_label(_winner,108 if hero else 90,16 if hero else 13)
		Style.fit_label(_hand,222 if hero else 92,15 if hero else 13)
	Style.fit_label(_action,104 if hero else 90,12)
	if hero:
		_place(_portrait,-189,-59,94,94)
		_place(_plate,73,-25,110,85)
		_place(_name,-204,36,124,23)
		_place(_badge,-202,-58,34 if _badge.text=="房主" else 18,17)
		_place(_role,-124,-58,34,17)
		_money.set_stack(money,22)
		_money.position = Vector2(127-_money.size.x*.5,-12 if pending else 8)
		_place(_chips,72,31,110,29)
		_place(_hand,-111,-94,222,25)
		_place(_action,75,10,104,20)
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
		# Each rail owns 96 units. At reveal, put the two cards beside
		# the face within that rail, leaving the central board clear.
		var left := side=="left"
		var revealed := not folded and _cards_shown(seat_view)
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
		_place(_plate,-48,-28,96,98)
		_place(_name,-48,top,96,19)
		_place(_chips,-48,top+19,96,20)
		_place(_winner,-46,top+39,92,16)
		_place(_hand,-46,top+39+(16 if _is_winner else 0),92,16)
		_place(_action,-46,top+39,92,17)
		_action.visible = _action.visible and not (_is_winner or _hand.visible)
	_profile_hit.visible = not bot and not str(seat_view.get("accountId", "")).is_empty()
	_profile_hit.accessibility_name = player + " 玩家主页"
	_profile_hit.size = _portrait.size.max(Vector2(44, 44))
	_profile_hit.position = _portrait.get_rect().get_center() - _profile_hit.size * .5
	if result:
		for node in [_profile_hit,_plate,_name,_chips,_role,_badge,_action]:
			node.hide()
		var top := _result_top(side) + PlayingCardView.BOARD_SIZE.y + 5
		_portrait.visible = _is_winner
		_hand.visible = _hand.visible and _cards_shown(seat_view)
		if _is_winner:
			_place_prize(side, top)
		else:
			_place(_hand,-46,top,92,16)
	_set_cards(seat_view,street,folded,best_ids,four_color,side,result)
	_content.queue_redraw()


func _place_prize(side: String, top: float) -> void:
	# The gold rim extends 4.3 units outside the face. Keep it below both
	# full-size cards and inside the rail even at the nine-seat spacing.
	const COLUMN := 60.0
	var amount := Style.fit_label(_winner,COLUMN,14)
	if amount > COLUMN:
		_winner.text = _winner.text.replace(",","")
		amount = Style.fit_label(_winner,COLUMN,14)
	var detail := 0.0
	if _hand.visible:
		detail = Style.fit_label(_hand,COLUMN,13)
		if detail > COLUMN:
			_hand.text = _hand.text.replace(" · ","").replace(" ","")
			detail = Style.fit_label(_hand,COLUMN,13)
	var width := minf(COLUMN,ceilf(maxf(amount,detail)) + 1)
	var x := -(34 + width) * .5 + (1 if side == "left" else (-1 if side == "right" else 0))
	_place(_portrait,x+4.5,top+6,24,24)
	# Keep the last glyph even for "平10高同花顺" (62 units at 10 px).
	_place(_winner,x+34,top if _hand.visible else top+9,maxf(width,amount),18)
	_place(_hand,x+34,top+18,maxf(width,detail),18)
	_winner.scale.x = width / _winner.size.x
	_hand.scale.x = width / _hand.size.x


func _draw_turn_marker() -> void:
	if _is_hero and _content.visible and GameState.is_my_turn():
		_content.draw_line(Vector2(-162,60),Vector2(-122,60),Style.GOLD,2)

func _cards_shown(seat: Dictionary) -> bool:
	return seat.get("cards") is Array and seat.cards.size() == 2

func _result_top(side: String) -> float:
	return -54.0 if side == "center" else -21.0

func _set_cards(seat: Dictionary, street: String, folded: bool, best_ids: Array, four_color: bool, side: String, result: bool) -> void:
	var pair: Variant = seat.get("cards")
	var shown := (_is_hero or not folded) and _cards_shown(seat)
	var showdown := street == "showdown"
	for i in 2:
		var card := _cards[i]
		card.visible = result or shown or (seat.get("hasCards",false) and not folded)
		if not card.visible:
			continue
		if result:
			card.set_card_size(PlayingCardView.BOARD_SIZE)
			card.position = Vector2(-card.size.x-2 if i==0 else 2,_result_top(side))
			card.rotation = 0
		elif _is_hero:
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
			card.set_card_size(Vector2(11,17))
			card.position = Vector2(-32+i*7,8-i)
			card.rotation_degrees = -13
		var hi: bool = shown and showdown and best_ids.has(pair[i].id)
		var dim := folded and not showdown
		card.set_card(pair[i] if shown else null,hi,dim,shown and not result,four_color)
		if showdown and not _is_winner:
			card.modulate = Color(.84,.84,.84)

func _hand_text(snap: Dictionary, street: String, folded: bool) -> String:
	if folded or (not _is_hero and street != "showdown"):
		return ""
	var ev: Variant = snap.get("myEvaluatedHand") if _is_hero else _seat_data.get("evaluatedHand")
	if not ev is Dictionary:
		return ""
	var detail := Focus.hand_label(ev)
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
			var prefix := ("胜 · " if _is_winner else "负 · ")
			if not _is_hero and detail.length() > 5:
				prefix = "胜 " if _is_winner else "负 "
			return prefix+detail
		return ""
	return detail
