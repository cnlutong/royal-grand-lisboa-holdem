extends RefCounted

# One instance per table. Feed only confirmed public events, in display priority order.
# IDs are production slots. This class never delays input or touches the game RNG.
var rng := RandomNumberGenerator.new()
var bags := {}
var last := {}
var last_hand := {}
var last_film := -100
var last_film_ms := -100000
var last_idle_ms := -10000
var pools: Dictionary

func _init(available: Dictionary, test_seed: int = -1):
	pools = available
	if test_seed >= 0:
		rng.seed = test_seed
	else:
		rng.randomize()

func pick(key: String, candidates: Array) -> String:
	if candidates.is_empty():
		return ""
	var bag: Array = bags.get(key, [])
	if bag.is_empty():
		bag = candidates.duplicate()
		for i in range(bag.size()-1,0,-1):
			var j := rng.randi_range(0,i)
			var tmp = bag[i]
			bag[i] = bag[j]
			bag[j] = tmp
		if bag.size()>1 and bag.back()==last.get(key,""):
			var first = bag[0]
			bag[0] = bag.back()
			bag[-1] = first
	var result: String = bag.pop_back()
	last[key] = result
	bags[key] = bag
	return result

func choose(actor: String, event: String, hand: int, now_ms: int, reduced_motion: bool=false, eligible: Array=[]) -> String:
	var key := actor+"/"+event
	var pool: Array = pools.get(actor,{}).get(event,[])
	var bag_key := key
	if not eligible.is_empty() and eligible.size()<pool.size():
		pool = eligible
		bag_key += "/"+",".join(eligible)
	if event=="P01":return pick(bag_key,pool)
	if reduced_motion or pool.is_empty():
		return "still"
	if event=="D04":
		# Caller rotates seat priority. One idle beat at a time across the table.
		if now_ms-last_idle_ms<4600:return "still"
		last_idle_ms=now_ms
		return pick(bag_key,pool)
	if pool.size()==1 and event.begins_with("T"):
		return str(pool[0])
	if event.begins_with("T"):
		return pick(bag_key,pool)
	# Small results use the ordinary action channel and a per-player cooldown.
	if event in ["C05","C08"]:
		if hand-int(last_hand.get(key,-100)) < 5:
			return "still"
		last_hand[key]=hand
		return pick(bag_key,pool)
	if hand-last_film<8 or now_ms-last_film_ms<60000 or hand-int(last_hand.get(key,-100))<20:
		return "still"
	last_hand[key]=hand
	last_film=hand
	last_film_ms=now_ms
	return pick(bag_key,pool)
