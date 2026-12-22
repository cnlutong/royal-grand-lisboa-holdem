class_name ActionDockView
extends Control

## Portrait-first one-handed thumb ActionDock (430x932 responsive mobile grid):
## - Crisp NotoSansSC-Bold buttons with comfortable touch height
## - Quick raise presets (最小 / ½池 / ¾池 / 底池 / 全下 + precision slider toggle)
## - 3 oversized skewed fighting buttons (弃牌 / 过牌·跟注 / 下注·加注·ALL IN)
## - Off-turn pre-actions (过/弃 · 自动过牌 · 跟任何) + Context CTAs (补充筹码 / 亮牌)

signal action_submitted(payload: Dictionary)
signal show_cards_requested
signal buy_chips_requested

enum PreAction { NONE, CHECK_FOLD, AUTO_CHECK, CALL_ANY }

var _pre: PreAction = PreAction.NONE
var _busy: bool = false
var _raise_to: int = 0
var _min_raise_to: int = 0
var _max_total: int = 0
var _to_call: int = 0
var _bb: int = 20
var _highest: int = 0
var _can_raise: bool = false
var _slider_open: bool = false
var _last_hand: int = -1
var _last_street: String = ""
var _was_my_turn: bool = false

var _slider_panel: PanelContainer
var _slider: HSlider
var _slider_val_lbl: Label

var _top_row: HBoxContainer
var _info_lbl: Label
var _turn_row: HBoxContainer
var _pre_row: HBoxContainer
var _context_wrap: CenterContainer
var _context_btn: SkewButton

var _fold_btn: SkewButton
var _call_btn: SkewButton
var _raise_btn: SkewButton

var _pre_cf: SkewButton
var _pre_check: SkewButton
var _pre_call: SkewButton


func _init() -> void:
	custom_minimum_size = Vector2(0, 124)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _build_ui() -> void:
	var outer := VBoxContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.alignment = BoxContainer.ALIGNMENT_END
	outer.add_theme_constant_override("separation", 6)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(outer)

	# Precision raise slider pop-up drawer
	_slider_panel = PanelContainer.new()
	_slider_panel.visible = false
	_slider_panel.add_theme_stylebox_override(
		"panel",
		UiTheme.make_panel(Color("#19090df8"), UiTheme.GOLD, 12, 2, 10, 7)
	)
	outer.add_child(_slider_panel)

	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 6)
	_slider_panel.add_child(sh)

	var minus_b := Button.new()
	minus_b.focus_mode = Control.FOCUS_NONE
	minus_b.text = "-"
	minus_b.custom_minimum_size = Vector2(36, 36)
	UiTheme.style_button(minus_b, Color("#2c131d"), UiTheme.INK, UiTheme.BONE, 8, 17)
	minus_b.pressed.connect(func(): _set_raise_to(_raise_to - _bb))
	sh.add_child(minus_b)

	_slider = HSlider.new()
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(func(v: float):
		_raise_to = int(v)
		_refresh_raise_ui()
	)
	sh.add_child(_slider)

	var plus_b := Button.new()
	plus_b.focus_mode = Control.FOCUS_NONE
	plus_b.text = "+"
	plus_b.custom_minimum_size = Vector2(36, 36)
	UiTheme.style_button(plus_b, Color("#2c131d"), UiTheme.INK, UiTheme.BONE, 8, 17)
	plus_b.pressed.connect(func(): _set_raise_to(_raise_to + _bb))
	sh.add_child(plus_b)

	_slider_val_lbl = Label.new()
	_slider_val_lbl.custom_minimum_size = Vector2(64, 0)
	_slider_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiTheme.style_manga_label(_slider_val_lbl, UiTheme.font_num(), 18, UiTheme.GOLD, 3, Vector2(1, 2))
	sh.add_child(_slider_val_lbl)

	# Top preset / info row
	_top_row = HBoxContainer.new()
	_top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_top_row.add_theme_constant_override("separation", 4)
	_top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_top_row)

	_info_lbl = Label.new()
	_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_info_lbl.add_theme_font_size_override("font_size", 12)
	_info_lbl.add_theme_color_override("font_color", Color("#f8eee2ee"))
	_info_lbl.add_theme_color_override("font_outline_color", Color("#080306ee"))
	_info_lbl.add_theme_constant_override("outline_size", 4)
	_info_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_info_lbl)

	# Main 3 skewed action buttons (my turn — sleek compact floating height!)
	_turn_row = HBoxContainer.new()
	_turn_row.add_theme_constant_override("separation", 7)
	_turn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_turn_row)

	_fold_btn = SkewButton.new("弃牌", "ash", "", 17)
	_fold_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fold_btn.custom_minimum_size = Vector2(0, 52)
	_fold_btn.pressed.connect(func(): _submit({"type": "fold"}))
	_turn_row.add_child(_fold_btn)

	_call_btn = SkewButton.new("过牌", "jade", "", 17)
	_call_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_call_btn.custom_minimum_size = Vector2(0, 52)
	_call_btn.pressed.connect(_on_call_pressed)
	_turn_row.add_child(_call_btn)

	_raise_btn = SkewButton.new("加注", "gold", "", 17)
	_raise_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_raise_btn.custom_minimum_size = Vector2(0, 52)
	_raise_btn.pressed.connect(_on_raise_pressed)
	_turn_row.add_child(_raise_btn)

	# Off-turn 3 skewed pre-action buttons
	_pre_row = HBoxContainer.new()
	_pre_row.add_theme_constant_override("separation", 7)
	_pre_row.visible = false
	_pre_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_pre_row)

	_pre_cf = _make_pre_btn("过/弃", PreAction.CHECK_FOLD)
	_pre_check = _make_pre_btn("自动过牌", PreAction.AUTO_CHECK)
	_pre_call = _make_pre_btn("跟任何", PreAction.CALL_ANY)
	_pre_row.add_child(_pre_cf)
	_pre_row.add_child(_pre_check)
	_pre_row.add_child(_pre_call)

	# Context single hero CTA button (Show Cards / Rebuy)
	_context_wrap = CenterContainer.new()
	_context_wrap.visible = false
	_context_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_context_wrap)

	_context_btn = SkewButton.new("亮牌", "crimson", "", 19)
	_context_btn.custom_minimum_size = Vector2(200, 56)
	_context_wrap.add_child(_context_btn)


func _make_pre_btn(title: String, mode: PreAction) -> SkewButton:
	var b := SkewButton.new(title, "ghost", "", 14)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(func():
		AudioManager.play_sfx("click")
		_pre = PreAction.NONE if _pre == mode else mode
		_refresh_pre_ui()
	)
	return b


func _refresh_pre_ui() -> void:
	_apply_pre(_pre_cf, _pre == PreAction.CHECK_FOLD)
	_apply_pre(_pre_check, _pre == PreAction.AUTO_CHECK)
	_apply_pre(_pre_call, _pre == PreAction.CALL_ANY)


func _apply_pre(b: SkewButton, active: bool) -> void:
	b.checked_mark = active
	b.set_tone("crimson" if active else "ghost")


func set_busy(busy: bool) -> void:
	_busy = busy
	_fold_btn.disabled = busy
	_call_btn.disabled = busy
	_raise_btn.disabled = busy
	_fold_btn.queue_redraw()
	_call_btn.queue_redraw()
	_raise_btn.queue_redraw()


func update_from_snapshot(snap: Dictionary) -> void:
	var street := str(snap.get("street", "waiting"))
	var hand_no := int(snap.get("handNumber", 0))
	if hand_no != _last_hand or street != _last_street:
		_pre = PreAction.NONE
		_slider_open = false
		_last_hand = hand_no
		_last_street = street

	var me := GameState.get_my_seat()
	_slider_panel.visible = false
	_top_row.visible = false
	_info_lbl.visible = false
	_turn_row.visible = false
	_pre_row.visible = false
	_context_wrap.visible = false

	if me.is_empty():
		_info_lbl.visible = true
		_info_lbl.text = "观战中 · 点击牌桌金色 + 号空位入座"
		return

	var status := str(me.get("status", ""))
	if status == "busted" and street != "showdown":
		_context_wrap.visible = true
		_context_btn.set_content("+ 补充筹码", "", "gold")
		_rebind_context(func(): buy_chips_requested.emit())
		return

	if bool(me.get("canShowCards", false)):
		_context_wrap.visible = true
		_context_btn.set_content("亮出底牌", "", "crimson")
		_rebind_context(func(): show_cards_requested.emit())
		return

	var cfg: Dictionary = snap.get("config", {})
	_bb = maxi(1, int(cfg.get("bigBlind", 20)))
	var sb := maxi(1, int(cfg.get("smallBlind", 10)))
	_highest = int(snap.get("currentHighestBet", 0))
	var my_bet := int(me.get("betThisStreet", 0))
	var my_chips := int(me.get("chips", 0))
	_to_call = maxi(0, _highest - my_bet)
	_max_total = my_bet + my_chips
	var snap_min_raise := int(snap.get("minRaiseTo", _highest))
	_min_raise_to = mini(_max_total, snap_min_raise)
	var raise_locked := _max_total > _highest and snap_min_raise <= _highest
	_can_raise = not raise_locked and my_chips > _to_call and snap_min_raise > _highest and _max_total > _highest
	var call_amt := mini(my_chips, _to_call)
	var call_is_allin := _to_call > 0 and my_chips <= _to_call
	var total_pot := int(snap.get("totalPot", 0))

	if _pre == PreAction.AUTO_CHECK and _to_call > 0:
		_pre = PreAction.NONE

	var in_hand := status == "active" and bool(me.get("hasCards", false)) and street in ["preflop", "flop", "turn", "river"]
	var my_turn := GameState.is_my_turn() and in_hand

	if not my_turn:
		_was_my_turn = false
		if not in_hand:
			_info_lbl.visible = true
			if status == "folded":
				_info_lbl.text = "已弃牌 · 等待本局结束"
			elif status == "allin":
				_info_lbl.text = "ALL IN · 等待亮牌"
			elif status == "waiting_next_hand" and street != "waiting":
				_info_lbl.text = "下一手自动入局"
			else:
				_info_lbl.visible = false
			return
		_info_lbl.visible = total_pot > 0
		if _info_lbl.visible:
			_info_lbl.text = ("需跟 %s  ·  " % UiTheme.format_chips(call_amt) if _to_call > 0 else "") + "底池 %s" % UiTheme.format_chips(total_pot)
		_pre_row.visible = true
		_pre_check.visible = (_to_call == 0)
		_pre_call.set_content(("跟 %s" % UiTheme.format_chips(call_amt)) if _to_call > 0 else "跟任何")
		_refresh_pre_ui()
		return

	# Execute armed pre-action automatically when turn arrives
	if _pre != PreAction.NONE and not _busy:
		var choice := _pre
		_pre = PreAction.NONE
		match choice:
			PreAction.CHECK_FOLD:
				_submit({"type": "check" if _to_call == 0 else "fold"})
				return
			PreAction.AUTO_CHECK:
				if _to_call == 0:
					_submit({"type": "check"})
					return
			PreAction.CALL_ANY:
				_submit({"type": "check" if _to_call == 0 else ("allin" if call_is_allin else "call")})
				return

	# My turn UI (smooth spring slide-up when Hero's turn begins!)
	_turn_row.visible = true
	if not _was_my_turn:
		_was_my_turn = true
		_turn_row.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(_turn_row, "modulate:a", 1.0, 0.16)
	if _raise_to < _min_raise_to or _raise_to > _max_total:
		_raise_to = _min_raise_to

	if _to_call == 0:
		_call_btn.set_content("过牌", "", "jade")
	elif call_is_allin:
		_call_btn.set_content("全下", UiTheme.format_chips(call_amt), "jade")
	else:
		_call_btn.set_content("跟注", UiTheme.format_chips(call_amt), "jade")

	_raise_btn.disabled = (not _can_raise) and (raise_locked or my_chips <= _to_call)

	if _can_raise:
		_top_row.visible = true
		_slider.min_value = _min_raise_to
		_slider.max_value = _max_total
		_slider.step = sb
		_slider.value = _raise_to
		_slider_panel.visible = _slider_open
		_rebuild_presets(total_pot, sb)
	else:
		_info_lbl.visible = true
		_info_lbl.text = "底池 %s" % UiTheme.format_chips(total_pot)

	_refresh_raise_ui()


func _rebind_context(cb: Callable) -> void:
	for conn in _context_btn.pressed.get_connections():
		_context_btn.pressed.disconnect(conn["callable"])
	_context_btn.pressed.connect(cb)


func _set_raise_to(val: int) -> void:
	_raise_to = clampi(val, _min_raise_to, _max_total)
	_slider.value = _raise_to
	_refresh_raise_ui()


func _refresh_raise_ui() -> void:
	_slider_val_lbl.text = UiTheme.format_chips(_raise_to)
	var allin_raise := _raise_to >= _max_total
	if not _can_raise or allin_raise:
		_raise_btn.set_content("ALL IN", UiTheme.format_chips(_max_total) if _max_total > 0 else "", "crimson")
	else:
		var lbl := "下注" if _highest == 0 else "加注"
		_raise_btn.set_content(lbl, UiTheme.format_chips(_raise_to), "gold")


func _rebuild_presets(total_pot: int, step_v: int) -> void:
	for c in _top_row.get_children():
		c.queue_free()

	var pot_base := maxi(total_pot + _to_call, _bb * 2)
	var clamp_step := func(raw: float) -> int:
		return clampi(int(round(raw / float(step_v))) * step_v, _min_raise_to, _max_total)

	var raw_list: Array[Dictionary] = [
		{"label": "最小", "v": _min_raise_to},
		{"label": "½池", "v": clamp_step.call(float(_highest) + float(pot_base) * 0.5)},
		{"label": "¾池", "v": clamp_step.call(float(_highest) + float(pot_base) * 0.75)},
		{"label": "底池", "v": clamp_step.call(float(_highest) + float(pot_base))},
		{"label": "全下", "v": _max_total},
	]
	var list: Array[Dictionary] = []
	for i in range(raw_list.size()):
		if i == 0 or i == raw_list.size() - 1 or (int(raw_list[i]["v"]) != int(raw_list[i - 1]["v"]) and int(raw_list[i]["v"]) < _max_total):
			list.append(raw_list[i])

	for p in list:
		var pv := int(p["v"])
		var on := (_raise_to == pv)
		var is_all := pv >= _max_total
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(46, 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.text = "%s\n%s" % [str(p["label"]), UiTheme.format_short(pv)]
		if on:
			UiTheme.style_button(b, UiTheme.MAGENTA if is_all else UiTheme.GOLD, UiTheme.INK, Color.WHITE if is_all else UiTheme.INK, 8, 11)
		else:
			UiTheme.style_button(b, Color("#0a0508cc"), Color("#ffffff28"), UiTheme.BONE, 8, 11)
		b.pressed.connect(func():
			AudioManager.play_sfx("chip")
			_set_raise_to(pv)
			_rebuild_presets(total_pot, step_v)
		)
		_top_row.add_child(b)

	var sl_btn := Button.new()
	sl_btn.focus_mode = Control.FOCUS_NONE
	sl_btn.custom_minimum_size = Vector2(40, 42)
	sl_btn.text = "调"
	UiTheme.style_button(
		sl_btn,
		UiTheme.CRIMSON if _slider_open else Color("#0a0508cc"),
		UiTheme.INK if _slider_open else Color("#ffffff28"),
		Color.WHITE,
		8,
		13
	)
	sl_btn.pressed.connect(func():
		AudioManager.play_sfx("click")
		_slider_open = not _slider_open
		_slider_panel.visible = _slider_open
		_rebuild_presets(total_pot, step_v)
	)
	_top_row.add_child(sl_btn)


func _on_call_pressed() -> void:
	var me := GameState.get_my_seat()
	var my_chips := int(me.get("chips", 0))
	if _to_call == 0:
		_submit({"type": "check"})
	elif my_chips <= _to_call:
		_submit({"type": "allin"})
	else:
		_submit({"type": "call"})


func _on_raise_pressed() -> void:
	if not _can_raise or _raise_to >= _max_total:
		_submit({"type": "allin"})
	else:
		_submit({"type": "raise", "raiseTo": _raise_to})


func _submit(payload: Dictionary) -> void:
	if _busy:
		return
	_slider_open = false
	_slider_panel.visible = false
	action_submitted.emit(payload)
