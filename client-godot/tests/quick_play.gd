extends Node

const Quick := preload("res://scripts/ui/QuickPlay.gd")
var sheet := BottomSheet.new()
var account_key := "test-" + str(Time.get_ticks_usec())
var sent := {}


func _open() -> Quick:
	var quick := Quick.new()
	quick.setup(sheet.open_page("快速开始", -1), account_key, func(data): sent = data)
	return quick


func _ready() -> void:
	AppSettings.muted = true
	add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	sheet.size = Vector2(375, 667)
	var q := _open()
	assert(q.selection == Quick.DEFAULT)
	for i in Quick.SIZES.size():
		q._choices.seats.get_child(i).pressed.emit()
		assert(q.payload().config.maxPlayers == Quick.SIZES[i])
		assert(q.payload().bots == Quick.SIZES[i] - 1)
	q._choices.level.get_child(2).pressed.emit()
	q._choices.style.get_child(4).pressed.emit()
	q._save.pressed.emit()
	q._choices.seats.get_child(0).pressed.emit()
	q._save.pressed.emit()
	assert(q.saved.size() == 2)
	q = _open()
	assert(q.selection.seats == 2 and q.saved.size() == 2)
	q._saved_list.get_child(2).pressed.emit()
	assert(q._choices.seats.get_child(3).button_pressed)
	q = _open()
	q._start.pressed.emit()
	assert(sent.bots == 8 and sent.botLevel == "hard" and sent.botStyle == "station")
	await get_tree().process_frame
	await get_tree().process_frame
	assert(q._start.get_meta("caption").size.x + 30 <= q._start.size.x)
	assert(q._start.get_global_rect().end.y <= sheet.size.y)
	assert(q.size.x <= sheet.page.scroll.size.x)
	q._save.pressed.emit()
	q._choices.level.get_child(0).pressed.emit()
	q = _open()
	assert(q.saved.size() == 1 and q.selection.level == "easy")
	var cfg := ConfigFile.new()
	cfg.set_value("quick","last",{"seats":14})
	cfg.set_value("quick","saved",[null, {}, q.selection, q.selection])
	assert(cfg.save(q._path) == OK)
	q = _open()
	assert(q.selection == Quick.DEFAULT and q.saved.size() == 1)
	DirAccess.remove_absolute(q._path)
	print("QUICK PLAY PASS")
	get_tree().quit()
