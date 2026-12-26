class_name ActionDockView
extends Control

## Only one auxiliary row is visible above the action row.
const DockButton := preload("res://scripts/ui/TableButton.gd")
const Style := preload("res://scripts/ui/Lounge.gd")

signal preview_changed(amount: int)
signal action_submitted(payload: Dictionary)
signal pre_cancelled(reason: String)
signal logs_requested
signal pools_requested

enum PreAction { NONE, CHECK_FOLD, AUTO_CHECK, CALL_PRICE, CALL_ANY }

var _options := HBoxContainer.new()
var _runout := HBoxContainer.new()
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
# Pre-actions live for one seat/hand/street. A physical press additionally
# belongs to exactly one legal quote and cannot migrate across a refresh.
var _scope := []
var _quote := []
var _press := []
var _pre_price := 0
var _preset_key := []
const PRESET_LABELS := ["最小","半池","¾池","底池","全下"]
var _preset_buttons: Array[DockButton] = []
var _preset_values: Array[int] = []
var available_width := 300:
	set(value):
		if value == available_width: return
		available_width = value
		if _top_row and _top_row.visible and _can_raise:
			_rebuild_presets(int(GameState.snapshot.get("totalPot",0)),_step)
var _fade: Tween
var _in_background := false
var submission_id := 0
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
var _pre_any: DockButton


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
	minus_b.custom_minimum_size = Vector2(44,45)
	minus_b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	minus_b.enable_feedback(true)
	_guard(minus_b, func(): _set_raise_to(_raise_to - _step))
	sh.add_child(minus_b)

	_slider = HSlider.new()
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(func(v: float):
		if not _slider_open or not _can_interact() or not GameState.is_my_turn(): return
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
	plus_b.custom_minimum_size = Vector2(44,45)
	plus_b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	plus_b.enable_feedback(true)
	_guard(plus_b, func(): _set_raise_to(_raise_to + _step))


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
	_guard(back, close_slider)
	sh.add_child(back)

	# Top preset / info row
	_top_row = HBoxContainer.new()
	_top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_top_row.add_theme_constant_override("separation", 4)
	_top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_top_row)
	_build_presets()

	_info_lbl = Label.new()
	_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_lbl.add_theme_font_override("font", UiTheme.font_ui())
	_info_lbl.add_theme_font_size_override("font_size", 14)
	_info_lbl.add_theme_color_override("font_color", Style.GOLD)
	_info_lbl.add_theme_color_override("font_outline_color", Color("#080306ee"))
	_info_lbl.add_theme_constant_override("outline_size", 4)
	_info_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_lbl.custom_minimum_size.y = 45
	_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	_guard(_fold_btn, func(): _submit({"type": "fold"}))
	_turn_row.add_child(_fold_btn)

	_call_btn = DockButton.new("过牌", "call", 17)
	_call_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_call_btn.custom_minimum_size = Vector2(0, 49)
	_call_btn.enable_feedback()
	_guard(_call_btn, _on_call_pressed)
	_turn_row.add_child(_call_btn)

	_raise_btn = DockButton.new("加注", "raise", 17)
	_raise_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_raise_btn.custom_minimum_size = Vector2(0, 49)
	_raise_btn.enable_feedback()
	_guard(_raise_btn, _on_raise_pressed)
	_turn_row.add_child(_raise_btn)

	# Off-turn three pre-action buttons
	_pre_row = HBoxContainer.new()
	_pre_row.add_theme_constant_override("separation", 7)
	_pre_row.visible = false
	_pre_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(_pre_row)

	_pre_cf = _make_pre_btn("过 / 弃", PreAction.CHECK_FOLD)
	_pre_check = _make_pre_btn("自动过牌", PreAction.AUTO_CHECK)
	_pre_call = _make_pre_btn("跟注", PreAction.CALL_PRICE)
	_pre_any = _make_pre_btn("跟任何\n（不含全押）", PreAction.CALL_ANY)
	_pre_row.add_child(_pre_cf)
	_pre_row.add_child(_pre_check)
	_pre_row.add_child(_pre_call)
	_pre_row.add_child(_pre_any)

	for row in [_options, _runout]:
		row.hide()
		row.add_theme_constant_override("separation",7)
		outer.add_child(row)
	# These two views have no bound hand, price or permission. Keep all
	# actionable and hand-specific options on the disposable row.
	_runout_button("回合日志", "dark", logs_requested)
	_runout_button("底池明细", "call", pools_requested)


func _runout_button(title: String, tone: String, requested: Signal) -> void:
	var button := DockButton.new(title, tone, 16)
	button.pressed.connect(func():
		if _runout.is_visible_in_tree() and not NetworkClient.room_recovering:
			requested.emit())
	_runout.add_child(button)


func _make_pre_btn(title: String, mode: PreAction) -> DockButton:
	var b := DockButton.new(title, "dark", 14)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 49)
	b.enable_feedback()
	_guard(b, func():
		if GameState.is_my_turn(): return
		_pre = PreAction.NONE if _pre == mode else mode
		_pre_price = _to_call
		_refresh_pre_ui()
	)
	return b


func _refresh_pre_ui() -> void:
	_apply_pre(_pre_cf, _pre == PreAction.CHECK_FOLD)
	_apply_pre(_pre_check, _pre == PreAction.AUTO_CHECK)
	_apply_pre(_pre_call, _pre == PreAction.CALL_PRICE)
	_apply_pre(_pre_any, _pre == PreAction.CALL_ANY)


func _apply_pre(b: DockButton, active: bool) -> void:
	b.text = ("✓ " if active else "") + b.accessibility_name
	b.set_tone("selected" if active else "dark")


func _scope_for(s: Dictionary, me: Dictionary) -> Array:
	return [s.get("roomCode"), s.get("handNumber"), s.get("street"), s.get("mySeatIndex"), me.get("id")]


func _quote_for(s: Dictionary, me: Dictionary) -> Array:
	return [_scope_for(s, me), s.get("turnId"), s.get("actingSeat"), s.get("presentingSeat"),
		s.get("currentHighestBet"), s.get("minRaiseTo"), me.get("betThisStreet"), me.get("chips"),
		me.get("status"), me.get("hasCards"), me.get("connected", true)]


func _can_interact() -> bool:
	if _busy or _in_background or NetworkClient.table_input_blocked() or not is_visible_in_tree():
		return false
	var me := GameState.get_my_seat()
	return not me.is_empty() and me.get("connected", true) and me.get("status") == "active" \
		and me.get("hasCards", false) and me.get("chips", 0) > 0 \
		and GameState.snapshot.get("myPlayerId", me.id) == me.id \
		and _quote == _quote_for(GameState.snapshot, me)


func _guard(button: DockButton, activate: Callable) -> void:
	var id := button.get_instance_id()
	button.button_down.connect(func():
		_press = [id, _quote, _raise_to] if _can_interact() else []
	)
	button.pressed.connect(func():
		if not button.is_visible_in_tree() or button.disabled or not _can_interact():
			return
		# Allow accessibility activation of free auto-check. Never convert
		# an expired or unrelated pointer press into a new selection.
		if _press != [id, _quote, _raise_to] and not (button == _pre_check and _press.is_empty()):
			return
		_press = []
		activate.call()
	)


func cancel_gesture(refresh_controls := true) -> void:
	if not _press.is_empty(): _press = [-1]
	_clear_preview()
	_slider_open = false
	_slider_panel.hide()
	_top_row.visible = _turn_row.visible and _can_raise
	_raise_to = _min_raise_to
	if refresh_controls and _turn_row.visible:
		_refresh_raise_ui()
		if _can_raise and _preset_key and _preset_key[-1] != _raise_to:
			_rebuild_presets(int(GameState.snapshot.get("totalPot",0)),_step)


func reset_intent() -> void:
	submission_id += 1
	_runout.hide()
	_quote = []
	_scope = []
	_pre = PreAction.NONE
	_was_my_turn = false
	cancel_gesture()
	set_busy(false)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_in_background = true
		_pre = PreAction.NONE
		cancel_gesture()
		_refresh_pre_ui()
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_in_background = false


func suspend_actions() -> void:
	reset_intent()
	for button in _options.get_children():
		_options.remove_child(button)
		button.queue_free()
	message("正在重连，牌局仍在继续")


func set_busy(busy: bool) -> void:
	_busy = busy
	_fold_btn.disabled = busy
	_call_btn.disabled = busy
	_raise_btn.disabled = busy or not _can_raise
	_fold_btn.queue_redraw()
	_call_btn.queue_redraw()
	_raise_btn.queue_redraw()


func update_from_snapshot(snap: Dictionary) -> void:
	if NetworkClient.room_recovering:
		suspend_actions()
		return
	var me := GameState.get_my_seat()
	var street := str(snap.get("street", "waiting"))
	var scope := _scope_for(snap, me)
	if scope != _scope:
		_scope = scope
		_pre = PreAction.NONE
	var quote := _quote_for(snap, me)
	if _quote != quote:
		# Cancel the old gesture immediately. Render once, using the new price.
		cancel_gesture(false)
		_raise_to = 0
		_quote = quote
	set_busy(GameState.action_pending())
	_info_lbl.hide()
	# Hiding cancels a held press even if the next snapshot shows this
	# same read-only row again before the pointer is released.
	_runout.hide()
	_options.hide()
	for b in _options.get_children():
		_options.remove_child(b)
		b.queue_free()

	if me.is_empty():
		_pre_row.hide()
		_turn_row.hide()
		_top_row.hide()
		_was_my_turn = false
		_pre = PreAction.NONE
		return
	var status := str(me.get("status", ""))
	var cfg: Dictionary = snap.get("config", {})
	_bb = maxi(1, int(cfg.get("bigBlind", 20)))
	var sb := maxi(1, int(cfg.get("smallBlind", 10)))
	_highest = int(snap.get("currentHighestBet", 0))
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

	var in_hand: bool = status == "active" and bool(me.get("hasCards", false)) and my_chips > 0 \
		and me.get("connected", true) and street in ["preflop", "flop", "turn", "river"]
	var my_turn: bool = GameState.is_my_turn() and in_hand and snap.get("presentingSeat") == null
	if not in_hand:
		_pre = PreAction.NONE
	elif _pre == PreAction.AUTO_CHECK and _to_call > 0:
		_pre = PreAction.NONE
		pre_cancelled.emit("需要跟注，已取消自动过牌")
	elif (_pre == PreAction.CALL_PRICE and _to_call != _pre_price) \
			or (call_is_allin and _pre in [PreAction.CALL_PRICE, PreAction.CALL_ANY]):
		_pre = PreAction.NONE
		pre_cancelled.emit("跟注额变化，请重新选择")

	_turn_row.visible = my_turn
	_pre_row.visible = in_hand and not my_turn
	if not my_turn:
		_top_row.hide()
		_slider_panel.hide()
		_was_my_turn = false
		if not in_hand: return
		_pre_check.visible = _to_call == 0
		_pre_call.visible = _to_call > 0
		_pre_call.disabled = call_is_allin
		_pre_any.visible = not call_is_allin
		var value := Style.amount(call_amt)
		_pre_call.accessibility_name = "全押须当轮确认" if call_is_allin else ("跟\n" if value.length()>6 else "跟 ")+value
		_refresh_pre_ui()
		_pre_row.get_parent().notification(Container.NOTIFICATION_SORT_CHILDREN)
		_pre_row.notification(Container.NOTIFICATION_SORT_CHILDREN)
		return

	if not _was_my_turn:
		_was_my_turn = true
		if _fade: _fade.kill()
		_turn_row.modulate.a = 1.0 if GameState.is_fast() else 0.0
		if not GameState.is_fast():
			_fade = create_tween()
			_fade.tween_property(_turn_row, "modulate:a", 1.0, 0.16)
	if _raise_to < _min_raise_to or _raise_to > _max_total:
		_raise_to = _min_raise_to

	if _to_call == 0:
		_call_btn.set_content("过牌", "", "call")
	elif call_is_allin:
		_call_btn.set_content("跟全押", Style.amount(call_amt), "call")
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
		if _preset_key != [_quote, total_pot, sb, _raise_to]:
			_rebuild_presets(total_pot, sb)
	else:
		_top_row.hide()
		_slider_panel.hide()
		_clear_preview()

	_refresh_raise_ui()
	# Sort before returning. Otherwise a touch arriving in the same frame
	# can hit the initial (zero-width) row before the deferred container pass.
	_turn_row.get_parent().notification(Container.NOTIFICATION_SORT_CHILDREN)
	_turn_row.notification(Container.NOTIFICATION_SORT_CHILDREN)

	# Consume the intent before emitting so a duplicate snapshot is harmless.
	var choice := _pre
	_pre = PreAction.NONE
	match choice:
		PreAction.CHECK_FOLD:
			_submit({"type": "check" if _to_call == 0 else "fold"})
		PreAction.AUTO_CHECK:
			if _to_call == 0: _submit({"type": "check"})
		PreAction.CALL_PRICE, PreAction.CALL_ANY:
			if not call_is_allin: _submit({"type": "check" if _to_call == 0 else "call"})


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
		_raise_btn.set_content("全押至", Style.amount(_max_total) if _max_total > 0 else "", "raise")
	else:
		var lbl := "下注" if _highest == 0 else "加注至"
		_raise_btn.set_content(lbl, Style.amount(_raise_to), "raise")


# Construct and wire once, before the first timed turn. Each button keeps
# its meaning even when a short stack removes some of the intermediate sizes.
func _build_presets() -> void:
	for i in PRESET_LABELS.size():
		var b := DockButton.new(PRESET_LABELS[i],"dark",13)
		b.custom_minimum_size = Vector2(44,45)
		b.enable_feedback(true)
		_guard(b, _choose_preset.bind(i))
		_preset_buttons.append(b)
		_top_row.add_child(b)
		b.hide()
	var sl_btn := DockButton.new("调","dark",13)
	sl_btn.custom_minimum_size = Vector2(44,45)
	sl_btn.size_flags_horizontal = SIZE_SHRINK_BEGIN
	sl_btn.enable_feedback()
	_guard(sl_btn, func():
		_slider_open = true
		_set_raise_to(_raise_to)
		_top_row.hide()
		_slider_panel.show())
	_top_row.add_child(sl_btn)


func _choose_preset(index: int) -> void:
	_set_raise_to(_preset_values[index])
	_rebuild_presets(_preset_key[1],_step)


func _pot_target(size: float, step_v: int) -> int:
	return clampi(roundi((_highest+size)/step_v)*step_v,_min_raise_to,_max_total)


func _rebuild_presets(total_pot: int, step_v: int) -> void:
	# A changed pot or layout can invalidate a pending preset press even
	# while the call price and turn stay valid. Preserve held main actions.
	if not _press.is_empty():
		for b in _top_row.get_children():
			if _press[0] == b.get_instance_id():
				_press = [-1]
				break
	_preset_key = [_quote, total_pot, step_v, _raise_to]
	var base := float(maxi(total_pot + _to_call, _bb * 2))
	_preset_values = [_min_raise_to,_pot_target(base*.5,step_v),_pot_target(base*.75,step_v),
		_pot_target(base,step_v),_max_total]
	var count := 0
	for i in _preset_buttons.size():
		var value := _preset_values[i]
		var show_size := i == _preset_buttons.size()-1 or (value < _max_total and (i == 0 or value != _preset_values[i-1]))
		_preset_buttons[i].visible = show_size
		if show_size: count += 1
	var cell := floori(float(available_width-44)/count)-4
	for i in _preset_buttons.size():
		var b := _preset_buttons[i]
		if not b.visible: continue
		var pv := _preset_values[i]
		var caption := "%s\n%s" % [PRESET_LABELS[i],Style.amount(pv)]
		var px := 12 if pv >= 100000 else 13
		if b.get_theme_font_size("font_size") != px:
			b.add_theme_font_size_override("font_size",px)
		b.set_content(caption,"","selected" if _raise_to == pv else "dark")
		# Measure the native caption without the 44 px hit-area minimum.
		var compact := b.get_minimum_size().x > cell
		b.tooltip_text = caption if compact else ""
		if compact: b.text = PRESET_LABELS[i]


func close_slider() -> bool:
	if not _slider_panel.is_visible_in_tree():
		return false
	_press = []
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
	if not _can_interact() or not GameState.is_my_turn() or GameState.snapshot.get("presentingSeat") != null:
		return
	if GameState.snapshot.has("turnId"):
		payload.turnId = int(GameState.snapshot.turnId)
	submission_id += 1
	GameState.submitted_turn = GameState.turn_key(GameState.snapshot)
	set_busy(true)
	_slider_open = false
	_slider_panel.visible = false
	_top_row.visible = _turn_row.visible and _can_raise
	_clear_preview()
	action_submitted.emit(payload)


# The main row is bottom-aligned even when no explanation is needed.
func message(text := "", runout := false) -> void:
	_clear_preview()
	_info_lbl.text = text
	_info_lbl.visible = not text.is_empty()
	_pre_row.hide()
	_top_row.hide()
	_turn_row.hide()
	_slider_panel.hide()
	_options.visible = not runout
	_runout.visible = runout


func option(title: String, cb: Callable, tone := "dark") -> Button:
	var b := DockButton.new(title,tone,16)
	if title == "补充筹码": b.enable_feedback(true)
	b.pressed.connect(cb)
	_options.add_child(b)
	return b
