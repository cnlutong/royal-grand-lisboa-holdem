class_name BottomSheet
extends Control

## Edge-to-edge mobile BottomSheet drawer hosted on dedicated top CanvasLayer (layer=40):
## - Never overlapped by table seats (SeatPod z_index) or HUD
## - Supports a sticky pinned footer CTA (always visible at bottom without scrolling!)
## - Flush bottom edge with dynamic safe-area bottom inset inside panel

signal closed
const Style := preload("res://scripts/ui/Lounge.gd")
const Page := preload("res://scripts/ui/CinemaPage.gd")
var page: Page
var closing := false
var return_action := Callable()
var _insets := Vector4i.ZERO

var _backdrop: ColorRect
var _sheet_panel: PanelContainer
var _sheet_style: StyleBoxFlat
var _title_lbl: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _footer_box: VBoxContainer
var _tween: Tween
var _carrier := Control.new()
var _hidden_fraction := 1.0
var _dragging := false
var _drag_start := 0.0
var _drag_offset := 0.0
var _reduced := false
var _bottom_inset: int = 16


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()


func apply_safe_insets(_top_pad: int, bottom_pad: int, left_pad: int, right_pad: int) -> void:
	_insets = Vector4i(_top_pad,bottom_pad,left_pad,right_pad)
	if page:
		page.insets = _insets
		page.layout()
	_bottom_inset = maxi(14, bottom_pad + 10)
	if _sheet_style:
		_sheet_style.content_margin_bottom = _bottom_inset
		_sheet_style.content_margin_left = maxi(20, left_pad + 12)
		_sheet_style.content_margin_right = maxi(20, right_pad + 12)


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0, 0, 0, 0.69)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			go_back()
	)
	add_child(_backdrop)

	_carrier.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_carrier.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_carrier)

	_sheet_panel = PanelContainer.new()
	_sheet_panel.anchor_left = 0.0
	_sheet_panel.anchor_right = 1.0
	_sheet_panel.anchor_top = 1.0
	_sheet_panel.anchor_bottom = 1.0
	_sheet_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sheet_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	_sheet_style = UiTheme.make_panel(Color("#141915"), Color("#816744"), 22, 1, 20, 13)
	_sheet_style.border_width_bottom = 0
	_sheet_style.corner_radius_bottom_left = 0
	_sheet_style.corner_radius_bottom_right = 0
	_sheet_style.content_margin_bottom = _bottom_inset
	_sheet_style.shadow_size = 12
	_sheet_style.shadow_offset = Vector2(0, -4)
	_sheet_panel.add_theme_stylebox_override("panel", _sheet_style)
	_carrier.add_child(_sheet_panel)
	_sheet_panel.resized.connect(_place_drawer)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_panel.add_child(outer)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_STOP
	hdr.gui_input.connect(_drag_header)
	# The grabber occupies the panel margin just above the header.
	_sheet_panel.gui_input.connect(func(event: InputEvent):
		if _dragging or (event is InputEventMouseButton and event.position.y <= _sheet_style.content_margin_top):
			_drag_header(event))
	if not Style.Motion.reduced():
		hdr.draw.connect(func():
			var center := Vector2(hdr.size.x*.5,-4)
			hdr.draw_line(center-Vector2(17,0),center+Vector2(17,0),Color(Style.MUTED,.65),3,true))
	outer.add_child(hdr)

	_title_lbl = Label.new()
	_title_lbl.mouse_filter = MOUSE_FILTER_IGNORE
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_override("font",UiTheme.font_ui())
	_title_lbl.add_theme_font_size_override("font_size",22)
	_title_lbl.add_theme_color_override("font_color",Color("#fff7e7"))
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hdr.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.accessibility_name = "关闭"
	close_btn.custom_minimum_size = Vector2(44, 44)
	Style.Motion.bind_press(close_btn,close_btn)
	close_btn.focus_mode = Control.FOCUS_NONE
	UiTheme.style_button(close_btn, Color.TRANSPARENT, Color.TRANSPARENT, UiTheme.BONE, 18, 22)
	close_btn.pressed.connect(go_back)
	hdr.add_child(close_btn)

	# Scrollable body
	_scroll = preload("res://scripts/ui/EdgeScroll.gd").new()
	_scroll.custom_minimum_size = Vector2(0, 120)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(_scroll)

	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 7)
	_scroll.add_child(_body)

	# Sticky pinned footer (always reachable by thumb without scrolling!)
	_footer_box = VBoxContainer.new()
	_footer_box.visible = false
	_footer_box.add_theme_constant_override("separation", 6)
	outer.add_child(_footer_box)


func go_back() -> void:
	if closing:
		return
	if page and _sheet_panel.visible:
		_slide_out()
	elif page:
		if not page.back.disabled:
			page.back.pressed.emit()
	elif return_action.is_valid():
		return_action.call()
	else:
		close_sheet()


func open_page(title: String, image: int, return_to := Callable(), section := -1) -> Page:
	var same_page := page != null and page.heading.text == title
	close_sheet(true)
	_backdrop.hide()
	_sheet_panel.hide()
	closing = false
	page = Page.new(title,image,return_to if return_to.is_valid() else close_sheet.bind(true))
	page.nav_index = section
	page.insets = _insets
	add_child(page)
	move_child(page, 0) # Keep the drawer and its backdrop above the page.
	page.layout()
	show()
	if same_page:
		Style.Motion.reveal(page.scroll,0)
	else:
		Style.Motion.reveal(page.pad,22)
	return page


func open_sheet(title: String, max_h: float = 520.0, keep_page := false) -> VBoxContainer:
	if page and not keep_page:
		close_sheet(true)
	closing = false
	return_action = Callable()
	var replacing := visible and _sheet_panel.visible
	_backdrop.show()
	_sheet_panel.show()
	for c in _body.get_children():
		c.hide()
		c.queue_free()
	for c in _footer_box.get_children():
		c.hide()
		c.queue_free()
	_footer_box.visible = false
	_scroll.scroll_vertical = 0
	_title_lbl.text = title
	var vp_sz := get_viewport_rect().size
	var vp_w := vp_sz.x if vp_sz.x > 100.0 else 430.0
	var vp_h := vp_sz.y if vp_sz.y > 100.0 else 932.0
	_scroll.custom_minimum_size.y = minf(max_h, minf(vp_h * 0.68, vp_h - _insets.x - _bottom_inset - 145))

	var side_pad := float(UiTheme.centered_side_pad(vp_w, 0, 560.0))
	_sheet_panel.offset_left = side_pad
	_sheet_panel.offset_right = -side_pad

	visible = true
	_dragging = false
	_reduced = Style.Motion.reduced()
	if not replacing:
		_hidden_fraction = 1.0
		_backdrop.modulate.a = 0.0
		_place_drawer()
	_animate_drawer(false)
	return _body


func _place_drawer() -> void:
	# Move the parent so Container minimum size and keyboard layout stay independent.
	_carrier.position.y = 0.0 if _reduced else (_sheet_panel.size.y + 16) * _hidden_fraction
	_sheet_panel.modulate.a = 1.0 - _hidden_fraction if _reduced else 1.0


func _set_fraction(value: float) -> void:
	_hidden_fraction = value
	_place_drawer()


func _animate_drawer(out: bool) -> void:
	FrameRate.boost(350)
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(_backdrop,"modulate:a",0.0 if out else 1.0,.15)
	var slide := _tween.tween_method(_set_fraction,_hidden_fraction,1.0 if out else 0.0,
		.16 if out or _reduced else .28)
	slide.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN if out else Tween.EASE_OUT)


func _drag_header(event: InputEvent) -> void:
	if closing or _reduced:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_drag_start = event.global_position.y
			_drag_offset = _carrier.position.y
			_tween.kill()
		elif _dragging:
			_dragging = false
			if event.global_position.y - _drag_start > minf(96,_sheet_panel.size.y*.28):
				go_back()
			else:
				_animate_drawer(false)
	elif _dragging and event is InputEventMouseMotion:
		var travel := maxf(0,_drag_offset + event.global_position.y - _drag_start)
		_set_fraction(minf(1,travel / (_sheet_panel.size.y + 16)))
		_backdrop.modulate.a = 1.0 - _hidden_fraction


func confirm(title: String, hint: String, accept: String, action: Callable, cancel: String, back := Callable()) -> void:
	var body := open_sheet(title, 56)
	return_action = back
	var label := Style.label(hint, 16, Style.MUTED)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(Style.action(accept, action))
	row.add_child(Style.action(cancel, go_back, true))
	set_footer(row)


func set_footer(ctrl: Control) -> void:
	for c in _footer_box.get_children():
		c.hide()
		c.queue_free()
	_footer_box.add_child(ctrl)
	_footer_box.visible = true


func close_sheet(immediate: bool = false) -> void:
	if not visible:
		return
	return_action = Callable()
	closing = true
	if _tween and _tween.is_valid():
		_tween.kill()
	if page:
		page.hide()
		page.queue_free()
		page = null
		immediate = true
	if immediate:
		visible = false
		closed.emit()
		return
	_slide_out()


func _slide_out() -> void:
	closing = true
	_dragging = false
	_animate_drawer(true)
	_tween.chain().tween_callback(func():
		if page:
			_backdrop.hide()
			_sheet_panel.hide()
			closing = false
		else:
			visible = false
			closed.emit()
	)


## Builds a crisp compact mobile Segmented option bar
static func add_segmented(
	parent: VBoxContainer,
	label_text: String,
	options: Array[Dictionary],
	initial_value: Variant,
	on_change: Callable
) -> Callable:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 3)
	parent.add_child(wrap)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_override("font", UiTheme.font_ui())
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", UiTheme.MUTE)
	wrap.add_child(lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	wrap.add_child(row)

	var btns: Array[Button] = []
	var state := {"val": initial_value}

	var refresh := func():
		for i in range(options.size()):
			var active: bool = (options[i]["value"] == state["val"])
			if active:
				UiTheme.style_button(btns[i], UiTheme.GOLD, UiTheme.INK, Color("#1b1003"), 8, 12)
			else:
				UiTheme.style_button(btns[i], Color("#ffffff12"), Color("#ffffff20"), UiTheme.BONE, 8, 12)

	for opt in options:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 34)
		b.text = str(opt["label"])
		var v: Variant = opt["value"]
		b.pressed.connect(func():
			AudioManager.play_sfx("click")
			state["val"] = v
			refresh.call()
			on_change.call(v)
		)
		row.add_child(b)
		btns.append(b)

	refresh.call()
	return func(new_v: Variant):
		state["val"] = new_v
		refresh.call()
