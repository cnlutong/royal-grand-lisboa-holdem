class_name AvatarBadge
extends Control

var avatar_id: int = 0
var badge_size: float = 50.0
var dimmed: bool = false

var _glyph_lbl: Label


func _init(p_id: int = 0, p_size: float = 50.0) -> void:
	avatar_id = p_id
	badge_size = p_size
	custom_minimum_size = Vector2(p_size, p_size)
	size = Vector2(p_size, p_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glyph_lbl = Label.new()
	_glyph_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glyph_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_glyph_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_glyph_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glyph_lbl)
	set_avatar(p_id, p_size, false)


func set_avatar(p_id: int, p_size: float = -1.0, p_dimmed: bool = false) -> void:
	avatar_id = p_id
	if p_size > 0.0:
		badge_size = p_size
		custom_minimum_size = Vector2(p_size, p_size)
		size = Vector2(p_size, p_size)
	dimmed = p_dimmed
	var av := Characters.get_avatar(avatar_id)
	_glyph_lbl.text = str(av["glyph"])
	_glyph_lbl.add_theme_font_override("font",UiTheme.font_brush())
	_glyph_lbl.add_theme_font_size_override("font_size",int(badge_size*.64))
	_glyph_lbl.add_theme_color_override("font_color",Color("#ffe4ae"))
	modulate = Color(.6,.6,.6) if dimmed else Color.WHITE
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 2.0
	var tint: Color = [Color("#753328"),Color("#23554c"),Color("#414a69")][avatar_id%3]
	if avatar_id == 0:
		tint = Color("#5b4b2e")
	for i in 16:
		var t := i/16.0
		draw_circle(c-Vector2.ONE*r*t*.50,r*(1-t),Color("#10110e").lerp(tint,.25+.75*t))
	draw_arc(c,r,0,TAU,64,Color("#ceac72") if badge_size < 70 else Color("#ffffff33"),1.3,true)
