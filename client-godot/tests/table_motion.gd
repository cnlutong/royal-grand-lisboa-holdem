extends Node

func _ready() -> void:
	var motion := TableMotion.new()
	add_child(motion)
	var seats: Array[Vector2] = [Vector2(70,300),Vector2(340,300)]
	AppSettings.high_fx_quality = true
	motion.deal_cards(Vector2(210,160),seats,.055)
	motion.chips_fly(seats[0],seats[1],123,1)
	assert(motion.get_child_count()==5)
	assert(motion.get_child(0) is PlayingCardView and not motion.get_child(0).face_up)
	assert(motion.get_child(2) is ChipStackView)
	assert(motion.get_child(2).amount == 100)
	assert(motion.get_child(3).amount == 20)
	assert(motion.get_child(4).amount == 3)
	await get_tree().create_timer(.25).timeout
	for item in motion.get_children():
		assert(item.mouse_filter==Control.MOUSE_FILTER_IGNORE and item.modulate.a>0)
	await get_tree().create_timer(.5).timeout
	assert(motion.get_child_count()==0)
	motion.chips_fly(seats[0],seats[1],6,1)
	motion.clear()
	await get_tree().process_frame
	assert(motion.get_child_count()==0)
	AppSettings.high_fx_quality = false
	motion.deal_cards(Vector2.ZERO,seats,.055)
	motion.chips_fly(seats[0],seats[1],123,1)
	assert(motion.get_child_count()==0)
	print("Table motion PASS")
	get_tree().quit()
