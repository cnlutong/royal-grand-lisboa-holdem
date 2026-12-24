extends Control
var art: Control
var timer := Timer.new()
var fighter_id := 0

func _init(background: Control) -> void:
	art = background
	CinemaCast.preview_ended.connect(_on_preview_ended)
	custom_minimum_size.y = 220
	size_flags_vertical = SIZE_EXPAND_FILL
	timer.one_shot = true
	timer.timeout.connect(rest)
	add_child(timer)

func select(id: int, studio := false) -> void:
	fighter_id = id
	rest()
	art.fighter(id,studio)

func rest() -> void:
	timer.stop()
	if CinemaCast.target==self: CinemaCast.cancel()

func introduce() -> void:
	rest()
	if AppSettings.high_fx_quality and CinemaCast.start(fighter_id,art.art_key,self,"gallery"):
		art.matched_frame = true
		art.live = true
		art.queue_redraw()
	else:
		AudioManager.play_voice(fighter_id,"select")

func clip(event: String) -> void:
	rest()
	if CinemaCast.preview(fighter_id,event,self):
		art.live = true
		art.queue_redraw()

func present_frame(frame: Texture2D, opacity: float) -> void:
	art.frame = frame
	art.opacity = opacity
	art.queue_redraw()

func _on_preview_ended(host: Control) -> void:
	if host == self:
		art.live = false
		art.matched_frame = false
		art.frame = null
		art.opacity = 0.0
		art.queue_redraw()

func still(key: String) -> void:
	rest()
	art.art_key = key
	art.picture = CinemaCast.picture(fighter_id,key)
	art.queue_redraw()
