extends Control
## The first frame shares its emblem and framing with the engine splash.
const Style := preload("res://scripts/ui/Lounge.gd")
const CITY := preload("res://assets/cinema/macau.png")
const CREST := preload("res://assets/cinema/royal.png")
const BASE := Color("#09110f")
var reveal := 0.0
var compact := 0.0
var busy := false
var elapsed := 0.0
var _motion: Tween
var _brand := HBoxContainer.new()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_brand.alignment = BoxContainer.ALIGNMENT_CENTER
	_brand.add_theme_constant_override("separation", 8)
	_brand.add_child(Style.label("皇家新葡京", 54, Style.IVORY, UiTheme.font_brush()))
	var seal := Style.label("德\n扑", 18, Style.IVORY, UiTheme.font_brush())
	seal.size_flags_vertical = SIZE_SHRINK_CENTER
	seal.add_theme_constant_override("line_spacing", -2)
	seal.add_theme_stylebox_override("normal", UiTheme.make_panel(Color("#af301e"), Color.TRANSPARENT, 3, 0, 4, 3))
	_brand.add_child(seal)
	add_child(_brand)
	create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(self, "reveal", 1.0, 0.95)


func fold(value: bool) -> void:
	if _motion:
		_motion.kill()
	_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_property(self, "compact", float(value), 0.45)


func _process(delta: float) -> void:
	elapsed += delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BASE)
	var center := size.x * 0.5
	var y := size.y * (0.5 - 0.045 * reveal - 0.19 * compact)
	var width := maxf(size.x, y * 1.26) * (1.0 + 0.11 * exp(-elapsed * 1.4))
	var top := maxf(y - width * 0.81, -width * 0.075)
	draw_texture_rect(CITY, Rect2(center - width * 0.5, top, width, width), false, Color(Color.WHITE, reveal))
	_fade(top, top + width * 0.19, BASE, Color(BASE, 0))
	_fade(y - width * 0.34, y + width * 0.17, Color(BASE, 0), BASE)
	draw_rect(Rect2(0, y + width * 0.17, size.x, size.y), BASE)
	# Drifting highlights in the dark foreground.
	for i in 36:
		var phase := fmod(i * 0.618 + elapsed * (0.035 + i % 4 * 0.008), 1.0)
		var x := fmod(i * 137.5, maxf(1, size.x)) + 8.0 * sin(elapsed + i)
		draw_circle(Vector2(x, y + 145 - phase * 300), 0.6 + i % 3 * 0.35, Color(Style.GOLD, sin(phase * PI) * reveal * 0.55), true, -1, true)
	var scale_factor := lerpf(minf(size.x / 430, size.y / 932), 0.82 - compact * 0.22, reveal)
	var extent := Vector2(280, 140) * scale_factor
	draw_texture_rect_region(CREST, Rect2(Vector2(center, y) - extent / 2, extent), Rect2(225, 1188, 840, 420))
	var heading := y + 55 * scale_factor + (1 - reveal) * 28
	_brand.size = Vector2(size.x, 70)
	_brand.position = Vector2(0, heading)
	_brand.modulate.a = reveal
	if busy:
		var line := size.y * 0.8 - 14
		draw_line(Vector2(center - 144, line), Vector2(center + 144, line), Color(Style.GOLD, 0.22), 1)
		var light := center - 115 * cos(elapsed * 3.2)
		for j in range(-28, 29):
			draw_rect(Rect2(light + j, line - 1, 1, 2), Color(Style.GOLD, 1 - absf(j / 29.0)))


func _fade(start: float, end: float, a: Color, b: Color) -> void:
	draw_polygon([Vector2(0,start), Vector2(size.x,start), Vector2(size.x,end), Vector2(0,end)], [a,a,b,b])


func uncover(root: Window) -> void:
	busy = false
	reparent(root, false)
	mouse_filter = MOUSE_FILTER_STOP
	await get_tree().scene_changed
	move_to_front()
	# Allow the destination to draw before lifting the cover.
	await get_tree().process_frame
	var fade := create_tween().set_trans(Tween.TRANS_SINE)
	fade.tween_property(self, "modulate:a", 0.0, 0.38)
	fade.tween_callback(queue_free)
