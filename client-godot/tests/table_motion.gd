extends Node

func _ready() -> void:
	# Start timing after engine startup. A cold import's initial delta can
	# expire a SceneTreeTimer before the first Tween step is processed.
	await get_tree().process_frame
	await get_tree().process_frame
	var motion := TableMotion.new()
	add_child(motion)
	var seats: Array[Vector2] = [Vector2(70,300),Vector2(340,300)]
	AppSettings.high_fx_quality = true
	var existing := get_tree().get_processed_tweens()
	motion.deal_cards(Vector2(210,160),seats,.055)
	motion.chips_fly(seats[0],seats[1],123,1)
	assert(motion.get_child_count()==5)
	assert(motion.get_child(0) is PlayingCardView and not motion.get_child(0).face_up)
	assert(motion.get_child(2) is ChipStackView)
	assert(motion.get_child(2).amount == 100)
	assert(motion.get_child(3).amount == 20)
	assert(motion.get_child(4).amount == 3)
	assert(motion.get_child(2).visible and not motion.get_child(3).visible and not motion.get_child(4).visible)
	# A wall-clock timer can fire before this frame's tween step. Inspect
	# all five real motions at exactly 250 ms, including staggered stacks.
	var flights := get_tree().get_processed_tweens().filter(func(t): return not existing.has(t))
	assert(flights.size() == 5)
	for tween in flights:
		assert(tween.is_running())
		tween.pause()
		tween.custom_step(.25)
	for item in motion.get_children():
		assert(item.mouse_filter==Control.MOUSE_FILTER_IGNORE and item.modulate.a>0 and item.visible)
	for tween in flights: tween.custom_step(.5)
	await get_tree().process_frame
	assert(motion.get_child_count()==0)
	# Deal to the bottom seat on portrait tables. Step the actual tween
	# through the price band, including the two ends of the trajectory.
	for height in [810.0, 932.0, 1010.0]:
		var board_y: float = 439.0 + (height-810.0)*.53
		var amount := Rect2(161,board_y-86,104,42)
		var start := Vector2(213,138)
		var target := Vector2(213,height-76)
		var back := PlayingCardView.new(PlayingCardView.DEAL_SIZE)
		var pass_to_player := motion._slide(back,start,target,0,TableMotion.DEAL_FLIGHT,0)
		pass_to_player.pause()
		var crossings := 0
		for i in 78:
			pass_to_player.custom_step(.005)
			var bounds := back.get_rect()
			if bounds.end.y >= amount.position.y and bounds.position.y <= amount.end.y:
				crossings += 1
				assert(bounds.end.x < amount.position.x)
		assert(crossings > 0 and (back.position+back.pivot_offset).is_equal_approx(target))
		pass_to_player.custom_step(.001)
		await get_tree().process_frame
	# At the 430 × 932 table the last digit of the large-raise prompt
	# ends at x=300. Scrub the actual tween without relying on wall time.
	var chip := ChipStackView.new(80, 17)
	var pot := Vector2(215, 375)
	var flight := motion._slide(chip, Vector2(342, 744), pot, 0, .43, 0, true)
	flight.pause()
	var crossed := false
	for step in 43:
		flight.custom_step(.01)
		var center := chip.position + chip.pivot_offset
		if absf(center.y - 545) <= 16:
			crossed = true
			assert(chip.position.x > 300)
	assert(crossed and (chip.position + chip.pivot_offset).is_equal_approx(pot))
	flight.custom_step(.001)
	await get_tree().process_frame
	assert(motion.get_child_count() == 0)
	# Delay shifts only the initial draw. A single tick crossing the interval
	# must produce the same position, alpha and end time as a zero-delay stack.
	var early := ChipStackView.new(80,17)
	var late := ChipStackView.new(80,17)
	var first := motion._slide(early,seats[0],pot,0,.43,0,true)
	var second := motion._slide(late,seats[0],pot,.09,.43,0,true)
	first.pause()
	second.pause()
	second.custom_step(.089)
	assert(early.visible and not late.visible and late.modulate.a == 0)
	second.custom_step(.021)
	first.custom_step(.020)
	assert(late.visible and late.modulate.a > 0 and is_equal_approx(early.modulate.a,late.modulate.a))
	assert(early.position.is_equal_approx(late.position))
	first.custom_step(.411)
	second.custom_step(.411)
	assert(early.is_queued_for_deletion() and late.is_queued_for_deletion())
	assert((late.position + late.pivot_offset).is_equal_approx(pot))
	await get_tree().process_frame
	motion.chips_fly(seats[0],seats[1],123,1)
	motion.clear()
	await get_tree().process_frame
	assert(motion.get_child_count()==0)
	motion.chips_fly(seats[0],seats[1],6,1)
	motion.clear()
	await get_tree().process_frame
	assert(motion.get_child_count()==0)
	AppSettings.high_fx_quality = false
	motion.deal_cards(Vector2.ZERO,seats,.055)
	motion.chips_fly(seats[0],seats[1],123,1)
	assert(motion.get_child_count()==0)
	# Warm-up must be invisible and yield to local input, the personal
	# motion preference, fast mode and backgrounding.
	var table := TableView.new()
	var director := FxDirector.new()
	add_child(table)
	director.table_view = table
	director.table_fx = motion
	GameState.snapshot = {"street":"flop", "mySeatIndex":0, "actingSeat":1, "config":{"paceMode":"normal"}}
	director._process(0.016)
	AppSettings.high_fx_quality = true
	GameState.snapshot.config.paceMode = "fast"
	director._process(0.016)
	GameState.snapshot.config.paceMode = "normal"
	director._background = true
	director._process(0.016)
	director._background = false
	GameState.snapshot.actingSeat = 0
	director._process(0.016)
	assert(motion._glyph_batch == 0)
	GameState.snapshot.actingSeat = 1
	GameState.snapshot.street = "waiting"
	for step in TableMotion._RESULT_GLYPHS.size() + 2:
		if step == 3: GameState.snapshot.street = "preflop"
		if step == 6: GameState.snapshot.street = "flop"
		director._process(0.016)
		assert(motion._glyph_batch == mini(step+1, TableMotion._RESULT_GLYPHS.size()))
		assert(motion.get_child_count() == 0)
	director.free()
	var left := PlayingCardView.new(PlayingCardView.DEAL_SIZE)
	var right := PlayingCardView.new(PlayingCardView.DEAL_SIZE)
	add_child(left)
	add_child(right)
	left.preview_back = "spade"
	right.preview_back = "tarot"
	var brocade := right.get_theme_stylebox("panel")
	assert(left.get_theme_stylebox("panel") == brocade)
	left.preview_back = "classic"
	assert(left.get_theme_stylebox("panel") != brocade and right.get_theme_stylebox("panel") == brocade)
	left.preview_back = "tarot"
	assert(left.get_theme_stylebox("panel") == brocade)
	left.set_card_size(Vector2(56,78))
	assert(left.get_theme_stylebox("panel") != brocade and right.get_theme_stylebox("panel") == brocade)
	motion.show_net(Vector2(200, 300), -2000, true)
	var label := motion.get_child(0) as Label
	assert(label.text.begins_with("净输 −") and label.get_theme_font_size("font_size") == 28)
	assert(label.get_theme_constant("outline_size") == 6)
	assert(label.scale.is_equal_approx(Vector2.ONE * 1.18))
	motion.clear()
	await get_tree().process_frame
	assert(motion.get_child_count() == 0)
	motion.show_net(Vector2(200, 300), 100, false)
	label = motion.get_child(0) as Label
	assert(label.text == "净赢 +100" and label.get_theme_font_size("font_size") == 21)
	assert(label.scale.is_equal_approx(Vector2.ONE * .58))
	motion.clear()
	var card := PlayingCardView.new()
	add_child(card)
	card.set_card({"id":"a", "suit":"hearts", "rank":14})
	var paper := card.get_theme_stylebox("panel")
	card.set_card({"id":"k", "suit":"hearts", "rank":13})
	assert(card.get_theme_stylebox("panel") == paper and card.card_data.id == "k")
	card.set_card(card.card_data, true)
	assert(card.get_theme_stylebox("panel") != paper and card.highlighted)
	var pile := ChipStackView.new(118)
	add_child(pile)
	pile.hide()
	pile.set_stack(118)
	assert(pile.visible and pile.piles == [100, 10, 8])
	pile.bankroll = true
	pile.set_stack(118)
	assert(pile.size.x == 78)
	print("Table motion PASS")
	get_tree().quit()
