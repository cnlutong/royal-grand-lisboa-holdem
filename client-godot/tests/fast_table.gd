extends "res://tests/action_fixture.gd"

# Interrupt real in-flight flop and seat tweens, then reuse the same table.
func _ready() -> void:
	get_tree().create_timer(30).timeout.connect(func():get_tree().quit(2))
	AppSettings.muted = false
	AppSettings.high_fx_quality = true
	add_child(table)
	await sample(9,"river",false,1)
	s = GameState.snapshot
	s.myPlayerId = "0"
	GameState.my_player_id = "0"
	dock = table._action_dock
	var board: Array = s.communityCards.duplicate(true)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	for loop in 20:
		var old_fx: bool = loop%2==0
		AppSettings.high_fx_quality = old_fx
		s.config.paceMode = "normal"
		s.roomCode = "000001"
		s.street = "flop"
		s.communityCards = board.slice(0,3)
		s.handNumber += 1
		table._on_snapshot_updated(s)
		expect(table._board_slots[0].pending,"normal flop motion including reduced preference")
		s.config.paceMode = "fast"
		s.roomCode = "000002"
		s.street = "preflop"
		s.communityCards = []
		s.config.turnSeconds = 30
		s.config.nextHandSeconds = 3
		table._on_snapshot_updated(s)
		expect(table._board_cards[0].visible and not table._board_cards[0].face_up,"static backs")
		expect("极速" in table._room_code_lbl.text,"fast indicator")
		table._on_dealer_tapped(event)
		expect(table._table_felt.dealer.take.is_empty(),"no tap motion")
		for count in [3,4,5]:
			s.street = ["flop","turn","river"][count-3]
			s.communityCards = board.slice(0,count)
			show_quote(count,20,0)
			for i in count:
				var slot := table._board_slots[i]
				expect(slot.card.face_up and slot.card.visible and slot.card.card_data==board[i] and slot.card.scale==Vector2.ONE,"immediate face")
				expect(not slot.pending and not slot.flying and (not slot.motion or not slot.motion.is_running()),"no deferred board motion")
			expect(dock._turn_row.modulate.a==1.0 and not dock._call_btn.disabled,"controls immediately available")
			expect(table._seat_pods.all(func(p): return p._portrait.visible and p._portrait.face!=null),"static portraits present")
		dock._set_raise_to(120)
		expect(table._preview.visible and table._preview.scale==Vector2.ONE and not table._preview_motion,"no wager tween")
		if loop==0:
			table._open_menu_sheet()
			var labels := table._sheet._body.find_children("*","Label",true,false).map(func(l):return l.text)
			for caption in ["本桌仅语音","极速","30 秒","3 秒"]:
				expect(caption in labels,"menu "+caption)
			table._sheet.close_sheet(true)
		s.street = "showdown"
		s.actingSeat = null
		s.seats[3].cards = s.seats[0].cards
		s.showdownResults = [{"winners":[{"playerId":"3","amount":190}]}]
		table._on_snapshot_updated(s)
		var winner := table._seat_pods[3]
		expect(winner._winner.visible and winner._cards[0].face_up and winner._cards[0].scale==Vector2.ONE,"instant payout")
		expect(not winner._flip or not winner._flip.is_running(),"no seat motion")
		expect(AppSettings.high_fx_quality==old_fx,"personal preference unaffected")
		GameState.room_left.emit()
		await get_tree().process_frame
		expect(table._board_cards.all(func(c):return not c.visible),"no board callbacks after leave")
		s.showdownResults = []
		s.seats[3].erase("cards")
	s.config.paceMode = "normal"
	s.street = "flop"
	table._on_snapshot_updated(s)
	expect(table._board_slots[0].pending and not "极速" in table._room_code_lbl.text,"normal restored")
	GameState.room_left.emit()
	await get_tree().process_frame
	print("Fast table ", "PASS" if failures==0 else "FAIL", " loops=20 checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))
