class_name SkewButton
extends BaseButton

## Manga fighting-game skewed parallelogram button (matching & exceeding CSS .btn-skew):
## - Crisp -9 deg sheared vector silhouette with ink border & 3D drop edge
## - Vertical metallic gradient fill (gold / jade / crimson / blood / ash / ghost)
## - Top specular bevel highlight + tactile 3px press sink animation
## - Supports primary title + optional numeric subtitle (e.g., "跟注" / "200")

var tone: String = "gold" # gold | jade | crimson | blood | ash | ghost
var title_text: String = ""
var sub_text: String = ""
var title_size: int = 19
var sub_size: int = 14
var skew_px: float = 9.0
var checked_mark: bool = false

var _title_lbl: Label
var _sub_lbl: Label
var _content: VBoxContainer
var _last_disabled: bool = false


func _init(
	p_title: String = "",
	p_tone: String = "gold",
	p_sub: String = "",
	p_title_size: int = 19
) -> void:
	title_text = p_title
	tone = p_tone
	sub_text = p_sub
	title_size = p_title_size
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(88, 52)
	_build_labels()
	button_down.connect(func():
		if not disabled:
			Input.vibrate_handheld(10)
		_on_visual_change()
	)
	button_up.connect(_on_visual_change)
	mouse_entered.connect(_on_visual_change)
	mouse_exited.connect(_on_visual_change)


func _build_labels() -> void:
	_content = VBoxContainer.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override("separation", 0)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_sub_lbl)

	_sync_labels()


func set_content(p_title: String, p_sub: String = "", p_tone: String = "") -> void:
	title_text = p_title
	sub_text = p_sub
	if not p_tone.is_empty():
		tone = p_tone
	_sync_labels()
	queue_redraw()


func set_tone(p_tone: String) -> void:
	tone = p_tone
	_sync_labels()
	queue_redraw()


func _sync_labels() -> void:
	if _title_lbl == null:
		return
	var pal := _palette()
	var fg: Color = pal["fg"]
	if disabled:
		fg = Color("#8f8488")

	_title_lbl.text = ("✓ " + title_text) if checked_mark else title_text
	_title_lbl.add_theme_font_override("font", UiTheme.font_cn())
	_title_lbl.add_theme_font_size_override("font_size", title_size)
	_title_lbl.add_theme_color_override("font_color", fg)

	_sub_lbl.visible = not sub_text.is_empty()
	_sub_lbl.text = sub_text
	_sub_lbl.add_theme_font_override("font", UiTheme.font_num())
	_sub_lbl.add_theme_font_size_override("font_size", sub_size)
	_sub_lbl.add_theme_color_override("font_color", fg)

	var y_off := 3.0 if is_pressed() and not disabled else 0.0
	_content.offset_top = y_off
	_content.offset_bottom = y_off - 4.0


func _on_visual_change() -> void:
	_sync_labels()
	queue_redraw()


func _palette() -> Dictionary:
	match tone:
		"gold":
			return {
				"top": Color("#fff2be"),
				"mid": Color("#e8b84a"),
				"bot": Color("#a46a14"),
				"edge": Color("#553104"),
				"fg": Color("#1a0d02"),
				"border": UiTheme.INK,
			}
		"jade":
			return {
				"top": Color("#5af5ca"),
				"mid": Color("#19c39a"),
				"bot": Color("#0b765b"),
				"edge": Color("#054032"),
				"fg": Color("#021912"),
				"border": UiTheme.INK,
			}
		"crimson":
			return {
				"top": Color("#ff6276"),
				"mid": Color("#c8102e"),
				"bot": Color("#6a0413"),
				"edge": Color("#320107"),
				"fg": Color("#ffffff"),
				"border": UiTheme.INK,
			}
		"blood":
			return {
				"top": Color("#ff828e"),
				"mid": Color("#ff354a"),
				"bot": Color("#a90f26"),
				"edge": Color("#550612"),
				"fg": Color("#ffffff"),
				"border": UiTheme.INK,
			}
		"ash":
			return {
				"top": Color("#53464b"),
				"mid": Color("#2d2427"),
				"bot": Color("#151012"),
				"edge": Color("#000000"),
				"fg": UiTheme.BONE,
				"border": UiTheme.INK,
			}
		_:
			return {
				"top": Color("#2b1c24cc"),
				"mid": Color("#1c1118cc"),
				"bot": Color("#120a0fcc"),
				"edge": Color("#000000aa"),
				"fg": UiTheme.BONE,
				"border": Color("#ffffff28"),
			}


func _poly(rect: Rect2, sk: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(rect.position.x + sk, rect.position.y),
		Vector2(rect.position.x + rect.size.x, rect.position.y),
		Vector2(rect.position.x + rect.size.x - sk, rect.position.y + rect.size.y),
		Vector2(rect.position.x, rect.position.y + rect.size.y),
	])


func _draw() -> void:
	if _last_disabled != disabled:
		_last_disabled = disabled
		_sync_labels()
	var pal := _palette()
	var pressed := is_pressed() and not disabled
	var hover := is_hovered() and not disabled
	var sink := 3.0 if pressed else 0.0
	var edge_h := 4.0
	var sk := minf(skew_px, size.x * 0.14)
	var body := Rect2(2.0, 1.0 + sink, size.x - 4.0, size.y - edge_h - 3.0)
	var shadow := Rect2(2.0, 1.0 + edge_h, size.x - 4.0, size.y - edge_h - 3.0)

	var alpha := 0.42 if disabled else 1.0

	# Hard 3D drop edge
	if not pressed:
		var ec: Color = pal["edge"]
		ec.a *= alpha
		draw_colored_polygon(_poly(shadow, sk), ec)

	# Upper + lower metallic two-band fill
	var c_top: Color = pal["top"].lightened(0.08) if hover else pal["top"]
	var c_mid: Color = pal["mid"].lightened(0.06) if hover else pal["mid"]
	var c_bot: Color = pal["bot"]
	c_top.a *= alpha
	c_mid.a *= alpha
	c_bot.a *= alpha

	var pts := _poly(body, sk)
	draw_polygon(pts, PackedColorArray([c_top, c_top, c_bot, c_bot]))

	# Gloss upper strip
	var gloss_h := body.size.y * 0.42
	var gloss_rect := Rect2(body.position.x + 2.0, body.position.y + 1.5, body.size.x - 4.0, gloss_h)
	draw_colored_polygon(_poly(gloss_rect, sk * 0.42), Color(1, 1, 1, 0.18 * alpha))

	# Crisp comic ink outline
	var bc: Color = pal["border"]
	bc.a *= alpha
	var outline := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
	draw_polyline(outline, bc, 2.4, true)
