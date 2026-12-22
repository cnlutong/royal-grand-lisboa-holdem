class_name ChipStackView
extends Control

## Striped multi-layer casino chip stack whose height scales logarithmically with amount.

const CHIP_COLORS: Array[Color] = [
	Color("#ff3b4e"),
	Color("#29e6ff"),
	Color("#19c39a"),
	Color("#8a3cff"),
	Color("#f6c544"),
	Color("#ff2fd0"),
]

var amount: int = 0
var unit: int = 20
var chip_w: float = 22.0


func _init(p_amount: int = 0, p_unit: int = 20, p_w: float = 22.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_stack(p_amount, p_unit, p_w)


func set_stack(p_amount: int, p_unit: int = 20, p_w: float = 22.0) -> void:
	amount = p_amount
	unit = maxi(1, p_unit)
	chip_w = p_w
	var count := _chip_count()
	var h := chip_w * 0.52 + float(count) * chip_w * 0.18 + 4.0
	custom_minimum_size = Vector2(chip_w + 4.0, h)
	size = custom_minimum_size
	visible = amount > 0
	queue_redraw()


func _chip_count() -> int:
	if amount <= 0:
		return 0
	var ratio := maxf(1.0, float(amount) / float(unit))
	return clampi(int(round(log(ratio) / log(2.0))) + 1, 1, 6)


func _draw() -> void:
	var count := _chip_count()
	if count <= 0:
		return
	var rx := chip_w * 0.5
	var ry := chip_w * 0.25
	var step_y := chip_w * 0.18
	var base_idx := int(amount / unit)

	for i in range(count):
		var cy := size.y - ry - 3.0 - float(i) * step_y
		var cx := size.x * 0.5
		var col := CHIP_COLORS[(i + base_idx) % CHIP_COLORS.size()]
		# Chip rim shadow
		_draw_oval(Vector2(cx, cy + 2.0), rx + 0.8, ry + 0.8, UiTheme.INK)
		# Main chip body
		_draw_oval(Vector2(cx, cy), rx, ry, col)
		# White casino edge ticks
		for k in range(6):
			var a := float(k) * TAU / 6.0
			var p1 := Vector2(cx + cos(a) * rx * 0.65, cy + sin(a) * ry * 0.65)
			var p2 := Vector2(cx + cos(a) * rx * 0.96, cy + sin(a) * ry * 0.96)
			draw_line(p1, p2, Color.WHITE, 1.8, true)
		# Inner recess
		_draw_oval(Vector2(cx, cy), rx * 0.56, ry * 0.56, col.darkened(0.18))
		_draw_oval_outline(Vector2(cx, cy), rx, ry, UiTheme.INK, 1.4)


func _draw_oval(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	pts.resize(24)
	for i in range(24):
		var a := TAU * float(i) / 24.0
		pts[i] = c + Vector2(cos(a) * rx, sin(a) * ry)
	draw_colored_polygon(pts, col)


func _draw_oval_outline(c: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	pts.resize(25)
	for i in range(25):
		var a := TAU * float(i % 24) / 24.0
		pts[i] = c + Vector2(cos(a) * rx, sin(a) * ry)
	draw_polyline(pts, col, width, true)
