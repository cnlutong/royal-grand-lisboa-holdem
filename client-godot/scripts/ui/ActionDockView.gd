class_name ActionDockView
extends Control

## Only one auxiliary row is visible above the action row.
const DockButton := preload("res://scripts/ui/TableButton.gd")
const Style := preload("res://scripts/ui/Lounge.gd")

signal preview_changed(amount: int)
signal action_submitted(payload: Dictionary)

enum PreAction { NONE, CHECK_FOLD, AUTO_CHECK, CALL_ANY }

var _options := HBoxContainer.new()
var _pre: PreAction = PreAction.NONE
var _busy: bool = false
var _step := 1
var _committed := 0
var _previewing := false
var _tick_at := 0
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

var _fold_btn: DockButton
var _call_btn: DockButton
var _raise_btn: DockButton

var _pre_cf: DockButton
var _pre_check: DockButton
var _pre_call: DockButton


func _init() -> void:
	custom_minimum_size = Vector2(0, 100)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _build_ui() -> void:
	var outer := VBoxContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.alignment = BoxContainer.ALIGNMENT_END
	outer.add_theme_constant_override("separation", 6)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(outer)

	# Precision controls replace presets in place.
	_slider_panel = PanelContainer.new()
	_slider_panel.visible = false
	_slider_panel.add_theme_stylebox_override(
		"panel",
		StyleBoxEmpty.new()
	)
	outer.add_child(_slider_panel)

	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 6)
	_slider_panel.add_child(sh)

	var minus_b := DockButton.new("−")
	minus_b.custom_minimum_size = Vector2(42,45)
	minus_b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	minus_b.enable_feedback(true)
	minus_b.pressed.connect(func(): _set_raise_to(_raise_to - _step))
	sh.add_child(minus_b)

	_slider = HSlider.new()
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(func(v: float):
		if _busy or not _slider_open: return
		# Preserve a short final step for a non-round all-in.
		var target := _max_total if int(v) == _max_total else mini(_max_total,_min_raise_to + roundi((v-_min_raise_to)/_step)*_step)
		if target == _raise_to:
			_slider.set_value_no_signal(target)
			return
		var now := Time.get_ticks_msec()
		if now >= _tick_at:
			AudioManager.play_sfx("chip",-9.0,1.0+_slider.ratio*.18)
			_tick_at = now+85
		_set_raise_to(target)
	)
	sh.add_child(_slider)

	var plus_b := DockButton.new("+")
	plus_b.custom_minimum_size = Vector2(42,45)
	plus_b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	plus_b.enable_feedback(true)
	plus_b.pressed.connect(func(): _set_raise_to(_raise_to + _step))


	_slider_val_lbl = Label.new()
	_slider_val_lbl.custom_minimum_size = Vector2(64, 0)
	_slider_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_slider_val_lbl.add_theme_font_override("font",UiTheme.font_ui())
	_slider_val_lbl.add_theme_font_size_override("font_size",15)
	_slider_val_lbl.add_theme_color_override("font_color",Style.GOLD)
	sh.add_child(_slider_val_lbl)
	sh.add_child(plus_b)
	var back := DockButton.new("返回","dark",13)
	back.custom_minimum_size = Vector2(46,45)
	back.size_flags_horizontal = SIZE_SHRINK_BEGIN
	back.enable_feedback()
	back.pressed.connect(close_slider)
	sh.add_child(back)

	# Top preset / info row
	_top_row = HBoxContainer.new()
	_top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_top_row.add_theme_constant_override("separation", 4)
	_top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_top_row)

	_info_lbl = Label.new()
	_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_info_lbl.add_theme_font_size_override("font_size", 14)
	_info_lbl.add_theme_color_override("font_color", Style.GOLD)
	_info_lbl.add_theme_color_override("font_outline_color", Color("#080306ee"))
	_info_lbl.add_theme_constant_override("outline_size", 4)
	_info_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_lbl.custom_minimum_size.y = 45
	_info_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	outer.add_child(_info_lbl)

	# Main three action buttons (my turn — sleek compact floating height!)
	_turn_row = HBoxContainer.new()
	_turn_row.add_theme_constant_override("separation", 7)
	_turn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_turn_row)

	_fold_btn = DockButton.new("弃牌", "dark", 17)
	_fold_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fold_btn.custom_minimum_size = Vector2(0, 49)
	_fold_btn.enable_feedback()
	_fold_btn.pressed.connect(func(): _submit({"type": "fold"}))
	_turn_row.add_child(_fold_btn)

	_call_btn = DockButton.new("过牌", "call", 17)
	_call_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_call_btn.custom_minimum_size = Vector2(0, 49)
	_call_btn.enable_feedback()
	_call_btn.pressed.connect(_on_call_pressed)
	_turn_row.add_child(_call_btn)

	_raise_btn = DockButton.new("加注", "raise", 17)
	_raise_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_raise_btn.custom_minimum_size = Vector2(0, 49)
	_raise_btn.enable_feedback()
	_raise_btn.pressed.connect(_on_raise_pressed)
	_turn_row.add_child(_raise_btn)

	# Off-turn three pre-action buttons
	_pre_row = HBoxContainer.new()
	_pre_row.add_theme_constant_override("separation", 7)
	_pre_row.visible = false
	_pre_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_pre_row)

	_pre_cf = _make_pre_btn("过 / 弃", PreAction.CHECK_FOLD)
	_pre_check = _make_pre_btn("自动过牌", PreAction.AUTO_CHECK)
	_pre_call = _make_pre_btn("跟任何", PreAction.CALL_ANY)
	_pre_row.add_child(_pre_cf)
	_pre_row.add_child(_pre_check)
	_pre_row.add_child(_pre_call)

	_options.hide()
	_options.add_theme_constant_override("separation",7)
	outer.add_child(_options)


func _make_pre_btn(title: String, mode: PreAction) -> DockButton:
	var b := DockButton.new(title, "dark", 14)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 49)
	b.enable_feedback()
	b.pressed.connect(func():
		_pre = PreAction.NONE if _pre == mode else mode
		_refresh_pre_ui()
	)
	return b


func _refresh_pre_ui() -> void:
	_apply_pre(_pre_cf, _pre == PreAction.CHECK_FOLD)
	_apply_pre(_pre_check, _pre == PreAction.AUTO_CHECK)
	_apply_pre(_pre_call, _pre == PreAction.CALL_ANY)


func _apply_pre(b: DockButton, active: bool) -> void:
	b.text = ("✓ " if active else "") + b.accessibility_name
	b.set_tone("selected" if active else "dark")


func suspend_actions() -> void:
	_pre = PreAction.NONE
	_slider_open = false
	for button in _options.get_children():
		button.queue_free()
	_options.hide()
	message("连接中断，正在恢复牌局…")


func set_busy(busy: bool) -> void:
	_busy = busy
	_fold_btn.disabled = busy
	_call_btn.disabled = busy
	_raise_btn.disabled = busy or not _can_raise
	_fold_btn.queue_redraw()
	_call_btn.queue_redraw()
	_raise_btn.queue_redraw()


func update_from_snapshot(snap: Dictionary) -> void:
	var street := str(snap.get("street", "waiting"))
	var hand_no := int(snap.get("handNumber", 0))
	if hand_no != _last_hand or street != _last_street:
		_clear_preview()
		_pre = PreAction.NONE
		_slider_open = false
		_raise_to = 0
		_last_hand = hand_no
		_last_street = street

	var me := GameState.get_my_seat()
	_slider_panel.visible = false
	_top_row.visible = false
	_info_lbl.visible = false
	_turn_row.visible = false
	_pre_row.visible = false
	_options.hide()
	for b in _options.get_children():
		_options.remove_child(b)
		b.queue_free()

	if me.is_empty():
		_clear_preview()
		_pre = PreAction.NONE
		return
	var status := str(me.get("status", ""))
	var cfg: Dictionary = snap.get("config", {})
	_bb = maxi(1, int(cfg.get("bigBlind", 20)))
	var sb := maxi(1, int(cfg.get("smallBlind", 10)))
	var highest := int(snap.get("currentHighestBet", 0))
	if _highest != highest:
		_clear_preview()
		_raise_to = 0
		_slider_open = false
	_highest = highest
	var my_bet := int(me.get("betThisStreet", 0))
	_committed = my_bet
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
		_slider_open = false
		_clear_preview()
		_was_my_turn = false
		if not in_hand:
			_pre = PreAction.NONE
			return
		_pre_row.visible = true
		_pre_check.visible = (_to_call == 0)
		_pre_call.set_content(("跟 %s" % Style.amount(call_amt)) if _to_call > 0 else "跟任何")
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

	# Fade in once per turn.
	_turn_row.visible = true
	if not _was_my_turn:
		_was_my_turn = true
		_turn_row.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(_turn_row, "modulate:a", 1.0, 0.16)
	if _raise_to < _min_raise_to or _raise_to > _max_total:
		_raise_to = _min_raise_to

	if _to_call == 0:
		_call_btn.set_content("过牌", "", "call")
	elif call_is_allin:
		_call_btn.set_content("全下", Style.amount(call_amt), "call")
	else:
		_call_btn.set_content("跟注", Style.amount(call_amt), "call")

	_raise_btn.disabled = _busy or not _can_raise

	if _can_raise:
		_top_row.visible = not _slider_open
		_slider.set_block_signals(true)
		_slider.min_value = _min_raise_to
		_slider.max_value = _max_total
		_step = sb
		_slider.step = 1
		_slider.value = _raise_to
		_slider.set_block_signals(false)
		_slider_panel.visible = _slider_open
		_rebuild_presets(total_pot, sb)
	else:
		_clear_preview()
		_info_lbl.visible = true
		_info_lbl.text = "底池 %s" % Style.amount(total_pot)

	_refresh_raise_ui()


func _clear_preview() -> void:
	_previewing = false
	preview_changed.emit(0)

func _set_raise_to(val: int) -> void:
	if _busy: return
	_previewing = true
	_raise_to = clampi(val, _min_raise_to, _max_total)
	_slider.set_value_no_signal(_raise_to)
	_refresh_raise_ui()


func _refresh_raise_ui() -> void:
	if _previewing: preview_changed.emit(_raise_to-_committed)
	_slider_val_lbl.text = Style.amount(_raise_to)
	var allin_raise := _raise_to >= _max_total
	if not _can_raise:
		_raise_btn.set_content("不可加注")
	elif allin_raise:
		_raise_btn.set_content("全下", Style.amount(_max_total) if _max_total > 0 else "", "raise")
	else:
		var lbl := "下注" if _highest == 0 else "加注至"
		_raise_btn.set_content(lbl, Style.amount(_raise_to), "raise")


func _rebuild_presets(total_pot: int, step_v: int) -> void:
	for c in _top_row.get_children():
		_top_row.remove_child(c)
		c.queue_free()

	var pot_base := maxi(total_pot + _to_call, _bb * 2)
	var clamp_step := func(raw: float) -> int:
		return clampi(int(round(raw / float(step_v))) * step_v, _min_raise_to, _max_total)

	var raw_list: Array[Dictionary] = [
		{"label": "最小", "v": _min_raise_to},
		{"label": "半池", "v": clamp_step.call(float(_highest) + float(pot_base) * 0.5)},
		{"label": "¾池", "v": clamp_step.call(float(_highest) + float(pot_base) * 0.75)},
		{"label": "底池", "v": clamp_step.call(float(_highest) + float(pot_base))},
		{"label": "全下", "v": _max_total},
	]
	var list: Array[Dictionary] = []
	for i in range(raw_list.size()):
		if i == 0 and _min_raise_to == _max_total:
			continue
		if i == 0 or i == raw_list.size() - 1 or (int(raw_list[i]["v"]) != int(raw_list[i - 1]["v"]) and int(raw_list[i]["v"]) < _max_total):
			list.append(raw_list[i])

	for p in list:
		var pv := int(p["v"])
		var on := (_raise_to == pv)
		var caption := "%s\n%s" % [str(p.label), Style.amount(pv)]
		var b := DockButton.new(caption,"selected" if on else "dark",12 if pv >= 100000 else 13)
		b.custom_minimum_size = Vector2(0,45)
		b.enable_feedback(true)
		b.pressed.connect(func():
			_set_raise_to(pv)
			_rebuild_presets(total_pot, step_v)
		)
		_top_row.add_child(b)

	var sl_btn := DockButton.new("调","dark",13)
	sl_btn.custom_minimum_size = Vector2(40,45)
	sl_btn.size_flags_horizontal = SIZE_SHRINK_BEGIN
	sl_btn.enable_feedback()
	sl_btn.pressed.connect(func():
		_slider_open = true
		_set_raise_to(_raise_to)
		_top_row.hide()
		_slider_panel.show())
	_top_row.add_child(sl_btn)


func close_slider() -> bool:
	if not _slider_panel.is_visible_in_tree():
		return false
	_slider_open = false
	_slider_panel.hide()
	_top_row.show()
	_rebuild_presets(int(GameState.snapshot.get("totalPot",0)),_step)
	return true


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
	if not _can_raise:
		return
	if _raise_to >= _max_total:
		_submit({"type": "allin"})
	else:
		_submit({"type": "raise", "raiseTo": _raise_to})


func _submit(payload: Dictionary) -> void:
	if _busy or not GameState.is_my_turn():
		return
	_slider_open = false
	_slider_panel.visible = false
	_top_row.visible = _turn_row.visible and _can_raise
	_clear_preview()
	action_submitted.emit(payload)


func message(text: String) -> void:
	_clear_preview()
	_info_lbl.text = text
	_info_lbl.visible = true
	_pre_row.hide()
	_top_row.hide()
	_turn_row.hide()
	_slider_panel.hide()
	_options.show()


func option(title: String, cb: Callable, tone := "dark") -> Button:
	var b := DockButton.new(title,tone,16)
	if title == "补充筹码": b.enable_feedback(true)
	b.pressed.connect(cb)
	_options.add_child(b)
	return b
