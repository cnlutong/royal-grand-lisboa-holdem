extends Node

func _ready() -> void:
	AppSettings.server_url = ""
	var signed_in = preload("res://scenes/AgeGate.tscn").instantiate()
	NetworkClient.account = {"accountId": 1}
	add_child(signed_in)
	assert(not signed_in.birth.is_visible_in_tree())
	signed_in.free()
	NetworkClient.account.clear()
	var gate = preload("res://scenes/AgeGate.tscn").instantiate()
	add_child(gate)
	assert(not gate.birth.is_visible_in_tree())
	await get_tree().create_timer(1.3).timeout
	assert(gate.birth.is_visible_in_tree() and not gate._art.busy)
	assert(gate._art.compact > 0.99)
	var now := {"year":2026, "month":12, "day":24}
	for date in ["20081224","20080229","19000101"]:
		assert(gate.status(date, now) == "adult")
	for date in ["20081225","20180101","20261224"]:
		assert(gate.status(date, now) == "minor")
	for date in ["","20090229","19000229","20081301","20261225","20080431","20001000"]:
		assert(gate.status(date, now) == "invalid")
	gate.birth.text = "20220101"
	gate._verify()
	assert(gate.submit.disabled and gate.birth.text.is_empty() and not NetworkClient.is_ws_connected())
	print("AGE GATE PASS")
	get_tree().quit()
