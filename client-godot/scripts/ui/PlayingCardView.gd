class_name PlayingCardView
extends PanelContainer

## Casino playing card matching & exceeding original PlayingCard.tsx:
## - Original crimson-gold card back texture + Ma Shan Zheng calligraphy "皇" emblem
## - High-contrast ivory face: Anton bold rank + suit top-left, huge suit / Dela court bottom-right
## - Supports 4-color deck mode, flip spring tween, tilt angle, winning gold lift & non-winner dimming

static var _back_tex: Texture2D

var cinema := false
var card_data: Dictionary = {}
var face_up: bool = false
var highlighted: bool = false
var dimmed: bool = false
var four_color: bool = false

var _face_box: Control
var _rank_top: Label
var _suit_top: Label
var _big_corner: Label
var _back_box: Control
var _back_img: TextureRect
var _back_emblem: Label
var _last_card_id: String = ""
var _base_y: float = 0.0


func _init(card_size: Vector2 = Vector2(56, 78)) -> void:
	if _back_tex == null and ResourceLoader.exists("res://assets/textures/card_back.png"):
		_back_tex = load("res://assets/textures/card_back.png") as Texture2D
	custom_minimum_size = card_size
	size = card_size
	pivot_offset = card_size * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	_refresh_visual()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_face_box = Control.new()
	_face_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_face_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_face_box)

	var tl := VBoxContainer.new()
	tl.position = Vector2(4, 2)
	tl.add_theme_constant_override("separation", -4)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face_box.add_child(tl)

	var sheen := _CardSheenOverlay.new()
	sheen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face_box.add_child(sheen)

	_rank_top = Label.new()
	_rank_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rank_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(_rank_top)

	_suit_top = Label.new()
	_suit_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_suit_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(_suit_top)

	_big_corner = Label.new()
	_big_corner.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_big_corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_big_corner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_big_corner.offset_right = -4
	_big_corner.offset_bottom = -1
	_big_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face_box.add_child(_big_corner)

	_back_box = Control.new()
	_back_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_back_box)

	_back_img = TextureRect.new()
	_back_img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_back_img.stretch_mode = TextureRect.STRETCH_SCALE
	_back_img.texture = _back_tex
	_back_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back_box.add_child(_back_img)

	_back_emblem = Label.new()
	_back_emblem.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back_emblem.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_back_emblem.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_back_emblem.text = "皇"
	_back_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back_box.add_child(_back_emblem)


func set_card_size(card_size: Vector2) -> void:
	custom_minimum_size = card_size
	size = card_size
	pivot_offset = card_size * 0.5
	_refresh_visual()


func set_card(
	data: Variant,
	is_highlighted: bool = false,
	is_dimmed: bool = false,
	animate_flip: bool = false,
	use_four_color: bool = false
) -> void:
	highlighted = is_highlighted
	dimmed = is_dimmed
	four_color = use_four_color

	var new_id := ""
	if data is Dictionary and data.has("rank"):
		card_data = data
		face_up = true
		new_id = str(data.get("id", ""))
	else:
		card_data = {}
		face_up = false

	var should_flip := animate_flip and not new_id.is_empty() and new_id != _last_card_id
	_last_card_id = new_id
	_refresh_visual()

	if should_flip and is_inside_tree():
		pivot_offset = custom_minimum_size * 0.5
		scale = Vector2(0.05, 1.06)
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(self, "scale", Vector2.ONE, 0.24)


func _suit_color(suit: String) -> Color:
	if four_color:
		match suit:
			"hearts": return Color("#e0162f")
			"diamonds": return Color("#1d5fe0")
			"clubs": return Color("#0f8a4e")
			_: return Color("#141019")
	return Color("#e0162f") if (suit == "hearts" or suit == "diamonds") else Color("#141019")


func _refresh_visual() -> void:
	_face_box.visible = face_up
	_back_box.visible = not face_up
	if cinema:
		_cinema_card()
		return
	var w := maxf(24.0, custom_minimum_size.x)

	if face_up:
		var rank := int(card_data.get("rank", 2))
		var suit := str(card_data.get("suit", "spades"))
		var r_txt := Characters.rank_label(rank)
		var s_txt := Characters.suit_symbol(suit)
		var col := _suit_color(suit)
		var is_court := rank >= 11 and rank <= 13

		_rank_top.text = r_txt
		_rank_top.add_theme_font_override("font", UiTheme.font_num())
		_rank_top.add_theme_font_size_override("font_size", maxi(11, int(w * 0.36)))
		_rank_top.add_theme_color_override("font_color", col)

		_suit_top.text = s_txt
		_suit_top.add_theme_font_size_override("font_size", maxi(9, int(w * 0.24)))
		_suit_top.add_theme_color_override("font_color", col)

		_big_corner.text = r_txt if is_court else s_txt
		if is_court:
			_big_corner.add_theme_font_override("font", UiTheme.font_display())
			_big_corner.add_theme_font_size_override("font_size", maxi(16, int(w * 0.50)))
		else:
			_big_corner.add_theme_font_override("font", UiTheme.font_ui())
			_big_corner.add_theme_font_size_override("font_size", maxi(18, int(w * 0.56)))
		_big_corner.add_theme_color_override("font_color", col)

		var border_col := UiTheme.GOLD if highlighted else Color("#181016")
		var border_w := 2
		var bg_col := Color("#fffef9") if not dimmed else Color("#a6a098")
		var sb := UiTheme.make_panel(bg_col, border_col, maxi(5, int(w * 0.12)), border_w, 0, 0)
		sb.shadow_size = 7 if highlighted else 4
		sb.shadow_color = Color("#ffcf4dcc") if highlighted else Color(0, 0, 0, 0.58)
		sb.shadow_offset = Vector2(0, 3)
		add_theme_stylebox_override("panel", sb)
	else:
		UiTheme.style_manga_label(_back_emblem, UiTheme.font_brush(), maxi(12, int(w * 0.44)), Color("#ffd97a"), 2, Vector2(1, 1))
		var sb := UiTheme.make_panel(Color("#7a0e20"), Color("#d4a438"), maxi(4, int(w * 0.12)), 1, 0, 0)
		sb.shadow_offset = Vector2(0, 3)
		add_theme_stylebox_override("panel", sb)

	modulate = Color(0.62, 0.62, 0.66, 0.9) if dimmed else Color.WHITE


class _CardSheenOverlay extends Control:
	func _draw() -> void:
		if size.x < 28.0:
			return
		# Subtle inner luxury ivory-gold hairline border + diagonal specular sheen
		var r := Rect2(3.0, 3.0, size.x - 6.0, size.y - 6.0)
		draw_rect(r, Color(0.85, 0.68, 0.28, 0.22), false, 1.0)
		var poly := PackedVector2Array([
			Vector2(0, size.y * 0.28),
			Vector2(size.x * 0.52, 0),
			Vector2(size.x * 0.82, 0),
			Vector2(0, size.y * 0.62),
		])
		draw_colored_polygon(poly, Color(1.0, 0.98, 0.90, 0.14))

func _cinema_card() -> void:
	_back_box.hide()
	modulate = Color(.60,.60,.60) if dimmed else Color.WHITE
	var w := custom_minimum_size.x
	if not face_up:
		add_theme_stylebox_override("panel",UiTheme.make_panel(Color("#852729"),Color("#e9dfc9"),2,1,0,0))
		return
	var sb := UiTheme.make_panel(Color("#faf8f1"), Color("#ffcd75") if highlighted else Color.TRANSPARENT, int(w*.09),2 if highlighted else 0,0,0)
	sb.shadow_size = 4 if w>30 else 1
	sb.shadow_color = Color("#00000066")
	sb.shadow_offset = Vector2(0,2)
	add_theme_stylebox_override("panel",sb)
	var suit := str(card_data.suit)
	_rank_top.text = Characters.rank_label(int(card_data.rank))
	_suit_top.text = Characters.suit_symbol(suit)
	_big_corner.text = _suit_top.text
	var color := _suit_color(suit) if four_color else (Color("#b81f1c") if suit in ["hearts","diamonds"] else Color("#100f0e"))
	for label in [_rank_top,_suit_top,_big_corner]:
		label.add_theme_font_override("font",UiTheme.font_ui())
		label.add_theme_color_override("font_color",color)
	_rank_top.add_theme_font_size_override("font_size",roundi(w*(.43 if _rank_top.text=="10" else .53)))
	_suit_top.add_theme_font_size_override("font_size",roundi(w*.31))
	_big_corner.add_theme_font_size_override("font_size",roundi(w*.51))
	var corner := _rank_top.get_parent() as VBoxContainer
	corner.add_theme_constant_override("separation",-roundi(w*.21))
	corner.position = Vector2(w*.09,-w*.086)
	corner.reset_size()
	_big_corner.offset_bottom = w*.04
	_big_corner.offset_right = -w*(.18 if rotation_degrees < 0 else .075)
	_big_corner.reset_size()
