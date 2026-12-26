extends VBoxContainer

const Style := preload("res://scripts/ui/Lounge.gd")

func _ready() -> void:
	FrameRate.refresh()
	FrameRate.modes_changed.connect(_build)
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var labels := []
	for fps in FrameRate.available: labels.append(str(fps))
	var modes := Style.form_options(self,"帧率模式",["固定","动态"],int(AppSettings.dynamic_fps),_mode)
	modes.name = "Modes"
	var rates := Style.form_options(self,"帧率上限",labels,FrameRate.available.find(FrameRate.limit),_rate)
	rates.name = "Rates"
	var hint := Style.help_text()
	hint.name = "Hint"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	_hint()


func _mode(index: int) -> void:
	FrameRate.set_dynamic(index == 1)
	_hint()


func _rate(index: int) -> void:
	FrameRate.configure(FrameRate.available[index],AppSettings.dynamic_fps)
	_hint()


func _hint() -> void:
	$Hint.visible = AppSettings.dynamic_fps
	$Hint.text = "空闲时降至 30 帧" if FrameRate.limit > 30 else "当前上限为 30 帧，动态调节不生效"
