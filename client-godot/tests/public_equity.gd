extends Node
## E1 test view only. Use -- --inspect to switch the focused pot interactively.
const Style := preload("res://scripts/ui/Lounge.gd")
var column := VBoxContainer.new()
var toggle: Button
var rows := VBoxContainer.new()
var public: Dictionary
var index := 0

func _ready() -> void:
	public = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/public_equity.json"))
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(column)
	column.add_theme_constant_override("separation",18)
	column.add_child(Style.label("公开跑牌 · 翻牌圈",20,Style.GOLD))
	var board := HBoxContainer.new()
	column.add_child(board)
	for card in public.communityCards: show_card(board,card)
	toggle = Style.button("", "swap", next_pool)
	column.add_child(toggle)
	column.add_child(rows)
	update(public)
	assert(toggle.text.begins_with("主池权益") and rows.get_child_count()==3)
	next_pool()
	assert(rows.get_child_count()==2 and toggle.text.begins_with("边池 1权益"))
	var stale := public.duplicate(true)
	stale.handNumber += 1
	update(stale)
	assert(rows.get_child_count()==0 and not toggle.visible)
	stale = public.duplicate(true)
	stale.locked = false
	update(stale)
	assert(not toggle.visible)
	next_pool()
	await get_tree().process_frame
	for row in rows.get_children():
		assert(row.get_combined_minimum_size().x <= 320)
	print("PUBLIC EQUITY PASS")
	if not "--inspect" in OS.get_cmdline_user_args(): get_tree().quit()

func show_card(parent: Control, data: Dictionary) -> void:
	var card := PlayingCardView.new(Vector2(49,70))
	parent.add_child(card)
	card.set_card(data)

func next_pool() -> void:
	index = (index+1)%public.pots.size()
	update(public)

func update(result: Dictionary) -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	toggle.hide()
	if not result.get("locked",false): return
	for field in ["roomCode","handNumber","street","communityCards","shown","pots"]:
		if public.get(field) != result.get(field): return
	var pot: Dictionary = result.pots[index]
	if pot.eligiblePlayerIds.size()<2: return
	toggle.text = "%s权益 · %d · 切换池" % [pot.label,pot.amount]
	toggle.show()
	for i in pot.eligiblePlayerIds.size():
		var id: String = pot.eligiblePlayerIds[i]
		var row := HBoxContainer.new()
		rows.add_child(row)
		for hand in result.shown:
			if hand.playerId != id: continue
			for c in hand.cards: show_card(row,c)
		row.add_child(Style.label("    %s    %.1f%%" % [id,100*pot.shares[i]],18))
