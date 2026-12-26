extends Node
## Opt-in. Use an isolated test project with a disposable loopback account DB.
const Quick := preload("res://scripts/ui/QuickPlay.gd")
const Net := preload("res://scripts/autoload/NetworkClient.gd")
var main
var conn := 0
var delays := []
var sizes := []

func _ready() -> void:
	if not ProjectSettings.get_setting("application/config/name").begins_with("DP-test-"):
		get_tree().quit(2)
		return
	get_tree().create_timer(65).timeout.connect(func():get_tree().quit(2))
	var old := "--legacy" in OS.get_cmdline_user_args()
	var url := "ws://127.0.0.1:39671/ws"
	AppSettings.server_url = ""
	main = load("res://scenes/Main.tscn").instantiate()
	add_child(main)
	NetworkClient.connected_to_server.connect(func(): conn+=1)
	NetworkClient.connect_to(url)
	await NetworkClient.connected_to_server
	var auth := {"email":"pacing@example.org","password":"testing123","confirmPassword":"testing123","playerName":"测桌"}
	assert((await NetworkClient.request("auth:register",auth)).ok)
	var login := await NetworkClient.request("auth:login",auth)
	assert(login.ok)
	NetworkClient.set_account(login.data)
	main._show_home(false)
	var quick := Quick.new()
	quick.selection = {"seats":2,"level":"normal","style":"random","paceMode":"fast"}
	quick.setup(main._sheet.open_page("快速开始",-1),"loopback",func(_data):pass)
	var fast := quick.payload()
	main._sheet.close_sheet(true)

	var base: Dictionary = fast.duplicate(true)
	base.config.paceMode = "normal"
	base.config.nextHandSeconds = 5
	await get_tree().process_frame
	await get_tree().process_frame
	await NetworkClient.request("room:list")
	assert(NetworkClient.supports("fastPaceV1") != old)
	if old:
		await main._home._start_quick_play(fast)
		assert(GameState.room_code.is_empty() and not GameState.is_fast() and not main._transition.visible)
		assert((await NetworkClient.request("room:list")).data.rooms.is_empty())
		assert((await NetworkClient.enter_room("room:create",base)).ok)
		assert(not GameState.is_fast())
		await leave()
		print("PACE NETWORK LEGACY PASS")
		get_tree().quit()
		return
	var bad: Dictionary = fast.duplicate(true)
	bad.config.paceMode = "rush"
	assert(not (await NetworkClient.enter_room("room:create",bad)).ok)
	assert((await NetworkClient.request("room:list")).data.rooms.is_empty())
	assert(NetworkClient.supports("characterStyleV1"))
	main._home._open_settings()
	var prefs = main._sheet.page.body.get_node("TablePreferences")
	prefs._choices.fast.button_pressed = true
	prefs._choices.character.button_pressed = true
	var preferred := Quick.new()
	preferred.setup(main._sheet.open_page("快速开始",-1), AppSettings.session_owner,func(_data):pass)
	preferred._change("seats",2)
	assert(preferred.payload()==fast.merged({"botStyle":"character"},true))
	fast = preferred.payload()
	main._sheet.close_sheet(true)
	print("Settings to quick creation PASS")
	for i in 20:
		fast.botStyle = "character" if i%2==0 else "random"
		AppSettings.high_fx_quality = i%2 == 0
		for payload in [base,fast,base]:
			var is_fast: bool = payload.config.paceMode == "fast"
			var joined := Time.get_ticks_msec()
			if is_fast:
				await main._home._start_quick_play(payload)
			else:
				assert((await NetworkClient.enter_room("room:create",payload)).ok)
				main._show_table(false)
			assert(main._table.visible and GameState.is_fast()==is_fast)
			assert(AppSettings.high_fx_quality == (i%2==0))
			var code := GameState.room_code
			assert(not code.is_empty() and int(GameState.snapshot.config.turnSeconds)==30)
			var quote := await NetworkClient.request("room:quote",{"roomCode":code})
			assert(quote.ok and quote.data.paceMode==payload.config.paceMode)
			var list := await NetworkClient.request("room:list")
			assert(list.data.rooms.size()==1 and list.data.rooms[0].paceMode==payload.config.paceMode)
			if is_fast:
				var bots: Array = GameState.snapshot.seats.filter(func(seat):return seat is Dictionary and seat.isBot)
				assert(bots.size()==1 and bots[0].bot.styleSource==payload.botStyle)
				assert(GameState.snapshot.handNumber==1 and not main._transition.visible)
				assert(not main._table._table_felt.dealer.room.is_playing() and CinemaCast.active.is_empty())
				assert(GameState.snapshot.config.nextHandSeconds==3)
				delays.append(Time.get_ticks_msec()-joined)
				if i in [0,10]:
					var hand: int = GameState.snapshot.handNumber
					var cards: Array = GameState.get_my_seat().cards.duplicate(true)
					NetworkClient._ws.close()
					await NetworkClient.disconnected_from_server
					assert(NetworkClient.room_recovering and not NetworkClient.supports("fastPaceV1"))
					await NetworkClient.connected_to_server
					assert(not NetworkClient.room_recovering and GameState.is_fast())
					assert(GameState.get_my_seat().cards==cards and GameState.snapshot.handNumber==hand)
					assert(not VoiceChat.transmitting and not VoiceChat.hands_free)
					await NetworkClient.request("room:list")
			await leave()
		await get_tree().create_timer(.25).timeout
		sizes.append(OS.get_static_memory_usage())
	print("cycles=",sizes," fast enter+quote+list ms=",delays)
	assert((await NetworkClient.request("auth:me")).data.globalChips == 10000)
	assert((await NetworkClient.logout()).ok)
	assert(not GameState.is_fast() and not NetworkClient.supports("fastPaceV1"))
	await spectator_return(url,base,fast)
	print("PACE NETWORK PASS loops=20 rooms=60 connections=",conn)
	get_tree().quit()


func leave() -> void:
	var fast := GameState.is_fast()
	assert((await NetworkClient.request("room:leave")).ok)
	GameState.clear_room()
	main._leave_table(0)
	assert(not GameState.is_fast() and main._home.visible)
	if fast:
		assert(not main._transition.visible and not AudioManager.is_voice_playing())
	main._transition.stop()
	CinemaCast.cancel()
	await get_tree().process_frame

# Use a second local account on this client while another socket owns both
# seats (host + bot). Include real snapshots and a reconnect while observing.
func spectator_return(url: String, normal: Dictionary, fast: Dictionary) -> void:
	var owner := Net.new()
	add_child(owner)
	owner.connect_to(url)
	await owner.connected_to_server
	for client in [owner,NetworkClient]:
		var email := "viewer@example.org" if client == NetworkClient else "owner@example.org"
		var auth := {"email":email,"password":"testing123","confirmPassword":"testing123","playerName":"观战验证"}
		assert((await client.request("auth:register",auth)).ok)
		var login: Dictionary = await client.request("auth:login",auth)
		assert(login.ok)
		if client == NetworkClient:
			NetworkClient.set_account(login.data)
			main._show_home(false)
			# set_account schedules its own capability probe at the end of the frame.
			await get_tree().process_frame
		assert((await client.request("room:list")).ok)
		assert(client.supports("fastPaceV1"))
	var stage = main._table._table_felt.dealer
	AppSettings.high_fx_quality = true
	var voice := AppSettings.character_volume
	for payload in [normal,fast,normal]:
		var quick: bool = payload.config.paceMode == "fast"
		var room: Dictionary = await owner.request("room:create",payload)
		assert(room.ok and (await owner.request("room:start")).ok)
		var join := {"roomCode":room.data.roomCode,"expectedPaceMode":payload.config.paceMode,"playerName":"观战"}
		assert((await NetworkClient.enter_room("room:join",join)).ok)
		main._show_table(false)
		await get_tree().process_frame
		assert(GameState.snapshot.mySeatIndex == null and main._table._watch.is_visible_in_tree())
		assert(GameState.snapshot.seats.all(func(seat):return not seat.get("cards")))
		assert(stage.room.is_playing() == (not quick))
		if quick:
			stage.notification(NOTIFICATION_APPLICATION_PAUSED)
			NetworkClient._ws.close()
			await NetworkClient.disconnected_from_server
			stage.notification(NOTIFICATION_APPLICATION_RESUMED)
			await NetworkClient.connected_to_server
			assert(GameState.room_code == join.roomCode and GameState.snapshot.mySeatIndex == null)
			assert(GameState.is_fast() and not NetworkClient.room_recovering)
			assert(not stage.room.is_playing() and not stage.action.is_playing() and stage._media.is_empty())
			assert(not VoiceChat.transmitting and not VoiceChat.hands_free)
		assert(AppSettings.high_fx_quality and AppSettings.character_volume == voice)
		await leave()
		assert((await owner.request("room:leave")).ok)
	assert((await NetworkClient.request("auth:me")).data.globalChips == 10000)
	assert((await NetworkClient.logout()).ok)
	assert(not stage._prepared and stage._media.is_empty())
	owner.disconnect_from_server()
	owner.queue_free()
	print("V04 observer account switch 3 rooms, fast reconnect and normal return PASS")
