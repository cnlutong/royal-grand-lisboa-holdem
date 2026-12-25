extends Node
## Run through scripts/test-network-recovery.sh weak_link.
var failures := 0
var restored := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func fault(data: Dictionary) -> void:
	data.type = "test:fault"
	var err := NetworkClient._send_raw(data)
	check(err == OK, "fault armed")

func _ready() -> void:
	if not ProjectSettings.get_setting("application/config/name").begins_with("DP-test-"):
		get_tree().quit(1)
		return
	get_tree().create_timer(175).timeout.connect(func(): get_tree().quit(1))
	NetworkClient.connected_to_server.connect(func(): restored += 1)
	NetworkClient.connect_to("ws://127.0.0.1:39672/ws")
	await NetworkClient.connected_to_server
	var auth := {"email":"weak@example.org","password":"testing123","playerName":"测试","confirmPassword":"testing123"}
	var reg := await NetworkClient.request("auth:register",auth)
	check(reg.ok,"register")
	var login := await NetworkClient.request("auth:login",auth)
	NetworkClient.set_account(login.data)
	var room := await NetworkClient.request("room:create",{
		"playerName":"Host","password":"abc","bots":1,
		"config":{"maxPlayers":2,"initialChips":2000,"smallBlind":10,"bigBlind":20,"ante":0,"turnSeconds":120}
	})
	var data: Dictionary = room.data
	GameState.set_session(data.roomCode,data.playerId,data.reconnectToken,data.snapshot)
	var initial := int(GameState.get_my_seat().chips)
	fault({"drop":"room:state"})
	var buy := await NetworkClient.request("room:buyChips",{"amount":100})
	check(buy.ok,"buy acknowledged")
	await get_tree().create_timer(7).timeout
	check(GameState.get_my_seat().chips == initial + 100,"lost final snapshot self-heals")
	var start := await NetworkClient.request("room:start")
	check(start.ok,"start")
	while GameState.snapshot.handNumber != 1:
		await GameState.snapshot_updated
	var cards: Array = GameState.get_my_seat().cards.duplicate(true)
	var before := restored
	fault({"cut":4})
	await NetworkClient.connected_to_server
	check(restored == before+1 and GameState.my_player_id == data.playerId,"repeated drops during resume")
	check(GameState.get_my_seat().cards == cards and NetworkClient.account.handsPlayed == 1,"same cards and hand")
	fault({"blackhole":true})
	await NetworkClient.connected_to_server
	check(GameState.my_player_id == data.playerId and GameState.get_my_seat().cards == cards,"heartbeat timeout recovery")
	fault({"drop":"room:leave"})
	var left := await NetworkClient.request("room:leave")
	if left.ok:
		GameState.clear_room()
	await get_tree().create_timer(7).timeout
	check(GameState.room_code.is_empty(),"lost leave ack clears stale table")
	var rooms := await NetworkClient.request("room:list")
	check(rooms.ok and rooms.data.rooms.is_empty(),"server released table")
	# A blackhole beyond the actual turn deadline must advance play, not restore stale cards.
	var timed := await NetworkClient.request("room:create",{
		"playerName":"Timed","bots":1,
		"config":{"maxPlayers":2,"initialChips":2000,"smallBlind":10,"bigBlind":20,"ante":0,"turnSeconds":5}
	})
	var seat: Dictionary = timed.data
	GameState.set_session(seat.roomCode,seat.playerId,seat.reconnectToken,seat.snapshot)
	var deal := await NetworkClient.request("room:start")
	check(deal.ok,"timed hand started")
	while GameState.snapshot.handNumber != 1:
		await GameState.snapshot_updated
	var old_turn := int(GameState.snapshot.turnId)
	fault({"blackhole":true})
	await NetworkClient.connected_to_server
	check(GameState.my_player_id == seat.playerId and GameState.snapshot.handNumber > 1,"expired turn advances while offline")
	var late := await NetworkClient.request("game:action",{"type":"fold","turnId":old_turn})
	check(not late.ok,"stale action rejected")
	var exit_room := await NetworkClient.request("room:leave")
	check(exit_room.ok,"leave after timeout")
	GameState.clear_room()
	print("WEAK LINK failures=",failures)
	get_tree().quit(failures)
