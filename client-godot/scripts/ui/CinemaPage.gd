extends Control
## Full-screen route hosted on the same modal layer as the existing drawers.
signal key_input(event: InputEventKey)

const Navigation := preload("res://scripts/ui/BottomNavigation.gd")
const Style := preload("res://scripts/ui/Lounge.gd")
var art := preload("res://scripts/ui/CinemaArt.gd").new()
var pad := preload("res://scripts/ui/KeyboardFrame.gd").new()
var body := VBoxContainer.new()
var footer := VBoxContainer.new()
var header := Control.new()
var heading: Label
var back: Button
var scroll := preload("res://scripts/ui/EdgeScroll.gd").new()
var nav_index := -1
var category_strip: HBoxContainer
var compact_form := false
var index: int
var insets := Vector4i.ZERO

func _init(title: String, image: int, close: Callable) -> void:
	index = image
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(art)
	pad.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(pad)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",0)
	pad.add_child(column)
	column.add_child(header)
	back = Style.button("","back",close,16,Style.IVORY)
	back.accessibility_name = "返回"
	back.position.x = -12
	header.add_child(back)
	heading = Style.label(title,41,Style.IVORY,UiTheme.font_brush())
	heading.anchor_top = 1
	heading.offset_top = -99 if image >= 2 else -82
	if index < 0:
		heading.hide()
		back.text = title
		back.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		back.add_theme_font_size_override("font_size",19)
	header.add_child(heading)
	pad.scroll = scroll
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",10)
	scroll.add_child(body)
	footer.add_theme_constant_override("separation",12)
	column.add_child(footer)
	resized.connect(layout)

func prepare_form() -> void:
	compact_form = true
	layout()
	var divider_line := ColorRect.new()
	divider_line.color = Style.LINE
	divider_line.custom_minimum_size.y = 1
	var column := scroll.get_parent()
	column.add_child(divider_line)
	column.move_child(divider_line,footer.get_index())
	var inset := Control.new()
	inset.custom_minimum_size.y = 10
	column.add_child(inset)
	column.move_child(inset,footer.get_index())
	footer.add_theme_constant_override("separation",8)


func add_categories(tabs: HBoxContainer) -> void:
	category_strip = tabs
	var slot := Control.new()
	slot.name = "TabBar"
	slot.custom_minimum_size.y = 48
	var column := scroll.get_parent()
	column.add_child(slot)
	column.move_child(slot,scroll.get_index())
	slot.add_child(tabs)
	tabs.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	layout()


func layout() -> void:
	var side := UiTheme.centered_side_pad(size.x,Style.EDGE,520)
	pad.add_theme_constant_override("margin_left",maxi(side,insets.z+12))
	pad.add_theme_constant_override("margin_right",maxi(side,insets.w+12))
	var top := maxi(22,insets.x+4)
	pad.add_theme_constant_override("margin_top",top)
	var bottom := Navigation.content_margin(insets.y) if nav_index >= 0 else maxi(32, insets.y + 10)
	if compact_form:
		bottom = maxi(16,insets.y+10)
	if category_strip:
		# Extend only the tab strip through the text gutters. Keep the safe area clear.
		category_strip.offset_left = insets.z - maxi(side,insets.z+12)
		category_strip.offset_right = maxi(side,insets.w+12) - insets.w
	pad.add_theme_constant_override("margin_bottom", bottom)
	var height := clampf(size.y-top-maxi(32,insets.y+10)-686,116,190)
	if category_strip:
		height = clampf((size.y-top-bottom)*.17,116,162)
	elif compact_form and index >= 0:
		height = clampf((size.y-top-bottom)*.14,112,136)
	header.custom_minimum_size.y = height if index >= 0 else 68
	if index >= 0:
		art.banner(index,height+top+30)

func gap(h: int) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = h
	body.add_child(spacer)

func note(text: String, tint := Style.MUTED, px := 14) -> Label:
	var item := Style.label(text,px,tint)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(item)
	return item

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.pressed:
		return
	if event is InputEventKey and not event.is_action("ui_cancel"):
		key_input.emit(event)

func section(title: String) -> void:
	var item := Style.label(title,14,Style.GOLD)
	item.custom_minimum_size.y = 38
	item.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	body.add_child(item)

func line(title: String, value := "", tint := Style.IVORY, action := Callable()) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	row.custom_minimum_size.y = 61
	row.mouse_filter = MOUSE_FILTER_IGNORE
	if action.is_valid():
		var button := Style.button("", "", action)
		button.accessibility_name = title
		button.custom_minimum_size.y = 61
		body.add_child(button)
		row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		button.add_child(row)
	else:
		body.add_child(row)
	row.add_child(Style.label(title,16))
	var detail := Style.label(value,15,tint)
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	detail.size_flags_horizontal = SIZE_EXPAND_FILL
	detail.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	row.add_child(detail)
	if action.is_valid():
		var arrow := TextureRect.new()
		arrow.texture = Style.icon("swap")
		arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		arrow.custom_minimum_size.x = 20
		arrow.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(arrow)
	divider()
	return detail

func divider() -> void:
	var rule := ColorRect.new()
	rule.color = Style.LINE
	rule.custom_minimum_size.y = 1
	body.add_child(rule)

func menu_spacing() -> void:
	body.add_theme_constant_override("separation",0)
