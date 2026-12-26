class_name PlayingCardView
extends PanelContainer

const BOARD_SIZE := Vector2(40,62)
const DEAL_SIZE := Vector2(24,34)
# The moving backs use just two immutable panels. Their textures and
# transforms remain independent, including a skin change during the deal.
static var _deal_panels := {}

var card_data: Dictionary = {}
var face_up: bool = false
var highlighted: bool = false
var dimmed: bool = false
var four_color: bool = false

var preview_back := "":
	set(value):
		preview_back = value
		_refresh_visual()
var preview_face := ""

const COURTS := preload("res://assets/cards/courts.svg")
const SUITS := preload("res://assets/cards/suits.svg")
const SUIT_INDEX := {"spades":0,"hearts":1,"clubs":2,"diamonds":3}
const INK := Color("#171923")
const CRIMSON := Color("#b31529")
const PALETTE := [INK,CRIMSON,Color("#096444"),Color("#184eaa")]

const GOLD_PALETTE := [Color("#ffe3a2"),Color("#ff7375"),Color("#77e7ac"),Color("#89caff")]
const NIGHT_PAPERS := [Color("#192b45"),Color("#ad283c"),Color("#086447"),Color("#215caa")]

var _last_card_id: String = ""
var _turn: Tween
var _painted: Array = []


func _init(card_size: Vector2 = Vector2(56, 78)) -> void:
	custom_minimum_size = card_size
	size = card_size
	pivot_offset = card_size * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_refresh_visual()


func _enter_tree() -> void:
	AppSettings.card_style_changed.connect(_refresh_visual)


func _exit_tree() -> void:
	AppSettings.card_style_changed.disconnect(_refresh_visual)


func set_card_size(card_size: Vector2) -> void:
	if card_size == custom_minimum_size and size == card_size:
		return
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
	highlighted = is_highlighted and data is Dictionary and data.has("rank")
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

	if not face_up or should_flip or GameState.is_fast():
		if _turn: _turn.kill()
		scale = Vector2.ONE
	if should_flip and is_inside_tree() and GameState.table_motion_enabled():
		pivot_offset = custom_minimum_size * 0.5
		scale = Vector2(.04,1)
		_turn = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		_turn.tween_property(self, "scale", Vector2.ONE, .34).set_delay(reveal_delay)


func _face_id() -> String:
	return AppSettings.card_face if preview_face.is_empty() else preview_face


func _back_id() -> String:
	return AppSettings.card_back if preview_back.is_empty() else preview_back


func _channel() -> int:
	var suit: int = SUIT_INDEX[card_data.suit]
	return suit if four_color else suit % 2


func _refresh_visual() -> void:
	modulate = Color(.78,.78,.78) if dimmed else Color.WHITE
	# Successive action snapshots often contain the same seven cards.
	# Compare the actual face (also for previews with no id). Keep modulation
	# and the flip state independent, including when a winner changes.
	var appearance := [face_up, _face_id() if face_up else _back_id(), size, highlighted]
	if face_up:
		appearance.append(card_data.rank)
		appearance.append(card_data.suit)
		appearance.append(four_color)
	if appearance == _painted: return
	_painted = appearance
	var edge := Color("#ffc354") if highlighted else Color("#e6cca1")
	accessibility_name = ("最佳五张，" if highlighted else "") + Characters.rank_label(int(card_data.rank)) + Characters.suit_symbol(card_data.suit) if face_up else "牌背"
	var original := _face_id() == "ivory" if face_up else _back_id() in ["tarot","spade"]
	var paper := Color("#70182a") if original else Color.TRANSPARENT
	if face_up:
		paper = Color("#fffaf0") if original else AppSettings.CARD_FACES[_face_id()].paper
		if _face_id() == "midnight":
			paper = NIGHT_PAPERS[_channel()]
	var border := 2 if highlighted else int(original)
	var radius := maxi(2,roundi(size.x*.09))
	var depth := 5 if highlighted else (4 if size.x > 30 else 1)
	# Reuse this card's own panel; the rank and suit are still drawn independently.
	var current := get_theme_stylebox("panel") as StyleBoxFlat if has_theme_stylebox_override("panel") else null
	if current and current.bg_color == paper and current.border_color == edge \
			and current.border_width_left == border and current.corner_radius_top_left == radius \
			and current.shadow_size == depth:
		queue_redraw()
		return
	var dealing := not face_up and not highlighted and size == DEAL_SIZE
	if dealing and _deal_panels.has(original):
		add_theme_stylebox_override("panel", _deal_panels[original])
		queue_redraw()
		return
	var panel := UiTheme.make_panel(paper,edge,radius,border,0,0)
	panel.shadow_size = depth
	panel.shadow_color = Color("#00000066")
	panel.shadow_offset = Vector2(0,2)
	if highlighted:
		panel.shadow_color = Color("#ffb22b70")
		panel.shadow_offset = Vector2.ZERO
	if dealing: _deal_panels[original] = panel
	add_theme_stylebox_override("panel",panel)
	queue_redraw()


func _draw() -> void:
	var panel := get_theme_stylebox("panel") as StyleBoxFlat
	var inset := panel.border_width_left
	var interior := Rect2(Vector2.ZERO,size).grow(-inset)
	if not face_up:
		draw_texture_rect(AppSettings.CARD_BACKS[_back_id()].texture,interior,false)
		return
	var face_id := _face_id()
	var face: Dictionary = AppSettings.CARD_FACES[face_id]
	var suit: int = SUIT_INDEX[card_data.suit]
	var channel := _channel()
	var rank := int(card_data.rank)
	var rank_color: Color = PALETTE[channel]
	match face_id:
		"royale":
			rank_color = GOLD_PALETTE[channel]
		"porcelain":
			if channel == 0:
				rank_color = Color("#132e50")
		"midnight":
			rank_color = Color("#fffaf1")
		"ivory":
			draw_texture_rect(face.paper,interior,false)

	# Board and showdown cards need one large index and one unobstructed suit.
	var unit := minf(size.x,size.y/1.5)
	if unit < 50:
		var big := Vector2(unit*(.735 if rank == 10 else .575),unit*.62)
		_mark(face.ranks,rank-2,size*Vector2(.5,.27)-big*.5,big,rank_color)
		var symbol := Vector2.ONE*unit*.56
		_mark(SUITS,suit,size*Vector2(.5,.735)-symbol*.5,symbol,rank_color)
		return
	if face_id in AppSettings.CLASSIC_SETS:
		_draw_classic(face_id,face.ranks,rank,suit,rank_color,unit)
		return
	if face_id == "ivory":
		var h := minf(size.y*.35,size.x*.54)
		_mark(face.ranks,rank-2,size*Vector2(.085,.075),Vector2(h*(1.06 if rank == 10 else .90),h),rank_color)
		var original_pip := Vector2.ONE * minf(size.x*.555,size.y*.36)
		var right := .86 if rotation_degrees < 0 else .93
		_mark(SUITS,suit,size*Vector2(right,.927)-original_pip,original_pip,rank_color)
		return

	var index_center := Vector2(.5,.27)
	var suit_center := Vector2(.5,.735)
	var rank_height := .60
	var suit_width := .52
	var rank_aspect := 1.06 if rank == 10 else .90
	match face_id:
		"royale":
			index_center = Vector2(.38 if rank == 10 else .33,.26)
			suit_center = Vector2(.54 if rotation_degrees < 0 else .61,.74)
			suit_width = .59
		"marquee":
			index_center = Vector2(.36 if rank == 10 else .315,.235)
			suit_center = Vector2(.50,.695)
			rank_height = .51
			suit_width = .615
			_mark(SUITS,suit,size*Vector2(.68,.16),Vector2.ONE*size.x*.22,rank_color)
		"midnight":
			rank_height = .67
			suit_width = .48
	var height := minf(size.y*.42,size.x*rank_height)
	var extent := Vector2(height*rank_aspect,height)
	_mark(face.ranks,rank-2,size*index_center-extent*.5,extent,rank_color)
	var pip := Vector2.ONE * minf(size.x*suit_width,size.y*.4)
	_mark(SUITS,suit,size*suit_center-pip*.5,pip,rank_color)


# The glyphs share a 100-unit square so they stay aligned across all ranks.
func _mark(atlas: Texture2D, index: int, origin: Vector2, extent: Vector2, color: Color) -> void:
	draw_texture_rect_region(atlas,Rect2(origin,extent),Rect2(index*128+14,0,100,100),color)

func _draw_classic(id: String, ranks: Texture2D, rank: int, suit: int, ink: Color, unit: float) -> void:
	var court := rank in [11,12,13]
	var jumbo := id == "blueprint"
	var four := id == "greenprint"
	var h := unit*(.435 if jumbo else .32)
	var index := Vector2(h*(1.0 if rank == 10 else .86),h)
	var margin := unit*.061
	for side in 2:
		if side == 1:
			draw_set_transform(size,PI)
		_mark(ranks,rank-2,Vector2(margin,margin),index,ink)
		if four:
			_mark(ranks,rank-2,Vector2(size.x-margin-index.x,margin),index,ink)
			if court:
				var crest := Vector2.ONE*h*.82
				_mark(SUITS,suit,Vector2((size.x-crest.x)*.5,margin+(h-crest.y)*.5),crest,ink)
		else:
			var corner := Vector2.ONE*h*.72
			var x := size.x-margin-corner.x if jumbo else margin+index.x+unit*.045
			_mark(SUITS,suit,Vector2(x,margin+(h-corner.x)*.5),corner,ink)
	draw_set_transform(Vector2.ZERO,0)

	# Reserve the full width between the two index rows for the suit or court.
	var room := size.y-2*(margin+h)-unit*.12
	if court:
		var art := Vector2(room*.55,room)
		draw_texture_rect_region(COURTS,Rect2((size-art)*.5,art),Rect2((rank-11)*300,0,300,600))
	elif rank == 14 or jumbo:
		var symbol := Vector2.ONE*minf(unit*.54,room)
		_mark(SUITS,suit,(size-symbol)*.5,symbol,ink)
	else:
		_draw_pips(rank,suit,ink,unit,room)


func _draw_pips(rank: int, suit: int, ink: Color, unit: float, room: float) -> void:
	var diameter := minf(unit*(.215 if rank <= 5 else .17),room/(4.65 if rank >= 9 else 3.3))
	var pip := Vector2.ONE*diameter
	var span := (room-diameter)*.5
	var rows := 2 if rank <= 5 else (3 if rank <= 8 else 4)
	for row in rows:
		var y := lerpf(-span,span,float(row)/(rows-1))
		if rank <= 3:
			_table_pip(suit,ink,pip,Vector2(0,y))
		else:
			for side in [-1,1]:
				_table_pip(suit,ink,pip,Vector2(side*unit*.24,y))
	if rank in [3,5,9]:
		_table_pip(suit,ink,pip,Vector2.ZERO)
	if rank in [7,8,10]:
		var offset := span*(2.0/3.0 if rank == 10 else .5)
		_table_pip(suit,ink,pip,Vector2(0,-offset))
		if rank != 7:
			_table_pip(suit,ink,pip,Vector2(0,offset))


func _table_pip(suit: int, ink: Color, extent: Vector2, offset: Vector2) -> void:
	draw_set_transform(size*.5+offset,PI if offset.y > 0 else 0.0)
	_mark(SUITS,suit,-extent*.5,extent,ink)
	draw_set_transform(Vector2.ZERO,0)
