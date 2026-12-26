extends "res://tests/action_fixture.gd"

var sizes := [Vector2(320,740),Vector2(375,667),Vector2(430,932),Vector2(720,960)]
var scenarios := 0

func bounds(node: Control, context: String, target := false) -> void:
	if not node.is_visible_in_tree(): return
	var rect := node.get_global_rect()
	var safe := Rect2(6,0,table.size.x-12,table.size.y-28).grow(.1)
	expect(safe.encloses(rect), scenario+" "+context+" outside safe area "+str(rect))
	if target:
		expect(rect.size.x>=44 and rect.size.y>=44,scenario+" "+context+" below 44 "+str(rect))


func inspect_controls() -> void:
	scenarios += 1
	for label in [table._room_code_lbl,table._status_lbl,table._seconds,table._pool_summary,table._pot_lbl]:
		bounds(label,label.text)
	for label in [table._compact_blinds,table._blinds_lbl,table._link_badge]:
		bounds(label,label.text)
		if label.is_visible_in_tree():
			for pod in table._seat_pods:
				for element in [pod._portrait,pod._name,pod._winner,pod._cards[0]]:
					if element.is_visible_in_tree():
						expect(not element.get_global_rect().intersects(label.get_global_rect()),scenario+" header vs seat "+label.text)
	for b in dock.find_children("*","Button",true,false):
		bounds(b,b.text,true)
	for b in [table._mic_btn,table._log_btn,table._room_code_lbl.get_parent()]:
		bounds(b,b.accessibility_name,true)
		var cutout := Rect2(table.size.x*.5-82,0,164,42)
		expect(not b.get_global_rect().intersects(cutout),scenario+" button hidden by cutout "+b.accessibility_name)
	bounds(dock._slider,"slider")
	bounds(dock._slider_val_lbl,"amount")


func inspect_payout() -> void:
	var stack_y := table._pot_chips.get_global_rect().get_center().y
	var amount_y := table._pot_lbl.get_global_rect().get_center().y
	expect(absf(stack_y - amount_y) <= 1.0, "pot stack centered on the amount")
	var area := table.payout_bounds()
	expect(area.has_area(), "missing payout space")
	for key in boxes:
		expect(not area.intersects(boxes[key]), "payout vs " + key)
	var motion := TableMotion.new()
	add_child(motion)
	AppSettings.high_fx_quality = true
	for net in [-2000, 100, -12345678, 12345678]:
		var existing := get_tree().get_processed_tweens()
		motion.show_net(area.get_center(), net, absi(net) > 100, area.size)
		var label := motion.get_child(0) as Label
		expect(label.get_theme_font_size("font_size") == (28 if absi(net)>100 else 21), "payout type scale")
		expect(label.text.ends_with(preload("res://scripts/ui/Lounge.gd").amount(net)), "payout exact digits")
		var tween: Tween
		for candidate in get_tree().get_processed_tweens():
			if candidate not in existing: tween = candidate
		assert(tween != null)
		tween.pause()
		var start_y := label.position.y
		for frame in 61:
			expect(area.grow(.1).encloses(label.get_global_rect()), "payout outside its strip")
			tween.custom_step(1.0 / 60)
		expect(label.position.y < start_y if net > 0 else label.position.y > start_y, "payout direction")
		tween.kill()
		label.free()
	AppSettings.high_fx_quality = false
	motion.free()


func inspect_prizes() -> void:
	for pod in table._seat_pods:
		for label in [pod._winner,pod._hand]:
			expect(label.is_visible_in_tree(),scenario+" missing payout or hand")
			bounds(label,label.text)
			var px: int = label.get_theme_font_size("font_size")
			var font: Font = label.get_theme_font("font")
			var width := font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
			expect(width <= label.size.x,scenario+" clipped "+label.text)
		if not pod._is_hero:
			var medal: Rect2 = pod._portrait.get_global_rect().grow(4.3 * table._stage_area.scale.x)
			var safe := Rect2(6,0,table.size.x-12,table.size.y-28).grow(.1)
			expect(safe.encloses(medal),scenario+" winner outside safe area "+str(medal))
			expect(not medal.intersects(table._link_badge.get_global_rect()),scenario+" network over winner")


# The upper dock row is for choices and exceptional prompts. Neither a
# quote refresh nor a terminal state should insert a duplicate caption.
func inspect_dock_states(mode: String) -> void:
	var position := dock._turn_row.get_global_rect()
	s.seats[0].chips = 300
	show_quote(82,500,0)
	await get_tree().process_frame
	expect(not dock._info_lbl.visible and not dock._top_row.visible, "no second pot when raising is locked")
	expect(dock._turn_row.get_global_rect() == position and dock._call_btn.text.contains("300"), "same row, capped call")
	expect(table._pot_lbl.text == "560" and table._status_lbl.text.contains("300"), "pot and actual price retained")
	expect(table._status_lbl.get_theme_font_size("font_size") == 18, "active price stays prominent")
	for state in ["folded","allin"]:
		s.seats[0].status = state
		s.actingSeat = 1
		table._on_snapshot_updated(s)
		await get_tree().process_frame
		expect(table._status_lbl.get_theme_font_size("font_size") <= 16, "secondary prompt stays smaller")
		expect(not dock._info_lbl.visible and table._status_lbl.text.contains("等待"), state+" single prompt")
		expect(table._seat_pods[0]._name.text.contains("弃牌" if state=="folded" else "全下"), state+" seat marker")
		expect((dock._runout if state=="allin" else dock._options).is_visible_in_tree(),state+" actions preserved")
	s.actingSeat = null
	s.currentHighestBet = 0
	table._on_snapshot_updated(s)
	expect(not dock._info_lbl.visible and table._status_lbl.text == "等待摊牌", "one runout caption")
	s.mySeatIndex = null
	table._on_snapshot_updated(s)
	expect(not dock._info_lbl.visible and table._watch.visible, "single spectator caption")
	expect(dock._options.get_child(-1).disabled, "full table unavailable")
	s.mySeatIndex = 0
	s.seats[0].status = "busted"
	table._on_snapshot_updated(s)
	expect(dock._info_lbl.visible and "筹码不足" in dock._info_lbl.text, "rebuy explanation retained")
	await sample(2,"showdown",false,1)
	s = GameState.snapshot
	s.config.paceMode = mode
	s.seats[0].canShowCards = true
	table._on_snapshot_updated(s)
	expect(dock._info_lbl.visible and "公开手牌" in dock._info_lbl.text, "consent prompt retained")
	s.seats[0].canShowCards = false
	s.seats[0].hasShownCards = true
	table._on_snapshot_updated(s)
	expect(dock._info_lbl.visible and "已向全桌展示" in dock._info_lbl.text, "public cards confirmed")
	s.seats[0].hasShownCards = false
	table._on_snapshot_updated(s)
	expect(not dock._info_lbl.visible and dock._options.get_child(-1).text == "查看结算", "single settlement")
	expect("净盈亏" in dock._options.get_child(-1).accessibility_name, "accessible settlement")
	expect(table._static_net.is_visible_in_tree() and table._static_net.text == "本手净盈亏 +11,111,111", "static net on felt")
	expect(table.payout_bounds().grow(.1).encloses(table._static_net.get_global_rect()),"net fits strip")
	bounds(table._static_net, "settlement strip")
	if mode == "normal":
		AppSettings.high_fx_quality = true
		GameState.restoring_snapshot = true
		table._on_snapshot_updated(s)
		GameState.restoring_snapshot = false
		s.seats[0].hasShownCards = true
		table._on_snapshot_updated(s)
		expect(table._static_net.visible, "restored net survives a reveal on the same hand")
		s.handNumber += 1
		table._on_snapshot_updated(s)
		expect(not table._static_net.visible, "next animated hand has no extra net")
		AppSettings.high_fx_quality = false


func _ready() -> void:
	get_tree().create_timer(50).timeout.connect(func():get_tree().quit(2))
	NetworkClient._record_rtt(400)
	NetworkClient._record_rtt(500)
	AppSettings.muted = true
	AppSettings.high_fx_quality = false
	add_child(table)
	table.set_anchors_preset(Control.PRESET_TOP_LEFT)
	dock = table._action_dock
	for dimensions in sizes:
		table.size = dimensions
		table.apply_safe_insets(42,28,6,6)
		for count in [2,4,6,9]:
			for four in [true,false]:
				table._four_color = four
				for mode in ["normal","fast"]:
					scenario = str([dimensions,count,four,mode])
					await sample(count,"river",false,2)
					s = GameState.snapshot
					s.config.paceMode = mode
					s.config.ante = 10
					s.config.bigBlind = 100
					s.config.smallBlind = 50
					s.myPlayerId = "0"
					GameState.my_player_id = "0"
					s.seats[0].chips = 12345678
					s.seats[1].characterId = 6
					s.seats[1].name = "みなみとユメの長い名前"
					show_quote(80,1234567,1)
					await get_tree().process_frame
					inspect_controls()
					show_quote(81,1234567,0)
					await get_tree().process_frame
					inspect_controls()
					expect("1,234,567" in table._status_lbl.text and "1,234,567" in dock._call_btn.text,"prompt and action agree")
					expect(table._link_badge.visible and table._link_badge.text=="网络较慢","slow network visible")
					expect("最高注 1,234,567" in table._pool_summary.text,"highest contribution visible")
					expect(table._board_cards.all(func(c):return c.four_color==four),"suit rendering")
					var channels := table._board_cards.map(func(c):return c._channel())
					expect(channels == ([2,3,1,0,2] if four else [0,1,1,0,0]),"all four suits use expected ink")
					for card in table._board_cards:
						expect(Characters.suit_symbol(card.card_data.suit) in card.accessibility_name,"suit in card label")
					dock._top_row.get_child(-1).button_down.emit()
					dock._top_row.get_child(-1).pressed.emit()
					expect(dock._slider_open,"open amount slider")
					dock._slider.value = 12345678
					await get_tree().process_frame
					inspect_controls()
					await inspect_dock_states(mode)
					await sample(count,"showdown",false,2)
					s = GameState.snapshot
					s.config.paceMode = mode
					table._on_snapshot_updated(s)
					await get_tree().process_frame
					inspect_controls()
					verify()
					inspect_prizes()
					if mode == "normal": inspect_payout()
	print("Table readability ", "PASS" if failures==0 else "FAIL", " scenarios=",scenarios," checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))
