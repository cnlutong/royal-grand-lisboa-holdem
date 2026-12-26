extends VBoxContainer

const Style := preload("res://scripts/ui/Lounge.gd")
const MODES := ["normal", "fast"]

signal selected(mode: String)
var row: HBoxContainer
var note := Style.label("",14,Style.MUTED)
var mode: String

static func title(value: String) -> String:
	return "极速" if value == "fast" else "正常"


func _init(initial: String) -> void:
	row = Style.options(self,"牌桌节奏",["正常","极速"],MODES.find(initial),func(i):
		choose(MODES[i])
		selected.emit(mode))
	row.name = "PaceOptions"
	for i in MODES.size():
		row.get_child(i+1).custom_minimum_size = Vector2(60,44)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(note)
	NetworkClient.capabilities_changed.connect(refresh)
	choose(initial)


func choose(value: String) -> void:
	mode = value
	refresh()


func refresh() -> void:
	var supported := NetworkClient.supports("fastPaceV1")
	for i in MODES.size():
		var button := row.get_child(i+1) as Button
		button.disabled = i == 1 and not supported
		button.button_pressed = mode == MODES[i]
		button.text = ("✓ " if button.button_pressed else "") + title(MODES[i])
		button.accessibility_name = title(MODES[i]) + ("，已选择" if button.button_pressed else "")
	note.text = "仅保留语音，行动间隔更短，思考时间不变" if mode == "fast" else "完整角色演出与原声"
	if not supported:
		note.text = "极速暂不可用，请选择正常" if mode == "fast" else "完整角色演出与原声 · 极速暂不可用"
