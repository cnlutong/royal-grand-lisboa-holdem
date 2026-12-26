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
	var modes := Style.options(self,"帧率模式",["固定","动态"],int(AppSettings.dynamic_fps),_mode)
	modes.name = "Modes"
	var rates := Style.options(self,"帧率上限",labels,FrameRate.available.find(FrameRate.limit),_rate)
	rates.name = "Rates"
	var hint := Style.label("",13,Style.MUTED)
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
	if FrameRate.limit == 30:
		$Hint.text = "上限为 30 帧时，两种模式在前台均以 30 帧运行。"
	elif AppSettings.dynamic_fps:
		$Hint.text = "操作和牌桌动画最高 %d 帧，空闲时降至 30 帧，单独播放演出最高 60 帧。" % FrameRate.limit
	else:
		$Hint.text = "固定上限为每秒 %d 帧。高帧率会增加耗电和发热。" % FrameRate.limit
