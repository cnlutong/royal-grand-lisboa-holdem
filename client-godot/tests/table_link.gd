extends "res://tests/action_fixture.gd"

func _ready() -> void:
	AppSettings.muted = true
	AppSettings.high_fx_quality = false
	add_child(table)
	await sample(3,"river",false,1)
	s = GameState.snapshot
	s.myPlayerId = "0"
	GameState.room_code = s.roomCode
	GameState.my_player_id = "0"
	dock = table._action_dock
	dock.action_submitted.disconnect(table._on_action_submitted)
	dock.action_submitted.connect(func(payload): sent.append(payload))
	await prepare(500,80,0)
	var samples := [100,400,500,300,200,150]
	var expected := [false,false,true,true,true,false]
	for i in samples.size():
		NetworkClient._record_rtt(samples[i])
		expect(table._link_badge.visible==expected[i],"RTT hysteresis "+str(samples[i]))
		if i==2:
			expect(table._link_badge.text=="网络较慢","slow indication")
			await tap(dock._call_btn.get_global_rect().get_center())
			await tap(dock._call_btn.get_global_rect().get_center())
			expect(sent==[{"type":"call","turnId":5}],"slow remains actionable once")
	await prepare()
	await tap(dock._pre_call.get_global_rect().get_center())
	NetworkClient._record_rtt(400)
	NetworkClient._record_rtt(500)
	NetworkClient._invalidate_link()
	expect(table._link_badge.text=="正在重连" and table._link_badge.visible,"reconnect has priority")
	expect(dock._info_lbl.text=="正在重连，牌局仍在继续" and not dock._pre_row.visible,"suspended")
	show_quote(7,20,0)
	expect(sent.is_empty() and not dock._turn_row.visible,"ignore updates during reconnect")
	NetworkClient.confirm_room()
	expect(not dock._turn_row.visible,"no premature enable")
	GameState.session_reset.emit()
	show_quote(7,20,0)
	expect(sent.is_empty() and dock._turn_row.visible and not dock._busy,"restore discards pending pre-action")
	expect("轮到你 · 跟 20" in table._status_lbl.text and table._seconds.visible,"payment and clock")
	print("Table link ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))
