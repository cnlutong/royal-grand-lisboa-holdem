extends Node
func _ready() -> void:
	get_window().content_scale_size = Vector2i(842,474)
	var felt := ColorRect.new()
	felt.color = Color("#06291f")
	felt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(felt)
	var suits := ["spades","hearts","clubs","diamonds"]
	for row in 5:
		for col in 13:
			var card := PlayingCardView.new(Vector2(50,78))
			add_child(card)
			card.position = Vector2(18+col*63,18+row*90)
			var suit: String = suits[row] if row<4 else suits[col%4]
			var data := {"id":str(col+2)+suit,"rank":col+2,"suit":suit}
			card.set_card(data,false,false,false,row==4)
			assert(card.face_up and card.size==Vector2(50,78))
			if row==4 and col==12: card.set_card(null)
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/dp-deck.png")
	print("Deck PASS")
	get_tree().quit()
