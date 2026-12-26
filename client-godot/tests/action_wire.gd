extends "res://tests/action_fixture.gd"

# A loopback-only trap for actual game:action frames. No account or real server.
var listener := TCPServer.new()
var peer := WebSocketPeer.new()
var frames := []
var delay_acks := false
var held := []
var client := WebSocketPeer.new()
var buys := []

func _process(_delta: float) -> void:
	if listener.is_connection_available():
		assert(peer.accept_stream(listener.take_connection()) == OK)
	if peer.get_ready_state() == WebSocketPeer.STATE_CLOSED: return
	peer.poll()
	while peer.get_available_packet_count():
		var frame: Dictionary = JSON.parse_string(peer.get_packet().get_string_from_utf8())
		if frame.type == "room:buyChips":
			buys.append(frame)
		elif frame.type in ["room:addBot","room:configureBot"]:
			frames.append(frame)
			peer.send_text(JSON.stringify({"reqId":frame.reqId,"ok":true}))
		elif frame.type == "game:action":
			frames.append(frame.payload)
			if delay_acks:
				held.append(frame.reqId)
			else:
				peer.send_text(JSON.stringify({"reqId":frame.reqId,"ok":true}))

func open_loopback() -> void:
	get_tree().create_timer(10.0).timeout.connect(func(): get_tree().quit(2))
	assert(listener.listen(0,"127.0.0.1") == OK)
	assert(client.connect_to_url("ws://127.0.0.1:%d/ws"%listener.get_local_port()) == OK)
	while client.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
		client.poll()
		await get_tree().process_frame
	assert(client.get_ready_state() == WebSocketPeer.STATE_OPEN)
	NetworkClient._ws = client
	NetworkClient._state = WebSocketPeer.STATE_OPEN
	NetworkClient._last_rx_ms = Time.get_ticks_msec()
	AppSettings.muted = true
	AppSettings.high_fx_quality = false
	add_child(table)
	await sample(3,"river",false,1)
	s = GameState.snapshot
	s.myPlayerId = "0"
	GameState.my_player_id = "0"
	GameState.room_code = s.roomCode
	dock = table._action_dock


func _ready() -> void:
	await open_loopback()
	for chips in [500,50]:
		frames.clear()
		await prepare(chips)
		var caption := dock._pre_call.text
		await tap(dock._pre_call.get_global_rect().get_center())
		show_quote(6,80,2)
		show_quote(7,80,0)
		await get_tree().create_timer(.12).timeout
		print("chips=",chips," selected=",caption," finalPrice=80 frames=",frames)
		expect(frames.is_empty(),"no wire action after price change")
	frames.clear()
	await prepare()
	await tap(dock._pre_call.get_global_rect().get_center())
	show_quote(6,20,2)
	show_quote(7,20,0)
	await get_tree().create_timer(.12).timeout
	print("matchedPrice=20 frames=",frames)
	expect(frames.size()==1 and frames[0].type=="call" and frames[0].turnId==7,"one authorized wire action")
	if "price-only" not in OS.get_cmdline_user_args():
		await late_ack()
		await rebuy()
		await closing_socket()
	NetworkClient.disconnect_from_server()
	peer.close()
	listener.stop()
	print("Action wire ", "PASS" if failures==0 else "FAIL", " checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))

func closing_socket() -> void:
	frames.clear()
	table._sheet.close_sheet(true)
	await prepare(500,20,0)
	expect(dock._can_interact(),"turn actionable before socket close")
	var button := dock._call_btn
	var point := button.get_global_rect().get_center()
	button.button_down.emit()
	client.close()
	expect(client.get_ready_state()==WebSocketPeer.STATE_CLOSING,"close handshake pending")
	button.pressed.emit()
	expect(not dock._can_interact() and not dock._busy,"reject release before network poll")
	NetworkClient._process(0.0)
	expect(NetworkClient.room_recovering and table._link_badge.visible,"closing locks the table immediately")
	expect(not dock._turn_row.visible and dock._info_lbl.text=="正在重连，牌局仍在继续","recovery prompt")
	await tap(point)
	expect(frames.is_empty(),"no send while closing")

func late_ack() -> void:
	delay_acks = true
	frames.clear()
	await prepare(500,20,0)
	await tap(dock._call_btn.get_global_rect().get_center())
	await get_tree().create_timer(.08).timeout
	show_quote(5,20,0)
	await tap(dock._call_btn.get_global_rect().get_center())
	show_quote(6,80,2)
	show_quote(7,80,0)
	await tap(dock._call_btn.get_global_rect().get_center())
	await get_tree().create_timer(.08).timeout
	expect(held.size()==2 and frames[0].turnId==5 and frames[1].turnId==7,"new turn independent of lost ACK")
	if held.size()!=2: return
	peer.send_text(JSON.stringify({"reqId":held[0],"ok":false,"error":"expired"}))
	await get_tree().create_timer(.08).timeout
	expect(dock._busy,"late rejection cannot unlock newer turn")
	await tap(dock._call_btn.get_global_rect().get_center())
	peer.send_text(JSON.stringify({"reqId":held[1],"ok":true}))
	await get_tree().create_timer(.08).timeout
	await tap(dock._call_btn.get_global_rect().get_center())
	await get_tree().create_timer(.08).timeout
	expect(frames.size()==2,"success ACK without state must not permit duplicate send")
	show_quote(8,100,2)
	show_quote(9,100,0)
	expect(not dock._busy,"new authoritative turn actionable")

func _confirm_button() -> Button:
	var choices := table._sheet._footer_box.find_children("*","Button",true,false)
	for b in choices:
		if b.text=="确认补充" and b.is_visible_in_tree(): return b
	return null


func rebuy() -> void:
	s.seats[0].pendingRebuy = 0
	s.seats[0].totalBuyIn = 1000
	s.practice = false
	table._panels.buy(500)
	await get_tree().create_timer(.3).timeout
	var confirm := _confirm_button()
	expect(confirm!=null,"buy dialog")
	if not confirm: return
	var target := confirm.get_global_rect().get_center()
	await tap(target)
	expect(confirm.disabled,"first tap disables synchronously")
	await tap(target)
	await get_tree().create_timer(.2).timeout
	print("buyChips double tap: frames=",buys.size())
	expect(buys.size()==1 and buys[0].payload.amount==500,"one rebuy request during dismissal")
	if buys.size()!=1: return
	table._panels.buy(500)
	expect(not table._sheet.visible,"cannot reopen before ACK")
	peer.send_text(JSON.stringify({"reqId":buys[0].reqId,"ok":true}))
	await get_tree().create_timer(.1).timeout
	table._panels.buy(500)
	expect(not table._sheet.visible,"ACK alone cannot unlock an unconfirmed balance")
	s.seats[0].totalBuyIn += 500
	s.seats[0].pendingRebuy += 500
	table._on_snapshot_updated(s)
	for cause in ["cancel","quote","hand","room","player","background","recovery","session","replace"]:
		table._panels.buy(1000)
		confirm = _confirm_button()
		expect(confirm!=null,"confirmed balance permits fresh proposal")
		if not confirm: return
		match cause:
			"cancel": table._sheet.close_sheet()
			"quote": s.seats[0].chips -= 1
			"hand": s.handNumber += 1
			"room": GameState.room_code = "different"
			"player": GameState.my_player_id = "different"
			"background":
				table.notification(NOTIFICATION_APPLICATION_PAUSED)
				table.notification(NOTIFICATION_APPLICATION_RESUMED)
			"recovery":
				NetworkClient._invalidate_link()
				table._panels.buy(1000)
				expect(not table._sheet.visible,"cannot buy during recovery")
				NetworkClient.confirm_room()
				table._on_snapshot_updated(s)
			"session": GameState.session_reset.emit()
			"replace": table._panels.buy(5000)
		confirm.pressed.emit()
		GameState.room_code = s.roomCode
		GameState.my_player_id = s.myPlayerId
		table._sheet.close_sheet(true)
		await get_tree().create_timer(.06).timeout
		expect(buys.size()==1,"stale confirmation blocked after "+cause)
	table._panels.buy(1000)
	_confirm_button().pressed.emit()
	await get_tree().create_timer(.21).timeout
	expect(buys.size()==2,"fresh confirmation")
	if buys.size()!=2: return
	s.seats[0].totalBuyIn += 1000
	s.seats[0].pendingRebuy += 1000
	table._on_snapshot_updated(s)
	table._panels.buy(1000)
	expect(not table._sheet.visible,"state alone cannot unlock pending request")
	NetworkClient._invalidate_link()
	NetworkClient._fail_all_pending("连接已断开")
	GameState.session_reset.emit()
	NetworkClient.confirm_room()
	table._on_snapshot_updated(s)
	await get_tree().create_timer(.1).timeout
	expect(buys.size()==2,"recovered state never replays a rebuy")
	table._panels.buy(2000)
	_confirm_button().pressed.emit()
	await get_tree().create_timer(.21).timeout
	expect(buys.size()==3,"explicit fresh request only after recovery")
	if buys.size()!=3: return
	peer.send_text(JSON.stringify({"reqId":buys[1].reqId,"ok":true}))
	await get_tree().create_timer(.1).timeout
	table._panels.buy(1000)
	expect(not table._sheet.visible,"stale ACK cannot unlock newer rebuy")
	peer.send_text(JSON.stringify({"reqId":buys[2].reqId,"ok":false,"error":"denied"}))
	await get_tree().create_timer(.1).timeout
	table._panels.buy(1000)
	expect(_confirm_button()!=null,"explicit rejection releases the proposal")
	table._sheet.close_sheet(true)
