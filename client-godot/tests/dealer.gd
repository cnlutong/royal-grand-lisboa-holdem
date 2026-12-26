extends Node
var failures := 0
var wrapped := false
var previous := 0.
var table := TableView.new()

func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1

func _process(_delta: float) -> void:
	if not is_instance_valid(table) or not table.is_inside_tree(): return
	var room = table._table_felt.dealer.room
	if not room.is_playing(): return
	if previous>21 and room.stream_position<1: wrapped=true
	previous=room.stream_position

func _ready() -> void:
	AppSettings.high_fx_quality=true
	AppSettings.muted=false
	AppSettings.voice_enabled=true
	GameState.snapshot={"street":"preflop","handNumber":1,"seats":[],"config":{"bigBlind":20}}
	add_child(table)
	var fx := FxDirector.new()
	add_child(fx)
	fx.table_view=table
	var stage := table._table_felt.dealer
	await get_tree().create_timer(.4).timeout
	check(previous>0 and stage.surface.get_shader_parameter("room_live"),"room playback")
	var seen := {}
	for event in ["deal","flop","turn","river","wink","win","deal","flop","turn","river","wink","split"]:
		match event:
			"deal": fx._on_hand_started(1)
			"flop","turn","river": fx._on_street_changed(event,[])
			_: stage.perform(event)
		var key := stage.take
		check(key.begins_with(event) and not seen.has(key),"rotation "+event)
		if key.is_empty(): continue
		seen[key]=true
		var spec: Dictionary=stage.slots[key]
		await get_tree().create_timer(spec.delay+.16).timeout
		check(AudioManager.is_char_speaking(99) and stage.surface.get_shader_parameter("operation_mix")>0,key+" voice and picture")
		await get_tree().create_timer(spec.seconds-spec.delay+.04).timeout
		check(stage.take=="" and stage.room.is_playing(),key+" return")
	check(wrapped,"room wrap")
	if OS.has_feature("macos"):
		for spec in stage.slots.values():
			var path := AudioManager.dealer_line_path(spec.event,int(spec.variant))
			check(stage._media.has(path) and stage._media[path] is AudioStream,"prepared "+path)
			if stage._media.has(path):
				check(stage._media[path].data == load(path).data,"same voice bytes "+path)
	stage.perform("deal")
	stage.perform("river")
	check(stage.take.begins_with("river"),"interrupt deal")
	table.hide()
	check(stage.take=="" and not stage.room.is_playing(),"hide")
	table.show()
	AppSettings.high_fx_quality=false
	await get_tree().create_timer(.15).timeout
	check(not stage.room.is_playing() and not stage.perform("turn"),"reduced")
	table.queue_free()
	fx.queue_free()
	await get_tree().create_timer(.4).timeout
	print("dealer clips ",seen.size()," loop ",wrapped," failures ",failures)
	get_tree().quit(int(failures>0))
