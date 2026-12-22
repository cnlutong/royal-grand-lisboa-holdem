class_name TableView
extends Control

## Edge-to-edge Portrait-First Macau Poker Table (430x932 responsive mobile grid):
## - Bulletproof hit-testing: all layout layers are MOUSE_FILTER_IGNORE; waiting CTA above seats;
##   shared global BottomSheet on CanvasLayer(40) so seats NEVER overlap menus/modals!
## - 3D Chief Dealer Lisa standing behind top gilded rail + Macau crimson velvet oval table
## - Staggered card-deal flight animation from Dealer to every seated player
## - Pulsing crimson last-5s turn danger vignette + live ChipStack pot & per-seat bet chips

signal leave_completed
signal toast_requested(msg: String, is_error: bool)

var _hud_pad: MarginContainer
var _dock_pad: MarginContainer
var _stage_area: Control
var _dealer_vpc: Control
var _dealer_vp: SubViewport
var _dealer_rig: HeroRig3D
var _dealer_rim: OmniLight3D
var _dealer_tap_zone: Control
var _dealer_tap_cursor: int = 0
var _hurry_acted_deadline: int = 0
var _ambient_bg: _TableAmbientBg
var _table_felt: _CasinoTableCanvas
var _bet_chips_layer: Control
var _seats_layer: Control
var _fx_cards_layer: Control
var _danger_vignette: _DangerVignette
var _seat_pods: Array[SeatPodView] = []
var _bet_stacks: Array[Control] = []

# Minimal top HUD + Live Status Pill
var _room_code_lbl: Label
var _blinds_lbl: Label
var _log_btn: Button
var _status_pill: PanelContainer
var _status_lbl: Label

# Center felt widgets
var _center_root: Control
var _pot_center: CenterContainer
var _pot_pill: PanelContainer
var _pot_chips: ChipStackView
var _pot_lbl: Label
var _side_pots_row: HBoxContainer
var _board_row: HBoxContainer
var _board_slots: Array[PanelContainer] = []
var _board_cards: Array[PlayingCardView] = []
var _waiting_box: VBoxContainer
var _ready_dots: HBoxContainer
var _start_btn: SkewButton
var _add_bot_cta: Button
var _wait_host_lbl: Label
var _next_hand_pill: PanelContainer
var _next_hand_lbl: Label

var _action_dock: ActionDockView
var _sheet: BottomSheet
var _card_back_tex: Texture2D

var _next_hand_at_ms: int = 0
var _four_color: bool = false
var _geo: Dictionary = {}
var _safe_top: float = 12.0
var _safe_bottom: float = 14.0
var _safe_left: int = 12
var _safe_right: int = 12
var _status_wrap: CenterContainer
var _showdown_wrap: HBoxContainer
var _showdown_panel: PanelContainer
var _showdown_hdr_lbl: Label
var _showdown_cd_pill: PanelContainer
var _showdown_cd_lbl: Label
var _showdown_board_box: PanelContainer
var _showdown_board_cards: HBoxContainer
var _showdown_rows: VBoxContainer
var _showdown_tween: Tween
var _last_showdown_sig: String = ""
var _showdown_base_y: float = 0.0
var _showdown_is_revealed: bool = false


func bind_sheet(sheet: BottomSheet) -> void:
	_sheet = sheet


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
	if _dealer_rig:
		_dealer_rig.set_gaze_target(0.0, 1.5)
		act_dealer("wink", 1.5)
	call_deferred("_relayout")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_back_tex = load("res://assets/textures/card_back.png") as Texture2D
	_build_ui()
	GameState.snapshot_updated.connect(_on_snapshot_updated)
	GameState.hand_started.connect(_on_hand_started_fx)
	GameState.street_changed.connect(func(st: String, _c: Array):
		if st == "river":
			act_dealer("reveal", 1.5, 1)
		elif st in ["flop", "turn"]:
			act_dealer("reveal", 1.25, 0)
	)
	GameState.player_acted.connect(_on_dealer_react_player_action)
	GameState.allin_triggered.connect(func(_s: Dictionary, _a: int): act_dealer("gasp", 1.55))
	GameState.my_turn_started.connect(func(_snap: Dictionary):
		if _dealer_rig:
			_dealer_rig.set_gaze_target(0.0, 2.0)
		act_dealer("beckon", 1.45)
	)
	# Showdown dealer animation is choreographed strictly in Stage 1 of FxDirector._on_showdown
	AppSettings.table_theme_changed.connect(_on_table_theme_changed)
	resized.connect(_relayout)
	_on_table_theme_changed(AppSettings.table_theme)
	if not GameState.snapshot.is_empty():
		_on_snapshot_updated(GameState.snapshot)


func _on_table_theme_changed(_tid: String) -> void:
	var t := TableThemes.get_current()
	if _ambient_bg:
		_ambient_bg.queue_redraw()
	if _table_felt:
		_table_felt.queue_redraw()
	if _dealer_rim:
		_dealer_rim.light_color = t["dealer_rim"]


func act_dealer(action_name: String, duration: float = 1.2, variant: int = -1) -> void:
	if _dealer_rig:
		if variant >= 0:
			_dealer_rig.play_dealer_action(action_name, duration, variant)
		else:
			_dealer_rig.play_action(action_name, duration)


func _on_hand_started_fx(_hand_num: int) -> void:
	if _dealer_rig:
		_dealer_rig.set_gaze_target(0.0, 3.0)
	act_dealer("deal", 1.55)


func _on_dealer_react_player_action(seat_view: Dictionary, action_type: String, amount: int) -> void:
	if str(GameState.snapshot.get("street", "")) == "showdown":
		return
	var s_idx := int(seat_view.get("seatIndex", -1))
	if s_idx >= 0:
		_look_dealer_at_seat(s_idx)
	match action_type:
		"fold":
			act_dealer("pity", 1.25)
		"check", "call":
			act_dealer("nod", 1.0)
		"bet", "raise":
			var snap := GameState.snapshot
			var pot := int(snap.get("totalPot", 0))
			var bb := maxi(1, int(snap.get("config", {}).get("bigBlind", 20)))
			var big := amount >= int(float(maxi(pot, bb * 4)) * 0.72)
			act_dealer("excited" if big else "nod", 1.45 if big else 1.05)


func look_dealer_at_seat(seat_idx: int) -> void:
	_look_dealer_at_seat(seat_idx)


func _look_dealer_at_seat(seat_idx: int) -> void:
	if _dealer_rig == null or seat_idx < 0 or seat_idx >= _seat_pods.size():
		return
	var cx: float = float(_geo.get("cx", 215.0))
	var rx: float = maxf(60.0, float(_geo.get("rx", 160.0)))
	var sx := _seat_pods[seat_idx].position.x
	var norm_x := clampf((sx - cx) / rx, -1.0, 1.0)
	# Screen-right (+x) corresponds to dealer turning slightly toward her left (+yaw)
	_dealer_rig.set_gaze_target(norm_x * 14.0, 2.5)


func _update_dealer_gaze(snap: Dictionary) -> void:
	if _dealer_rig == null:
		return
	var street := str(snap.get("street", "waiting"))
	if street == "waiting":
		_dealer_rig.set_gaze_target(0.0, 1.0)
		return
	if street == "showdown":
		var res_arr: Variant = snap.get("showdownResults", null)
		if res_arr is Array and not (res_arr as Array).is_empty():
			var ws: Array = res_arr[0].get("winners", [])
			if not ws.is_empty():
				_look_dealer_at_seat(int(ws[0].get("seatIndex", 0)))
				return
		_dealer_rig.set_gaze_target(0.0, 1.5)
		return
	var acting: Variant = snap.get("actingSeat", null)
	if acting != null:
		_look_dealer_at_seat(int(acting))
	else:
		_dealer_rig.set_gaze_target(0.0, 3.0)


func _on_dealer_tapped(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
		Input.vibrate_handheld(16)
		AudioManager.play_sfx("click", -4.0, 1.15)
		const TAP_ACTS := ["wink", "kiss", "celebrate", "shuffle"]
		const TAP_VOICES := ["wink", "wink", "welcome", "deal"]
		var idx := _dealer_tap_cursor % TAP_ACTS.size()
		_dealer_tap_cursor += 1
		if _dealer_rig:
			_dealer_rig.set_gaze_target(0.0, 0.5)
		act_dealer(TAP_ACTS[idx], 1.65)
		AudioManager.play_voice(Characters.DEALER_ID, TAP_VOICES[idx], 0.85, false)


func get_seat_screen_pos(seat_idx: int) -> Vector2:
	if seat_idx >= 0 and seat_idx < _seat_pods.size():
		return _seat_pods[seat_idx].get_global_rect().position
	return _stage_area.get_global_rect().get_center() if _stage_area else Vector2(215, 460)


func get_bet_screen_pos(seat_idx: int) -> Vector2:
	if seat_idx >= 0 and seat_idx < _bet_stacks.size():
		var r := _bet_stacks[seat_idx].get_global_rect()
		return r.position + Vector2(24.0, 12.0)
	return get_pot_screen_pos()


func get_pot_screen_pos() -> Vector2:
	if _center_root:
		var c := _center_root.get_global_rect().position
		return c + Vector2(0.0, -76.0)
	return Vector2(215, 360)


func get_board_card_screen_pos(card_idx: int) -> Vector2:
	if card_idx >= 0 and card_idx < _board_slots.size():
		return _board_slots[card_idx].get_global_rect().get_center()
	return _center_root.get_global_rect().position if _center_root else Vector2(215, 430)


func get_dealer_hand_screen_pos() -> Vector2:
	if _dealer_vpc:
		var r := _dealer_vpc.get_global_rect()
		return Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.72)
	return Vector2(215, 160)


func _process(_delta: float) -> void:
	if not visible:
		return
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_next_hand_pill.visible = false
	if _next_hand_at_ms > 0:
		var remain := maxi(0, int(ceil(float(_next_hand_at_ms - now_ms) / 1000.0)))
		if _showdown_cd_lbl and _showdown_panel and _showdown_panel.visible:
			_showdown_cd_lbl.text = "%ds" % remain if remain > 0 else "下一手"
		if _status_pill and _status_pill.visible:
			if remain > 0:
				_status_lbl.text = "✦ 摊牌结算 · %ds 后发下一手" % remain
			else:
				_status_lbl.text = "✦ 摊牌结算 · 筹码派奖中"

	# Last-5s danger red vignette when it's Hero's turn + dealer playful hurry gesture
	var danger := 0.0
	if GameState.is_my_turn() and GameState.snapshot.get("turnDeadline") != null:
		var deadline := int(GameState.snapshot["turnDeadline"])
		var rem_s := float(deadline - now_ms) / 1000.0
		if rem_s > 0.0 and rem_s <= 5.5:
			danger = clampf((5.5 - rem_s) / 5.5, 0.15, 1.0)
			if rem_s <= 5.0 and _hurry_acted_deadline != deadline:
				_hurry_acted_deadline = deadline
				if _dealer_rig:
					_dealer_rig.set_gaze_target(0.0, 1.0)
				act_dealer("hurry", 1.55)
				AudioManager.play_voice(Characters.DEALER_ID, "hurry", 0.7, false)
	_danger_vignette.set_intensity(danger)


func _build_ui() -> void:
	# 1. Clean, calm atmospheric Macau salon backdrop (theme-driven, zero distracting clutter!)
	_ambient_bg = _TableAmbientBg.new()
	_ambient_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ambient_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ambient_bg)

	# 2. Full-bleed Edge-to-Edge Table Stage (NO separate reserved bottom dock strip!)
	_stage_area = Control.new()
	_stage_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage_area.clip_contents = false
	_stage_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage_area)

	# 3D Chief Dealer Lisa centered behind top rail (bounded HiDPI + auto-pause when hidden)
	var d_bundle := HeroRig3D.create_hidpi_viewport(_stage_area, false, Viewport.MSAA_2X)
	_dealer_vpc = d_bundle["display"] as Control
	_dealer_vp = d_bundle["viewport"] as SubViewport

	var d_stage := HeroRig3D.setup_cinematic_stage(
		_dealer_vp,
		TableThemes.get_current()["dealer_rim"],
		Vector3(0.0, 1.50, 2.78),
		Vector3(0.0, 1.43, 0.0),
		26.5
	)
	_dealer_rim = d_stage["rim"] as OmniLight3D
	_dealer_rig = HeroRig3D.new()
	_dealer_rig.dealer_table_mode = true
	_dealer_rig.enable_auto_fidget = true
	_dealer_vp.add_child(_dealer_rig)
	_dealer_rig.load_hero(Characters.DEALER_ID)

	# Interactive tap hotspot over the dealer portrait (kept strictly beneath top HUD & seats)
	_dealer_tap_zone = Control.new()
	_dealer_tap_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	_dealer_tap_zone.z_index = 5
	_dealer_tap_zone.gui_input.connect(_on_dealer_tapped)
	_stage_area.add_child(_dealer_tap_zone)

	# Flat, distortion-free spacious rounded-stadium poker table drawn cleanly over dealer's waist
	_table_felt = _CasinoTableCanvas.new()
	_table_felt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table_felt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_area.add_child(_table_felt)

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

	# Flying dealt cards FX layer (strictly MOUSE_FILTER_IGNORE)
	_fx_cards_layer = Control.new()
	_fx_cards_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx_cards_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_cards_layer.z_index = 30
	_stage_area.add_child(_fx_cards_layer)

	# Floating live street/turn status banner positioned dynamically above pot in open felt
	_status_wrap = CenterContainer.new()
	_status_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_wrap.z_index = 28
	_stage_area.add_child(_status_wrap)

	_status_pill = PanelContainer.new()
	_status_pill.visible = false
	_status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_wrap.add_child(_status_pill)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_pill.add_child(_status_lbl)

	# Showdown Hand-Comparison Broadcast Card (elevated upper-center stage — large cards & clear hand types)
	_showdown_wrap = HBoxContainer.new()
	_showdown_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	_showdown_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_showdown_wrap.z_index = 32
	_stage_area.add_child(_showdown_wrap)

	_showdown_panel = PanelContainer.new()
	_showdown_panel.visible = false
	_showdown_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_showdown_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_showdown_wrap.add_child(_showdown_panel)

	var sd_col := VBoxContainer.new()
	sd_col.add_theme_constant_override("separation", 8)
	sd_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_showdown_panel.add_child(sd_col)

	var sd_hdr := HBoxContainer.new()
	sd_hdr.add_theme_constant_override("separation", 10)
	sd_hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	sd_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sd_col.add_child(sd_hdr)

	_showdown_hdr_lbl = Label.new()
	_showdown_hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_showdown_hdr_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_showdown_hdr_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_showdown_hdr_lbl.add_theme_font_size_override("font_size", 16)
	_showdown_hdr_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sd_hdr.add_child(_showdown_hdr_lbl)

	_showdown_cd_pill = PanelContainer.new()
	_showdown_cd_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_showdown_cd_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#0c0512cc"), Color("#e8b84a66"), 99, 1, 9, 2))
	sd_hdr.add_child(_showdown_cd_pill)

	_showdown_cd_lbl = Label.new()
	_showdown_cd_lbl.add_theme_font_override("font", UiTheme.font_num())
	_showdown_cd_lbl.add_theme_font_size_override("font_size", 13)
	_showdown_cd_lbl.add_theme_color_override("font_color", UiTheme.GOLD_HI)
	_showdown_cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_showdown_cd_pill.add_child(_showdown_cd_lbl)

	# Integrated Community Cards strip so players compare board + every contender's hand in one glance
	_showdown_board_box = PanelContainer.new()
	_showdown_board_box.visible = false
	_showdown_board_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_showdown_board_box.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#0c0610c8"), Color("#e8b84a44"), 10, 1, 10, 7))
	sd_col.add_child(_showdown_board_box)

	var sd_board_h := HBoxContainer.new()
	sd_board_h.alignment = BoxContainer.ALIGNMENT_CENTER
	sd_board_h.add_theme_constant_override("separation", 8)
	sd_board_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_showdown_board_box.add_child(sd_board_h)

	var sd_board_tag := Label.new()
	sd_board_tag.text = "公共牌"
	sd_board_tag.add_theme_font_override("font", UiTheme.font_ui())
	sd_board_tag.add_theme_font_size_override("font_size", 12)
	sd_board_tag.add_theme_color_override("font_color", UiTheme.GOLD)
	sd_board_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sd_board_h.add_child(sd_board_tag)

	_showdown_board_cards = HBoxContainer.new()
	_showdown_board_cards.add_theme_constant_override("separation", 5)
	_showdown_board_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sd_board_h.add_child(_showdown_board_cards)

	_showdown_rows = VBoxContainer.new()
	_showdown_rows.add_theme_constant_override("separation", 6)
	_showdown_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sd_col.add_child(_showdown_rows)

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

	var menu_btn := Button.new()
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.text = "☰"
	menu_btn.custom_minimum_size = Vector2(40, 38)
	UiTheme.style_button(menu_btn, Color("#0c0614c8"), Color("#e8b84a55"), UiTheme.GOLD_HI, 11, 17)
	menu_btn.pressed.connect(_open_menu_sheet)
	hud.add_child(menu_btn)

	var room_btn := Button.new()
	room_btn.focus_mode = Control.FOCUS_NONE
	room_btn.custom_minimum_size = Vector2(92, 38)
	room_btn.add_theme_stylebox_override("normal", UiTheme.make_hud_chip())
	room_btn.add_theme_stylebox_override("hover", UiTheme.make_hud_chip())
	room_btn.add_theme_stylebox_override("pressed", UiTheme.make_hud_chip())
	room_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		DisplayServer.clipboard_set(GameState.room_code)
		toast_requested.emit("房间号 %s 已复制" % GameState.room_code, false)
	)
	hud.add_child(room_btn)

	_room_code_lbl = Label.new()
	_room_code_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_room_code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_room_code_lbl.add_theme_font_override("font", UiTheme.font_num())
	_room_code_lbl.add_theme_font_size_override("font_size", 14)
	_room_code_lbl.add_theme_color_override("font_color", UiTheme.GOLD)
	_room_code_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_btn.add_child(_room_code_lbl)

	var hud_spacer := Control.new()
	hud_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hud_spacer)

	var blinds_chip := PanelContainer.new()
	blinds_chip.custom_minimum_size = Vector2(0, 38)
	blinds_chip.add_theme_stylebox_override("panel", UiTheme.make_hud_chip())
	blinds_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(blinds_chip)

	_blinds_lbl = Label.new()
	_blinds_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_blinds_lbl.add_theme_font_override("font", UiTheme.font_num())
	_blinds_lbl.add_theme_font_size_override("font_size", 13)
	_blinds_lbl.add_theme_color_override("font_color", UiTheme.BONE)
	_blinds_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blinds_chip.add_child(_blinds_lbl)

	_log_btn = Button.new()
	_log_btn.focus_mode = Control.FOCUS_NONE
	_log_btn.text = "日志"
	_log_btn.custom_minimum_size = Vector2(52, 38)
	UiTheme.style_button(_log_btn, Color("#0c0614c8"), Color("#e8b84a66"), UiTheme.GOLD_HI, 11, 13)
	_log_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		_open_hand_log_sheet()
	)
	hud.add_child(_log_btn)

	# 5. Floating Transparent Bottom Action Controls (floats directly over lower table curve — ZERO reserved black bar!)
	_dock_pad = MarginContainer.new()
	_dock_pad.anchor_left = 0.0
	_dock_pad.anchor_right = 1.0
	_dock_pad.anchor_top = 1.0
	_dock_pad.anchor_bottom = 1.0
	_dock_pad.offset_top = -172.0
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
	_action_dock.show_cards_requested.connect(_on_show_cards)
	_action_dock.buy_chips_requested.connect(_open_buy_chips_sheet)
	_dock_pad.add_child(_action_dock)


func _build_table_center() -> void:
	_center_root = Control.new()
	_center_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.z_index = 25
	_stage_area.add_child(_center_root)

	# Pot pill centered cleanly inside a 220px CenterContainer
	_pot_center = CenterContainer.new()
	_pot_center.custom_minimum_size = Vector2(220.0, 38.0)
	_pot_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.add_child(_pot_center)

	_pot_pill = PanelContainer.new()
	_pot_pill.visible = false
	_pot_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := UiTheme.make_panel(Color("#0c050dd6"), Color("#e8b84a88"), 999, 1, 14, 4)
	psb.shadow_offset = Vector2(0, 3)
	_pot_pill.add_theme_stylebox_override("panel", psb)
	_pot_center.add_child(_pot_pill)

	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 6)
	ph.alignment = BoxContainer.ALIGNMENT_CENTER
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pot_pill.add_child(ph)

	var pot_tag := Label.new()
	pot_tag.text = "底池"
	pot_tag.add_theme_font_override("font", UiTheme.font_ui())
	pot_tag.add_theme_font_size_override("font_size", 11)
	pot_tag.add_theme_color_override("font_color", UiTheme.MUTE)
	pot_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_child(pot_tag)

	_pot_chips = ChipStackView.new(0, 20, 20.0)
	ph.add_child(_pot_chips)

	_pot_lbl = Label.new()
	_pot_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.style_manga_label(_pot_lbl, UiTheme.font_num(), 21, UiTheme.GOLD_HI, 3, Vector2(1, 2))
	ph.add_child(_pot_lbl)

	# Side pots mini row
	_side_pots_row = HBoxContainer.new()
	_side_pots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_side_pots_row.add_theme_constant_override("separation", 5)
	_side_pots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.add_child(_side_pots_row)

	# 5 dashed community card slots
	_board_row = HBoxContainer.new()
	_board_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_board_row.add_theme_constant_override("separation", 5)
	_board_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.add_child(_board_row)

	for _i in range(5):
		var slot := _BoardSlotPanel.new()
		slot.custom_minimum_size = Vector2(50, 70)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ssb := StyleBoxFlat.new()
		ssb.bg_color = Color(0.03, 0.01, 0.02, 0.28)
		ssb.border_color = Color(0.91, 0.72, 0.29, 0.22)
		ssb.set_border_width_all(1)
		ssb.set_corner_radius_all(6)
		slot.add_theme_stylebox_override("panel", ssb)
		_board_row.add_child(slot)
		_board_slots.append(slot)

		var card := PlayingCardView.new(Vector2(50, 70))
		card.visible = false
		slot.add_child(card)
		_board_cards.append(card)

	# Waiting state CTA stack (Host "发牌" + "添加机器人" + Ready dots)
	_waiting_box = VBoxContainer.new()
	_waiting_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_waiting_box.add_theme_constant_override("separation", 10)
	_waiting_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_root.add_child(_waiting_box)

	_ready_dots = HBoxContainer.new()
	_ready_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_ready_dots.add_theme_constant_override("separation", 6)
	_ready_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waiting_box.add_child(_ready_dots)

	var start_c := CenterContainer.new()
	start_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waiting_box.add_child(start_c)
	_start_btn = SkewButton.new("▶  发 牌", "gold", "", 20)
	_start_btn.custom_minimum_size = Vector2(168, 54)
	_start_btn.pressed.connect(_on_start_game)
	start_c.add_child(_start_btn)

	var bot_c := CenterContainer.new()
	bot_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waiting_box.add_child(bot_c)
	_add_bot_cta = Button.new()
	_add_bot_cta.focus_mode = Control.FOCUS_NONE
	_add_bot_cta.custom_minimum_size = Vector2(168, 42)
	_add_bot_cta.text = "+ 添加机器人陪玩"
	UiTheme.style_button(_add_bot_cta, Color("#0c0816d8"), Color("#2de2ff88"), UiTheme.CYAN, 10, 14)
	_add_bot_cta.pressed.connect(func():
		AudioManager.play_sfx("click")
		_on_add_bot_requested(-1)
	)
	bot_c.add_child(_add_bot_cta)

	_wait_host_lbl = Label.new()
	_wait_host_lbl.text = "等待房主开始发牌..."
	_wait_host_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait_host_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_wait_host_lbl.add_theme_font_size_override("font_size", 14)
	_wait_host_lbl.add_theme_color_override("font_color", Color("#f4ece2cc"))
	_wait_host_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waiting_box.add_child(_wait_host_lbl)

	# Next hand circular countdown pill
	_next_hand_pill = PanelContainer.new()
	_next_hand_pill.visible = false
	_next_hand_pill.custom_minimum_size = Vector2(48, 48)
	_next_hand_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_hand_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#08040acc"), UiTheme.GOLD, 99, 2, 4, 4))
	_center_root.add_child(_next_hand_pill)

	_next_hand_lbl = Label.new()
	_next_hand_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next_hand_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_next_hand_lbl.add_theme_font_override("font", UiTheme.font_num())
	_next_hand_lbl.add_theme_font_size_override("font_size", 13)
	_next_hand_lbl.add_theme_color_override("font_color", UiTheme.GOLD)
	_next_hand_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_hand_pill.add_child(_next_hand_lbl)


func _on_snapshot_updated(snap: Dictionary) -> void:
	var cfg: Dictionary = snap.get("config", {})
	var max_p := int(cfg.get("maxPlayers", 6))
	_ensure_seats(max_p)

	_room_code_lbl.text = "#" + str(snap.get("roomCode", ""))
	var hand_no := int(snap.get("handNumber", 0))
	_blinds_lbl.text = "%d/%d%s%s" % [
		int(cfg.get("smallBlind", 10)),
		int(cfg.get("bigBlind", 20)),
		(" A%d" % int(cfg.get("ante", 0))) if int(cfg.get("ante", 0)) > 0 else "",
		(" #%d" % hand_no) if hand_no > 0 else "",
	]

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
		_pot_chips.set_stack(total_pot, bb, 20.0)
		_pot_lbl.text = UiTheme.format_chips(total_pot)

	for c in _side_pots_row.get_children():
		c.queue_free()
	var pots: Array = snap.get("pots", [])
	_side_pots_row.visible = pots.size() > 1 and not waiting
	if _side_pots_row.visible:
		for i in range(pots.size()):
			var pp := PanelContainer.new()
			pp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pp.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#0a050bcc"), UiTheme.INK, 99, 1, 7, 2))
			var pl := Label.new()
			pl.text = "%s %s" % ["主" if i == 0 else "边%d" % i, UiTheme.format_chips(int(pots[i].get("amount", 0)))]
			pl.add_theme_font_override("font", UiTheme.font_ui())
			pl.add_theme_font_size_override("font_size", 10)
			pl.add_theme_color_override("font_color", UiTheme.BONE)
			pp.add_child(pl)
			_side_pots_row.add_child(pp)

	# Board cards
	_board_row.visible = not waiting
	var comm: Array = snap.get("communityCards", [])
	for i in range(5):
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
			d.queue_free()
		for i in range(max_p):
			var dot := PanelContainer.new()
			dot.custom_minimum_size = Vector2(10, 10)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.add_theme_stylebox_override("panel", UiTheme.make_panel(UiTheme.GOLD if i < ready_cnt else Color("#ffffff20"), UiTheme.INK, 99, 1, 0, 0))
			_ready_dots.add_child(dot)
		var is_h := GameState.is_host()
		_start_btn.visible = is_h
		_start_btn.disabled = ready_cnt < 2
		_start_btn.queue_redraw()
		_add_bot_cta.visible = is_h and has_empty
		_wait_host_lbl.visible = not is_h

	var next_at: Variant = snap.get("nextHandAt", null)
	_next_hand_at_ms = int(next_at) if (is_sd and next_at != null) else 0

	# Turn glow on table rail + Live Street/Turn Status Pill + Showdown Comparison Panel
	var my_turn_now := GameState.is_my_turn()
	_table_felt.is_my_turn = my_turn_now
	_table_felt.queue_redraw()
	_update_showdown_panel(snap, is_sd, win_map, best_ids)
	_update_status_pill(snap, street, my_turn_now)

	_relayout()

	# Update each seat pod + inner bet chip stack
	var can_sit := snap.get("mySeatIndex", null) == null
	var host := GameState.is_host()
	var av_sz: float = float(_geo.get("avatar", 46.0))
	var hero_cw: float = float(_geo.get("hero_card_w", 60.0))
	var opp_cw: float = float(_geo.get("opp_card_w", 28.0))
	var cx: float = float(_geo.get("cx", 215.0))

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
		_seat_pods[i].update_seat(
			sv, snap,
			av_sz * (1.10 if is_hero else 1.0),
			hero_cw if is_hero else opp_cw,
			is_hero, w_amt, best_ids, can_sit, host, _four_color, side_hint
		)
		var bet_box := _bet_stacks[i]
		if sv is Dictionary and int(sv.get("betThisStreet", 0)) > 0:
			var amt := int(sv.get("betThisStreet", 0))
			bet_box.visible = true
			var cs: ChipStackView = bet_box.get_node("Chips")
			var lbl: Label = bet_box.get_node("Lbl")
			cs.set_stack(amt, bb, 16.0)
			lbl.text = UiTheme.format_short(amt)
		else:
			bet_box.visible = false

	_action_dock.update_from_snapshot(snap)
	_update_dealer_gaze(snap)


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
		pod.sit_requested.connect(_on_sit_requested)
		pod.add_bot_requested.connect(_on_add_bot_requested)
		pod.bot_clicked.connect(_open_bot_config_sheet)
		pod.hero_chips_clicked.connect(_open_buy_chips_sheet)
		_seats_layer.add_child(pod)
		_seat_pods.append(pod)

		var bet_h := HBoxContainer.new()
		bet_h.add_theme_constant_override("separation", 3)
		bet_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bet_h.visible = false
		var cs := ChipStackView.new(0, 20, 16.0)
		cs.name = "Chips"
		bet_h.add_child(cs)
		var lbl := Label.new()
		lbl.name = "Lbl"
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiTheme.style_manga_label(lbl, UiTheme.font_num(), 13, UiTheme.GOLD_HI, 3, Vector2(1, 1))
		bet_h.add_child(lbl)
		_bet_chips_layer.add_child(bet_h)
		_bet_stacks.append(bet_h)


## Spacious, flat/distortion-free rounded-stadium table geometry with 100% symmetrical player distribution
func _compute_geo(w: float, h: float, total_seats: int) -> Dictionary:
	var portrait := h > w * 0.96
	var cx := w * 0.5
	var rx: float
	var ry: float
	var cy: float
	var board_cy: float
	var avatar: float
	var opp_cw: float
	var board_cw: float
	var hero_cw: float
	var seat_geos: Array[Dictionary] = []
	var dealer_rect: Rect2

	if portrait:
		# Constrain effective table width on tablet portrait (e.g. iPad 3:4) so the oval never stretches too wide
		var is_tablet := UiTheme.is_tablet_portrait(Vector2(w, h))
		var eff_w := minf(w, h * 0.60) if is_tablet else w
		var rail_top := maxf(_safe_top + 118.0, h * 0.162)
		var rail_bot := h - maxf(_safe_bottom + 14.0, 24.0)
		rx = eff_w * 0.435
		ry = (rail_bot - rail_top) * 0.5
		cy = (rail_top + rail_bot) * 0.5
		board_cy = lerpf(rail_top + 100.0, rail_bot - 175.0, 0.52)

		avatar = clampf(eff_w * 0.110, 44.0, 62.0 if is_tablet else 52.0)
		opp_cw = clampf(eff_w * 0.064, 24.0, 36.0 if is_tablet else 30.0)
		var max_bw := (64.0 if total_seats <= 6 else 56.0) if is_tablet else (54.0 if total_seats <= 6 else 48.0)
		board_cw = clampf(eff_w * 0.126, 44.0, max_bw)
		hero_cw = clampf(eff_w * 0.158, 62.0, 84.0 if is_tablet else 74.0)

		# Hero sits cleanly above the floating translucent bottom action buttons
		var y_hero := rail_bot - 148.0
		seat_geos.append({
			"x": cx, "y": y_hero,
			"bx": cx, "by": y_hero - 96.0,
		})

		# Evenly distributed, exact left <-> right mirror-symmetrical opponent positions!
		var others := maxi(0, total_seats - 1)
		var x_left := maxf(46.0, cx - rx + 12.0)
		var x_right := w - x_left
		var y_top_center := rail_top + 66.0

		if others == 1:
			seat_geos.append({
				"x": cx, "y": rail_top + 74.0,
				"bx": cx, "by": rail_top + 146.0,
			})
		elif others > 1:
			var has_top_center := (others % 2) == 1
			var per_side := (others - 1) / 2 if has_top_center else others / 2
			var y_side_bot := y_hero - (142.0 if per_side <= 2 else 118.0)
			var y_side_top := rail_top + (205.0 if (has_top_center and per_side <= 2) else (152.0 if has_top_center else 88.0))

			# Left side (bottom -> top)
			for i in range(per_side):
				var t := float(i) / float(maxi(1, per_side - 1)) if per_side > 1 else 0.5
				var sy := lerpf(y_side_bot, y_side_top, t)
				var sx := x_left
				# Gently tuck top corner inward if near upper semicircular cap
				if not has_top_center and i == per_side - 1 and per_side >= 3:
					sx = cx - rx * 0.68
				var bx := lerpf(sx, cx, 0.46)
				var by := lerpf(sy, board_cy, 0.24)
				seat_geos.append({"x": sx, "y": sy, "bx": bx, "by": by})

			# Top-center (exact axis symmetry with Hero, cleanly below Chief Dealer Lisa!)
			if has_top_center:
				seat_geos.append({
					"x": cx, "y": y_top_center,
					"bx": cx, "by": y_top_center + 76.0,
				})

			# Right side (top -> bottom, exact mirror of Left side!)
			for i in range(per_side - 1, -1, -1):
				var t := float(i) / float(maxi(1, per_side - 1)) if per_side > 1 else 0.5
				var sy := lerpf(y_side_bot, y_side_top, t)
				var sx := x_right
				if not has_top_center and i == per_side - 1 and per_side >= 3:
					sx = cx + rx * 0.68
				var bx := lerpf(sx, cx, 0.46)
				var by := lerpf(sy, board_cy, 0.24)
				seat_geos.append({"x": sx, "y": sy, "bx": bx, "by": by})

		# Chief Dealer Lisa centered majestically behind top rail (100% clear of top HUD & Top-Center seat!)
		var dh := clampf(rail_top + 28.0, 148.0, 208.0 if is_tablet else 198.0)
		var dw := minf(eff_w * 0.52, dh * 1.05)
		dealer_rect = Rect2(cx - dw * 0.5, rail_top + 24.0 - dh, dw, dh)
	else:
		# Clean spacious landscape stadium table
		var u := minf(w / 16.0, h / 9.0)
		ry = h * 0.34
		rx = minf(w * 0.42, ry * 2.5)
		cy = h * 0.54
		board_cy = cy
		avatar = clampf(u * 0.96, 40.0, 58.0)
		opp_cw = clampf(u * 0.52, 24.0, 38.0)
		board_cw = clampf(minf(u * 1.02, rx * 0.17), 44.0, 74.0)
		hero_cw = clampf(u * 1.15, 52.0, 82.0)

		var angles := _seat_angles_landscape(total_seats)
		for i in range(angles.size()):
			var rad := deg_to_rad(angles[i])
			var c := cos(rad)
			var s := sin(rad)
			if i == 0:
				seat_geos.append({"x": cx, "y": minf(h - 92.0, cy + ry * 0.88), "bx": cx, "by": cy + ry * 0.50})
			else:
				seat_geos.append({
					"x": clampf(cx + rx * 1.04 * c, 54.0, w - 54.0),
					"y": clampf(cy + ry * 1.04 * s, 56.0, h - 98.0),
					"bx": cx + rx * 0.62 * c,
					"by": cy + ry * 0.58 * s,
				})
		var rail_top_l := cy - ry
		var dh_l := maxf(148.0, rail_top_l + ry * 0.24 + 54.0)
		var dw_l := minf(w * 0.42, dh_l * 0.96)
		dealer_rect = Rect2(cx - dw_l * 0.5, rail_top_l + ry * 0.24 - dh_l, dw_l, dh_l)

	return {
		"portrait": portrait,
		"cx": cx, "cy": cy, "rx": rx, "ry": ry, "board_cy": board_cy,
		"avatar": avatar, "opp_card_w": opp_cw, "board_card_w": board_cw, "hero_card_w": hero_cw,
		"seats": seat_geos, "dealer": dealer_rect,
	}


func _seat_angles_landscape(n: int) -> Array[float]:
	var out: Array[float] = [90.0]
	var others := n - 1
	if others <= 0:
		return out
	if others == 1:
		return [90.0, 270.0]
	var has_top := (others % 2) == 1
	var per_side := (others - 1) / 2 if has_top else others / 2
	for i in range(per_side):
		var t := float(i + 1) / float(per_side + 1)
		out.append(lerpf(118.0, 244.0, t))
	if has_top:
		out.append(270.0)
	for i in range(per_side):
		var t := float(i + 1) / float(per_side + 1)
		out.append(lerpf(296.0, 422.0, t))
	return out


func _relayout() -> void:
	if _stage_area == null or _seat_pods.is_empty():
		return
	var w := _stage_area.size.x
	var h := _stage_area.size.y
	if w < 60.0 or h < 60.0:
		w = size.x if size.x > 60.0 else 430.0
		h = size.y if size.y > 120.0 else 932.0
	_update_chrome_padding()

	var n := _seat_pods.size()
	_geo = _compute_geo(w, h, n)

	var drect: Rect2 = _geo["dealer"]
	_dealer_vpc.position = drect.position
	_dealer_vpc.size = drect.size
	if _dealer_tap_zone:
		var tap_w := drect.size.x * 0.66
		var tap_h := drect.size.y * 0.72
		_dealer_tap_zone.position = Vector2(drect.position.x + (drect.size.x - tap_w) * 0.5, drect.position.y + 8.0)
		_dealer_tap_zone.size = Vector2(tap_w, tap_h)

	_table_felt.cx = float(_geo["cx"])
	_table_felt.cy = float(_geo["cy"])
	_table_felt.rx = float(_geo["rx"])
	_table_felt.ry = float(_geo["ry"])
	_table_felt.board_cy = float(_geo["board_cy"])
	_table_felt.is_portrait = bool(_geo["portrait"])
	_table_felt.queue_redraw()

	# Center board, pot & status pill positioning
	var cx: float = _geo["cx"]
	var board_cy: float = _geo["board_cy"]
	var bw: float = _geo["board_card_w"]
	var bh := bw * 1.4
	for i in range(5):
		_board_slots[i].custom_minimum_size = Vector2(bw, bh)
		_board_cards[i].set_card_size(Vector2(bw, bh))
	var total_bw := bw * 5.0 + 20.0
	_center_root.position = Vector2(cx, board_cy)
	_board_row.position = Vector2(-total_bw * 0.5, -bh * 0.5)
	_pot_center.position = Vector2(-_pot_center.custom_minimum_size.x * 0.5, -bh * 0.5 - 48.0)
	_side_pots_row.custom_minimum_size = Vector2(maxf(200.0, total_bw), 20.0)
	_side_pots_row.position = Vector2(-_side_pots_row.custom_minimum_size.x * 0.5, -bh * 0.5 - 72.0)
	_waiting_box.custom_minimum_size = Vector2(maxf(200.0, minf(w - 40.0, 300.0)), 140.0)
	_waiting_box.position = Vector2(-_waiting_box.custom_minimum_size.x * 0.5, -68.0)
	_next_hand_pill.position = Vector2(-maxf(24.0, _next_hand_pill.size.x * 0.5), bh * 0.5 + 14.0)

	if _status_wrap:
		# Placed cleanly in the wide-open corridor BELOW the 5 community cards (zero overlap with bet chips, side pots, or seats!)
		_status_wrap.position = Vector2(0.0, board_cy + bh * 0.5 + 14.0)
		_status_wrap.size = Vector2(w, 28.0)

	_position_showdown_wrap(w, h)

	# Rotate seats so viewer sits at visual index 0 (bottom)
	var anchor := 0
	if GameState.snapshot.get("mySeatIndex") != null:
		anchor = int(GameState.snapshot["mySeatIndex"])
	var seat_geos: Array = _geo["seats"]
	for seat in range(n):
		var vis := (seat - anchor + n) % n
		var g: Dictionary = seat_geos[vis]
		_seat_pods[seat].position = Vector2(float(g["x"]), float(g["y"]))
		_seat_pods[seat].z_index = 20 if vis == 0 else 10
		_bet_stacks[seat].position = Vector2(float(g["bx"]) - 24.0, float(g["by"]) - 12.0)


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

func _open_menu_sheet() -> void:
	if _sheet == null:
		return
	AudioManager.play_sfx("click")
	var body := _sheet.open_sheet("牌桌菜单 · 房 #" + GameState.room_code, 340.0)

	# Quick 2x2 feature buttons
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)

	var add_tile := func(txt: String, tone: String, cb: Callable):
		var b := SkewButton.new(txt, tone, "", 15)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 48)
		b.pressed.connect(cb)
		grid.add_child(b)

	add_tile.call("+ 购买筹码", "gold", func(): _open_buy_chips_sheet())
	add_tile.call("牌桌风格 · " + str(TableThemes.get_current()["name"]).left(4), "jade", func():
		TableThemes.open_theme_picker(_sheet, func(tid: String):
			toast_requested.emit("已切换牌桌风格：%s" % str(TableThemes.get_theme(tid)["name"]), false)
		)
	)
	add_tile.call("切换角色", "crimson", func(): _open_character_sheet())
	add_tile.call("四色牌: " + ("开" if _four_color else "关"), "ash", func():
		_four_color = not _four_color
		_on_snapshot_updated(GameState.snapshot)
		_open_menu_sheet()
	)
	add_tile.call("音效: " + ("关" if AppSettings.muted else "开"), "ash", func():
		AudioManager.set_muted(not AppSettings.muted)
		_open_menu_sheet()
	)
	add_tile.call("角色语音: " + ("开" if AppSettings.voice_enabled else "关"), "ash", func():
		AudioManager.set_voice_enabled(not AppSettings.voice_enabled)
		_open_menu_sheet()
	)
	add_tile.call("牌型大小", "ash", func():
		TableThemes.open_rules_sheet(_sheet)
	)
	add_tile.call("回合日志", "ash", func():
		_open_hand_log_sheet()
	)

	# Live Ledger section
	var led_card := PanelContainer.new()
	led_card.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#0d060bcc"), Color("#ffffff1a"), 12, 1, 12, 10))
	body.add_child(led_card)

	var led_col := VBoxContainer.new()
	led_col.add_theme_constant_override("separation", 6)
	led_card.add_child(led_col)

	var led_hdr := Label.new()
	led_hdr.text = "实时买入与盈亏账单"
	led_hdr.add_theme_font_override("font", UiTheme.font_ui())
	led_hdr.add_theme_font_size_override("font_size", 14)
	led_hdr.add_theme_color_override("font_color", UiTheme.GOLD)
	led_col.add_child(led_hdr)

	for s in GameState.snapshot.get("seats", []):
		if not (s is Dictionary):
			continue
		var chips := int(s.get("chips", 0)) + int(s.get("pendingRebuy", 0))
		var buyin := int(s.get("totalBuyIn", 0))
		var net := chips - buyin
		var row := HBoxContainer.new()
		led_col.add_child(row)
		var nl := Label.new()
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.text = str(s.get("name", "")) + (" [AI]" if bool(s.get("isBot", false)) else "")
		nl.add_theme_font_size_override("font_size", 13)
		row.add_child(nl)
		var cl := Label.new()
		cl.text = "买 %d / 现 %d  " % [buyin, chips]
		cl.add_theme_font_size_override("font_size", 12)
		cl.add_theme_color_override("font_color", UiTheme.MUTE)
		row.add_child(cl)
		var pl := Label.new()
		pl.text = "%+d" % net
		pl.add_theme_font_override("font", UiTheme.font_num())
		pl.add_theme_font_size_override("font_size", 14)
		pl.add_theme_color_override("font_color", UiTheme.JADE if net >= 0 else UiTheme.BLOOD)
		row.add_child(pl)

	# Leave / Stand pinned in sticky footer
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	_sheet.set_footer(foot)

	if GameState.snapshot.get("mySeatIndex") != null:
		var stand_b := SkewButton.new("起身观战", "ash", "", 15)
		stand_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stand_b.custom_minimum_size = Vector2(0, 48)
		stand_b.pressed.connect(func():
			_sheet.close_sheet()
			await NetworkClient.request("room:stand", {})
		)
		foot.add_child(stand_b)

	var leave_b := SkewButton.new("离开房间", "blood", "", 15)
	leave_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave_b.custom_minimum_size = Vector2(0, 48)
	leave_b.pressed.connect(func():
		_sheet.close_sheet()
		await NetworkClient.request("room:leave", {})
		GameState.clear_room()
		leave_completed.emit()
	)
	foot.add_child(leave_b)


func _open_hand_log_sheet() -> void:
	if _sheet == null:
		return
	var logs: Array[Dictionary] = GameState.hand_logs
	var title_txt := "牌局回合日志 · 共 %d 手" % logs.size() if not logs.is_empty() else "牌局回合日志"
	var body := _sheet.open_sheet(title_txt, 540.0)

	if logs.is_empty():
		var empty_box := PanelContainer.new()
		empty_box.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#16101ccc"), Color("#e8b84a33"), 12, 1, 14, 18))
		body.add_child(empty_box)
		var el := Label.new()
		el.text = "暂无回合记录\n开始发牌后，每一手的盲注、跟注、加注、公共牌与摊牌结算都会完整记录在这里。"
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.add_theme_font_override("font", UiTheme.font_ui())
		el.add_theme_font_size_override("font_size", 13)
		el.add_theme_color_override("font_color", UiTheme.MUTE)
		empty_box.add_child(el)
		return

	# Newest hand at the top; chronological actions inside each hand
	for idx in range(logs.size() - 1, -1, -1):
		var hand_rec: Dictionary = logs[idx]
		var card := PanelContainer.new()
		var is_latest := (idx == logs.size() - 1)
		card.add_theme_stylebox_override("panel", UiTheme.make_panel(
			Color("#18111ee0"),
			UiTheme.GOLD if is_latest else Color("#e8b84a38"),
			12, 1, 12, 10
		))
		body.add_child(card)

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		card.add_child(col)

		# Hand Header Row
		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", 8)
		col.add_child(hdr)

		var num_pill := PanelContainer.new()
		num_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(
			Color("#362308") if is_latest else Color("#241b2e"),
			UiTheme.GOLD if is_latest else Color("#ffffff28"),
			99, 1, 8, 2
		))
		var num_l := Label.new()
		num_l.text = "第 #%d 手" % int(hand_rec.get("handNumber", 0))
		num_l.add_theme_font_override("font", UiTheme.font_ui())
		num_l.add_theme_font_size_override("font_size", 12)
		num_l.add_theme_color_override("font_color", UiTheme.GOLD_HI if is_latest else UiTheme.BONE)
		num_pill.add_child(num_l)
		hdr.add_child(num_pill)

		var meta_l := Label.new()
		meta_l.text = "盲注 %s" % str(hand_rec.get("blinds", ""))
		meta_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_l.add_theme_font_override("font", UiTheme.font_ui())
		meta_l.add_theme_font_size_override("font_size", 11)
		meta_l.add_theme_color_override("font_color", UiTheme.MUTE)
		hdr.add_child(meta_l)

		var pot_l := Label.new()
		pot_l.text = "底池 %s" % UiTheme.format_chips(int(hand_rec.get("pot", 0)))
		pot_l.add_theme_font_override("font", UiTheme.font_num())
		pot_l.add_theme_font_size_override("font_size", 13)
		pot_l.add_theme_color_override("font_color", UiTheme.GOLD)
		hdr.add_child(pot_l)

		# Events list inside this hand
		var events: Array = hand_rec.get("events", [])
		for ev_var in events:
			if not (ev_var is Dictionary):
				continue
			var ev: Dictionary = ev_var
			var kind := str(ev.get("kind", ""))
			var txt := str(ev.get("text", ""))
			var ev_cards: Array = ev.get("cards", [])

			if kind == "street":
				var sr := HBoxContainer.new()
				sr.add_theme_constant_override("separation", 6)
				col.add_child(sr)
				var sl := Label.new()
				sl.text = "── %s" % txt
				sl.add_theme_font_override("font", UiTheme.font_ui())
				sl.add_theme_font_size_override("font_size", 11)
				sl.add_theme_color_override("font_color", UiTheme.CYAN)
				sr.add_child(sl)
				if not ev_cards.is_empty():
					sr.add_child(_build_mini_cards_row(ev_cards))
			elif kind == "hole":
				var hr := HBoxContainer.new()
				hr.add_theme_constant_override("separation", 6)
				col.add_child(hr)
				var hl := Label.new()
				hl.text = txt + ":"
				hl.add_theme_font_override("font", UiTheme.font_ui())
				hl.add_theme_font_size_override("font_size", 11)
				hl.add_theme_color_override("font_color", UiTheme.GOLD)
				hr.add_child(hl)
				if not ev_cards.is_empty():
					hr.add_child(_build_mini_cards_row(ev_cards))
			elif kind == "result":
				var rp := PanelContainer.new()
				rp.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#2a1b06cc"), Color("#e8b84a66"), 8, 1, 8, 4))
				col.add_child(rp)
				var rh := HBoxContainer.new()
				rh.add_theme_constant_override("separation", 6)
				rp.add_child(rh)
				var rl := Label.new()
				rl.text = txt
				rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				rl.add_theme_font_override("font", UiTheme.font_ui())
				rl.add_theme_font_size_override("font_size", 12)
				rl.add_theme_color_override("font_color", UiTheme.GOLD_HI)
				rh.add_child(rl)
				if not ev_cards.is_empty():
					rh.add_child(_build_mini_cards_row(ev_cards))
			elif kind == "blind":
				var bl := Label.new()
				bl.text = txt
				bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				bl.add_theme_font_override("font", UiTheme.font_ui())
				bl.add_theme_font_size_override("font_size", 11)
				bl.add_theme_color_override("font_color", UiTheme.MUTE)
				col.add_child(bl)
			else:
				var act := str(ev.get("action", ""))
				var is_me := bool(ev.get("isMe", false))
				var al := Label.new()
				al.text = ("• " + txt)
				al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				al.add_theme_font_override("font", UiTheme.font_ui())
				al.add_theme_font_size_override("font_size", 12)
				var acol := UiTheme.BONE
				if act == "allin":
					acol = Color("#ff5b6c")
				elif act == "raise" or act == "bet":
					acol = UiTheme.GOLD_HI
				elif act == "fold":
					acol = Color("#8f8498")
				elif is_me:
					acol = UiTheme.JADE
				al.add_theme_color_override("font_color", acol)
				col.add_child(al)


func _build_mini_cards_row(cards_arr: Array, highlight_ids: Array = [], is_winner: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var has_hi_set := not highlight_ids.is_empty()
	for c_var in cards_arr:
		if not (c_var is Dictionary):
			continue
		var c: Dictionary = c_var
		var rank := int(c.get("rank", 2))
		var suit := str(c.get("suit", "spades"))
		var cid := str(c.get("id", ""))
		var in_best := has_hi_set and highlight_ids.has(cid)
		var is_red := (suit == "hearts" or suit == "diamonds")
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg := Color("#fffef7") if (not has_hi_set or in_best) else Color("#c2bac6")
		var bd := (UiTheme.GOLD if is_winner else Color("#c09cff")) if in_best else Color("#181016")
		var bw := 2 if in_best else 1
		chip.add_theme_stylebox_override("panel", UiTheme.make_panel(bg, bd, 4, bw, 4, 1))
		var cl := Label.new()
		cl.text = Characters.rank_label(rank) + Characters.suit_symbol(suit)
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.add_theme_font_override("font", UiTheme.font_ui())
		cl.add_theme_font_size_override("font_size", 11)
		var fg := Color("#d6182c") if is_red else Color("#141019")
		if has_hi_set and not in_best:
			fg = fg.lerp(Color("#6b6472"), 0.45)
		cl.add_theme_color_override("font_color", fg)
		chip.add_child(cl)
		row.add_child(chip)
	return row


func _open_buy_chips_sheet() -> void:
	if _sheet == null:
		return
	var body := _sheet.open_sheet("购买 / 补充筹码", 220.0)
	var hint := Label.new()
	hint.text = "非当前行动局立即到账；进行中则下一手自动入账。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", UiTheme.MUTE)
	body.add_child(hint)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	body.add_child(row)
	for amt in [500, 1000, 2000, 5000]:
		var b := SkewButton.new("+%d" % amt, "gold", "", 15)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 52)
		b.pressed.connect(func(): _do_buy_chips(amt))
		row.add_child(b)


func _do_buy_chips(amount: int) -> void:
	_sheet.close_sheet()
	var res := await NetworkClient.request("room:buyChips", {"amount": amount})
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("chip")
		toast_requested.emit("已购买 %d 筹码" % amount, false)
	else:
		toast_requested.emit(str(res.get("error", "购买失败")), true)


func _open_character_sheet() -> void:
	if _sheet == null:
		return
	var body := _sheet.open_sheet("切换登场角色", 220.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	for f in Characters.FIGHTERS:
		var fid := int(f["id"])
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 76)
		b.text = "%s\n%s" % [str(f["glyph"]), str(f["name"])]
		var on := (fid == AppSettings.character_id)
		UiTheme.style_button(b, f["color"].lerp(f["dark"], 0.4), UiTheme.GOLD if on else UiTheme.INK, Color.WHITE, 12, 14)
		b.pressed.connect(func(): _do_switch_character(fid))
		row.add_child(b)


func _do_switch_character(fid: int) -> void:
	_sheet.close_sheet()
	AppSettings.character_id = fid
	AppSettings.save_settings()
	var res := await NetworkClient.request("room:setCharacter", {"characterId": fid})
	if bool(res.get("ok", false)):
		AudioManager.play_voice(fid, "select", 1.0, true)
		toast_requested.emit("已切换为 %s" % str(Characters.get_fighter(fid)["name"]), false)


func _open_bot_config_sheet(seat_view: Dictionary) -> void:
	if _sheet == null or not GameState.is_host():
		return
	var bot_id := str(seat_view.get("id", ""))
	var bot_info: Dictionary = seat_view.get("bot", {})
	var sel := {"level": str(bot_info.get("level", "normal")), "style": str(bot_info.get("style", "solid"))}
	var body := _sheet.open_sheet("调整机器人 · " + str(seat_view.get("name", "")), 360.0)

	var lv_opts: Array[Dictionary] = []
	for lv in Characters.BOT_LEVELS:
		lv_opts.append({"label": str(lv["label"]), "value": str(lv["id"])})
	BottomSheet.add_segmented(body, "水平", lv_opts, sel["level"], func(v): sel["level"] = str(v))

	var st_opts: Array[Dictionary] = []
	for st in Characters.BOT_STYLES:
		st_opts.append({"label": str(st["label"]), "value": str(st["id"])})
	BottomSheet.add_segmented(body, "风格", st_opts, sel["style"], func(v): sel["style"] = str(v))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)

	var save_b := SkewButton.new("保存调整", "jade", "", 16)
	save_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_b.custom_minimum_size = Vector2(0, 50)
	save_b.pressed.connect(func():
		_sheet.close_sheet()
		await NetworkClient.request("room:configureBot", {
			"playerId": bot_id,
			"level": sel["level"],
			"style": sel["style"],
		})
	)
	row.add_child(save_b)

	var rm_b := SkewButton.new("移除", "blood", "", 16)
	rm_b.custom_minimum_size = Vector2(96, 50)
	rm_b.pressed.connect(func():
		_sheet.close_sheet()
		await NetworkClient.request("room:removeBot", {"playerId": bot_id})
	)
	row.add_child(rm_b)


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


## Calm, distraction-free luxury ambient backdrop driven by active TableThemes preset
class _TableAmbientBg extends Control:
	func _draw() -> void:
		var t := TableThemes.get_current()
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), t["bg_dark"])
		var center := Vector2(w * 0.5, h * 0.48)
		var r_max := maxf(w, h) * 0.72
		var glow: Color = t["bg_glow"]
		for i in range(6, 0, -1):
			var frac := float(i) / 6.0
			draw_circle(center, r_max * frac, Color(glow.r, glow.g, glow.b, (1.0 - frac) * 0.14))
		var aura: Color = t["dealer_aura"]
		var d_center := Vector2(w * 0.5, h * 0.10)
		for i in range(4, 0, -1):
			var frac := float(i) / 4.0
			draw_circle(d_center, w * 0.42 * frac, Color(aura.r, aura.g, aura.b, (1.0 - frac) * 0.06))


## Flat, Distortion-Free Grand Rounded-Stadium Casino Table driven by active TableThemes preset
class _CasinoTableCanvas extends Control:
	var cx: float = 215.0
	var cy: float = 520.0
	var rx: float = 185.0
	var ry: float = 365.0
	var board_cy: float = 475.0
	var is_portrait: bool = true
	var is_my_turn: bool = false
	var _t: float = 0.0
	var _felt_tex: Texture2D

	func _ready() -> void:
		_felt_tex = load("res://assets/art/felt_texture.jpg") as Texture2D

	func _process(delta: float) -> void:
		if is_my_turn:
			_t += delta
			queue_redraw()

	func _build_stadium_pts(c: Vector2, a: float, b: float, corner_r: float) -> PackedVector2Array:
		var r := clampf(corner_r, 8.0, minf(a, b))
		var pts := PackedVector2Array()
		var seg := 18
		if b >= a:
			var straight_half := maxf(0.0, b - r)
			var dx := maxf(0.0, a - r)
			var corners := [
				[Vector2(c.x + dx, c.y + straight_half), 0.0, PI * 0.5],
				[Vector2(c.x - dx, c.y + straight_half), PI * 0.5, PI],
				[Vector2(c.x - dx, c.y - straight_half), PI, PI * 1.5],
				[Vector2(c.x + dx, c.y - straight_half), PI * 1.5, TAU],
			]
			for item in corners:
				var cc: Vector2 = item[0]
				var a0: float = float(item[1])
				var a1: float = float(item[2])
				for k in range(seg):
					var ang := lerpf(a0, a1, float(k) / float(seg))
					pts.append(cc + Vector2(cos(ang) * r, sin(ang) * r))
		else:
			var straight_half := maxf(0.0, a - r)
			var dy := maxf(0.0, b - r)
			var corners := [
				[Vector2(c.x + straight_half, c.y + dy), 0.0, PI * 0.5],
				[Vector2(c.x - straight_half, c.y + dy), PI * 0.5, PI],
				[Vector2(c.x - straight_half, c.y - dy), PI, PI * 1.5],
				[Vector2(c.x + straight_half, c.y - dy), PI * 1.5, TAU],
			]
			for item in corners:
				var cc: Vector2 = item[0]
				var a0: float = float(item[1])
				var a1: float = float(item[2])
				for k in range(seg):
					var ang := lerpf(a0, a1, float(k) / float(seg))
					pts.append(cc + Vector2(cos(ang) * r, sin(ang) * r))
		return pts

	func _draw() -> void:
		var th := TableThemes.get_current()
		var c := Vector2(cx, cy)
		var pad := 14.0
		var cap_r := minf(rx * 0.94, ry * 0.46) if is_portrait else minf(ry * 0.94, rx * 0.46)
		var trim: Color = th["trim_gold"]

		# Soft grounding shadow around rail
		_stadium(c + Vector2(0, 6), rx + pad + 10.0, ry + pad + 10.0, cap_r + pad + 10.0, Color(0, 0, 0, 0.62))
		if is_my_turn:
			var pulse := 0.30 + 0.24 * sin(_t * 4.5)
			_stadium_outline(c, rx + pad + 5.0, ry + pad + 5.0, cap_r + pad + 5.0, Color(trim.r, trim.g, trim.b, pulse), 6.0)

		# Sleek sculpted armrest rail with crisp metallic inlay
		_stadium(c, rx + pad + 3.0, ry + pad + 3.0, cap_r + pad + 3.0, UiTheme.INK)
		_stadium_outline(c, rx + pad + 1.5, ry + pad + 1.5, cap_r + pad + 1.5, Color(trim.r, trim.g, trim.b, 0.82), 2.2)
		_stadium(c, rx + pad, ry + pad, cap_r + pad, th["rail_outer"])
		_stadium(c, rx + pad * 0.72, ry + pad * 0.72, cap_r + pad * 0.72, th["rail_inner"])
		_stadium_outline(c, rx + 2.0, ry + 2.0, cap_r + 2.0, Color(trim.r, trim.g, trim.b, 0.56), 1.6)

		# Clean, high-readability multi-tone tournament casino baize felt!
		_stadium(c, rx, ry, cap_r, th["felt_edge"])
		_stadium(c, rx * 0.94, ry * 0.96, cap_r * 0.94, th["felt_mid"])
		_stadium(Vector2(cx, board_cy), rx * 0.80, ry * 0.66, cap_r * 0.80, th["felt_center"])

		# Optional subtle low-contrast damask overlay ONLY on Classic Crimson theme
		if bool(th["use_damask"]) and _felt_tex:
			_stadium_textured(c, rx, ry, cap_r, _felt_tex, Color(1.0, 1.0, 1.0, 0.34))

		# Soft feathered overhead chandelier spotlight across the community board area
		var spot: Color = th["spot_tint"]
		for i in range(4, 0, -1):
			var frac := float(i) / 4.0
			draw_circle(Vector2(cx, board_cy), rx * 0.76 * frac, Color(spot.r, spot.g, spot.b, (1.0 - frac * 0.75) * 0.036))

		# Crisp inner dark bevel + thin golden betting track
		_stadium_outline(c, rx, ry, cap_r, Color(0, 0, 0, 0.72), 2.6)
		_stadium_outline(c, rx - 3.0, ry - 3.0, cap_r - 3.0, Color(trim.r, trim.g, trim.b, 0.32), 1.2)
		var track_inset := 28.0
		_stadium_outline(c, rx - track_inset, ry - track_inset, maxf(16.0, cap_r - track_inset), th["track_col"], 1.2)

		# Subtle embossed watermark positioned below status pill so both stay crisp and unobstructed
		var f := UiTheme.font_brush()
		var fsize := clampi(int(rx * 0.17), 18, 30)
		var txt := "皇家新葡京"
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize).x
		draw_string(f, Vector2(cx - tw * 0.5, board_cy + 106.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, th["watermark_col"])

	func _stadium_textured(c: Vector2, a: float, b: float, r: float, tex: Texture2D, tint: Color) -> void:
		var pts := _build_stadium_pts(c, a, b, r)
		var n := pts.size()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		uvs.resize(n)
		cols.resize(n)
		# Uniform square UV span so damask weave NEVER stretches vertically!
		var span := maxf(a, b) * 1.95
		for i in range(n):
			var d := pts[i] - c
			uvs[i] = Vector2(0.5 + d.x / span, 0.5 + d.y / span)
			cols[i] = tint
		draw_polygon(pts, cols, uvs, tex)

	func _stadium(c: Vector2, a: float, b: float, r: float, col: Color) -> void:
		draw_colored_polygon(_build_stadium_pts(c, a, b, r), col)

	func _stadium_outline(c: Vector2, a: float, b: float, r: float, col: Color, w: float) -> void:
		var pts := _build_stadium_pts(c, a, b, r)
		if pts.size() > 0:
			pts.append(pts[0])
		draw_polyline(pts, col, w, true)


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


func _position_showdown_wrap(w: float, h: float) -> void:
	if _showdown_wrap == null or _showdown_panel == null:
		return
	var is_portrait_now := bool(_geo.get("portrait", h > w * 0.96))
	var is_tablet_now := UiTheme.is_tablet_portrait(Vector2(w, h))
	var board_cy_now := float(_geo.get("board_cy", h * 0.5))
	var panel_w: float
	if is_portrait_now:
		panel_w = clampf(w - 56.0, 440.0, 560.0) if is_tablet_now else clampf(w - 20.0, 310.0, 424.0)
		var rail_top_y := float(_geo.get("cy", h * 0.5)) - float(_geo.get("ry", h * 0.34))
		if _showdown_is_revealed:
			# Upper-center golden zone: clearly below top HUD, comfortably above Hero's cards & action dock
			_showdown_base_y = clampf(rail_top_y - 12.0, _safe_top + 66.0, h * 0.19)
		else:
			# Fold-win summary is compact — float gracefully near upper-middle felt
			_showdown_base_y = clampf(board_cy_now - 110.0, _safe_top + 96.0, h * 0.30)
	else:
		panel_w = clampf(w * 0.56, 460.0, 620.0)
		_showdown_base_y = clampf(h * 0.11, _safe_top + 60.0, 108.0) if _showdown_is_revealed else clampf(board_cy_now - 100.0, _safe_top + 80.0, h * 0.28)
	_showdown_panel.custom_minimum_size = Vector2(panel_w, 0.0)
	if not (_showdown_tween and _showdown_tween.is_valid() and _showdown_tween.is_running()):
		_showdown_wrap.position = Vector2(0.0, _showdown_base_y)
	else:
		_showdown_wrap.position.x = 0.0
	_showdown_wrap.size = Vector2(w, 0.0)


func _update_showdown_panel(snap: Dictionary, is_sd: bool, win_map: Dictionary, best_ids: Array = []) -> void:
	if _showdown_panel == null:
		return
	if not is_sd:
		_showdown_panel.visible = false
		_showdown_is_revealed = false
		_last_showdown_sig = ""
		return
	var res_arr: Variant = snap.get("showdownResults", null)
	if not (res_arr is Array) or (res_arr as Array).is_empty():
		_showdown_panel.visible = false
		_showdown_is_revealed = false
		return

	var revealed := false
	var is_split := false
	var main_winner_name := ""
	var main_win_amt := 0
	var split_winner_ids: Dictionary = {}
	var winner_hand_map: Dictionary = {}
	for pot in res_arr:
		if not (pot is Dictionary):
			continue
		var pw: Array = pot.get("winners", [])
		if pw.size() > 1:
			is_split = true
		for w in pw:
			if not (w is Dictionary):
				continue
			var wid := str(w.get("playerId", ""))
			if pw.size() > 1:
				split_winner_ids[wid] = true
			if main_winner_name.is_empty():
				main_winner_name = str(w.get("playerName", "赢家"))
				main_win_amt = int(w.get("amount", 0))
			if w.get("hand") is Dictionary:
				revealed = true
				if not winner_hand_map.has(wid):
					winner_hand_map[wid] = w.get("hand")

	_showdown_is_revealed = revealed

	var vp_w := _stage_area.size.x if (_stage_area and _stage_area.size.x > 60.0) else (size.x if size.x > 60.0 else 430.0)
	var vp_h := _stage_area.size.y if (_stage_area and _stage_area.size.y > 60.0) else (size.y if size.y > 120.0 else 932.0)
	var is_tablet_sd := UiTheme.is_tablet_portrait(Vector2(vp_w, vp_h))
	var is_landscape_sd := vp_w >= vp_h * 0.96
	var is_spacious := is_tablet_sd or (is_landscape_sd and vp_h >= 680.0)

	var my_id := GameState.my_player_id
	var my_won := int(win_map.get(my_id, 0))
	var i_won := my_won > 0
	var my_is_split := split_winner_ids.has(my_id)
	var my_seat := GameState.get_my_seat()
	var i_lost := (not i_won) and revealed and (not my_seat.is_empty()) and str(my_seat.get("status", "")) != "folded"

	# Header text & theme tailored to local player's perspective
	var hdr_txt := ""
	var hdr_col := UiTheme.GOLD_HI
	var border_col := UiTheme.GOLD
	var bg_col := Color("#120711f5")
	if revealed:
		if i_won and my_is_split:
			hdr_txt = "✦ 开牌结算 · 平分底池 +%s" % UiTheme.format_chips(my_won)
			hdr_col = Color("#6ef7dc")
			border_col = UiTheme.JADE
			bg_col = Color("#071817f5")
		elif i_won:
			hdr_txt = "★ 开牌结算 · 你赢了 +%s" % UiTheme.format_chips(my_won)
			hdr_col = UiTheme.GOLD_HI
			border_col = UiTheme.GOLD
			bg_col = Color("#1b0d07f5")
		elif i_lost:
			hdr_txt = "✕ 开牌结算 · 惜败（%s 胜出）" % main_winner_name
			hdr_col = Color("#ff8da1")
			border_col = Color("#d94868")
			bg_col = Color("#180a16f5")
		elif is_split:
			hdr_txt = "✦ 开牌结算 · 平分底池"
			hdr_col = Color("#6ef7dc")
			border_col = UiTheme.JADE
		else:
			hdr_txt = "✦ 开牌结算 · %s 胜出" % main_winner_name
			hdr_col = UiTheme.GOLD_HI
	else:
		if i_won:
			hdr_txt = "★ 不战而胜 · 你收下底池 +%s" % UiTheme.format_chips(my_won)
			hdr_col = UiTheme.GOLD_HI
		else:
			hdr_txt = "✦ %s 不战而胜 · +%s" % [main_winner_name, UiTheme.format_chips(main_win_amt)]
			hdr_col = UiTheme.BONE
			border_col = Color("#e8b84a99")

	_showdown_hdr_lbl.text = hdr_txt
	_showdown_hdr_lbl.add_theme_font_size_override("font_size", 18 if is_spacious else 16)
	_showdown_hdr_lbl.add_theme_color_override("font_color", hdr_col)
	var sb := UiTheme.make_panel(bg_col, border_col, 14, 2, 14, 12)
	sb.shadow_color = Color(0, 0, 0, 0.82)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 6)
	_showdown_panel.add_theme_stylebox_override("panel", sb)

	# Build rows comparing every contender's revealed hole cards & detailed hand rank
	for c in _showdown_rows.get_children():
		c.queue_free()
	for c in _showdown_board_cards.get_children():
		c.queue_free()

	if revealed:
		var contenders: Array[Dictionary] = []
		for raw_s in snap.get("seats", []):
			if not (raw_s is Dictionary):
				continue
			var s: Dictionary = raw_s
			if str(s.get("status", "")) == "folded":
				continue
			var cards_arr: Variant = s.get("cards", null)
			if not (cards_arr is Array) or (cards_arr as Array).size() != 2:
				continue
			var pid := str(s.get("id", ""))
			var w_amt := int(win_map.get(pid, 0))
			var ev: Variant = s.get("evaluatedHand", null)
			if not (ev is Dictionary) and winner_hand_map.has(pid):
				ev = winner_hand_map[pid]
			if not (ev is Dictionary) and pid == my_id:
				var mev: Variant = snap.get("myEvaluatedHand", null)
				if mev is Dictionary:
					ev = mev
			var score := int(ev.get("score", 0)) if (ev is Dictionary) else 0
			var detail := ""
			if ev is Dictionary:
				detail = str(ev.get("detailName", ""))
				if detail.is_empty():
					detail = str(ev.get("categoryName", ""))
			if detail.is_empty():
				detail = "已亮牌"
			var b5: Array = ev.get("bestFiveIds", []) if (ev is Dictionary) else []
			contenders.append({
				"id": pid,
				"name": str(s.get("name", "玩家")),
				"is_me": pid == my_id,
				"won": w_amt,
				"is_split_w": split_winner_ids.has(pid),
				"score": score,
				"detail": detail,
				"ev": ev,
				"best5": b5,
				"cards": cards_arr,
			})
		contenders.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["won"]) != int(b["won"]):
				return int(a["won"]) > int(b["won"])
			if int(a["score"]) != int(b["score"]):
				return int(a["score"]) > int(b["score"])
			return bool(a["is_me"]) and not bool(b["is_me"])
		)

		var total_contenders := contenders.size()
		var max_rows := 5 if is_tablet_sd else 4
		var omitted_cnt := 0
		if total_contenders > max_rows:
			omitted_cnt = total_contenders - max_rows
			var trimmed: Array[Dictionary] = contenders.slice(0, max_rows)
			var has_hero := false
			for item in trimmed:
				if bool(item["is_me"]):
					has_hero = true
					break
			if not has_hero:
				for item in contenders:
					if bool(item["is_me"]):
						trimmed[max_rows - 1] = item
						break
			contenders = trimmed

		var compact_rows := contenders.size() >= 4 and vp_h < 760.0
		var card_sz := Vector2(46, 62) if is_spacious else (Vector2(36, 48) if compact_rows else Vector2(40, 54))

		# Populate integrated Community Cards strip with best-5 gold highlights
		var comm: Array = snap.get("communityCards", [])
		_showdown_board_box.visible = not comm.is_empty()
		if _showdown_board_box.visible:
			var has_best := not best_ids.is_empty()
			for c_var in comm:
				if not (c_var is Dictionary):
					continue
				var cid := str(c_var.get("id", ""))
				var in_best := has_best and best_ids.has(cid)
				var cv := PlayingCardView.new(card_sz)
				cv.set_card(c_var, in_best, has_best and not in_best, false, _four_color)
				_showdown_board_cards.add_child(cv)

		# If winner and best loser share the exact same detailName (e.g. both 一对 · 一对K), show kicker diff!
		var kicker_note := ""
		if contenders.size() >= 2 and int(contenders[0]["won"]) > 0:
			var top_ev: Variant = contenders[0]["ev"]
			for idx_c in range(1, contenders.size()):
				if int(contenders[idx_c]["score"]) < int(contenders[0]["score"]):
					kicker_note = _tiebreaker_diff_tag(top_ev, contenders[idx_c]["ev"])
					break

		for idx_r in range(contenders.size()):
			var item: Dictionary = contenders[idx_r]
			var is_w := int(item["won"]) > 0
			var row_split := bool(item["is_split_w"])
			var row_panel := PanelContainer.new()
			row_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var rbg := Color("#3a2606dc") if (is_w and not row_split) else (Color("#0b302adc") if is_w else Color("#1d1226cc"))
			var rbd := Color("#f2c44ecc") if (is_w and not row_split) else (Color("#3df5d899") if is_w else Color("#ffffff24"))
			var rbw := 2 if is_w else 1
			row_panel.add_theme_stylebox_override("panel", UiTheme.make_panel(rbg, rbd, 10, rbw, 10, 6 if compact_rows else 8))
			_showdown_rows.add_child(row_panel)

			var rh := HBoxContainer.new()
			rh.alignment = BoxContainer.ALIGNMENT_CENTER
			rh.add_theme_constant_override("separation", 9)
			rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_panel.add_child(rh)

			# Left: Clear Result Badge (胜 / 平 / 负)
			var tag := PanelContainer.new()
			tag.custom_minimum_size = Vector2(30.0, 28.0)
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var tbg := (UiTheme.JADE if row_split else UiTheme.GOLD) if is_w else Color("#521b33")
			var tfg := UiTheme.INK if is_w else Color("#ff9cb4")
			tag.add_theme_stylebox_override("panel", UiTheme.make_panel(tbg, UiTheme.INK, 7, 1, 4, 2))
			var tl := Label.new()
			tl.text = ("平" if row_split else "胜") if is_w else "负"
			tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			tl.add_theme_font_override("font", UiTheme.font_ui())
			tl.add_theme_font_size_override("font_size", 13)
			tl.add_theme_color_override("font_color", tfg)
			tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tag.add_child(tl)
			rh.add_child(tag)

			# Middle-Left: 2 Large Crisp PlayingCardView Hole Cards
			var hole_row := HBoxContainer.new()
			hole_row.add_theme_constant_override("separation", 5)
			hole_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hole_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var b5_arr: Array = item["best5"]
			var has_b5 := not b5_arr.is_empty()
			for c_var in item["cards"]:
				if not (c_var is Dictionary):
					continue
				var cid := str(c_var.get("id", ""))
				var in_b5 := has_b5 and b5_arr.has(cid)
				var cv := PlayingCardView.new(card_sz)
				cv.set_card(c_var, is_w and in_b5, has_b5 and not in_b5, false, _four_color)
				hole_row.add_child(cv)
			rh.add_child(hole_row)

			# Right: 2-Line Structured Info (Line 1: Name + Chips, Line 2: Prominent Hand Type Badge + Kicker)
			var info_col := VBoxContainer.new()
			info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			info_col.add_theme_constant_override("separation", 5)
			info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rh.add_child(info_col)

			var top_line := HBoxContainer.new()
			top_line.add_theme_constant_override("separation", 6)
			top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			info_col.add_child(top_line)

			var nl := Label.new()
			nl.text = str(item["name"]) + (" (你)" if bool(item["is_me"]) else "")
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			nl.add_theme_font_override("font", UiTheme.font_ui())
			nl.add_theme_font_size_override("font_size", 15 if is_spacious else 14)
			nl.add_theme_color_override("font_color", UiTheme.GOLD_HI if is_w else (Color("#8efce6") if bool(item["is_me"]) else UiTheme.BONE))
			nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top_line.add_child(nl)

			if is_w:
				var al := Label.new()
				al.text = "+%s" % UiTheme.format_chips(int(item["won"]))
				al.add_theme_font_override("font", UiTheme.font_num())
				al.add_theme_font_size_override("font_size", 18 if is_spacious else 16)
				al.add_theme_color_override("font_color", Color("#7efae0") if row_split else UiTheme.GOLD_HI)
				al.mouse_filter = Control.MOUSE_FILTER_IGNORE
				top_line.add_child(al)

			var bot_line := HBoxContainer.new()
			bot_line.add_theme_constant_override("separation", 6)
			bot_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			info_col.add_child(bot_line)

			# Prominent Hand Type Pill Badge (never truncated!)
			var hand_pill := PanelContainer.new()
			hand_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var hp_bg := (Color("#0a4a3fee") if row_split else Color("#5e3c07ee")) if is_w else Color("#2e1d3cee")
			var hp_bd := (UiTheme.JADE if row_split else UiTheme.GOLD) if is_w else Color("#b89ce077")
			var hp_fg := Color("#a8fff0") if (is_w and row_split) else (UiTheme.GOLD_HI if is_w else Color("#f3ecff"))
			hand_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(hp_bg, hp_bd, 7, 1, 9, 3))
			var dl := Label.new()
			dl.text = str(item["detail"])
			dl.add_theme_font_override("font", UiTheme.font_ui())
			dl.add_theme_font_size_override("font_size", 14 if is_spacious else 13)
			dl.add_theme_color_override("font_color", hp_fg)
			dl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hand_pill.add_child(dl)
			bot_line.add_child(hand_pill)

			if idx_r == 0 and is_w and not kicker_note.is_empty():
				var kick_pill := PanelContainer.new()
				kick_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
				kick_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#3a1b04ee"), Color("#ffcf4d99"), 7, 1, 7, 3))
				var kl := Label.new()
				kl.text = kicker_note
				kl.add_theme_font_override("font", UiTheme.font_ui())
				kl.add_theme_font_size_override("font_size", 12)
				kl.add_theme_color_override("font_color", UiTheme.GOLD_HI)
				kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				kick_pill.add_child(kl)
				bot_line.add_child(kick_pill)

		if omitted_cnt > 0:
			var more_l := Label.new()
			more_l.text = "另有 %d 位摊牌玩家 · 点右上角「日志」查看完整开牌" % omitted_cnt
			more_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			more_l.add_theme_font_override("font", UiTheme.font_ui())
			more_l.add_theme_font_size_override("font_size", 11)
			more_l.add_theme_color_override("font_color", UiTheme.MUTE)
			more_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_showdown_rows.add_child(more_l)
	else:
		_showdown_board_box.visible = false
		var sub_l := Label.new()
		sub_l.text = "其余玩家全数弃牌，直接收下底池"
		sub_l.add_theme_font_override("font", UiTheme.font_ui())
		sub_l.add_theme_font_size_override("font_size", 13)
		sub_l.add_theme_color_override("font_color", UiTheme.MUTE)
		sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_showdown_rows.add_child(sub_l)

	_showdown_panel.visible = true
	_position_showdown_wrap(vp_w, vp_h)
	var sig := "%d|%s|%d" % [int(snap.get("handNumber", 0)), str(revealed), win_map.size()]
	if sig != _last_showdown_sig:
		_last_showdown_sig = sig
		_showdown_panel.modulate.a = 0.0
		_showdown_wrap.position.y = _showdown_base_y + 12.0
		if _showdown_tween and _showdown_tween.is_valid():
			_showdown_tween.kill()
		_showdown_tween = create_tween()
		_showdown_tween.tween_property(_showdown_panel, "modulate:a", 1.0, 0.22)
		_showdown_tween.parallel().tween_property(_showdown_wrap, "position:y", _showdown_base_y, 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _update_status_pill(snap: Dictionary, street: String, my_turn_now: bool) -> void:
	if _status_pill == null:
		return
	if street == "waiting" or (_showdown_panel != null and _showdown_panel.visible):
		_status_pill.visible = false
		return
	var st_cn := str({"preflop": "翻牌前", "flop": "翻牌圈", "turn": "转牌圈", "river": "河牌圈", "showdown": "摊牌结算"}.get(street, ""))
	var msg := ""
	if my_turn_now:
		msg = "★ %s · 轮到你行动" % st_cn
		_status_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#3a1b04e8"), UiTheme.GOLD, 99, 1, 12, 3))
		_status_lbl.add_theme_color_override("font_color", UiTheme.GOLD_HI)
	elif street == "showdown":
		msg = "✦ 摊牌结算 · 筹码派奖中"
		_status_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#2a0b14e0"), UiTheme.GOLD, 99, 1, 12, 3))
		_status_lbl.add_theme_color_override("font_color", UiTheme.GOLD)
	else:
		var act_idx: Variant = snap.get("actingSeat", null)
		var act_name := ""
		if act_idx != null:
			var seats: Array = snap.get("seats", [])
			var ai := int(act_idx)
			if ai >= 0 and ai < seats.size() and seats[ai] is Dictionary:
				act_name = str(seats[ai].get("name", ""))
		msg = ("%s · 等待 %s 行动" % [st_cn, act_name]) if not act_name.is_empty() else st_cn
		_status_pill.add_theme_stylebox_override("panel", UiTheme.make_panel(Color("#0c050ed4"), Color("#e8b84a44"), 99, 1, 12, 3))
		_status_lbl.add_theme_color_override("font_color", UiTheme.BONE)
	_status_lbl.text = msg
	_status_pill.visible = not msg.is_empty()


## Community card slot with Macau broadcast-style gilded corner L-brackets
class _BoardSlotPanel extends PanelContainer:
	func _draw() -> void:
		var c := Color(0.92, 0.74, 0.30, 0.55)
		var l := 8.0
		var w := size.x
		var h := size.y
		draw_line(Vector2(2, 2 + l), Vector2(2, 2), c, 1.5)
		draw_line(Vector2(2, 2), Vector2(2 + l, 2), c, 1.5)
		draw_line(Vector2(w - 2 - l, 2), Vector2(w - 2, 2), c, 1.5)
		draw_line(Vector2(w - 2, 2), Vector2(w - 2, 2 + l), c, 1.5)
		draw_line(Vector2(2, h - 2 - l), Vector2(2, h - 2), c, 1.5)
		draw_line(Vector2(2, h - 2), Vector2(2 + l, h - 2), c, 1.5)
		draw_line(Vector2(w - 2 - l, h - 2), Vector2(w - 2, h - 2), c, 1.5)
		draw_line(Vector2(w - 2, h - 2), Vector2(w - 2, h - 2 - l), c, 1.5)
