extends Control
## A temporary change of view across the upper felt, in table coordinates.
const Style := preload("res://scripts/ui/Lounge.gd")
const Framing := preload("res://scripts/fx/TableFraming.gd")
const Lens := preload("res://scripts/ui/table_closeup.gdshader")
const ACTIONS := {
	"D04":"候场", "T01":"入座", "T02":"等牌", "T03":"看牌", "T04":"思考",
	"T05":"过牌", "T06":"跟注", "T07":"下注", "T08":"加注", "T09":"再加注",
	"T10":"弃牌", "T11":"全押", "T12":"亮牌", "T13":"获胜", "T15":"失利",
	"C05":"小赢", "C08":"小输",
	"C02":"加注","C03":"全押","C06":"大赢","C07":"大赢","C09":"失利","C10":"破产"}
var image := TextureRect.new()
var who := Style.label("",14,Style.IVORY)
var action := Style.label("",34,Style.GOLD,UiTheme.font_brush())
var seat_face: Control
var reserve := ChipStackView.new()

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(426,276)
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var lens := ShaderMaterial.new()
	lens.shader = Lens
	image.material = lens
	add_child(reserve)
	reserve.position = Vector2(260,157)
	add_child(image)
	for label in [who,action]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override("font_shadow_color",Color.BLACK)
		label.add_theme_constant_override("shadow_offset_y",2)
		add_child(label)
	who.size = Vector2(108,24)
	action.size = Vector2(112,48)
	hide()

func fit_above(limit: float) -> void:
	# Leave room for the highest side-pot row on compact layouts.
	size.y = clampf(limit - 8.0,240.0,288.0)
	image.material.set_shader_parameter("height",size.y)

func begin(id: int, event: String, seat: Dictionary, portrait: Control, take: String) -> void:
	var slug: String = CinemaCast.cast[str(id)].slug
	image.material.set_shader_parameter("table_strip", CinemaCast.table_mix)
	image.material.set_shader_parameter("framing", Framing.framing(slug, take))
	seat_face = portrait
	var name_text := str(seat.get("name",Characters.get_fighter(id).name))
	who.text = "你 · "+str(Characters.get_fighter(id).name) if seat.get("id","") == GameState.my_player_id and not GameState.my_player_id.is_empty() else name_text
	action.text = ACTIONS.get(event,"")
	reserve.hide()
	if CinemaCast.table_mix and take=="C02":
		# A large raise leaves a real bankroll, unlike an all-in.
		reserve.set_stack(int(seat.get("chips",0)),11.0)
	if CinemaCast.table_mix:
		action.text = {"T07":"小注","C02":"大注","C07":"巨赢","T14":"惊讶","T16":"回神"}.get(take.left(3),action.text)

func present(frame: Texture2D, weight: float) -> void:
	if GameState.is_fast():
		clear()
		return
	if image.texture != frame:
		image.texture = frame
		image.material.set_shader_parameter("aspect", float(frame.get_width()) / maxf(1,frame.get_height()))
	modulate.a = weight
	var left := 21.0 - 8.0*(1.0-weight)
	var top := 73.0 if CinemaCast.table_mix else 92.0
	who.position = Vector2(left,top)
	action.position = Vector2(left-2,top+21)
	if is_instance_valid(seat_face): seat_face.emphasize(weight)
	show()

func clear() -> void:
	hide()
	image.texture = null
	if is_instance_valid(seat_face): seat_face.emphasize(0.0)
	seat_face = null
