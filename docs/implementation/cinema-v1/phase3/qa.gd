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
	for i in 4:
		s.street=["flop","flop","turn","river"][i]
		s.communityCards=[card("Ad"),card("9c"),card("4s"),card("9h"),card("Ac")].slice(0,[3,3,4,5][i])
		s.myEvaluatedHand={"categoryName":["三条","三条","葫芦","四条"][i],"category":[3,3,6,7][i],"detailName":["三张A","三张A","A带9","四张A"][i],"bestFiveIds":[]}
		s.seats[0].evaluatedHand=s.myEvaluatedHand
		s.seats[0].chips=[1800,1800,1600,1300][i]
		s.minRaiseTo=[20,400,500,20][i]
		s.currentHighestBet=[0,200,300,0][i]
		s.totalPot=[400,800,1400,1900][i]
		s.actingSeat=4 if i==0 else 0
		for j in 8:
			var seat=s.seats[4-j if j<4 else j+1]
			seat.name=["蝶姐","刃","老周","莉莎","白石","红玫","银成文","浅田美"][j]
			seat.characterId=[2,1,0,4,5,3,7,6][j]
			seat.isBot=false
			seat.hasCards=j in [0,4] or (j==6 and i==0)
			seat.status="active" if seat.hasCards else "folded"
			seat.erase("lastAction")
			seat.betThisStreet=0
			seat.chips=[1800,1780,1540,1660,1920,2100,1950,1460][j]
			if j in [0,4]:
				seat.betThisStreet=[[0,0],[200,200],[100,300],[0,0]][i][0 if j==0 else 1]
				seat.chips-=[0,0,200,500][i]+seat.betThisStreet
				if i: seat.lastAction={"type":"check" if i==3 else ("bet" if j==0 else ("call" if i==1 else "raise")),"handId":28}
		s.turnDeadline=int(Time.get_unix_time_from_system()*1000)+[16,18,12,5][i]*1000+260
		GameState.snapshot=s
		table._on_snapshot_updated(s)
		await get_tree().process_frame
		if i: dock._top_row.get_child(1).pressed.emit()
		await snap(str(i+1))
		if i==0:
			dock._pre_cf.pressed.emit()
			await snap("pre")
			dock._pre_cf.pressed.emit()
		if i==1:
			dock._top_row.get_child(-1).pressed.emit()
			await snap("slider")
			dock._slider_panel.get_child(0).get_child(-1).pressed.emit()
	s.turnDeadline=int(Time.get_unix_time_from_system()*1000)+24000
	table._on_snapshot_updated(s)
	for id in TableThemes.ORDER:
		AppSettings.table_theme=id
		table._on_table_theme_changed(id)
		await snap(id)
	AppSettings.table_theme="emerald"
	table._on_table_theme_changed("emerald")
	table._live_dealer=true
	table._dealer_vpc.show()
	table._on_snapshot_updated(s)
	await snap("dealer")
	table._live_dealer=false
	table._dealer_vpc.hide()
	s.seats[0].characterId=2
	table._on_snapshot_updated(s)
	table._four_color=true
	table._on_snapshot_updated(s)
	await snap("four")
	table._four_color=false
	table._on_snapshot_updated(s)
	get_window().size=Vector2i(320,740)
	await get_tree().create_timer(.2).timeout
	table.apply_safe_insets(56,34,0,0)
	await snap("safe")
	get_window().size=Vector2i(720,960)
	await get_tree().create_timer(.2).timeout
	table.apply_safe_insets(0,0,0,0)
	await snap("tablet")
	get_window().size=Vector2i(430,932)
	await get_tree().create_timer(.2).timeout
	for count in [2,6,8,9]:
		s.config.maxPlayers=count
		s.mySeatIndex=count-1
		s.actingSeat=count-1
		var seats=s.seats.duplicate(true)
		s.seats=seats.slice(0,count)
		s.seats[0]=s.seats[count-1].duplicate(true)
		s.seats[count-1]=seats[0].duplicate(true)
		for k in count:
			s.seats[k].seatIndex=k
			s.seats[k].hasCards=true
			s.seats[k].status="active"
			s.seats[k].betThisStreet=100
			s.seats[k].lastAction={"type":"call"}
		s.sbSeat=0
		s.bbSeat=1
		s.dealerSeat=count-1
		s.currentHighestBet=100
		s.minRaiseTo=200
		s.pots=[{"amount":700},{"amount":200}]
		table._on_snapshot_updated(s)
		await snap("seats"+str(count))
		s.seats=seats
	s.mySeatIndex=0
	s.actingSeat=0
	s.seats[0].betThisStreet=0
	s.seats[0].chips=1000
	var sent=[]
	dock.action_submitted.disconnect(table._on_action_submitted)
	dock.action_submitted.connect(func(a): sent.append(a))
	dock.update_from_snapshot(s)
	print("reset amount ", dock._raise_to)
	dock._call_btn.pressed.emit()
	dock._raise_btn.pressed.emit()
	dock._fold_btn.pressed.emit()
	dock.set_busy(true)
	dock._fold_btn.pressed.emit()
	dock.set_busy(false)
	assert(sent==[{"type":"call"},{"type":"raise","raiseTo":200},{"type":"fold"}])
	s.minRaiseTo=100
	dock.update_from_snapshot(s)
	dock.set_busy(false)
	dock._on_raise_pressed()
	assert(dock._raise_btn.disabled and sent.size()==3)
	s.minRaiseTo=200
	s.seats[0].chips=40
	dock.update_from_snapshot(s)
	dock._call_btn.pressed.emit()
	assert(sent.pop_back()=={"type":"allin"})
	s.seats[0].chips=150
	dock.update_from_snapshot(s)
	dock._raise_btn.pressed.emit()
	assert(sent.pop_back()=={"type":"allin"})
	s.currentHighestBet=0
	s.minRaiseTo=20
	dock.update_from_snapshot(s)
	dock._call_btn.pressed.emit()
	assert(sent.pop_back()=={"type":"check"})
	s.actingSeat=1
	dock.update_from_snapshot(s)
	dock._pre_cf.pressed.emit()
	s.actingSeat=0
	s.currentHighestBet=20
	dock.update_from_snapshot(s)
	assert(sent.pop_back()=={"type":"fold"})
	print("Action assertions passed")
	get_tree().quit()
func card(v):
	return {"id":v,"suit":{"s":"spades","h":"hearts","c":"clubs","d":"diamonds"}[v[1]],"rank":14 if v[0]=="A" else int(v[0])}
