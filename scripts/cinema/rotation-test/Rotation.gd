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

func choose(actor: String, event: String, hand: int, now_ms: int, reduced_motion: bool=false) -> String:
 var key := actor+"/"+event
 var pool: Array = pools.get(actor,{}).get(event,[])
 if event=="P01":return pick(key,pool)
 if reduced_motion or pool.is_empty():
  return "still"
 if event=="D04":
  # Caller rotates seat priority. One idle beat at a time across the table.
  if now_ms-last_idle_ms<4600:return "still"
  last_idle_ms=now_ms
  return pick(key,pool)
 if event.begins_with("T"):
  return pick(key,pool+["still"])
 # Small wins/losses play locally, with no full-screen interruption.
 if event in ["C05","C08"]:
  if hand-int(last_hand.get(key,-100)) < 5:
   return "still"
  last_hand[key]=hand
  return pick(key,pool)
 if hand-last_film<8 or now_ms-last_film_ms<60000 or hand-int(last_hand.get(key,-100))<20:
  return "still"
 last_hand[key]=hand
 last_film=hand
 last_film_ms=now_ms
 return pick(key,pool)

# Only for unvoiced table actions. Never layer this on a lip-synced take.
var last_daily_ms := -10000
var last_speaker := {}
func daily(lines: Dictionary, actor: String, action: String, now_ms: int, busy: bool=false) -> String:
 if busy or now_ms-last_daily_ms < 3500 or now_ms-last_speaker.get(actor,-10000)<8000:
  return ""
 var options: Array=lines.get(actor,{}).get(action,[])
 if options.is_empty():return ""
 last_daily_ms=now_ms
 last_speaker[actor]=now_ms
 return pick("voice/"+actor+"/"+action,options)

# Optional decoration only. Never replaces the actual transfer or amount label.
var last_accent_ms := -10000
func accent(event: String, now_ms: int, film: bool, reduced_motion: bool=false) -> Dictionary:
 if film or reduced_motion or now_ms-last_accent_ms<6000:return {}
 var choices := {
  "T06":["quiet","light","brisk"],
  "C03":["quiet","brisk","rush"],
  "C05":["quiet","light","brisk"],
  "C06":["quiet","rush","gold"]
 }
 if not choices.has(event):return {}
 var key=pick("fx/"+event,choices[event])
 last_accent_ms=now_ms
 return {
  "quiet":{},
  "light":{"method":"chips_fly","count":3,"intensity":1},
  "brisk":{"method":"chips_fly","count":6,"intensity":2},
  "rush":{"method":"chips_fly","count":10,"intensity":3},
  "gold":{"method":"coin_fountain","intensity":1}
 }[key]
