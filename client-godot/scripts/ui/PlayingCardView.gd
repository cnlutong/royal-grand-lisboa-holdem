class_name PlayingCardView
extends PanelContainer

var card_data: Dictionary = {}
var face_up: bool = false
var highlighted: bool = false
var dimmed: bool = false
var four_color: bool = false

var _face_box: Control
var _rank_top: Label
var _suit_top: Label
var _big_corner: Label
var _last_card_id: String = ""
var _turn: Tween


func _init(card_size: Vector2 = Vector2(56, 78)) -> void:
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
	use_four_color: bool = false,
	reveal_delay: float = 0.0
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

	if not face_up or should_flip:
		if _turn: _turn.kill()
		scale = Vector2.ONE
	if should_flip and is_inside_tree() and AppSettings.high_fx_quality:
		pivot_offset = custom_minimum_size * 0.5
		scale = Vector2(.04,1)
		_turn = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		_turn.tween_property(self, "scale", Vector2.ONE, .34).set_delay(reveal_delay)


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
	_update_card()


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

func _update_card() -> void:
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
