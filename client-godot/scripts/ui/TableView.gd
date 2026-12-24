class_name TableView
extends Control

const Style := preload("res://scripts/ui/Lounge.gd")
const TableArt := preload("res://scripts/ui/CinemaTable.gd")
const DockButton := preload("res://scripts/ui/TableButton.gd")

signal leave_completed
signal toast_requested(msg: String, is_error: bool)

var _hud_pad: MarginContainer
var _dock_pad: MarginContainer
var _stage_area: Control
var _dealer_tap_zone: Control
var _hurry_acted_deadline: int = 0
var _table_felt: TableArt
var _closeup := preload("res://scripts/ui/TableCloseup.gd").new()

var _street_label := Style.label("",13,Color("#d2d0bd"))
var _time_bar := ProgressBar.new()
var _time_fill := UiTheme.make_panel(Style.GOLD,Color.TRANSPARENT,3,0,0,0)
var _deadline := 0
var _duration := 0
var _last_second := -1
var _prompt := ""
var _bet_chips_layer: Control
var _seats_layer: Control
var _danger_vignette: _DangerVignette
var _seat_pods: Array[SeatPodView] = []
var _bet_stacks: Array[Control] = []

# Minimal top HUD + Live Status Pill
var _room_code_lbl: Label
var _blinds_lbl: Label
var _log_btn: Button
var _status_pill: PanelContainer
var _seconds := Style.label("",20)
var _status_lbl: Label

# Center felt widgets
var _center_root: Control
var _pot_center: CenterContainer
var _pot_pill: PanelContainer
var _pot_chips: ChipStackView
var _pot_lbl: Label
var _side_pots_row: GridContainer
var _board_row: HBoxContainer
var _board_slots: Array[PanelContainer] = []
var _board_cards: Array[PlayingCardView] = []
var _waiting_box: VBoxContainer
var _ready_dots: HBoxContainer
var _room_title := Style.label("",13,Style.GOLD)
var _manage := DockButton.new("管理机器人","sheet",14)
var _wait_host_lbl: Label

var _action_dock: ActionDockView
var _sheet: BottomSheet

var _next_hand_at_ms: int = 0
var _four_color: bool = false
var _geo: Dictionary = {}
var _safe_top: float = 12.0
var _safe_bottom: float = 14.0
var _safe_left: int = 12
var _safe_right: int = 12
var _status_wrap: CenterContainer
const Panels := preload("res://scripts/ui/TablePanels.gd")
var _panels: Panels
var _pot_title := Style.label("底池",16)
var _pool_summary := Style.label("",14,Style.GOLD)
var _waiting_count := Style.label("",16)
var _declined := -1
var _countdown_start := 0
var _watch_hint := Style.label("选择空位，下一手加入",14,Style.MUTED)
var _watch := Style.label("",14,Style.GOLD)


func bind_sheet(sheet: BottomSheet) -> void:
	_sheet = sheet
	_panels = Panels.new(self,sheet)


func apply_safe_insets(top_pad: int, bottom_pad: int, left_pad: int, right_pad: int) -> void:
	_safe_top = float(maxi(10, top_pad + 6))
	_safe_bottom = float(maxi(10, bottom_pad + 8))
	_safe_left = maxi(12, left_pad + 8)
	_safe_right = maxi(12, right_pad + 8)
	if _hud_pad:
		_hud_pad.add_theme_constant_override("margin_top", int(_safe_top))
		_hud_pad.add_theme_constant_override("margin_bottom", 0)
	if _dock_pad:
		_dock_pad.add_theme_constant_override("margin_top", 0)
		_dock_pad.add_theme_constant_override("margin_bottom", int(_safe_bottom))
	_update_chrome_padding()
	call_deferred("_relayout")


func _update_chrome_padding() -> void:
	var w := size.x if size.x > 60.0 else get_viewport_rect().size.x
	var min_side := maxi(_safe_left, _safe_right)
	var hud_side := UiTheme.centered_side_pad(w, min_side, 640.0)
	var dock_side := UiTheme.centered_side_pad(w, min_side, 540.0)
	if _hud_pad:
		_hud_pad.add_theme_constant_override("margin_left", maxi(_safe_left, hud_side))
		_hud_pad.add_theme_constant_override("margin_right", maxi(_safe_right, hud_side))
	if _dock_pad:
		_dock_pad.add_theme_constant_override("margin_left", maxi(_safe_left, dock_side))
		_dock_pad.add_theme_constant_override("margin_right", maxi(_safe_right, dock_side))


func on_entered_table() -> void:
	if not GameState.snapshot.is_empty():
		_on_snapshot_updated(GameState.snapshot)
	call_deferred("_relayout")


func _ready() -> void:
	if _sheet == null:
		var layer := CanvasLayer.new()
		layer.layer = 40
		add_child(layer)
		bind_sheet(BottomSheet.new())
		layer.add_child(_sheet)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	GameState.snapshot_updated.connect(_on_snapshot_updated)
	AppSettings.table_theme_changed.connect(_on_table_theme_changed)
	resized.connect(_relayout)
	_on_table_theme_changed(AppSettings.table_theme)
	if not GameState.snapshot.is_empty():
		_on_snapshot_updated(GameState.snapshot)


func _on_table_theme_changed(_tid: String) -> void:
	if _table_felt:
		_table_felt.apply_theme()


func _on_dealer_tapped(ev: InputEvent) -> void:
	if CinemaCast.target == self and CinemaCast.mode in ["film","action"]:
		if ev is InputEventMouseButton and ev.pressed: CinemaCast.cancel()
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
		Input.vibrate_handheld(16)
		AudioManager.play_sfx("click", -4.0, 1.15)
		if AppSettings.high_fx_quality and _table_felt.dealer.pools.has("wink"):
			_table_felt.dealer.perform("wink")
		else:
			AudioManager.play_voice(Characters.DEALER_ID,"wink",.85,false)


func get_seat_screen_pos(seat_idx: int) -> Vector2:
	if seat_idx >= 0 and seat_idx < _seat_pods.size():
		return _seat_pods[seat_idx].get_global_rect().position
	return _stage_area.get_global_rect().get_center() if _stage_area else Vector2(215, 460)


func get_bet_screen_pos(seat_idx: int) -> Vector2:
	if seat_idx >= 0 and seat_idx < _bet_stacks.size():
		var r := _bet_stacks[seat_idx].get_global_rect()
		return r.get_center()
	return get_pot_screen_pos()


func get_pot_screen_pos() -> Vector2:
	if _pot_center:
		return _pot_center.get_global_rect().get_center()
	return Vector2(215, 360)


func get_board_card_screen_pos(card_idx: int) -> Vector2:
	if card_idx >= 0 and card_idx < _board_slots.size():
		return _board_slots[card_idx].get_global_rect().get_center()
	return _center_root.get_global_rect().position if _center_root else Vector2(215, 430)


func get_dealer_hand_screen_pos() -> Vector2:
	var rect := _dealer_tap_zone.get_global_rect()
	return rect.position + rect.size * Vector2(.5,.92)


func _process(_delta: float) -> void:
	if not visible:
		return
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_update_clock(now_ms)
	# Last-5s danger red vignette when it's Hero's turn + dealer playful hurry gesture
	var danger := 0.0
	if GameState.is_my_turn() and GameState.snapshot.get("turnDeadline") != null:
		var deadline := int(GameState.snapshot["turnDeadline"])
		var rem_s := float(deadline - now_ms) / 1000.0
		if rem_s > 0.0 and rem_s <= 5.5:
			danger = clampf((5.5 - rem_s) / 5.5, 0.15, 1.0)
			if rem_s <= 5.0 and _hurry_acted_deadline != deadline:
				_hurry_acted_deadline = deadline
				AudioManager.play_voice(Characters.DEALER_ID, "hurry", 0.7, false)
	_danger_vignette.set_intensity(danger)


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("#060604")
	background.mouse_filter = MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(background)
	_stage_area = Control.new()
	_stage_area.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_stage_area)
	_table_felt = TableArt.new()
	_table_felt.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_stage_area.add_child(_table_felt)
	_stage_area.add_child(_closeup)

	# Interactive tap hotspot over the dealer portrait (kept strictly beneath top HUD & seats)
	_dealer_tap_zone = Control.new()
	_dealer_tap_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	_dealer_tap_zone.z_index = 5
	_dealer_tap_zone.gui_input.connect(_on_dealer_tapped)
	_stage_area.add_child(_dealer_tap_zone)

	_bet_chips_layer = Control.new()
	_bet_chips_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bet_chips_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_area.add_child(_bet_chips_layer)

	# Seats layer (strictly MOUSE_FILTER_IGNORE so center felt CTA is NEVER blocked!)
	_seats_layer = Control.new()
	_seats_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seats_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_area.add_child(_seats_layer)

	# Center board, pot & waiting CTA added AFTER seats_layer so waiting CTAs are 100% clickable!
	_build_table_center()

	# Prompt and seconds share a centered line below the board.
	_status_wrap = CenterContainer.new()
	_status_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_wrap.z_index = 28
	_stage_area.add_child(_status_wrap)

	_status_pill = PanelContainer.new()
	_status_pill.visible = false
	_status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_wrap.add_child(_status_pill)

	_status_pill.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	_status_lbl = Style.label("",18,Style.GOLD)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation",12)
	_status_pill.add_child(line)
	line.add_child(_status_lbl)
	line.add_child(_seconds)
	_time_bar.show_percentage = false
	_time_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_time_bar.max_value = 1.0
	_time_bar.step = .001
	_time_bar.add_theme_stylebox_override("background",UiTheme.make_panel(Color("#ffffff35"),Color.TRANSPARENT,3,0,0,0))
	_time_bar.add_theme_stylebox_override("fill",_time_fill)
	_stage_area.add_child(_time_bar)

	# 3. Danger vignette overlay (strictly MOUSE_FILTER_IGNORE)
	_danger_vignette = _DangerVignette.new()
	_danger_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_danger_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_danger_vignette.z_index = 35
	add_child(_danger_vignette)

	# 4. Minimal Floating Top HUD (left & right corners only — leaves top-center open for Chief Dealer!)
	_hud_pad = MarginContainer.new()
	_hud_pad.anchor_left = 0.0
	_hud_pad.anchor_right = 1.0
	_hud_pad.anchor_top = 0.0
	_hud_pad.anchor_bottom = 0.0
	_hud_pad.offset_top = 0.0
	_hud_pad.offset_bottom = 64.0
	_hud_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_pad.z_index = 40
	_hud_pad.add_theme_constant_override("margin_left", 12)
	_hud_pad.add_theme_constant_override("margin_right", 12)
	_hud_pad.add_theme_constant_override("margin_top", int(_safe_top))
	_hud_pad.add_theme_constant_override("margin_bottom", 0)
	add_child(_hud_pad)

	var hud := HBoxContainer.new()
	hud.add_theme_constant_override("separation", 6)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_pad.add_child(hud)

	var menu_btn := Style.button("","gear",_open_menu_sheet,16,Style.IVORY)
	menu_btn.accessibility_name = "牌桌菜单"
	hud.add_child(menu_btn)
	var room_btn := Style.button("","",Callable())
	room_btn.accessibility_name = "复制房间号"
	room_btn.custom_minimum_size.x = 68
	room_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		DisplayServer.clipboard_set(GameState.room_code)
		toast_requested.emit("房间号 %s 已复制" % GameState.room_code, false)
	)
	hud.add_child(room_btn)

	_room_code_lbl = Style.label("",14)
	_room_code_lbl.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	room_btn.add_child(_room_code_lbl)

	var hud_spacer := Control.new()
	hud_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hud_spacer)

	_blinds_lbl = Style.label("",14)
	hud.add_child(_blinds_lbl)
	_log_btn = Style.button("","log",_open_hand_log_sheet,16,Style.IVORY)
	_log_btn.accessibility_name = "回合日志"
	hud.add_child(_log_btn)

	_dock_pad = MarginContainer.new()
	_dock_pad.anchor_left = 0.0
	_dock_pad.anchor_right = 1.0
	_dock_pad.anchor_top = 1.0
	_dock_pad.anchor_bottom = 1.0
	_dock_pad.offset_top = -110.0
	_dock_pad.offset_bottom = 0.0
	_dock_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock_pad.z_index = 40
	_dock_pad.add_theme_constant_override("margin_left", 12)
	_dock_pad.add_theme_constant_override("margin_right", 12)
	_dock_pad.add_theme_constant_override("margin_top", 0)
	_dock_pad.add_theme_constant_override("margin_bottom", int(_safe_bottom))
	add_child(_dock_pad)

	_action_dock = ActionDockView.new()
	_action_dock.action_submitted.connect(_on_action_submitted)
	_dock_pad.add_child(_action_dock)


func _build_table_center() -> void:
	_center_root = Control.new()
	_center_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.z_index = 25
	_stage_area.add_child(_center_root)
	_street_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_root.add_child(_street_label)

	# Pot pill centered cleanly inside a 220px CenterContainer
	_pot_center = CenterContainer.new()
	_pot_center.custom_minimum_size = Vector2(220.0, 38.0)
	_pot_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.add_child(_pot_center)

	_pot_pill = PanelContainer.new()
	_pot_pill.visible = false
	_pot_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pot_pill.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	_pot_center.add_child(_pot_pill)

	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 6)
	ph.alignment = BoxContainer.ALIGNMENT_CENTER
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pot_pill.add_child(ph)

	_pot_chips = ChipStackView.new(0,20,22)
	ph.add_child(_pot_chips)
	ph.add_child(_pot_title)
	_pot_lbl = Style.label("",22)
	ph.add_child(_pot_lbl)

	# Side pots mini row
	_side_pots_row = GridContainer.new()
	_side_pots_row.columns = 2
	_side_pots_row.add_theme_constant_override("h_separation", 2)
	_side_pots_row.add_theme_constant_override("v_separation", 2)
	_side_pots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.add_child(_side_pots_row)

	# 5 dashed community card slots
	_board_row = HBoxContainer.new()
	_board_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_board_row.add_theme_constant_override("separation",4)
	_board_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.add_child(_board_row)

	for _i in range(5):
		var slot := _BoardSlotPanel.new()
		slot.custom_minimum_size = Vector2(40,62)
		slot.mouse_filter = MOUSE_FILTER_IGNORE
		slot.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
		_board_row.add_child(slot)
		_board_slots.append(slot)

		var card := PlayingCardView.new(Vector2(40,62))
		card.cinema = true
		card.visible = false
		slot.add_child(card)
		_board_cards.append(card)

	# Waiting state CTA stack (Host "发牌" + "添加机器人" + Ready dots)
	_waiting_box = VBoxContainer.new()
	_waiting_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_waiting_box.add_theme_constant_override("separation", 10)
	_waiting_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.add_child(_waiting_box)

	for l in [_room_title,Style.label("等待开局",23),_waiting_count]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_waiting_box.add_child(l)
	_ready_dots = HBoxContainer.new()
	_ready_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_ready_dots.add_theme_constant_override("separation", 6)
	_ready_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waiting_box.add_child(_ready_dots)

	var center := CenterContainer.new()
	_waiting_box.add_child(center)
	_manage.custom_minimum_size = Vector2(118,44)
	_manage.pressed.connect(_panels.bots)
	center.add_child(_manage)
	_wait_host_lbl = Style.label("等待房主开始发牌",14,Style.MUTED)
	_wait_host_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_box.add_child(_wait_host_lbl)
	_watch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_area.add_child(_watch)
	_watch_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_area.add_child(_watch_hint)
	_pool_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_root.add_child(_pool_summary)


func _on_snapshot_updated(snap: Dictionary) -> void:
	_panels.update(snap)
	var cfg: Dictionary = snap.get("config", {})
	var max_p := int(cfg.get("maxPlayers", 6))
	_ensure_seats(max_p)

	_room_code_lbl.text = "#" + str(snap.get("roomCode", ""))
	_blinds_lbl.text = "盲注 %d/%d%s" % [
		int(cfg.get("smallBlind",10)),int(cfg.get("bigBlind",20)),
		"  前注 %d" % int(cfg.ante) if int(cfg.get("ante",0)) > 0 else ""]

	var street := str(snap.get("street", "waiting"))
	var waiting := (street == "waiting")
	var is_sd := (street == "showdown")
	var bb := maxi(1, int(cfg.get("bigBlind", 20)))

	# Winner amounts & best-5 winning card IDs (focus on Hero's winning hand if Hero won, else Main Pot winners — keeps exact 5 cards lit!)
	var win_map: Dictionary = {}
	var best_ids: Array = []
	if is_sd:
		var res_arr: Variant = snap.get("showdownResults", null)
		if res_arr is Array:
			var my_id_now := GameState.my_player_id
			var hero_best: Array = []
			for pot_i in range((res_arr as Array).size()):
				var pot: Variant = res_arr[pot_i]
				if not (pot is Dictionary):
					continue
				for w in pot.get("winners", []):
					var pid := str(w.get("playerId", ""))
					win_map[pid] = int(win_map.get(pid, 0)) + int(w.get("amount", 0))
					var wh: Variant = w.get("hand", null)
					if wh is Dictionary:
						if pid == my_id_now and hero_best.is_empty():
							hero_best = wh.get("bestFiveIds", []).duplicate()
						if pot_i == 0:
							for cid in wh.get("bestFiveIds", []):
								if not best_ids.has(cid):
									best_ids.append(cid)
			if not hero_best.is_empty():
				best_ids = hero_best
	else:
		var my_ev: Variant = snap.get("myEvaluatedHand", null)
		if my_ev is Dictionary:
			best_ids = my_ev.get("bestFiveIds", [])

	# Pot & side pots
	var total_pot := int(snap.get("totalPot", 0))
	_pot_pill.visible = total_pot > 0 and not waiting
	if _pot_pill.visible:
		_pot_chips.set_stack(total_pot,bb,22)
		_pot_lbl.text = Style.amount(total_pot)

	for c in _side_pots_row.get_children():
		_side_pots_row.remove_child(c)
		c.queue_free()
	var pots: Array = snap.get("pots", [])
	var runout := _running_out(snap)
	var summary := (runout or is_sd) and pots.size() == 2
	_pool_summary.visible = summary
	var groups := PackedStringArray()
	for pot in pots:
		groups.append(str(pot.get("label","池"))+" "+Style.amount(int(pot.amount)))
	_pool_summary.text = "  ·  ".join(groups)
	_pool_summary.add_theme_font_size_override("font_size",12 if _pool_summary.text.length()>22 else 14)
	_pot_title.text = "总池" if runout or is_sd else "底池"
	_side_pots_row.visible = pots.size() > 1 and not waiting and not summary
	if _side_pots_row.visible:
		for i in range(pots.size()):
			var pp := PanelContainer.new()
			pp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pp.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#0a050bcc"), UiTheme.INK, 7, 1, 2, 1))
			var pl := Label.new()
			pl.text = "%s %s" % ["主" if i == 0 else "边%d" % i, UiTheme.format_short(int(pots[i].get("amount", 0)))]
			pl.add_theme_font_override("font", UiTheme.font_ui())
			pl.add_theme_font_size_override("font_size", 10)
			pl.add_theme_color_override("font_color", UiTheme.BONE)
			pp.custom_minimum_size.x = 53
			pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pp.add_child(pl)
			_side_pots_row.add_child(pp)

	# Board cards
	_board_row.visible = not waiting
	var comm: Array = snap.get("communityCards", [])
	for i in range(5):
		_board_slots[i].queue_redraw()
		if i < comm.size():
			var cid := str(comm[i].get("id", ""))
			var hi := is_sd and best_ids.has(cid)
			var dim := is_sd and not best_ids.is_empty() and not hi
			_board_cards[i].visible = true
			_board_cards[i].set_card(comm[i], hi, dim, true, _four_color)
		else:
			_board_cards[i].visible = false

	# Waiting UI
	var seats: Array = snap.get("seats", [])
	var ready_cnt := 0
	var has_empty := false
	for s in seats:
		if s is Dictionary:
			if int(s.get("chips", 0)) + int(s.get("pendingRebuy", 0)) > 0:
				ready_cnt += 1
		else:
			has_empty = true

	_waiting_box.visible = waiting
	if waiting:
		for d in _ready_dots.get_children():
			_ready_dots.remove_child(d)
			d.queue_free()
		for i in range(max_p):
			var dot := PanelContainer.new()
			dot.custom_minimum_size = Vector2(13, 7)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.add_theme_stylebox_override("panel", UiTheme.make_panel(UiTheme.GOLD if i < ready_cnt else Color("#ffffff20"), UiTheme.INK, 99, 1, 0, 0))
			_ready_dots.add_child(dot)
		var is_h := GameState.is_host()
		_room_title.text = ("练习桌" if snap.get("practice",true) else "真人桌")+"　#"+str(snap.roomCode)
		_waiting_count.text = "%d / %d 人已入座"%[seats.size()-seats.count(null),max_p]
		_manage.visible = is_h and seats.any(func(p): return p is Dictionary and p.get("isBot",false))
		_manage.get_parent().visible = _manage.visible
		_wait_host_lbl.visible = not is_h

	var next_at: Variant = snap.get("nextHandAt", null)
	var due := int(next_at) if (is_sd and next_at != null) else 0
	if due != _next_hand_at_ms:
		_countdown_start = int(Time.get_unix_time_from_system()*1000)
	_next_hand_at_ms = due
	if not is_sd:
		_declined = -1
	var watching := snap.get("mySeatIndex") == null
	_watch.visible = watching and not waiting
	_watch_hint.visible = _watch.visible and has_empty and not is_sd
	_watch.text = "观战中　·　%d / %d 人"%[seats.size()-seats.count(null),max_p]
	# Refresh live action prompts and showdown results.
	var my_turn_now := GameState.is_my_turn()
	_update_status_pill(snap, street, my_turn_now)

	_relayout()

	# Update each seat pod + inner bet chip stack
	var can_sit := snap.get("mySeatIndex", null) == null
	var host := GameState.is_host() and bool(snap.get("practice", true))
	var cx := 213.0
	for i in range(_seat_pods.size()):
		var sv: Variant = seats[i] if i < seats.size() else null
		var is_hero := snap.get("mySeatIndex") != null and int(snap["mySeatIndex"]) == i
		var w_amt := 0
		if sv is Dictionary:
			w_amt = int(win_map.get(str(sv.get("id", "")), 0))
		var sx := _seat_pods[i].position.x
		var side_hint := "center"
		if not is_hero:
			if sx < cx - 30.0:
				side_hint = "left"
			elif sx > cx + 30.0:
				side_hint = "right"
		_seat_pods[i].update_seat(sv,snap,is_hero,w_amt,best_ids,can_sit,host,_four_color,side_hint)
		var bet_box := _bet_stacks[i]
		var amount := int(sv.get("betThisStreet",0)) if sv is Dictionary else 0
		bet_box.visible = amount > 0 and not waiting and not is_sd
		if bet_box.visible:
			var cs: ChipStackView = bet_box.get_node("Chips")
			var lbl: Label = bet_box.get_node("Lbl")
			var caption: Label = bet_box.get_node("Chips/Action")
			var last: Variant = sv.get("lastAction")
			var kind := str(last.type) if last is Dictionary else ""
			caption.text = {"call":"跟注","raise":"加注至","bet":"下注","allin":"全下","sb":"小盲","bb":"大盲"}.get(kind,"投入")
			cs.set_stack(amount,bb,19)
			lbl.text = Style.amount(amount)
			lbl.add_theme_font_size_override("font_size",12 if amount>=10000 else 14)

	_action_dock.update_from_snapshot(snap)
	_context(snap,ready_cnt,has_empty,win_map)


func _ensure_seats(count: int) -> void:
	if _seat_pods.size() == count:
		return
	for p in _seat_pods:
		p.queue_free()
	for b in _bet_stacks:
		b.queue_free()
	_seat_pods.clear()
	_bet_stacks.clear()

	for i in range(count):
		var pod := SeatPodView.new(i)
		pod.sit_requested.connect(_panels.choose_seat)
		pod.add_bot_requested.connect(_on_add_bot_requested)
		pod.bot_clicked.connect(_panels.bot)
		pod.hero_chips_clicked.connect(_open_buy_chips_sheet)
		_seats_layer.add_child(pod)
		_seat_pods.append(pod)

		var bet_h := HBoxContainer.new()
		bet_h.add_theme_constant_override("separation", 3)
		bet_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bet_h.visible = false
		bet_h.alignment = BoxContainer.ALIGNMENT_CENTER
		bet_h.size = Vector2(76,22)
		var cs := ChipStackView.new(0,20,19)
		cs.name = "Chips"
		bet_h.add_child(cs)
		var lbl := Style.label("",14)
		lbl.name = "Lbl"
		bet_h.add_child(lbl)
		var caption := Style.label("",12,Style.GOLD)
		caption.name = "Action"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.size = Vector2(76,18)
		caption.position = Vector2(0,-18)
		bet_h.sort_children.connect(func(): caption.position.x = -cs.position.x)
		cs.add_child(caption)
		_bet_chips_layer.add_child(bet_h)
		_bet_stacks.append(bet_h)


## A 426-unit stage preserves the rail and card dimensions. Additional height
## goes into the gaps between seats, never into a third betting row.
func _relayout() -> void:
	if not _action_dock or size.x < 60 or size.y < 120:
		return
	_update_chrome_padding()
	var top := maxf(0,_safe_top-10)
	var height := size.y-top-_safe_bottom-106
	var space := size.x-2*maxi(0,maxi(_safe_left,_safe_right)-12)
	var k := minf(space/426.0,height/786.0)
	if k <= 0:
		return
	var h := height/k
	var extra := h-810
	var board_y := 439+extra*.53
	_geo = {"portrait": true, "cx":213.0, "rx":213.0}
	_stage_area.scale = Vector2.ONE*k
	_stage_area.position = Vector2((size.x-426*k)*.5,top)
	_stage_area.size = Vector2(426,h)
	_dock_pad.offset_top = -_safe_bottom-100
	_hud_pad.offset_bottom = _safe_top+44
	var hud_edge := maxi(2,roundi(_stage_area.position.x))
	_hud_pad.add_theme_constant_override("margin_left",hud_edge)
	_hud_pad.add_theme_constant_override("margin_right",hud_edge)
	_dealer_tap_zone.position = Vector2(149,29)
	_dealer_tap_zone.size = Vector2(128,119)
	_center_root.position = Vector2(213,board_y)
	_street_label.position = Vector2(-100,-112)
	_street_label.size = Vector2(200,24)
	_board_row.position = Vector2(-108,-31)
	_board_row.size = Vector2(216,62)
	_pot_center.position = Vector2(-110,-85)
	_side_pots_row.reset_size()
	_side_pots_row.position = Vector2(-_side_pots_row.size.x*.5,-121-_side_pots_row.size.y)
	_closeup.fit_above(board_y - 121 - (_side_pots_row.size.y if _side_pots_row.visible else 0.0))
	_waiting_box.custom_minimum_size = Vector2(200,140)
	_waiting_box.reset_size()
	_waiting_box.position = Vector2(-100,-88)
	_status_wrap.position = Vector2(0,535+extra*.69)
	_status_wrap.size = Vector2(426,28)
	_time_bar.position = Vector2(134,568+extra*.69)
	_time_bar.size = Vector2(158,6)
	_watch.position = Vector2(0,h-175)
	_watch.size = Vector2(426,22)
	_watch_hint.position = Vector2(0,h-52)
	_watch_hint.size = Vector2(426,22)
	_pool_summary.position = Vector2(-111,37)
	_pool_summary.size = Vector2(222,25)
	var n := _seat_pods.size()
	var seat_id: Variant = GameState.snapshot.get("mySeatIndex")
	var anchor := int(seat_id) if seat_id != null else 0
	var left_count := floori(n*.5)
	for seat in n:
		var vis := (seat-anchor+n)%n
		var point := Vector2(213,h-76)
		var bet := Vector2(339,h-114)
		if vis > 0:
			# Clockwise order from the lower left up to the dealer and down the right.
			var left := vis <= left_count
			var count := left_count if left else n-1-left_count
			var row := left_count-vis if left else vis-left_count-1
			var lane: int = row if count == 4 else [[0],[0,3],[0,1,3]][count-1][row]
			var y := 227+lane*112+extra*(.08+lane*.22)
			point = Vector2(59 if left else 367,y)
			var lane_y: float = [244+extra*.08,300+extra*.27,504+extra*.6,610+extra*.77][lane]
			bet = Vector2(132 if left else 294,lane_y)
		if vis==0 and seat_id==null:
			point.y = h-116
			bet = Vector2(316,h-110)
		_seat_pods[seat].beside_board = absf(point.y-board_y)<50
		_seat_pods[seat].position = point
		_seat_pods[seat].z_index = 20 if vis == 0 else 10
		_bet_stacks[seat].position = bet-Vector2(38,11)


# ---- Actions ----

func _on_start_game() -> void:
	AudioManager.play_sfx("click")
	var res := await NetworkClient.request("room:start", {})
	if not bool(res.get("ok", false)):
		toast_requested.emit(str(res.get("error", "无法开始")), true)


func _on_action_submitted(payload: Dictionary) -> void:
	_action_dock.set_busy(true)
	var res := await NetworkClient.request("game:action", payload)
	_action_dock.set_busy(false)
	if not bool(res.get("ok", false)):
		if GameState.is_my_turn():
			_action_dock.update_from_snapshot(GameState.snapshot)
		toast_requested.emit(str(res.get("error", "操作失败")), true)


func _on_show_cards() -> void:
	var res := await NetworkClient.request("room:showCards", {})
	if not bool(res.get("ok", false)):
		toast_requested.emit(str(res.get("error", "亮牌失败")), true)


func _on_sit_requested(seat_idx: int) -> void:
	var res := await NetworkClient.request("room:sit", {"seatIndex": seat_idx})
	if not bool(res.get("ok", false)):
		toast_requested.emit(str(res.get("error", "入座失败")), true)


func _on_add_bot_requested(seat_idx: int) -> void:
	var payload := {"level": "normal", "style": "random"}
	if seat_idx >= 0:
		payload["seatIndex"] = seat_idx
	var res := await NetworkClient.request("room:addBot", payload)
	if not bool(res.get("ok", false)):
		toast_requested.emit(str(res.get("error", "添加机器人失败")), true)


# ---- Shared Top-Layer BottomSheet Menu & Modals ----

func go_back() -> void:
	if _action_dock.close_slider():
		return
	if CinemaCast.mode in ["film","action"]:
		CinemaCast.cancel()
	elif not GameState.snapshot.is_empty():
		_open_menu_sheet()


func _open_menu_sheet() -> void:
	_panels.menu()


func _open_hand_log_sheet() -> void:
	_panels.logs()


func _open_buy_chips_sheet() -> void:
	_panels.buy()


func _do_buy_chips(amount: int) -> void:
	_sheet.close_sheet()
	var res := await NetworkClient.request("room:buyChips", {"amount": amount})
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("chip")
		var msg := "已申请补码" if int(GameState.get_my_seat().get("pendingRebuy",0))>0 else "已补充筹码"
		toast_requested.emit(msg+" "+Style.amount(amount), false)
	else:
		toast_requested.emit(str(res.get("error", "购买失败")), true)


func _do_switch_character(fid: int) -> void:
	_sheet.close_sheet()
	var res := await NetworkClient.request("room:setCharacter", {"characterId": fid})
	if bool(res.get("ok", false)):
		AppSettings.character_id = fid
		var saved := await NetworkClient.save_profile()
		if not saved.get("ok", false):
			toast_requested.emit("本局已切换，账号资料保存失败", true)
			return
		AudioManager.play_voice(fid, "select", 1.0, true)
		toast_requested.emit("已切换为 %s" % str(Characters.get_fighter(fid)["name"]), false)
	else:
		toast_requested.emit(str(res.get("error","角色切换失败")),true)


## Pulsing crimson edge warning during last 5s of Hero's turn
class _DangerVignette extends Control:
	var _intensity: float = 0.0
	var _t: float = 0.0

	func set_intensity(v: float) -> void:
		if absf(v - _intensity) > 0.01:
			_intensity = v
			visible = v > 0.01
			queue_redraw()

	func _process(delta: float) -> void:
		if _intensity > 0.01:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		if _intensity <= 0.01:
			return
		var pulse := 0.55 + 0.45 * sin(_t * 10.0)
		var a := _intensity * pulse * 0.42
		var col := Color(0.95, 0.08, 0.16, a)
		var b := 18.0
		draw_rect(Rect2(0, 0, size.x, b), col)
		draw_rect(Rect2(0, size.y - b, size.x, b), col)
		draw_rect(Rect2(0, b, b, size.y - b * 2.0), col)
		draw_rect(Rect2(size.x - b, b, b, size.y - b * 2.0), col)


func _tiebreaker_diff_tag(win_ev: Variant, lose_ev: Variant) -> String:
	if not (win_ev is Dictionary) or not (lose_ev is Dictionary):
		return ""
	var wd := str(win_ev.get("detailName", ""))
	var ld := str(lose_ev.get("detailName", ""))
	if wd.is_empty() or wd != ld:
		return ""
	var w_tb: Array = win_ev.get("tiebreakers", [])
	var l_tb: Array = lose_ev.get("tiebreakers", [])
	var n := mini(w_tb.size(), l_tb.size())
	for i in range(n):
		var wr := int(w_tb[i])
		var lr := int(l_tb[i])
		if wr != lr:
			var cat := int(win_ev.get("category", 0))
			var prefix := "大牌" if (cat == 5 or cat == 0) else "踢脚"
			return "%s%s胜%s" % [prefix, Characters.rank_label(wr), Characters.rank_label(lr)]
	return ""


static func _result_line(results: Array, me: Dictionary, mine: Variant, seats: Array) -> String:
	if results.is_empty() or results[0].winners.is_empty(): return "本手结算"
	var winners: Array = results[0].winners
	var first: Dictionary = winners[0]
	var won: bool = first.playerId==me.get("id")
	var who := "你" if won else str(first.get("playerName","赢家")).left(5)
	if not first.get("hand") is Dictionary:
		return who+"获胜 · 其余玩家弃牌"
	var detail := str(first.hand.get("detailName",first.hand.categoryName))
	if results.size()>1:
		return "主池 · "+("平分" if winners.size()>1 else who+"胜")+" · "+detail
	if winners.size()>1: return "平分底池 · "+detail
	# When we won, compare against the strongest publicly revealed opponent.
	var other = mine if me.get("status")!="folded" else null
	if won:
		other = null
		for seat in seats:
			if not seat is Dictionary or seat.id==first.playerId or seat.status=="folded": continue
			var hand = seat.get("evaluatedHand")
			if hand is Dictionary and (other==null or hand.score>other.score):
				other = hand
	if other is Dictionary:
		var category: String = first.hand.categoryName
		if other.categoryName!=category:
			return "%s胜 · %s 胜过 %s"%[who,category,other.categoryName]
		var ranks: Array = first.hand.get("tiebreakers",[])
		var lower: Array = other.get("tiebreakers",[])
		for i in mini(ranks.size(),lower.size()):
			if ranks[i]!=lower[i]:
				var kicker := i>=int({"一对":1,"两对":2,"三条":1,"四条":1}.get(category,6))
				var reason := "踢脚" if kicker else "比点数"
				return "%s胜 · %s%s %s > %s"%[who,category,reason,Characters.rank_label(int(ranks[i])),Characters.rank_label(int(lower[i]))]
	return who+"获胜 · "+detail


func _update_status_pill(snap: Dictionary, street: String, my_turn_now: bool) -> void:
	var waiting := street == "waiting"
	var st_cn := str({"preflop":"翻牌前","flop":"翻牌圈","turn":"转牌圈","river":"河牌圈","showdown":"摊牌结算"}.get(street,""))
	_street_label.text = "" if waiting else "第 %d 手　·　%s" % [int(snap.get("handNumber",0)),st_cn]
	_status_pill.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	_status_pill.visible = not waiting
	_time_bar.hide()
	_seconds.hide()
	_deadline = 0
	_duration = 0
	_prompt = ""
	if not _status_pill.visible:
		return
	if street == "showdown":
		var results = snap.get("showdownResults")
		_status_lbl.text = _result_line(results if results is Array else [],GameState.get_my_seat(),snap.get("myEvaluatedHand"),snap.seats)
		_status_lbl.add_theme_font_size_override("font_size",14 if _status_lbl.text.length()>16 else 17)
		_status_pill.add_theme_stylebox_override("panel",UiTheme.make_panel(Color("#10231ffa"),Style.GOLD,12,1,10,2))
		_deadline = _next_hand_at_ms
		_duration = maxi(1,_deadline-_countdown_start)
		_time_bar.visible = _deadline>0
		_update_clock(int(Time.get_unix_time_from_system()*1000))
		return
	if snap.get("presentingSeat") != null:
		var seat = snap.seats[int(snap.presentingSeat)]
		_status_lbl.text = ""
		if seat is Dictionary and seat.get("lastAction") is Dictionary:
			var move: String = {"fold":"弃牌","check":"过牌","call":"跟注","raise":"加注","allin":"全下"}.get(seat.lastAction.type,"")
			_status_lbl.text = str(seat.name).left(6)+" · "+move
		return
	if _running_out(snap):
		_status_lbl.add_theme_font_size_override("font_size",17)
		_status_lbl.text = {"preflop":"等待翻牌","flop":"等待转牌","turn":"等待河牌","river":"等待摊牌"}.get(street,"等待发牌")
		var active: Array = snap.seats.filter(func(p): return p is Dictionary and p.hasCards)
		if street=="flop" and active.all(func(p): return p.status=="allin"):
			_status_lbl.text = "%d 人全下 · 等待转牌"%active.size()
		return
	var actor: Variant = snap.get("actingSeat")
	if actor != null and int(actor) >= 0 and int(actor) < snap.seats.size() and snap.seats[int(actor)] is Dictionary:
		var player := str(snap.seats[int(actor)].name)
		_prompt = "轮到你" if my_turn_now else "等待%s行动" % player.left(6)
		_deadline = int(snap.turnDeadline) if snap.get("turnDeadline") != null else 0
		_duration = int(snap.turnDurationMs) if snap.get("turnDurationMs") != null else 0
		_time_bar.visible = _deadline > 0 and _duration > 0
	else:
		_prompt = "等待发牌"
	_status_lbl.add_theme_font_size_override("font_size",15 if _prompt.length()>6 else 18)
	_status_lbl.text = _prompt
	_update_clock(int(Time.get_unix_time_from_system()*1000))


func _update_clock(now: int) -> void:
	if not _time_bar.visible:
		return
	var remaining := maxi(0,_deadline-now)
	var seconds := ceili(remaining/1000.0)
	_time_bar.value = clampf(float(remaining)/_duration,0,1)
	_time_fill.bg_color = Color("#ff5746") if seconds<=5 and not _next_hand_at_ms else Color("#ffb44d")
	_seconds.show()
	_seconds.text = "%ds" % seconds
	if seconds != _last_second and seconds in range(1,6) and GameState.is_my_turn():
		AudioManager.play_sfx("click",-4.0,1.25)
	_last_second = seconds


class _BoardSlotPanel extends PanelContainer:
	func _draw() -> void:
		if get_child_count()>0 and get_child(0).visible:
			return
		var line := Color("#ffffff55")
		for side in [0.5,size.x-.5]:
			draw_dashed_line(Vector2(side,1),Vector2(side,size.y-1),line,1,3)
		for edge in [0.5,size.y-.5]:
			draw_dashed_line(Vector2(1,edge),Vector2(size.x-1,edge),line,1,3)


func _running_out(s: Dictionary) -> bool:
	return s.get("presentingSeat")==null and s.street in ["preflop","flop","turn","river"] and s.get("actingSeat")==null and s.seats.any(func(p): return p is Dictionary and p.status=="allin")


func _keep_private() -> void:
	_declined = int(GameState.snapshot.handNumber)
	_on_snapshot_updated(GameState.snapshot)


func _context(s: Dictionary, ready: int, empty: bool, wins: Dictionary) -> void:
	var me := GameState.get_my_seat()
	var practice := bool(s.get("practice",true))
	var dock := _action_dock
	var hand := int(s.handNumber)
	if s.street=="waiting" and GameState.is_host():
		dock.message("盲注 %d / %d　·　初始筹码 %s"%[int(s.config.smallBlind),int(s.config.bigBlind),Style.amount(int(s.config.initialChips))])
		if me.is_empty():
			dock.option("选择空位",_panels.choose_seat).disabled = not empty
		elif me.status=="busted":
			dock.option("补充筹码",_panels.buy)
		elif practice:
			dock.option("添加机器人",_on_add_bot_requested.bind(-1)).disabled = not empty
		else:
			dock.option("实时账单",_panels.ledger)
		dock.option("开始发牌",_on_start_game,"raise").disabled = ready<2
	elif s.street=="showdown" and _panels.history.has(hand):
		var paid := int(me.get("totalBetThisHand",0))
		var won := int(wins.get(GameState.my_player_id,0))
		if me.get("canShowCards",false) and _declined!=hand:
			dock.message("你可以选择是否公开手牌")
			dock.option("不亮牌",_keep_private)
			dock.option("亮出底牌",_on_show_cards,"call")
			return
		var text := "摊牌后按底池分别比较" if me.is_empty() else "赢得筹码 %s　·　本手净盈亏 %s"%[Style.amount(won),Panels.signed(won-paid)]
		if me.get("hasShownCards",false):
			var faces := PackedStringArray()
			if me.get("cards") is Array:
				for c in me.cards:
					faces.append(Characters.rank_label(int(c.rank))+Characters.suit_symbol(c.suit))
			text = " ".join(faces)+"  已向全桌展示"
		dock.message(text)
		dock.option("回合日志",_panels.logs)
		dock.option("查看结算",_panels.results.bind(hand),"call")
	elif me.is_empty():
		dock.message("选择空位入座" if s.street=="waiting" and empty else "本手已开始，入座后下一手参与" if empty else "座位已满　·　观战中")
		dock.option("回合日志",_panels.logs)
		dock.option("选择空位",_panels.choose_seat,"call").disabled = not empty
	elif me.status=="busted":
		dock.message("筹码不足，补充后可继续入局")
		dock.option("起身观战",_panels.stand)
		dock.option("补充筹码",_panels.buy,"call")
	elif me.status=="waiting_next_hand" and s.street!="waiting":
		dock.message("已入座　·　下一手自动入局")
		dock.option("起身观战",_panels.stand)
		dock.option("回合日志",_panels.logs,"call")
	elif _running_out(s) or me.status=="allin":
		var message := "已全下，等待其他玩家行动"
		if _running_out(s):
			message = "等待公共牌发完" if me.status!="allin" else "已全下，等待公共牌发完"
			if s.street=="turn" and s.pots.size()==2:
				message = "主池 %d 人　·　边池 %d 人"%[s.pots[0].eligiblePlayerIds.size(),s.pots[1].eligiblePlayerIds.size()]
		dock.message(message)
		dock.option("回合日志",_panels.logs)
		dock.option("底池明细",_panels.pools,"call")
	elif s.street=="waiting" or me.status=="folded":
		dock.message("等待房主开始发牌" if s.street=="waiting" else "已弃牌　·　等待本局结束")
		dock.option("回合日志",_panels.logs)
		dock.option("实时账单",_panels.ledger,"call")

func cast_portrait(seat: Dictionary) -> Control:
	var idx := int(seat.get("seatIndex",-1))
	if idx<0 or idx>=_seat_pods.size(): return null
	var pod := _seat_pods[idx]
	if pod._seat_data.get("id")!=seat.get("id"): return null
	return pod._portrait
