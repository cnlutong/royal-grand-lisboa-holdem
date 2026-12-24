extends Node
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1

func _ready() -> void:
	AppSettings.high_fx_quality = true
	AppSettings.server_url = ""
	AppSettings.muted = false
	AppSettings.voice_enabled = true
	var home := HomeView.new()
	add_child(home)
	var stage := home._showcase
	var pilot := "--pilot" in OS.get_cmdline_user_args()
	var full := "--full" in OS.get_cmdline_user_args()
	var count := 0
	for i in Characters.FIGHTERS.size():
		if pilot and i>0: break
		AppSettings.character_id = i
		for k in ["P01","P01B","P02"]:
			if pilot and k!="P01": continue
			stage.select(i,k=="P02")
			stage.still(k)
			var original: Texture2D = stage.art.picture
			stage.introduce()
			var title: String = str(i)+k
			check(CinemaCast.active==k and CinemaCast.actor==i and stage.art.matched_frame,title+" binding")
			if CinemaCast.active!=k: continue
			check(CinemaCast.score.playing and stage.art.opacity==0,title+" score/entrance")
			var spoke_at := maxf(.58,float(CinemaCast.spec.delay)+.17)
			await get_tree().create_timer(spoke_at).timeout
			check(stage.art.frame!=null and stage.art.opacity>.95 and stage.art.picture==original,title+" stable canvas")
			check(AudioManager.is_char_speaking(i) and AudioManager._current_voice_cue=="sync",title+" voice")
			if full or count==0:
				await get_tree().create_timer(4.23-spoke_at).timeout
			else:
				CinemaCast.dismiss_preview()
				await get_tree().create_timer(.25).timeout
			check(CinemaCast.active=="" and stage.art.picture==original and not stage.art.live and stage.art.frame==null,title+" return")
			check(not CinemaCast.score.playing and not AudioManager.is_voice_playing(),title+" cleanup")
			count+=1
			print("portrait ",title," done")
	if not pilot:
		check(count==Characters.FIGHTERS.size()*3,"all takes")
		home.on_entered_home()
		check(CinemaCast.active==stage.art.art_key,"home entrance")
		CinemaCast.cancel()
		home.hide()
		var lobby := LobbyView.new()
		add_child(lobby)
		lobby.on_entered_lobby()
		var last := Characters.FIGHTERS.size()-1
		for i in Characters.FIGHTERS.size(): lobby._select_fighter(i,true)
		await get_tree().create_timer(.6).timeout
		check(CinemaCast.actor==last and CinemaCast.active=="P02" and AudioManager.is_char_speaking(last),"last choice wins")
		AppSettings.voice_enabled=false
		lobby._select_fighter(1,true)
		await get_tree().create_timer(1.0).timeout
		check(CinemaCast.score.playing and not AudioManager.is_voice_playing(),"music only")
		AppSettings.muted=true
		lobby._select_fighter(2,true)
		await get_tree().create_timer(.6).timeout
		check(not CinemaCast.score.playing and not AudioManager.is_voice_playing(),"muted")
		AppSettings.high_fx_quality=false
		lobby._select_fighter(3,true)
		check(CinemaCast.active=="" and not lobby._art.live,"reduced motion")
		lobby.queue_free()
	home.queue_free()
	await get_tree().create_timer(.4).timeout
	print("PORTRAITS ",count," / failures ",failures)
	get_tree().quit(1 if failures else 0)
