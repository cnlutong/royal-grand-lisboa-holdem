extends Node
## bash scripts/test-network-recovery.sh pace_fault
const Net := preload("res://scripts/autoload/NetworkClient.gd")
var connections := 0

func login(net: Node, port: int, prefix: String) -> void:
	net.connect_to("ws://127.0.0.1:%d/ws" % port)
	await net.connected_to_server
	var auth := {"email":prefix+"@example.org","password":"testing123","confirmPassword":"testing123","playerName":"测试"}
	assert((await net.request("auth:register",auth)).ok)
	var session: Dictionary = await net.request("auth:login",auth)
	assert(session.ok)
	if net == NetworkClient: net.set_account(session.data)
	await get_tree().process_frame
	await net.request("room:list")
	assert(net.supports("fastPaceV1"))


func lose_ack(request: String, data: Dictionary) -> void:
	var before := connections
	assert(NetworkClient._send_raw({"type":"test:fault","drop":request}) == OK)
	var result := await NetworkClient.enter_room(request,data)
	assert(not result.ok)
	await NetworkClient.connected_to_server
	assert(connections==before+1 and GameState.is_fast() and not NetworkClient.room_recovering)
	assert(not VoiceChat.transmitting and not VoiceChat.hands_free)
	print(request," ACK lost, original seat recovered")


func _ready() -> void:
	if not ProjectSettings.get_setting("application/config/name").begins_with("DP-test-"):
		get_tree().quit(2)
		return
	get_tree().create_timer(110).timeout.connect(func():get_tree().quit(2))
	var host := Net.new()
	add_child(host)
	await login(host,39671,"testhost")
	NetworkClient.connected_to_server.connect(func():connections+=1)
	await login(NetworkClient,39672,"testpacing")
	var payload := {"playerName":"测试","bots":0,"config":{"paceMode":"fast","maxPlayers":2,
		"initialChips":2000,"smallBlind":10,"bigBlind":20,"ante":0,"turnSeconds":60,"nextHandSeconds":5}}
	await lose_ack("room:create",payload)
	assert(NetworkClient.account.globalChips==8000)
	assert((await NetworkClient.request("room:leave")).ok)
	GameState.clear_room()
	var creation: Dictionary = await host.request("room:create",payload)
	assert(creation.ok)
	await lose_ack("room:join",{"playerName":"测试","roomCode":creation.data.roomCode,"expectedPaceMode":"fast"})
	assert(NetworkClient.account.globalChips==8000)
	assert((await host.request("room:start")).ok)
	while GameState.snapshot.handNumber==0: await GameState.snapshot_updated
	if not GameState.is_my_turn():
		assert((await host.request("game:action",{"turnId":int(GameState.snapshot.turnId),"type":"call"})).ok)
	while not GameState.is_my_turn(): await GameState.snapshot_updated
	var turn := int(GameState.snapshot.turnId)
	var count := connections
	assert(NetworkClient._send_raw({"type":"test:fault","drop":"game:action"}) == OK)
	var result := await NetworkClient.request("game:action",{"turnId":turn,"type":"fold"})
	await get_tree().create_timer(.6).timeout
	assert(GameState.snapshot.handNumber>1 and not result.ok)
	print("action ACK lost, pushed hand=",GameState.snapshot.handNumber," connected=",NetworkClient.is_ws_connected()," reconnects=",connections-count)
	assert(NetworkClient.is_ws_connected() and connections==count and not NetworkClient.room_recovering)
	# Hand 2 has started. A cash table may only be left after settlement.
	var actor: Node = NetworkClient if GameState.is_my_turn() else host
	assert((await actor.request("game:action",{"turnId":int(GameState.snapshot.turnId),"type":"fold"})).ok)
	while GameState.snapshot.street!="showdown": await GameState.snapshot_updated
	assert((await NetworkClient.request("room:leave")).ok)
	GameState.clear_room()
	assert((await host.request("room:leave")).ok)
	var total := int((await host.request("auth:me")).data.globalChips) + int((await NetworkClient.request("auth:me")).data.globalChips)
	assert(total == 20000)
	print("PACE FAULT PASS total=",total)
	get_tree().quit()
