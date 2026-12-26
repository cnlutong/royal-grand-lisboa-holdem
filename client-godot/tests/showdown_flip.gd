extends "res://tests/table_layout.gd"

func _ready() -> void:
	AppSettings.muted = true
	AppSettings.high_fx_quality = true
	add_child(table)
	await sample(9,"river",false,1)
	var snap := GameState.snapshot
	var seat := table._seat_pods[4]
	var winner: Dictionary = snap.seats[4]
	snap.street = "showdown"
	snap.actingSeat = null
	snap.totalPot = 960
	snap.seats[0].chips = 1983
	snap.seats[0].totalBetThisHand = 120
	snap.communityCards = [
		{"id":"Ad","rank":14,"suit":"diamonds"},{"id":"Qc","rank":12,"suit":"clubs"},
		{"id":"7h","rank":7,"suit":"hearts"},{"id":"9s","rank":9,"suit":"spades"},
		{"id":"2d","rank":2,"suit":"diamonds"}]
	snap.myEvaluatedHand = null
	snap.showdownResults = [{"winners":[{"playerId":"4","amount":960}]}]
	var names := ["阿南","老徐","阿瑶","小李","山鸭","七哥","阿杰","阿森","小林"]
	for player in snap.seats:
		player.name = names[player.seatIndex]
		if player.seatIndex != 0: player.chips = 1360 + 130 * player.seatIndex
		if player != winner:
			player.status = "folded"
			player.hasCards = false
	table._on_snapshot_updated(snap)
	seat._flip.custom_step(.06)
	assert(seat._content.scale.x < 1 and seat._portrait.visible)
	table._on_snapshot_updated(snap)
	await seat._flip.finished
	assert(seat._portrait.is_visible_in_tree() and seat._portrait.highlighted and seat._portrait.fighter == winner.characterId)
	assert(not seat._name.visible and not seat._chips.visible and not seat._profile_hit.visible)
	assert(seat._winner.visible and seat._winner.text == "+960")
	var medal := seat._portrait.get_global_rect().grow(4.3*table._stage_area.scale.x)
	assert(not medal.intersects(seat._winner.get_global_rect()))
	assert(seat._cards.all(func(card): return not medal.intersects(card.get_global_rect())))
	assert(seat._cards.all(func(card): return card.visible and not card.face_up))
	assert(table._seat_pods[0]._portrait.visible)
	var folded := table._seat_pods[1]
	assert(folded._portrait.visible and folded._name.visible and folded._chips.visible)
	assert(folded._content.modulate.r < 1 and folded._cards.all(func(card): return not card.visible))
	assert(seat._cards[0].size == table._board_cards[0].size)
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/dp-showdown-back.png")
	winner.cards = [{"id":"Qh","rank":12,"suit":"hearts"},{"id":"Qs","rank":12,"suit":"spades"}]
	winner.hasShownCards = true
	table._on_snapshot_updated(snap)
	await seat._flip.finished
	assert(seat._cards[0].face_up and seat._cards[1].card_data.id == "Qs")
	assert(seat._portrait.is_visible_in_tree() and seat._portrait.highlighted and seat._portrait.get_global_rect().grow(4.3*table._stage_area.scale.x) == medal)
	assert(seat._winner.visible and seat._winner.text == "+960")
	assert(not folded._cards[0].visible)
	var mine := table._seat_pods[0]
	assert(mine._cards.all(func(card): return card.visible and card.face_up and not card.dimmed))
	# A contested river shows the complete board and both public hands.
	await sample(9,"river",false,1)
	snap.handNumber += 1
	GameState.snapshot = snap
	snap.seats[0].status = "active"
	snap.seats[0].hasCards = true
	snap.myEvaluatedHand = {"categoryName":"一对","detailName":"一对 A"}
	var other: Dictionary = snap.seats[6]
	other.status = "allin"
	other.hasCards = true
	other.cards = [{"id":"Jc","rank":11,"suit":"clubs"},{"id":"Jd","rank":11,"suit":"diamonds"}]
	other.evaluatedHand = {"score":1,"categoryName":"一对","detailName":"一对 J"}
	winner.hasShownCards = false
	snap.seats[0].totalBetThisHand = 320
	winner.evaluatedHand = {"score":3,"categoryName":"三条","detailName":"三条 Q","bestFiveIds":["Qh","Qs","Qc","Ad","9s"]}
	snap.showdownResults = [{"winners":[{"playerId":"4","playerName":"山鸭","amount":960,"hand":winner.evaluatedHand}]}]
	table._on_snapshot_updated(snap)
	await get_tree().create_timer(.5).timeout
	assert(table._board_cards.all(func(card): return card.visible and card.face_up))
	assert(mine._cards.all(func(card): return card.visible and card.face_up and not card.dimmed))
	assert(seat._cards.all(func(card): return card.visible and card.face_up))
	assert(table._seat_pods[6]._cards[0].size == table._board_cards[0].size)
	assert(folded._portrait.visible and not folded._cards[0].visible)
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/dp-showdown-river.png")
	snap.showdownResults = [{"winners":[{"playerId":"0","amount":960,"hand":snap.myEvaluatedHand}]}]
	table._on_snapshot_updated(snap)
	assert(mine._is_winner and mine._cards[0].modulate.r > seat._cards[0].modulate.r)
	assert(not seat._portrait.visible and not seat._winner.visible)
	await sample(9,"river",false,1)
	assert(seat._portrait.visible and seat._name.visible and seat._chips.visible)
	assert(not seat._cards[0].face_up and seat._content.scale == Vector2.ONE)
	assert(folded._content.modulate == Color.WHITE)
	print("Showdown flip PASS")
	get_tree().quit()
