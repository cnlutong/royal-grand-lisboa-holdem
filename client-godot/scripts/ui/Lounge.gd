## Shared front-of-house artwork, typography and controls.
extends RefCounted

const Motion := preload("res://scripts/ui/LoungeMotion.gd")
const GOLD := Color("#f5ce90")
const IVORY := Color("#f8f2e7")
const MUTED := Color("#b6beba")
const WINE := Color("#180c13")
const ICONS := {
	"mic": '<rect x="9" y="2" width="6" height="13" rx="3"/><path d="M5 10v2a7 7 0 0 0 14 0v-2M12 19v3M9 22h6"/>',
	"mic_hold": '<path d="M9 5a3 3 0 0 1 6 0v6M9 10v2a3 3 0 0 0 4 3M5 10v2a7 7 0 0 0 11 6M19 10v2l-.4 2M12 19v3M9 22h6M3 3l18 18"/>',
	"log": '<rect x="4" y="2" width="16" height="20" rx="3"/><path d="M8 7h8M8 12h8M8 17h5"/>',
	"erase": '<path d="M9 4H22V20H9L2 12Z M11 9l6 6m0-6-6 6"/>',
	"back": '<path d="M15 5l-7 7 7 7"/>',
	"mail": '<rect x="2" y="4" width="20" height="16" rx="3"/><path d="m3 6 9 7 9-7"/>',
	"key": '<rect x="4" y="10" width="16" height="12" rx="3"/><path d="M7 10V7a5 5 0 0 1 10 0v3M12 15v2"/>',
	"eye": '<path d="M2 12Q12 -3 22 12Q12 27 2 12Z"/><circle cx="12" cy="12" r="3"/>',
	"hidden": '<path d="M3 3l18 18M5 6q-2 2-3 6 5 8 13 6M9 5q8-2 13 7l-3 4M9 9q-2 8 6 6"/>',
	"server": '<path d="M2 8Q12-1 22 8M5 12q7-6 14 0M8 16q4-3 8 0M12 20h.1"/>',
	"gear": '<path d="m9 2-.6 2.6-2 .9-2.5-.8L1.7 9l2 1.8v2.5l-2 1.8 2.2 4.2 2.5-.8 2 .9L9 22h6l.6-2.6 2-.9 2.5.8 2.2-4.2-2-1.8v-2.5l2-1.8-2.2-4.3-2.5.8-2-.9L15 2Z"/><circle cx="12" cy="12" r="3.5"/>',
	"daole": '<path fill="white" stroke="none" fill-rule="evenodd" d="M3 4H12C24 4 24 20 12 20H3L4 18H6V6H3ZM8.4 6.5V17.5H12C20.8 17.5 20.8 6.5 12 6.5Z"/><path fill="white" stroke="none" d="M10.4 1H12.2V21L10.4 23ZM14 1H15.8V21L14 23Z"/>',
	"add": '<path d="M4 12h16M12 4v16"/>',
	"enter": '<path d="M11 3h7q3 0 3 3v12q0 3-3 3h-7M2 12h13m-5-5 5 5-5 5"/>',
	"hall": '<path d="M2 10 12 2l10 8M5 8v13h14V8M10 21v-7h4v7"/>',
	"fighters": '<path d="M12 2Q8 6 4 10C-1 16 6 21 11 16L9 22H15L13 16C18 21 25 16 20 10Z"/>',
	"trophy": '<path d="M6 3h12v6a6 6 0 0 1-12 0ZM6 5H2v2q0 5 5 5M18 5h4v2q0 5-5 5M12 15v5M7 21h10"/>',
	"cup": '<path d="M4 20v-8h4v8zm6 0V4h4v16zm6 0V8h4v12z"/>',
	"me": '<circle cx="12" cy="7" r="4.3"/><path d="M3 21a9 8 0 0 1 18 0Z"/>',
	"swap": '<path d="M9 5l7 7-7 7"/>',
	"play": '<path d="M6 3 21 12 6 21Z" fill="white"/>',
	"sound": '<path d="M2 9v6h4l6 5V4L6 9ZM16 8q4 4 0 8m3-11q6 7 0 14"/>',
	"book": '<path d="M2 4q5-2 10 1 5-3 10-1v15q-5-2-10 1-5-3-10-1ZM12 5v15"/>',
	"cards": '<rect x="8" y="4" width="13" height="17" rx="2"/><path d="M6 3 2 4l3 15m9-10 2.5 3.5L14 16l-2.5-3.5Z"/>',
}
static var _icons := {}


static func icon(key: String) -> Texture2D:
	if not _icons.has(key):
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" fill="none" stroke="white" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">%s</svg>' % ICONS[key]
		var img := Image.new()
		img.load_svg_from_string(svg, 3.0)
		_icons[key] = ImageTexture.create_from_image(img)
	return _icons[key]


static func label(text: String, px: int, color := IVORY, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font if font else UiTheme.font_ui())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, symbol: String, cb: Callable, px := 16, color := GOLD, animate_face := true) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(44, 44)
	b.add_theme_font_override("font", UiTheme.font_ui())
	b.add_theme_font_size_override("font_size", px)
	b.add_theme_constant_override("h_separation", 9)
	b.add_theme_constant_override("icon_max_width", 21)
	if symbol != "":
		b.icon = icon(symbol)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if text.is_empty() else HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	tint_button(b, color)
	if animate_face:
		Motion.bind_press(b,b)
	b.pressed.connect(func(): AudioManager.play_sfx("click"))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func tint_button(b: Button, color: Color) -> void:
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var tint := color
		match state:
			"hover": tint = color.lightened(0.2)
			"pressed": tint = color.darkened(0.3)
			"disabled": tint.a = 0.45
		b.add_theme_color_override("font_" + ("" if state == "normal" else state + "_") + "color", tint)
		b.add_theme_color_override("icon_" + state + "_color", tint)


static func action(text: String, cb: Callable, primary := false, symbol := "") -> Button:
	var b := button("", "", cb,16,GOLD,false)
	b.accessibility_name = text
	b.custom_minimum_size.y = 54
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var plate := Plate.new()
	plate.primary = primary
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(plate)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 10)
	plate.add_child(row)
	if symbol != "":
		var glyph := TextureRect.new()
		glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		glyph.custom_minimum_size.x = 20
		glyph.texture = icon(symbol)
		glyph.modulate = IVORY
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(glyph)
	var caption := label(text, 17, IVORY)
	caption.name = "Caption"
	row.add_child(caption)
	b.set_meta("caption", caption)
	Motion.bind_press(b,plate)
	b.button_down.connect(func(): plate.modulate = Color(0.83,0.8,0.77))
	b.button_up.connect(func(): plate.modulate = Color.WHITE)
	return b


const EDGE := 22
const LINE := Color("#ffffff20")
const SURFACE := Color("#18231f")
const SELECTED := Color("#362f22")

class Plate extends Control:
	var primary := false

	func _draw() -> void:
		var box := UiTheme.make_panel(Color("#bc2c1b") if primary else SURFACE, Color("#ffffff30"),7,1,0,0)
		draw_style_box(box,Rect2(Vector2.ZERO,size))
		if primary:
			draw_polygon([Vector2(2,4),Vector2(size.x-3,4),size-Vector2(3,4),Vector2(2,size.y-4)],
				[Color("#ed532f55"),Color("#e24a2d22"),Color("#740c0644"),Color("#870a0322")])

static func input(field: LineEdit) -> void:
	field.add_theme_font_override("font", UiTheme.font_ui())
	field.add_theme_font_size_override("font_size", 16)
	field.add_theme_color_override("font_color", IVORY)
	for state in ["normal","focus"]:
		field.add_theme_stylebox_override(state,UiTheme.make_panel(Color("#131e1b"),GOLD if state == "focus" else LINE,6,1,12,8))

const Slide := preload("res://scripts/ui/SelectionSlide.gd")
const OPTION_EDGE := Color("#202b27")


# Draw one recessed surface for the whole choice, independent of its hit targets.
static func choice_surface(row: Container, first: Button) -> void:
	var surface := UiTheme.make_panel(Color("#121e1a"),Color.TRANSPARENT,9,0,0,0)
	row.draw.connect(func():
		var x := first.position.x
		row.draw_style_box(surface,Rect2(x,0,row.size.x-x,row.size.y)))
	row.sort_children.connect(row.queue_redraw)
	var highlight := UiTheme.make_panel(SELECTED,Color("#bf9c65"),7,1,0,0)
	highlight.set_expand_margin_all(-3)
	Slide.new(row,highlight)


static func choice_style(item: Button) -> void:
	item.custom_minimum_size.y = 44
	var clear := UiTheme.make_panel(Color.TRANSPARENT,Color.TRANSPARENT,0,0,0,0)
	var hover := UiTheme.make_panel(Color("#ffffff0b"),Color.TRANSPARENT,7,0,0,0)
	# Inset only the ink so the full segment remains tappable.
	hover.set_expand_margin_all(-3)
	item.add_theme_stylebox_override("normal",clear)
	item.add_theme_stylebox_override("disabled",clear)
	item.add_theme_stylebox_override("hover",hover)
	item.add_theme_color_override("font_color",Color("#c9d1cc"))
	for state in ["pressed","hover_pressed"]:
		item.add_theme_stylebox_override(state,clear)
		item.add_theme_color_override("font_"+state+"_color",GOLD)


static func form_options(parent: Container, title: String, names: Array, selected: int, changed: Callable) -> HBoxContainer:
	var row := options(parent,title,names,selected,changed)
	row.add_theme_constant_override("separation",0)
	if title:
		var caption := row.get_child(0) as Label
		caption.custom_minimum_size.x = 77
		caption.add_theme_font_size_override("font_size",16)
		if names.size() >= 5:
			var fit_caption := func():
				var narrow := row.size.x < 77 + 44*names.size()
				caption.custom_minimum_size.x = 56 if narrow else 77
				caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if narrow else TextServer.AUTOWRAP_OFF
				caption.add_theme_font_size_override("font_size",13 if narrow else 16)
			row.resized.connect(fit_caption)
			fit_caption.call()
	choice_surface(row,row.get_child(0 if title.is_empty() else 1))
	for item in row.get_children():
		if item is Button: choice_style(item)
	return row


static func options(parent: Container, title: String, names: Array, selected: int, changed: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",5)
	parent.add_child(row)
	if title:
		var caption := label(title,15)
		caption.custom_minimum_size.x = 72
		row.add_child(caption)
	var group := ButtonGroup.new()
	for i in names.size():
		var b := button(str(names[i]),"",changed.bind(i),15,IVORY)
		b.custom_minimum_size = Vector2(0,41)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == selected
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			var on: bool = state.contains("pressed")
			b.add_theme_stylebox_override(state,UiTheme.make_panel(SELECTED if on else SURFACE,Color("#c5a26b") if on else LINE,5,1,0,0))
			if on:
				b.add_theme_color_override("font_"+state+"_color",GOLD)
		row.add_child(b)
	return row


static func amount(value: int) -> String:
	var s := str(absi(value))
	var pos := s.length()-3
	while pos > 0:
		s = s.insert(pos, ",")
		pos -= 3
	return s

## Keep numeric readouts exact while they fit. Reserve ellipses for names.
static func fit_label(node: Label, width: float, preferred: int, smallest: int = 10) -> float:
	var font := node.get_theme_font("font")
	var px := preferred
	var measured := font.get_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	while px > smallest and measured > width:
		px -= 1
		measured = font.get_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	# Keep measuring even hidden labels. Reapplying an identical override
	# invalidates layout for every player on every public snapshot.
	if not node.has_theme_font_size_override("font_size") or node.get_theme_font_size("font_size") != px:
		node.add_theme_font_size_override("font_size",px)
	return measured


const HELP := Color("#9aa9a2")


static func help_text(text := "") -> Label:
	var item := label(text,12,HELP)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return item


static func switch_row(parent: Container, title: String, enabled: bool) -> Button:
	var control := button(title,"",Callable(),16,IVORY)
	control.alignment = HORIZONTAL_ALIGNMENT_LEFT
	control.custom_minimum_size.y = 48
	control.toggle_mode = true
	control.add_theme_color_override("font_pressed_color",IVORY)
	control.button_pressed = enabled
	parent.add_child(control)
	var track := UiTheme.make_panel(Color.TRANSPARENT,Color.TRANSPARENT,14,0,0,0)
	var progress := [float(enabled)]
	# A page change can free the switch before deferred persistence feedback runs.
	var target: WeakRef = weakref(control)
	control.toggled.connect(func(_on: bool):
		var current := target.get_ref() as Button
		if not current: return
		var update := func(value: float):
			progress[0] = value
			current.queue_redraw()
		var on := current.button_pressed
		if not current.is_inside_tree() or Motion.reduced():
			update.call(float(on))
			return
		Motion.channel(current,&"switch_motion").tween_method(update,progress[0],float(on),.18), CONNECT_DEFERRED)
	control.draw.connect(func():
		var x := control.size.x - 50
		var y := control.size.y * .5
		track.bg_color = Color("#42504a").lerp(Color("#dcb273"),progress[0])
		control.draw_style_box(track,Rect2(x,y-14,48,28))
		control.draw_circle(Vector2(x+14+20*progress[0],y),11,Color.WHITE,true,-1,true))
	control.accessibility_name = title
	return control
