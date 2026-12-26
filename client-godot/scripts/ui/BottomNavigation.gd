extends VBoxContainer

signal selected(index: int)

const Style := preload("res://scripts/ui/Lounge.gd")
const LABELS := ["大厅", "角色", "战绩", "排行榜", "我的"]
const ICONS := ["hall", "fighters", "cup", "trophy", "me"]
const GAP := 12
const BUTTON_HEIGHT := 55
const HEIGHT := 1 + GAP + BUTTON_HEIGHT
var bar := HBoxContainer.new()
var active := -1
var _rail := ColorRect.new()
var _marker := -1.0


static func bottom_margin(inset: int) -> int:
	return maxi(22, inset + 10)


static func content_margin(inset: int) -> int:
	return bottom_margin(inset) + HEIGHT + GAP


func _init() -> void:
	name = "BottomNavigation"
	set_anchors_preset(PRESET_BOTTOM_WIDE)
	add_theme_constant_override("separation", GAP)
	_rail.draw.connect(_draw_marker)
	bar.sort_children.connect(_rail.queue_redraw)
	_rail.color = Style.LINE
	_rail.custom_minimum_size.y = 1
	add_child(_rail)
	add_child(bar)
	for i in LABELS.size():
		var b := Style.button(LABELS[i], ICONS[i], selected.emit.bind(i), 13, Style.MUTED)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size.y = BUTTON_HEIGHT
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 23)
		b.add_theme_constant_override("v_separation", 4)
		bar.add_child(b)


func apply_safe_insets(bottom: int, left: int, right: int) -> void:
	var side := UiTheme.centered_side_pad(get_viewport_rect().size.x, Style.EDGE, 520)
	offset_left = maxi(side, left + 12)
	offset_right = -maxi(side, right + 12)
	offset_bottom = -bottom_margin(bottom)
	offset_top = offset_bottom - HEIGHT


func set_active(index: int) -> void:
	visible = index >= 0
	if active == index:
		return
	active = index
	if index >= 0:
		if _marker < 0 or Style.Motion.reduced():
			_move_marker(index)
		else:
			Style.Motion.channel(self,&"navigation_motion").tween_method(_move_marker,_marker,float(index),.255)
	for i in bar.get_child_count():
		Style.tint_button(bar.get_child(i), Style.GOLD if i == index else Style.MUTED)

func _move_marker(value: float) -> void:
	_marker = value
	_rail.queue_redraw()


func _draw_marker() -> void:
	if _marker < 0:
		return
	var left := floori(_marker)
	var a: Control = bar.get_child(left)
	var b: Control = bar.get_child(ceili(_marker))
	var x := lerpf(a.get_rect().get_center().x,b.get_rect().get_center().x,_marker-left)
	_rail.draw_line(Vector2(x-16,0),Vector2(x+16,0),Style.GOLD,2,true)
	_rail.draw_circle(Vector2(x,0),3,Style.GOLD,true,-1,true)
