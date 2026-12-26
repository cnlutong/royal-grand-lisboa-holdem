class_name FxDirector
extends Node

var table_fx: TableMotion
var table_view: TableView

var _prev_snap: Dictionary = {}
var _raise_cue := "raise"
var _raised_this_street := false
var _hand_gen: int = 0
var _turn_gen := 0
var _idle_at := 0
var _idle_index := 0
var _last_result := -1
var _background := false
var _paused := false
var _fast_epoch := 0
var _fast_room := ""
var _fast_hand := -1
var _first_room_state := false
var _presented := -1
var _turn_notice := ""
var _hurry_notice := ""


static func touch_haptic() -> void:
	if not GameState.is_fast() and not NetworkClient.room_recovering and DisplayServer.window_is_focused():
		_device_haptic(16)


static func _device_haptic(duration: int) -> void:
	if AppSettings.haptics_enabled and (OS.has_feature("android") or OS.has_feature("ios")):
		Input.vibrate_handheld(duration)


func _pulse(duration: int) -> void:
	if AppSettings.haptics_enabled and not _background and not NetworkClient.table_input_blocked() and not GameState.get_my_seat().is_empty():
		_send_pulse(duration)


func _send_pulse(duration: int) -> void:
	_device_haptic(duration)


func _can_remind() -> bool:
	return GameState.is_my_turn() and not GameState.action_pending() and not _background and not NetworkClient.table_input_blocked()


func _hurry(now_ms: int) -> void:
	var snap := GameState.snapshot
	if not _can_remind() or snap.get("turnDeadline") == null: return
	var remaining := int(snap.turnDeadline) - now_ms
	if remaining <= 0 or remaining > 5000: return
	var key := GameState.turn_key(snap)
	if _hurry_notice == key: return
	_hurry_notice = key
	if AppSettings.hurry_haptics_enabled: _pulse(16)
	if GameState.is_fast(): _fast_dealer("hurry")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED: _paused = true
	if what == NOTIFICATION_APPLICATION_RESUMED: _paused = false
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_background = true
		_invalidate_audio()
	elif not _paused and what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_background = false


func _invalidate_audio() -> void:
	_turn_gen += 1
	_fast_epoch += 1
	if GameState.is_fast(): AudioManager.stop_all_voices()


func _fast_eligible() -> bool:
	return GameState.is_fast() and not _background and not GameState.restoring_snapshot and not NetworkClient.room_recovering


func _fast_snapshot(snap: Dictionary) -> void:
	var room := str(snap.get("roomCode", ""))
	var hand := int(snap.get("handNumber", 0))
	_first_room_state = room != _fast_room
	if _first_room_state or hand != _fast_hand:
		_invalidate_audio()
		_fast_room = room
		_fast_hand = hand
		_presented = -1
		# Entering from the lobby or another table must also release any live frame.
		CinemaCast.cancel()
		AudioManager.stop_sfx()
		if table_view and table_view._table_felt: table_view._table_felt.dealer.stop()
		if table_fx: table_fx.clear()
	var turn := int(snap.get("turnId", -1))
	if snap.get("presentingSeat") == null:
		_presented = maxi(_presented, turn - 1 if snap.get("actingSeat") != null else turn)
		return
	if turn <= _presented: return
	_presented = turn
	if _first_room_state or not _fast_eligible():
		AudioManager.fast_event("late")
		return
	# WebSocketPeer can deliver several overdue states in one poll. Only the
	# still-current action may reach the voice channel at the end of the frame.
	_present_fast.call_deferred(_fast_epoch, AudioManager.fast_action_key(snap))


func _present_fast(epoch: int, key: String) -> void:
	var snap := GameState.snapshot
	if not _fast_eligible() or epoch != _fast_epoch or key != AudioManager.fast_action_key(snap):
		AudioManager.fast_event("late")
		return
	if key.is_empty():
		AudioManager.fast_event("missing")
		return
	var seat: Dictionary = snap.seats[int(snap.presentingSeat)]
	var cue := str(snap.get("presentationCue",""))
	if seat.get("status") == "allin": cue = "allin"
	AudioManager.fast_line(int(seat.get("characterId", -1)), cue)


func _fast_dealer(cue: String) -> void:
	if not _first_room_state and _fast_eligible() and GameState.snapshot.get("presentingSeat") == null:
		AudioManager.fast_line(Characters.DEALER_ID, cue)


func _dealer_move(event: String) -> bool:
	return table_view != null and table_view._table_felt != null and table_view._table_felt.dealer.perform(event)

func play_action(seat: Dictionary, event: String) -> bool:
	if table_view and table_view._table_felt and table_view._table_felt.dealer.started==Engine.get_process_frames():
		return false
	return CinemaCast.table_action(int(seat.get("characterId",-1)),event,table_view,seat)

func _film(seat: Dictionary, event: String) -> bool:
	return CinemaCast.mode != "film" and CinemaCast.film(int(seat.get("characterId",-1)),event,table_view,seat)

func _process(_delta: float) -> void:
	if not table_view or not table_view.is_visible_in_tree(): return
	var local_turn := GameState.is_my_turn()
	if local_turn and (AppSettings.hurry_haptics_enabled or GameState.is_fast()):
		_hurry(int(Time.get_unix_time_from_system() * 1000))
	if not GameState.table_motion_enabled(): return
	if table_fx and not _background and not local_turn and table_fx.needs_result_text() \
			and GameState.snapshot.get("street") in ["waiting", "preflop", "flop", "turn", "river"]:
		table_fx.prepare_result_text()
	var now := Time.get_ticks_msec()
	if now<_idle_at or not CinemaCast.active.is_empty() or local_turn: return
	_idle_at = now+15000
	var snap := GameState.snapshot
	if snap.get("street","") != "waiting": return
	var seats: Array = snap.get("seats",[])
	for n in seats.size():
		_idle_index = (_idle_index+1)%seats.size()
		var seat = seats[_idle_index]
		if seat is Dictionary and seat.get("status") not in ["folded","allin","sitting-out"] and seat.get("connected",true):
			if play_action(seat,"D04"): return


func bind(p_table_fx: TableMotion, p_table_view: TableView) -> void:
	table_fx = p_table_fx
	table_view = p_table_view

	GameState.snapshot_updated.connect(_on_snapshot)
	GameState.hand_started.connect(_on_hand_started)
	GameState.street_changed.connect(_on_street_changed)
	GameState.player_acted.connect(_on_player_acted)
	GameState.allin_triggered.connect(_on_allin)
	GameState.showdown_settled.connect(_on_showdown)
	GameState.my_turn_started.connect(_on_my_turn)
	GameState.room_left.connect(_on_room_left)
	GameState.session_reset.connect(_invalidate_audio)
	NetworkClient.link_changed.connect(func():
		if NetworkClient.room_recovering: _invalidate_audio()
	)


func _on_room_left() -> void:
	_fast_epoch += 1
	_fast_room = ""
	_fast_hand = -1
	_turn_notice = ""
	_hurry_notice = ""
	_presented = -1
	AudioManager.stop_sfx()
	if table_fx: table_fx.clear()
	if table_view and table_view._table_felt: table_view._table_felt.dealer.stop()
	CinemaCast.cancel()
	_last_result = -1
	_prev_snap = {}
	_hand_gen += 1
	AudioManager.stop_all_voices()


func _seat_pos(idx: int) -> Vector2:
	return table_view.get_seat_screen_pos(idx) if table_view else Vector2(215, 460)


func _pot_pos() -> Vector2:
	return table_view.get_pot_screen_pos() if table_view else Vector2(215, 380)


func _dealer_pos() -> Vector2:
	return table_view.get_dealer_hand_screen_pos() if table_view else Vector2(215, 160)


func _on_snapshot(snap: Dictionary) -> void:
	if GameState.is_fast():
		_fast_snapshot(snap)
		return
	# snapshot_updated arrives before player_acted. An unopened postflop
	# street starts at zero while the preflop blinds count as an opening bet.
	var highest := int(snap.get("currentHighestBet", 0))
	var previous := int(_prev_snap.get("currentHighestBet", 0))
	if _prev_snap.is_empty() or snap.get("handNumber") != _prev_snap.get("handNumber") or snap.get("street") != _prev_snap.get("street"):
		_raised_this_street = snap.get("street") == "preflop" and highest > int(snap.get("config", {}).get("bigBlind", 20))
		_raise_cue = "raise"
	elif highest > previous:
		_raise_cue = "bet" if previous == 0 else ("reraise" if _raised_this_street else "raise")
		_raised_this_street = previous > 0
	# Voluntary reveal after an uncontested pot. Ignore reconnects and duplicates.
	if not GameState.restoring_snapshot and snap.get("street") == "showdown" and _prev_snap.get("street") == "showdown" and snap.get("handNumber") == _prev_snap.get("handNumber") and CinemaCast.mode != "film":
		var me := _find_seat_by_id(snap, GameState.my_player_id)
		var prev_me := _find_seat_by_id(_prev_snap, GameState.my_player_id)
		if CinemaCast.has_actor(int(me.get("characterId",-1))) and me.get("hasShownCards", false) and not prev_me.get("hasShownCards", false):
			if not play_action(me,"T12") or not CinemaCast.table_mix:
				AudioManager.play_sfx("reveal")
				AudioManager.bark(int(me.characterId), "reveal", 1.0, false)
	# Keep only the public fields needed by the next transition. The full
	# snapshot also carries cards and a growing history of previous actions.
	_prev_snap = {"handNumber":snap.get("handNumber"),"street":snap.get("street"),"currentHighestBet":highest}
	if snap.get("street") == "showdown":
		var revealed := []
		for seat in snap.get("seats",[]):
			if seat is Dictionary and seat.get("hasShownCards",false):
				revealed.append({"id":seat.get("id",""),"hasShownCards":true})
		_prev_snap.seats = revealed


func _on_hand_started(_hand_num: int) -> void:
	AudioManager.stop_sfx()
	if table_fx: table_fx.clear()
	CinemaCast.cancel()
	if GameState.is_fast():
		_hand_gen += 1
		if GameState.snapshot.get("street") == "preflop": _fast_dealer("deal")
		return
	CinemaCast.hand += 1
	_idle_at = Time.get_ticks_msec()+5000
	var local_seat := GameState.get_my_seat()
	_hand_gen += 1
	AudioManager.stop_all_voices()
	if GameState.restoring_snapshot: return
	if GameState.snapshot.get("street","preflop")=="preflop":
		var dealing := _dealer_move("deal")
		var waiting := not dealing and not local_seat.is_empty() and play_action(local_seat,"T02" if _hand_num%2 else "T03")
		if not waiting or not CinemaCast.table_mix:
			if GameState.snapshot.get("street") == "preflop": AudioManager.play_sfx("deal")
			if not dealing: AudioManager.play_voice(Characters.DEALER_ID, "deal", 0.70, true)

	# Deal two passes from the dealer to active seats.
	var snap := GameState.snapshot
	var seats: Array = snap.get("seats", [])
	var targets: Array[Vector2] = []
	for _round in range(2):
		for i in range(seats.size()):
			var s: Variant = seats[i]
			if s is Dictionary and (bool(s.get("hasCards", false)) or s.get("cards") != null):
				targets.append(_seat_pos(i))
	if table_fx and not targets.is_empty():
		table_fx.deal_cards(_dealer_pos(), targets)


func _on_street_changed(street: String, _cards: Array) -> void:
	if GameState.restoring_snapshot or not (street in ["flop", "turn", "river"]):
		return
	if GameState.is_fast():
		_fast_dealer(street)
		return
	AudioManager.play_sfx(street)
	if CinemaCast.mode!="film" and not _dealer_move(street):
		AudioManager.play_voice(Characters.DEALER_ID, street, 0.85, false)

func _on_player_acted(seat_view: Dictionary, action_type: String, paid: int) -> void:
	if GameState.is_fast(): return
	var amount := paid
	if seat_view.get("lastAction") is Dictionary:
		amount = int(seat_view.lastAction.get("amount",paid)) if action_type=="raise" else paid
	var char_id := int(seat_view.get("characterId", 0))
	var s_idx := int(seat_view.get("seatIndex", 0))
	var is_me := str(seat_view.get("id", "")) == GameState.my_player_id
	var at := table_view.get_wager_origin(s_idx) if table_view else _seat_pos(s_idx)

	# Suppress idle reactions during betting.
	_idle_at = Time.get_ticks_msec()+4800
	if CinemaCast.has_actor(char_id) and action_type!="allin":
		var action: String = {"fold":"T10","check":"T05","call":"T06","bet":"T07","raise":"T08"}.get(action_type,"")
		if action_type=="raise":
			if _raise_cue=="bet": action="T07"
			if _raise_cue=="reraise": action="T09"
			var blind := maxi(1,int(GameState.snapshot.get("config",{}).get("bigBlind",20)))
			if amount>=15*blind and _film(seat_view,"C02"): action=""
		var started := action=="" or play_action(seat_view,action)
		if started and CinemaCast.table_mix:
			# The clip already includes both the line and physical chip sounds.
			if table_fx and paid>0: table_fx.chips_fly(at, _pot_pos(), paid, 1)
			return
	var dealer_started := table_view != null and table_view._table_felt != null and table_view._table_felt.dealer.started==Engine.get_process_frames()
	var can_interrupt := is_me and CinemaCast.mode != "film"
	match action_type:
		"fold":
			AudioManager.play_sfx("fold")
			if not dealer_started: AudioManager.bark(char_id, "fold", 0.75 if is_me else 0.5, can_interrupt)
		"check":
			AudioManager.play_sfx("check")
			if not dealer_started: AudioManager.bark(char_id, "check", 0.65 if is_me else 0.4, can_interrupt)
		"call":
			AudioManager.play_wager("call",paid)
			if not dealer_started: AudioManager.bark(char_id, "call", 0.75 if is_me else 0.5, can_interrupt)
			if table_fx:
				table_fx.chips_fly(at, _pot_pos(), paid, 1)
		"bet", "raise":
			var cue := "bet" if action_type == "bet" else _raise_cue
			AudioManager.play_wager(cue,paid)
			if table_fx:
				table_fx.chips_fly(at, _pot_pos(), paid, 1)
			var snap := GameState.snapshot
			var pot := int(snap.get("totalPot", 0))
			var bb := maxi(1, int(snap.get("config", {}).get("bigBlind", 20)))
			var big := amount >= int(float(maxi(pot, bb * 4)) * 0.72)
			if big:
				if not dealer_started: AudioManager.bark(char_id, cue, 1.0, can_interrupt)
			else:
				if not dealer_started: AudioManager.bark(char_id, cue, 0.85 if is_me else 0.65, can_interrupt)


func _on_allin(seat_view: Dictionary, amount: int) -> void:
	if GameState.is_fast(): return
	var char_id := int(seat_view.get("characterId", 0))
	var s_idx := int(seat_view.get("seatIndex", 0))
	var at := table_view.get_wager_origin(s_idx) if table_view else _seat_pos(s_idx)

	if not GameState.restoring_snapshot: _pulse(65)

	if table_fx: table_fx.chips_fly(at,_pot_pos(),amount,2)
	if CinemaCast.has_actor(char_id):
		var film := _film(seat_view,"C03")
		var started := film or play_action(seat_view,"T11")
		if started and CinemaCast.table_mix: return
		if not film and not GameState.is_my_turn() and CinemaCast.mode!="film":
			AudioManager.short_allin(char_id)
	AudioManager.play_wager("allin",amount)

func _find_seat_by_id(snap: Dictionary, pid: String) -> Dictionary:
	for s in snap.get("seats", []):
		if s is Dictionary and str(s.get("id", "")) == pid:
			return s
	return {}


# Count each payout once, including side pots. A split can still be a net loss.
static func settlement_net(seat: Dictionary, results: Array) -> int:
	var net := -int(seat.get("totalBetThisHand", 0))
	for pot in results:
		for winner in pot.get("winners", []):
			if winner.get("playerId") == seat.get("id"):
				net += int(winner.get("amount", 0))
	return net


static func settlement_cue(seat: Dictionary, results: Array, bb: int) -> String:
	var net := settlement_net(seat, results)
	if net == 0:
		return ""
	if net < 0:
		if int(seat.get("chips", -1)) == 0 and int(seat.get("pendingRebuy", 0)) == 0:
			return "bust"
		return "biglose" if net <= -10 * bb else "lose"
	if net >= 50 * bb:
		return "win3"
	return "win2" if net >= 10 * bb else "win1"


func _on_showdown(results: Array, snap: Dictionary) -> void:
	if results.is_empty():
		return
	var first_pot: Dictionary = results[0]
	var winners: Array = first_pot.get("winners", [])
	if winners.is_empty():
		return

	if _last_result==_hand_gen: return
	_last_result = _hand_gen
	if GameState.restoring_snapshot: return
	if GameState.is_fast():
		if results.size() == 1:
			if winners.size() > 1:
				_fast_dealer("split")
			elif winners[0].get("playerId") == GameState.my_player_id:
				_fast_dealer("win")
		return
	var hero := _find_seat_by_id(snap,GameState.my_player_id)
	var winner := _find_seat_by_id(snap,str(winners[0].get("playerId","")))
	var subject := hero if not hero.is_empty() and hero.get("status") not in ["folded","sitting-out"] else winner
	# Camera may follow another winner. Sound and signed amount stay local.
	var bb := maxi(1, int(snap.get("config", {}).get("bigBlind", 20)))
	var cue := settlement_cue(hero, results, bb) if not hero.is_empty() else ""
	if table_fx and cue:
		var area := table_view.payout_bounds() if table_view else Rect2()
		var center := area.get_center() if area.has_area() else _pot_pos()
		table_fx.show_net(center, settlement_net(hero, results), cue in ["win3", "biglose", "bust"], area.size)
	_cast_result(subject,results,snap)
	if not CinemaCast.table_mix: AudioManager.play_sfx(cue if cue else "payout")
	# A player performance takes priority. Avoid announcing a split across unequal side pots.
	if CinemaCast.active.is_empty() and not AudioManager.is_voice_playing() and results.size()==1:
		if winners.size()>1:
			_dealer_move("split")
		elif str(winners[0].get("playerId",""))==GameState.my_player_id:
			_dealer_move("win")


func _cast_result(subject: Dictionary, results: Array, snap: Dictionary) -> void:
	# Settle all side pots immediately. No timeline callback owns progression.
	var bb := maxi(1,int(snap.get("config",{}).get("bigBlind",20)))
	var paid := {}
	for pot in results:
		for w in pot.get("winners",[]):
			var idx := int(w.get("seatIndex",-1))
			if idx>=0:
				paid[idx] = int(paid.get(idx,0)) + int(w.get("amount",0))
	if table_fx:
		for idx in paid:
			table_fx.chips_fly(_pot_pos(), _seat_pos(idx), paid[idx], 1, true)
	var id := int(subject.get("characterId",-1))
	if not CinemaCast.has_actor(id) or CinemaCast.mode=="film": return
	var cue := settlement_cue(subject,results,bb)
	if cue=="": return
	var event: String = {"win1":"C05","win2":"C06","win3":"C07","lose":"C08","biglose":"C09","bust":"C10"}[cue]
	if event in ["C05","C08"]:
		if not play_action(subject,event): AudioManager.bark(id,cue,.45,false)
	elif not _film(subject,event):
		if not play_action(subject,"T13" if cue.begins_with("win") else "T15") or not CinemaCast.table_mix:
			AudioManager.bark(id,"win1" if cue.begins_with("win") else "lose",.65,false)


func _on_my_turn(snap: Dictionary) -> void:
	# The preceding action may arrive in the same snapshot as our turn.
	# Its short, non-interactive shot stays above the cards and controls.
	if CinemaCast.mode == "film": CinemaCast.cancel()
	_turn_gen += 1
	if not _can_remind(): return
	var key := GameState.turn_key(snap)
	if _turn_notice == key: return
	_turn_notice = key
	_pulse(28)
	if GameState.is_fast(): return
	AudioManager.play_sfx("turn_ding", -2.0)
	var me := GameState.get_my_seat()
	if me.is_empty():
		return
	var highest := int(snap.get("currentHighestBet", 0))
	var my_bet := int(me.get("betThisStreet", 0))
	var to_call := maxi(0, highest - my_bet)
	var bb := maxi(1, int(snap.get("config", {}).get("bigBlind", 20)))
	var pot := int(snap.get("totalPot", 0))
	if to_call >= maxi(bb * 10, int(float(pot) * 0.45)):
		var cid := int(me.get("characterId", 0))
		var hand := _hand_gen
		var turn := _turn_gen
		get_tree().create_timer(3.0).timeout.connect(func():
			if hand == _hand_gen and turn == _turn_gen and GameState.is_my_turn() and not GameState.is_fast() and not _background and CinemaCast.mode != "film":
				if not play_action(me,"T04") or not CinemaCast.table_mix:
					AudioManager.bark(cid, "think", 0.6, false)
		)
