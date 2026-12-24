extends "res://tests/table_layout.gd"

func _ready() -> void:
	AppSettings.muted = false
	AppSettings.high_fx_quality = true
	add_child(table)
	await sample(9,"river",false,1)
	var snap := GameState.snapshot
	snap.actingSeat = 0
	snap.currentHighestBet = 60
	snap.minRaiseTo = 100
	snap.totalPot = 320
	snap.seats[0].betThisStreet = 20
	snap.seats[0].chips = 1983
	table._on_snapshot_updated(snap)
	var dock := table._action_dock
	await get_tree().create_timer(.25).timeout
	assert(not table._preview.visible)
	await tap(dock._top_row.get_child(0).get_global_rect().get_center())
	assert(table._preview.visible and table._preview.amount == 80)
	await tap(dock._top_row.get_child(-1).get_global_rect().get_center())
	assert(dock._slider_open)
	dock._slider.value = 1250
	assert(table._preview.amount == 1230)
	await get_tree().create_timer(.3).timeout
	dock._slider.value = dock._slider.max_value
	assert(table._preview.amount == 1983 and dock._raise_to == 2003)
	assert(dock.close_slider())
	await get_tree().process_frame
	await tap(dock._top_row.get_child(-2).get_global_rect().get_center())
	assert(table._preview.amount == 1983)
	dock.action_submitted.disconnect(table._on_action_submitted)
	var actions := []
	dock.action_submitted.connect(func(payload): actions.append(payload))
	await tap(dock._raise_btn.get_global_rect().get_center())
	assert(actions == [{"type":"allin"}] and not table._preview.visible)
	dock._set_raise_to(100)
	dock.suspend_actions()
	assert(not table._preview.visible)
	AudioManager.stop_sfx()
	var amounts := []
	GameState.player_acted.connect(func(seat,_type,paid):
		if seat.seatIndex == 0: amounts.append(paid))
	for move in [["raise",100],["call",30],["allin",2003]]:
		var next := snap.duplicate(true)
		next.seats[0].lastAction = {"type":move[0],"amount":move[1],"handId":123}
		GameState._emit_diffs(snap,next)
	assert(amounts == [80,30,1983])
	AudioManager.play_wager("bet",80)
	await get_tree().create_timer(.12).timeout
	assert(AudioManager._sfx_pool.any(func(player): return player.playing and player.stream in AudioManager._sfx_cache.chip_slide))
	await get_tree().create_timer(.29).timeout
	assert(AudioManager._sfx_pool.any(func(player): return player.playing and player.stream in AudioManager._sfx_cache.chip))
	AudioManager.stop_sfx()
	await get_tree().create_timer(.2).timeout
	print("Wager PASS")
	get_tree().quit()
