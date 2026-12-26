extends RefCounted

## One visible board + one eligible winner. Never infer cards from another seat,
## a payout amount, the hero's private evaluation, or a previous hand.
const Style := preload("res://scripts/ui/Lounge.gd")

var room := ""
var hand := -1
var pool := 0
var label := ""
var player := ""
var entry := {}
var count := 0
var ordinal := 0
var best := []
var by_fold := false

func clear() -> void:
	room = ""
	hand = -1
	pool = 0
	label = ""
	player = ""
	entry = {}
	count = 0
	ordinal = 0
	best = []
	by_fold = false


func matches(s: Dictionary) -> bool:
	return s.get("street") == "showdown" and s.get("roomCode") == room and s.get("handNumber") == hand


func select(s: Dictionary, requested := -1, advance := false) -> void:
	var results: Variant = s.get("showdownResults")
	if s.get("street") != "showdown" or not results is Array or results.is_empty():
		clear()
		return
	if not matches(s):
		clear()
		room = str(s.get("roomCode",""))
		hand = int(s.get("handNumber",-1))
	if requested >= 0 and pool != requested:
		pool = requested
		player = ""
	if pool >= results.size():
		pool = 0
		player = ""
	var pot: Dictionary = results[pool]
	var winners: Array = pot.get("winners",[]).duplicate()
	if winners.is_empty():
		clear()
		return
	var seats := {}
	for p in s.get("seats",[]):
		if p is Dictionary:
			seats[p.id] = p
	# The server's payout order starts left of the dealer. Focus uses seat order.
	winners.sort_custom(func(a,b):
		return int(a.get("seatIndex", seats.get(a.playerId,{}).get("seatIndex",99))) \
			< int(b.get("seatIndex", seats.get(b.playerId,{}).get("seatIndex",99))))
	var ids := winners.map(func(w): return w.playerId)
	count = winners.size()
	var index := ids.find(player)
	if index < 0:
		var hero := ids.find(s.get("myPlayerId",GameState.my_player_id))
		index = hero if pool == 0 and hero >= 0 else 0
	if advance:
		index = (index + 1) % count
	ordinal = index + 1
	entry = winners[index]
	player = str(entry.playerId)
	label = str(pot.get("potLabel", "主池" if pool == 0 else "边池%d"%pool))
	best = _visible_five(s, seats.get(player,{}))
	by_fold = not entry.get("hand") is Dictionary and results.size() == 1 and count == 1 \
		and seats.has(player) and seats.values().any(func(p): return p.get("status")=="folded") \
		and seats.values().all(func(p):
			return p.id==player or p.get("status") in ["folded","waiting_next_hand","busted"])


func _visible_five(s: Dictionary, winner: Dictionary) -> Array:
	if winner.get("status") == "folded" or not entry.get("hand") is Dictionary:
		return []
	var board: Array = s.get("communityCards", [])
	var pair: Variant = winner.get("cards")
	var ids: Variant = entry.hand.get("bestFiveIds")
	if not ids is Array or ids.size() != 5 or board.size() != 5 or not pair is Array or pair.size() != 2:
		return []
	# A malformed or redacted snapshot may still contain IDs in a summary.
	# Require a one-to-one mapping to actual faces before drawing any glow.
	var visible := {}
	for card in board + pair:
		if not card is Dictionary or not card.has("id") or not card.has("rank") or visible.has(card.id):
			return []
		visible[card.id] = true
	for id in ids:
		if not visible.erase(id):
			return []
	return ids.duplicate()


func caption() -> String:
	var index := " · %d/%d"%[ordinal,count] if count > 1 else ""
	return "%s%s · %s  +%s"%[label,index,str(entry.get("playerName","赢家")).left(5),Style.amount(int(entry.get("amount",0)))]


static func hand_label(evaluation: Dictionary) -> String:
	# Use the evaluator's words, without repeating the category inside a
	# 92-unit seat. Unknown descriptions remain intact.
	var raw := str(evaluation.get("detailName",evaluation.get("categoryName","")))
	var words := raw.split(" · ")
	if words.size() != 2: return raw
	var rank := words[1]
	match words[0]:
		"一对": return "一对 "+rank.trim_prefix("一对")
		"三条": return "三条 "+rank.trim_prefix("三张")
		"四条": return "四条 "+rank.trim_prefix("四张")
		"同花顺","同花","顺子": return rank.trim_suffix("高")+" 高"+words[0]
		"高牌": return rank+" 高牌"
		"两对","葫芦": return words[0]+" "+rank
	return raw


func description() -> String:
	var detail := ""
	if not best.is_empty():
		detail = hand_label(entry.hand)
	return "%s，%s，%s，派彩 %s"%[label,entry.get("playerName","赢家"),detail if detail else "获胜",Style.amount(int(entry.get("amount",0)))]


func headline(two_lines := false) -> String:
	if count > 1:
		return label + " · " + ("两人" if count == 2 else "%d 人"%count) + "平分"
	if not entry.get("hand") is Dictionary:
		return label + (" · 其余玩家弃牌" if by_fold else " · 已派彩")
	var who := "你获胜" if player==GameState.my_player_id else str(entry.get("playerName","赢家")).left(5)+"胜"
	var text := label+" · "+who
	if not best.is_empty():
		var detail := hand_label(entry.hand)
		if detail: text += ("\n" if two_lines else " · ")+detail
	return text
