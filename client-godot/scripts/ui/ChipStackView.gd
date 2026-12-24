class_name ChipStackView
extends Control

## Compact stacks keep bets readable at all seat positions. A bankroll
## occupies three horizontal stacks, each matching the pot chip diameter.
const COLORS := [Color("#be251c"),Color("#34312e"),Color("#be975f")]
var amount := 0
var unit := 20
var chip_w := 22.0
var bankroll := false

func _init(p_amount := 0, p_unit := 20, p_w := 22.0) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_stack(p_amount,p_unit,p_w)

func set_stack(p_amount: int, p_unit := 20, p_w := 22.0) -> void:
	amount = p_amount
	unit = maxi(1,p_unit)
	chip_w = p_w
	custom_minimum_size = Vector2((chip_w+4)*(3 if bankroll else 1),chip_w)
	size = custom_minimum_size
	visible = amount > 0
	queue_redraw()

func _draw() -> void:
	var r := chip_w*.5
	var height := clampi(ceili(log(maxf(1,float(amount)/unit))/log(4.0)),1,3)
	for i in (3 if bankroll else 1):
		var color: Color = COLORS[i]
		var x := size.x*.5+(i-1)*(chip_w+4) if bankroll else size.x*.5
		draw_set_transform(Vector2(x,size.y*.5+height),0,Vector2(1,.63))
		draw_circle(Vector2(0,3),r+1,Color("#00000077"),true,-1,true)
		for j in height+1:
			var c := Vector2(0,-j*2.35)
			draw_circle(c,r,color.darkened(.4) if j<height else color,true,-1,true)
			for k in 6:
				var a := TAU*k/6
				draw_arc(c,r*.84,a,a+.27,5,Color("#f5e1c4"),r*.26,true)
			draw_arc(c,r*.99,0,TAU,32,Color("#f9e3bf88"),.8,true)
			draw_arc(c,r*.65,0,TAU,32,Color("#ffffff55"),.8,true)
