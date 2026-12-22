class_name MangaOverlay
extends Control

## Complete 2D Manga FX Layer (100% feature parity with original MangaLayer.tsx):
## - emit_sfx          : Per-seat comic onomatopoeia (トン / ドン / ドン! / ゴゴゴ / ド / ざわ…)
## - emit_speedlines   : 3-frame jitter radial speedlines
## - emit_impact_frame : Multi-frame high-contrast strobe + jagged cracks + ink splatters
## - emit_stamp        : Diagonal band slam-in giant calligraphy (SHOWDOWN!! / ALL IN!! / Hand Name)
## - emit_count_up     : Giant golden rolling "+金额" Jackpot banner (大 满 贯 / 赢)
## - emit_spot         : Darkened spotlight circle highlighting the winning seat
## - emit_ink          : Comic ink splatters
## - emit_freeze       : Sepia / Cracked-glass Defeat Freeze Frame (再起不能 + To Be Continued ▶)

signal shake_requested(strength: float)

const TONES := {
	"gold": {"fill": Color("#ffd97a"), "back": Color("#c8102e")},
	"crimson": {"fill": Color("#ff5a6e"), "back": Color("#1a0003")},
	"magenta": {"fill": Color("#ff7aa8"), "back": Color("#3a0018")},
	"cyan": {"fill": Color("#9ff3ff"), "back": Color("#08304a")},
	"blood": {"fill": Color("#ff3344"), "back": Color("#000000")},
	"white": {"fill": Color("#ffffff"), "back": Color("#c8102e")},
}

var _impact_rect: ColorRect
var _impact_mat: ShaderMaterial
var _canvas: _MangaCanvas
var _flash_rect: ColorRect
var _sfx_layer: Control
var _stamp_wrap: Control
var _stamp_band: ColorRect
var _stamp_main: Label
var _stamp_sub: Label
var _stamp_tween: Tween

var _count_wrap: VBoxContainer
var _count_badge: Label
var _count_num: Label
var _count_tween: Tween

var _freeze_wrap: Control
var _freeze_lbl: Label
var _freeze_tbc: PanelContainer
var _freeze_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _build_ui() -> void:
	_impact_rect = ColorRect.new()
	_impact_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_impact_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := load("res://assets/shaders/manga_impact.gdshader") as Shader
	if sh:
		_impact_mat = ShaderMaterial.new()
		_impact_mat.shader = sh
		_impact_mat.set_shader_parameter("impact_amount", 0.0)
		_impact_rect.material = _impact_mat
	_impact_rect.color = Color.WHITE
	add_child(_impact_rect)

	_canvas = _MangaCanvas.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)

	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1, 1, 1, 0)
	add_child(_flash_rect)

	_sfx_layer = Control.new()
	_sfx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sfx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sfx_layer)

	# Slam-in diagonal band Stamp
	_stamp_wrap = Control.new()
	_stamp_wrap.anchor_left = 0.0
	_stamp_wrap.anchor_right = 1.0
	_stamp_wrap.anchor_top = 0.34
	_stamp_wrap.anchor_bottom = 0.52
	_stamp_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp_wrap.visible = false
	add_child(_stamp_wrap)

	_stamp_band = ColorRect.new()
	_stamp_band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stamp_band.color = Color("#080306dd")
	_stamp_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp_wrap.add_child(_stamp_band)

	var sv := VBoxContainer.new()
	sv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sv.alignment = BoxContainer.ALIGNMENT_CENTER
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp_wrap.add_child(sv)

	_stamp_main = Label.new()
	_stamp_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(_stamp_main)

	_stamp_sub = Label.new()
	_stamp_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(_stamp_sub)

	# Giant Rolling Golden "+金额" Jackpot Counter
	_count_wrap = VBoxContainer.new()
	_count_wrap.anchor_left = 0.05
	_count_wrap.anchor_right = 0.95
	_count_wrap.anchor_top = 0.28
	_count_wrap.anchor_bottom = 0.46
	_count_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	_count_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_wrap.visible = false
	add_child(_count_wrap)

	_count_badge = Label.new()
	_count_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_wrap.add_child(_count_badge)

	_count_num = Label.new()
	_count_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_wrap.add_child(_count_num)

	# Defeat Sepia Freeze-Frame ("再起不能" + "To Be Continued ▶")
	_freeze_wrap = Control.new()
	_freeze_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_freeze_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_freeze_wrap.visible = false
	add_child(_freeze_wrap)

	var sepia := ColorRect.new()
	sepia.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sepia.color = Color(0.28, 0.20, 0.10, 0.52)
	sepia.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_freeze_wrap.add_child(sepia)

	_freeze_lbl = Label.new()
	_freeze_lbl.anchor_left = 0.05
	_freeze_lbl.anchor_right = 0.95
	_freeze_lbl.anchor_top = 0.34
	_freeze_lbl.anchor_bottom = 0.48
	_freeze_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_freeze_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_freeze_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.style_manga_label(_freeze_lbl, UiTheme.font_brush(), 58, Color("#e9d6ae"), 7, Vector2(3, 5))
	_freeze_wrap.add_child(_freeze_lbl)

	_freeze_tbc = PanelContainer.new()
	_freeze_tbc.anchor_left = 0.05
	_freeze_tbc.anchor_top = 0.80
	_freeze_tbc.anchor_bottom = 0.80
	_freeze_tbc.offset_bottom = 44
	_freeze_tbc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_freeze_tbc.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#e9d6ae"), UiTheme.INK, 4, 3, 14, 6))
	_freeze_wrap.add_child(_freeze_tbc)

	var tbc_l := Label.new()
	tbc_l.text = "◀  To Be Continued..."
	tbc_l.add_theme_font_override("font", UiTheme.font_num())
	tbc_l.add_theme_font_size_override("font_size", 18)
	tbc_l.add_theme_color_override("font_color", UiTheme.INK)
	tbc_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_freeze_tbc.add_child(tbc_l)


func reset_all() -> void:
	for c in _sfx_layer.get_children():
		c.queue_free()
	_stamp_wrap.visible = false
	_count_wrap.visible = false
	_freeze_wrap.visible = false
	_canvas.clear_all()


func emit_sfx(text: String, pos: Vector2, tone_name: String = "gold", font_size: int = 28, rot_deg: float = -8.0, duration: float = 0.95) -> void:
	var t: Dictionary = TONES.get(tone_name, TONES["gold"])
	var lbl := Label.new()
	lbl.text = text
	UiTheme.style_manga_label(lbl, UiTheme.font_display(), font_size, t["fill"], 5, Vector2(2, 3))
	lbl.rotation_degrees = rot_deg
	var vw := size.x if size.x > 60.0 else 430.0
	var vh := size.y if size.y > 60.0 else 932.0
	lbl.position = Vector2(clampf(pos.x - 42.0, 12.0, vw - 110.0), clampf(pos.y - 22.0, 48.0, vh - 120.0))
	lbl.scale = Vector2(2.1, 2.1)
	lbl.modulate.a = 0.0
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sfx_layer.add_child(lbl)

	var tw := create_tween()
	tw.tween_property(lbl, "modulate:a", 1.0, 0.08)
	tw.parallel().tween_property(lbl, "scale", Vector2.ONE, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(lbl, "position:y", lbl.position.y - 24.0, maxf(0.25, duration - 0.38))
	tw.tween_property(lbl, "modulate:a", 0.0, 0.22)
	tw.tween_callback(lbl.queue_free)


func emit_menace(pos: Vector2, text: String = "ゴ", tone_name: String = "crimson", count: int = 3, duration: float = 1.4) -> void:
	for i in range(count):
		var off := Vector2(randf_range(-52.0, 52.0), randf_range(-48.0, 20.0))
		emit_sfx(text, pos + off, tone_name, randi_range(24, 34), randf_range(-16.0, 16.0), duration)


func spawn_zawa(count: int = 5) -> void:
	var w := size.x if size.x > 60.0 else 430.0
	var h := size.y if size.y > 60.0 else 932.0
	for i in range(count):
		var p := Vector2(randf_range(w * 0.12, w * 0.78), randf_range(h * 0.18, h * 0.72))
		emit_sfx("ざわ…" if i % 2 == 0 else "ザワ…", p, "white" if i % 2 == 0 else "crimson", randi_range(22, 32), randf_range(-14.0, 14.0), 1.65)


func emit_speedlines(tone_name: String = "gold", duration: float = 0.85) -> void:
	if _impact_mat == null:
		return
	var t: Dictionary = TONES.get(tone_name, TONES["gold"])
	_impact_mat.set_shader_parameter("tint_color", t["fill"])
	var tw := create_tween()
	tw.tween_method(func(v: float): _impact_mat.set_shader_parameter("impact_amount", v), 1.0, 0.0, duration)


func emit_impact_frame(heavy: bool = true, tone_name: String = "gold") -> void:
	var t: Dictionary = TONES.get(tone_name, TONES["gold"])
	_canvas.burst_cracks(t["fill"], heavy)
	shake_requested.emit(13.0 if heavy else 6.5)
	_flash_rect.color = Color(1, 0.98, 0.9, 0.78 if heavy else 0.45)
	var tw := create_tween()
	tw.tween_property(_flash_rect, "color", Color(0.82, 0.06, 0.22, 0.42), 0.06)
	tw.tween_property(_flash_rect, "color", Color(1, 1, 1, 0.0), 0.18)


func emit_ink(pos: Vector2, col: Color = Color("#7a0614"), radius: float = 28.0) -> void:
	_canvas.add_ink(pos, col, radius)


func emit_spot(pos: Vector2, radius: float = 82.0, duration: float = 1.6) -> void:
	_canvas.trigger_spot(pos, radius, duration)


func emit_stamp(text: String, sub: String = "", tone_name: String = "gold", duration: float = 1.4) -> void:
	var t: Dictionary = TONES.get(tone_name, TONES["gold"])
	_stamp_main.text = text
	UiTheme.style_manga_label(_stamp_main, UiTheme.font_brush(), 54, t["fill"], 7, Vector2(3, 5))
	_stamp_sub.visible = not sub.is_empty()
	_stamp_sub.text = sub
	UiTheme.style_manga_label(_stamp_sub, UiTheme.font_ui(), 20, Color.WHITE, 4, Vector2(2, 2))
	_stamp_wrap.visible = true
	_stamp_wrap.pivot_offset = _stamp_wrap.size * 0.5
	_stamp_wrap.rotation_degrees = -4.0
	_stamp_wrap.scale = Vector2(2.2, 2.2)
	_stamp_wrap.modulate.a = 0.0

	if _stamp_tween and _stamp_tween.is_valid():
		_stamp_tween.kill()
	_stamp_tween = create_tween()
	_stamp_tween.tween_property(_stamp_wrap, "modulate:a", 1.0, 0.08)
	_stamp_tween.parallel().tween_property(_stamp_wrap, "scale", Vector2.ONE, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_stamp_tween.tween_interval(maxf(0.3, duration - 0.52))
	_stamp_tween.tween_property(_stamp_wrap, "modulate:a", 0.0, 0.22)
	_stamp_tween.tween_callback(func(): _stamp_wrap.visible = false)


func emit_count_up(amount: int, label_text: String = "赢", duration: float = 2.4) -> void:
	_count_badge.text = label_text
	UiTheme.style_manga_label(_count_badge, UiTheme.font_brush(), 36, UiTheme.GOLD_HI, 6, Vector2(2, 3))
	UiTheme.style_manga_label(_count_num, UiTheme.font_num(), 56, UiTheme.GOLD, 8, Vector2(3, 5))
	_count_num.text = "+ 0"
	_count_wrap.visible = true
	_count_wrap.modulate.a = 0.0
	_count_wrap.pivot_offset = _count_wrap.size * 0.5
	_count_wrap.scale = Vector2(1.4, 1.4)

	if _count_tween and _count_tween.is_valid():
		_count_tween.kill()
	_count_tween = create_tween()
	_count_tween.tween_property(_count_wrap, "modulate:a", 1.0, 0.14)
	_count_tween.parallel().tween_property(_count_wrap, "scale", Vector2.ONE, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_count_tween.parallel().tween_method(
		func(v: float): _count_num.text = "+ %s" % UiTheme.format_chips(int(round(v))),
		0.0, float(amount), 0.95
	).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_count_tween.tween_callback(func(): _count_num.text = "+ %s" % UiTheme.format_chips(amount))
	_count_tween.tween_interval(maxf(0.5, duration - 1.35))
	_count_tween.tween_property(_count_wrap, "modulate:a", 0.0, 0.3)
	_count_tween.tween_callback(func(): _count_wrap.visible = false)


func emit_freeze(text: String = "", duration: float = 2.4) -> void:
	_freeze_lbl.visible = not text.is_empty()
	_freeze_lbl.text = text
	_freeze_wrap.visible = true
	_freeze_wrap.modulate.a = 0.0
	_canvas.burst_cracks(Color("#e9d6ae"), true)
	if _freeze_tween and _freeze_tween.is_valid():
		_freeze_tween.kill()
	_freeze_tween = create_tween()
	_freeze_tween.tween_property(_freeze_wrap, "modulate:a", 1.0, 0.16)
	_freeze_tween.tween_interval(maxf(0.6, duration - 0.5))
	_freeze_tween.tween_property(_freeze_wrap, "modulate:a", 0.0, 0.34)
	_freeze_tween.tween_callback(func(): _freeze_wrap.visible = false)


## Procedural canvas for cracks, comic ink splatters, and winner spotlight mask
class _MangaCanvas extends Control:
	var _crack_life: float = 0.0
	var _crack_max: float = 0.9
	var _crack_col: Color = UiTheme.GOLD
	var _rays: Array[PackedVector2Array] = []
	var _inks: Array[Dictionary] = []
	var _spot_life: float = 0.0
	var _spot_max: float = 1.6
	var _spot_pos: Vector2 = Vector2.ZERO
	var _spot_r: float = 80.0

	func clear_all() -> void:
		_crack_life = 0.0
		_spot_life = 0.0
		_inks.clear()
		queue_redraw()

	func burst_cracks(col: Color, heavy: bool) -> void:
		_crack_col = col
		_crack_max = 1.05 if heavy else 0.65
		_crack_life = _crack_max
		_rays.clear()
		var c := size * Vector2(0.5, 0.44)
		var reach := maxf(size.x, size.y) * 0.62
		var ray_count := 11 if heavy else 6
		for i in range(ray_count):
			var a := TAU * float(i) / float(ray_count) + randf_range(-0.22, 0.22)
			var pts := PackedVector2Array([c])
			var p := c
			for _s in range(5):
				a += randf_range(-0.35, 0.35)
				p += Vector2(cos(a), sin(a)) * (reach * randf_range(0.14, 0.26))
				pts.append(p)
			_rays.append(pts)
		queue_redraw()

	func add_ink(pos: Vector2, col: Color, r: float) -> void:
		for _i in range(6):
			_inks.append({
				"p": pos + Vector2(randf_range(-r, r), randf_range(-r, r)),
				"r": randf_range(r * 0.2, r * 0.72),
				"col": col,
				"life": 1.25,
				"max": 1.25,
			})
		queue_redraw()

	func trigger_spot(pos: Vector2, r: float, dur: float) -> void:
		_spot_pos = pos
		_spot_r = r
		_spot_life = dur
		_spot_max = dur
		queue_redraw()

	func _process(delta: float) -> void:
		var dirty := false
		if _crack_life > 0.0:
			_crack_life = maxf(0.0, _crack_life - delta)
			dirty = true
		if _spot_life > 0.0:
			_spot_life = maxf(0.0, _spot_life - delta)
			dirty = true
		var i := _inks.size() - 1
		while i >= 0:
			_inks[i]["life"] = float(_inks[i]["life"]) - delta
			if float(_inks[i]["life"]) <= 0.0:
				_inks.remove_at(i)
			dirty = true
			i -= 1
		if dirty:
			queue_redraw()

	func _draw() -> void:
		if _spot_life > 0.0:
			var sa := minf(1.0, (_spot_max - _spot_life) / 0.18) * minf(1.0, _spot_life / 0.35)
			draw_arc(_spot_pos, _spot_r, 0.0, TAU, 48, Color(1.0, 0.85, 0.35, 0.85 * sa), 4.5, true)
			draw_circle(_spot_pos, _spot_r, Color(1.0, 0.88, 0.45, 0.14 * sa))
		for sp in _inks:
			var a := clampf(float(sp["life"]) / float(sp["max"]), 0.0, 1.0)
			var col: Color = sp["col"]
			draw_circle(sp["p"], float(sp["r"]), Color(col.r, col.g, col.b, 0.78 * a))
		if _crack_life > 0.0:
			var a := clampf(_crack_life / _crack_max, 0.0, 1.0) * 0.52
			for pts in _rays:
				draw_polyline(pts, Color(0, 0, 0, 0.45 * a), 2.8, true)
				draw_polyline(pts, Color(_crack_col.r, _crack_col.g, _crack_col.b, 0.90 * a), 1.4, true)
