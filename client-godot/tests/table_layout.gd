extends Node

# Synthetic worst case: every seat has a bet, then every seat wins a pot.
var table := TableView.new()

func sample(n: int, street: String, watching: bool, pots: int) -> void:
	var pair := [{"id":"As","rank":14,"suit":"spades"},{"id":"Kh","rank":13,"suit":"hearts"}]
	var hand := {"categoryName":"两对","detailName":"两对 · A与K","bestFiveIds":["As","Ac","Kh","Kd","Qh"]}
	var sd := street=="showdown"
	var s := {"config":{"maxPlayers":n,"smallBlind":10,"bigBlind":20,"initialChips":1000,"actionSeconds":30},
		"roomCode":"123456","street":street,"handNumber":123,"mySeatIndex":null if watching else 0,
		"dealerSeat":1,"sbSeat":2%n,"bbSeat":3%n,"seats":[],"pots":[],"totalPot":12345678,
		"communityCards":[{"id":"Ac","rank":14,"suit":"clubs"},{"id":"Kd","rank":13,"suit":"diamonds"},
			{"id":"Qh","rank":12,"suit":"hearts"},{"id":"9s","rank":9,"suit":"spades"},
			{"id":"4c","rank":4,"suit":"clubs"}],"myEvaluatedHand":hand,
		"actingSeat":1 if street=="river" else null,"showdownResults":[]}
	if street=="river":
		s.turnDeadline = int(Time.get_unix_time_from_system()*1000)+30000
		s.turnDurationMs = 30000
	if sd: s.nextHandAt = int(Time.get_unix_time_from_system()*1000)+3000
	for i in n:
		var player := {"name":"这是一位昵称非常长的玩家"+str(i),"id":str(i),"seatIndex":i,"characterId":i%5,
			"status":"active","hasCards":street!="waiting","chips":12345678,"betThisStreet":1234567,
			"totalBetThisHand":1234567,"lastAction":{"type":"raise"}}
		player.avatarId = AvatarBadge.compose("龙腾四海".left(1+i%4),i%4,i%6)
		if i == 2: player.avatarId = 3 # Legacy badges must also stay off the table.
		player.totalBuyIn = 1000
		player.accountId = str(100+i)
		player.isHost = i == 0
		if n%2==0:
			player.name = "玩家"+str(i)
			player.chips = 1200
		if street=="waiting" and i>0:
			player.isBot = true
			player.bot = {"level":"normal"}
		if street=="turn": player.status = "allin"
		if sd or street=="turn" or (i==0 and not watching and street!="waiting"):
			player.cards = pair
			player.evaluatedHand = hand
		s.seats.append(player)
		if sd:
			s.showdownResults.append({"winners":[{"playerId":str(i),"amount":12345678,"hand":hand,"playerName":player.name}]})
	for i in pots:
		s.pots.append({"amount":1234567,"label":"主池" if i==0 else "边池"+str(i),"eligiblePlayerIds":[]})
	GameState.snapshot = s
	table._on_snapshot_updated(s)
	await get_tree().process_frame
	await get_tree().process_frame

var failures := 0
var boxes := {}
var scenario := ""
func record(id: String, node: Control, margin := 0.0) -> void:
	if not node.is_visible_in_tree(): return
	var rect := node.get_global_rect().grow(margin * table._stage_area.scale.x)
	if not table._stage_area.get_global_rect().grow(0.5).encloses(rect):
		if failures<10: print(scenario," outside table ",id,rect)
		failures += 1
	for other in boxes:
		if rect.grow(-0.2).intersects(boxes[other]):
			if failures<10: print(scenario," ",id,rect," touches ",other,boxes[other])
			failures += 1
	boxes[id] = rect

func verify_pot_center() -> void:
	var left := table._pot_title.get_global_rect().position.x
	var right := table._pot_lbl.get_global_rect().end.x
	assert(absf((left+right)*0.5-table._board_row.get_global_rect().get_center().x) <= 1.0)

func verify() -> void:
	assert(table._status_pill.get_theme_stylebox("panel") is StyleBoxEmpty)
	boxes.clear()
	if table._pot_pill.visible:
		verify_pot_center()
		assert(table._pot_chips.amount==GameState.snapshot.totalPot)
		assert(table._pot_lbl.text=="12,345,678")
		assert(table._pot_pill.size.x<=216)
		assert(table._pot_button.size.x>=170)
	record("board",table._board_row)
	record("pot",table._pot_pill)
	record("summary",table._pool_summary)
	record("status",table._status_pill)
	record("bar",table._time_bar)
	record("watch",table._watch)
	record("hint",table._watch_hint)
	record("waiting",table._waiting_box)
	for i in table._seat_pods.size():
		var seat := table._seat_pods[i]
		record("name%d"%i,seat._name)
		record("chips%d"%i,seat._chips)
		record("action%d"%i,seat._action)
		record("winner%d"%i,seat._winner)
		record("hand%d"%i,seat._hand)
		if seat._content.is_visible_in_tree():
			if GameState.snapshot.street == "showdown" and not seat._is_hero:
				assert(not seat._name.visible and not seat._chips.visible and not seat._profile_hit.visible)
				assert(seat._cards.all(func(card): return card.visible and card.face_up and card.size == PlayingCardView.BOARD_SIZE))
				assert(seat._portrait.is_visible_in_tree() and seat._portrait.highlighted)
				assert(seat._portrait.fighter == seat._seat_data.characterId and seat._portrait.face != null)
				assert(seat._portrait.size.x >= 24 and seat._portrait.size.x == seat._portrait.size.y)
				assert(seat._winner.is_visible_in_tree() and seat._winner.text == "+12,345,678")
			else:
				assert(seat._portrait.is_visible_in_tree() and seat._portrait.fighter == seat._seat_data.characterId)
			assert(not seat._content.get_children().any(func(node): return node is AvatarBadge))
			if not seat._seat_data.get("isBot",false) and not seat._seat_data.isHost:
				assert(not seat._badge.visible)
		record("portrait%d"%i,seat._portrait,4.3 if seat._is_winner and not seat._is_hero else 0.0)
		record("bankroll%d"%i,seat._money)
		if i!=0 or GameState.snapshot.mySeatIndex==null:
			for j in 2:
				if seat._cards[j].face_up:
					record("card%d-%d"%[i,j],seat._cards[j])

func _mouse_button(point: Vector2, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.position = point
	get_viewport().push_input(click, true)


func tap(point: Vector2) -> void:
	_mouse_button(point,true)
	_mouse_button(point,false)
	await get_tree().process_frame


func verify_runout_row() -> void:
	await sample(4,"turn",false,2)
	var s := GameState.snapshot
	var dock := table._action_dock
	var row := dock._runout
	var logs := row.get_child(0) as Button
	var pools := row.get_child(1) as Button
	assert(row.is_visible_in_tree() and not dock._options.visible)
	assert(logs.text == "回合日志" and pools.text == "底池明细")
	assert(logs.size.y >= 44 and pools.size.y >= 44)
	var point := pools.get_global_rect().get_center()
	_mouse_button(point,true)
	assert(pools.is_pressed())
	s.pots[0].eligiblePlayerIds = ["0","1"]
	s.pots[1].eligiblePlayerIds = ["1"]
	table._on_snapshot_updated(s)
	_mouse_button(point,false)
	assert(not table._sheet.visible and not pools.is_pressed())
	assert(table._pool_summary.is_visible_in_tree() and table._pool_summary.text == "主池 2 人　·　边池 1 人")
	assert(not dock._info_lbl.visible)
	assert(row.get_child(0) == logs and row.get_child(1) == pools)
	await tap(point)
	assert(table._sheet.visible and table._panels.current == "pools")
	await sample(4,"showdown",false,2)
	assert(not table._sheet.visible and not row.visible and dock._options.visible)
	assert(dock._options.get_child(-1).text == "查看结算")
	pools.pressed.emit()
	assert(not table._sheet.visible)

	await sample(4,"turn",false,1)
	s = GameState.snapshot
	NetworkClient.room_recovering = true
	NetworkClient.link_changed.emit()
	table._on_snapshot_updated(s)
	assert(not row.visible and dock._options.get_child_count() == 0)
	NetworkClient.confirm_room()
	assert(not row.visible)
	table._on_snapshot_updated(s)
	await get_tree().process_frame
	await tap(logs.get_global_rect().get_center())
	assert(table._sheet.visible and table._panels.current == "log")
	table._sheet.close_sheet(true)
	_mouse_button(point,true)
	assert(pools.is_pressed())
	s.mySeatIndex = null
	s.seats[3] = null
	table._on_snapshot_updated(s)
	_mouse_button(point,false)
	assert(not table._sheet.visible and not row.visible)
	var sit := dock._options.get_child(1) as Button
	assert(sit.text == "选择空位" and not sit.disabled and sit != pools)


func verify_layout_reuse() -> void:
	await sample(4,"waiting",true,0)
	var s := GameState.snapshot
	var previous_player_id := GameState.my_player_id
	var player: Dictionary = s.seats[3]
	s.seats[2] = null
	s.seats[3] = null
	table._status_lbl.text = "第一行"
	table._on_snapshot_updated(s)
	var pod := table._seat_pods[3]
	var sit := pod._empty.get_theme_stylebox("normal")
	assert(pod._empty.visible and pod._empty.accessibility_name == "入座 4")
	assert(table._seat_pods[2]._empty.get_theme_stylebox("pressed") == sit)
	var key := table._layout_key
	var y := table._status_wrap.position.y
	s.config.bigBlind = 60
	table._status_lbl.text = "第一行\n第二行"
	table._on_snapshot_updated(s)
	assert(is_same(key,table._layout_key) and pod._empty.get_theme_stylebox("normal") == sit)
	assert(table._compact_blinds.text == "盲注 10/60")
	assert(is_equal_approx(table._status_wrap.position.y,y-26))
	table._status_lbl.text = ""

	GameState.my_player_id = "0"
	s.hostId = "0"
	s.mySeatIndex = 0
	table._on_snapshot_updated(s)
	var hero := table._seat_pods[0].position
	assert(hero.x == 213 and table._seat_pods[0]._is_hero)
	assert(pod._empty.visible and pod._empty.accessibility_name == "添加机器人 4")
	assert(pod._empty.get_theme_stylebox("normal") != sit)
	s.mySeatIndex = 1
	var host: Dictionary = s.seats[0]
	s.seats[0] = s.seats[1]
	s.seats[1] = host
	s.seats[0].seatIndex = 0
	s.seats[1].seatIndex = 1
	s.seats[3] = player
	table._on_snapshot_updated(s)
	assert(table._seat_pods[1].position == hero and table._seat_pods[0].position != hero)
	assert(not pod._empty.visible and pod._seat_data.id == player.id)
	GameState.my_player_id = previous_player_id
	s.mySeatIndex = null
	s.seats[3] = null
	table._on_snapshot_updated(s)
	assert(table._seat_pods[0].position.x == 188)
	assert(pod._empty.visible and pod._empty.get_theme_stylebox("normal") == sit)


func _ready() -> void:
	AppSettings.muted = true
	AppSettings.high_fx_quality = false
	add_child(table)
	await sample(9,"river",false,1)
	verify_pot_center()
	assert(table._mic_btn.get_global_rect().end.x <= table._log_btn.global_position.x)
	assert(table._log_btn.get_parent().get_child(-1) == table._log_btn)
	var sheet := table._sheet
	table._open_menu_sheet()
	var settings_panel := sheet._sheet_panel
	assert(settings_panel.is_visible_in_tree())
	sheet.close_sheet(true)
	var ids := []
	for seat in table._seat_pods:
		seat.player_clicked.connect(func(id): ids.append(id))
	await tap(table._seat_pods[1]._portrait.get_global_rect().get_center())
	await get_tree().create_timer(.3).timeout
	assert(ids == ["101"] and sheet.visible and sheet._title_lbl.text == "玩家主页")
	table._on_snapshot_updated(GameState.snapshot)
	await get_tree().process_frame
	assert(sheet._sheet_panel == settings_panel and settings_panel.is_visible_in_tree())
	for child in sheet._body.get_children():
		child.queue_free()
	table.Panels.player_details(sheet._body, {
		"characterId":0, "avatarId":"A01龙腾四海", "playerName":"测试", "accountId":"101",
		"rank":2, "chips":222560, "handsPlayed":239
	})
	await get_tree().process_frame
	assert(sheet._body.find_children("*","Label",true,false).any(func(label): return label.text == "222,560"))
	var icon := sheet._body.get_child(0).get_child(0) as AvatarBadge
	assert(icon != null and icon.avatar_id == "A01龙腾四海" and icon.size == Vector2(48,48))
	await tap(settings_panel.get_global_rect().get_center())
	assert(not sheet.closing)
	var close: Button = settings_panel.find_children("*","Button",true,false)[0]
	assert(close.text == "×")
	await tap(close.get_global_rect().get_center())
	await get_tree().create_timer(.2).timeout
	assert(not sheet.visible)
	await tap(table._seat_pods[0]._portrait.get_global_rect().get_center())
	assert(ids == ["101", "100"] and sheet.visible)
	await tap(Vector2(8, 8))
	await get_tree().create_timer(.2).timeout
	assert(not sheet.visible)
	var dock := table._action_dock
	assert(dock._pre_row.visible and not dock._info_lbl.visible)
	dock._pre_check.pressed.emit()
	assert(dock._pre_check.text.begins_with("✓") and not dock._info_lbl.visible)
	dock._pre_check.pressed.emit()
	assert(not dock._pre_check.text.begins_with("✓") and not dock._info_lbl.visible)
	assert(table._pot_pill.get_theme_stylebox("panel") is StyleBoxEmpty)
	for state in ["normal","hover","pressed","hover_pressed"]:
		assert(table._pot_button.get_theme_stylebox(state) is StyleBoxEmpty)
	for label in table._center_root.find_children("*","Label",true,false):
		assert("第 123 手" not in label.text and "河牌圈" not in label.text)
	GameState.hand_logs.append({"handNumber":123,"blinds":"10/20","pot":100,"events":[],"board":[]})
	table._panels.logs()
	assert(table._sheet._body.get_children().any(func(node): return node is Label and "第 123 手" in node.text))
	table._sheet.close_sheet(true)
	GameState.hand_logs.pop_back()
	await tap(table.get_pot_screen_pos())
	assert(table._panels.current=="pools" and table._sheet.visible)
	await sample(9,"turn",false,3)
	assert(table._sheet.visible and table._pool_summary.visible)
	GameState.snapshot.actingSeat = 0
	table._panels.update(GameState.snapshot)
	assert(not table._sheet.visible)
	table._pot_button.pressed.emit()
	await sample(9,"showdown",false,3)
	assert(not table._sheet.visible)
	await verify_runout_row()
	table.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for viewport in [Vector2(430,932),Vector2(430,1050),Vector2(700,932)]:
		table.size = viewport
		table.apply_safe_insets(42,28,6,6)
		await get_tree().process_frame
		await get_tree().process_frame
		assert(is_zero_approx(table._stage_area.position.y))
		assert(is_equal_approx(table._log_btn.global_position.y, 10.0))
		for n in range(2,10):
			for street in ["waiting","river","turn","showdown"]:
				for watching in [true,false]:
					scenario = str([viewport,n,street,watching])
					await sample(n,street,watching,0 if street=="waiting" else n)
					verify()
	await verify_layout_reuse()
	print("Layout tests: ",failures," failures")
	get_tree().quit(int(failures>0))
