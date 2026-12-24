class_name AvatarBadge
extends Control

# Persisted indices. Keep in sync with poker_core::AvatarId.
const FONTS := ["毛笔", "黑体", "小薇体", "行书"]
const EFFECTS := ["鎏金", "朱印", "碧玉", "青花", "霓虹", "墨金"]
const INKS := ["#ffe4ae","#fff1d6","#dcfff2","#153e75","#fff3ff","#ffdf92"]
const XIAOWEI := preload("res://assets/fonts/ZCOOLXiaoWei-Regular.ttf")
const XING := preload("res://assets/fonts/ZhiMangXing-Regular.ttf")

var avatar_id: Variant = 0
var badge_size := 50.0
var dimmed := false


static func font_for(face: int) -> Font:
	return [UiTheme.font_brush(),UiTheme.font_cn(),XIAOWEI,XING][face]


static func is_han(code: int) -> bool:
	return (code >= 0x3400 and code <= 0x4dbf) or (code >= 0x4e00 and code <= 0x9fff)


static func valid_text(value: String) -> bool:
	if value.length() not in range(1,5):
		return false
	for i in value.length():
		if not is_han(value.unicode_at(i)):
			return false
	return true


static func supports(face: int, value: String) -> bool:
	var rid := font_for(face).get_rids()[0]
	var server := TextServerManager.get_primary_interface()
	for i in value.length():
		if not server.font_has_char(rid,value.unicode_at(i)):
			return false
	return true


static func compose(value: String, face: int, effect: int) -> String:
	if not valid_text(value) or face not in range(FONTS.size()) or effect not in range(EFFECTS.size()):
		return ""
	return "A%d%d%s" % [face,effect,value]


static func normalize(id: Variant) -> Variant:
	if id is String:
		if id.length() in range(4,8) and id[0] == "A" and id[1] in "0123" and id[2] in "012345" and valid_text(id.substr(3)):
			return id
		return 0
	if id is int or id is float:
		var n := int(id)
		if (n >> 16) in range(0x10,0x16) and is_han(n & 0xffff):
			return compose(String.chr(n & 0xffff),(n >> 16) & 1,((n >> 16)-0x10) >> 1)
		if n in range(12):
			return n
	return 0


func _init(id: Variant = 0, pixels := 50.0) -> void:
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_avatar(id,pixels)


func set_avatar(id: Variant, pixels := -1.0, muted := false) -> void:
	avatar_id = normalize(id)
	if pixels > 0:
		badge_size = pixels
		custom_minimum_size = Vector2.ONE*pixels
		size = custom_minimum_size
	dimmed = muted
	modulate = Color(.6,.6,.6) if muted else Color.WHITE
	queue_redraw()


func _draw() -> void:
	var c := size * .5
	var r := minf(c.x,c.y) - (1 if badge_size < 40 else 2)
	if avatar_id is String:
		var effect := int(avatar_id[2])
		_draw_custom(c,r,effect)
		_letters(c,r,avatar_id.substr(3),int(avatar_id[1]),effect)
		return
	var tint: Color = [Color("#753328"),Color("#23554c"),Color("#414a69")][avatar_id%3]
	if avatar_id == 0:
		tint = Color("#5b4b2e")
	for i in 16:
		var t := i/16.0
		draw_circle(c-Vector2.ONE*r*t*.50,r*(1-t),Color("#10110e").lerp(tint,.25+.75*t))
	draw_arc(c,r,0,TAU,64,Color("#ceac72"),1.3,true)
	_letters(c,r,Characters.get_avatar(avatar_id).glyph,0,0)


static func cell_offset(count: int, i: int) -> Vector2:
	match count:
		2: return Vector2(0,i-.5)
		3: return Vector2(i-1,0)
		4: return Vector2((i%2)-.5,(i>>1)-.5)
	return Vector2.ZERO


func _letters(center: Vector2, radius: float, value: String, face: int, effect: int) -> void:
	var count := value.length()
	var cell: float = radius * [0.0,1.22,.78,.54,.64][count]
	if effect in [1,5] and count == 4:
		cell = radius*.76
	var font := font_for(face if supports(face,value) else 1)
	var server := TextServerManager.get_primary_interface()
	var rid := font.get_rids()[0]
	var px := maxi(6,roundi(cell * (1.03 if face in [0,3] else .95)))
	for i in count:
		var target := center + cell_offset(count,i)*cell
		var glyph := server.font_get_glyph_index(rid,px,value.unicode_at(i),0)
		# Center the actual ink instead of the font's baseline and line spacing.
		var offset := server.font_get_glyph_offset(rid,Vector2i(px,0),glyph)
		var bounds := server.font_get_glyph_size(rid,Vector2i(px,0),glyph)
		var origin := (target-offset-bounds*.5).round()
		if effect != 3 and px >= 14:
			server.font_draw_glyph(rid,get_canvas_item(),px,origin+Vector2.DOWN*maxf(1,px*.035),glyph,Color("#14091399"))
		server.font_draw_glyph(rid,get_canvas_item(),px,origin,glyph,Color(INKS[effect]))


func _draw_custom(c: Vector2, r: float, effect: int) -> void:
	var stroke := maxf(1, r*.036)
	if effect == 3:
		draw_circle(c,r,Color("#f2f5ee"),true,-1,true)
		draw_arc(c,r*.97,0,TAU,80,Color("#4282bb"),stroke,true)
		draw_arc(c,r*.85,0,TAU,80,Color("#1a4b84"),stroke*.6,true)
		for i in 24:
			draw_circle(c+Vector2.RIGHT.rotated(i*TAU/24)*r*.91,r*.026,Color("#275994"))
		return
	if effect == 4:
		draw_circle(c,r,Color("#210e38"),true,-1,true)
		for i in 2:
			var hue := Color("#54edff") if i == 0 else Color("#ff58d1")
			var start := PI*i+.38
			draw_arc(c,r*.9,start,start+PI-.09,50,Color(hue,.22),r*.18,true)
			draw_arc(c,r*.9,start,start+PI-.09,50,hue,stroke*1.6,true)
		return
	if effect == 5:
		var rect := Rect2(c-Vector2.ONE*r,Vector2.ONE*r*2)
		draw_style_box(UiTheme.make_panel(Color("#14171c"),Color("#ca9f5b"),roundi(r*.12),1,0,0),rect)
		for corner in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2.ONE]:
			var point: Vector2 = c+corner*r*.88
			draw_polyline([point-Vector2(corner.x*r*.36,0),point,point-Vector2(0,corner.y*r*.36)],Color("#f2c774"),stroke,true)
		return
	if effect == 1:
		var edge := roundi(r*.27)
		var seal := UiTheme.make_panel(Color("#af2d21"),Color("#ffddaf"),edge,roundi(stroke),0,0)
		var rect := Rect2(c-Vector2.ONE*r,Vector2.ONE*r*2)
		draw_style_box(seal,rect)
		draw_style_box(UiTheme.make_panel(Color.TRANSPARENT,Color("#ffddaf99"),edge >> 1,1,0,0),rect.grow(-r*.11))
		return
	var jade := effect == 2
	var rim := Color("#91e6c6") if jade else Color("#edc27a")
	var light := Color("#26957e") if jade else Color("#916029")
	var dark := Color("#062822") if jade else Color("#22150c")
	for i in 28:
		var t := i/28.0
		draw_circle(c-Vector2.ONE*r*t*.42,r*(1-t),dark.lerp(light,t))
	draw_arc(c,r,0,TAU,80,rim,stroke,true)
	if jade:
		draw_arc(c,r*.90,PI,PI*1.6,32,Color("#e2fff4aa"),stroke*1.6,true)
		draw_arc(c,r*.92,0,PI*.55,32,Color("#60e0b988"),stroke,true)
	else:
		draw_arc(c,r*.89,0,TAU,80,Color("#efc17677"),1,true)
		for i in 4:
			draw_circle(c+Vector2.RIGHT.rotated(i*PI*.5)*r*.89,stroke*1.3,rim)
