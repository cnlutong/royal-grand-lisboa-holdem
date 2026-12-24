extends SceneTree
const Rotation = preload("Rotation.gd")
func _initialize():
 await process_frame
 var loaded:=0
 for file in DirAccess.get_files_at("res://"):
  if file.ends_with(".ogv"):
   var player=VideoStreamPlayer.new()
   root.add_child(player)
   player.stream=load("res://"+file)
   player.play()
   await process_frame
   await process_frame
   if not player.is_playing() or player.get_video_texture().get_width()<=0:
    quit(1)
    return
   player.stop()
   player.queue_free()
   loaded+=1
 var source = JSON.parse_string(FileAccess.get_file_as_string("res://pools.json"))
 var pools=source.visual
 var voices=Rotation.new(pools,9754)
 var spoken:=0
 var now:=10000
 for who in source.daily:
  for action in source.daily[who]:
   var pool: Array=source.daily[who][action]
   var previous:=""
   var used:={}
   for i in 30:
    now+=9000
    var line=voices.daily(source.daily,who,action,now)
    if not pool.has(line) or used.has(line) or line==previous or voices.daily(source.daily,who,action,now+4000)!="" or voices.daily(source.daily,who,action,now+8200,true)!="":
     quit(1)
     return
    used[line]=true
    if used.size()==pool.size():used.clear()
    previous=line
    spoken+=1
 var fx=Rotation.new(pools,7788)
 var fx_count:=0
 for event in ["T06","C03","C05","C06"]:
  var previous:="none"
  for i in 120:
   now+=9000
   var result=fx.accent(event,now,false)
   var tag:=JSON.stringify(result)
   if previous==tag or not fx.accent(event,now+300,false).is_empty() or not fx.accent(event,now+7500,true).is_empty() or not fx.accent(event,now+7500,false,true).is_empty():
    quit(1)
    return
   previous=tag
   fx_count+=1
 var sampler = Rotation.new(pools,3827)
 var n:=0
 for a in pools:
  for event in pools[a]:
   var prior=""
   var seen={}
   var count: int = pools[a][event].size() + (1 if event.begins_with("T") else 0)
   for i in 120:
    var clip: String = sampler.pick(a+"/"+event,pools[a][event]+(["still"] if event.begins_with("T") else []))
    if clip==prior or seen.has(clip):
     push_error("Repeated take")
     quit(1)
     return
    seen[clip]=true
    if seen.size()==count:seen.clear()
    prior=clip
    n+=1
 var s=Rotation.new(pools,776)
 var names=pools.keys()
 var prior={}
 var screened:=0
 var full:=0
 var compressed:=0
 var idle=Rotation.new(pools,149)
 for i in 100:
  if idle.choose(names[i%5],"D04",i,i*5000)=="still" or idle.choose(names[(i+1)%5],"D04",i,i*5000+4000)!="still":
   quit(1)
   return
 var previous_hand:=-100
 var min_gap:=999
 var repeat_gap:=1001
 var event_gap:=1001
 var same_take:={}
 var same_event:={}
 var fast=Rotation.new(pools,450)
 if fast.choose(names[0],"C03",0,0)=="still" or fast.choose(names[1],"C06",9,59000)!="still" or fast.choose(names[0],"C03",19,61000)!="still" or fast.choose(names[0],"C03",20,62000)=="still":
  quit(1)
  return
 # Synthetic stress run, not recorded player behavior.
 for hand in range(1,1001):
  var actor: String=names[(hand*7)%names.size()]
  var events: Array=[]
  if hand%7==0:events.append("C03")
  if hand%3==0:events.append("C06" if hand%2==0 else "C09")
  for e in events:
   full+=1
   var result=s.choose(actor,e,hand,hand*9000)
   if result=="still":
    compressed+=1
    continue
   min_gap=mini(min_gap,hand-previous_hand)
   if min_gap<8 or prior.get(actor+e,"")==result:
    quit(1)
    return
   if same_take.has(actor+result):
    repeat_gap=mini(repeat_gap,hand-same_take[actor+result])
   if same_event.has(actor+e):
    event_gap=mini(event_gap,hand-same_event[actor+e])
   same_take[actor+result]=hand
   same_event[actor+e]=hand
   previous_hand=hand
   prior[actor+e]=result
   screened+=1
 if s.choose(names[0],"C03",1100,10000000,true)!="still" or s.choose("missing","T05",1101,10009000)!="still":
  quit(1)
  return
 print(JSON.stringify({"repeat_gap":repeat_gap,"event_gap":event_gap,"fx":fx_count,"daily":spoken,"ogv":loaded,"hands":1000,"draws":n,"eligible":full,"films":screened,"fallbacks":compressed,"min_gap":min_gap}))
 quit(0)
