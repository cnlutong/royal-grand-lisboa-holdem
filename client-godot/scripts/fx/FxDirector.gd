class_name FxDirector
extends Node

var table_fx: TableFx3D
var table_view: TableView

var _prev_snap: Dictionary = {}
var _raise_cue := "raise"
var _raised_this_street := false
var _hand_gen: int = 0
var _turn_gen := 0
var _idle_at := 0
var _idle_index := 0
var _last_result := -1

func _dealer_move(event: String) -> bool:
	return table_view != null and table_view._table_felt != null and table_view._table_felt.dealer.perform(event)

func play_action(seat: Dictionary, event: String) -> bool:
	if table_view and table_view._table_felt and table_view._table_felt.dealer.started==Engine.get_process_frames():
		return false
	return CinemaCast.table_action(int(seat.get("characterId",-1)),event,table_view,seat)

func _film(seat: Dictionary, event: String) -> bool:
	return CinemaCast.mode != "film" and CinemaCast.film(int(seat.get("characterId",-1)),event,table_view,seat)

func _process(_delta: float) -> void:
	if not table_view or not table_view.is_visible_in_tree() or not AppSettings.high_fx_quality: return
	var now := Time.get_ticks_msec()
	if now<_idle_at or not CinemaCast.active.is_empty() or GameState.is_my_turn(): return
	_idle_at = now+15000
	var snap := GameState.snapshot
	if snap.get("street","") != "waiting": return
	var seats: Array = snap.get("seats",[])
	for n in seats.size():
		_idle_index = (_idle_index+1)%seats.size()
		var seat = seats[_idle_index]
		if seat is Dictionary and seat.get("status") not in ["folded","allin","sitting-out"] and seat.get("connected",true):
			if play_action(seat,"D04"): return


func bind(p_table_fx: TableFx3D, p_table_view: TableView) -> void:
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


func _on_room_left() -> void:
	if table_view and table_view._table_felt: table_view._table_felt.dealer.stop()
	CinemaCast.cancel()
	_last_result = -1
	_prev_snap = {}
	_hand_gen += 1
	AudioManager.stop_all_voices()


func _seat_pos(idx: int) -> Vector2:
	return table_view.get_seat_screen_pos(idx) if table_view else Vector2(215, 460)


func _bet_pos(idx: int) -> Vector2:
	return table_view.get_bet_screen_pos(idx) if table_view else Vector2(215, 460)


func _pot_pos() -> Vector2:
	return table_view.get_pot_screen_pos() if table_view else Vector2(215, 380)


func _board_pos(idx: int) -> Vector2:
	return table_view.get_board_card_screen_pos(idx) if table_view else Vector2(215, 440)


func _dealer_pos() -> Vector2:
	return table_view.get_dealer_hand_screen_pos() if table_view else Vector2(215, 160)


func _on_snapshot(snap: Dictionary) -> void:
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
	# Detect street sweep (chips moving from seat bets into center pot)
	if not _prev_snap.is_empty():
		var prev_street := str(_prev_snap.get("street", ""))
		var curr_street := str(snap.get("street", ""))
		if prev_street != curr_street and curr_street in ["flop", "turn", "river", "showdown"]:
			var prev_seats: Array = _prev_snap.get("seats", [])
			var bb := maxi(1, int(snap.get("config", {}).get("bigBlind", 20)))
			var pot := _pot_pos()
			var swept := 0
			for i in range(prev_seats.size()):
				var ps: Variant = prev_seats[i]
				if ps is Dictionary and int(ps.get("betThisStreet", 0)) > 0:
					var bet_amt := int(ps["betThisStreet"])
					var cnt := clampi(4 + int(bet_amt / bb), 4, 14)
					if table_fx:
						table_fx.chips_fly(_bet_pos(i), pot, cnt, 2 if bet_amt >= bb * 20 else 1)
					swept += 1
			if swept > 0:
				AudioManager.play_sfx("chip", 0.0, 1.04)
	# Voluntary reveal after an uncontested pot. Ignore reconnects and duplicates.
	if snap.get("street") == "showdown" and _prev_snap.get("street") == "showdown" and snap.get("handNumber") == _prev_snap.get("handNumber") and CinemaCast.mode != "film":
		var me := _find_seat_by_id(snap, GameState.my_player_id)
		var prev_me := _find_seat_by_id(_prev_snap, GameState.my_player_id)
		if CinemaCast.has_actor(int(me.get("characterId",-1))) and me.get("hasShownCards", false) and not prev_me.get("hasShownCards", false):
			play_action(me,"T12")
			AudioManager.bark(int(me.characterId), "reveal", 1.0, false)
	_prev_snap = snap.duplicate(true)


func _on_hand_started(_hand_num: int) -> void:
	CinemaCast.cancel()
	CinemaCast.hand += 1
	_idle_at = Time.get_ticks_msec()+5000
	var local_seat := GameState.get_my_seat()
	_hand_gen += 1
	AudioManager.play_sfx("card")
	AudioManager.stop_all_voices()
	if GameState.snapshot.get("street","preflop")=="preflop" and not _dealer_move("deal"):
		if not local_seat.is_empty(): play_action(local_seat,"T02" if _hand_num%2 else "T03")
		AudioManager.play_voice(Characters.DEALER_ID, "deal", 0.70, true)

	# 3D spinning cards dealt from Chief Dealer's hands to every active player (2 rounds)
	var snap := GameState.snapshot
	var seats: Array = snap.get("seats", [])
	var targets: Array[Vector2] = []
	for _round in range(2):
		for i in range(seats.size()):
			var s: Variant = seats[i]
			if s is Dictionary and (bool(s.get("hasCards", false)) or s.get("cards") != null):
				targets.append(_seat_pos(i))
	if table_fx and not targets.is_empty():
		table_fx.deal_cards(_dealer_pos(), targets, 0.055)


func _on_street_changed(street: String, cards: Array) -> void:
	if not (street in ["flop", "turn", "river"]):
		return
	AudioManager.play_sfx("card")
	if CinemaCast.mode!="film" and not _dealer_move(street):
		AudioManager.play_voice(Characters.DEALER_ID, street, 0.85, false)

	var col := UiTheme.MAGENTA if street == "river" else (UiTheme.CYAN if street == "turn" else UiTheme.GOLD)
	var idx := clampi(cards.size() - 1, 0, 4)
	var cpos := _board_pos(idx)
	if table_fx:
		if street == "flop":
			for k in range(mini(3, cards.size())):
				table_fx.reveal_burst(_board_pos(k), UiTheme.GOLD)
		else:
			table_fx.reveal_burst(cpos, col)
			table_fx.impact(cpos, col, 1.25 if street == "river" else 0.95)


func _on_player_acted(seat_view: Dictionary, action_type: String, amount: int) -> void:
	var char_id := int(seat_view.get("characterId", 0))
	var s_idx := int(seat_view.get("seatIndex", 0))
	var is_me := str(seat_view.get("id", "")) == GameState.my_player_id
	var at := _seat_pos(s_idx)
	var bet := _bet_pos(s_idx)

	# User's own actions interrupt normal dialogue only when no cut-in ultimate is playing!
	_idle_at = Time.get_ticks_msec()+4800
	if CinemaCast.has_actor(char_id) and action_type!="allin":
		var action: String = {"fold":"T10","check":"T05","call":"T06","bet":"T07","raise":"T08"}.get(action_type,"")
		if action_type=="raise":
			if _raise_cue=="bet": action="T07"
			if _raise_cue=="reraise": action="T09"
			var blind := maxi(1,int(GameState.snapshot.get("config",{}).get("bigBlind",20)))
			if amount>=15*blind and _film(seat_view,"C02"): action=""
		if action!="": play_action(seat_view,action)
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
			AudioManager.play_sfx("chip")
			if not dealer_started: AudioManager.bark(char_id, "call", 0.75 if is_me else 0.5, can_interrupt)
			if table_fx:
				table_fx.chips_fly(at, bet, 6, 1)
		"bet", "raise":
			AudioManager.play_sfx("chip", 1.5, 1.08)
			if table_fx:
				table_fx.chips_fly(at, bet, 11, 1)
			var snap := GameState.snapshot
			var pot := int(snap.get("totalPot", 0))
			var bb := maxi(1, int(snap.get("config", {}).get("bigBlind", 20)))
			var big := amount >= int(float(maxi(pot, bb * 4)) * 0.72)
			var cue := "bet" if action_type == "bet" else _raise_cue
			if big:
				if not dealer_started: AudioManager.bark(char_id, cue, 1.0, can_interrupt)
				if table_fx:
					table_fx.impact(at, UiTheme.GOLD, 1.05)
			else:
				if not dealer_started: AudioManager.bark(char_id, cue, 0.85 if is_me else 0.65, can_interrupt)


func _on_allin(seat_view: Dictionary, amount: int) -> void:
	var char_id := int(seat_view.get("characterId", 0))
	var s_idx := int(seat_view.get("seatIndex", 0))
	var at := _seat_pos(s_idx)
	var bet := _bet_pos(s_idx)

	Input.vibrate_handheld(65)

	if CinemaCast.has_actor(char_id):
		if table_fx: table_fx.chips_fly(at,bet,12,2)
		if not _film(seat_view,"C03"):
			play_action(seat_view,"T11")
			if not GameState.is_my_turn() and CinemaCast.mode!="film":
				AudioManager.short_allin(char_id)
		return

func _find_seat_by_id(snap: Dictionary, pid: String) -> Dictionary:
	for s in snap.get("seats", []):
		if s is Dictionary and str(s.get("id", "")) == pid:
			return s
	return {}


# Count each payout once, including side pots. A split can still be a net loss.
static func settlement_cue(seat: Dictionary, results: Array, bb: int) -> String:
	var net := -int(seat.get("totalBetThisHand", 0))
	for pot in results:
		for winner in pot.get("winners", []):
			if winner.get("playerId") == seat.get("id"):
				net += int(winner.get("amount", 0))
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
	var hero := _find_seat_by_id(snap,GameState.my_player_id)
	var winner := _find_seat_by_id(snap,str(winners[0].get("playerId","")))
	var subject := hero if not hero.is_empty() and hero.get("status") not in ["folded","sitting-out"] else winner
	_cast_result(subject,results,snap)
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
			if idx>=0 and not paid.has(idx) and table_fx:
				table_fx.chips_fly(_pot_pos(),_seat_pos(idx),8,1)
			paid[idx] = true
	AudioManager.play_sfx("chip")
	var id := int(subject.get("characterId",-1))
	if not CinemaCast.has_actor(id) or CinemaCast.mode=="film": return
	var cue := settlement_cue(subject,results,bb)
	if cue=="": return
	var event: String = {"win1":"C05","win2":"C06","win3":"C07","lose":"C08","biglose":"C09","bust":"C10"}[cue]
	if event in ["C05","C08"]:
		if not play_action(subject,event): AudioManager.bark(id,cue,.45,false)
	elif not _film(subject,event):
		play_action(subject,"T13" if cue.begins_with("win") else "T15")
		AudioManager.bark(id,"win1" if cue.begins_with("win") else "lose",.65,false)


func _on_my_turn(snap: Dictionary) -> void:
	# The preceding action may arrive in the same snapshot as our turn.
	# Its short, non-interactive shot stays above the cards and controls.
	if CinemaCast.mode == "film": CinemaCast.cancel()
	_turn_gen += 1
	Input.vibrate_handheld(28)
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
			if hand == _hand_gen and turn == _turn_gen and GameState.is_my_turn() and CinemaCast.mode != "film":
				play_action(me,"T04")
				AudioManager.bark(cid, "think", 0.6, false)
		)
