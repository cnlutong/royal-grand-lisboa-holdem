extends "res://tests/action_fixture.gd"

func faces(ids: Array) -> Array:
	var result := []
	for id in ids:
		var rank := str(id).left(-1)
		result.append({"id":id, "rank":{"A":14,"K":13,"Q":12,"J":11,"T":10}.get(rank,int(rank)),
			"suit":{"h":"hearts","c":"clubs","d":"diamonds","s":"spades"}[str(id).right(1)]})
	return result


func evaluate_seat(i: int, ids: Array, detail: String, category: int, ranks: Array) -> Dictionary:
	var score := category
	for n in 5:
		score = score * 15 + (int(ranks[n]) if n < ranks.size() else 0)
	var hand := {"bestFiveIds":ids,"detailName":detail,"categoryName":detail.get_slice(" · ",0),
		"category":category,"tiebreakers":ranks,"score":score}
	s.seats[i].evaluatedHand = hand
	if i == s.mySeatIndex:
		s.myEvaluatedHand = hand
	return hand


func winner(i: int, amount: int, ids: Array, detail := "顺子 · A高", category := 4, ranks := [14]) -> Dictionary:
	var hand := evaluate_seat(i,ids,detail,category,ranks)
	return {"playerId":str(i),"playerName":s.seats[i].name,"seatIndex":i,"amount":amount,"hand":hand}


func deal(board: Array, pairs: Array, watching := false) -> void:
	s.handNumber += 1
	s.street = "river"
	s.mySeatIndex = null if watching else 1
	s.myPlayerId = "observer" if watching else "1"
	s.myEvaluatedHand = null
	GameState.my_player_id = s.myPlayerId
	s.actingSeat = 0
	s.communityCards = faces(board)
	s.totalPot = 150
	s.pots = [{"label":"主池","amount":150,"eligiblePlayerIds":["0","1","2"]}]
	s.showdownResults = []
	for i in 3:
		s.seats[i].name = ["甲","乙","丙"][i]
		s.seats[i].status = "active"
		s.seats[i].totalBetThisHand = 50
		s.seats[i].hasCards = true
		s.seats[i].hasShownCards = false
		s.seats[i].cards = faces(pairs[i])
		s.seats[i].erase("evaluatedHand")
	table._on_snapshot_updated(s)
	expect(table._focus.entry.is_empty(),"new hand clears previous selection")
	s.street = "showdown"
	s.actingSeat = null


func settle(winners: Array) -> void:
	s.showdownResults = [{"potLabel":"主池","potAmount":s.totalPot,"winners":winners}]
	table._on_snapshot_updated(s)


func fold(i: int) -> void:
	s.seats[i].status = "folded"
	s.seats[i].hasCards = false
	s.seats[i].erase("cards")
	s.pots[0].eligiblePlayerIds.erase(str(i))


func assert_prizes(amounts: Array) -> void:
	for i in amounts.size():
		var pod := table._seat_pods[i]
		var paid: bool = amounts[i] > 0
		expect(pod._winner.is_visible_in_tree() == paid,"only paid players have payout labels")
		expect((pod._portrait.is_visible_in_tree() and pod._portrait.highlighted) == paid,"only winners have gold portraits")
		expect(pod._portrait._silver_focus == (not paid),"close-up cannot add a gold marker to an unpaid seat")
		if not paid: continue
		expect(pod._portrait.fighter == s.seats[i].characterId and pod._portrait.face != null,"correct winner identity")
		expect(pod._winner.text == "+"+str(amounts[i]),"individual payout")
		var medal := pod._portrait.get_global_rect().grow(4.3*table._stage_area.scale.x)
		expect(not medal.intersects(pod._winner.get_global_rect()),"gold rim clears amount")
		expect(pod._cards.all(func(c):return not medal.intersects(c.get_global_rect())),"gold rim clears cards")


func detail_row(name: String) -> Array:
	for row in table._sheet._body.get_children():
		if not row is HBoxContainer or not row.is_visible_in_tree(): continue
		var labels := []
		for node in row.get_children():
			if node is Label: labels.append(node.text)
		if labels.size() == 2 and labels[0].begins_with(name):
			return labels
	return []


func detail_ids() -> Array:
	var ids := []
	for card in table._sheet._body.find_children("*","PlayingCardView",true,false):
		if card.is_visible_in_tree() and card.face_up:
			ids.append(card.card_data.id)
	return ids


func voluntary_reveal(mode: String) -> void:
	var sheet := table._sheet
	table._panels.results(s.handNumber)
	# Force a nonzero offset even on a tall desktop viewport.
	sheet._body.custom_minimum_size.y = 760
	await get_tree().process_frame
	await get_tree().process_frame
	sheet._scroll.scroll_vertical = 37
	expect(detail_ids().is_empty() and sheet._scroll.scroll_vertical == 37,"no private pair before voluntary reveal")
	s.seats[0].hasShownCards = true
	s.seats[0].cards = faces(["5h","6c"])
	table._on_snapshot_updated(s)
	expect(detail_ids() == ["5h","6c"],"live details immediately follow a voluntary reveal")
	assert_faces([],"voluntary reveal cannot create best five",true)
	if mode=="normal": await get_tree().create_timer(.4).timeout
	await get_tree().process_frame
	var pod := table._seat_pods[0]
	expect(pod._cards.all(func(c):return c.is_visible_in_tree() and c.face_up),"both voluntary faces visible on table")
	expect(sheet.visible and sheet._scroll.scroll_vertical == 37,"reveal keeps reading position")
	expect(table._focus.player == "0" and table._focus.pool == 0,"reveal keeps focus")
	assert_faces([],"voluntary reveal cannot create best five")
	sheet._body.custom_minimum_size.y = 0
	sheet.close_sheet(true)
	s.seats[0].erase("cards")
	s.seats[0].hasShownCards = false


func assert_faces(expected: Array, text: String, sheet := false) -> void:
	var cards := []
	if sheet:
		cards = table._sheet._body.find_children("*","PlayingCardView",true,false)
	else:
		cards.append_array(table._board_cards)
		for p in table._seat_pods:
			cards.append_array(p._cards)
	var active := cards.filter(func(c):return c.is_visible_in_tree() and c.highlighted)
	var ids := active.map(func(c):return c.card_data.get("id","back"))
	ids.sort()
	var wanted := expected.duplicate()
	wanted.sort()
	expect(ids==wanted,text+" expected="+str(wanted)+" actual="+str(ids))
	expect(active.all(func(c):return c.face_up and "最佳五张" in c.accessibility_name),"highlighted only when visible")


func _ready() -> void:
	get_tree().create_timer(15).timeout.connect(func():get_tree().quit(2))
	AppSettings.muted = true
	AppSettings.high_fx_quality = true
	add_child(table)
	await sample(3,"river",false,1)
	s = GameState.snapshot
	for mode in ["fast","normal"]:
		s.config.paceMode = mode
		var board := ["As","Ks","Qs","Js","Ts"]
		deal(board,[["6h","7c"],["2d","4h"],["2s","8h"]])
		fold(2)
		settle([winner(1,75,board,"皇家同花顺",9),winner(0,75,board,"皇家同花顺",9)])
		expect(table._focus.player=="1" and table._focus.ordinal==2,"hero wins main split, default hero")
		assert_faces(board,"board only")
		expect("两人平分" in table._status_lbl.text and "派彩 75" in table._pool_summary.accessibility_name,"split with accessible payout")
		if mode=="normal": await get_tree().create_timer(.4).timeout
		assert_prizes([75,75,0])
		expect("皇家同花顺" in table._pool_summary.accessibility_name,"royal flush on the board")
		table._panels.results(s.handNumber)
		assert_faces(board,"public board only in detail",true)
		expect(detail_row("甲")==["甲\n皇家同花顺","平分\n+75"] and detail_row("乙")==["乙 · 你\n皇家同花顺","平分\n+75"],"two real winners in details")
		expect(detail_row("丙").is_empty() and detail_ids().size()==9,"folded hand excluded")
		table._sheet.close_sheet(true)
		for i in [0,1]:
			for c in table._seat_pods[i]._cards:
				expect(c.get_theme_stylebox("panel").border_width_left<2,"no unrelated winning border")

		board = ["Ac","Kd","Qh","Js","2c"]
		var first := ["Ac","Kd","Qh","Js","Td"]
		var second := ["Ac","Kd","Qh","Js","Tc"]
		var third := ["Ac","Kd","Qh","Js","Ts"]
		deal(board,[["Td","3s"],["Tc","4s"],["8s","9s"]])
		evaluate_seat(2,["Ac","Kd","Qh","Js","9s"],"高牌 · A",0,[14,13,12,11,9])
		settle([winner(1,75,second),winner(0,75,first)])
		assert_faces(second,"split hero only")
		await get_tree().process_frame
		var swaps := table._action_dock._options.get_children().filter(func(b):return b.text=="换赢家")
		expect(swaps.size()==1,"explicit winner selector")
		if swaps:
			await tap(swaps[0].get_global_rect().get_center())
		expect(table._focus.player=="0","switch to clockwise seat")
		if mode=="normal":
			assert_faces([],"no partial glow during portrait flip")
			await get_tree().create_timer(.4).timeout
		assert_faces(first,"switch only the ten")
		assert_prizes([75,75,0])
		GameState.session_reset.emit()
		table._on_snapshot_updated(s)
		expect(table._focus.player=="0","same hand recovery keeps selection")
		table._panels.results(s.handNumber)
		await get_tree().process_frame
		assert_faces(first,"detail selection matches table",true)
		expect(detail_row("丙")==["丙\nA 高牌","未获奖"],"eligible lower hand")
		table._panels.results(s.handNumber,0,true)
		await get_tree().process_frame
		assert_faces(second,"detail switches single winner",true)
		assert_faces(second,"detail and table synchronized")
		table._sheet.close_sheet(true)

		deal(board,[["Td","3s"],["Tc","4s"],["Ts","5s"]],true)
		settle([winner(2,50,third),winner(0,50,first),winner(1,50,second)])
		if mode=="normal": await get_tree().create_timer(.4).timeout
		assert_prizes([50,50,50])
		for i in 3:
			expect(table._focus.player==str(i),"spectator seat order")
			assert_faces([first,second,third][i],"three-way split")
			table._cycle_winner()

		var main := ["Jd","Jh","Jc","9s","7h"]
		var side := ["9d","9h","9s","Jc","7h"]
		deal(["2c","5d","7h","9s","Jc"],[["Jd","Jh"],["9d","9h"],["As","Ks"]])
		for i in [1,2]: s.seats[i].totalBetThisHand = 100
		s.totalPot = 250
		s.pots.append({"label":"边池1","amount":100,"eligiblePlayerIds":["1","2"]})
		evaluate_seat(2,["As","Ks","Jc","9s","7h"],"高牌 · A",0,[14,13,11,9,7])
		s.showdownResults = [{"potLabel":"主池","potAmount":150,"winners":[winner(0,150,main,"三条 · 三张J",3,[11,9,7])]},
			{"potLabel":"边池1","potAmount":100,"winners":[winner(1,100,side,"三条 · 三张9",3,[9,11,7])]}]
		table._on_snapshot_updated(s)
		if mode=="normal": await get_tree().create_timer(.4).timeout
		expect(table._focus.player=="0" and table._seat_pods[0]._winner.text=="+150" and table._seat_pods[1]._winner.text=="+100","main before hero's side prize")
		assert_faces(main,"main set of jacks")
		assert_prizes([150,100,0])
		expect("三条 J" in table._status_lbl.text,"main rank on table")
		table._panels.results(s.handNumber)
		assert_faces(main,"main set of jacks in detail",true)
		expect(detail_row("甲")==["甲\n三条 J","胜出\n+150"],"main payout and rank")
		expect(detail_row("乙")==["乙 · 你\n三条 9","未获奖"] and detail_row("丙")==["丙\nA 高牌","未获奖"],"both eligible in main")
		table._panels.results(s.handNumber,1)
		await get_tree().process_frame
		assert_faces(side,"side set of nines",true)
		assert_faces(side,"side selection changes table")
		expect(table._focus.player=="1" and "边池1" in table._status_lbl.text,"side caption")
		expect("三条 9" in table._status_lbl.text and "派彩 100" in table._pool_summary.accessibility_name,"side rank and payout")
		expect(detail_row("乙")==["乙 · 你\n三条 9","胜出\n+100"],"side payout and rank")
		expect(detail_row("甲")==["甲\n三条 J","未参与"] and detail_row("丙")==["丙\nA 高牌","未获奖"],"only B and C eligible for side pot")
		var first_row := table._sheet._body.get_child(0)
		table._on_snapshot_updated(s)
		expect(table._sheet._body.get_child(0)==first_row and first_row.visible,"duplicate showdown keeps sheet intact")
		s.seats[2].erase("cards")
		table._on_snapshot_updated(s)
		expect(table._focus.pool==1 and table._focus.player=="1" and not "Ks" in detail_ids(),"same-hand update keeps side focus and drops hidden cards")
		assert_faces(side,"updated detail still on selected side winner",true)
		table._sheet.close_sheet(true)
		s.seats[1].erase("cards")
		table._on_snapshot_updated(s)
		assert_faces([],"hidden cards never inferred")

		deal([], [[],[],[]], true)
		for i in [1,2]: fold(i)
		s.seats[0].erase("cards")
		settle([{"playerId":"0","playerName":"甲","amount":150,"hand":null}])
		if mode=="normal": await get_tree().create_timer(.4).timeout
		assert_faces([],"fold win")
		expect("弃牌" in table._status_lbl.text and not table._seat_pods[0]._hand.visible,"uncontested no hand label")
		expect(table._seat_pods[0]._cards.all(func(c):return not c.face_up),"private cards remain hidden")
		assert_prizes([150,0,0])
		await voluntary_reveal(mode)
		s.seats[2].status = "active"
		table._on_snapshot_updated(s)
		expect(not "弃牌" in table._status_lbl.text and "已派彩" in table._status_lbl.text,"unknown reason stays neutral")
		deal(["5d","Jh","8d","Kd","Ac"], [["5h","6c"],["7h","Td"],["Qd","9c"]])
		s.totalPot = 3999
		s.pots[0].amount = 3999
		for i in 3: s.seats[i].totalBetThisHand = 1333
		var pair := winner(0,3999,["5h","5d","Jh","Kd","Ac"],"一对 · 一对5",1,[5,14,13,11])
		pair.playerName = "山鸭"
		s.nextHandAt = int(Time.get_unix_time_from_system()*1000)+4000
		settle([pair])
		if mode=="normal": await get_tree().create_timer(.4).timeout
		expect(table._status_lbl.text=="主池 · 山鸭胜 · 一对 5","remove repeated evaluator category")
		expect(table._status_lbl.get_theme_font_size("font_size")>=14,"legible result")
		expect(table._seat_pods[0]._hand.text=="胜 · 一对 5","compact winner category")
		pair.playerName = "山鸭的长昵称"
		s.communityCards = faces(["6s","7s","8s","2h","Kd"])
		s.seats[0].cards = faces(["9s","Ts"])
		pair.hand = evaluate_seat(0,["6s","7s","8s","9s","Ts"],"同花顺 · 10高",8,[10])
		table._on_snapshot_updated(s)
		expect("\n10 高同花顺" in table._status_lbl.text,"long caption wraps with full detail")
		expect(table._status_lbl.get_theme_font_size("font_size")>=14,"legible two-line result")
		var rank := table._seat_pods[0]._hand
		var font := rank.get_theme_font("font")
		var pixels := font.get_string_size(rank.text,HORIZONTAL_ALIGNMENT_LEFT,-1,rank.get_theme_font_size("font_size")).x
		expect("10高同花顺" in rank.text.replace(" ","") and pixels <= rank.size.x,"entire long rank is visible")
		expect(rank.size.x * rank.scale.x <= 60.1 and rank.scale.x >= .95,"fit narrow result column without losing legibility")
		table._panels.results(s.handNumber)
		s.roomCode += "x"
		table._on_snapshot_updated(s)
		expect(not table._sheet.visible and table._focus.room == s.roomCode,"different room closes old detail even with same hand number")

		deal(board,[["Td","3s"],["Tc","4s"],["Ts","5s"]],true)
		settle([winner(2,50,third),winner(0,50,first),winner(1,50,second)])
		var interrupted := table._seat_pods[0]
		expect(interrupted._pending_face.is_valid() == (mode=="normal"),"only normal mode has a pending reveal")
		table._panels.results(s.handNumber)
		s.handNumber += 1
		s.street = "preflop"
		s.communityCards = []
		s.showdownResults = []
		for p in s.seats:
			p.erase("cards")
			p.erase("evaluatedHand")
		table._on_snapshot_updated(s)
		if mode=="normal": await get_tree().create_timer(.4).timeout
		expect(not table._sheet.visible and table._focus.entry.is_empty(),"next hand interrupts open detail")
		expect(not interrupted._portrait._silver_focus,"no result tint on return to play")
		expect(not interrupted._pending_face.is_valid() and not interrupted._portrait.highlighted and not interrupted._winner.visible,"no old medal after interruption")
		assert_faces([],"no old glow after interruption")
	GameState.room_left.emit()
	expect(table._focus.entry.is_empty() and table._panels.history.is_empty(),"leave clears selection")
	print("Showdown focus ", "PASS" if failures==0 else "FAIL", " checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))
