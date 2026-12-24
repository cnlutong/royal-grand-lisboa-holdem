class_name AvatarBadge
extends Control

## Original 12-crest gradient circular avatar badge with ink border, inner sheen,
## and optional acting pulse / winner golden halo.

var cinema := false
var avatar_id: int = 0
var badge_size: float = 50.0
var dimmed: bool = false
var ring_color: Color = Color.TRANSPARENT

var _glyph_lbl: Label


func _init(p_id: int = 0, p_size: float = 50.0, cinematic := false) -> void:
	cinema = cinematic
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
	if cinema:
		_glyph_lbl.add_theme_font_override("font",UiTheme.font_brush())
		_glyph_lbl.add_theme_font_size_override("font_size",int(badge_size*.64))
		_glyph_lbl.add_theme_color_override("font_color",Color("#ffe4ae"))
		queue_redraw()
		return
	UiTheme.style_manga_label(
		_glyph_lbl,
		UiTheme.font_brush(),
		maxi(18, int(badge_size * 0.56)),
		Color("#ffffff") if not dimmed else Color("#aaaaaa"),
		3,
		Vector2(1, 2)
	)
	queue_redraw()


func _draw() -> void:
	var av := Characters.get_avatar(avatar_id)
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 2.0
	var from_c: Color = av["from"]
	var to_c: Color = av["to"]
	if cinema:
		var tint: Color = [Color("#753328"),Color("#23554c"),Color("#414a69")][avatar_id%3]
		if avatar_id == 0:
			tint = Color("#5b4b2e")
		for i in 16:
			var t := i/16.0
			draw_circle(c-Vector2.ONE*r*t*.50,r*(1-t),Color("#10110e").lerp(tint,.25+.75*t))
		draw_arc(c,r,0,TAU,64,Color("#ceac72") if badge_size < 70 else Color("#ffffff33"),1.3,true)
		return
	if dimmed:
		from_c = from_c.darkened(0.55)
		to_c = to_c.darkened(0.55)

	# Optional glow ring
	if ring_color.a > 0.01:
		draw_circle(c, r + 4.0, Color(ring_color.r, ring_color.g, ring_color.b, 0.35))
		draw_arc(c, r + 2.5, 0.0, TAU, 40, ring_color, 3.0, true)

	# Outer ink border + dark base
	draw_circle(c, r + 1.5, UiTheme.INK)
	draw_circle(c, r - 0.5, to_c)
	# Upper radial highlight disc
	draw_circle(c - Vector2(0, r * 0.2), r * 0.78, Color(from_c.r, from_c.g, from_c.b, 0.72))
	# Specular top crescent
	draw_arc(c, r - 2.5, PI * 1.15, PI * 1.85, 24, Color(1, 1, 1, 0.42), 2.0, true)
	# Crisp black outline
	draw_arc(c, r, 0.0, TAU, 40, UiTheme.INK, 2.2, true)
