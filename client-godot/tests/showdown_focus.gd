extends "res://tests/action_fixture.gd"

func faces(ids: Array) -> Array:
	var result := []
	for id in ids:
		var rank := str(id).left(-1)
		result.append({"id":id, "rank":{"A":14,"K":13,"Q":12,"J":11,"T":10}.get(rank,int(rank)),
			"suit":{"h":"hearts","c":"clubs","d":"diamonds","s":"spades"}[str(id).right(1)]})
	return result


func winner(i: int, amount: int, ids: Array) -> Dictionary:
	var hand := {"bestFiveIds":ids,"detailName":"顺子","categoryName":"顺子","score":100}
	s.seats[i].evaluatedHand = hand
	return {"playerId":str(i),"playerName":s.seats[i].name,"seatIndex":i,"amount":amount,"hand":hand}


func deal(board: Array, pairs: Array, watching := false) -> void:
	s.handNumber += 1
	s.street = "river"
	s.mySeatIndex = null if watching else 1
	s.myPlayerId = "observer" if watching else "1"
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
		s.seats[i].cards = faces(pairs[i])
		s.seats[i].erase("evaluatedHand")
	table._on_snapshot_updated(s)
	expect(table._focus.entry.is_empty(),"new hand clears previous selection")
	s.street = "showdown"
	s.actingSeat = null


func settle(winners: Array) -> void:
	s.showdownResults = [{"potLabel":"主池","potAmount":150,"winners":winners}]
	table._on_snapshot_updated(s)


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
		settle([winner(1,75,board),winner(0,75,board)])
		expect(table._focus.player=="1" and table._focus.ordinal==2,"hero wins main split, default hero")
		assert_faces(board,"board only")
		expect("两人平分" in table._status_lbl.text and "派彩 75" in table._pool_summary.accessibility_name,"split with accessible payout")
		if mode=="normal": await get_tree().create_timer(.4).timeout
		for i in [0,1]:
			for c in table._seat_pods[i]._cards:
				expect(c.get_theme_stylebox("panel").border_width_left<2,"no unrelated winning border")

		board = ["Ac","Kd","Qh","Js","2c"]
		var first := ["Ac","Kd","Qh","Js","Td"]
		var second := ["Ac","Kd","Qh","Js","Tc"]
		var third := ["Ac","Kd","Qh","Js","Ts"]
		deal(board,[["Td","3s"],["Tc","4s"],["8s","9s"]])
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
		GameState.session_reset.emit()
		table._on_snapshot_updated(s)
		expect(table._focus.player=="0","same hand recovery keeps selection")
		table._panels.results(s.handNumber)
		await get_tree().process_frame
		assert_faces(first,"detail selection matches table",true)
		table._panels.results(s.handNumber,0,true)
		await get_tree().process_frame
		assert_faces(second,"detail switches single winner",true)
		assert_faces(second,"detail and table synchronized")
		table._sheet.close_sheet(true)

		deal(board,[["Td","3s"],["Tc","4s"],["Ts","5s"]],true)
		settle([winner(2,50,third),winner(0,50,first),winner(1,50,second)])
		if mode=="normal": await get_tree().create_timer(.4).timeout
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
		s.showdownResults = [{"potLabel":"主池","potAmount":150,"winners":[winner(0,150,main)]},
			{"potLabel":"边池1","potAmount":100,"winners":[winner(1,100,side)]}]
		table._on_snapshot_updated(s)
		if mode=="normal": await get_tree().create_timer(.4).timeout
		expect(table._focus.player=="0" and table._seat_pods[0]._winner.text=="+150" and table._seat_pods[1]._winner.text=="+100","main before hero's side prize")
		assert_faces(main,"main set of jacks")
		table._panels.results(s.handNumber,1)
		await get_tree().process_frame
		assert_faces(side,"side set of nines",true)
		assert_faces(side,"side selection changes table")
		expect(table._focus.player=="1" and "边池1" in table._status_lbl.text,"side caption")
		table._sheet.close_sheet(true)
		s.seats[1].erase("cards")
		table._on_snapshot_updated(s)
		assert_faces([],"hidden cards never inferred")

		deal([], [[],[],[]], true)
		for i in [1,2]:
			s.seats[i].status = "folded"
			s.seats[i].hasCards = false
		settle([{"playerId":"0","playerName":"甲","amount":150,"hand":null}])
		if mode=="normal": await get_tree().create_timer(.4).timeout
		assert_faces([],"fold win")
		expect("弃牌" in table._status_lbl.text and not table._seat_pods[0]._hand.visible,"uncontested no hand label")
		expect(table._seat_pods[0]._cards.all(func(c):return not c.face_up),"private cards remain hidden")
		s.seats[2].status = "active"
		table._on_snapshot_updated(s)
		expect(not "弃牌" in table._status_lbl.text and "已派彩" in table._status_lbl.text,"unknown reason stays neutral")
		deal(["5d","Jh","8d","Kd","Ac"], [["5h","6c"],["7s","Td"],["Qd","9c"]])
		var pair := winner(0,4000,["5h","5d","Jh","Kd","Ac"])
		pair.playerName = "山鸭"
		pair.hand.detailName = "一对 · 一对5"
		pair.hand.categoryName = "一对"
		s.nextHandAt = int(Time.get_unix_time_from_system()*1000)+4000
		settle([pair])
		if mode=="normal": await get_tree().create_timer(.4).timeout
		expect(table._status_lbl.text=="主池 · 山鸭胜 · 一对 5","remove repeated evaluator category")
		expect(table._status_lbl.get_theme_font_size("font_size")>=14,"legible result")
		expect(table._seat_pods[0]._hand.text=="胜 · 一对 5","compact winner category")
		pair.playerName = "山鸭的长昵称"
		s.communityCards = faces(["6s","7s","8s","2h","Kd"])
		s.seats[0].cards = faces(["9s","Ts"])
		pair.hand.bestFiveIds = ["6s","7s","8s","9s","Ts"]
		pair.hand.categoryName = "同花顺"
		pair.hand.detailName = "同花顺 · 10高"
		table._on_snapshot_updated(s)
		expect("\n10 高同花顺" in table._status_lbl.text,"long caption wraps with full detail")
		expect(table._status_lbl.get_theme_font_size("font_size")>=14,"legible two-line result")
	GameState.room_left.emit()
	expect(table._focus.entry.is_empty() and table._panels.history.is_empty(),"leave clears selection")
	print("Showdown focus ", "PASS" if failures==0 else "FAIL", " checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))
