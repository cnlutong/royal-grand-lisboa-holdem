extends Node

# Synthetic worst case: every seat has a bet, then every seat wins a pot.
var table := TableView.new()

func sample(n: int, street: String, watching: bool, pots: int) -> void:
	var pair := [{"id":"As","rank":14,"suit":"spades"},{"id":"Kh","rank":13,"suit":"hearts"}]
	var hand := {"categoryName":"两对","detailName":"两对 A 和 K","bestFiveIds":[]}
	var sd := street=="showdown"
	var s := {"config":{"maxPlayers":n,"smallBlind":10,"bigBlind":20,"initialChips":1000,"actionSeconds":30},
		"roomCode":"123456","street":street,"handNumber":123,"mySeatIndex":null if watching else 0,
		"dealerSeat":1,"sbSeat":2%n,"bbSeat":3%n,"seats":[],"pots":[],"totalPot":12345678,
		"communityCards":[pair[0],pair[1],pair[0],pair[1],pair[0]],"myEvaluatedHand":hand,
		"actingSeat":1 if street=="river" else null,"showdownResults":[]}
	if street=="river":
		s.turnDeadline = int(Time.get_unix_time_from_system()*1000)+30000
		s.turnDurationMs = 30000
	if sd: s.nextHandAt = int(Time.get_unix_time_from_system()*1000)+3000
	for i in n:
		var player := {"name":"这是一位昵称非常长的玩家"+str(i),"id":str(i),"seatIndex":i,"characterId":i%5,
			"status":"active","hasCards":street!="waiting","chips":12345678,"betThisStreet":1234567,
			"totalBetThisHand":1234567,"lastAction":{"type":"raise"}}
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
func record(id: String, node: Control) -> void:
	if not node.is_visible_in_tree(): return
	var rect := node.get_global_rect()
	if not table._stage_area.get_global_rect().grow(0.5).encloses(rect):
		if failures<10: print(scenario," outside table ",id,rect)
		failures += 1
	for other in boxes:
		if rect.grow(-0.2).intersects(boxes[other]):
			if failures<10: print(scenario," ",id,rect," touches ",other,boxes[other])
			failures += 1
	boxes[id] = rect

func verify() -> void:
	boxes.clear()
	if table._pot_pill.visible:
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
		record("portrait%d"%i,seat._portrait)
		record("bankroll%d"%i,seat._money)
		if i!=0 or GameState.snapshot.mySeatIndex==null:
			for j in 2:
				if seat._cards[j].face_up:
					record("card%d-%d"%[i,j],seat._cards[j])

func _ready() -> void:
	AppSettings.muted = true
	AppSettings.high_fx_quality = false
	add_child(table)
	await sample(9,"river",false,1)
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
	for pressed in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = table.get_pot_screen_pos()
		get_viewport().push_input(click,true)
	await get_tree().process_frame
	assert(table._panels.current=="pools" and table._sheet.visible)
	await sample(9,"turn",false,3)
	assert(table._sheet.visible and table._pool_summary.visible)
	GameState.snapshot.actingSeat = 0
	table._panels.update(GameState.snapshot)
	assert(not table._sheet.visible)
	table._pot_button.pressed.emit()
	await sample(9,"showdown",false,3)
	assert(not table._sheet.visible)
	table.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for viewport in [Vector2(430,932),Vector2(430,1050),Vector2(700,932)]:
		table.size = viewport
		table.apply_safe_insets(42,28,6,6)
		for n in range(2,10):
			for street in ["waiting","river","turn","showdown"]:
				for watching in [true,false]:
					scenario = str([viewport,n,street,watching])
					await sample(n,street,watching,0 if street=="waiting" else n)
					verify()
	print("Layout tests: ",failures," failures")
	get_tree().quit(int(failures>0))
