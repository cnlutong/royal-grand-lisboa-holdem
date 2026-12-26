class_name TableView
extends Control

const HUD_TOP_MARGIN := 10
const PRICE_Z := 28
const Style := preload("res://scripts/ui/Lounge.gd")
const TableArt := preload("res://scripts/ui/CinemaTable.gd")
const DockButton := preload("res://scripts/ui/TableButton.gd")

signal leave_completed(actor: int)
signal toast_requested(msg: String, is_error: bool)

var _hud_pad: MarginContainer
var _dock_pad: MarginContainer
var _stage_area: Control
var _dealer_tap_zone: Control
var _hurry_acted_deadline: int = 0
var _table_felt: TableArt
var _closeup := preload("res://scripts/ui/TableCloseup.gd").new()

var _time_bar := ProgressBar.new()
var _time_fill := UiTheme.make_panel(Style.GOLD,Color.TRANSPARENT,3,0,0,0)
var _deadline := 0
var _duration := 0
var _last_second := -1
var _prompt := ""
var _seats_layer: Control
var _seat_pods: Array[SeatPodView] = []

# Minimal top HUD + Live Status Pill
var _room_code_lbl: Label
var _blinds_lbl: Label
var _compact_blinds := Style.label("",12)
var _link_badge := Style.button("", "server", Callable(),13)
var _safe_top := 0
var _log_btn: Button
var _mic_btn: Button
var _status_pill: PanelContainer
var _seconds := Style.label("",20)
var _status_lbl: Label

# Center felt widgets
var _center_root: Control
var _pot_center: CenterContainer
var _pot_pill: PanelContainer
var _pot_button := Button.new()
var _pot_chips: ChipStackView
var _pot_lbl: Label
var _board_row: HBoxContainer
var _board_slots: Array[_BoardSlotPanel] = []
var _board_hand := ""
var _board_cards: Array[PlayingCardView] = []
var _waiting_box: VBoxContainer
var _ready_dots: HBoxContainer
var _ready_count := -1
var _waiting_frame := -1
var _waiting_session := -1
var _room_title := Style.label("",13,Style.GOLD)
var _manage := DockButton.new("管理机器人","sheet",14)
var _wait_host_lbl: Label

var _preview := ChipStackView.new()
var _preview_label := Style.label("",12,Style.GOLD)
var _preview_motion: Tween
var _action_dock: ActionDockView
var _sheet: BottomSheet
var _rebuy_pending := {}

var _next_hand_at_ms: int = 0
var _four_color: bool = false
var _geo: Dictionary = {}
var _layout_key := []
var _safe_bottom: float = 14.0
var _safe_left: int = 12
var _safe_right: int = 12
var _status_wrap: CenterContainer
const Panels := preload("res://scripts/ui/TablePanels.gd")
var _panels: Panels
var _pot_title := Style.label("底池",14)
var _focus := preload("res://scripts/ui/ShowdownFocus.gd").new()
var _restored_result := ""
var _static_net := Style.label("",18,Style.IVORY)
var _pool_summary := Style.label("",13,Style.GOLD)
var _waiting_count := Style.label("",15)
var _declined := -1
var _countdown_start := 0
var _watch_hint := Style.label("选择空位，下一手加入",13,Style.MUTED)
var _watch := Style.label("",13,Style.GOLD)


func bind_sheet(sheet: BottomSheet) -> void:
	_sheet = sheet
	_panels = Panels.new(self,sheet)


# The table fills the status bar area even on displays with a cutout.
func apply_safe_insets(_top_pad: int, bottom_pad: int, left_pad: int, right_pad: int) -> void:
	_layout_key.clear()
	_safe_top = _top_pad
	_safe_bottom = float(maxi(10, bottom_pad + 8))
	_safe_left = maxi(12, left_pad + 8)
	_safe_right = maxi(12, right_pad + 8)
	if _dock_pad:
		_dock_pad.add_theme_constant_override("margin_top", 0)
		_dock_pad.add_theme_constant_override("margin_bottom", int(_safe_bottom))
	_update_chrome_padding()
	call_deferred("_relayout")


func _update_chrome_padding(include_hud := true) -> void:
	var w := size.x if size.x > 60.0 else get_viewport_rect().size.x
	var min_side := maxi(_safe_left, _safe_right)
	var hud_side := UiTheme.centered_side_pad(w, min_side, 640.0)
	var dock_side := UiTheme.centered_side_pad(w, min_side, 540.0)
	if include_hud and _hud_pad:
		_hud_pad.add_theme_constant_override("margin_left", maxi(_safe_left, hud_side))
		_hud_pad.add_theme_constant_override("margin_right", maxi(_safe_right, hud_side))
	if _dock_pad:
		_dock_pad.add_theme_constant_override("margin_left", maxi(_safe_left, dock_side))
		_dock_pad.add_theme_constant_override("margin_right", maxi(_safe_right, dock_side))
		if _action_dock:
			_action_dock.available_width = floori(w) - maxi(_safe_left,dock_side) - maxi(_safe_right,dock_side)


func on_entered_table() -> void:
	# A live waiting snapshot can have built the whole hidden table in this
	# very frame. Pay the layout cost on show, but don't recreate its buttons.
	var already_applied: bool = _waiting_frame == Engine.get_process_frames() and _waiting_session == GameState.session_id \
		and not NetworkClient.room_recovering and GameState.snapshot.get("street") == "waiting"
	_waiting_frame = -1
	if not already_applied and not GameState.snapshot.is_empty():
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
	GameState.session_reset.connect(_action_dock.reset_intent)
	GameState.session_reset.connect(func():
		_dismiss_rebuy()
		_rebuy_pending = {})
	GameState.room_left.connect(_clear_table)
	_sheet.visibility_changed.connect(func():
		if _sheet.visible: _action_dock.cancel_gesture())
	_action_dock.pre_cancelled.connect(func(reason): toast_requested.emit(reason, false))
	NetworkClient.link_changed.connect(_refresh_link)
	AppSettings.table_theme_changed.connect(_on_table_theme_changed)
	resized.connect(_relayout)
	_on_table_theme_changed(AppSettings.table_theme)
	if not GameState.snapshot.is_empty():
		_on_snapshot_updated(GameState.snapshot)


func _refresh_link() -> void:
	_waiting_frame = -1
	var restoring := NetworkClient.room_recovering
	_link_badge.visible = restoring or NetworkClient.slow_network
	var message := "正在重连" if restoring else "网络较慢"
	if _link_badge.text != message:
		_link_badge.text = message
		_link_badge.accessibility_name = message
		Style.tint_button(_link_badge,Color("#ffac90") if restoring else Style.GOLD)
	if restoring:
		_dismiss_rebuy()
		_action_dock.suspend_actions()


func _clear_table() -> void:
	_waiting_frame = -1
	_board_hand = ""
	_link_badge.hide()
	_hurry_acted_deadline = 0
	_last_second = -1
	_declined = -1
	_panels.history.clear()
	_focus.clear()
	_restored_result = ""
	_static_net.hide()
	_action_dock.reset_intent()
	for slot in _board_slots:
		slot.clear_card()
	for pod in _seat_pods:
		pod.reset_motion()


func _on_table_theme_changed(_tid: String) -> void:
	_layout_key.clear()
	if _table_felt:
		_table_felt.apply_theme()


func _on_dealer_tapped(ev: InputEvent) -> void:
	if GameState.is_fast() or _action_dock._in_background or NetworkClient.room_recovering:
		return
	if CinemaCast.target == self and CinemaCast.mode in ["film","action"]:
		if ev is InputEventMouseButton and ev.pressed: CinemaCast.cancel()
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
		FxDirector.touch_haptic()
		AudioManager.play_sfx("click", -4.0, 1.15)
		if AppSettings.high_fx_quality and _table_felt.dealer.pools.has("wink"):
			_table_felt.dealer.perform("wink")
		else:
			AudioManager.play_voice(Characters.DEALER_ID,"wink",.85,false)


func _preview_wager(amount: int) -> void:
	if amount == _preview.amount: return
	if _preview_motion: _preview_motion.kill()
	_preview.scale = Vector2.ONE
	_preview.set_stack(amount,24)
	if amount <= 0: return
	_preview_label.text = "本次 " + Style.amount(amount)
	Style.fit_label(_preview_label,109,12)
	_preview_label.size = Vector2(114,23)
	_preview_label.position = Vector2((_preview.size.x-114)*.5,-21)
	if GameState.is_fast(): return
	_preview.pivot_offset = _preview.size*.5
	_preview.scale = Vector2(.95,.9)
	_preview_motion = _preview.create_tween()
	_preview_motion.tween_property(_preview,"scale",Vector2.ONE,.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func get_wager_origin(seat_idx: int) -> Vector2:
	if GameState.snapshot.get("mySeatIndex") == seat_idx:
		return _preview.get_global_rect().get_center()
	return get_seat_screen_pos(seat_idx)

func get_seat_screen_pos(seat_idx: int) -> Vector2:
	if seat_idx >= 0 and seat_idx < _seat_pods.size():
		return _seat_pods[seat_idx].get_global_rect().position
	return _stage_area.get_global_rect().get_center() if _stage_area else Vector2(215, 460)


func get_pot_screen_pos() -> Vector2:
	if _pot_center:
		return _pot_center.get_global_rect().get_center()
	return Vector2(215, 360)


# The payout has its own strip between the clock and the hero's hand.
# Both edges follow the same safe-area layout as the cards.
func payout_bounds() -> Rect2:
	var seat = GameState.snapshot.get("mySeatIndex")
	if seat == null or int(seat) < 0 or int(seat) >= _seat_pods.size():
		return Rect2()
	var board := _board_row.get_global_rect()
	var top := _time_bar.get_global_rect().end.y + 2.0
	var bottom := _seat_pods[int(seat)]._hand.get_global_rect().position.y - 2.0
	return Rect2(board.position.x, top, board.size.x, maxf(0, bottom - top))


func get_dealer_hand_screen_pos() -> Vector2:
	var rect := _dealer_tap_zone.get_global_rect()
	return rect.position + rect.size * Vector2(.5,.92)


func _process(_delta: float) -> void:
	if not visible:
		return
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_update_clock(now_ms)
	if GameState.is_fast() or _action_dock._in_background or NetworkClient.room_recovering or GameState.action_pending(): return
	if GameState.is_my_turn() and GameState.snapshot.get("turnDeadline") != null:
		var deadline := int(GameState.snapshot["turnDeadline"])
		var rem_s := float(deadline - now_ms) / 1000.0
		if rem_s>0 and rem_s<=5 and _hurry_acted_deadline!=deadline:
			_hurry_acted_deadline = deadline
			AudioManager.play_sfx("hurry")
			AudioManager.play_voice(Characters.DEALER_ID, "hurry", 0.7, false)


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
	_status_wrap.z_index = PRICE_Z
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
	_time_bar.z_index = _status_wrap.z_index
	_time_bar.show_percentage = false
	_time_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_time_bar.max_value = 1.0
	_time_bar.step = .001
	_time_bar.add_theme_stylebox_override("background",UiTheme.make_panel(Color("#ffffff35"),Color.TRANSPARENT,3,0,0,0))
	_time_bar.add_theme_stylebox_override("fill",_time_fill)
	_stage_area.add_child(_time_bar)
	_static_net.hide()
	_static_net.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_static_net.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_static_net.z_index = PRICE_Z
	add_child(_static_net)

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
	_hud_pad.add_theme_constant_override("margin_top", HUD_TOP_MARGIN)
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

	_room_code_lbl = Style.label("",13)
	_room_code_lbl.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for label in [_room_code_lbl,_compact_blinds]:
		label.add_theme_constant_override("outline_size",3)
		label.add_theme_color_override("font_outline_color",Color("#160a09c0"))
	room_btn.add_child(_room_code_lbl)

	var hud_spacer := Control.new()
	hud_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hud_spacer)

	_blinds_lbl = Style.label("",13)
	hud.add_child(_blinds_lbl)
	_compact_blinds.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_compact_blinds.z_index = 40
	_compact_blinds.hide()
	add_child(_compact_blinds)
	_link_badge.z_index = 40
	_link_badge.mouse_filter = MOUSE_FILTER_IGNORE
	_link_badge.focus_mode = FOCUS_NONE
	_link_badge.add_theme_constant_override("outline_size",3)
	_link_badge.add_theme_color_override("font_outline_color",Color("#160a09c0"))
	_link_badge.custom_minimum_size = Vector2(94,24)
	_link_badge.add_theme_constant_override("icon_max_width",16)
	_link_badge.add_theme_constant_override("h_separation",5)
	_link_badge.hide()
	add_child(_link_badge)
	_mic_btn = Style.button("","mic_hold",_open_voice_sheet,16,Style.IVORY)
	hud.add_child(_mic_btn)
	_log_btn = Style.button("","log",_open_hand_log_sheet,16,Style.IVORY)
	_log_btn.accessibility_name = "回合日志"
	hud.add_child(_log_btn)
	VoiceChat.changed.connect(_update_mic)
	VoiceChat.notice.connect(func(message):
		if is_visible_in_tree(): toast_requested.emit(message,false))
	_update_mic()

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

	_preview.bankroll = true
	_preview.set_stack(0,24)
	_preview.z_index = 25
	_stage_area.add_child(_preview)
	_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_label.mouse_filter = MOUSE_FILTER_IGNORE
	_preview.add_child(_preview_label)
	_action_dock = ActionDockView.new()
	_action_dock.preview_changed.connect(_preview_wager)
	_action_dock.action_submitted.connect(_on_action_submitted)
	_action_dock.logs_requested.connect(_open_hand_log_sheet)
	_action_dock.pools_requested.connect(func(): _panels.pools())
	_dock_pad.add_child(_action_dock)


func _build_table_center() -> void:
	_center_root = Control.new()
	_center_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.z_index = 25
	_stage_area.add_child(_center_root)

	# Keep the full tap target while drawing directly on the felt.
	_pot_center = CenterContainer.new()
	# Keep public numbers above passing cards and chips, just like the action
	# clock. The board remains underneath the flight layer.
	_pot_center.z_index = PRICE_Z - _center_root.z_index
	_pool_summary.z_index = _pot_center.z_index
	_pot_center.custom_minimum_size = Vector2(220.0, 38.0)
	_pot_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.add_child(_pot_center)

	_pot_pill = PanelContainer.new()
	_pot_pill.visible = false
	_pot_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pot_pill.custom_minimum_size = Vector2(196,42)
	_pot_pill.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	_pot_center.add_child(_pot_pill)

	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 4)
	ph.alignment = BoxContainer.ALIGNMENT_CENTER
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pot_pill.add_child(ph)

	_pot_chips = ChipStackView.new(0,16)
	# Keep the stacks centered even when the amount changes before
	# the surrounding HBox has a reason to run another layout pass.
	_pot_chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pot_chips.bankroll = true
	_pot_chips.stack_spacing = -4.0
	_pot_chips.set_stack(0,16)
	ph.add_child(_pot_chips)
	ph.add_child(_pot_title)
	_pot_lbl = Style.label("",20,Style.GOLD)
	ph.add_child(_pot_lbl)

	# Equal side widths keep the title and amount centered over the board.
	var arrow := Style.label("›",18,Style.GOLD)
	arrow.custom_minimum_size.x = _pot_chips.custom_minimum_size.x
	ph.add_child(arrow)
	for label in [_pot_title,_pot_lbl]:
		label.add_theme_color_override("font_shadow_color",Color("#000000aa"))
		label.add_theme_constant_override("shadow_offset_y",1)
	_pot_button.flat = true
	for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
		_pot_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	_pot_button.accessibility_name = "查看底池明细"
	_pot_button.focus_mode = FOCUS_NONE
	_pot_button.pressed.connect(func():
		if GameState.snapshot.get("street")=="showdown" and _panels.history.has(_panels.hand):
			_panels.results(_panels.hand)
		else:
			_panels.pools())
	_pot_pill.add_child(_pot_button)

	# 5 dashed community card slots
	_board_row = HBoxContainer.new()
	_board_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_board_row.add_theme_constant_override("separation",4)
	_board_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.add_child(_board_row)

	for _i in range(5):
		var slot := _BoardSlotPanel.new()
		slot.custom_minimum_size = PlayingCardView.BOARD_SIZE
		slot.mouse_filter = MOUSE_FILTER_IGNORE
		_board_row.add_child(slot)
		_board_slots.append(slot)

		slot.card.hide()
		slot.add_child(slot.card)
		_board_cards.append(slot.card)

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
	_wait_host_lbl = Style.label("等待房主开始发牌",13,Style.MUTED)
	_wait_host_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_box.add_child(_wait_host_lbl)
	_watch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_area.add_child(_watch)
	_watch_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_area.add_child(_watch_hint)
	_pool_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_root.add_child(_pool_summary)


func _on_snapshot_updated(snap: Dictionary) -> void:
	_observe_rebuy()
	_panels.update(snap)
	var cfg: Dictionary = snap.get("config", {})
	var max_p := int(cfg.get("maxPlayers", 6))
	_ensure_seats(max_p)

	_room_code_lbl.text = "#" + str(snap.get("roomCode", "")) + ("\n极速" if GameState.is_fast() else "")
	_room_code_lbl.add_theme_color_override("font_color", Style.GOLD if GameState.is_fast() else Style.IVORY)
	_room_code_lbl.get_parent().accessibility_name = "复制房间号 " + _room_code_lbl.text
	_blinds_lbl.text = "盲注 %d/%d%s" % [
		int(cfg.get("smallBlind",10)),int(cfg.get("bigBlind",20)),
		"  前注 %d" % int(cfg.ante) if int(cfg.get("ante",0)) > 0 else ""]

	var street := str(snap.get("street", "waiting"))
	var waiting := (street == "waiting")
	var is_sd := (street == "showdown")

	# Payouts belong to every winner. A glow belongs to one winner in one pot.
	_focus.select(snap)
	var win_map := {}
	if is_sd and snap.get("showdownResults") is Array:
		for pot in snap.showdownResults:
			for winner in pot.get("winners", []):
				var pid := str(winner.get("playerId",""))
				win_map[pid] = int(win_map.get(pid,0)) + int(winner.get("amount",0))

	# Pot & side pots
	var total_pot := int(snap.get("totalPot", 0))
	_pot_pill.visible = total_pot > 0 and not waiting
	# Server totalPot already includes current-street bets and all side pots.
	var pots: Array = snap.get("pots", [])
	var highest := int(snap.get("currentHighestBet",0))
	var summary := "主池 + %d 个边池" % (pots.size()-1) if pots.size()>1 else ""
	if street=="turn" and pots.size()==2 and _running_out(snap):
		summary = "主池 %d 人　·　边池 %d 人"%[pots[0].get("eligiblePlayerIds",[]).size(),pots[1].get("eligiblePlayerIds",[]).size()]
	if not _focus.entry.is_empty():
		summary = _focus.caption()
	elif not is_sd and highest > 0:
		if summary: summary += " · "
		summary += "最高注 "+Style.amount(highest)
	_pool_summary.visible = _pot_pill.visible and not summary.is_empty()
	_pool_summary.text = summary
	_pool_summary.accessibility_name = _focus.description() if not _focus.entry.is_empty() else summary
	Style.fit_label(_pool_summary,218,13)
	_pot_title.text = "总池" if pots.size()>1 else "底池"
	if _pot_pill.visible:
		_pot_chips.set_stack(total_pot,16)
		_pot_lbl.text = Style.amount(total_pot)
		Style.fit_label(_pot_lbl,82,20)
		_pot_button.tooltip_text = "查看结算" if is_sd else "查看底池明细"

	var seats: Array = snap.get("seats", [])

	# Waiting UI
	var ready_cnt := 0
	var has_empty := false
	for s in seats:
		if s is Dictionary:
			if s.get("connected",true) and (s.get("isBot",false) or int(s.get("chips", 0)) + int(s.get("pendingRebuy", 0)) > 0):
				ready_cnt += 1
		else:
			has_empty = true

	_waiting_box.visible = waiting
	if waiting:
		if _ready_count != ready_cnt or _ready_dots.get_child_count() != max_p:
			_ready_count = ready_cnt
			while _ready_dots.get_child_count() > max_p:
				var previous := _ready_dots.get_child(-1)
				_ready_dots.remove_child(previous)
				previous.queue_free()
			for i in max_p:
				if i >= _ready_dots.get_child_count():
					var dot := PanelContainer.new()
					dot.custom_minimum_size = Vector2(13, 7)
					dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
					_ready_dots.add_child(dot)
				_ready_dots.get_child(i).add_theme_stylebox_override("panel", UiTheme.make_panel(UiTheme.GOLD if i < ready_cnt else Color("#ffffff20"), UiTheme.INK, 99, 1, 0, 0))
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
	if not waiting:
		var width := 212.0
		if _seconds.visible: width -= 12 + _seconds.get_combined_minimum_size().x
		var font := UiTheme.font_ui()
		var px := 18 if my_turn_now else 16
		if _focus.matches(snap) and font.get_string_size(_status_lbl.text,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x > width:
			_status_lbl.text = _focus.headline(true)
		var measured := font.get_multiline_string_size(_status_lbl.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
		while measured > width and px > 10:
			px -= 1
			measured = font.get_multiline_string_size(_status_lbl.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
		if _status_lbl.get_theme_font_size("font_size") != px:
			_status_lbl.add_theme_font_size_override("font_size",px)
		_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_status_lbl.custom_minimum_size.x = minf(width,ceilf(measured))

	_relayout(true)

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
		var selected: bool = sv is Dictionary and sv.get("id") == _focus.player
		_seat_pods[i].update_seat(sv,snap,is_hero,w_amt,_focus.best if selected else [],can_sit,host,_four_color,side_hint)

	# Delay the whole set until the focused face replaces its portrait.
	var pending := _seat_pods.any(func(p): return p._pending_face.is_valid() and p._seat_data.get("id")==_focus.player)
	_update_board(snap, street, seats, [] if pending else _focus.best)
	# Keep personal net separate from gross payouts. Reduced, fast and
	# restored hands have no animated amount in this strip.
	# A second snapshot (e.g. revealed cards) does not replay the result.
	if not is_sd or _restored_result != _board_hand:
		_restored_result = ""
	if is_sd and GameState.restoring_snapshot:
		_restored_result = _board_hand
	var me := GameState.get_my_seat()
	_static_net.visible = is_sd and not me.is_empty() and _panels.history.has(int(snap.handNumber)) \
		and (not GameState.table_motion_enabled() or not _restored_result.is_empty())
	if _static_net.visible:
		var net := int(win_map.get(str(me.id),0))-int(me.get("totalBetThisHand",0))
		_static_net.text = "本手净盈亏 "+Panels.signed(net)
		_static_net.add_theme_color_override("font_color",Style.GOLD if net>0 else Style.IVORY)
		_layout_net()
	_refresh_link()
	if not NetworkClient.room_recovering:
		_action_dock.update_from_snapshot(snap)
		_context(snap,ready_cnt,has_empty,win_map)
	_waiting_frame = -1
	if waiting and not visible and is_same(snap,GameState.snapshot) and not GameState.restoring_snapshot and not NetworkClient.room_recovering:
		_waiting_frame = Engine.get_process_frames()
		_waiting_session = GameState.session_id


func _on_face_swapped(player_id: String) -> void:
	var s := GameState.snapshot
	if _focus.matches(s) and _focus.player == player_id:
		_update_board(s, s.street, s.seats, _focus.best)


func _cycle_winner() -> void:
	var s := GameState.snapshot
	if not _focus.matches(s) or _focus.count <= 1: return
	_focus.select(s, _focus.pool, true)
	_on_snapshot_updated(s)


func _update_board(snap: Dictionary, street: String, seats: Array, best_ids: Array) -> void:
	var waiting := street == "waiting"
	var is_sd := street == "showdown"
	_board_row.visible = not waiting
	var hand := str([snap.get("roomCode"),snap.get("handNumber")])
	var new_hand := hand != _board_hand
	_board_hand = "" if waiting else hand
	var comm: Array = snap.get("communityCards", [])
	var delay := 0.0
	if new_hand and street == "preflop":
		var players := seats.filter(func(p): return p is Dictionary and (p.get("hasCards",false) or p.get("cards") != null))
		delay = TableMotion.hole_cards_duration(players.size()*2)
	for i in range(5):
		var slot := _board_slots[i]
		var covered := street == "preflop" and i < 3
		if new_hand or waiting or (not covered and i >= comm.size()):
			slot.clear_card()
		if waiting: continue
		if GameState.is_fast():
			if slot.motion and slot.motion.is_running(): slot.clear_card()
			if covered:
				slot.dealt = true
				slot.card.show()
				slot.card.set_card(null)
			elif i < comm.size():
				var hi := is_sd and best_ids.has(comm[i].get("id",""))
				slot.show_face(comm[i], hi, is_sd and not best_ids.is_empty() and not hi, _four_color)
			continue
		if covered:
			if not slot.dealt:
				slot.deal(self, delay)
		elif i < comm.size():
			var hi := is_sd and best_ids.has(comm[i].get("id",""))
			var dim := is_sd and not best_ids.is_empty() and not hi
			if is_sd or (new_hand and street != "flop") or slot.card.face_up:
				slot.show_face(comm[i], hi, dim, _four_color)
			else:
				if not slot.dealt: slot.deal(self, 0.0)
				slot.reveal(comm[i], _four_color, .085*i if i < 3 else 0.0)


func _ensure_seats(count: int) -> void:
	if _seat_pods.size() == count:
		return
	_layout_key.clear()
	for p in _seat_pods:
		p.queue_free()
	_seat_pods.clear()

	for i in range(count):
		var pod := SeatPodView.new(i)
		pod.sit_requested.connect(_panels.choose_seat)
		pod.face_swapped.connect(_on_face_swapped)
		pod.add_bot_requested.connect(_on_add_bot_requested)
		pod.player_clicked.connect(Panels.player.bind(_sheet))
		pod.bot_clicked.connect(_panels.bot)
		pod.hero_chips_clicked.connect(_open_buy_chips_sheet)
		_seats_layer.add_child(pod)
		_seat_pods.append(pod)


## Only snapshots can reuse geometry. Resize and entry always lay out the
## visible controls again, including after a hidden waiting snapshot.
func _relayout(reuse_geometry := false) -> void:
	if not _action_dock or size.x < 60 or size.y < 120:
		return
	var n := _seat_pods.size()
	var seat_id: Variant = GameState.snapshot.get("mySeatIndex")
	var key := [size, _safe_top, _safe_bottom, _safe_left, _safe_right, n, seat_id]
	var unchanged := reuse_geometry and key == _layout_key
	if not unchanged:
		_update_chrome_padding(false)
	var height := size.y-_safe_bottom-106
	var space := size.x-2*maxi(0,maxi(_safe_left,_safe_right)-12)
	var k := minf(space/426.0,height/786.0)
	if k <= 0:
		return
	var h := height/k
	var extra := h-810
	if unchanged:
		_layout_text(extra)
		return
	_layout_key = key
	var board_y := 439+extra*.53
	_geo = {"portrait": true, "cx":213.0, "rx":213.0}
	_stage_area.scale = Vector2.ONE*k
	_stage_area.position = Vector2((size.x-426*k)*.5,0)
	_stage_area.size = Vector2(426,h)
	_preview.position = Vector2(298,h-113)
	_dock_pad.offset_top = -_safe_bottom-100
	var hud_edge := maxi(roundi(_stage_area.position.x),maxi(_safe_left,_safe_right)-8)
	var rail_width := size.x - 2*float(hud_edge)
	var hud_y := maxi(_safe_top,HUD_TOP_MARGIN) if rail_width < 400 else HUD_TOP_MARGIN
	_hud_pad.add_theme_constant_override("margin_top",hud_y)
	_hud_pad.offset_bottom = hud_y+44
	_hud_pad.add_theme_constant_override("margin_left",hud_edge)
	_hud_pad.add_theme_constant_override("margin_right",hud_edge)
	# Keep the middle of the top rail clear for the camera cutout.
	var compact := _safe_top > HUD_TOP_MARGIN or rail_width < 400
	_blinds_lbl.visible = not compact
	_compact_blinds.visible = compact
	_compact_blinds.position = Vector2(size.x-hud_edge-140,hud_y+44)
	_link_badge.position = Vector2(hud_edge+5,hud_y+44)
	_dealer_tap_zone.position = Vector2(149,29)
	_dealer_tap_zone.size = Vector2(128,119)
	_center_root.position = Vector2(213,board_y)
	_board_row.position = Vector2(-108,-31)
	_board_row.size = Vector2(216,62)
	_pot_center.position = Vector2(-110,-86)
	_closeup.fit_above(board_y - 121)
	_waiting_box.custom_minimum_size = Vector2(200,140)
	_waiting_box.position = Vector2(-100,-88)
	_time_bar.position = Vector2(134,568+extra*.69)
	_time_bar.size = Vector2(158,6)
	_watch.position = Vector2(0,h-51)
	_watch_hint.position = Vector2(0,h-28)
	_pool_summary.position = Vector2(-111,-121)
	_layout_text(extra)
	var anchor := int(seat_id) if seat_id != null else 0
	var left_count := floori(n*.5)
	for seat in n:
		var vis := (seat-anchor+n)%n
		var point := Vector2(213,h-76)
		if vis > 0:
			# Clockwise order from the lower left up to the dealer and down the right.
			var left := vis <= left_count
			var count := left_count if left else n-1-left_count
			var row := left_count-vis if left else vis-left_count-1
			# The upper leather rail stays fixed as the felt stretches.
			var start := maxf(181.0, (hud_y+72.0)/k+29.0)
			var y := lerpf(start,557.0+extra*.56,float(row)/maxi(1,count-1))
			point = Vector2(54 if left else 372,y)
		if vis==0 and seat_id==null:
			point = Vector2(188,h-104)
		_seat_pods[seat].position = point
		_seat_pods[seat].z_index = 20 if vis == 0 else 10
	if _static_net.visible: _layout_net()


func _layout_net() -> void:
	var area := get_global_transform().affine_inverse() * payout_bounds()
	if not area.has_area():
		_static_net.hide()
		return
	Style.fit_label(_static_net,area.size.x,18)
	_static_net.position = area.position
	_static_net.size = area.size


# Captions and minimum sizes can change independently of the table geometry.
func _layout_text(extra: float) -> void:
	_compact_blinds.text = _blinds_lbl.text
	Style.fit_label(_compact_blinds,132,12)
	_compact_blinds.size = Vector2(132,24)
	_waiting_box.reset_size()
	_status_wrap.position = Vector2(0,529+extra*.69 - (26 if "\n" in _status_lbl.text else 0))
	_status_wrap.size = Vector2(426,28)
	_watch.size = Vector2(426,22)
	_watch_hint.size = Vector2(426,22)
	_pool_summary.size = Vector2(222,25)


# ---- Actions ----

func _on_start_game() -> void:
	AudioManager.play_sfx("click")
	var res := await NetworkClient.request("room:start", {})
	if not bool(res.get("ok", false)):
		toast_requested.emit(str(res.get("error", "无法开始")), true)


func _on_action_submitted(payload: Dictionary) -> void:
	# A reply may arrive after another snapshot, a newer action or re-entry.
	# Never attach a newer turnId to an old press or unlock its successor.
	if not payload.has("turnId") or payload.turnId != GameState.snapshot.get("turnId"):
		return
	if NetworkClient.room_recovering or not GameState.action_pending():
		return
	var ticket := _action_dock.submission_id
	var res := await NetworkClient.request("game:action", payload)
	if ticket != _action_dock.submission_id or not GameState.action_pending():
		return
	if res.get("ok", false):
		return # Stay disabled until the server advances the turn.
	if res.has("reqId") or res.get("error") == "发送消息失败":
		GameState.submitted_turn = ""
		_action_dock.update_from_snapshot(GameState.snapshot)
	else:
		_action_dock.suspend_actions()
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
	_panels.add_bot(seat_idx)


# ---- Shared Top-Layer BottomSheet Menu & Modals ----

func go_back() -> void:
	if _action_dock.close_slider():
		return
	if CinemaCast.mode in ["film","action"]:
		CinemaCast.cancel()
	elif not GameState.snapshot.is_empty():
		_open_menu_sheet()


func _update_mic() -> void:
	_mic_btn.icon = Style.icon("mic" if VoiceChat.transmitting else "mic_hold")
	_mic_btn.modulate = Color("#61edac") if VoiceChat.transmitting else Color.WHITE
	_mic_btn.accessibility_name = "麦克风，自由麦" if VoiceChat.hands_free else "麦克风，按住自己的头像说话"


func _open_voice_sheet() -> void:
	var body := _sheet.open_sheet("麦克风",130)
	var hint := VoiceChat.status()
	Style.options(body,"",["按键说话","自由麦"],int(VoiceChat.hands_free),func(index):
		_sheet.close_sheet()
		VoiceChat.set_free(index == 1))
	if hint.is_empty():
		hint = "按住自己的头像说话，松开闭麦。自由麦会持续收音。"
	var label := Style.label(hint,15,Style.MUTED)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)


func _open_menu_sheet() -> void:
	_panels.menu()


func _open_hand_log_sheet() -> void:
	_panels.logs()


func _open_buy_chips_sheet() -> void:
	_panels.buy()


func _dismiss_rebuy() -> void:
	if _panels and _panels.current == "buy" and _sheet.visible:
		_sheet.close_sheet(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_layout_key.clear()
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_dismiss_rebuy()


func can_rebuy() -> bool:
	return is_visible_in_tree() and not _action_dock._in_background and not GameState.restoring_snapshot \
		and NetworkClient.is_ws_connected() and not NetworkClient.room_recovering \
		and not (_sheet.visible and _sheet.closing) and _rebuy_pending.is_empty()


func _rebuy_owner() -> Array:
	return [NetworkClient.connection_id(),GameState.room_code,GameState.my_player_id]


func _observe_rebuy() -> void:
	if _rebuy_pending.is_empty(): return
	if _rebuy_pending.owner != _rebuy_owner():
		_rebuy_pending = {}
		return
	# Both immediate and next-hand credits increase totalBuyIn. The state and
	# ACK can arrive in either order. Never infer payment from a stack change.
	var me := GameState.get_my_seat()
	if not _rebuy_pending.accepted or int(me.get("totalBuyIn",0)) < _rebuy_pending.target:
		return
	var amount: int = _rebuy_pending.amount
	_rebuy_pending = {}
	if not _action_dock._in_background:
		AudioManager.play_sfx("chip")
		var msg := "已申请补码" if int(me.get("pendingRebuy",0))>0 else "已补充筹码"
		toast_requested.emit(msg+" "+Style.amount(amount), false)


func _do_buy_chips(amount: int, quote: Array, confirm: Button) -> void:
	if not can_rebuy() or _panels.current != "buy" or not confirm.is_visible_in_tree() or confirm.disabled:
		return
	if quote != _panels.rebuy_quote():
		_dismiss_rebuy()
		toast_requested.emit("座位或筹码已变化，请重新确认",false)
		return
	# Consume the button before starting the drawer animation or yielding.
	confirm.disabled = true
	var ticket := {"owner":_rebuy_owner(),"amount":amount,"accepted":false,
		"target":int(GameState.get_my_seat().totalBuyIn)+amount}
	_rebuy_pending = ticket
	_sheet.close_sheet()
	var res := await NetworkClient.request("room:buyChips", {"amount": amount})
	if not is_same(ticket,_rebuy_pending) or ticket.owner != _rebuy_owner():
		return
	if res.get("ok",false):
		ticket.accepted = true
		_observe_rebuy()
	elif res.has("reqId") or res.get("error")=="发送消息失败":
		_rebuy_pending = {}
		toast_requested.emit(str(res.get("error","补码失败")),true)
	# Ambiguous transport errors stay locked until session recovery.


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
		if _focus.matches(snap):
			_status_lbl.text = _focus.headline()
		else:
			_status_lbl.text = _result_line(results if results is Array else [],GameState.get_my_seat(),snap.get("myEvaluatedHand"),snap.seats)
		_deadline = _next_hand_at_ms
		_duration = maxi(1,_deadline-_countdown_start)
		_time_bar.visible = _deadline>0
		_update_clock(int(Time.get_unix_time_from_system()*1000))
		return
	if snap.get("presentingSeat") != null:
		var seat = snap.seats[int(snap.presentingSeat)]
		var caption := ""
		if seat is Dictionary and seat.get("lastAction") is Dictionary:
			var move: String = {"fold":"弃牌","check":"过牌","call":"跟注","bet":"下注","raise":"加注至","allin":"全下"}.get(seat.lastAction.get("displayType", seat.lastAction.type),"")
			caption = str(seat.name).left(6)+" · "+move
			if seat.lastAction.get("amount",0)>0:
				caption += " "+Style.amount(int(seat.lastAction.amount))
		_status_lbl.text = caption
		return
	if _running_out(snap):
		_status_lbl.text = {"preflop":"等待翻牌","flop":"等待转牌","turn":"等待河牌","river":"等待摊牌"}.get(street,"等待发牌")
		var active: Array = snap.seats.filter(func(p): return p is Dictionary and p.hasCards)
		if street=="flop" and active.all(func(p): return p.status=="allin"):
			_status_lbl.text = "%d 人全下 · 等待转牌"%active.size()
		return
	var actor: Variant = snap.get("actingSeat")
	if actor != null and int(actor) >= 0 and int(actor) < snap.seats.size() and snap.seats[int(actor)] is Dictionary:
		var player := str(snap.seats[int(actor)].name)
		_prompt = "轮到你" if my_turn_now else "等待%s行动" % player.left(6)
		if my_turn_now:
			var me := GameState.get_my_seat()
			var price := maxi(0,int(snap.get("currentHighestBet",0))-int(me.get("betThisStreet",0)))
			var stack := int(me.get("chips",0))
			if price > 0:
				_prompt += (" · 跟 " if price < stack else " · 全押 ") + Style.amount(mini(price,stack))
		_deadline = int(snap.turnDeadline) if snap.get("turnDeadline") != null else 0
		_duration = int(snap.turnDurationMs) if snap.get("turnDurationMs") != null else 0
		_time_bar.visible = _deadline > 0 and _duration > 0
	else:
		_prompt = "等待发牌"
	_status_lbl.text = _prompt
	_update_clock(int(Time.get_unix_time_from_system()*1000))


func _update_clock(now: int) -> void:
	if not _time_bar.visible:
		return
	var remaining := maxi(0,_deadline-now)
	var seconds := ceili(remaining/1000.0)
	_time_bar.value = clampf(float(remaining)/_duration,0,1)
	var urgent := seconds<=5 and GameState.is_my_turn()
	# Keep the fill smooth without invalidating the label theme every frame.
	var fill := Color("#ff8366") if urgent else Style.GOLD
	if _time_fill.bg_color != fill or not _seconds.has_theme_color_override("font_color"):
		_time_fill.bg_color = fill
		_seconds.add_theme_color_override("font_color",fill if urgent else Style.IVORY)
	_seconds.show()
	if seconds != _last_second or _seconds.text.is_empty():
		_seconds.text = "%ds" % seconds
	if seconds != _last_second and seconds in range(1,6) and GameState.is_my_turn() \
			and not GameState.is_fast() and not GameState.action_pending() \
			and not _action_dock._in_background and not NetworkClient.room_recovering:
		AudioManager.play_sfx("click",-4.0,1.25)
	_last_second = seconds


# A plain Control keeps container layout from resetting the moving card's transform.
class _BoardSlotPanel extends Control:
	var card := PlayingCardView.new(PlayingCardView.BOARD_SIZE)
	var dealt := false
	var motion: Tween
	var pending := false
	var flying := false
	var origin := Vector2.ZERO
	var lift := 0.0
	var shadow := UiTheme.make_panel(Color("#00000044"), Color.TRANSPARENT, 4, 0, 0, 0)

	func clear_card() -> void:
		if not dealt: return
		if motion: motion.kill()
		dealt = false
		pending = false
		flying = false
		_set_lift(0.0)
		card.rotation = 0.0
		card.hide()
		card.position = Vector2.ZERO
		card.set_card(null)
		queue_redraw()

	func deal(table: TableView, delay: float) -> void:
		dealt = true
		motion = create_tween()
		# Stagger the flop, then hold all three backs until the last one lands.
		const STAGGER := .09
		var order := get_index() if get_index() < 3 else 0
		var remaining := 2 - order if get_index() < 3 else 0
		motion.tween_interval(delay + STAGGER * order)
		motion.tween_callback(func():
			origin = get_global_transform().affine_inverse() * table.get_dealer_hand_screen_pos() - card.pivot_offset
			flying = true
			card.show()
		)
		motion.tween_method(_fly, 0.0, 1.0, .30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		motion.tween_interval(.14 + STAGGER * remaining)

	func _fly(progress: float) -> void:
		var side := signf(-origin.x)
		card.position = origin * (1.0 - progress)
		card.position.x += side * 9.0 * sin(PI * progress)
		card.rotation = side * .17 * (1.0 - progress)
		card.scale = Vector2.ONE * lerpf(.58, 1.0, progress)
		if progress >= 1.0:
			card.position = Vector2.ZERO
			flying = false
			queue_redraw()

	func _set_lift(amount: float) -> void:
		lift = amount
		card.position.y = -4.0 * lift
		card.scale = Vector2(lerpf(1.0, .035, lift), 1.0 + .045 * lift)
		card.self_modulate = Color.WHITE.darkened(.18 * lift)
		queue_redraw()

	func reveal(data: Dictionary, four: bool, delay: float) -> void:
		if pending: return
		pending = true
		# A replay or a burst after reconnect can arrive during the deal.
		# Godot cannot append to a started Tween. Clearing this slot kills
		# the flight, so its completion cannot flip a card in a later hand.
		if motion and motion.is_running() and motion.get_total_elapsed_time() > 0.0:
			motion.finished.connect(_after_deal.bind(data, four, delay), CONNECT_ONE_SHOT)
			return
		if not motion or not motion.is_running(): motion = create_tween()
		_flip(data, four, delay)

	func _after_deal(data: Dictionary, four: bool, delay: float) -> void:
		if not pending or not dealt: return
		motion = create_tween()
		_flip(data, four, delay)

	func _flip(data: Dictionary, four: bool, delay: float) -> void:
		motion.tween_method(_set_lift,0.0,1.0,.15).set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		motion.tween_callback(card.set_card.bind(data,false,false,false,four))
		motion.tween_method(_set_lift,1.0,0.0,.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		motion.tween_callback(func(): pending = false)

	func show_face(data: Dictionary, hi: bool, dim: bool, four: bool) -> void:
		if not card.face_up:
			clear_card()
			dealt = true
			card.show()
			queue_redraw()
		card.set_card(data,hi,dim,false,four)


	func _draw() -> void:
		if lift > 0.0:
			var width := size.x * (1.0 - .78 * lift)
			draw_style_box(shadow, Rect2((size.x-width)*.5, 2.0 + lift*3.0, width, size.y))
		if card.visible and not flying:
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
		var won := int(wins.get(str(me.get("id","")),0))
		if me.get("canShowCards",false) and _declined!=hand:
			dock.message("你可以选择是否公开手牌")
			dock.option("不亮牌",_keep_private)
			dock.option("亮出底牌",_on_show_cards,"call")
			return
		var text := ""
		if me.get("hasShownCards",false):
			var faces := PackedStringArray()
			if me.get("cards") is Array:
				for c in me.cards:
					faces.append(Characters.rank_label(int(c.rank))+Characters.suit_symbol(c.suit))
			text = " ".join(faces)+"  已向全桌展示"
		dock.message(text)
		dock.option("回合日志",_panels.logs)
		if _focus.count > 1:
			var swap := dock.option("换赢家",_cycle_winner,"gold")
			swap.accessibility_name = "切换平分赢家，当前"+_focus.description()
		var details := dock.option("查看结算",_panels.results.bind(hand),"call")
		if not me.is_empty():
			details.accessibility_name = "查看结算，赢得筹码 %s，本手净盈亏 %s"%[Style.amount(won),Panels.signed(won-paid)]
	elif me.is_empty():
		var hint := "选择空位入座" if empty else "座位已满　·　观战中"
		dock.message(hint if s.street=="waiting" else "")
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
		dock.message("",true)
	elif s.street=="waiting" or me.status=="folded":
		dock.message()
		dock.option("回合日志",_panels.logs)
		dock.option("实时账单",_panels.ledger,"call")

func cast_portrait(seat: Dictionary) -> Control:
	var idx := int(seat.get("seatIndex",-1))
	if idx<0 or idx>=_seat_pods.size(): return null
	var pod := _seat_pods[idx]
	if pod._seat_data.get("id")!=seat.get("id"): return null
	return pod._portrait
