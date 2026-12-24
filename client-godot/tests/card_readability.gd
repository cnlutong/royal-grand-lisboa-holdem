extends Node

const SUITS := ["spades","hearts","clubs","diamonds"]

class Probe extends PlayingCardView:
	var has_rank := false
	var has_suit := false

	func _mark(atlas: Texture2D, index: int, origin: Vector2, extent: Vector2, color: Color) -> void:
		if atlas == SUITS:
			assert(index == SUIT_INDEX[card_data.suit])
			has_suit = true
		else:
			assert(index == card_data.rank-2)
			has_rank = true
		super._mark(atlas,index,origin,extent,color)


func verify_decks() -> void:
	var probes: Array[Probe] = []
	for id in AppSettings.CARD_FACES:
		for suit in SUITS:
			for rank in range(2,15):
				var card := Probe.new()
				card.preview_face = id
				card.set_card({"rank":rank,"suit":suit})
				probes.append(card)
				add_child(card)
	for extent in [Vector2(63,100),PlayingCardView.BOARD_SIZE,Vector2(24,36)]:
		for four in [false,true]:
			for card in probes:
				card.has_rank = false
				card.has_suit = false
				card.set_card_size(extent)
				card.set_card(card.card_data,false,false,false,four)
			await RenderingServer.frame_post_draw
			for card in probes:
				assert(card.has_rank and card.has_suit,"%s %s" % [card.preview_face,card.card_data])
	for card in probes:
		card.queue_free()
	print("Checked %d rank and suit combinations" % (probes.size()*6))


func _ready() -> void:
	get_window().content_scale_size = Vector2i(928,992)
	var felt := ColorRect.new()
	felt.color = Color("#09352b")
	felt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(felt)
	var y := 12
	for id in AppSettings.CARD_FACES:
		for i in 2:
			var hero := sample(id,13-i,i,Vector2(63,100),Vector2(22+i*65,y),false)
			hero.rotation_degrees = -10 if i == 0 else 11
		for i in 13:
			sample(id,i+2,i%4,PlayingCardView.BOARD_SIZE,Vector2(171+i*46,y+22),false)
		for i in 4:
			sample(id,[6,9,10,14][i],i,Vector2(24,36),Vector2(796+i*29,y+10),true)
			sample(id,[11,12,13,8][i],i,Vector2(24,36),Vector2(796+i*29,y+58),true,true)
		y += 124
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/dp-readability.png")
	if "--verify" in OS.get_cmdline_user_args():
		await verify_decks()
	print("Card readability preview PASS")
	get_tree().quit()

func sample(id: String, rank: int, suit: int, extent: Vector2, at: Vector2, four: bool, dim := false) -> PlayingCardView:
	var card := PlayingCardView.new(extent)
	card.preview_face = id
	card.position = at
	card.set_card({"rank":rank,"suit":SUITS[suit]},false,dim,false,four)
	add_child(card)
	return card
