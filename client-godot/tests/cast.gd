extends Node
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1

func _ready() -> void:
	AppSettings.high_fx_quality = true
	AppSettings.muted = false
	AppSettings.voice_enabled = true
	var host := Control.new()
	host.size = Vector2(430,932)
	add_child(host)
	var count := Characters.FIGHTERS.size()
	check(count>=7 and CinemaCast.cast.size()==count,"cast roster")
	check(Characters.get_fighter(5).name=="深田很美" and CinemaCast.cast["5"].slug=="fukada","sixth role")
	check(CinemaCast.cast["5"].language=="日语","Japanese voice bank")
	check(CinemaCast.cast["5"].voices.allin[0].t=="オールイン。","Japanese all-in cue")
	check(Characters.get_fighter(6).name=="三下有芽" and CinemaCast.cast["6"].slug=="yume","seventh role")
	var yume: Dictionary = CinemaCast.cast["6"]
	check(yume.language=="日语" and yume.voices.select[0].t=="こんばんは、ゆめです。","Yume greeting")
	check(yume.voices.select[-2].id=="V121" and yume.voices.bust[-1].id=="V130","Yume travel lines")
	check(yume.voices.size()==17,"Yume event coverage")
	for cue in yume.voices:
		check(yume.voices[cue].size()>=2,"Yume alternates "+cue)
	for retired in [count,count+1,count+2,99,-1]:
		check(Characters.active_id(retired)==0 and not CinemaCast.has_actor(retired),"retired ID")
	var total := 0
	var voices := 0
	for actor_key in CinemaCast.cast:
		var id := int(actor_key)
		var actor: Dictionary = CinemaCast.cast[str(id)]
		for key in actor.art:
			check(CinemaCast.picture(id,key)!=null,key)
		for key in actor.sounds:
			check(load(CinemaCast.asset(id,key)+".wav") is AudioStream,key)
		for cue in actor.voices:
			for i in actor.voices[cue].size():
				var entry: Dictionary = actor.voices[cue][i]
				var length := AudioManager.play_voice(id,cue,1,true,i)
				check(absf(length-entry.d)<.03 and AudioManager.current_voice_text==entry.t,entry.f)
				voices+=1
		AudioManager.stop_all_voices()
		for event in actor.pools:
			var pool: Array = actor.pools[event]
			var last := ""
			for cycle in 3:
				var seen := {}
				for v in pool.size():
					var key: String = CinemaCast.rotation.pick(str(id)+event,pool)
					check(not seen.has(key) and (pool.size()==1 or key!=last),"repeat "+key)
					seen[key]=true
					last=key
		for take in actor.movies:
			check(CinemaCast.start(id,take,host,"gallery"),str(id)+take)
			check(CinemaCast.score.playing,"gallery audio "+str(id)+take)
			await get_tree().process_frame
			check(CinemaCast.movie.is_playing() and CinemaCast.movie.get_video_texture().get_width()>0,take)
			check(CinemaCast.movie.mouse_filter==Control.MOUSE_FILTER_IGNORE,"input")
			if take.left(3) in ["C02","C03","T11"]: check(CinemaCast.duration==3.0,"native big action "+take)
			if take.left(3) in ["T05","T06","T07","T08","T09","T10"]: check(CinemaCast.duration==2.0,"native action "+take)
			check(CinemaCast.spec.tempo==1,"native dialogue "+take)
			CinemaCast.cancel()
			total+=1
	check(CinemaCast.cast.size()>=5 and total==66*5+72*(count-5) and voices==120*count,"media count")
	AppSettings.muted = true
	check(CinemaCast.start(0,"D01",host,"gallery") and not CinemaCast.score.playing,"muted preview")
	CinemaCast.cancel()
	AppSettings.muted = false
	check(CinemaCast.start(0,"C09B",host,"gallery"),"long voice preview")
	await get_tree().create_timer(.55).timeout
	check(AudioManager.is_char_speaking(0) and AudioManager._voice_player.pitch_scale==1.0,"native preview voice")
	check(CinemaCast.duration>=3.57,"allow the full line at original speed")
	await get_tree().create_timer(2.95).timeout
	check(AudioManager.is_char_speaking(0) and CinemaCast.movie.is_playing(),"motion continues throughout long dialogue")
	await get_tree().create_timer(1.15).timeout
	check(CinemaCast.active.is_empty() and not AudioManager.is_voice_playing(),"native preview completes")
	var table := TableView.new()
	add_child(table)
	table._ensure_seats(5)
	table._closeup.fit_above(302.0)
	check(table._closeup.size==Vector2(426,288),"expanded shot")
	table._closeup.fit_above(258.0)
	check(table._closeup.size.y==250.0,"leave side pots visible")
	var fx := FxDirector.new()
	add_child(fx)
	fx.table_view = table
	var me := {"id":"p","seatIndex":0,"characterId":1,"chips":800,"totalBetThisHand":100}
	GameState.my_player_id = "p"
	GameState.snapshot = {"handNumber":12,"street":"turn","seats":[me],"mySeatIndex":0,"actingSeat":null}
	var pod := table._seat_pods[0]
	pod._seat_data = me
	pod._portrait.select(1,true)
	AudioManager.stop_all_voices()
	fx._on_player_acted(me,"bet",10)
	check(CinemaCast.active=="T07" and CinemaCast.mode=="action","ordinary bet")
	await get_tree().create_timer(.25).timeout
	check(table._closeup.visible and CinemaCast.target==table and not CinemaCast.score.playing,"dealer action, no gallery audio")
	var framing := preload("res://scripts/fx/TableFraming.gd")
	for slug in framing.FRAMES:
		var action_size: float = framing.FRAMES[slug].T06.z * framing.framing(slug, "T06").z
		var take := "C03B" if slug=="zheng-haonan" else "C03"
		var allin_size: float = framing.FRAMES[slug][take].z * framing.framing(slug, take).z
		check(absf(action_size-allin_size) < .01, "consistent face height "+slug)
	var renewed: Dictionary = CinemaCast.table_clips.get("zheng-haonan",{})
	check("C03" in CinemaCast.preview_bags.pools["0"].C03 and ("C03" in CinemaCast.rotation.pools["0"].C03)==renewed.has("C03"),"old zoom is gallery only")
	check(CinemaCast.rotation.pools["0"].T11==(["T11"] if renewed.has("T11") else ["C03C"]),"steady all-in fallback")
	check(table._closeup.image.material.get_shader_parameter("framing")==framing.framing(CinemaCast.cast["1"].slug,"T07"),"normal action framing")
	check(table._closeup.action.text==("小注" if CinemaCast.table_mix else "下注") and table._closeup.seat_face==pod._portrait,"bet attribution")
	check(is_equal_approx(table._closeup.image.material.get_shader_parameter("aspect"),768.0 / float(CinemaCast.movie.get_video_texture().get_height()) if CinemaCast.table_mix else 1.0),"table aspect")
	check(CinemaCast.duration==2.0,"ordinary bet gets two seconds")
	await get_tree().create_timer(1.42).timeout
	check(table._closeup.visible and CinemaCast.movie.is_playing() and CinemaCast.movie.stream_position>1.3,"live motion near end of bet")
	await get_tree().create_timer(.48).timeout
	check(not table._closeup.visible and not CinemaCast.movie.paused,"pose releases before next turn")
	GameState.snapshot.presentingSeat=0
	GameState.snapshot.presentationDurationMs=3000
	check(fx.play_action(me,"T08") and CinemaCast.active=="C02" and CinemaCast.duration==3.0 and not CinemaCast.score.playing,"large raise fallback uses server window")
	GameState.snapshot.erase("presentationDurationMs")
	GameState.snapshot.erase("presentingSeat")
	for action in ["check","call","raise","fold"]:
		fx._on_player_acted(me,action,10)
		check(CinemaCast.mode=="action" and CinemaCast.target==table and not table._closeup.action.text.is_empty(),action)
	table.go_back()
	check(not table._closeup.visible and CinemaCast.active.is_empty(),"skip ordinary action")
	var dealer := table._table_felt.dealer
	check(dealer.perform("flop"),"dealer can resume after skip")
	check(not fx.play_action(me,"T07"),"same frame street change takes priority")
	await get_tree().create_timer(.12).timeout
	fx._on_player_acted(me,"call",10)
	await get_tree().process_frame
	await get_tree().process_frame
	check(dealer.take.is_empty() and CinemaCast.mode=="action","next player takes over from dealer")
	fx._on_allin(me,800)
	check(CinemaCast.mode=="film" and CinemaCast.active.begins_with("C03") and CinemaCast.duration==3.0,"three second allin")
	check(not dealer.perform("river") and CinemaCast.mode=="film","dealer cannot interrupt all-in")
	check(CinemaCast.movie.get_parent()==CinemaCast and not table._closeup.visible,"no floating frame during decode")
	await get_tree().create_timer(.45).timeout
	check(table._closeup.visible and table._closeup.image.texture!=null,"video replaces dealer")
	check(table._closeup.seat_face==pod._portrait and pod._portrait.focus_weight>0,"seat focus")
	check(table._closeup.image.material.get_shader_parameter("framing")==framing.framing(CinemaCast.cast["1"].slug,CinemaCast.active),"all-in framing")
	check(table._closeup.action.text=="全押" and table._closeup.who.text.begins_with("你"),"actor and action")
	check(table._closeup.mouse_filter==Control.MOUSE_FILTER_IGNORE,"closeup lets inputs through")
	var first := CinemaCast.active
	fx._on_allin(me,800)
	check(CinemaCast.active==first,"no queue")
	GameState.snapshot.actingSeat=0
	fx._on_my_turn(GameState.snapshot)
	check(CinemaCast.active=="" and not CinemaCast.score.playing,"input priority")
	check(not table._closeup.visible and table._closeup.image.texture==null and pod._portrait.focus_weight==0,"restore dealer and seat")
	GameState.snapshot.actingSeat=null
	check(not CinemaCast.film(2,"C03",table),"global cooldown")
	CinemaCast.rotation.last_film_ms-=61000
	CinemaCast.hand+=8
	check(not CinemaCast.film(1,"C03",table),"same actor cooldown")
	check(CinemaCast.film(2,"C03",table),"different actor eligible")
	fx._on_hand_started(13)
	check(CinemaCast.mode!="film","new hand cancels movie")
	CinemaCast.cancel()
	AppSettings.high_fx_quality = false
	check(not CinemaCast.film(3,"C06",table) and not CinemaCast.table_action(1,"T07",table,me),"reduced")
	AppSettings.high_fx_quality = true
	AudioManager.stop_all_voices()
	AudioManager._next_daily = 0
	AudioManager._cooldown_ms.clear()
	check(AudioManager.bark(2,"check",1)>0,"daily")
	AudioManager.stop_all_voices()
	check(AudioManager.bark(3,"call",1)==0,"table voice gap")
	AudioManager._next_daily=0
	check(AudioManager.bark(2,"raise",1)==0,"speaker gap")
	CinemaCast.rotation.last_film_ms-=61000
	CinemaCast.hand+=8
	fx._cast_result(me,[{"winners":[{"playerId":"p","seatIndex":0,"amount":120}]}],GameState.snapshot)
	check(CinemaCast.active.begins_with("C05"),"local win")
	me.totalBetThisHand=400
	fx._cast_result(me,[],GameState.snapshot)
	check(CinemaCast.active.begins_with("C09"),"major loss")
	fx._on_room_left()
	check(CinemaCast.active=="","leave table")
	var top := {"categoryName":"一对","tiebreakers":[9,14],"detailName":"一对 · 一对9"}
	var low := {"categoryName":"一对","tiebreakers":[9,13],"score":10}
	var winner := {"playerId":"p","hand":top,"playerName":"甲"}
	var pots := [{"winners":[winner]}]
	var other := {"id":"q","status":"active","evaluatedHand":low}
	check("踢脚 A > K" in TableView._result_line(pots,me,top,[other]),"winning kicker")
	check("踢脚 A > K" in TableView._result_line(pots,other,low,[]),"losing kicker")
	check("胜过 高牌" in TableView._result_line(pots,other,{"categoryName":"高牌"},[]),"different categories")
	GameState.snapshot.street = "showdown"
	GameState.snapshot.showdownResults = pots
	GameState.snapshot.nextHandAt = int(Time.get_unix_time_from_system()*1000)+3000
	table._next_hand_at_ms = GameState.snapshot.nextHandAt
	table._countdown_start = table._next_hand_at_ms-3000
	table._update_status_pill(GameState.snapshot,"showdown",false)
	table._update_clock(table._next_hand_at_ms-50)
	check("你获胜" in table._status_lbl.text,"result stays through countdown")
	check(not CinemaCast.film(2,"C07",table,other),"oversize result skipped")
	pots[0].winners.append({"playerId":"q"})
	check("平分" in TableView._result_line(pots,me,top,[]),"split")
	winner.hand = null
	pots[0].winners.pop_back()
	check("其余玩家弃牌" in TableView._result_line(pots,me,top,[]),"uncontested")
	table.queue_free()
	fx.queue_free()
	GameState.snapshot = {}
	AudioManager.play_voice(0,"allin",1,true,0)
	AudioManager.stop_all_voices()
	AudioManager.sync_line(0,"V34",true)
	check(not AudioManager.is_voice_playing(),"skip repeated bound dialogue")
	AudioManager._last_played_ms["0|allin"]-=61000
	AudioManager.sync_line(0,"V34",true)
	check(AudioManager.is_char_speaking(0),"bound line available again")
	AudioManager.stop_all_voices()
	# Begin at a cycle boundary after the simulated bet and check.
	AudioManager._variant_bags.clear()
	for actor_key in CinemaCast.cast:
		var id := int(actor_key)
		for cue in CinemaCast.cast[str(id)].voices:
			var lines: Array = CinemaCast.cast[str(id)].voices[cue]
			var key := "%d|%s" % [id,cue]
			var prev: int = AudioManager._last_variant.get(key,-1)
			for cycle in 3:
				var seen := {}
				for j in lines.size():
					var take := AudioManager._next_shuffled_variant(key,lines.size())
					check(not seen.has(take) and (lines.size()==1 or take!=prev),"voice "+key)
					seen[take] = true
					prev = take
					AudioManager._last_variant[key] = take
	var lobby := LobbyView.new()
	add_child(lobby)
	for i in count:
		lobby._select_fighter(i,true)
		lobby._on_cycle_stance()
		lobby._on_cycle_expression()
		lobby._on_cycle_performance()
		lobby._audition()
		check(AudioManager.is_char_speaking(i),"audition")
		lobby._stage.clip("C03")
		check(CinemaCast.active.begins_with("C03"),"gallery")
		check(lobby._art.live and CinemaCast.embedded,"preview uses artwork canvas")
		check(CinemaCast.movie.get_parent()==CinemaCast and lobby._art.opacity==0,"no floating frame")
		if i==0:
			await get_tree().create_timer(.6).timeout
			check(lobby._art.opacity>.9 and lobby._art.frame!=null,"decoded video faded in")
			CinemaCast.dismiss_preview()
			await get_tree().create_timer(.3).timeout
			check(lobby._art.frame==null and lobby._art.opacity==0,"dismiss returns to portrait")
		CinemaCast.cancel()
		check(not lobby._art.live,"portrait restored when preview ends")
	CinemaCast.cancel()
	lobby.queue_free()
	AudioManager.stop_all_voices()
	for player in AudioManager._sfx_pool: player.stop()
	await get_tree().create_timer(.5).timeout
	print("CAST TEST ",failures," failures, ",total," movies, ",voices," WAV")
	get_tree().quit(1 if failures else 0)
