class_name FxDirector
extends Node

## Complete choreography director (1:1 parity with original packages/client/src/fx/director.ts):
## Drives TableFx3D (3D coins/chips/bills/cards/rings/shatter), HeroCutInStage (full-screen 3D
## character cut-ins with Spirit Stand + all 6 signature 3D abilities), MangaOverlay (per-seat SFX,
## speedlines, impact frames, stamps, rolling jackpot count-up, defeat freeze), and AudioManager!

var manga: MangaOverlay
var table_fx: TableFx3D
var cutin: HeroCutInStage
var table_view: TableView

var _prev_snap: Dictionary = {}
var _prev_others_revealed: bool = false
var _hand_gen: int = 0


func bind(p_manga: MangaOverlay, p_table_fx: TableFx3D, p_cutin: HeroCutInStage, p_table_view: TableView) -> void:
	manga = p_manga
	table_fx = p_table_fx
	cutin = p_cutin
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
	_prev_snap = {}
	_prev_others_revealed = false
	_hand_gen += 1
	AudioManager.stop_all_voices()
	if manga:
		manga.reset_all()
	if cutin:
		cutin.clear_all()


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
	_prev_others_revealed = _has_others_revealed(_prev_snap)
	_prev_snap = snap.duplicate(true)


func _has_others_revealed(snap: Dictionary) -> bool:
	if snap.is_empty() or str(snap.get("street", "")) == "waiting":
		return false
	var my_id := GameState.my_player_id
	for s in snap.get("seats", []):
		if s is Dictionary and str(s.get("id", "")) != my_id:
			var cards: Variant = s.get("cards", null)
			if cards is Array and (cards as Array).size() == 2 and str(s.get("status", "")) != "folded" and not bool(s.get("hasShownCards", false)):
				return true
	return false


func _is_cutin_busy() -> bool:
	return cutin != null and cutin.is_playing_or_queued()


func _run_after_cutin(gen: int, cb: Callable) -> void:
	if not _is_cutin_busy():
		cb.call()
		return
	cutin.queue_drained.connect(func():
		if _hand_gen != gen:
			return
		cb.call()
	, CONNECT_ONE_SHOT)


func _on_hand_started(_hand_num: int) -> void:
	_hand_gen += 1
	var gen := _hand_gen
	if manga:
		manga.reset_all()
	AudioManager.play_sfx("card")
	if _is_cutin_busy():
		cutin.trim_pending()
		_run_after_cutin(gen, func():
			AudioManager.play_voice(Characters.DEALER_ID, "deal", 0.70, true)
		)
	else:
		AudioManager.stop_all_voices()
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
	AudioManager.play_voice(Characters.DEALER_ID, street, 0.85, not _is_cutin_busy())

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
	if manga and street in ["turn", "river"]:
		manga.emit_sfx("ドン!", cpos + Vector2(0, -48), "gold", 30, -8.0, 0.85)
		if street == "river":
			manga.emit_menace(cpos, "ゴゴゴ", "crimson", 2, 1.0)
			manga.emit_impact_frame(false, "magenta")


func _on_player_acted(seat_view: Dictionary, action_type: String, amount: int) -> void:
	var char_id := int(seat_view.get("characterId", 0))
	var s_idx := int(seat_view.get("seatIndex", 0))
	var is_me := str(seat_view.get("id", "")) == GameState.my_player_id
	var at := _seat_pos(s_idx)
	var bet := _bet_pos(s_idx)

	# User's own actions interrupt normal dialogue only when no cut-in ultimate is playing!
	var can_interrupt := is_me and not _is_cutin_busy()
	match action_type:
		"fold":
			AudioManager.play_sfx("fold")
			AudioManager.bark(char_id, "fold", 0.75 if is_me else 0.5, can_interrupt)
		"check":
			AudioManager.play_sfx("check")
			AudioManager.bark(char_id, "check", 0.65 if is_me else 0.4, can_interrupt)
			if manga:
				manga.emit_sfx("トン", at + Vector2(26, -30), "cyan", 22, 10.0, 0.65)
		"call":
			AudioManager.play_sfx("chip")
			AudioManager.bark(char_id, "call", 0.75 if is_me else 0.5, can_interrupt)
			if table_fx:
				table_fx.chips_fly(at, bet, 6, 1)
		"raise":
			AudioManager.play_sfx("chip", 1.5, 1.08)
			if table_fx:
				table_fx.chips_fly(at, bet, 11, 1)
			var snap := GameState.snapshot
			var pot := int(snap.get("totalPot", 0))
			var bb := maxi(1, int(snap.get("config", {}).get("bigBlind", 20)))
			var big := amount >= int(float(maxi(pot, bb * 4)) * 0.72)
			if manga:
				manga.emit_sfx("ドン", at + Vector2(-28, -34), "gold", 26, -12.0, 0.85)
			if big:
				AudioManager.bark(char_id, "bigraise", 1.0, can_interrupt)
				if manga:
					manga.emit_speedlines("gold", 0.6)
					manga.emit_impact_frame(false, "gold")
				if table_fx:
					table_fx.impact(at, UiTheme.GOLD, 1.05)
			else:
				AudioManager.bark(char_id, "raise", 0.85 if is_me else 0.65, can_interrupt)


func _on_allin(seat_view: Dictionary, amount: int) -> void:
	var char_id := int(seat_view.get("characterId", 0))
	var s_idx := int(seat_view.get("seatIndex", 0))
	var at := _seat_pos(s_idx)
	var bet := _bet_pos(s_idx)
	var fighter := Characters.get_fighter(char_id)

	Input.vibrate_handheld(65)

	if manga:
		manga.emit_impact_frame(true, "magenta")
		manga.emit_speedlines("magenta", 1.1)
		manga.emit_menace(at, "ド", "magenta", 3, 1.4)
		manga.emit_ink(at + Vector2(36, -32), Color("#7a0614"), 26.0)
	if table_fx:
		table_fx.impact(at, UiTheme.BLOOD, 1.5)
		table_fx.menacing(at, 2.0)
		table_fx.chips_fly(at, bet, 36, 3)
		table_fx.coin_fountain(at, 2)
	if cutin:
		var gen := _hand_gen
		cutin.enqueue_cutin({
			"character_id": char_id,
			"kind": "allin",
			"tier": 3,
			"player_name": str(seat_view.get("name", fighter["name"])),
			"move_name": "ALL IN!!",
			"caption": "「%s」  %s" % [str(fighter["allin_line"]), UiTheme.format_chips(amount)],
			"amount": 0,
			"voice_char": char_id,
			"voice_cue": "allin",
			"on_start": func():
				if _hand_gen != gen:
					return
				AudioManager.play_sfx("allin_gong", 2.0),
		})
	else:
		AudioManager.play_sfx("allin_gong", 2.0)
		AudioManager.play_voice(char_id, "allin", 1.0, true)


func _find_primary_showdown_loser(snap: Dictionary, winner_ids: Dictionary, my_seat: Dictionary, i_lost: bool) -> Dictionary:
	# Priority 1: If Hero reached showdown and lost, feature Hero's defeat reaction!
	if i_lost and not my_seat.is_empty():
		return my_seat
	# Priority 2: Otherwise pick the showdown contender who lost (prefer busted or largest pot contribution)
	var best: Dictionary = {}
	var best_score := -1
	for raw_s in snap.get("seats", []):
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s
		var pid := str(s.get("id", ""))
		if pid.is_empty() or winner_ids.has(pid):
			continue
		var st := str(s.get("status", ""))
		if st == "folded" or st == "sitting-out":
			continue
		var has_cards := bool(s.get("hasCards", false)) or (s.get("cards") is Array and not (s.get("cards") as Array).is_empty())
		if not has_cards:
			continue
		var busted := int(s.get("chips", 0)) == 0 and int(s.get("pendingRebuy", 0)) == 0
		var score := int(s.get("totalBetThisHand", 0)) + (1000000 if busted else 0)
		if score > best_score:
			best_score = score
			best = s
	return best


func _pick_variant(variants: Array[int]) -> int:
	if variants.is_empty():
		return -1
	return variants[randi() % variants.size()]


func _find_seat_by_id(snap: Dictionary, pid: String) -> Dictionary:
	for s in snap.get("seats", []):
		if s is Dictionary and str(s.get("id", "")) == pid:
			return s
	return {}


func _seat_hand_detail(seat: Dictionary) -> String:
	if seat.is_empty():
		return ""
	var ev: Variant = seat.get("evaluatedHand", null)
	if ev is Dictionary:
		var d := str(ev.get("detailName", ""))
		return d if not d.is_empty() else str(ev.get("categoryName", ""))
	return ""


func _kicker_loss_explanation(my_ev: Variant, win_ev: Variant, winner_name: String, my_detail: String, win_detail: String) -> String:
	if not my_detail.is_empty() and not win_detail.is_empty():
		if my_detail == win_detail and my_ev is Dictionary and win_ev is Dictionary:
			var m_tb: Array = my_ev.get("tiebreakers", [])
			var w_tb: Array = win_ev.get("tiebreakers", [])
			var n := mini(m_tb.size(), w_tb.size())
			for i in range(n):
				var mr := int(m_tb[i])
				var wr := int(w_tb[i])
				if wr != mr:
					var cat := int(win_ev.get("category", 0))
					var label := "大牌" if (cat == 5 or cat == 0) else "踢脚"
					return "同为%s · %s %s 不敌 %s" % [my_detail, label, Characters.rank_label(mr), Characters.rank_label(wr)]
		return "你的%s 不敌 %s的%s" % [my_detail, winner_name, win_detail]
	if not win_detail.is_empty():
		return "%s 以 %s 拿下本局" % [winner_name, win_detail]
	return "%s 赢得本局 · 下手翻盘" % winner_name


func _build_dealer_showdown_spec(
	revealed: bool,
	is_split: bool,
	my_is_split: bool,
	won_main_pot: bool,
	i_won: bool,
	i_lost: bool,
	my_won: int,
	my_seat: Dictionary,
	main_w: Dictionary,
	win_detail: String,
	my_win_detail: String,
	tier: int,
	intensity: int,
	snap: Dictionary
) -> Dictionary:
	var winner_name := str(main_w.get("playerName", "赢家"))
	var winner_amt := int(main_w.get("amount", 0))
	var my_ev: Variant = snap.get("myEvaluatedHand", null)
	if not (my_ev is Dictionary):
		my_ev = my_seat.get("evaluatedHand", null)
	var my_hand_detail := ""
	if my_ev is Dictionary:
		my_hand_detail = str(my_ev.get("detailName", my_ev.get("categoryName", "")))
	if my_hand_detail.is_empty():
		my_hand_detail = _seat_hand_detail(my_seat)
	var hero_hand := my_win_detail if not my_win_detail.is_empty() else (my_hand_detail if not my_hand_detail.is_empty() else win_detail)
	var my_busted := (not my_seat.is_empty()) and int(my_seat.get("chips", 0)) == 0 and int(my_seat.get("pendingRebuy", 0)) == 0

	if revealed:
		if i_won and my_is_split:
			return {
				"dealer_mood": "split",
				"table_pose": "celebrate",
				"player_name": "首席荷官 莉莎 · 势均力敌",
				"move_name": "平分底池！",
				"caption": "%s · 你分得 +%s" % [hero_hand, UiTheme.format_chips(my_won)],
				"voice_cue": "split",
				"voice_variant": -1,
			}
		if i_won and not won_main_pot:
			return {
				"dealer_mood": "win",
				"table_pose": "celebrate",
				"player_name": "首席荷官 莉莎 · 边池胜出",
				"move_name": "拿下边池！",
				"caption": "你的 %s 收回 +%s" % [hero_hand, UiTheme.format_chips(my_won)],
				"voice_cue": "win",
				"voice_variant": -1,
			}
		if i_won and (tier >= 3 or intensity >= 3):
			return {
				"dealer_mood": "fortune",
				"table_pose": "excited",
				"player_name": "首席荷官 莉莎 · 大满贯祝贺",
				"move_name": "恭喜发财!!",
				"caption": "你的 %s 惊艳全场 · +%s" % [hero_hand, UiTheme.format_chips(my_won)],
				"voice_cue": "fortune",
				"voice_variant": -1,
			}
		if i_won and intensity == 1 and tier <= 2:
			return {
				"dealer_mood": "wink",
				"table_pose": "wink",
				"player_name": "首席荷官 莉莎 · 胜者点赞",
				"move_name": "赢得漂亮！",
				"caption": "你的 %s 稳稳拿下 · +%s" % [hero_hand, UiTheme.format_chips(my_won)],
				"voice_cue": "wink",
				"voice_variant": -1,
			}
		if i_won:
			return {
				"dealer_mood": "win",
				"table_pose": "celebrate",
				"player_name": "首席荷官 莉莎 · 胜者祝贺",
				"move_name": "恭喜获胜！",
				"caption": "你的 %s 拿下底池 · +%s" % [hero_hand, UiTheme.format_chips(my_won)],
				"voice_cue": "win",
				"voice_variant": -1,
			}
		if i_lost:
			var vs_cap := _kicker_loss_explanation(my_ev, main_w.get("hand", null), winner_name, my_hand_detail, win_detail)
			if my_busted:
				return {
					"dealer_mood": "bust_consolation",
					"table_pose": "pity",
					"player_name": "首席荷官 莉莎 · 温柔安抚",
					"move_name": "惜败出局",
					"caption": vs_cap,
					"voice_cue": "consolation",
					"voice_variant": -1,
				}
			return {
				"dealer_mood": "consolation",
				"table_pose": "pity",
				"player_name": "首席荷官 莉莎 · 温柔安抚",
				"move_name": "惜败一筹",
				"caption": vs_cap,
				"voice_cue": "consolation",
				"voice_variant": -1,
			}
		if is_split:
			return {
				"dealer_mood": "split",
				"table_pose": "announce",
				"player_name": "首席荷官 莉莎 · 赛果播报",
				"move_name": "平分底池",
				"caption": "%s · 双方均分底池" % win_detail,
				"voice_cue": "split",
				"voice_variant": -1,
			}
		# Third-person observer (folded earlier or spectating): strictly neutral lines (never "恭喜您" or "别灰心")!
		if tier >= 3 or intensity >= 3:
			return {
				"dealer_mood": "announce",
				"table_pose": "excited",
				"player_name": "首席荷官 莉莎 · 赛果播报",
				"move_name": "%s 豪取大奖！" % winner_name,
				"caption": "%s · 赢得 +%s" % [win_detail, UiTheme.format_chips(winner_amt)],
				"voice_cue": "fortune",
				"voice_variant": _pick_variant([2, 3, 5]),
			}
		return {
			"dealer_mood": "announce",
			"table_pose": "announce",
			"player_name": "首席荷官 莉莎 · 赛果播报",
			"move_name": "%s 胜出！" % winner_name,
			"caption": "%s · 赢得 +%s" % [win_detail, UiTheme.format_chips(winner_amt)],
			"voice_cue": "win",
			"voice_variant": _pick_variant([2, 5, 7, 9]),
		}

	# Uncontested win (everyone else folded)
	if i_won:
		return {
			"dealer_mood": "wink",
			"table_pose": "wink",
			"player_name": "首席荷官 莉莎 · 胜者祝贺",
			"move_name": "不战而胜！",
			"caption": "对手全数弃牌 · 你收下 +%s" % UiTheme.format_chips(my_won),
			"voice_cue": "uncontested",
			"voice_variant": -1,
		}
	var my_folded := (not my_seat.is_empty()) and str(my_seat.get("status", "")) == "folded"
	if my_folded:
		return {
			"dealer_mood": "consolation",
			"table_pose": "pity",
			"player_name": "首席荷官 莉莎 · 赛果播报",
			"move_name": "%s 收池" % winner_name,
			"caption": "全员弃牌 · 留得筹码下局再战",
			"voice_cue": "uncontested",
			"voice_variant": _pick_variant([1, 2, 4, 5]),
		}
	return {
		"dealer_mood": "announce",
		"table_pose": "announce",
		"player_name": "首席荷官 莉莎 · 赛果播报",
		"move_name": "不战而胜",
		"caption": "%s 轻松拿下 +%s" % [winner_name, UiTheme.format_chips(winner_amt)],
		"voice_cue": "uncontested",
		"voice_variant": _pick_variant([1, 2, 4, 5]),
	}


func _on_showdown(results: Array, snap: Dictionary) -> void:
	if results.is_empty():
		return
	var gen := _hand_gen
	var first_pot: Dictionary = results[0]
	var winners: Array = first_pot.get("winners", [])
	if winners.is_empty():
		return

	# Wait for any active/queued pre-showdown cut-in (e.g. All-In ultimate) to finish
	# so the first character's animation & audio are never cut off or overlapped!
	_run_after_cutin(gen, func():
		_begin_showdown_sequence(results, snap, gen)
	)


func _begin_showdown_sequence(results: Array, snap: Dictionary, gen: int) -> void:
	if _hand_gen != gen or results.is_empty():
		return
	var first_pot: Dictionary = results[0]
	var winners: Array = first_pot.get("winners", [])
	if winners.is_empty():
		return
	if not cutin:
		AudioManager.stop_all_voices()

	var my_id := GameState.my_player_id
	var bb := maxi(1, int(snap.get("config", {}).get("bigBlind", 20)))
	var pot_total := 0
	var my_won := 0
	var is_split := false
	var my_is_split := false
	var won_main_pot := false
	var my_win_detail := ""
	var winner_ids: Dictionary = {}
	var main_w: Dictionary = winners[0]
	for pot_i in range(results.size()):
		var r: Dictionary = results[pot_i]
		pot_total += int(r.get("potAmount", 0))
		var rw: Array = r.get("winners", [])
		if rw.size() > 1:
			is_split = true
		for w in rw:
			var wid := str(w.get("playerId", ""))
			winner_ids[wid] = true
			if wid == my_id:
				my_won += int(w.get("amount", 0))
				if pot_i == 0:
					won_main_pot = true
				if rw.size() > 1:
					my_is_split = true
				var wh: Variant = w.get("hand", null)
				if wh is Dictionary and my_win_detail.is_empty():
					my_win_detail = str(wh.get("detailName", wh.get("categoryName", "")))
	# If local player is one of the main-pot winners (e.g. split pot), feature local player as primary winner!
	for w in winners:
		if str(w.get("playerId", "")) == my_id:
			main_w = w
			break

	var winner_id := str(main_w.get("playerId", ""))
	var main_seat_idx := int(main_w.get("seatIndex", 0))
	var hand: Variant = main_w.get("hand", null)
	var revealed := false
	for r in results:
		for w in r.get("winners", []):
			if w is Dictionary and w.get("hand") is Dictionary:
				revealed = true
				break
	var category := int(hand.get("category", 0)) if (hand is Dictionary) else 0
	var win_detail := str(hand.get("detailName", hand.get("categoryName", ""))) if (hand is Dictionary) else ""

	var i_won := my_won > 0
	var my_seat := GameState.get_my_seat()
	var my_seat_idx: Variant = snap.get("mySeatIndex", null)
	var i_lost := (not i_won) and revealed and (not my_seat.is_empty()) and str(my_seat.get("status", "")) != "folded"

	var intensity := 1 if pot_total < bb * 15 else (2 if pot_total < bb * 50 else 3)
	var tier := 1
	if category >= 7:
		tier = 4
	elif category >= 5:
		tier = 3
	elif category >= 2:
		tier = 2

	var winner_seat := _find_seat_by_id(snap, winner_id)
	var char_id := int(winner_seat.get("characterId", 0))
	var fighter := Characters.get_fighter(char_id)
	var moves: Array = fighter["moves"]
	var move_name := str(moves[clampi(tier - 1, 0, moves.size() - 1)])

	var winner_money_cb := func():
		if _hand_gen != gen:
			return
		_run_winner_money_burst(results, bb, intensity, i_won, my_won, my_seat_idx, main_seat_idx, gen)

	var dealer_spec := _build_dealer_showdown_spec(
		revealed, is_split, my_is_split, won_main_pot, i_won, i_lost, my_won, my_seat,
		main_w, win_detail, my_win_detail, tier, intensity, snap
	)

	# ── STAGE 0: 先开牌展示！桌面完全无遮挡，让玩家先看清所有底牌、最佳5张牌型与谁赢谁输 ──
	var reveal_wait := 0.95
	if revealed:
		if table_view:
			table_view.look_dealer_at_seat(main_seat_idx)
			table_view.act_dealer("reveal", 1.8)
		AudioManager.play_sfx("card", 0.5, 1.0)

		# Burst sparkles on every revealed contender seat & winning community cards
		var flip_k := 0
		for raw_s in snap.get("seats", []):
			if not (raw_s is Dictionary):
				continue
			var s: Dictionary = raw_s
			var cards_arr: Variant = s.get("cards", null)
			if str(s.get("status", "")) == "folded" or not (cards_arr is Array) or (cards_arr as Array).size() != 2:
				continue
			var s_idx := int(s.get("seatIndex", 0))
			var is_w := winner_ids.has(str(s.get("id", "")))
			var idx_k := flip_k
			var delay_s := float(idx_k) * 0.12
			flip_k += 1
			if idx_k == 0:
				if table_fx:
					table_fx.reveal_burst(_seat_pos(s_idx), UiTheme.GOLD if is_w else UiTheme.CYAN)
			else:
				get_tree().create_timer(delay_s).timeout.connect(func():
					if _hand_gen != gen:
						return
					AudioManager.play_sfx("card", -2.0, 1.0 + delay_s * 0.25)
					if table_fx:
						table_fx.reveal_burst(_seat_pos(s_idx), UiTheme.GOLD if is_w else UiTheme.CYAN)
				)

		# Highlight winning community cards with gentle gold shimmer
		var best_ids: Array = hand.get("bestFiveIds", []) if (hand is Dictionary) else []
		var comm: Array = snap.get("communityCards", [])
		for ci in range(mini(5, comm.size())):
			if comm[ci] is Dictionary and best_ids.has(str(comm[ci].get("id", ""))):
				if table_fx:
					table_fx.reveal_burst(_board_pos(ci), UiTheme.GOLD)

		if not _prev_others_revealed:
			# Crisp short "开牌！" / "请亮牌。" voice (~0.9–1.1s) while players inspect the revealed cards on table
			var open_dur := AudioManager.play_voice(Characters.DEALER_ID, "showdown", 1.0, true, _pick_variant([0, 1, 2]))
			reveal_wait = maxf(2.7, open_dur + 1.45)
		else:
			# All-in runout: cards were already open, still pause clearly so players read the final river showdown!
			AudioManager.play_sfx("win_chime", -3.0, 1.05)
			reveal_wait = 2.45
	else:
		if table_view:
			table_view.look_dealer_at_seat(main_seat_idx)
		reveal_wait = 0.95

	# ── 延迟进入 STAGE 1 (荷官个性化演绎) -> STAGE 2 (赢家角色演绎) -> STAGE 3 (败者角色演绎) -> STAGE 4 (桌面派奖高潮) ──
	get_tree().create_timer(reveal_wait).timeout.connect(func():
		if _hand_gen != gen:
			return
		_start_showdown_performances(
			results, snap, revealed, is_split, i_won, i_lost, my_won, my_seat,
			my_seat_idx, main_w, main_seat_idx, winner_ids, char_id, fighter,
			move_name, win_detail, tier, intensity, dealer_spec, winner_money_cb, gen
		)
	)


func _start_showdown_performances(
	results: Array,
	snap: Dictionary,
	revealed: bool,
	is_split: bool,
	i_won: bool,
	i_lost: bool,
	my_won: int,
	my_seat: Dictionary,
	my_seat_idx: Variant,
	main_w: Dictionary,
	main_seat_idx: int,
	winner_ids: Dictionary,
	char_id: int,
	fighter: Dictionary,
	move_name: String,
	win_detail: String,
	tier: int,
	intensity: int,
	dealer_spec: Dictionary,
	winner_money_cb: Callable,
	gen: int
) -> void:
	if _hand_gen != gen:
		return
	var my_id := GameState.my_player_id
	var d_mood := str(dealer_spec.get("dealer_mood", "announce"))
	var d_pose := str(dealer_spec.get("table_pose", "celebrate"))

	if revealed:
		var loser_seat := _find_primary_showdown_loser(snap, winner_ids, my_seat, i_lost)
		var has_loser := not loser_seat.is_empty()

		if cutin:
			var dealer_start_cb := func():
				if _hand_gen != gen:
					return
				if table_view:
					if (i_won or i_lost) and my_seat_idx != null:
						table_view.look_dealer_at_seat(int(my_seat_idx))
					else:
						table_view.look_dealer_at_seat(main_seat_idx)
					table_view.act_dealer(d_pose, 2.2)
				if d_mood in ["fortune", "win", "wink", "split"]:
					AudioManager.play_sfx("win_chime", -1.0, 1.08)
					if manga:
						manga.emit_speedlines("gold" if d_mood != "split" else "cyan", 0.85)

			var winner_start_cb := func():
				if _hand_gen != gen:
					return
				if table_view:
					table_view.look_dealer_at_seat(main_seat_idx)
					table_view.act_dealer("celebrate", 1.8)

			# ── STAGE 1: 荷官（Chief Dealer）按赢家 / 输家 / 平局 / 旁观者分别播放不同演绎 ──
			cutin.enqueue_cutin({
				"character_id": Characters.DEALER_ID,
				"kind": "dealer",
				"dealer_mood": d_mood,
				"tier": 4 if d_mood == "fortune" else 1,
				"player_name": str(dealer_spec.get("player_name", "首席荷官 莉莎")),
				"move_name": str(dealer_spec.get("move_name", "胜负揭晓")),
				"caption": str(dealer_spec.get("caption", "")),
				"amount": my_won if (i_won and d_mood == "fortune") else 0,
				"voice_char": Characters.DEALER_ID,
				"voice_cue": str(dealer_spec.get("voice_cue", "win")),
				"voice_variant": int(dealer_spec.get("voice_variant", -1)),
				"on_start": dealer_start_cb,
			})

			# ── STAGE 2: 获胜者（Winner）语音 + 必杀动画（若无败者阶段则由此触发桌面派奖高潮） ──
			var winner_opts := {
				"character_id": char_id,
				"kind": "win",
				"tier": tier,
				"player_name": str(main_w.get("playerName", fighter["name"])),
				"move_name": move_name,
				"caption": win_detail,
				"amount": int(main_w.get("amount", 0)),
				"voice_char": char_id,
				"voice_cue": "win%d" % tier,
				"on_start": winner_start_cb,
			}
			if not has_loser:
				winner_opts["callback"] = winner_money_cb
			cutin.enqueue_cutin(winner_opts)

			# ── STAGE 3: 失败者（Loser）语音 + 落败碎裂动画 -> 播完后在无遮挡牌桌上触发 STAGE 4 派奖高潮！ ──
			if has_loser:
				var loser_cid := int(loser_seat.get("characterId", 0))
				var loser_idx := int(loser_seat.get("seatIndex", 0))
				var loser_name := str(loser_seat.get("name", Characters.get_fighter(loser_cid)["name"]))
				var loser_busted := int(loser_seat.get("chips", 0)) == 0 and int(loser_seat.get("pendingRebuy", 0)) == 0
				var loser_is_hero := str(loser_seat.get("id", "")) == my_id
				var loser_cue := "bust" if loser_busted else "lose"
				var loser_hand := _seat_hand_detail(loser_seat)
				var loser_cap := "筹码清零" if loser_busted else (("%s · 惜败" % loser_hand) if not loser_hand.is_empty() else "牌力惜败")

				var loser_start_cb := func():
					if _hand_gen != gen:
						return
					if table_view:
						table_view.look_dealer_at_seat(loser_idx)
					if table_fx:
						table_fx.shatter(_seat_pos(loser_idx))
					AudioManager.play_sfx("fold", 1.0, 0.72)

				var final_table_cb := func():
					if _hand_gen != gen:
						return
					winner_money_cb.call()
					if loser_is_hero and loser_busted and manga:
						get_tree().create_timer(0.55).timeout.connect(func():
							if _hand_gen != gen:
								return
							manga.emit_freeze("再起不能", 1.9)
						)

				cutin.enqueue_cutin({
					"character_id": loser_cid,
					"kind": "lose",
					"tier": 1,
					"player_name": loser_name,
					"move_name": "再起不能!!" if loser_busted else "遗憾落败",
					"caption": loser_cap,
					"amount": 0,
					"voice_char": loser_cid,
					"voice_cue": loser_cue,
					"on_start": loser_start_cb,
					"callback": final_table_cb,
				})
		else:
			winner_money_cb.call()
	else:
		# Uncontested win (everyone else folded): personalized Dealer first -> then Winner steals pot!
		if cutin:
			var uncontested_dealer_cb := func():
				if _hand_gen != gen:
					return
				if table_view:
					table_view.look_dealer_at_seat(main_seat_idx)
					table_view.act_dealer(d_pose, 1.6)

			cutin.enqueue_cutin({
				"character_id": Characters.DEALER_ID,
				"kind": "dealer",
				"dealer_mood": d_mood,
				"tier": 1,
				"player_name": str(dealer_spec.get("player_name", "首席荷官 莉莎")),
				"move_name": str(dealer_spec.get("move_name", "不战而胜")),
				"caption": str(dealer_spec.get("caption", "ALL FOLDED")),
				"amount": 0,
				"voice_char": Characters.DEALER_ID,
				"voice_cue": str(dealer_spec.get("voice_cue", "uncontested")),
				"voice_variant": int(dealer_spec.get("voice_variant", -1)),
				"on_start": uncontested_dealer_cb,
			})
			cutin.enqueue_cutin({
				"character_id": char_id,
				"kind": "win",
				"tier": 1,
				"player_name": str(main_w.get("playerName", fighter["name"])),
				"move_name": "拿下底池",
				"caption": "对手全数弃牌",
				"amount": int(main_w.get("amount", 0)),
				"voice_char": char_id,
				"voice_cue": "steal",
				"callback": winner_money_cb,
			})
		else:
			AudioManager.play_voice(char_id, "steal", 0.9, true)
			if manga:
				manga.emit_stamp("不战而胜", str(main_w.get("playerName", "")), "gold", 1.15)
			winner_money_cb.call()


func _run_winner_money_burst(
	results: Array,
	bb: int,
	intensity: int,
	i_won: bool,
	my_won: int,
	my_seat_idx: Variant,
	main_seat_idx: int,
	gen: int
) -> void:
	if _hand_gen != gen:
		return
	var pot := _pot_pos()
	var my_id := GameState.my_player_id

	# 1. Chips stream from center pot to every winner + 3D Gold Coin Fountain erupts at winner's seat!
	for r in results:
		for w in r.get("winners", []):
			var w_idx := int(w.get("seatIndex", 0))
			var w_amt := int(w.get("amount", 0))
			var w_int := 1 if w_amt < bb * 15 else (2 if w_amt < bb * 50 else 3)
			var w_pos := _seat_pos(w_idx)
			if table_fx:
				table_fx.chips_fly(pot, w_pos, 22, w_int)
			AudioManager.play_sfx("chip", 1.0)
			get_tree().create_timer(0.35).timeout.connect(func():
				if _hand_gen != gen:
					return
				if table_fx:
					table_fx.coin_fountain(w_pos, w_int if str(w.get("playerId", "")) == my_id else mini(2, w_int))
				AudioManager.play_sfx("win_chime", 0.5)
			)

	# 2. Hero Jackpot Celebration / Big Pot Shower (no overlapping voice!)
	if i_won and my_seat_idx != null:
		var hero_pos := _seat_pos(int(my_seat_idx))
		get_tree().create_timer(0.32).timeout.connect(func():
			if _hand_gen != gen:
				return
			if table_fx:
				table_fx.jackpot_burst(hero_pos, intensity)
				table_fx.money_rain(intensity)
			if manga:
				if intensity >= 2:
					manga.emit_impact_frame(true, "gold")
				manga.emit_speedlines("gold", 1.3)
				manga.emit_menace(hero_pos, "ド", "gold", 3, 1.5)
		)
	elif intensity >= 2:
		get_tree().create_timer(0.35).timeout.connect(func():
			if _hand_gen != gen:
				return
			if table_fx:
				table_fx.jackpot_burst(_seat_pos(main_seat_idx), 1)
		)


func _on_my_turn(snap: Dictionary) -> void:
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
		if manga:
			manga.spawn_zawa(4)
		AudioManager.play_voice(int(me.get("characterId", 0)), "think", 0.6, false)
