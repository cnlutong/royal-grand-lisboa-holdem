extends "res://tests/action_fixture.gd"

func _ready() -> void:
	AppSettings.muted = true
	AppSettings.high_fx_quality = false
	add_child(table)
	await sample(3,"river",false,1)
	s = GameState.snapshot
	s.myPlayerId = "0"
	GameState.my_player_id = "0"
	dock = table._action_dock
	dock.action_submitted.disconnect(table._on_action_submitted)
	dock.action_submitted.connect(func(payload): sent.append(payload))
	table.toast_requested.connect(func(text,_error): notes.append(text))
	for chips in [500,50]:
		await prepare(chips)
		var caption := dock._pre_call.text
		await tap(dock._pre_call.get_global_rect().get_center())
		show_quote(6,80,2)
		show_quote(7,80,0)
		print("chips=",chips," selected=",caption," finalPrice=80 submissions=",sent)
		expect(sent.is_empty(),"priced pre-call cannot follow a raise or become all-in")
		expect(notes==["跟注额变化，请重新选择"],"non-modal cancellation reason")
	for mode in ["normal","fast"]:
		s.config.paceMode = mode
		await pre_actions()
		await preset_input()
		await physical_input()
		await held_slider()
		await cancellations()
	print("Action intent ", "PASS" if failures==0 else "FAIL", " checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))


func click(button: Button) -> void:
	await tap(button.get_global_rect().get_center())


func event_at(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = point
	get_viewport().push_input(event,true)


func touch(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.pressed = down
	event.position = get_viewport().get_screen_transform() * point
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await get_tree().process_frame


func pre_actions() -> void:
	await prepare()
	var idle := dock._pre_call.get_theme_stylebox("normal")
	expect(idle == dock._pre_any.get_theme_stylebox("normal"),"share inactive panels")
	await click(dock._pre_call)
	var active := dock._pre_call.get_theme_stylebox("normal")
	expect(active != idle and dock._pre_any.get_theme_stylebox("normal") == idle,"select one pre-action only")
	for i in [6,7,8]:
		show_quote(i,20,2)
		expect(dock._pre_call.get_theme_stylebox("normal") == active,"same quote preserves active panel")
		expect(dock._pre_call.text == "✓ 跟 20" and dock._pre_call.accessibility_name == "跟 20","exact caption and accessible price")
	show_quote(9,20,0)
	show_quote(9,20,0)
	expect(sent==[{"type":"call","turnId":9}],"preserve priced intent, consume once on correct turn")
	await prepare()
	await click(dock._pre_call)
	await click(dock._pre_call)
	show_quote(7,20,0)
	expect(sent.is_empty(),"disarm")
	await prepare()
	await click(dock._pre_call)
	s.seats[0].chips = 20
	show_quote(7,20,0)
	expect(sent.is_empty(),"same price but becomes all-in")
	await prepare()
	expect("不含全押" in dock._pre_any.text,"explicit risk label")
	await click(dock._pre_any)
	show_quote(6,80,2)
	show_quote(7,120,0)
	expect(sent==[{"type":"call","turnId":7}],"explicit unpriced call")
	await prepare(50)
	await click(dock._pre_any)
	show_quote(6,80,2)
	expect(dock._pre_call.text == "全押须当轮确认" and dock._pre_call.accessibility_name == dock._pre_call.text,"all-in warning replaces the selected price")
	expect(not dock._pre_any.visible and dock._pre_call.disabled,"no preselection when all-in required")
	show_quote(7,80,0)
	expect(sent.is_empty(),"explicit unpriced call stops before all-in")
	expect(dock._call_btn.accessibility_name=="跟全押 50","call risk states exact payment")
	await click(dock._call_btn)
	expect(sent==[{"type":"allin","turnId":7}],"confirm short call in current turn")
	for price in [0,20]:
		await prepare(500,0)
		await click(dock._pre_check)
		show_quote(6,price,2)
		show_quote(7,price,0)
		expect(sent==([{"type":"check","turnId":7}] if price==0 else []),"auto check only when free")
		await prepare(500,0)
		await click(dock._pre_cf)
		show_quote(7,price,0)
		expect(sent==[{"type":"check" if price==0 else "fold","turnId":7}],"check or fold")


func preset_input() -> void:
	await prepare(500,20,0)
	var half := dock._preset_buttons[1]
	var at := half.get_global_rect().get_center()
	expect(half.is_visible_in_tree() and half.accessibility_name == "半池\n70","half-pot quote")
	event_at(at,true)
	s.totalPot = 160
	table._on_snapshot_updated(s)
	event_at(at,false)
	expect(dock._raise_to == 40 and sent.is_empty(),"do not reprice a held preset")
	expect(half == dock._preset_buttons[1] and half.accessibility_name == "半池\n110","refresh amount in place")
	await click(half)
	expect(dock._raise_to == 110 and sent.is_empty(),"preview updated amount without submitting")
	var width := dock.available_width
	dock.available_width = 140
	expect(half.text == "半池" and half.tooltip_text == half.accessibility_name,"compact accessible label")
	dock.available_width = width
	expect(half.text == "半池\n110" and half.tooltip_text.is_empty(),"restore full label")
	await prepare(30,20,0)
	expect(not half.visible and dock._preset_buttons[-1].visible,"only short all-in available")
	await prepare(500,20,0)
	expect(half.visible and half.accessibility_name == "半池\n70","restore half-pot after short stack")


func physical_input() -> void:
	await prepare()
	var at := dock._pre_call.get_global_rect().get_center()
	event_at(at,true)
	show_quote(6,20,0)
	await get_tree().process_frame
	event_at(at,false)
	expect(sent.is_empty(),"down before turn, release during turn")
	expect(not GameState.is_fast() or dock._turn_row.modulate.a==1,"fast controls fully visible on first frame")
	for change in ["turn","price","risk","street","hand","room","seat","menu","background","recovery"]:
		await prepare(500,20,0)
		at = dock._call_btn.get_global_rect().get_center()
		event_at(at,true)
		match change:
			"turn": s.turnId += 1
			"price": s.currentHighestBet = 80
			"risk": s.seats[0].chips = 20
			"street": s.street = "turn"
			"hand": s.handNumber += 1
			"room": s.roomCode += "x"
			"seat": s.mySeatIndex = 2
			"menu":
				table._open_menu_sheet()
				table._sheet.close_sheet(true)
			"background":
				dock.notification(NOTIFICATION_APPLICATION_PAUSED)
				dock.notification(NOTIFICATION_APPLICATION_RESUMED)
			"recovery": GameState.session_reset.emit()
		table._on_snapshot_updated(s)
		event_at(at,false)
		expect(sent.is_empty(),"invalidate held press: "+change)

	await prepare(500,20,0)
	at = dock._call_btn.get_global_rect().get_center()
	event_at(at,true)
	s.stateVersion = int(s.get("stateVersion",10))+1
	table._on_snapshot_updated(s)
	event_at(at,false)
	await click(dock._call_btn)
	expect(sent==[{"type":"call","turnId":5}],"same turn refresh keeps held input, rejects double click")
	await prepare(500,20,0)
	await click(dock._top_row.get_child(-1))
	dock._slider.value = 230
	show_quote(6,80,0)
	dock._slider.value = 410
	expect(not dock._slider_open and not table._preview.visible and dock._raise_to==100,"stale slider drag cleared")
	await click(dock._top_row.get_child(0))
	await click(dock._raise_btn)
	expect(sent==[{"type":"raise","raiseTo":100,"turnId":6}],"legal preset bound to new turn")
	await prepare(500,20,0)
	at = dock._call_btn.get_global_rect().get_center()
	await touch(at,true)
	show_quote(6,80,0)
	await touch(at,false)
	expect(sent.is_empty(),"touch release cannot migrate")
	await touch(at,true)
	await touch(at,false)
	expect(sent==[{"type":"call","turnId":6}],"fresh screen touch accepted")
	await prepare(500,20,0)
	NetworkClient.room_recovering = true
	await click(dock._call_btn)
	expect(sent.is_empty(),"disabled until authoritative recovery")
	NetworkClient.room_recovering = false


func cancellations() -> void:
	for change in ["street","hand","room","stand","recovery","background","disconnect"]:
		await prepare()
		await click(dock._pre_call)
		match change:
			"street": s.street = "turn"
			"hand": s.handNumber += 1
			"room": s.roomCode += "x"
			"stand":
				s.mySeatIndex = null
				table._on_snapshot_updated(s)
				s.mySeatIndex = 0
			"recovery": GameState.session_reset.emit()
			"background":
				dock.notification(NOTIFICATION_APPLICATION_PAUSED)
				dock.notification(NOTIFICATION_APPLICATION_RESUMED)
			"disconnect": dock.suspend_actions()
		show_quote(6,20,0)
		expect(sent.is_empty(),"invalidate preselection: "+change)


func held_slider() -> void:
	await prepare(500,20,0)
	await click(dock._top_row.get_child(-1))
	await get_tree().process_frame
	var rect := dock._slider.get_global_rect()
	var p := rect.get_center()
	var first := dock._slider.value
	event_at(p,true)
	var m := InputEventMouseMotion.new()
	m.button_mask = MOUSE_BUTTON_MASK_LEFT
	m.relative = Vector2(rect.size.x*.25,0)
	m.position = p+m.relative
	get_viewport().push_input(m,true)
	await get_tree().process_frame
	var dragged := dock._slider.value
	show_quote(6,80,0)
	event_at(m.position,false)
	await get_tree().process_frame
	print("mode=",s.config.paceMode," start=",first," dragged=",dragged," opened=",dock._slider_open," raise=",dock._raise_to," submitted=",sent)
	expect(first!=dragged and not dock._slider_open and not table._preview.visible and dock._raise_to==100 and sent.is_empty(),"drag through price change")
