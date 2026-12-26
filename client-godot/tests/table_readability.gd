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
					dock._top_row.get_child(-1).button_down.emit()
					dock._top_row.get_child(-1).pressed.emit()
					expect(dock._slider_open,"open amount slider")
					dock._slider.value = 12345678
					await get_tree().process_frame
					inspect_controls()
					await sample(count,"showdown",false,2)
					s = GameState.snapshot
					s.config.paceMode = mode
					table._on_snapshot_updated(s)
					await get_tree().process_frame
					inspect_controls()
					verify()
					if mode == "normal": inspect_payout()
	print("Table readability ", "PASS" if failures==0 else "FAIL", " scenarios=",scenarios," checks=",checks," failures=",failures)
	get_tree().quit(int(failures>0))
