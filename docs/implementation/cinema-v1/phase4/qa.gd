extends Node
## Offline desktop checks. Run with the isolated scene described in README.md.
var output := OS.get_environment("CINEMA_QA_OUTPUT")

func snap(n):
	await get_tree().create_timer(.45).timeout
	await RenderingServer.frame_post_draw
	var result = get_viewport().get_texture().get_image().save_png(output.path_join(n+".png"))
	assert(result==OK)
	print("saved ",n)
func _ready():
	if output.is_empty() or not OS.is_debug_build():
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	AppSettings.muted=true
	AppSettings.table_theme="emerald"
	var table=TableView.new()
	add_child(table)
	table.apply_safe_insets(0,0,0,0)
	var dock=table._action_dock
	var s={"config":{"smallBlind":10,"bigBlind":20,"initialChips":2000,"maxPlayers":9,"ante":0},"myPlayerId":"local-0","mySeatIndex":0,"hostId":"local-0","seats":[],"practice":true}
	for i in 9:
		s.seats.append({"id":"local-%d"%i,"seatIndex":i,"characterId":0,"avatarId":i,"isHost":i==0,"status":"active","hasCards":true,"betThisStreet":0,"connected":true})
	GameState.my_player_id=s.myPlayerId
	GameState.room_code="862519"
	s.roomCode="862519"
	s.handNumber=28
	s.sbSeat=4
	s.bbSeat=5
	s.dealerSeat=3
	s.pots=[]
	s.seats[0].name="龙哥"
	s.seats[0].cards=[card("As"),card("Ah")]
	s.turnDurationMs=24000
	var panels=table._panels
	for k in 9:
		var p=s.seats[k]
		p.name=["龙哥","莉莎","老周","刃","蝶姐","白石","红玫","银成文","浅田美"][k]
		p.characterId=[0,4,0,1,2,5,3,7,6][k]
		p.chips=[1800,2160,2040,2280,1600,1720,2100,1950,1550][k]
		p.totalBuyIn=2000
		p.totalBetThisHand=200 if k in [0,4,5] else 0
		p.pendingRebuy=0
		p.isBot=false
		p.hasCards=k in [0,4,5]
		p.status="active" if p.hasCards else "folded"
		if k in [4,5]:
			p.betThisStreet=200
			p.lastAction={"type":"bet" if k==4 else "call"}
	s.street="flop"
	s.totalPot=800
	s.currentHighestBet=200
	s.minRaiseTo=400
	s.actingSeat=0
	s.myEvaluatedHand=ev("三条","三张A",3,[])
	s.communityCards=cards(["Ad","9c","4s"])
	var wait=s.duplicate(true)
	wait.handNumber=0
	wait.street="waiting"
	wait.totalPot=0
	wait.communityCards=[]
	wait.myEvaluatedHand=null
	wait.actingSeat=null
	wait.sbSeat=null
	wait.bbSeat=null
	wait.dealerSeat=null
	for k in 9:
		if k not in [0,3,4,5]:
			wait.seats[k]=null
			continue
		var p=wait.seats[k]
		p.chips=2000
		p.hasCards=false
		p.status="waiting_next_hand"
		p.cards=null
		p.betThisStreet=0
		p.erase("lastAction")
		if k in [3,5]:
			p.isBot=true
			p.bot={"level":"hard" if k==5 else "normal","style":"solid"}
	render(table,wait)
	await snap("01")
	panels.bot(wait.seats[3])
	await snap("03")
	table._sheet.close_sheet(true)
	var watch=s.duplicate(true)
	watch.mySeatIndex=null
	watch.myPlayerId="observer"
	watch.seats[8]=null
	watch.seats[0].cards=null
	watch.myEvaluatedHand=null
	render(table,watch)
	await snap("02")
	assert(table._seat_pods[8]._can_sit and not dock._turn_row.visible)
	panels.choose_seat(8)
	await snap("seat")
	table._sheet.close_sheet(true)
	render(table,s)
	panels.menu()
	await snap("04")
	panels.buy()
	await snap("05")
	panels.ledger()
	await snap("16")
	table._sheet.close_sheet(true)
	s.seats[0].pendingRebuy=1000
	render(table,s)
	dock._top_row.get_child(1).pressed.emit()
	await snap("15")
	var a=s.duplicate(true)
	a.handNumber=29
	a.dealerSeat=0
	a.currentHighestBet=0
	a.totalPot=4600
	a.actingSeat=null
	a.pots=[pool("主池",3000,[0,4,5]),pool("边池1",1600,[0,5])]
	for k in 9:
		if k not in [0,4,5]:
			a.seats[k]=null
			continue
		var p=a.seats[k]
		p.cards=cards({0:["9s","9h"],4:["Ks","Kh"],5:["As","Ah"]}[k])
		p.status="allin"
		p.chips=0
		p.totalBetThisHand=1000 if k==4 else 1800
		p.pendingRebuy=0
		p.betThisStreet=0
		p.lastAction={"type":"allin"}
	for i in 2:
		a.street="flop" if i==0 else "turn"
		a.communityCards=cards(["Kd","9c","4s","7h"].slice(0,3+i))
		a.myEvaluatedHand=ev("三条","三张9",3,[])
		render(table,a)
		await snap("0"+str(7+i))
	panels.pools()
	await snap("pools")
	table._sheet.close_sheet(true)
	a.street="showdown"
	a.communityCards=cards(["Kd","9c","4s","7h","Kc"])
	a.myEvaluatedHand=ev("葫芦","9 带 K",6,["9s","9h","9c","Kd","Kc"])
	a.seats[0].evaluatedHand=a.myEvaluatedHand
	a.seats[4].evaluatedHand=ev("四条","四条 K",7,["Ks","Kh","Kd","Kc","9c"])
	a.seats[5].evaluatedHand=ev("两对","A 和 K",2,["As","Ah","Kc","Kd","9c"])
	a.showdownResults=[award(a,0,[4]),award(a,1,[0])]
	a.seats[0].chips=1600
	a.seats[4].chips=3000
	render(table,a)
	await snap("09")
	panels.results(29)
	await snap("10")
	panels.results(29,1)
	await snap("14")
	assert(panels.history[29].showdownResults[1].winners[0].amount==1600)
	GameState.hand_logs.append({"handNumber":28,"blinds":"10/20","pot":800,"board":s.communityCards,"events":[]})
	GameState.hand_logs.append({"handNumber":29,"blinds":"10/20","pot":4600,"board":a.communityCards,"events":[
		{"text":"翻牌前　·　三人各入池 100"},{"text":"翻牌","cards":a.communityCards.slice(0,3)},
		{"text":"蝶姐 · 全下 900"},{"text":"白石 · 全下 1,700"},{"text":"龙哥 · 跟注全下 1,700","isMe":true},
		{"text":"转牌 / 河牌","cards":a.communityCards.slice(3)},{"text":"主池 · 蝶姐　四条 K　+3,000"},{"text":"边池 · 龙哥　葫芦　+1,600"}]})
	panels.logs()
	await snap("06")
	table._sheet.close_sheet(true)
	a.nextHandAt=now()+6250
	render(table,a)
	await snap("13")
	var tie=a.duplicate(true)
	tie.handNumber=31
	tie.seats[5]=null
	tie.bbSeat=4
	tie.sbSeat=0
	tie.totalPot=1000
	tie.pots=[pool("主池",1000,[0,4])]
	tie.communityCards=cards(["5c","6h","7s","8d","9c"])
	tie.myEvaluatedHand=ev("顺子","9 高",4,["5c","6h","7s","8d","9c"])
	for k in [0,4]:
		var p=tie.seats[k]
		p.cards=cards(["Js","Jh"] if k==0 else ["Qh","Qd"])
		p.evaluatedHand=tie.myEvaluatedHand
		p.chips=1500
		p.totalBetThisHand=500
	tie.showdownResults=[award(tie,0,[0,4])]
	render(table,tie)
	panels.results(31)
	await snap("11")
	table._sheet.close_sheet(true)
	var walk=s.duplicate(true)
	walk.handNumber=32
	walk.totalPot=400
	walk.street="showdown"
	walk.actingSeat=null
	walk.pots=[pool("主池",400,[0])]
	walk.seats[0].chips=2200
	walk.seats[0].pendingRebuy=0
	walk.seats[0].canShowCards=true
	walk.seats[0].evaluatedHand=null
	walk.showdownResults=[award(walk,0,[0])]
	for k in range(1,9):
		walk.seats[k]=null
	render(table,walk)
	await snap("12")
	dock._options.get_child(0).pressed.emit()
	assert(table._declined==32)
	walk.seats[0].canShowCards=false
	walk.seats[0].hasShownCards=true
	render(table,walk)
	await snap("18")
	wait.street="preflop"
	wait.handNumber=1
	wait.dealerSeat=0
	wait.sbSeat=3
	wait.bbSeat=4
	wait.seats[0].cards=cards(["As","Ah"])
	wait.myEvaluatedHand=ev("口袋对子","一对 A",1,[])
	wait.totalPot=30
	wait.currentHighestBet=20
	wait.minRaiseTo=40
	wait.actingSeat=5
	for k in [0,3,4,5]:
		wait.seats[k].status="active"
		wait.seats[k].hasCards=true
	for k in [3,4]:
		var p=wait.seats[k]
		p.betThisStreet=10 if k==3 else 20
		p.chips-=p.betThisStreet
		p.lastAction={"type":"sb" if k==3 else "bb"}
	render(table,wait)
	await snap("17")
	wait.handNumber=30
	wait.seats[3]=null
	wait.seats[5]=null
	wait.actingSeat=0
	wait.sbSeat=0
	wait.seats[0].chips=1590
	wait.seats[0].cards=cards(["Qs","Qh"])
	wait.seats[0].betThisStreet=10
	wait.seats[0].lastAction={"type":"sb"}
	wait.seats[4].chips=2980
	wait.myEvaluatedHand=ev("口袋对子","一对 Q",1,[])
	render(table,wait)
	await snap("19")
	assert(table._seat_pods[0]._role.text=="D/SB")
	assert(dock._turn_row.visible and dock._to_call==10)
	get_window().size=Vector2i(320,740)
	await get_tree().create_timer(.25).timeout
	table.apply_safe_insets(56,34,0,0)
	table._sheet.apply_safe_insets(56,34,0,0)
	panels.results(29,1)
	await snap("safe")
	table._sheet.close_sheet(true)
	get_window().size=Vector2i(720,960)
	await get_tree().create_timer(.25).timeout
	table.apply_safe_insets(0,0,0,0)
	table._sheet.apply_safe_insets(0,0,0,0)
	render(table,wait)
	panels.menu()
	await snap("tablet")
	print("Table states passed")
	get_tree().quit()

func now():
	return int(Time.get_unix_time_from_system()*1000)

func render(table,s):
	s.turnDeadline=now()+18200 if s.actingSeat!=null else null
	GameState.snapshot=s
	GameState.my_player_id=s.myPlayerId
	table._on_snapshot_updated(s)

func ev(category,detail,score,ids):
	return {"categoryName":category,"detailName":detail,"score":score,"bestFiveIds":ids}

func pool(label,amount,ids):
	return {"label":label,"amount":amount,"eligiblePlayerIds":ids.map(func(k): return "local-%d"%k)}

func award(s,index,ids):
	var pot=s.pots[index]
	var winners=[]
	for k in ids:
		var p=s.seats[k]
		winners.append({"playerId":p.id,"playerName":p.name,"seatIndex":k,"amount":int(pot.amount/ids.size()),"hand":p.evaluatedHand})
	return {"potLabel":pot.label,"potAmount":pot.amount,"winners":winners}

func cards(ids):
	return ids.map(func(v): return card(v))

func card(v):
	return {"id":v,"suit":{"s":"spades","h":"hearts","c":"clubs","d":"diamonds"}[v[1]],"rank":{"A":14,"K":13,"Q":12,"J":11}.get(v[0],int(v[0]))}
