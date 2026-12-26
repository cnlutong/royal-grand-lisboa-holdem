class_name ChipStackView
extends Control

# Each decimal place is a denomination. Even odd all-ins need at most
# nine chips per colour, independent of blind size.
const COLORS := [Color("#a69d88"), Color("#cc3527"), Color("#128665"), Color("#276ab3"),
	Color("#8651ae"), Color("#c38a31"), Color("#263349"), Color("#b83f79"), Color("#198c99")]
var amount := 0
var chip_w := 22.0
var bankroll := false
var stack_spacing := 4.0
var piles: Array[int] = []

static func split_amount(value: int) -> Array[int]:
	var result: Array[int] = []
	var face := 1
	while value > 0:
		var count := value % 10
		if count: result.push_front(count * face)
		@warning_ignore("integer_division")
		value = value / 10
		if value: face *= 10
	return result

func _init(p_amount := 0, width := 22.0) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_stack(p_amount,width)

func set_stack(value: int, width := 22.0) -> void:
	var extent := Vector2(width+4+((width+stack_spacing)*2 if bankroll else 0),width)
	visible = value > 0
	if amount == value and chip_w == width and custom_minimum_size == extent:
		return
	if amount != value:
		amount = value
		piles = split_amount(value)
	chip_w = width
	custom_minimum_size = extent
	size = extent
	queue_redraw()

func _draw() -> void:
	var spacing := minf(chip_w+stack_spacing, (size.x-4)/maxi(1,piles.size()))
	var r := minf(chip_w*.5,spacing*.68)
	for i in piles.size():
		var exponent := 0
		var count := piles[i]
		while count >= 10:
			@warning_ignore("integer_division")
			count = count / 10
			exponent += 1
		var color: Color = COLORS[exponent % COLORS.size()]
		var x := size.x*.5+(i-(piles.size()-1)*.5)*spacing
		var rise := minf(2.6,chip_w*.13)
		draw_set_transform(Vector2(x,size.y*.5+(count-1)*rise*.315),0,Vector2(1,.63))
		draw_circle(Vector2(0,3),r+1,Color("#00000077"),true,-1,true)
		for j in count:
			var c := Vector2(0,-j*rise)
			draw_circle(c,r,color.darkened(.35) if j<count-1 else color,true,-1,true)
			for k in 6:
				var a := TAU*k/6
				draw_arc(c,r*.84,a,a+.27,5,Color("#f5e1c4"),r*.26,true)
			draw_arc(c,r*.99,0,TAU,32,Color("#f9e3bf88"),.8,true)
			if j==count-1:
				draw_arc(c,r*.65,0,TAU,32,Color("#ffffff77"),.8,true)
