extends Node

## Holds authoritative RoomSnapshot from Rust server and emits fine-grained
## gameplay diff signals for UI, table motion, cast performances and audio,
## and maintains a complete chronological turn-by-turn Hand History Log.

signal snapshot_updated(snapshot: Dictionary)
signal hand_started(hand_number: int)
signal street_changed(new_street: String, community_cards: Array)
signal player_acted(seat_view: Dictionary, action_type: String, amount: int)
signal allin_triggered(seat_view: Dictionary, amount: int)
signal showdown_settled(results: Array, snapshot: Dictionary)
signal my_turn_started(snapshot: Dictionary)
signal hand_logs_updated
signal room_left
signal session_reset
signal fast_entry_started

var _preview_fast := false
var left_fast := false
var session_id := 0
var restoring_snapshot := false
var submitted_turn := ""

const MAX_HAND_LOGS := 50

var room_code: String = ""
var my_player_id: String = ""
var snapshot: Dictionary = {}
var hand_logs: Array[Dictionary] = []

var _prev_snapshot: Dictionary = {}
var _prev_action_sigs: Dictionary = {} # player_id -> "hand|type|amount"
var _logged_showdown_hand: int = -1
var _logged_my_cards_hand: int = -1


func _ready() -> void:
	set_process(false)
	NetworkClient.room_state_received.connect(apply_snapshot)
	showdown_settled.connect(_remember_result)


func preview_entry(fast: bool) -> void:
	_preview_fast = fast and room_code.is_empty()
	if _preview_fast:
		fast_entry_started.emit()


func is_fast() -> bool:
	return snapshot.get("config", {}).get("paceMode", "normal") == "fast" or (_preview_fast and room_code.is_empty())


func table_motion_enabled() -> bool:
	return AppSettings.high_fx_quality and not is_fast()


func turn_key(snap: Dictionary) -> String:
	return "%s/%s/%s/%s/%s" % [snap.get("roomCode",room_code), snap.get("handNumber",0),
		snap.get("street",""), snap.get("mySeatIndex"), snap.get("turnId",-1)]


func action_pending() -> bool:
	return is_my_turn() and not submitted_turn.is_empty() and submitted_turn == turn_key(snapshot)


func set_session(code: String, player_id: String, reconnect_token: String, initial_snap: Dictionary) -> void:
	restoring_snapshot = true
	session_id += 1
	session_reset.emit()
	_preview_fast = false
	submitted_turn = ""
	if code != room_code or player_id != my_player_id:
		_prev_action_sigs.clear()
		snapshot = {}
		hand_logs.clear()
		_logged_showdown_hand = -1
		_logged_my_cards_hand = -1
	room_code = code
	my_player_id = player_id
	AppSettings.save_session(code, reconnect_token)
	NetworkClient.confirm_room()
	apply_snapshot(initial_snap)
	restoring_snapshot = false


func clear_room() -> void:
	left_fast = is_fast()
	_preview_fast = false
	submitted_turn = ""
	restoring_snapshot = false
	session_id += 1
	session_reset.emit()
	NetworkClient.confirm_room()
	room_code = ""
	my_player_id = ""
	snapshot = {}
	_prev_snapshot = {}
	_prev_action_sigs.clear()
	hand_logs.clear()
	_logged_showdown_hand = -1
	_logged_my_cards_hand = -1
	AppSettings.clear_session()
	hand_logs_updated.emit()
	room_left.emit()


func apply_snapshot(next_snap: Dictionary) -> void:
	_prev_snapshot = snapshot
	# Older servers may still send retired IDs on reconnect.
	var occupied := {}
	var legacy_bots := []
	for seat in next_snap.get("seats", []):
		if not seat is Dictionary: continue
		var raw := int(seat.get("characterId", 0))
		seat.characterId = Characters.active_id(raw)
		if seat.get("isBot",false) and raw != seat.characterId:
			legacy_bots.append(seat)
		else:
			occupied[seat.characterId] = true
	for bot in legacy_bots:
		var first := int(bot.get("seatIndex",0)) % Characters.FIGHTERS.size()
		bot.characterId = first
		for offset in Characters.FIGHTERS.size():
			var id := (first + offset) % Characters.FIGHTERS.size()
			if not occupied.has(id):
				bot.characterId = id
				occupied[id] = true
				break
	# The server encodes an opening postflop bet as a raise. Keep its display
	# label through later snapshots while preserving the original wire action.
	var same_street: bool = snapshot.get("handNumber") == next_snap.get("handNumber") and snapshot.get("street") == next_snap.get("street")
	if same_street and next_snap.get("street") in ["flop","turn","river"]:
		var old_seats: Array = snapshot.get("seats", [])
		for seat in next_snap.get("seats", []):
			if not seat is Dictionary or not seat.get("lastAction") is Dictionary or seat.lastAction.type != "raise":
				continue
			var idx := int(seat.get("seatIndex", -1))
			var old = old_seats[idx] if idx >= 0 and idx < old_seats.size() else null
			var prior = old.get("lastAction") if old is Dictionary and old.get("id") == seat.get("id") else null
			if int(snapshot.get("currentHighestBet", 0)) == 0 or (prior is Dictionary and prior.get("displayType") == "bet" and prior.get("amount") == seat.lastAction.get("amount")):
				seat.lastAction["displayType"] = "bet"
	if not submitted_turn.is_empty() and submitted_turn != turn_key(next_snap):
		submitted_turn = ""
	snapshot = next_snap
	if next_snap.has("roomCode"):
		var next_code := str(next_snap["roomCode"])
		if not room_code.is_empty() and next_code != room_code:
			hand_logs.clear()
			_logged_showdown_hand = -1
			_logged_my_cards_hand = -1
		room_code = next_code
	if next_snap.has("myPlayerId"):
		my_player_id = str(next_snap["myPlayerId"])

	snapshot_updated.emit(next_snap)
	_emit_diffs(_prev_snapshot, next_snap)


func _ensure_hand_entry(curr: Dictionary, hand_no: int) -> Dictionary:
	if hand_no <= 0:
		return {}
	if not hand_logs.is_empty() and int(hand_logs[-1].get("handNumber", 0)) == hand_no:
		return hand_logs[-1]
	var cfg: Dictionary = curr.get("config", {})
	var sb := int(cfg.get("smallBlind", 10))
	var bb := int(cfg.get("bigBlind", 20))
	var ante := int(cfg.get("ante", 0))
	var blinds_str := "%d/%d%s" % [sb, bb, (" A%d" % ante) if ante > 0 else ""]
	var entry: Dictionary = {
		"handNumber": hand_no,
		"blinds": blinds_str,
		"pot": int(curr.get("totalPot", 0)),
		"board": [],
		"myCards": [],
		"winners": [],
		"events": [],
	}
	hand_logs.append(entry)
	while hand_logs.size() > MAX_HAND_LOGS:
		hand_logs.remove_at(0)
	return entry


func _format_cards_copy(cards_arr: Variant) -> Array:
	var out: Array = []
	if cards_arr is Array:
		for c in cards_arr:
			if c is Dictionary and c.has("rank"):
				out.append({
					"rank": int(c.get("rank", 2)),
					"suit": str(c.get("suit", "spades")),
				})
	return out


func _seat_name_by_idx(seats: Array, idx_var: Variant) -> String:
	if idx_var == null:
		return ""
	var idx := int(idx_var)
	if idx >= 0 and idx < seats.size() and seats[idx] is Dictionary:
		return str(seats[idx].get("name", ""))
	return ""


func _emit_diffs(prev: Dictionary, curr: Dictionary) -> void:
	if curr.is_empty():
		return

	var prev_hand := int(prev.get("handNumber", 0))
	var curr_hand := int(curr.get("handNumber", 0))
	var prev_street := str(prev.get("street", ""))
	var curr_street := str(curr.get("street", ""))
	var seats: Array = curr.get("seats", [])
	var log_dirty := false

	var entry: Dictionary = {}
	if curr_hand > 0:
		entry = _ensure_hand_entry(curr, curr_hand)
		var cur_pot := int(curr.get("totalPot", 0))
		if cur_pot > int(entry.get("pot", 0)):
			entry["pot"] = cur_pot
		var comm_now := _format_cards_copy(curr.get("communityCards", []))
		if comm_now.size() >= (entry["board"] as Array).size():
			entry["board"] = comm_now

	# 1. New Hand Started
	if curr_hand > prev_hand and curr_hand > 0:
		_prev_action_sigs.clear()
		var d_name := _seat_name_by_idx(seats, curr.get("dealerSeat", null))
		var sb_name := _seat_name_by_idx(seats, curr.get("sbSeat", null))
		var bb_name := _seat_name_by_idx(seats, curr.get("bbSeat", null))
		var cfg: Dictionary = curr.get("config", {})
		var sb_amt := int(cfg.get("smallBlind", 10))
		var bb_amt := int(cfg.get("bigBlind", 20))
		var parts: Array[String] = []
		if not d_name.is_empty():
			parts.append("庄家 %s" % d_name)
		if not sb_name.is_empty():
			parts.append("%s 小盲 %d" % [sb_name, sb_amt])
		if not bb_name.is_empty():
			parts.append("%s 大盲 %d" % [bb_name, bb_amt])
		if not parts.is_empty() and not entry.is_empty():
			(entry["events"] as Array).append({
				"kind": "blind",
				"text": " · ".join(parts),
			})
			log_dirty = true
		hand_started.emit(curr_hand)

	# Capture Hero's dealt hole cards once per hand
	if curr_hand > 0 and _logged_my_cards_hand != curr_hand and not entry.is_empty():
		var my_s := get_my_seat()
		var my_c := _format_cards_copy(my_s.get("cards", null))
		if my_c.size() == 2:
			_logged_my_cards_hand = curr_hand
			entry["myCards"] = my_c
			(entry["events"] as Array).append({
				"kind": "hole",
				"text": "你的底牌",
				"cards": my_c,
			})
			log_dirty = true

	# 2. Street Changed (Flop / Turn / River)
	if prev_street != curr_street and not prev.is_empty():
		var comm: Array = curr.get("communityCards", [])
		if curr_street in ["flop", "turn", "river"] and not entry.is_empty():
			var st_cn := str({"flop": "翻牌圈", "turn": "转牌圈", "river": "河牌圈"}.get(curr_street, curr_street))
			(entry["events"] as Array).append({
				"kind": "street",
				"street": curr_street,
				"text": st_cn,
				"cards": _format_cards_copy(comm),
			})
			log_dirty = true
		street_changed.emit(curr_street, comm)

	# 3. Detect per-seat new actions
	for s in seats:
		if not (s is Dictionary):
			continue
		var pid := str(s.get("id", ""))
		var la: Variant = s.get("lastAction", null)
		if la == null:
			# The server clears active seats on a new street. The next check
			# can have the same handId, type and amount as the previous one.
			_prev_action_sigs.erase(pid)
		if la is Dictionary:
			var act_type := str(la.get("type", ""))
			var amt := int(la.get("amount", 0))
			var hid := int(la.get("handId", 0))
			var sig := "%d|%s|%d" % [hid, act_type, amt]
			# Two calls on the same street can have identical amounts.
			var just_acted: bool = curr.get("presentingSeat") != null and curr.presentingSeat == s.get("seatIndex") and prev.get("actingSeat") == curr.presentingSeat
			if just_acted or str(_prev_action_sigs.get(pid, "")) != sig:
				_prev_action_sigs[pid] = sig
				if act_type in ["fold", "check", "call", "bet", "raise", "allin"]:
					if not entry.is_empty():
						var pname := str(s.get("name", "玩家"))
						var act_txt := ""
						match la.get("displayType", act_type):
							"fold": act_txt = "弃牌"
							"check": act_txt = "过牌"
							"call": act_txt = "跟注 %s" % UiTheme.format_chips(amt) if amt > 0 else "跟注"
							"bet": act_txt = "下注 %s" % UiTheme.format_chips(amt)
							"raise": act_txt = "加注至 %s" % UiTheme.format_chips(amt)
							"allin": act_txt = "ALL IN %s" % UiTheme.format_chips(amt) if amt > 0 else "ALL IN"
						(entry["events"] as Array).append({
							"kind": "action",
							"action": act_type,
							"player": pname,
							"isMe": pid == my_player_id,
							"text": "%s  %s" % [pname, act_txt],
						})
						log_dirty = true
					# Raises and all-ins carry street totals. Keep the original
					# amount for history and character cues, only move the delta.
					var paid := amt
					if act_type in ["raise","allin"] and prev_hand == curr_hand and prev_street == curr_street:
						var old_seats: Array = prev.get("seats", [])
						var idx := int(s.get("seatIndex",-1))
						if idx >= 0 and idx < old_seats.size():
							var old = old_seats[idx]
							if old is Dictionary and old.get("id") == pid:
								paid = maxi(0, amt - int(old.get("betThisStreet",0)))
					if restoring_snapshot: continue
					player_acted.emit(s, act_type, paid)
					if act_type == "allin":
						allin_triggered.emit(s, paid)

	# 4. Detect showdown & record winners + revealed hole cards
	if curr_street == "showdown" and prev_street != "showdown":
		var results: Variant = curr.get("showdownResults", [])
		if results is Array:
			if not entry.is_empty() and _logged_showdown_hand != curr_hand:
				_logged_showdown_hand = curr_hand
				var seat_by_id: Dictionary = {}
				for s in seats:
					if s is Dictionary:
						seat_by_id[str(s.get("id", ""))] = s
				var win_summaries: Array = []
				for pot in results:
					if not (pot is Dictionary):
						continue
					for w in pot.get("winners", []):
						if not (w is Dictionary):
							continue
						var wpid := str(w.get("playerId", ""))
						var wamt := int(w.get("amount", 0))
						var wseat: Dictionary = seat_by_id.get(wpid, {})
						var wname := str(wseat.get("name", w.get("name", "赢家")))
						var hand_cn := ""
						var wh: Variant = w.get("hand", null)
						if wh is Dictionary:
							hand_cn = str(wh.get("detailName", wh.get("categoryName", wh.get("label", wh.get("name", "")))))
						var cards_rev := _format_cards_copy(wseat.get("cards", null))
						var line := "★ %s 赢得 +%s%s" % [
							wname,
							UiTheme.format_chips(wamt),
							("（%s）" % hand_cn) if not hand_cn.is_empty() else "",
						]
						win_summaries.append(line)
						(entry["events"] as Array).append({
							"kind": "result",
							"text": line,
							"cards": cards_rev,
						})
				entry["winners"] = win_summaries
				log_dirty = true
			showdown_settled.emit(results, curr)

	if log_dirty:
		hand_logs_updated.emit()

	# 5. Detect my turn starting
	var my_seat: Variant = curr.get("mySeatIndex", null)
	var acting: Variant = curr.get("actingSeat", null)
	var prev_acting: Variant = prev.get("actingSeat", null)
	if my_seat != null and acting != null and int(acting) == int(my_seat):
		if prev_acting == null or int(prev_acting) != int(my_seat) or turn_key(prev) != turn_key(curr):
			my_turn_started.emit(curr)


func get_my_seat() -> Dictionary:
	var my_idx: Variant = snapshot.get("mySeatIndex", null)
	if my_idx == null:
		return {}
	var seats: Array = snapshot.get("seats", [])
	var idx := int(my_idx)
	if idx >= 0 and idx < seats.size() and seats[idx] is Dictionary:
		return seats[idx]
	return {}


func is_host() -> bool:
	return not my_player_id.is_empty() and str(snapshot.get("hostId", "")) == my_player_id


func is_my_turn() -> bool:
	var my_idx: Variant = snapshot.get("mySeatIndex", null)
	var acting: Variant = snapshot.get("actingSeat", null)
	return my_idx != null and acting != null and int(acting) == int(my_idx)


# Room history is cleared on leave. Keep the last ten observed settlements per account.
const RESULTS_PATH := "user://recent_results.cfg"


# Only the macOS writer uses the queue. One worker owns a complete batch,
# with no Node, live snapshot, settings or shared ConfigFile references.
var _writing := Thread.new()
var _pending_results: Array = []


func _process(_delta: float) -> void:
	if _writing.is_alive(): return
	_writing.wait_to_finish()
	_start_results()


func _start_results() -> void:
	set_process(false)
	if _pending_results.is_empty(): return
	var batch := _pending_results
	_pending_results = []
	if _writing.start(_store_results.bind(batch)) == OK:
		set_process(true)
	else:
		_store_results(batch)


func flush_results() -> void:
	# Explicit reads, account erasure and shutdown must see all prior writes.
	set_process(false)
	if _writing.is_started(): _writing.wait_to_finish()
	if not _pending_results.is_empty():
		_store_results(_pending_results)
		_pending_results = []


func _exit_tree() -> void:
	flush_results()


func recent_results() -> Array:
	flush_results()
	var cfg := ConfigFile.new()
	if cfg.load(RESULTS_PATH) != OK:
		return []
	return cfg.get_value(AppSettings.session_owner, "hands", [])


func _remember_result(results: Array, current: Dictionary) -> void:
	var seat := get_my_seat()
	if seat.is_empty() or not (seat.get("cards") is Array) or seat["cards"].is_empty():
		return
	var hand := int(current["handNumber"])
	var id := str(seat["id"])
	var net := -int(seat.get("totalBetThisHand", 0))
	for pot in results:
		for winner in pot["winners"]:
			if winner["playerId"] == id:
				net += int(winner["amount"])
	var record := {"player": id, "room": room_code, "hand": hand, "net": net}
	var entry := {"owner":AppSettings.session_owner,"record":record}
	if OS.has_feature("macos"):
		_pending_results.append(entry)
		if not _writing.is_started(): _start_results()
	else:
		_store_results([entry])


static func _store_results(batch: Array) -> void:
	var cfg := ConfigFile.new()
	var status := cfg.load(RESULTS_PATH)
	if status != OK and (status not in [ERR_FILE_NOT_FOUND, ERR_CANT_OPEN] or FileAccess.file_exists(RESULTS_PATH)):
		push_warning("Unable to read recent results: "+error_string(status))
		return
	var changed := false
	for entry in batch:
		var record: Dictionary = entry.record
		var history: Array = cfg.get_value(entry.owner,"hands",[])
		var duplicate := false
		for previous in history:
			if previous["player"] == record.player and previous["hand"] == record.hand:
				duplicate = true
				break
		if duplicate: continue
		history.push_front(record)
		if history.size() > 10: history.pop_back()
		cfg.set_value(entry.owner,"hands",history)
		changed = true
	if changed and cfg.save(RESULTS_PATH) != OK:
		push_warning("Unable to save recent results")
