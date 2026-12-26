extends "res://tests/table_layout.gd"

func _ready() -> void:
	AppSettings.muted = true
	AppSettings.high_fx_quality = true
	add_child(table)
	await sample(3,"waiting",false,1)
	var snap := GameState.snapshot
	var board: Array = snap.communityCards
	var cards := table._board_cards
	var slots := table._board_slots
	for player in snap.seats: player.hasCards = true
	snap.street = "preflop"
	snap.communityCards = []
	table._on_snapshot_updated(snap)
	assert(cards.all(func(c): return not c.visible))
	await slots[2].motion.finished
	for i in 5:
		assert(cards[i].visible == (i < 3) and not cards[i].face_up)
		assert(cards[i].position == Vector2.ZERO)
	for count in [3,4,5]:
		snap.street = ["flop","turn","river"][count-3]
		snap.communityCards = board.slice(0,count)
		table._on_snapshot_updated(snap)
		var index: int = 0 if count == 3 else count-1
		var card := cards[index]
		var motion := slots[index].motion
		if count > 3:
			motion.custom_step(.1)
			assert(card.visible and card.position.y < 0 and not card.face_up)
			assert(card.scale.x < 1 and not is_zero_approx(card.rotation))
			motion.custom_step(.26)
			assert(card.position == Vector2.ZERO and card.scale == Vector2.ONE)
			assert(is_zero_approx(card.rotation) and not card.face_up)
			motion.custom_step(.08)
		motion.custom_step(.11)
		assert(card.visible and not card.face_up and card.scale.x < 1)
		assert(card.position.y < 0 and card.scale.y > 1)
		table._on_snapshot_updated(snap)
		motion.custom_step(.08)
		assert(card.face_up and card.scale.x < 1)
		await slots[count-1].motion.finished
		for i in count:
			assert(cards[i].face_up and cards[i].card_data == board[i] and cards[i].scale == Vector2.ONE)
			assert(cards[i].position == Vector2.ZERO and cards[i].self_modulate == Color.WHITE)
	AppSettings.high_fx_quality = false
	snap.handNumber += 1
	snap.street = "preflop"
	snap.communityCards = []
	table._on_snapshot_updated(snap)
	await get_tree().process_frame
	snap.street = "flop"
	snap.communityCards = board.slice(0,3)
	table._on_snapshot_updated(snap)
	await slots[2].motion.finished
	assert(cards[2].face_up)
	snap.street = "turn"
	snap.communityCards = board.slice(0,4)
	table._on_snapshot_updated(snap)
	slots[3].motion.custom_step(.56)
	assert(cards[3].position.y < 0)
	snap.street = "waiting"
	table._on_snapshot_updated(snap)
	assert(cards.all(func(c): return not c.visible and not c.face_up))
	assert(cards[3].position == Vector2.ZERO and cards[3].scale == Vector2.ONE)
	assert(cards[3].self_modulate == Color.WHITE)
	# Flop state arriving between creation and landing of the three backs.
	slots[0].deal(table,0.0)
	slots[0].motion.custom_step(.11)
	slots[0].reveal(board[0],false,0.0)
	slots[0].reveal(board[0],false,0.0)
	await get_tree().create_timer(1.0).timeout
	assert(cards[0].face_up and cards[0].card_data==board[0] and not slots[0].pending)
	slots[0].clear_card()
	slots[0].deal(table,0.0)
	slots[0].motion.custom_step(.11)
	slots[0].reveal(board[0],false,0.0)
	slots[0].clear_card()
	await get_tree().create_timer(1.0).timeout
	assert(not cards[0].visible and not cards[0].face_up and not slots[0].pending)
	# A reused id, or a preview without one, can still change its pixels.
	var preview := PlayingCardView.new()
	add_child(preview)
	var value := {"rank": 7, "suit": "clubs"}
	preview.set_card(value)
	var original := preview.accessibility_name
	preview.set_card(value.duplicate(), false, true)
	assert(preview.modulate == Color(.78,.78,.78))
	value.rank = 8
	preview.set_card(value, true, false, false, true)
	assert(preview.modulate == Color.WHITE and preview.accessibility_name != original)
	assert("最佳五张" in preview.accessibility_name and "8" in preview.accessibility_name)
	assert(preview._channel() == 2)
	preview.set_card(null)
	assert(not preview.face_up and preview.accessibility_name == "牌背")
	print("Board flip PASS")
	get_tree().quit()
