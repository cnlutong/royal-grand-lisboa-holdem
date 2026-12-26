extends "res://tests/action_wire.gd"

# Exercise the editor and inspect serialized requests over a loopback socket.
func option(caption: String) -> Button:
	var choices := table._sheet.find_children("*","Button",true,false)
	for b in choices:
		if b.is_visible_in_tree() and b.text.trim_prefix("✓ ")==caption: return b
	failures += 1
	print("FAIL missing option ",caption)
	return null


func save(caption: String) -> Dictionary:
	frames.clear()
	var button := option(caption)
	if not button or button.disabled: return {}
	button.pressed.emit()
	await get_tree().create_timer(.2).timeout
	expect(frames.size()==1,"one confirmed bot edit")
	if frames.size()!=1: return {}
	expect("characterStyleV1" in frames[0].payload.capabilities,"new client sends capability")
	expect(frames[0].type==("room:addBot" if caption=="确认添加" else "room:configureBot"),"correct request")
	return frames[0].payload


func _ready() -> void:
	await open_loopback()
	s.hostId = "0"
	s.practice = true
	s.street = "waiting"
	s.actingSeat = null
	s.seats[2] = null
	var player: Dictionary = s.seats[1]
	player.isBot = true
	player.bot = {"style":"aggressive","styleSource":"character","level":"normal"}
	player.name = "山鸭"
	table._on_snapshot_updated(s)
	var menu := table._panels
	NetworkClient._learn_features({})
	table._on_add_bot_requested(-1)
	expect(option("角色牌风").disabled,"unknown server blocks new binding")
	expect(option("随机").text.begins_with("✓"),"legacy default random")
	var data := await save("确认添加")
	expect(data.get("style")=="random" and not data.has("seatIndex"),"automatic seat")
	for mode in ["normal","fast"]:
		s.config.paceMode = mode
		table._on_snapshot_updated(s)
		NetworkClient._learn_features({"capabilities":["characterStyleV1"]})
		table._seat_pods[2].add_bot_requested.emit(2)
		expect(not option("角色牌风").disabled,"capable server")
		option("高手").pressed.emit()
		option("角色牌风").pressed.emit()
		data = await save("确认添加")
		expect(data.get("level")=="hard" and data.get("style")=="character" and data.get("seatIndex")==2,"explicit add")
		menu.bot(player)
		expect(option("角色牌风").text.begins_with("✓"),"selected source distinguished from resolved style")
		option("新手").pressed.emit()
		data = await save("保存调整")
		expect(data.get("level")=="easy" and data.get("playerId")=="1" and not data.has("style"),"level only")
		menu.bot(player)
		option("稳健").pressed.emit()
		data = await save("保存调整")
		expect(data.get("style")=="solid","explicit manual override")
		player.bot = {"style":"solid","styleSource":"manual","level":"normal"}
		menu.bot(player)
		option("角色牌风").pressed.emit()
		data = await save("保存调整")
		expect(data.get("style")=="character","restore character binding")
		player.bot = {"style":"aggressive","styleSource":"character","level":"normal"}
		NetworkClient._learn_features({})
		menu.bot(player)
		expect(option("角色牌风").disabled,"closed creation gate")
		option("高手").pressed.emit()
		data = await save("保存调整")
		expect(data.get("level")=="hard" and not data.has("style"),"preserve existing binding after rollback")
	player.bot = {"style":"rock","level":"normal"}
	menu.bot(player)
	option("高手").pressed.emit()
	data = await save("保存调整")
	expect(data.get("style")=="rock","legacy server receives concrete style")
	AppSettings.session_owner = "menu-test-"+str(Time.get_ticks_usec())
	NetworkClient._learn_features({"capabilities":["fastPaceV1","characterStyleV1"]})
	menu.menu()
	var before := GameState.snapshot.duplicate(true)
	frames.clear()
	option("开桌偏好").pressed.emit()
	var prefs = table._sheet._body.get_node("TablePreferences")
	prefs._choices.fast.button_pressed = true
	prefs._choices.character.button_pressed = true
	expect(before==GameState.snapshot and frames.is_empty(),"settings do not mutate a live table")
	option("返回牌桌菜单").pressed.emit()
	menu.add_bot(-1)
	expect(option("角色牌风").text.begins_with("✓"),"new bot uses default")
	data = await save("确认添加")
	expect(data.get("style")=="character","confirmed bot follows character")
	menu.bot(player)
	expect(not option("角色牌风").text.begins_with("✓"),"existing style untouched")
	table._sheet.close_sheet(true)
	s.practice = false
	menu.add_bot(-1)
	expect(not table._sheet.visible,"unavailable on human tables")
	s.practice = true
	s.hostId = "1"
	menu.bot(player)
	expect(not table._sheet.visible,"non-host cannot configure")
	NetworkClient.disconnect_from_server()
	peer.close()
	listener.stop()
	print("Bot table ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))
